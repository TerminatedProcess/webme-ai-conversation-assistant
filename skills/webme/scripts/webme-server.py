#!/usr/bin/env python3
"""webme action server: lets the file:// index page change the open lists on disk.

Listens on 127.0.0.1 only (port $WEBME_PORT, default 7317 + uid % 1000). Every request that
changes anything must carry the token from ~/webme/.server-token; make-index.sh
writes that token into the index page, which a remote website can't read.

  GET  /ping                                         → {"ok": true, "id": <script path:mtime>}
  POST /quit      {token}                            → stop (make-index.sh replaces an outdated server)
  POST /seen      {token, list}                      → an index page for `list` is open (sent on every load)
  POST /bye       {token, list}                      → that index page is closing
  GET  /live?list=<path>                             → {"live": bool}: index seen in the last LIVE seconds

`webme-server.py --live <list>` exits 0 when that index is open, so the hook doesn't open a second one.
  POST /autoopen  {token, list, path, on: bool}      → add/remove path in <key>.noauto.txt
  POST /delete    {token, list, path}                → drop path from the lists, delete the file

`list` must be an open list in ~/webme/.open/, and `path` a line on it.
Started by make-index.sh when it is down or outdated (`webme-server.py --check`).
Python 3 standard library only.
"""
import json, os, secrets, socket, subprocess, sys, tempfile, threading, time
import urllib.parse, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HOME = Path.home() / "webme"
OPEN = HOME / ".open"
TOKEN_FILE = HOME / ".server-token"
MAKE_INDEX = Path(__file__).with_name("make-index.sh")
PORT = int(os.environ.get("WEBME_PORT", str(7317 + os.getuid() % 1000)))
LOCK = threading.Lock()  # one change at a time: every change rewrites whole list files
TOKEN = ""
# Identity of this code: a plugin update (new cache dir) or a dev edit (new mtime) changes it.
ME = Path(__file__).resolve()
ID = f"{ME}:{ME.stat().st_mtime_ns}"
SRV = None
SEEN = {}  # open-list path → last time its index page loaded
LIVE = 75  # the index reloads every 15 s; a hidden tab may be throttled to ~1 reload a minute


def token():
    """Stable across restarts, so index pages already built keep working. Owner-only."""
    HOME.mkdir(parents=True, exist_ok=True)
    try:
        fd = os.open(TOKEN_FILE, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(secrets.token_hex(16))
    except FileExistsError:
        pass
    t = TOKEN_FILE.read_text().strip()
    if len(t) < 32:
        sys.exit("webme-server: bad token file " + str(TOKEN_FILE))
    return t


def lines(p):
    try:
        return [l for l in p.read_text().splitlines() if l]
    except FileNotFoundError:
        return []


def write(p, ls):
    fd, tmp = tempfile.mkstemp(dir=p.parent, prefix=p.name + ".")
    with os.fdopen(fd, "w") as f:
        f.write("".join(l + "\n" for l in ls))
    os.replace(tmp, p)


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        if u.path == "/ping":
            return self.reply(200, {"ok": True, "id": ID})
        if u.path == "/live":
            lst = urllib.parse.parse_qs(u.query).get("list", [""])[0]
            return self.reply(200, {"live": time.time() - SEEN.get(lst, 0) < LIVE})
        self.reply(404, {"error": "not found"})

    def do_POST(self):
        try:
            n = int(self.headers.get("Content-Length", 0))
            if not 0 <= n <= 8192:
                return self.reply(413, {"error": "bad length"})
            d = json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            return self.reply(400, {"error": "bad json"})
        t = d.get("token") if isinstance(d, dict) else None
        if not isinstance(t, str) or not t.isascii() or not secrets.compare_digest(t, TOKEN):
            return self.reply(403, {"error": "bad token"})
        if self.path == "/quit":
            self.reply(200, {"ok": True})
            return threading.Thread(target=SRV.shutdown, daemon=True).start()
        if self.path in ("/seen", "/bye"):
            lst = str(d.get("list", ""))
            if self.path == "/seen":
                SEEN[lst] = time.time()
            else:
                SEEN.pop(lst, None)
            return self.reply(200, {"ok": True})
        try:
            with LOCK:
                self.change(d)
        except Exception as e:  # never leave the client without a reply
            self.reply(500, {"error": type(e).__name__})

    def change(self, d):
        lst = Path(str(d.get("list", ""))).resolve()
        if lst.parent != OPEN.resolve() or lst.suffix != ".txt" or lst.name.endswith(".noauto.txt") or not lst.is_file():
            return self.reply(400, {"error": "not an open list"})
        page = str(d.get("path", ""))
        if page not in lines(lst):
            return self.reply(404, {"error": "page is not on this list"})
        noauto = lst.with_name(lst.stem + ".noauto.txt")
        na = lines(noauto)

        if self.path == "/autoopen":
            na = [l for l in na if l != page] + ([] if d.get("on") else [page])
            write(noauto, na)
        elif self.path == "/delete":
            write(lst, [l for l in lines(lst) if l != page])
            if page in na:
                write(noauto, [l for l in na if l != page])
            p = Path(page)
            if p.suffix == ".html" and p.resolve().parent == HOME.resolve() and p.is_file():  # only pages in ~/webme
                p.unlink()
        else:
            return self.reply(404, {"error": "not found"})

        try:
            subprocess.run(["bash", str(MAKE_INDEX), str(lst)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
        except subprocess.TimeoutExpired:
            pass  # the change is saved; the index catches up on its next rebuild
        self.reply(200, {"ok": True})


def port_open():
    try:
        socket.create_connection(("127.0.0.1", PORT), timeout=0.5).close()
        return True
    except OSError:
        return False


def check():
    """Exit 0: a server of this exact code is running (or a foreign app holds the port; leave it).
    Exit 1: none running (an outdated one is asked to quit first), so the caller starts this one."""
    base = f"http://127.0.0.1:{PORT}"
    try:
        with urllib.request.urlopen(base + "/ping", timeout=1) as r:
            got = json.load(r)
    except Exception:
        sys.exit(0 if port_open() else 1)
    if not isinstance(got, dict) or "ok" not in got:
        sys.exit(0)  # not ours
    if got.get("id") == ID:
        sys.exit(0)
    try:
        body = json.dumps({"token": TOKEN_FILE.read_text().strip()}).encode()
        urllib.request.urlopen(urllib.request.Request(base + "/quit", body, method="POST"), timeout=1).close()
    except Exception:
        sys.exit(0)  # pre-/quit server: can't replace it, keep using it
    for _ in range(30):
        if not port_open():
            sys.exit(1)
        time.sleep(0.1)
    sys.exit(0)


def live(lst):
    """Exit 0 when the index page for this open list is open in a browser right now."""
    q = urllib.parse.urlencode({"list": lst})
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/live?{q}", timeout=1) as r:
            sys.exit(0 if json.load(r).get("live") is True else 1)
    except Exception:
        sys.exit(1)


if __name__ == "__main__":
    if sys.argv[1:] == ["--check"]:
        check()
    if len(sys.argv) == 3 and sys.argv[1] == "--live":
        live(sys.argv[2])
    os.umask(0o077)
    try:
        SRV = ThreadingHTTPServer(("127.0.0.1", PORT), H)
    except OSError:
        sys.exit(0)  # already running (or the port is taken)
    TOKEN = token()  # after the bind: only the server that won the port creates it
    SRV.serve_forever()
    SRV.server_close()
