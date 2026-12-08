#!/usr/bin/env python3
"""Remote shell over a private fast channel, for machines where Claude can't run.

A dumb script ("serve") runs on the remote machine. It polls a private control room, runs only commands signed
with the hub's private key, and posts back the exit code and output. An agent on the hub drives it with "run",
like a terminal with a few seconds of lag. No Claude runs on the remote machine.

    rsh.py keygen [--dir D]                  hub: make the signing key pair (private key never leaves the hub)
    rsh.py serve                             remote machine: poll, verify, run, report (run it in tmux)
    rsh.py run [opts] -- <command...>        hub: run one command remotely, print its output, exit with its code
    rsh.py run [opts] -                      hub: same, command text read from stdin (multi-line scripts)
    rsh.py status                            hub: is the worker online, what ran last
    rsh.py stop                              hub: tell the worker to exit (signed)

Environment (both sides):
    RSH_WORKER   worker ID, e.g. rsh-cluster-a ([A-Za-z0-9_-]+)
    RSH_REPO     owner/name of the PRIVATE repo holding the control room (issue titled "rsh <worker-id>")
    GH_TOKEN     token for RSH_REPO (Issues read/write); else ~/.config/agentic/gh-token; else the gh CLI is used
Remote side:
    RSH_PUBKEY   hub public key (default ~/.config/agentic/rsh-hub.pub)
    RSH_ALLOW    optional allowlist file (default ~/.config/agentic/rsh-allow); if present, commands run without a
                 shell and must fully match one regex per line
    RSH_WORKDIR  working directory for commands (default: home)
    RSH_MAX_TIMEOUT  longest allowed command, seconds (default 600)
Hub side:
    RSH_KEY      hub private key (default ~/.config/agentic/rsh-hub.key)

Needs only Python 3.6+ (standard library) and the openssl command line tool; no root, any CPU architecture.
"""
import base64
import gzip
import json
import os
import re
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

VERSION = 1
CONF = os.path.expanduser("~/.config/agentic")
STATE_ROOT = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "agentic-rsh")
REPLAY_WINDOW = 600          # seconds a signed command stays valid (clock skew + polling lag)
MAX_OUT = 16000              # characters kept per stream in the reply (head + tail); full output stays in a file
PREVIEW = 1500               # characters per stream shown in the human-readable part of a reply
CMD_RE = re.compile(r"^rsh-cmd: ([A-Za-z0-9+/=]+) ([A-Za-z0-9+/=]+)\s*$", re.M)
RES_RE = re.compile(r"^rsh-res: ([A-Za-z0-9+/=]+)\s*$", re.M)


def die(msg, code=2):
    sys.stderr.write("rsh: %s\n" % msg)
    sys.exit(code)


def env(name, default=None, required=False):
    v = os.environ.get(name, default)
    if required and not v:
        die("set %s" % name)
    return v


def worker_id():
    w = env("RSH_WORKER", required=True)
    if not re.match(r"^[A-Za-z0-9_-]+$", w):
        die("RSH_WORKER may contain only letters, digits, _ and -")
    return w


# ---------------------------------------------------------------- transport: one GitHub issue per worker (REST)

class GitHub(object):
    def __init__(self, repo):
        if not re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", repo or ""):
            die("RSH_REPO must be owner/name")
        self.repo = repo
        self.token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
        tf = os.path.join(CONF, "gh-token")
        if not self.token and os.path.exists(tf):
            with open(tf) as f:
                self.token = f.read().strip()
        if not self.token and not shutil.which("gh"):
            die("no token (GH_TOKEN or ~/.config/agentic/gh-token) and no gh CLI")

    def api(self, method, path, body=None):
        if self.token:
            data = json.dumps(body).encode() if body is not None else None
            req = urllib.request.Request("https://api.github.com/" + path, data=data, method=method, headers={
                "Authorization": "Bearer " + self.token, "Accept": "application/vnd.github+json",
                "User-Agent": "agentic-rsh", "Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(req, timeout=30) as r:
                    raw = r.read()
            except urllib.error.HTTPError as e:
                raise IOError("GitHub %s %s: HTTP %s %s" % (method, path.split("?")[0], e.code, e.read()[:200]))
            return json.loads(raw.decode()) if raw else None
        cmd = ["gh", "api", "-X", method, path]
        if body is not None:
            cmd += ["--input", "-"]
        p = subprocess.run(cmd, input=json.dumps(body).encode() if body is not None else None,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if p.returncode:
            raise IOError("gh api %s %s: %s" % (method, path.split("?")[0], p.stderr.decode()[:300]))
        return json.loads(p.stdout.decode()) if p.stdout.strip() else None

    def room(self, wid, create):
        """Issue number of the worker's control room, titled "rsh <worker-id>"."""
        title = "rsh " + wid
        for page in range(1, 6):
            items = self.api("GET", "repos/%s/issues?state=all&per_page=100&page=%d" % (self.repo, page))
            for it in items:
                if it.get("title") == title and "pull_request" not in it:
                    if it.get("state") != "open" and create:
                        self.api("PATCH", "repos/%s/issues/%d" % (self.repo, it["number"]), {"state": "open"})
                    return it["number"]
            if len(items) < 100:
                break
        if not create:
            die("no control room '%s' in %s yet: start the worker first" % (title, self.repo))
        it = self.api("POST", "repos/%s/issues" % self.repo, {"title": title, "body": (
            "Control room of remote-shell worker `%s`. Only commands signed with the hub key run; everything else "
            "is ignored. Anyone with write access here can read the output. Do not post secrets." % wid)})
        return it["number"]

    def comments_after(self, issue, after_id, since_iso):
        out = []
        for page in range(1, 11):
            items = self.api("GET", "repos/%s/issues/%d/comments?since=%s&per_page=100&page=%d"
                             % (self.repo, issue, since_iso, page))
            out += [c for c in items if c["id"] > after_id]
            if len(items) < 100:
                break
        return sorted(out, key=lambda c: c["id"])

    def post(self, issue, body):
        return self.api("POST", "repos/%s/issues/%d/comments" % (self.repo, issue), {"body": body})


def iso(t):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


def parse_iso(s):
    import calendar
    return calendar.timegm(time.strptime(s, "%Y-%m-%dT%H:%M:%SZ"))


# ---------------------------------------------------------------- signatures (openssl, RSA SHA-256)

def openssl(args, data):
    p = subprocess.run(["openssl"] + args, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return p.returncode, p.stdout


def sign(keyfile, data):
    rc, sig = openssl(["dgst", "-sha256", "-sign", keyfile], data)
    if rc:
        die("signing failed (is RSH_KEY a private key?)")
    return sig


def verify(pubfile, data, sig):
    fd, path = tempfile.mkstemp()
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(sig)
        rc, _ = openssl(["dgst", "-sha256", "-verify", pubfile, "-signature", path], data)
        return rc == 0
    finally:
        os.unlink(path)


def b64(b):
    return base64.b64encode(b).decode()


# ---------------------------------------------------------------- remote side

class Worker(object):
    def __init__(self):
        self.id = worker_id()
        self.gh = GitHub(env("RSH_REPO", required=True))
        self.pub = os.path.expanduser(env("RSH_PUBKEY", os.path.join(CONF, "rsh-hub.pub")))
        if not os.path.exists(self.pub):
            die("hub public key not found at %s" % self.pub)
        rc, _ = openssl(["pkey", "-pubin", "-in", self.pub, "-noout"], b"")
        if rc:
            die("%s is not a public key (or openssl is missing)" % self.pub)
        self.allow = None
        af = os.path.expanduser(env("RSH_ALLOW", os.path.join(CONF, "rsh-allow")))
        if os.path.exists(af):
            with open(af) as f:
                self.allow = [re.compile(l.strip()) for l in f if l.strip() and not l.startswith("#")]
        self.workdir = os.path.expanduser(env("RSH_WORKDIR", "~"))
        self.max_timeout = int(env("RSH_MAX_TIMEOUT", "600"))
        self.state_dir = os.path.join(STATE_ROOT, self.id)
        self.log_dir = os.path.join(self.state_dir, "out")
        os.makedirs(self.log_dir, mode=0o700, exist_ok=True)
        self.state_file = os.path.join(self.state_dir, "state.json")
        self.state = {}
        if os.path.exists(self.state_file):
            with open(self.state_file) as f:
                self.state = json.load(f)
        self.shell = shutil.which("bash") or "/bin/sh"

    def save(self):
        tmp = self.state_file + ".tmp"
        with open(tmp, "w") as f:
            json.dump(self.state, f)
        os.replace(tmp, self.state_file)

    def say(self, kind, text):
        self.gh.post(self.issue, "**rsh-%s** · %s\n%s" % (kind, self.id, text))

    def serve(self):
        self.issue = self.gh.room(self.id, create=True)
        if self.state.get("issue") != self.issue or "after_id" not in self.state:
            # first start in this room: skip everything already there
            existing = self.gh.comments_after(self.issue, 0, "1970-01-01T00:00:00Z")
            self.state = {"issue": self.issue, "after_id": existing[-1]["id"] if existing else 0,
                          "since": iso(time.time() - 60), "last_seq": self.state.get("last_seq", 0)}
            self.save()
        self.say("online", "host `%s` · %s · pid %d · %s · max timeout %d s · outputs in `%s`" % (
            socket.gethostname(), os.uname().machine, os.getpid(),
            "allowlist: %d patterns, no shell" % len(self.allow) if self.allow is not None else "no allowlist",
            self.max_timeout, self.log_dir))
        sys.stderr.write("rsh: serving %s on %s issue #%d\n" % (self.id, self.gh.repo, self.issue))
        stopping = []
        signal.signal(signal.SIGTERM, lambda *a: stopping.append(1))
        last_activity, errors = 0.0, 0
        try:
            while not stopping:
                try:
                    new = self.gh.comments_after(self.issue, self.state["after_id"], self.state["since"])
                    errors = 0
                except Exception as e:   # network trouble: back off, keep going
                    errors += 1
                    sys.stderr.write("rsh: poll failed (%s)\n" % e)
                    time.sleep(min(300, 10 * errors))
                    continue
                for c in new:
                    if self.handle(c) == "stop":
                        stopping.append(1)
                    self.state["after_id"] = c["id"]
                    self.state["since"] = iso(parse_iso(c["created_at"]) - 60)
                    self.save()
                    last_activity = time.time()
                    if stopping:
                        break
                if not stopping:
                    time.sleep(3 if time.time() - last_activity < 300 else int(env("RSH_POLL", "20")))
        except KeyboardInterrupt:
            pass
        try:
            self.say("offline", "stopped")
        except Exception:
            pass

    def handle(self, c):
        m = CMD_RE.search(c.get("body") or "")
        if not m:
            return None   # chat, results, anything else: ignore
        ref = "comment %d" % c["id"]
        try:
            raw, sig = m.group(1).encode(), base64.b64decode(m.group(2))
            if not verify(self.pub, raw, sig):
                return self.reject(ref, "bad signature")
            p = json.loads(base64.b64decode(raw).decode())
            ref = "seq %s" % p.get("seq")
            if p.get("v") != VERSION or p.get("to") != self.id:
                return self.reject(ref, "wrong version or addressed to another worker")
            if not isinstance(p.get("seq"), int) or p["seq"] <= self.state.get("last_seq", 0):
                return self.reject(ref, "replayed or out-of-order sequence number")
            if abs(time.time() - p["seq"] / 1000.0) > REPLAY_WINDOW:
                return self.reject(ref, "expired (older than %d s, or clocks differ)" % REPLAY_WINDOW)
        except Exception as e:
            return self.reject(ref, "malformed command (%s)" % type(e).__name__)
        self.state["last_seq"] = p["seq"]
        self.save()
        if p.get("op") == "stop":
            self.reply(p["seq"], 0, 0.0, "stopping\n", "", "")
            return "stop"
        if p.get("op") != "run":
            return self.reject(ref, "unknown op")
        self.run(p)

    def reject(self, ref, why):
        sys.stderr.write("rsh: rejected %s: %s\n" % (ref, why))
        self.gh.post(self.issue, "**rsh-reject** · re: %s\n%s. Nothing was run." % (ref, why))

    def run(self, p):
        cmd, seq = p.get("cmd", ""), p["seq"]
        timeout = max(1, min(int(p.get("timeout") or 60), self.max_timeout))
        cwd = os.path.expanduser(p.get("cwd") or self.workdir)
        if self.allow is not None:
            if not any(rx.fullmatch(cmd) for rx in self.allow):
                return self.reply(seq, 126, 0.0, "", "rsh: not in the allowlist; not run\n", "")
            argv = shlex.split(cmd)
        else:
            argv = [self.shell, "-c", cmd]
        out_path, err_path = (os.path.join(self.log_dir, "%d.%s" % (seq, s)) for s in ("out", "err"))
        t0, note = time.time(), ""
        with open(out_path, "wb") as fo, open(err_path, "wb") as fe:
            try:
                proc = subprocess.Popen(argv, cwd=cwd, stdin=subprocess.DEVNULL, stdout=fo, stderr=fe,
                                        start_new_session=True)
            except Exception as e:
                return self.reply(seq, 127, 0.0, "", "rsh: could not start: %s\n" % e, "")
            try:
                code = proc.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                for sig in (signal.SIGTERM, signal.SIGKILL):
                    try:
                        os.killpg(proc.pid, sig)
                    except OSError:
                        pass
                    try:
                        proc.wait(timeout=5)
                        break
                    except subprocess.TimeoutExpired:
                        pass
                code, note = 124, "timed out after %d s; process group killed" % timeout
        self.reply(seq, code, time.time() - t0, read_trunc(out_path), read_trunc(err_path), note,
                   out_path[:-4] + ".{out,err}")

    def reply(self, seq, code, secs, out, err, note, path=""):
        res = {"v": VERSION, "seq": seq, "exit": code, "secs": round(secs, 2), "stdout": out, "stderr": err,
               "note": note, "files": path}
        head = "**rsh-result** · re: seq %d · exit %d · %.1f s" % (seq, code, secs)
        parts = [head + (" · " + note if note else "")]
        for name, s in (("stdout", out), ("stderr", err)):
            if s:
                shown = s if len(s) <= PREVIEW else s[:PREVIEW] + "\n[... %d more characters]" % (len(s) - PREVIEW)
                fence = "`" * max(3, longest_run(shown, "`") + 1)
                parts.append("%s:\n%s\n%s\n%s" % (name, fence, shown, fence))
        if path:
            parts.append("full output: `%s`" % path)
        parts.append("rsh-res: " + b64(gzip.compress(json.dumps(res).encode())))
        self.gh.post(self.issue, "\n".join(parts))


def longest_run(s, ch):
    best = cur = 0
    for x in s:
        cur = cur + 1 if x == ch else 0
        best = max(best, cur)
    return best


def read_trunc(path):
    with open(path, "rb") as f:
        data = f.read()
    s = data.decode("utf-8", "replace")
    if len(s) <= MAX_OUT:
        return s
    h = MAX_OUT // 4
    return "%s\n[... %d characters cut; full output in %s ...]\n%s" % (s[:h], len(s) - MAX_OUT, path,
                                                                        s[-(MAX_OUT - h):])


# ---------------------------------------------------------------- hub side

class Client(object):
    def __init__(self):
        self.id = worker_id()
        self.gh = GitHub(env("RSH_REPO", required=True))
        self.key = os.path.expanduser(env("RSH_KEY", os.path.join(CONF, "rsh-hub.key")))
        self.issue = self.gh.room(self.id, create=False)

    def send(self, op, cmd="", timeout=60, cwd=None):
        seq = int(time.time() * 1000)
        p = {"v": VERSION, "op": op, "to": self.id, "seq": seq, "cmd": cmd, "timeout": timeout, "cwd": cwd}
        raw = b64(json.dumps(p, sort_keys=True).encode())
        shown = cmd if op == "run" else op
        fence = "`" * max(3, longest_run(shown, "`") + 1)
        body = "**rsh-cmd** · to: %s · seq %d · timeout %d s%s\n%s\n%s\n%s\nrsh-cmd: %s %s" % (
            self.id, seq, timeout, " · cwd `%s`" % cwd if cwd else "", fence, shown, fence,
            raw, b64(sign(self.key, raw.encode())))
        c = self.gh.post(self.issue, body)
        return seq, c

    def wait_result(self, seq, posted, limit):
        after, since = posted["id"], iso(parse_iso(posted["created_at"]) - 5)
        deadline, delay = time.time() + limit, 1.0
        while time.time() < deadline:
            time.sleep(delay)
            delay = min(delay * 1.5, 5.0)
            try:
                new = self.gh.comments_after(self.issue, after, since)
            except Exception as e:
                sys.stderr.write("rsh: poll failed (%s)\n" % e)
                continue
            for c in new:
                body = c.get("body") or ""
                if body.startswith("**rsh-reject** · re: seq %d" % seq) or \
                        body.startswith("**rsh-reject** · re: comment %d" % posted["id"]):
                    why = body.split("\n", 1)[1].split("\n\n---", 1)[0].strip()
                    die("worker rejected the command: " + why, 125)
                if body.startswith("**rsh-result** · re: seq %d " % seq):
                    m = RES_RE.search(body)
                    if m:
                        return json.loads(gzip.decompress(base64.b64decode(m.group(1))).decode())
                after = max(after, c["id"])
        die("no result within %d s (worker offline? check `rsh.py status`)" % limit, 124)


def cmd_run(args):
    timeout, cwd, wait = 60, None, None
    while args and args[0] != "--" and args[0] != "-":
        a = args.pop(0)
        if a in ("-t", "--timeout"):
            timeout = int(args.pop(0))
        elif a in ("-C", "--cwd"):
            cwd = args.pop(0)
        elif a == "--wait":
            wait = int(args.pop(0))
        else:
            args.insert(0, a)
            break
    if args and args[0] == "--":
        args.pop(0)
    if args == ["-"]:
        cmd = sys.stdin.read()
    else:
        cmd = " ".join(args)
    if not cmd.strip():
        die("usage: run [-t SECONDS] [-C DIR] [--wait SECONDS] -- <command>   (or '-' to read stdin)")
    c = Client()
    seq, posted = c.send("run", cmd, timeout, cwd)
    r = c.wait_result(seq, posted, wait or timeout + 120)
    sys.stdout.write(r["stdout"])
    sys.stderr.write(r["stderr"])
    if r.get("note"):
        sys.stderr.write("rsh: %s\n" % r["note"])
    sys.exit(r["exit"] if 0 <= r["exit"] < 256 else 1)


def cmd_status():
    c = Client()
    last = {}
    for cm in c.gh.comments_after(c.issue, 0, iso(time.time() - 14 * 86400)):
        kind = (cm.get("body") or "").split(" ", 1)[0]
        last[kind] = cm
    print("room: https://github.com/%s/issues/%d" % (c.gh.repo, c.issue))
    for kind in ("**rsh-online**", "**rsh-offline**", "**rsh-cmd**", "**rsh-result**", "**rsh-reject**"):
        if kind in last:
            print("%-14s %s  %s" % (kind.strip("*"), last[kind]["created_at"],
                                    last[kind]["body"].split("\n", 1)[0][:120]))
    on, off = last.get("**rsh-online**"), last.get("**rsh-offline**")
    print("state: %s" % ("probably online" if on and (not off or off["id"] < on["id"]) else "offline"))


def cmd_keygen(args):
    d = os.path.expanduser(args[1] if len(args) > 1 and args[0] == "--dir" else CONF)
    key, pub = os.path.join(d, "rsh-hub.key"), os.path.join(d, "rsh-hub.pub")
    if os.path.exists(key):
        die("%s exists; delete it first to make a new key (then update every worker's public key)" % key)
    os.makedirs(d, mode=0o700, exist_ok=True)
    old = os.umask(0o077)
    try:
        rc, _ = openssl(["genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072", "-out", key], b"")
        if rc:
            die("openssl genpkey failed")
        rc, _ = openssl(["pkey", "-in", key, "-pubout", "-out", pub], b"")
    finally:
        os.umask(old)
    os.chmod(pub, 0o644)
    print("private key (stays on the hub): %s\npublic key (copy to each worker's ~/.config/agentic/rsh-hub.pub):"
          % key)
    with open(pub) as f:
        print(f.read().strip())


def main():
    try:
        dispatch(sys.argv[1:])
    except IOError as e:
        die(str(e), 1)


def dispatch(args):
    cmd = args.pop(0) if args else ""
    if cmd == "serve":
        Worker().serve()
    elif cmd == "run":
        cmd_run(args)
    elif cmd == "status":
        cmd_status()
    elif cmd == "stop":
        c = Client()
        seq, posted = c.send("stop")
        c.wait_result(seq, posted, 120)
        print("worker %s stopped" % c.id)
    elif cmd == "keygen":
        cmd_keygen(args)
    else:
        sys.stdout.write(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
