"""Read task metadata only. Never subscribe to or resume a Codex conversation."""
import contextlib
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import threading
import time

HOME = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex"))
NAMES = {"desktop": "Codex 桌面版", "cloud": "Codex 云端"}
STATUSES = {"inProgress": "busy", "completed": "done", "failed": "stopped", "interrupted": "stopped"}


def job(source, sid, status, stamp):
    # Reserve the high range for read-only jobs. Keep identifiers stable across restarts.
    digest = hashlib.sha256((source + sid).encode()).hexdigest()
    row = dict(number=1000000 + int(digest[:10], 16), source=source, sessionID=sid,
               label=NAMES[source], status=status, updated=stamp)
    if status != "busy":
        row.update(endedAt=stamp, endStatus=status)
    return row


def desktop_jobs(home=HOME):
    history, state = home / "thread_history_1.sqlite", home / "state_5.sqlite"
    catalog = home / "sqlite/codex.db"
    if not history.is_file() or not state.is_file() or not catalog.is_file():
        raise FileNotFoundError("未找到桌面会话库")
    # Open all databases read-only, including their live WAL. Never select titles or messages.
    with contextlib.closing(sqlite3.connect(history.as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
        db.execute("ATTACH DATABASE ? AS app", (state.as_uri() + "?mode=ro",))
        db.execute("ATTACH DATABASE ? AS client", (catalog.as_uri() + "?mode=ro",))
        # The desktop app can mark a turn active before its history projection catches up.
        rows = db.execute("""
            SELECT t.id, r.status, r.started_at, r.completed_at, a.observed_at_ms
            FROM app.threads t
            LEFT JOIN client.active_chat_turns a ON a.thread_id = t.id
            LEFT JOIN thread_turns r ON r.thread_id = t.id AND r.rollout_ordinal = (
                SELECT max(x.rollout_ordinal) FROM thread_turns x WHERE x.thread_id = t.id)
            WHERE t.originator = 'Codex Desktop' AND t.archived = 0 AND t.updated_at >= ?
        """, (time.time() - 86400,))
        result = []
        for sid, status, started, ended, active in rows:
            if active is not None:
                result.append(job("desktop", sid, "busy", active / 1000))
            elif started is not None:
                result.append(job("desktop", sid, STATUSES[status], ended or started))
        return result


# The desktop client's "Work in Cloud" conversations use the durable host.
# They are distinct from the legacy tasks returned by "codex cloud list".
class CloudEvents:
    def __init__(self, root):
        self.root = root
        self.offsets = {}
        self.known = set()
        self.latest = {}
        self.changed = {}

    @staticmethod
    def event(line):
        # Only project routing and lifecycle metadata. For progress events the
        # thread ID is at the end of the line, after the variable-length text.
        cloud_host = b"hostId=durable " in line or b"cloudFollowUp=true " in line or (
            b"vmEvent=thread_created " in line and b'environmentIds=["ccarenv_' in line)
        if b"Reasoning summary item completed " in line[:110]:
            cloud_host = False
            fields = line[-140:]
            status = "busy"
        elif cloud_host:
            fields = line
            status = "stopped" if b"Sending turn interrupt " in line else None
        elif b"maybe_resume_success " in line:
            fields = line
            match = re.search(rb" latestTurnStatus=(\w+)", line)
            status = STATUSES.get(match[1].decode()) if match else None
            if status == "done":
                status = "resumed"
        elif b"response_routed " in line and b" errorCode=null " in line and b" method=turn/" in line:
            fields = line
            if b" method=turn/interrupt " in line:
                status = "stopped"
            elif b" method=turn/start " in line or b" method=turn/addUserMessage " in line:
                status = "busy"
            else:
                return
        elif b"[desktop-notifications] received turn-complete " in line:
            fields = line
            status = "done"
        else:
            return
        match = re.search(rb" (?:conversationId|threadId)=([a-f0-9-]{36})\b", fields)
        if not match:
            return
        stamp = datetime.datetime.fromisoformat(line[:24].decode().replace("Z", "+00:00")).timestamp()
        return stamp, match[1].decode(), cloud_host, status

    def read(self):
        today = datetime.date.today()
        paths = []
        for day in (today - datetime.timedelta(days=1), today):
            paths.extend((self.root / day.strftime("%Y/%m/%d")).glob("codex-desktop-*.log"))
        if not paths:
            raise FileNotFoundError("未找到桌面版云端日志")
        events = []
        for path in paths:
            size = path.stat().st_size
            offset = self.offsets.get(path, 0)
            if size == offset:
                continue
            with path.open("rb") as f:
                if size < offset:
                    offset = 0
                f.seek(offset)
                for line in f:
                    if not line.endswith(b"\n"):
                        break
                    offset = f.tell()
                    event = self.event(line)
                    if event:
                        events.append(event)
                self.offsets[path] = offset
        # Notifications and lifecycle events arrive in different log files.
        for stamp, sid, cloud_host, status in sorted(events, key=lambda e: e[0]):
            if cloud_host:
                self.known.add(sid)
            if not status or sid not in self.known or stamp < self.latest.get(sid, 0):
                continue
            old = self.changed.get(sid, {}).get("status")
            if status == "resumed":
                # Opening an already completed chat must not award another stamp.
                if old != "busy":
                    continue
                status = "done"
            self.latest[sid] = stamp
            if status != old:
                self.changed[sid] = job("cloud", sid, status, stamp)
        # A missing completion notification is not evidence of success. Withdraw
        # stale activity without stamping the task, and resume on the next event.
        now = time.time()
        return [row for sid, row in self.changed.items()
                if now - self.latest[sid] < (180 if row["status"] == "busy" else 1800)]


cloud = CloudEvents(Path.home() / "Library/Logs/com.openai.codex")


def read_source(source):
    try:
        rows = desktop_jobs() if source == "desktop" else cloud.read()
    except FileNotFoundError as error:
        return dict(source=source, error=str(error), jobs=[])
    except sqlite3.Error:
        return dict(source=source, error="桌面会话库读取失败", jobs=[])
    except OSError:
        return dict(source=source, error="无法读取本机任务状态", jobs=[])
    except (KeyError, TypeError, AttributeError, ValueError):
        return dict(source=source, error="无法识别任务数据", jobs=[])
    return dict(source=source, jobs=rows)


def follow(sources):
    previous = {}
    while True:
        for source in sources:
            snapshot = read_source(source)
            if snapshot != previous.get(source):
                print(json.dumps(snapshot), flush=True)
                previous[source] = snapshot
        time.sleep(1)


if __name__ == "__main__":
    threading.Thread(target=follow, args=(sys.argv[1:],), daemon=True).start()
    # The parent closes this pipe on exit or when the source selection changes.
    sys.stdin.read()
