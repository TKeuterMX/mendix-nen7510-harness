#!/usr/bin/env bash
# Stop hook, two gates before the agent may stop. Exit 2 sends the reason back to the agent; exit 0 lets it stop.
#  1. checks/check.sh --fast passes (skipped when the model did not change since the last pass).
#  2. When the model has changes that are not on the upstream branch: docs/verify/report.md from the independent tester
#     agent exists for exactly this model (model-sig = tools/model-sig), says passed or blocked, and the tester was
#     really asked in this session (transcript). A blocked report must be written up in DONE.md as "not verified".
# Each gate gives up after 3 tries in a row and lets the agent report, so it never loops.
set -u
input=$(cat 2>/dev/null || true)
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
state=.claude/.stop-state; mkdir -p "$state"

giveup() { # $1 counter name, $2 message, $3 details
  local t; t=$(cat "$state/$1" 2>/dev/null || echo 0); t=$((t + 1)); echo "$t" > "$state/$1"
  if [ "$t" -ge 3 ]; then echo 0 > "$state/$1"; echo "$2 (3 tries); stopping so a person can look."; echo "$3" | tail -20; exit 0; fi
  echo "$2 (try $t of 3):" >&2; echo "$3" | tail -40 >&2; exit 2
}

# Gate 1: checks.
sig=$( (ls -la --time-style=+%s *.mpr mprcontents 2>/dev/null || ls -laT *.mpr mprcontents 2>/dev/null) | shasum | cut -c1-16)
if [ "$(cat "$state/passed" 2>/dev/null)" != "$sig" ]; then
  out=$(bash checks/check.sh --fast 2>&1)
  [ $? -eq 0 ] || giveup tries "checks/check.sh failed. Fix these before you stop" "$out"
  echo "$sig" > "$state/passed"; echo 0 > "$state/tries"
fi

# Gate 2: independent tester report for this model.
ls *.mpr >/dev/null 2>&1 || exit 0
[ -x tools/model-sig ] || exit 0
changed=0
if git rev-parse --git-dir >/dev/null 2>&1; then
  [ -n "$(git status --porcelain -- '*.mpr' mprcontents 2>/dev/null)" ] && changed=1
  if up=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null); then
    [ -n "$(git log --oneline "$up..HEAD" -- '*.mpr' mprcontents 2>/dev/null)" ] && changed=1
  else
    changed=1
  fi
fi
[ "$changed" -eq 1 ] || exit 0
msig=$(tools/model-sig)
rep=docs/verify/report.md
how="Ask the tester subagent (Agent tool, subagent_type: tester) to verify this model; see skill verify."
[ -f "$rep" ] || giveup vtries "No tester report (docs/verify/report.md) for this model change" "$how"
rsig=$(sed -n 's/^model-sig:[[:space:]]*//p' "$rep" | head -1 | tr -d '[:space:]')
rstat=$(sed -n 's/^status:[[:space:]]*//p' "$rep" | head -1 | tr -d '[:space:]')
[ "$rsig" = "$msig" ] || giveup vtries "docs/verify/report.md is for another model (model-sig $rsig, now $msig): the model changed after the test" "$how"
tp=$(printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("transcript_path",""))
except Exception: print("")' 2>/dev/null)
if [ -n "$tp" ] && [ -f "$tp" ]; then
  grep -Eq '"subagent_type"[[:space:]]*:[[:space:]]*"tester"' "$tp" || giveup vtries "The report was not written by the tester agent in this session" "$how"
fi
case "$rstat" in
  passed) ;;
  blocked) grep -Eqi "not verified|niet geverifieerd" DONE.md 2>/dev/null || giveup vtries "The tester was blocked: write it in DONE.md as \"not verified\" with the reason" "$(sed -n 1,30p "$rep")" ;;
  *) giveup vtries "The tester report says status '$rstat'. Fix every FAIL, then ask the tester again" "$(grep -E 'FAIL|NOT RUN' "$rep" | head -30)" ;;
esac
echo 0 > "$state/vtries"; echo "checks passed; tester report current ($rstat)"
exit 0
