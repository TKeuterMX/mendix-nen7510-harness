"""Helpers for on-stop.sh (Python 3 standard library only; run with python3 -I).

  stop-lib.py pending <open-besluiten.md>   check output on stdin. Exit 0 when at least one error was parsed and every
                                            error is a human decision (NEN013, EXC001, EXC002, NEN036 field-encryption, NEN038 mfa/sso) with an exact row
                                            (rule and location cells) in the table; else print the open ones, exit 1.
  stop-lib.py digest                        check output on stdin; prints what the agent must read first: the summary,
                                            then every error, then the warnings, at most 40 lines.
  stop-lib.py elapsed <transcript>          minutes since the first timestamp in the transcript (session time), or
                                            nothing when unknown. The agent has no clock: the hook shows this so a time
                                            limit in the task is not misjudged (bench 2026-12-29: 4 of 18 runs stopped
                                            at 15-21 min saying "my 90 minutes are over").
  stop-lib.py tester <transcript> <report> [<after-line>]
                                            what the transcript says about the independent tester, as key=value lines:
                                            state=ok|running|finished|none, calls=<n>, id=<tool_use id>, why=<text>.
      ok        an Agent/Task call with subagent_type "tester" whose result contains "tester-report-sha256: <sha256 of
                report>": the tool result, or (background agent) the hand-back message or task notification Claude
                Code queues for that agent. A builder cannot forge those, so the report must come from the tester.
      running   no ok, and a tester call made after the latest model change (after the last model-writing tool call in
                the transcript and after line <after-line>, which the hook records when it sees the model signature
                change) was launched in the background and has no result, hand-back or notification yet.
      finished  no ok, tester calls ran but none returned this report's hash.
      none      no tester call (after the latest model change, for "running") at all.
    Exit 0 for ok, 3 for running, 1 otherwise.
"""
import hashlib
import json
import re
import sys

HUMAN = ("NEN013", "EXC001", "EXC002")
# (rule, location) pairs that are a human decision only at that location: NEN036 field-encryption is the setup choice
# field_encryption=none-with-reason, which a person must accept as an exception (checks/exceptions.tsv); NEN038 mfa and
# sso are the setup choices mfa=none-with-reason and sso_by_agent=no, the same way.
HUMAN_AT = {("NEN036", "field-encryption"), ("NEN038", "mfa"), ("NEN038", "sso")}


def human(e):
    return e[0] in HUMAN or tuple(e) in HUMAN_AT
LINE = re.compile(r"^([A-Z]+[0-9]+) error (\S.*?): ")


def cells(line):
    return [c.strip().strip("`").strip() for c in line.strip().strip("|").split("|")]


def decisions(path):
    rows, in_table = set(), False
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError:
        return rows
    for line in lines:
        if not line.strip().startswith("|"):
            in_table = False
            continue
        c = cells(line)
        if len(c) >= 2 and c[0].lower() == "regel" and c[1].lower() == "locatie":
            in_table = True
            continue
        if in_table and len(c) >= 2 and c[0] and c[1] and not set(c[0]) <= set("-: "):
            rows.add((c[0], c[1]))
    return rows


def pending(path):
    errors = [(m.group(1), m.group(2)) for m in map(LINE.match, sys.stdin.read().splitlines()) if m]
    if not errors:
        print("no error lines parsed from check.sh output")
        return 1
    rows = decisions(path)
    open_ = [e for e in errors if not human(e) or e not in rows]
    for code, loc in open_:
        print("%s %s%s" % (code, loc, "" if human((code, loc)) else " (not a human decision: fix it)"))
    return 1 if open_ else 0


AGENT_MSG = re.compile(r'^\s*<agent-message from="([^"]+)">')
TASK_NOTE = re.compile(r"<tool-use-id>([^<]+)</tool-use-id>")
# Tool calls that write the model. A change made another way is caught by the model signature the hook records at
# each stop (<after-line>); see docs/CONTRACTS.md for the limit.
MODEL_BASH = re.compile(r"\bmendix\s+(script\s+run|app\s+(create|update|upgrade|convert)|module|import)|set-admin-password")
MODEL_PATH = re.compile(r"\.mpr$|(^|/)mprcontents(/|$)")


def harness_texts(e):
    """Text that only Claude Code itself writes into the transcript: queued hand-backs and task notifications."""
    if e.get("type") == "queue-operation" and isinstance(e.get("content"), str):
        yield e["content"]
    att = e.get("attachment")
    if e.get("type") == "attachment" and isinstance(att, dict) and isinstance(att.get("prompt"), str):
        yield att["prompt"]


def top_content(e, role):
    """Top-level content blocks of a real assistant or user turn. Blocks nested in tool inputs, tool results or
    subagent progress entries are never read, so a builder cannot plant a tool_use or tool_result inside them."""
    if e.get("type") != role:
        return []
    m = e.get("message")
    c = m.get("content") if isinstance(m, dict) else None
    return [d for d in c if isinstance(d, dict)] if isinstance(c, list) else []


def writes_model(block):
    name, inp = block.get("name") or "", block.get("input") or {}
    if not isinstance(inp, dict):
        return False
    if "mendix" in name and name.endswith("apply"):
        return True
    if name == "Bash":
        return bool(MODEL_BASH.search(str(inp.get("command", ""))))
    if name in ("Edit", "Write", "MultiEdit", "NotebookEdit"):
        return bool(MODEL_PATH.search(str(inp.get("file_path") or inp.get("notebook_path") or "")))
    return False


def tester(transcript, report, after_line=0):
    """The tester's reply reaches the transcript in one of three forms: the Agent tool result (foreground agent), the
    tool-use result's hand-back report, or, for a background agent, a hand-back message (<agent-message from="id">)
    or task notification (<tool-use-id>) that Claude Code queues later. All three are written by Claude Code, not by
    the builder; text the builder writes itself (assistant turns, tool inputs such as SendMessage) never counts."""
    try:
        want = "tester-report-sha256: " + hashlib.sha256(open(report, "rb").read()).hexdigest()
    except OSError:
        want = None
    calls = {}           # tester tool_use id -> {"line", "async", "agent", "done"}
    agents = {}          # agent id -> tool_use id
    texts = []           # (kind, key, text): kind "tool" keyed by tool_use id, "agent" by agent id
    last_write = -1
    for n, line in enumerate(open(transcript, encoding="utf-8", errors="replace")):
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if not isinstance(e, dict):
            continue
        for d in top_content(e, "assistant"):
            if d.get("type") != "tool_use":
                continue
            if d.get("name") in ("Agent", "Task") and (d.get("input") or {}).get("subagent_type") == "tester":
                calls[d.get("id")] = {"line": n, "async": False, "agent": None, "done": False}
            elif writes_model(d):
                last_write = n
        tur = e.get("toolUseResult") if isinstance(e.get("toolUseResult"), dict) else {}
        for d in top_content(e, "user"):
            if d.get("type") != "tool_result" or not d.get("tool_use_id"):
                continue
            tid = d["tool_use_id"]
            texts.append(("tool", tid, json.dumps(d.get("content"), ensure_ascii=False)))
            hb = tur.get("handbackReport")
            if isinstance(hb, dict) and isinstance(hb.get("text"), str):
                texts.append(("tool", tid, hb["text"]))
            if tid in calls:
                c = calls[tid]
                if tur.get("agentId"):
                    c["agent"] = tur["agentId"]
                    agents[tur["agentId"]] = tid
                if tur.get("status") == "async_launched" or tur.get("isAsync") is True:
                    c["async"] = True
                else:
                    c["done"] = True   # a foreground result is the tester's final reply
        for t in harness_texts(e):
            m = AGENT_MSG.match(t)
            if m:
                texts.append(("agent", m.group(1), t))
                if m.group(1) in agents:
                    calls[agents[m.group(1)]]["done"] = True
            # Only the first <tool-use-id>: Claude Code writes it before the <summary>, and a background Bash
            # notification's summary is the builder's own command description (a forged id there must not count).
            m2 = TASK_NOTE.search(t)
            if m2 and t.lstrip().startswith("<task-notification>"):
                tid = m2.group(1).strip()
                texts.append(("tool", tid, t))
                if tid in calls:
                    calls[tid]["done"] = True
    if want:
        for kind, key, val in texts:
            if want in val and ((kind == "tool" and key in calls) or (kind == "agent" and key in agents)):
                print("state=ok\ncalls=%d" % len(calls))
                return 0
    since = max(last_write, after_line - 1)
    running = [i for i, c in calls.items() if c["async"] and not c["done"] and c["line"] > since]
    if running:
        print("state=running\ncalls=%d\nid=%s" % (len(calls), running[-1]))
        return 3
    finished = [i for i, c in calls.items() if c["done"]]
    state = "finished" if finished else "none"
    if not want:
        why = "no docs/verify/report.md"
    else:
        why = "no tester result with %s" % want
    stale = [i for i, c in calls.items() if c["async"] and not c["done"] and c["line"] <= since]
    if stale:
        why += "; %d background tester call(s) still running were started before the latest model change" % len(stale)
    print("state=%s\ncalls=%d\nwhy=%s (%d tester call(s) found, %d finished)" % (state, len(calls), why, len(calls),
                                                                             len(finished)))
    return 1


FINDING = re.compile(r"^[A-Z]+[0-9]+ (error|warning|excepted)")


def elapsed(transcript):
    """Minutes between the first and the last timestamp in the transcript (ISO 8601), printed as an integer."""
    import datetime
    first = last = None
    try:
        with open(transcript, encoding="utf-8", errors="replace") as f:
            for line in f:
                m = re.search(r'"timestamp"\s*:\s*"([0-9T:.+\-]+Z?)"', line)
                if not m:
                    continue
                try:
                    t = datetime.datetime.fromisoformat(m.group(1).replace("Z", "+00:00"))
                except ValueError:
                    continue
                first = first or t
                last = t
    except OSError:
        return 1
    if first is None:
        return 1
    last = max(last, datetime.datetime.now(datetime.timezone.utc)) if last.tzinfo else last
    print(int((last - first).total_seconds() // 60))
    return 0


def digest(text):
    """Errors first, so a long warning list never hides them (the hook shows the first 40 lines). The first error that is
    build work (not a human decision) comes first as "Start with:", so a long list reads as one next step."""
    lines = text.splitlines()
    head = [l for l in lines if l.startswith("summary:") or l.startswith("check.sh:")]
    errors = [l for l in lines if re.match(r"^[A-Z]+[0-9]+ error ", l)]
    build = [l for l in errors if l.split()[0] not in HUMAN]
    if build:
        head = ["Start with: " + build[0], "  (build it with the recipe in its skill, run checks/check.sh --fast, then the next one)"] + head
    warns = [l for l in lines if re.match(r"^[A-Z]+[0-9]+ warning ", l)]
    other = [l for l in lines if l.strip() and l not in head and not FINDING.match(l)
             and not l.startswith(("timing:", "vuln scan:", "secret scan:"))]
    out = head + errors + warns + other
    if len(out) > 40:
        out = out[:39] + ["... %d more lines (run checks/check.sh --fast)" % (len(out) - 39)]
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "pending":
        sys.exit(pending(sys.argv[2]))
    if len(sys.argv) in (4, 5) and sys.argv[1] == "tester":
        sys.exit(tester(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) == 5 and sys.argv[4].isdigit() else 0))
    if len(sys.argv) == 3 and sys.argv[1] == "elapsed":
        sys.exit(elapsed(sys.argv[2]))
    if len(sys.argv) == 2 and sys.argv[1] == "digest":
        sys.exit(digest(sys.stdin.read()))
    print(__doc__)
    sys.exit(2)
