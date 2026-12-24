#!/usr/bin/env bash
# Run every test suite of the harness: the NEN checks against the fixture apps, and the audit tools.
set -u
cd "$(dirname "$0")/.."
rc=0
echo "== checks (tests/run.sh)"; bash tests/run.sh "$@" | tail -4; [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1
echo "== tools (tests/tools/run.sh)"; bash tests/tools/run.sh | tail -4; [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1
echo "== hooks (tests/hooks/run.sh)"; bash tests/hooks/run.sh | tail -4; [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1
exit $rc
