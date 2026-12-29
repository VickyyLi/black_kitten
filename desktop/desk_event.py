"""Local hook receiver and command wrapper. Requires only Python 3."""
import argparse
import contextlib
import hashlib
import json
import os
import pathlib
import shlex
import signal
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = pathlib.Path.home() / "Library/Application Support/DutyCat"
SOURCES = {"codex": "Codex", "claude": "Claude Code", "agy": "Antigravity",
           "gemini": "Gemini CLI", "custom": "本地任务"}


@contextlib.contextmanager
def locked_desk():
    # Shared with the original TRAE log reader.
    ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)
    with (ROOT / ".lock").open("a+b") as lock:
        if os.name == "nt":
            import msvcrt
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_LOCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX)
        yield ROOT / "desk.json"


def key_for(source, sid):
    # Keep the original key for untagged hooks and TRAE.
    name = source + "\0" + sid if source else sid
    return hashlib.sha256(name.encode()).hexdigest()[:20]


def record(event, source=None, show_prompt=False, label=None, wrapped=False):
    sid = event.get("session_id") or event.get("thread-id")
    name = event.get("hook_event_name") or event.get("type")
    parent = event.get("parent_session_id") or event.get("parent_chat_session_id")
    if name in ("SubagentStart", "SubagentStop"):
        parent, sid = sid, event.get("agent_id")
    if not isinstance(sid, str) or not sid:
        return
    if name in ("UserPromptSubmit", "BeforeAgent", "SubagentStart"):
        status = "busy"
    elif name in ("Stop", "AfterAgent", "SubagentStop", "agent-turn-complete"):
        status = "done"
    elif name == "Notification" and event.get("notification_type") == "idle_prompt":
        status = "done"
    elif name in ("Interrupt", "StopFailure", "SessionEnd"):
        status = "stopped"
    else:
        return

    key = key_for(source, sid)
    with locked_desk() as path:
        db = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
        old = db.get(key, {})
        if name == "SessionEnd" and old.get("status") != "busy":
            return
        prompt = " ".join(str(event.get("prompt") or "").split())[:20] if show_prompt or not source else ""
        fallback = SOURCES[source] if source else pathlib.Path(event.get("cwd") or "会话").name
        title = old.get("label") or prompt or fallback
        if status == "busy" and not old.get("named") and prompt:
            title = prompt
        number = old.get("number") or (1 + max((x["number"] for x in db.values()), default=0))
        job = db[key] = dict(old, label=label or title, sessionID=sid, number=number,
                             status=status, updated=time.time(), named=bool(old.get("named") or status == "busy"))
        if source:
            job["source"] = source
            job["wrapped"] = wrapped
        if isinstance(parent, str) and parent and parent != sid:
            job["parentSessionID"] = parent
            ancestor = db.get(key_for(source, parent))
            if ancestor:
                ancestor["sessionID"] = parent
        if status != "busy" and old.get("status") not in ("done", "stopped"):
            job.update(endedAt=job["updated"], endStatus=status)
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=ROOT, delete=False) as tmp:
            json.dump(db, tmp, ensure_ascii=False)
        os.replace(tmp.name, path)


HOOKS = {
    "codex": ("UserPromptSubmit", "Stop", "Interrupt", "SessionEnd"),
    "claude": ("UserPromptSubmit", "Stop", "SessionEnd"),
    "gemini": ("BeforeAgent", "AfterAgent", "SessionEnd"),
}


def hook_config(source, show_prompt):
    command = [sys.executable, str(pathlib.Path(__file__).resolve()), "--source", source]
    if show_prompt:
        command.append("--show-prompt")
    line = subprocess.list2cmdline(command) if os.name == "nt" else shlex.join(command)
    return {"hooks": {name: [{"hooks": [{"type": "command", "command": line}]}]
                      for name in HOOKS[source]}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", choices=SOURCES)
    parser.add_argument("--show-prompt", action="store_true", help="store first 20 prompt characters")
    parser.add_argument("--print-hooks", action="store_true", help="print JSON for manual config merging")
    parser.add_argument("--label", help="short task title")
    parser.add_argument("--run", nargs=argparse.REMAINDER, metavar="COMMAND")
    args = parser.parse_args()

    if args.print_hooks:
        if args.source not in HOOKS or args.run is not None:
            parser.error("--print-hooks requires --source codex, claude or gemini")
        print(json.dumps(hook_config(args.source, args.show_prompt), indent=2, ensure_ascii=False))
        return

    def emit(event):
        try:
            record(event, args.source, args.show_prompt, args.label, args.run is not None)
        except (ValueError, OSError, KeyError, TypeError):
            # A damaged local state file should never prevent the actual tool running.
            print("DutyCat: cannot update task state", file=sys.stderr)

    if args.run is None:
        try:
            event = json.load(sys.stdin)
        except ValueError:
            return
        if isinstance(event, dict):
            emit(event)
        return
    if not args.run or not args.source:
        parser.error("--run requires --source and a command")
    sid = str(uuid.uuid4())
    emit(dict(session_id=sid, hook_event_name="UserPromptSubmit"))
    code = 1
    try:
        child = subprocess.Popen(args.run)
        # Ctrl-C is delivered to the whole foreground process group. Let an
        # interactive CLI handle it without killing a still-running session.
        def forward(signum, frame):
            if child.poll() is None:
                child.send_signal(signum)

        signal.signal(signal.SIGTERM, forward)
        while True:
            try:
                code = child.wait()
                break
            except KeyboardInterrupt:
                continue
    except OSError as error:
        print(error, file=sys.stderr)
        code = 127
    finally:
        emit(dict(session_id=sid, hook_event_name="Stop" if code == 0 else "Interrupt"))
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    sys.exit(main())
