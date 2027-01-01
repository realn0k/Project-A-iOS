"""Stand-in for Project A on Windows, used by the exchange test (ScreensTests.testSync).

It speaks the protocol from docs/FORMATS.md: python3 tools/fake_pc.py [port]
Paths under /test/ are for the test itself: reset, change, last.
"""
import base64
import datetime
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CODE = "482153"
FILES = ["visits.txt", "protein.txt", "strength.txt", "weight.txt", "settings.txt", "profile.txt", "programs.txt", "food.txt",
         "supplements.txt", "supp_log.txt", "workouts.txt", "custom_exercises.txt", "daily.txt"]


def task(task_id, title, clock="-"):
    """A row of daily.txt: a task for every day, starting a week ago."""
    start = datetime.date.today() - datetime.timedelta(days=7)
    name = base64.b64encode(title.encode()).decode()
    return f"T.{task_id}.{start}\t{int(time.time() * 1000)}\t127|-|{clock}|3|2|0|{name}|0"


class Computer:
    def __init__(self):
        self.reset()

    def reset(self):
        self.stamp = 100
        self.last = ""
        self.files = {name: [] for name in FILES}
        today = datetime.date.today()
        self.files["daily.txt"] = [task("a1b2c3d4e5f6", "Позвонить в банк", "23:40")]
        self.files["weight.txt"] = [f"{today - datetime.timedelta(days=d)}\t{80 - d / 10:g}" for d in (14, 7, 1)]
        self.files["visits.txt"] = [str(today - datetime.timedelta(days=d)) for d in (5, 3, 1)]
        self.files["profile.txt"] = ["goal=mass", "height=181", "sex=m", "weight=79.9"]

    def backup(self):
        out = ["PROJECTA-BACKUP 1", "@@META source=windows", "@@META app=5.5", "@@META device=TEST-PC", f"@@META stamp={self.stamp}",
               f"@@META created={datetime.datetime.now():%Y-%m-%d %H:%M}"]
        for name in FILES:
            out += [f"@@FILE {name}"] + self.files[name]
        return "\n".join(out) + "\n"

    def take(self, text):
        """What the phone sent. Tasks are merged by their time marks, other changed files are replaced."""
        lines = text.split("\n")
        if not lines[0].startswith("PROJECTA-BACKUP"):
            return False
        meta, files, name = {}, {}, None
        for line in lines[1:]:
            if line.startswith("@@META "):
                key, _, value = line[7:].partition("=")
                meta[key] = value
            elif line.startswith("@@FILE "):
                name = line[7:].strip()
                files[name] = []
            elif name and line:
                files[name].append(line)
        for name in meta.get("changed", "").split(","):
            if name == "daily.txt":
                rows = {}
                for line in self.files[name] + files.get(name, []):
                    key, stamp, _ = line.split("\t", 2)
                    if key not in rows or int(stamp) >= int(rows[key].split("\t")[1]):
                        rows[key] = line
                self.files[name] = sorted(rows.values())
            elif name in files:
                self.files[name] = files[name]
        self.stamp += 1
        self.last = text
        return True


pc = Computer()


class Handler(BaseHTTPRequestHandler):
    def answer(self, code, text="", kind="text/plain; charset=utf-8"):
        body = text.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def allowed(self):
        if self.headers.get("X-ProjectA-Code") == CODE:
            return True
        self.answer(401)
        return False

    def do_GET(self):
        if self.path == "/test/reset":
            pc.reset()
            self.answer(200, "ok")
        elif self.path == "/test/change":
            pc.files["daily.txt"].append(task("0f1e2d3c4b5a", "Обновить антивирус"))
            pc.stamp += 1
            self.answer(200, "ok")
        elif self.path == "/test/last":
            self.answer(200, pc.last)
        elif self.path == "/pa/hello":
            self.answer(200, f"PROJECTA 1\nname=TEST-PC\napp=5.5\nchanged=\npush=0\nupdate=\nbuild=\nstamp={pc.stamp}\nauto=1\n")
        elif not self.allowed():
            pass
        elif self.path == "/pa/data":
            self.answer(200, pc.backup())
        else:
            self.answer(404)

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        if not self.allowed():
            pass
        elif self.path == "/pa/data" and self.headers.get("X-ProjectA-Device") == "iPhone" and pc.take(body):
            self.answer(200, f"ok=1\nstamp={pc.stamp}\n")
        else:
            self.answer(400)

    def log_message(self, text, *args):
        print(time.strftime("%H:%M:%S"), text % args, flush=True)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 47800
    print("Listening on port", port, flush=True)
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
