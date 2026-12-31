import json
import os
from pathlib import Path
import subprocess
import shlex
import sys
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
HOOK = str(ROOT / "desktop" / "desk_event.py")


class TaskTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.env = dict(os.environ, HOME=tmp.name, USERPROFILE=tmp.name)
        self.desk = Path(tmp.name) / "Library/Application Support/DutyCat/desk.json"

    def jobs(self):
        return list(json.loads(self.desk.read_text(encoding="utf-8")).values())

    def send(self, source, name, sid="private-session", **fields):
        args = ["--source", source] if source else []
        data = dict(session_id=sid, hook_event_name=name, **fields)
        subprocess.run([sys.executable, HOOK, *args], env=self.env, check=True,
                       input=json.dumps(data).encode(), timeout=10)

    def test_legacy_hook(self):
        self.send(None, "UserPromptSubmit", prompt="keep  original   behavior")
        self.send(None, "Notification", notification_type="idle_prompt")
        job, = self.jobs()
        self.assertEqual((job["label"], job["status"]), ("keep original behavi", "done"))
        self.assertNotIn("source", job)

    def test_source_isolation_and_children(self):
        self.send("codex", "UserPromptSubmit", prompt="private-prompt")
        self.send("codex", "SubagentStart", agent_id="child")
        self.send("claude", "UserPromptSubmit")
        self.send("codex", "SubagentStop", agent_id="child")
        self.send("codex", "Interrupt")
        parent, child, other = self.jobs()
        self.assertEqual([parent["status"], child["status"], other["status"]], ["stopped", "done", "busy"])
        self.assertEqual(child["parentSessionID"], parent["sessionID"])
        self.assertNotIn("private-prompt", self.desk.read_text(encoding="utf-8"))
        self.send("claude", "Stop")
        self.send("claude", "SessionEnd")
        self.assertEqual(self.jobs()[2]["status"], "done")

    @unittest.skipIf(os.name == "nt", "Unix shell command syntax")
    def test_generated_hooks(self):
        config = json.loads(subprocess.check_output(
            [sys.executable, HOOK, "--source", "codex", "--print-hooks"], env=self.env))
        for name, status in [("UserPromptSubmit", "busy"), ("Stop", "done")]:
            command = config["hooks"][name][0]["hooks"][0]["command"]
            subprocess.run(shlex.split(command), input=json.dumps(
                dict(hook_event_name=name, session_id="hook-test")).encode(), env=self.env, check=True)
            self.assertEqual(self.jobs()[0]["status"], status)

    def test_multiple_turns(self):
        self.send("gemini", "BeforeAgent")
        self.send("gemini", "AfterAgent")
        first, = self.jobs()
        self.send("gemini", "BeforeAgent")
        self.send("gemini", "AfterAgent")
        second, = self.jobs()
        self.assertEqual(first["number"], second["number"])
        self.assertGreater(second["endedAt"], first["endedAt"])

    def test_concurrent_writes(self):
        with ThreadPoolExecutor(max_workers=6) as pool:
            list(pool.map(lambda i:self.send("custom", "UserPromptSubmit", str(i)), range(12)))
        self.assertEqual(sorted(job["number"] for job in self.jobs()), list(range(1, 13)))

    def test_wrapper(self):
        for code in (0, 7):
            result = subprocess.run([sys.executable, HOOK, "--source", "agy", "--run",
                                     sys.executable, "-c", f"raise SystemExit({code})"], env=self.env)
            self.assertEqual(result.returncode, code)
        self.assertEqual([j["status"] for j in self.jobs()], ["done", "stopped"])
        self.assertTrue(all(j["wrapped"] for j in self.jobs()))

    @unittest.skipIf(os.name == "nt", "TRAE reader is macOS specific")
    def test_trae_interop(self):
        self.send("codex", "UserPromptSubmit")
        now = time.time()
        script = f"""
import pet_renderer_feed as feed
line = b'2026-01-01T12:00:00.000+08:00 '+feed.REAL+b'{{"sessionId":"private-session","incomingStatus":3}}'
feed.merge([feed.event(line)], {{}}, {{}})
feed.merge([({now},'private-session','done','',None)], {{}}, {{}})
"""
        subprocess.run([sys.executable, "-c", script], cwd=ROOT / "desktop", env=self.env, check=True)
        self.assertEqual([(j["source"], j["status"]) for j in self.jobs()],
                         [("codex", "busy"), ("trae", "done")])

    @unittest.skipIf(os.name == "nt", "TRAE reader is macOS specific")
    def test_trae_wait_cancel_error_and_resume(self):
        with patch.object(sys, "path", [str(ROOT / "desktop"), *sys.path]):
            import pet_renderer_feed as feed
        stamp = 1_700_000_000

        def observe(code, seconds):
            payload = dict(sessionId="test-turn", incomingStatus=code, updatedAt=(stamp + seconds) * 1000)
            event = feed.event(b"2026-01-01T12:00:00.000+08:00 " + feed.REAL + json.dumps(payload).encode())
            self.assertIsNotNone(event)
            feed.merge([event], {}, {})
            job, = self.jobs()
            return job

        with patch.object(feed, "ROOT", self.desk.parent):
            self.assertEqual(observe(3, 1)["status"], "busy")
            waiting = observe(8, 2)
            self.assertEqual(waiting["status"], "waiting")
            self.assertNotIn("endedAt", waiting)
            self.assertEqual(observe(3, 1), waiting)  # Replay of the old start.
            self.assertEqual(observe(3, 3)["status"], "busy")
            for code, end in [(4, 4), (6, 6)]:
                stopped = observe(code, end)
                self.assertEqual((stopped["status"], stopped["endStatus"], stopped["endedAt"]),
                                 ("stopped", "stopped", stamp + end))
                self.assertEqual(observe(3, end - 1), stopped)
                self.assertEqual(observe(3, end + 1)["status"], "busy")

    def test_public_snapshot(self):
        self.send("codex", "UserPromptSubmit", prompt="private-prompt")
        server = subprocess.Popen([sys.executable, "desktop/preview.py", "--port", "0"], cwd=ROOT,
                                  stdout=subprocess.PIPE, text=True, env=self.env, stderr=subprocess.DEVNULL)
        try:
            base = server.stdout.readline().split()[1]
            with urlopen(Request(base+"api/tasks", headers={"X-DutyCat":"preview"}), timeout=3) as result:
                row, = json.load(result)
                self.assertEqual(set(row), {"number", "source", "status", "endedAt", "endStatus"})
                self.assertEqual(row["source"], "codex")
                self.assertEqual(row["status"], "busy")
            for url in ("api/tasks", ".git/config", "desktop/desk_event.py", "../README.md"):
                with self.assertRaises(HTTPError) as failure:
                    urlopen(base+url, timeout=3)
                self.assertIn(failure.exception.code, [403, 404])
        finally:
            server.terminate()
            server.wait(timeout=5)
            server.stdout.close()


if __name__ == "__main__":
    unittest.main()
