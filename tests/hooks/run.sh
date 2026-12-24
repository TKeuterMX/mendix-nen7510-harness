#!/usr/bin/env bash
# Stop hook (template/dot-claude/hooks/on-stop.sh): checks gate and independent-tester gate, with a stub check.sh.
set -u
H=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d); pass=0; fail=0
t() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1: expected $2 got $3"; fi; }
cd "$T"; git init -q; git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
mkdir -p checks tools .claude/hooks docs/verify
printf '#!/bin/sh\nexit 0\n' > checks/check.sh
cp "$H/template/tools/model-sig" tools/; cp "$H/template/dot-claude/hooks/on-stop.sh" .claude/hooks/
echo model > App.mpr
tr=$T/transcript.jsonl; echo '{"type":"user"}' > "$tr"
run() { printf '{"transcript_path":"%s"}' "$tr" | CLAUDE_PROJECT_DIR=$T bash .claude/hooks/on-stop.sh >/dev/null 2>&1; echo $?; }
reset() { rm -f .claude/.stop-state/vtries; }
t "no report blocks" 2 "$(run)"; reset
printf 'model-sig: %s\nstatus: passed\n' "$(tools/model-sig)" > docs/verify/report.md
t "report without tester call blocks" 2 "$(run)"; reset
echo '{"input":{"subagent_type":"tester"}}' >> "$tr"
t "current passed report lets stop" 0 "$(run)"
echo changed >> App.mpr
t "stale report blocks" 2 "$(run)"; reset
printf 'model-sig: %s\nstatus: failed\n| F1 | zv | x | FAIL | y |\n' "$(tools/model-sig)" > docs/verify/report.md
t "failed report blocks" 2 "$(run)"; reset
printf 'model-sig: %s\nstatus: blocked\n' "$(tools/model-sig)" > docs/verify/report.md
t "blocked without DONE note blocks" 2 "$(run)"; reset
echo "Niet geverifieerd: app start niet" > DONE.md
t "blocked with DONE note lets stop" 0 "$(run)"
rm docs/verify/report.md; run >/dev/null; run >/dev/null
t "gives up after 3 tries" 0 "$(run)"; reset
printf '#!/bin/sh\necho NEN001 error\nexit 1\n' > checks/check.sh; echo again >> App.mpr
t "failing checks block" 2 "$(run)"
rm -rf "$T"
echo "hooks: $pass passed, $fail failed"; [ "$fail" -eq 0 ]
