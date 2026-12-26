#!/usr/bin/env bash
# Stop hook, two gates before the agent may stop. Exit 2 sends the reason back to the agent; exit 0 lets it stop.
#  1. checks/check.sh --fast passes (skipped when the model did not change since the last pass).
#     Exception: NEN013 classification and EXC001/EXC002 exceptions may wait for a person (docs/open-besluiten.md).
#  2. When the model has changes that are not on the upstream branch (or there is no git): docs/verify/report.md from
#     the independent tester agent exists for exactly this model (model-sig = tools/model-sig), says passed or blocked,
#     and is byte for byte the report the tester returned in this session (sha256 in the tester's tool result). A blocked report must be written up in DONE.md as "not verified".
# Each gate gives up after 3 tries in a row and lets the agent report, so it never loops. Giving up requires "not
# verified" (or "niet geverifieerd") in DONE.md: without it the hook asks once more for exactly that, then stops anyway.
set -u
input=$(cat 2>/dev/null || true)
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
state=.claude/.stop-state; mkdir -p "$state"

giveup() { # $1 counter name, $2 message, $3 details
  local t; t=$(cat "$state/$1" 2>/dev/null || echo 0); t=$((t + 1)); echo "$t" > "$state/$1"
  if [ "$t" -lt 3 ]; then echo "$2 (try $t of 3):" >&2; echo "$3" | tail -40 >&2; exit 2; fi
  # Giving up means the work is not verified: DONE.md must say so before the agent may stop. One extra chance (a
  # separate counter), then the hook stops anyway, so it never loops.
  if ! grep -Eqi "not verified|niet geverifieerd" DONE.md 2>/dev/null && [ "$(cat "$state/$1-final" 2>/dev/null || echo 0)" = 0 ]; then
    echo 1 > "$state/$1-final"; echo 2 > "$state/$1"
    echo "Gate not passed after 3 tries: $2. You may stop only after you write in DONE.md that the work is \"not verified\" (niet geverifieerd), with this reason. Do that now; change nothing else (last try)." >&2
    echo "$3" | tail -20 >&2; exit 2
  fi
  echo 0 > "$state/$1"; echo 0 > "$state/$1-final"
  echo "$2 (3 tries); stopping so a person can look."; echo "$3" | tail -20; exit 0
}

# Gate 1: checks. The signature covers every model file (tools/model-sig), so nested mprcontents edits count.
lib="$(dirname "$0")/stop-lib.py"
if [ -x tools/model-sig ]; then sig=$(tools/model-sig); else sig=$( (ls -laR *.mpr mprcontents 2>/dev/null) | shasum | cut -c1-16); fi
if [ "$(cat "$state/passed" 2>/dev/null)" != "$sig" ]; then
  out=$(bash checks/check.sh --fast 2>&1); rc=$?
  pending=0
  if [ $rc -eq 1 ] && [ -f docs/open-besluiten.md ]; then
    # Only a person may decide whether an entity holds patient data (NEN013) or accept an exception (EXC001/EXC002).
    # When every remaining error is one of those, each with an exact row (rule and location) in docs/open-besluiten.md,
    # and DONE.md says "wacht op besluit", the agent may stop and hand over. CI keeps blocking until a person decides.
    if popen=$(printf '%s\n' "$out" | python3 -I "$lib" pending docs/open-besluiten.md); then
      grep -qi "wacht op besluit" DONE.md 2>/dev/null \
        || giveup tries "Every remaining error waits for a human decision; write in DONE.md which ones (\"wacht op besluit\")" "$popen"
      echo "checks: remaining errors wait for a human decision (docs/open-besluiten.md); CI blocks until a person decides."
      pending=1
    fi
  fi
  [ $rc -eq 0 ] || [ $pending -eq 1 ] || giveup tries "checks/check.sh failed. Fix these before you stop (only NEN013 classification and exceptions may go to a person via docs/open-besluiten.md)" "$out"
  [ $pending -eq 1 ] || echo "$sig" > "$state/passed"; echo 0 > "$state/tries"; echo 0 > "$state/tries-final"
fi

# Gate 2: independent tester report for this model.
ls *.mpr >/dev/null 2>&1 || exit 0
[ -x tools/model-sig ] || exit 0
changed=1   # without git there is no way to tell, so a report is required
if git rev-parse --git-dir >/dev/null 2>&1; then
  changed=0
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
  why=$(python3 -I "$lib" tester "$tp" "$rep") || giveup vtries "docs/verify/report.md is not the report the tester agent returned in this session (its final reply or hand-back must end with tester-report-sha256 of the report)" "$why
$how"
fi
case "$rstat" in
  passed) ;;
  blocked|partial) grep -Eqi "not verified|niet geverifieerd" DONE.md 2>/dev/null || giveup vtries "The tester report says $rstat: list what was not verified in DONE.md (\"not verified\") with the reason" "$(grep -E 'NOT RUN|^status' "$rep" | head -30)" ;;
  *) giveup vtries "The tester report says status '$rstat'. Fix every FAIL, then ask the tester again" "$(grep -E 'FAIL|NOT RUN' "$rep" | head -30)" ;;
esac
echo 0 > "$state/vtries"; echo 0 > "$state/vtries-final"; echo "checks passed; tester report current ($rstat)"
exit 0
