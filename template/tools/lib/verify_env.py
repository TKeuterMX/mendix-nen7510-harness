"""tools/verify-env: start and stop the tester's helper processes from tests/verify/helpers.json.

Earlier testers wrote scripts that pointed at temp folders and ports of a previous round; after a clean-up the setup
had to be rebuilt by hand (balie-app feedback, v0.3.8). Here every helper is described once, with placeholders:

  {
    "helpers": [
      {"name": "epd", "command": "node tests/verify/mock-epd.js --port {port}"},
      {"name": "proxy", "command": "node tests/verify/fault-proxy.js --port {port} --target http://127.0.0.1:{port:epd}"}
    ],
    "consts": {"Zorg.EpdUrl": "http://127.0.0.1:{port:proxy}"}
  }

up      picks a free port per helper (never 8080/8081/8091), starts each in the background from the project root,
        waits until its port answers, and writes .nen7510-cache/helpers.json (ports, pids, logs, resolved consts).
        tools/acceptance --serve adds the resolved consts by itself (an explicit --const wins).
down    stops the helpers it started (by pid, process group), nothing else.
status  prints what runs.
Exit 0 ok, 1 a helper did not start, 2 usage or file error.
"""
import json
import os
import re
import signal
import socket
import subprocess
import sys
import time

ROOT = os.getcwd()
CFG = os.path.join(ROOT, "tests", "verify", "helpers.json")
STATE = os.path.join(ROOT, ".nen7510-cache", "helpers.json")
LOGS = os.path.join(ROOT, ".nen7510-cache", "helpers")
AVOID = {8080, 8081, 8091}


def die(msg, code=2):
    print("verify-env: " + msg, file=sys.stderr)
    sys.exit(code)


def free_port():
    while True:
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        p = s.getsockname()[1]
        s.close()
        if p not in AVOID:
            return p


def fill(text, ports, own=None):
    def sub(m):
        key = m.group(1)
        if key is None:
            if own is None:
                raise KeyError("{port} outside a helper")
            return str(own)
        if key not in ports:
            raise KeyError("{port:%s}: no helper named %s (helpers start in file order)" % (key, key))
        return str(ports[key])
    return re.sub(r"\{port(?::([A-Za-z0-9_-]+))?\}", sub, text)


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def load_state():
    try:
        with open(STATE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def down(quiet=False):
    st = load_state()
    for name, h in (st.get("helpers") or {}).items():
        pid = h.get("pid")
        if pid and alive(pid):
            try:
                os.killpg(pid, signal.SIGTERM)
            except OSError:
                os.kill(pid, signal.SIGTERM)
            for _ in range(20):
                if not alive(pid):
                    break
                time.sleep(0.1)
            if alive(pid):
                try:
                    os.killpg(pid, signal.SIGKILL)
                except OSError:
                    pass
            if not quiet:
                print("stopped  %s (pid %s)" % (name, pid))
    if os.path.exists(STATE):
        os.remove(STATE)


def up():
    try:
        with open(CFG) as f:
            cfg = json.load(f)
    except OSError:
        die("no %s (format: tools/verify-env --help)" % os.path.relpath(CFG, ROOT))
    except ValueError as e:
        die("%s is not valid JSON: %s" % (os.path.relpath(CFG, ROOT), e))
    down(quiet=True)
    os.makedirs(LOGS, exist_ok=True)
    ports, started = {}, {}
    for h in cfg.get("helpers") or []:
        name, cmd = h.get("name"), h.get("command")
        if not name or not cmd or not re.match(r"^[A-Za-z0-9_-]+$", name):
            die("every helper needs a name (letters, digits, - or _) and a command")
        ports[name] = free_port()
    for h in cfg.get("helpers") or []:
        name = h["name"]
        try:
            cmd = fill(h["command"], ports, ports[name])
        except KeyError as e:
            die(str(e))
        log = os.path.join(LOGS, name + ".log")
        with open(log, "w") as lf:
            p = subprocess.Popen(cmd, shell=True, cwd=ROOT, stdout=lf, stderr=subprocess.STDOUT,
                                 stdin=subprocess.DEVNULL, start_new_session=True)
        started[name] = {"port": ports[name], "pid": p.pid, "log": os.path.relpath(log, ROOT), "command": cmd}
        deadline = time.time() + float(h.get("timeout", 30))
        ok = False
        while time.time() < deadline:
            if p.poll() is not None:
                break
            try:
                socket.create_connection(("127.0.0.1", ports[name]), timeout=0.5).close()
                ok = True
                break
            except OSError:
                time.sleep(0.25)
        _write(started, cfg, ports)
        if not ok:
            print("FAILED   %s: port %d does not answer; log %s" % (name, ports[name], started[name]["log"]))
            down(quiet=True)
            sys.exit(1)
        print("started  %s on port %d (pid %d, log %s)" % (name, ports[name], p.pid, started[name]["log"]))
    st = _write(started, cfg, ports)
    for k, v in st["consts"].items():
        print("const    %s=%s (tools/acceptance --serve adds it)" % (k, v))


def _write(started, cfg, ports):
    consts = {}
    for k, v in (cfg.get("consts") or {}).items():
        try:
            consts[k] = fill(str(v), ports)
        except KeyError as e:
            die(str(e))
    st = {"helpers": started, "consts": consts}
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE, "w") as f:
        json.dump(st, f, indent=1)
    return st


def status():
    st = load_state()
    if not st.get("helpers"):
        print("no helpers running")
        return
    for name, h in st["helpers"].items():
        print("%-8s %s on port %s (pid %s)" % ("running" if alive(h["pid"]) else "dead", name, h["port"], h["pid"]))


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0 if argv else 2
    {"up": up, "down": down, "status": status}.get(argv[0], lambda: die("unknown command %s" % argv[0]))()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
