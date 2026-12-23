#!/usr/bin/env bash
# Stop hook: run the fast checks before the agent may stop. Exit 2 sends the failures back to the agent;
# exit 0 lets it stop. After 3 failed tries in a row it gives up and lets the agent report, so it never loops.
# Skips when the model and checks did not change since the last pass.
set -u
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
state=.claude/.stop-state; mkdir -p "$state"
sig=$( (ls -la --time-style=+%s *.mpr mprcontents 2>/dev/null || ls -laT *.mpr mprcontents 2>/dev/null) | shasum | cut -c1-16)
[ "$(cat "$state/passed" 2>/dev/null)" = "$sig" ] && { echo "checks: no model change since last pass"; exit 0; }
tries=$(cat "$state/tries" 2>/dev/null || echo 0)
out=$(bash checks/check.sh --fast 2>&1); rc=$?
if [ $rc -eq 0 ]; then
  echo "$sig" > "$state/passed"; echo 0 > "$state/tries"; echo "checks passed"; exit 0
fi
tries=$((tries + 1)); echo "$tries" > "$state/tries"
if [ "$tries" -ge 3 ]; then
  echo 0 > "$state/tries"
  echo "checks still fail after 3 tries; stopping so a person can look. Last output:"; echo "$out" | tail -20
  exit 0
fi
echo "checks/check.sh failed (try $tries of 3). Fix these before you stop:" >&2
echo "$out" | tail -40 >&2
exit 2
