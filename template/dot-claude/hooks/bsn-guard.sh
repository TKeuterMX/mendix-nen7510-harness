#!/usr/bin/env bash
# PreToolUse guard (NEN 7510 5.34, 8.12, 8.33): blocks reading or writing a file that holds what looks like a
# real BSN. A BSN is 9 digits that pass the elfproef. Numbers starting with 999 are test BSNs and pass.
# To keep false positives low, a number only counts near a word like bsn, burgerservicenummer, patient or client.
# Exit 2 blocks the tool call and tells the agent why. Any other problem exits 0: a broken guard must not stop work,
# CI runs the same scan (checks/bsn-scan.py).
set -u
input=$(cat)
exec python3 -I - "$input" <<'PY'
import json, os, re, sys
try:
    data = json.loads(sys.argv[1])
except Exception:
    sys.exit(0)
ti = data.get("tool_input", {}) or {}
tool = data.get("tool_name", "")
root = os.environ.get("CLAUDE_PROJECT_DIR", ".")
try:
    allow = {l.strip() for l in open(os.path.join(root, "checks/bsn-allowlist.txt")) if l.strip() and not l.startswith("#")}
except Exception:
    allow = set()
fp = ti.get("file_path", "")
if fp and os.path.relpath(fp, root) in allow:
    sys.exit(0)
texts = []
if data.get("hook_event_name") == "UserPromptSubmit":
    texts.append(data.get("prompt", ""))
elif tool == "Bash":
    texts.append(ti.get("command", ""))
elif tool == "Read":
    p = ti.get("file_path", "")
    try:
        if p and os.path.isfile(p) and os.path.getsize(p) < 5_000_000 and not p.endswith((".mpr", ".mpk", ".png", ".jpg", ".pdf", ".zip")):
            texts.append(open(p, "rb").read().decode("utf-8", "ignore"))
    except Exception:
        sys.exit(0)
elif tool == "Write":
    texts.append(ti.get("content", ""))
elif tool == "Edit":
    texts.append(ti.get("new_string", ""))
elif tool == "MultiEdit":
    texts += [e.get("new_string", "") for e in ti.get("edits", [])]

def elfproef(n):
    d = [int(c) for c in n]
    return (sum(d[i] * (9 - i) for i in range(8)) - d[8]) % 11 == 0 and n[0] != "0"

kw = re.compile(r"bsn|burgerservice|pati[eë]nt|cli[eë]nt|patient|client|social.?security", re.I)
hits = []
for t in texts:
    for m in re.finditer(r"(?<!\d)(\d{9})(?!\d)", t):
        n = m.group(1)
        if n.startswith("999") or not elfproef(n):
            continue
        if kw.search(t[max(0, m.start() - 120): m.end() + 120]):
            hits.append(n[:3] + "******")
if hits:
    sys.stderr.write(
        "Blocked by bsn-guard: this content holds %d number(s) that look like a real BSN (%s) next to a patient "
        "or client word. Real patient data stays out of prompts, files and commits (NEN 7510 5.34, 8.33). Use "
        "synthetic data from the test-data skill (test BSNs start with 999). If this is a false positive, ask a "
        "person to confirm and to add the file to checks/bsn-allowlist.txt.\n" % (len(hits), ", ".join(hits[:3])))
    sys.exit(2)
sys.exit(0)
PY
