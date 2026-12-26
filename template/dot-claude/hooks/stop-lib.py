"""Helpers for on-stop.sh (Python 3 standard library only; run with python3 -I).

  stop-lib.py pending <open-besluiten.md>   check output on stdin. Exit 0 when at least one error was parsed and every
                                            error is a human decision (NEN013, EXC001, EXC002) with an exact row
                                            (rule and location cells) in the table; else print the open ones, exit 1.
  stop-lib.py tester <transcript> <report>  exit 0 when the transcript holds an Agent/Task call with subagent_type
                                            "tester" whose result contains "tester-report-sha256: <sha256 of report>":
                                            the tool result, or (background agent) the hand-back message or task
                                            notification Claude Code queues for that agent. A builder cannot forge
                                            those, so the report must come from the tester.
"""
import hashlib
import json
import re
import sys

HUMAN = ("NEN013", "EXC001", "EXC002")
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
    open_ = [e for e in errors if e[0] not in HUMAN or e not in rows]
    for code, loc in open_:
        print("%s %s%s" % (code, loc, "" if code in HUMAN else " (not a human decision: fix it)"))
    return 1 if open_ else 0


def walk(o):
    if isinstance(o, dict):
        yield o
        for v in o.values():
            yield from walk(v)
    elif isinstance(o, list):
        for v in o:
            yield from walk(v)


AGENT_MSG = re.compile(r'^\s*<agent-message from="([^"]+)">')
TASK_NOTE = re.compile(r"<tool-use-id>([^<]+)</tool-use-id>")


def harness_texts(e):
    """Text that only Claude Code itself writes into the transcript: queued hand-backs and task notifications."""
    if e.get("type") == "queue-operation" and isinstance(e.get("content"), str):
        yield e["content"]
    att = e.get("attachment")
    if e.get("type") == "attachment" and isinstance(att, dict) and isinstance(att.get("prompt"), str):
        yield att["prompt"]


def tester(transcript, report):
    """The tester's reply reaches the transcript in one of three forms: the Agent tool result (foreground agent), the
    tool-use result's hand-back report, or, for a background agent, a hand-back message (<agent-message from="id">)
    or task notification (<tool-use-id>) that Claude Code queues later. All three are written by Claude Code, not by
    the builder; text the builder writes itself (assistant turns, tool inputs such as SendMessage) never counts."""
    sha = hashlib.sha256(open(report, "rb").read()).hexdigest()
    want = "tester-report-sha256: " + sha
    ids, agents, texts = set(), set(), []   # tester tool_use ids, tester agent ids, (kind, key, text)
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if not isinstance(e, dict):
            continue
        tur = e.get("toolUseResult") if isinstance(e.get("toolUseResult"), dict) else {}
        for d in walk(e.get("message") or e):
            if d.get("type") == "tool_use" and d.get("name") in ("Agent", "Task") and \
                    (d.get("input") or {}).get("subagent_type") == "tester":
                ids.add(d.get("id"))
            elif d.get("type") == "tool_result" and d.get("tool_use_id"):
                tid = d["tool_use_id"]
                texts.append(("tool", tid, json.dumps(d.get("content"), ensure_ascii=False)))
                if tur.get("agentId"):
                    texts.append(("agent-of", tid, tur["agentId"]))
                hb = tur.get("handbackReport")
                if isinstance(hb, dict) and isinstance(hb.get("text"), str):
                    texts.append(("tool", tid, hb["text"]))
        for t in harness_texts(e):
            m = AGENT_MSG.match(t)
            if m:
                texts.append(("agent", m.group(1), t))
            # Only the first <tool-use-id>: Claude Code writes it before the <summary>, and a background Bash
            # notification's summary is the builder's own command description (a forged id there must not count).
            m2 = TASK_NOTE.search(t)
            if m2 and t.lstrip().startswith("<task-notification>"):
                texts.append(("tool", m2.group(1).strip(), t))
    for kind, key, val in texts:
        if kind == "agent-of" and key in ids:
            agents.add(val)
    for kind, key, val in texts:
        if want in val and ((kind == "tool" and key in ids) or (kind == "agent" and key in agents)):
            return 0
    print("no tester result with %s (%d tester call(s) found)" % (want, len(ids)))
    return 1


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "pending":
        sys.exit(pending(sys.argv[2]))
    if len(sys.argv) == 4 and sys.argv[1] == "tester":
        sys.exit(tester(sys.argv[2], sys.argv[3]))
    print(__doc__)
    sys.exit(2)
