#!/usr/bin/env bash
# Stop hook, two gates before the agent may stop. Exit 2 sends the reason back to the agent; exit 0 lets it stop.
#  1. checks/check.sh --fast passes (skipped when the model did not change since the last pass).
#     Exception: NEN013 classification and EXC001/EXC002 exceptions may wait for a person (docs/open-besluiten.md).
#  2. When the model has changes that are not on the upstream branch (or there is no git): docs/verify/report.md from
#     the independent tester agent exists for exactly this model (model-sig = tools/model-sig), says passed (or
#     partial/blocked, written up in DONE.md as "not verified"), and is byte for byte the report the tester returned in
#     this session (sha256 in the tester's tool result, hand-back or task notification).
# Give-up rules (docs/CONTRACTS.md), so the hook never loops:
#  - checks with errors that are build work: 8 tries (CHECK_MAX); a real tester report that is failed or lacks the
#    DONE.md note: 3 tries. Then the agent may stop only with "not verified" (or "niet geverifieerd") in DONE.md; without it one more try, then the hook stops anyway.
#  - no valid tester report at all: "not verified" is no way out. A tester started in the background that is still
#    running (started after the latest model change) lets the turn end without counting a try, so Claude Code can
#    deliver its hand-back and the hook runs again (at most 3 times per tester call). Otherwise the hook sends the agent
#    back up to 6 times; then it writes "NIET GEVERIFIEERD: geen tester-run" into DONE.md itself and stops.
set -u
input=$(cat 2>/dev/null || true)
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
state=.claude/.stop-state; mkdir -p "$state"
lib="$(dirname "$0")/stop-lib.py"
CHECK_MAX=8       # tries with check errors that are build work (pilot 10: 3 tries let an agent skip NEN039 at 42 of 90 min)
NOTEST_MAX=6      # tries without any valid tester report before the hook stops with a loud DONE.md line
RUNNING_MAX=3     # turn ends allowed per running background tester call
MARK="(stop-hook)"  # lines the hook itself writes into DONE.md carry this, so it can take them out again

# Session time from the transcript: the agent has no clock, and a time limit in its task must not be misjudged
# (bench 2026-12-29: 4 of 18 runs stopped after 15-21 minutes saying their 90 minutes were over).
clock() { [ -n "${el:-}" ] && echo "Session time so far: $el min (from the transcript). A time limit in your task counts from the session start: compare it with this number before you say time is up." >&2; return 0; }
giveup() { # $1 counter name, $2 message, $3 details, $4 max tries (default 3)
  local t m="${4:-3}"; t=$(cat "$state/$1" 2>/dev/null || echo 0); t=$((t + 1)); echo "$t" > "$state/$1"
  if [ "$t" -lt "$m" ]; then
    echo "$2 (try $t of $m):" >&2; clock
    # Same model as at the previous try: the agent stopped again without building anything.
    [ "$t" -gt 1 ] && [ "$(cat "$state/$1-sig" 2>/dev/null)" = "${sig:-}" ] && echo "Nothing in the model changed since your previous stop. Stopping again does not end this gate: build the \"Start with\" item now." >&2
    echo "${sig:-}" > "$state/$1-sig"
    echo "$3" | head -40 >&2; exit 2
  fi
  # Giving up means the work is not verified: DONE.md must say so before the agent may stop. One extra chance (a
  # separate counter), then the hook stops anyway, so it never loops.
  if ! grep -Eqi "not verified|niet geverifieerd" DONE.md 2>/dev/null && [ "$(cat "$state/$1-final" 2>/dev/null || echo 0)" = 0 ]; then
    echo 1 > "$state/$1-final"; echo $((m - 1)) > "$state/$1"
    echo "Gate not passed after $m tries: $2. You may stop only after you write in DONE.md that the work is \"not verified\" (niet geverifieerd), with this reason. Do that now; change nothing else (last try)." >&2
    echo "$3" | head -20 >&2; exit 2
  fi
  echo 0 > "$state/$1"; echo 0 > "$state/$1-final"
  echo "$2 ($m tries); stopping so a person can look."; echo "$3" | head -20; exit 0
}

unmark() { [ -f DONE.md ] && grep -qF "$MARK" DONE.md && { grep -vF "$MARK" DONE.md > "$state/done.tmp"; cat "$state/done.tmp" > DONE.md; rm -f "$state/done.tmp"; }; return 0; }
mark() { printf '\n%s\n' "$1" >> DONE.md; }

unmark   # lines the hook wrote last time never count as the agent's own "not verified"
tp=$(printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("transcript_path",""))
except Exception: print("")' 2>/dev/null)
[ -n "$tp" ] && [ -f "$tp" ] || tp=""
el=""; [ -n "$tp" ] && el=$(python3 -I "$lib" elapsed "$tp" 2>/dev/null)

# Gate 1: checks. The signature covers every model file (tools/model-sig), so nested mprcontents edits count.
if [ -x tools/model-sig ]; then sig=$(tools/model-sig); else sig=$( (ls -laR *.mpr mprcontents 2>/dev/null) | shasum | cut -c1-16); fi
# Where in the transcript the model last changed, as far as the hook saw it: a background tester started before that
# line tests an older model (gate 2, "running").
# Line numbers belong to one transcript: a new session starts from 0.
nl=0; [ -n "$tp" ] && nl=$(wc -l < "$tp" | tr -d ' ')
if [ "$(cat "$state/seen-tp" 2>/dev/null)" != "$tp" ] || [ "$(cat "$state/seen-line" 2>/dev/null || echo 0)" -gt "$nl" ]; then printf '%s' "$tp" > "$state/seen-tp"; echo 0 > "$state/change-line"; echo 0 > "$state/seen-line"; echo "$sig" > "$state/seen-sig"; fi
if [ "$(cat "$state/seen-sig" 2>/dev/null)" != "$sig" ]; then
  echo "$sig" > "$state/seen-sig"; cat "$state/seen-line" 2>/dev/null > "$state/change-line" || echo 0 > "$state/change-line"
fi
echo "$nl" > "$state/seen-line"
if [ "$(cat "$state/passed" 2>/dev/null)" != "$sig" ]; then
  out=$(bash checks/check.sh --fast 2>&1); rc=$?
  if printf '%s' "$out" | grep -q "already open in another process" && [ "$(cat "$state/locks" 2>/dev/null || echo 0)" -lt 3 ]; then
    # Not a finding: another process holds the app (check.sh already retried on a copy). Not counted as a try, at most
    # 3 times in a row; after that it counts like any failure, so the hook never loops.
    echo $(( $(cat "$state/locks" 2>/dev/null || echo 0) + 1 )) > "$state/locks"
    echo "checks/check.sh could not open the app: it is open in another process (not counted as a try). Save your work and close the CLI session that holds the app (mendix MCP: (close-session!)), then stop again." >&2
    printf '%s\n' "$out" | grep -m3 "already open" >&2; exit 2
  fi
  echo 0 > "$state/locks"
  pending=0
  if [ $rc -eq 1 ] && [ -f docs/open-besluiten.md ]; then
    # Only a person may decide whether an entity holds patient data (NEN013) or accept an exception (EXC001/EXC002,
    # NEN036 field-encryption: setup chose no field encryption; NEN038 mfa/sso: setup chose no MFA or no SSO).
    # When every remaining error is one of those, each with an exact row (rule and location) in docs/open-besluiten.md,
    # and DONE.md says "wacht op besluit", the agent may stop and hand over. CI keeps blocking until a person decides.
    if popen=$(printf '%s\n' "$out" | python3 -I "$lib" pending docs/open-besluiten.md); then
      grep -qi "wacht op besluit" DONE.md 2>/dev/null \
        || giveup tries "Every remaining error waits for a human decision; write in DONE.md which ones (\"wacht op besluit\")" "$popen"
      echo "checks: remaining errors wait for a human decision (docs/open-besluiten.md); CI blocks until a person decides."
      pending=1
    fi
  fi
  [ $rc -eq 0 ] || [ $pending -eq 1 ] || giveup tries "checks/check.sh failed. Fix these errors before you stop (only NEN013 classification and exceptions may go to a person via docs/open-besluiten.md); errors first, warnings after them. A control that is not built yet (NEN039 log chain, NEN036 encryption, NEN037 grant audit) is build work with a recipe in its skill, never a reason to stop: build it while there is time" "$(printf '%s\n' "$out" | python3 -I "$lib" digest)" "$CHECK_MAX"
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
how="Run the tester subagent in the foreground and wait for its reply: Agent tool, subagent_type: tester, run_in_background: false (skill verify). Do not stop while it runs."

# No valid tester report: never a give-up via "not verified" (only a real tester's partial/blocked report allows that).
notest() { # $1 message, $2 details
  local t; t=$(cat "$state/ntries" 2>/dev/null || echo 0); t=$((t + 1)); echo "$t" > "$state/ntries"
  if [ "$t" -lt "$NOTEST_MAX" ]; then echo "$1 (try $t of $NOTEST_MAX; \"not verified\" in DONE.md does not end this gate):" >&2; clock; echo "$2" | head -20 >&2; exit 2; fi
  echo 0 > "$state/ntries"
  mark "NIET GEVERIFIEERD: geen tester-run $MARK - na $NOTEST_MAX pogingen geen rapport van de tester voor dit model ($msig): $1. Niets in dit bestand is door een onafhankelijke tester gezien."
  echo "$1 ($NOTEST_MAX tries); stopping. The hook wrote \"NIET GEVERIFIEERD: geen tester-run\" into DONE.md."; exit 0
}
tstate=""; tid=""; twhy=""
if [ -n "$tp" ]; then
  tout=$(python3 -I "$lib" tester "$tp" "$rep" "$(cat "$state/change-line" 2>/dev/null || echo 0)")
  tstate=$(printf '%s\n' "$tout" | sed -n 's/^state=//p'); tid=$(printf '%s\n' "$tout" | sed -n 's/^id=//p'); twhy=$(printf '%s\n' "$tout" | sed -n 's/^why=//p')
fi
rsig=""; rstat=""
if [ -f "$rep" ]; then
  rsig=$(sed -n 's/^model-sig:[[:space:]]*//p' "$rep" | head -1 | tr -d '[:space:]')
  rstat=$(sed -n 's/^status:[[:space:]]*//p' "$rep" | head -1 | tr -d '[:space:]')
fi
valid=1; problem=""
if [ ! -f "$rep" ]; then valid=0; problem="No tester report (docs/verify/report.md) for this model change"
elif [ "$rsig" != "$msig" ]; then valid=0; problem="docs/verify/report.md is for another model (model-sig $rsig, now $msig): the model changed after the test"
elif [ -n "$tp" ] && [ "$tstate" != ok ]; then valid=0; problem="docs/verify/report.md is not the report the tester agent returned in this session (its final reply or hand-back must end with tester-report-sha256 of the report)"
fi
if [ $valid -eq 0 ]; then
  if [ "$tstate" = running ] && [ -n "$tid" ]; then
    k=$(printf '%s' "$tid" | tr -c 'A-Za-z0-9_' '_'); n=$(cat "$state/running-$k" 2>/dev/null || echo 0)
    if [ "$n" -lt "$RUNNING_MAX" ]; then
      echo $((n + 1)) > "$state/running-$k"
      # The turn ends so Claude Code can deliver the tester's hand-back; this hook runs again then. If the session ends
      # first (the tester never returns), DONE.md says so; the next run of this hook takes the line out again.
      mark "NIET GEVERIFIEERD: de tester liep nog toen de beurt eindigde $MARK; zonder zijn rapport is dit model ($msig) niet getest."
      echo "The tester (background) is still running: the turn may end so its hand-back can arrive; not counted as a try ($((n + 1)) of $RUNNING_MAX for this tester call). Next time run the tester in the foreground (run_in_background: false) and wait for it."
      exit 0
    fi
    notest "$problem; the background tester has not returned after $RUNNING_MAX turn ends" "$how"
  fi
  case "$tstate" in
    finished) notest "$problem. The tester finished without returning this report: ask it again" "${twhy:+$twhy
}$how" ;;
    *) notest "$problem" "${twhy:+$twhy
}$how" ;;
  esac
fi
case "$rstat" in
  passed) ;;
  blocked|partial) grep -Eqi "not verified|niet geverifieerd" DONE.md 2>/dev/null || giveup vtries "The tester report says $rstat: list what was not verified in DONE.md (\"not verified\") with the reason" "$(grep -E 'NOT RUN|^status' "$rep" | head -30)" ;;
  *) giveup vtries "The tester report says status '$rstat'. Fix every FAIL, then ask the tester again" "$(grep -E 'FAIL|NOT RUN' "$rep" | head -30)" ;;
esac
echo 0 > "$state/vtries"; echo 0 > "$state/vtries-final"; echo 0 > "$state/ntries"; echo "checks passed; tester report current ($rstat)"
exit 0
