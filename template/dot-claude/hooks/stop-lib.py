"""Helpers for on-stop.sh (Python 3 standard library only; run with python3 -I).

  stop-lib.py pending <open-besluiten.md>   check output on stdin. Exit 0 when at least one error was parsed and every
                                            error is a human decision (NEN013, EXC001, EXC002) with an exact row
                                            (rule and location cells) in the table; else print the open ones, exit 1.
  stop-lib.py tester <transcript> <report>  exit 0 when the transcript holds an Agent/Task call with subagent_type
                                            "tester" whose result contains "tester-report-sha256: <sha256 of report>".
                                            A builder cannot forge a tool result, so the report must come from the tester.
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


def tester(transcript, report):
    sha = hashlib.sha256(open(report, "rb").read()).hexdigest()
    ids, results = set(), {}
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            e = json.loads(line)
        except ValueError:
            continue
        for d in walk(e):
            if d.get("type") == "tool_use" and d.get("name") in ("Agent", "Task") and \
                    (d.get("input") or {}).get("subagent_type") == "tester":
                ids.add(d.get("id"))
            elif d.get("type") == "tool_result" and d.get("tool_use_id"):
                results.setdefault(d["tool_use_id"], []).append(json.dumps(d.get("content"), ensure_ascii=False))
    for i in ids:
        if any("tester-report-sha256: " + sha in r for r in results.get(i, [])):
            return 0
    print("no tester result with tester-report-sha256: %s (%d tester call(s) found)" % (sha, len(ids)))
    return 1


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "pending":
        sys.exit(pending(sys.argv[2]))
    if len(sys.argv) == 4 and sys.argv[1] == "tester":
        sys.exit(tester(sys.argv[2], sys.argv[3]))
    print(__doc__)
    sys.exit(2)
