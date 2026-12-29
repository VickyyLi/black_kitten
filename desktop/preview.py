"""Serve only the public storyboard and a read-only, redacted task snapshot."""
import argparse
import http.server
import json
from pathlib import Path
from urllib.parse import urlsplit

from desk_event import ROOT, SOURCES

PUBLIC = Path(__file__).resolve().parents[1]
ASSETS = {"index.html", "style.css", "room.svg", "story.js", "rig.js", "pose-player.js",
          "motion.js", "desktop/Hei/taskball.png", "desktop/Music/tracks.json"}
ASSETS.update("stickers/" + p.name for p in (PUBLIC / "stickers").iterdir()
              if p.suffix in (".png", ".js", ".gif") and not p.is_symlink())


def snapshot():
    path = ROOT / "desk.json"
    if not path.exists():
        return []
    rows = []
    for job in json.loads(path.read_text(encoding="utf-8")).values():
        source = job.get("source", "trae" if job.get("accountID") or not job.get("sessionID") else "legacy")
        if source not in SOURCES and source not in ("trae", "legacy"):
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
                data = json.dumps(snapshot()).encode()
            except (ValueError, OSError, KeyError, AttributeError, TypeError):
                return self.send_error(503)
            mime = "application/json"
        elif asset in ASSETS:
            data = (PUBLIC / asset).read_bytes()
            mime = {".js": "text/javascript", ".html": "text/html", ".css": "text/css",
                    ".json": "application/json", ".svg": "image/svg+xml", ".png": "image/png",
                    ".gif": "image/gif"}[Path(asset).suffix]
        else:
            return self.send_error(404)
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store" if asset == "api/tasks" else "no-cache")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_request(self, code="-", size="-"):
        if getattr(self, "path", None) != "/api/tasks" or code != 200:
            super().log_request(code, size)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8000)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", parser.parse_args().port), Preview)
    print(f"DutyCat http://127.0.0.1:{server.server_port}/", flush=True)
    server.serve_forever()
