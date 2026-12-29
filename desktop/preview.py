"""Serve only the public storyboard and a read-only, redacted task snapshot."""
import argparse
import http.server
import json
import re
import threading
import webbrowser
from pathlib import Path
from urllib.parse import urlsplit

from desk_event import ROOT, SOURCES
from codex_feed import NAMES, read_source

PUBLIC = Path(__file__).resolve().parents[1]
ASSETS = {"index.html", "style.css", "room.svg", "story.js", "rig.js", "pose-player.js",
          "motion.js", "library.js", "desktop/Music/rain.mp3", "desktop/Music/soda.mp3",
          "desktop/Hei/taskball.png", "desktop/Music/tracks.json", "desktop/Music/window.mp3"}
ASSETS.update("stickers/" + p.name for p in (PUBLIC / "stickers").iterdir()
              if p.suffix in (".png", ".js", ".gif") and not p.is_symlink())


cloud_lock = threading.Lock()


def connections():
    with cloud_lock:
        return [read_source(source) for source in NAMES]


def snapshot(feeds=()):
    path = ROOT / "desk.json"
    jobs = list(json.loads(path.read_text(encoding="utf-8")).values()) if path.exists() else []
    live = [j for feed in feeds for j in feed["jobs"]]
    desktop = {j["sessionID"] for j in live if j["source"] == "desktop"}
    rows = []
    for job in jobs + live:
        if job.get("source") == "codex" and job.get("sessionID") in desktop:
            continue
        source = job.get("source", "trae" if job.get("accountID") or not job.get("sessionID") else "legacy")
        if source not in SOURCES and source not in NAMES and source not in ("trae", "legacy"):
            source = "custom"
        if job["status"] in ("busy", "done", "stopped"):
            rows.append(dict(number=int(job["number"]), source=source, status=job["status"],
                             endedAt=job.get("endedAt", 0), endStatus=job.get("endStatus")))
    return rows


class Preview(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get("Host") not in (f"127.0.0.1:{self.server.server_port}",
                                           f"localhost:{self.server.server_port}"):
            return self.send_error(403)
        asset = urlsplit(self.path).path[1:] or "index.html"
        if asset == "api/tasks":
            if self.headers.get("X-DutyCat") != "preview":
                return self.send_error(403)
            try:
                if urlsplit(self.path).query == "auto":
                    feeds = connections()
                    status = {f["source"]: f.get("error", "已连接") for f in feeds}
                    data = json.dumps(dict(rows=snapshot(feeds), connections=status)).encode()
                else:
                    data = json.dumps(snapshot()).encode()
            except (ValueError, OSError, KeyError, AttributeError, TypeError):
                return self.send_error(503)
            mime = "application/json"
        elif asset in ASSETS:
            data = (PUBLIC / asset).read_bytes()
            mime = {".js": "text/javascript", ".html": "text/html", ".css": "text/css",
                    ".json": "application/json", ".svg": "image/svg+xml", ".png": "image/png",
                    ".gif": "image/gif", ".mp3": "audio/mpeg"}[Path(asset).suffix]
        else:
            return self.send_error(404)
        # Safari probes audio resources with a two-byte range before playback.
        span = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        if mime == "audio/mpeg" and span:
            size = len(data)
            start, end = int(span[1]), min(int(span[2] or size - 1), size - 1)
            if start > end:
                return self.send_error(416)
            data = data[start:end + 1]
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        else:
            self.send_response(200)
        if mime == "audio/mpeg":
            self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store" if asset == "api/tasks" else "no-cache")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_request(self, code="-", size="-"):
        if urlsplit(getattr(self, "path", "")).path != "/api/tasks" or code != 200:
            super().log_request(code, size)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument("--open", action="store_true")
    args = parser.parse_args()
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), Preview)
    print(f"DutyCat http://127.0.0.1:{server.server_port}/", flush=True)
    if args.open:
        webbrowser.open(f"http://127.0.0.1:{server.server_port}/#live")
    server.serve_forever()
