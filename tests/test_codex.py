import datetime
import sqlite3
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop"))
from codex_feed import CloudEvents, desktop_jobs


class CodexTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_desktop_live_turn_precedes_history_and_ignores_cli(self):
        (self.home / "sqlite").mkdir()
        now = int(time.time())
        for file, sql in [
            ("state_5.sqlite", f"""
             CREATE TABLE threads (id, originator, archived, updated_at);
             INSERT INTO threads VALUES ('desk','Codex Desktop',0,{now}),('term','codex-tui',0,{now});
             """),
            ("thread_history_1.sqlite", f"""
             CREATE TABLE thread_turns (thread_id, rollout_ordinal, status, started_at, completed_at);
             INSERT INTO thread_turns VALUES ('desk',1,'completed',5,6),
                 ('desk',2,'interrupted',7,8),('term',1,'inProgress',{now},NULL);
             """),
            ("sqlite/codex.db", f"""
             CREATE TABLE active_chat_turns (thread_id, observed_at_ms);
             INSERT INTO active_chat_turns VALUES ('desk',{now * 1000});
             """)
        ]:
            with sqlite3.connect(self.home / file) as db:
                db.executescript(sql)
            db.close()
        active, = desktop_jobs(self.home)
        self.assertEqual((active["sessionID"], active["status"]), ("desk", "busy"))
        with sqlite3.connect(self.home / "sqlite/codex.db") as db:
            db.execute("DELETE FROM active_chat_turns")
        db.close()
        ended, = desktop_jobs(self.home)
        self.assertEqual((ended["number"], ended["endStatus"]), (active["number"], "stopped"))

    def test_cloud_follows_only_durable_events_across_files(self):
        root = self.home / datetime.date.today().strftime("%Y/%m/%d")
        root.mkdir(parents=True)
        manager = root / "codex-desktop-manager.log"
        notify = root / "codex-desktop-notify.log"
        cloud = CloudEvents(self.home)
        sid = "12345678-0000-7000-8000-0123456789ab"

        def emit(path, seconds, message):
            stamp = datetime.datetime.fromtimestamp(time.time() - seconds, datetime.timezone.utc)
            with path.open("a") as f:
                f.write(stamp.strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z info " + message + "\n")

        emit(manager, 400, "Conversation created conversationId=" + sid + ' environmentIds=["local"] vmEvent=thread_created vmProduct=unknown')
        emit(manager, 399, "response_routed conversationId=" + sid + " errorCode=null method=turn/start ok")
        self.assertEqual(cloud.read(), [])
        emit(manager, 350, "maybe_resume_started conversationId=" + sid + " hostId=durable vmEvent=thread_resume_requested")
        emit(manager, 349, "maybe_resume_success conversationId=" + sid + " latestTurnStatus=inProgress")
        self.assertEqual(cloud.read(), [])  # Stale activity must not become a completion.
        emit(manager, 9, "response_routed conversationId=" + sid + " errorCode=null method=turn/addUserMessage ok")
        active, = cloud.read()
        self.assertEqual(active["status"], "busy")
        emit(notify, 5, "[desktop-notifications] received turn-complete conversationId=" + sid)
        done, = cloud.read()
        self.assertEqual((done["number"], done["endStatus"]), (active["number"], "done"))
        emit(notify, 3, "[desktop-notifications] received turn-complete conversationId=" + sid)
        self.assertEqual(cloud.read(), [done])
        emit(manager, 1, "Sending turn interrupt hostId=durable threadId=" + sid)
        self.assertEqual(cloud.read()[0]["status"], "stopped")
