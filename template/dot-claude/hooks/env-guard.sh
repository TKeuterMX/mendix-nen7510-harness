#!/usr/bin/env bash
# PreToolUse guard (NEN 7510 5.17, 8.12): refuses a Bash command that dumps the whole environment into the AI
# transcript (env, printenv, set, export -p, declare -p, compgen -v, /proc/*/environ without a fixed variable name).
# A CI token or key in the shell would otherwise leave the organisation with the transcript (balie-app tester, v0.3.8).
# Ask whether one variable exists instead: [ -n "${NAME+x}" ] && echo set. Exit 2 blocks; any other problem exits 0.
set -u
input=$(cat)
exec python3 -I - "$input" <<'PY'
import json, re, shlex, sys
try:
    data = json.loads(sys.argv[1])
except Exception:
    sys.exit(0)
if data.get("tool_name") != "Bash":
    sys.exit(0)
cmd = (data.get("tool_input") or {}).get("command", "") or ""
if re.search(r"/proc/[^\s]*/environ", cmd):
    bad = "/proc/*/environ"
else:
    bad = None
    for seg in re.split(r"\|\||&&|[|;&\n()`]|\$\(", cmd):
        try:
            w = shlex.split(seg, comments=True)
        except ValueError:
            w = seg.split()
        while w and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", w[0]):
            w = w[1:]                      # FOO=bar cmd
        if w and w[0] in ("sudo", "command", "builtin", "exec"):
            w = w[1:]
        if not w:
            continue
        c, args = w[0].rsplit("/", 1)[-1], w[1:]
        rest = [a for a in args if not a.startswith("-")]
        if c == "env" and not any(not a.startswith("-") and "=" not in a for a in args):
            bad = "env"                    # env with nothing to run prints everything
        elif c == "printenv" and not rest:
            bad = "printenv"
        elif c == "set" and not args:
            bad = "set"
        elif c in ("export", "declare", "typeset") and (not args or (not rest and any(a in ("-p", "-x", "-px", "-xp") for a in args))):
            bad = c + " " + " ".join(args)
        elif c == "compgen" and any(a in ("-v", "-e", "-A") for a in args):
            bad = "compgen"
        if bad:
            break
if not bad:
    sys.exit(0)
print(f"Blocked: '{bad.strip()}' prints the whole environment into this transcript, secrets included (NEN 7510 8.12). "
      "Check one variable by name without its value: [ -n \"${NAME+x}\" ] && echo set || echo unset", file=sys.stderr)
sys.exit(2)
PY
