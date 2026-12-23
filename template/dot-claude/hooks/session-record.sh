#!/usr/bin/env bash
# SessionEnd hook: write an audit record of this agent session (NEN 7510 8.15/8.32 traceability of AI changes).
# Stores metadata only, never prompt or code content (privacy): session id, times, models, number of turns,
# tool use per tool, files the agent touched, permission denials, how often the Stop hook sent it back, git HEAD.
# Output: docs/agent-sessions/YYYY-MM-DD_<id8>.json (protected by a deny rule; collected by tools/evidence).
# Never blocks: any problem exits 0.
set -u
input=$(cat)
exec python3 -I - "$input" <<'PY'
import json, os, subprocess, sys, datetime
try:
    data = json.loads(sys.argv[1])
except Exception:
    sys.exit(0)
root = os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or "."
tp = data.get("transcript_path", "")
sid = data.get("session_id", "unknown")
models, tools, files = set(), {}, set()
turns = denials = stop_returns = 0
first = last = None
try:
    with open(tp, encoding="utf-8") as fh:
        for line in fh:
            try:
                ev = json.loads(line)
            except Exception:
                continue
            ts = ev.get("timestamp")
            if ts:
                first = first or ts
                last = ts
            msg = ev.get("message") or {}
            if ev.get("type") == "user" and isinstance(msg.get("content"), str):
                turns += 1
            if ev.get("type") == "assistant":
                if msg.get("model") and not str(msg.get("model")).startswith("<"):
                    models.add(msg["model"])
                for c in msg.get("content") or []:
                    if isinstance(c, dict) and c.get("type") == "tool_use":
                        name = c.get("name", "?")
                        tools[name] = tools.get(name, 0) + 1
                        fp = (c.get("input") or {}).get("file_path")
                        if fp and name in ("Write", "Edit", "MultiEdit", "NotebookEdit"):
                            try:
                                rel = os.path.relpath(fp, root)
                                if not rel.startswith(".."):
                                    files.add(rel)
                            except Exception:
                                pass
            if ev.get("type") == "user":
                for c in msg.get("content") or [] if isinstance(msg.get("content"), list) else []:
                    if isinstance(c, dict) and c.get("type") == "tool_result" and c.get("is_error"):
                        txt = json.dumps(c.get("content", ""))[:400].lower()
                        if "denied" in txt or "permission" in txt or "blocked by" in txt:
                            denials += 1
            blob = json.dumps(ev)[:2000]
            if "Stop hook" in blob and ("feedback" in blob or "blocking" in blob):
                stop_returns += 1
except Exception:
    pass
try:
    head = subprocess.run(["git", "-C", root, "rev-parse", "--verify", "-q", "HEAD"], capture_output=True, text=True, timeout=5).stdout.strip()
except Exception:
    head = ""
now = datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
rec = {"session_id": sid, "tool": "claude-code", "started": first or now, "ended": last or now,
       "models": sorted(models), "turns": turns, "tool_counts": dict(sorted(tools.items())),
       "files_touched": sorted(files), "denials": denials, "stop_hook_returns": stop_returns,
       "git_head_end": head, "end_reason": data.get("reason", "")}
outdir = os.path.join(root, "docs", "agent-sessions")
try:
    os.makedirs(outdir, exist_ok=True)
    day = (last or now)[:10]
    with open(os.path.join(outdir, f"{day}_{sid[:8]}.json"), "w", encoding="utf-8") as fh:
        json.dump(rec, fh, indent=2)
        fh.write("\n")
except Exception:
    pass
print("session record written")
sys.exit(0)
PY
