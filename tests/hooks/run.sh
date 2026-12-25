#!/usr/bin/env bash
# Stop hook (template/dot-claude/hooks/on-stop.sh + stop-lib.py): checks gate, open-decisions handoff and the
# independent-tester gate, with a stub check.sh and a fake session transcript.
set -u
H=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d); pass=0; fail=0
t() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1: expected $2 got $3"; fi; }
cd "$T"; git init -q; git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
mkdir -p checks tools .claude/hooks docs/verify mprcontents/sub
printf '#!/bin/sh\nexit 0\n' > checks/check.sh
cp "$H/template/tools/model-sig" tools/; cp "$H/template/dot-claude/hooks/on-stop.sh" "$H/template/dot-claude/hooks/stop-lib.py" .claude/hooks/
echo model > App.mpr; echo u > mprcontents/sub/a.mxunit
tr=$T/transcript.jsonl; echo '{"type":"user"}' > "$tr"
run() { printf '{"transcript_path":"%s"}' "$tr" | CLAUDE_PROJECT_DIR=$T bash .claude/hooks/on-stop.sh >/dev/null 2>&1; echo $?; }
reset() { rm -f .claude/.stop-state/vtries .claude/.stop-state/tries; }
report() { printf 'model-sig: %s\nstatus: %s\n%s' "$(tools/model-sig)" "$1" "${2:-}" > docs/verify/report.md; }
tester_says() { # fake tester call whose result carries the sha256 of the current report (or a given text)
  local sha; sha=$(shasum -a 256 docs/verify/report.md | cut -d' ' -f1); local n=$RANDOM
  printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"tu%s","name":"Agent","input":{"subagent_type":"tester","prompt":"verify"}}]}}\n' "$n" >> "$tr"
  printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"tu%s","content":[{"type":"text","text":"status passed\\n%s"}]}]}}\n' "$n" "${1:-tester-report-sha256: $sha}" >> "$tr"
}

t "no report blocks" 2 "$(run)"; reset
report passed
t "report without tester call blocks" 2 "$(run)"; reset
echo "tester-report-sha256: $(shasum -a 256 docs/verify/report.md | cut -d' ' -f1)" >> "$tr"
t "sha written by the builder (not in a tester result) blocks" 2 "$(run)"; reset
tester_says "looks fine"
t "tester call without the report hash blocks" 2 "$(run)"; reset
tester_says
t "current passed report from the tester lets stop" 0 "$(run)"
echo "edited by builder" >> docs/verify/report.md
t "report edited after the tester replied blocks" 2 "$(run)"; reset
echo changed >> mprcontents/sub/a.mxunit
report passed; tester_says
t "nested model edit + new tester report lets stop" 0 "$(run)"
echo again >> mprcontents/sub/a.mxunit
t "stale report after nested model edit blocks" 2 "$(run)"; reset
report failed '| F1 | zv | x | FAIL | y |'; tester_says
t "failed report blocks" 2 "$(run)"; reset
rm -f DONE.md; report partial '| F5 | zv | 12h expiry | NOT RUN | time |'; tester_says
t "partial without DONE note blocks" 2 "$(run)"; reset
echo "F5 not verified: 12h expiry" > DONE.md
t "partial with DONE note lets stop" 0 "$(run)"; rm -f DONE.md
report blocked; tester_says
t "blocked without DONE note blocks" 2 "$(run)"; reset
echo "Niet geverifieerd: app start niet" > DONE.md
t "blocked with DONE note lets stop" 0 "$(run)"
rm docs/verify/report.md; run >/dev/null; run >/dev/null
t "gives up after 3 tries" 0 "$(run)"; reset

# Gate 1 and the open-decisions handoff.
report passed; tester_says
printf '#!/bin/sh\necho "summary: 1 error"\nexit 1\n' > checks/check.sh; echo x >> App.mpr; report passed; tester_says
t "exit 1 without parsable error lines blocks" 2 "$(run)"; reset
printf '#!/bin/sh\necho "NEN013 error Zorg.Aanvraag: tagged entity not listed (control 8.15)"\nexit 1\n' > checks/check.sh
t "failing checks block" 2 "$(run)"; reset
printf '| Regel | Locatie | Voorstel | Reden | Aangevraagd | Besluit |\n|---|---|---|---|---|---|\n| NEN01 | Zorg.Aanvraag | x | y | z | |\n| NEN013 | Zorg.Aanvraag2 | x | y | z | |\n' > docs/open-besluiten.md
echo "wacht op besluit: NEN013" > DONE.md
t "substring rows (NEN01, Zorg.Aanvraag2) do not match" 2 "$(run)"; reset
printf '| NEN013 | `Zorg.Aanvraag` | wel patientgegevens | bevat BSN | 2026-12-24 | |\n' >> docs/open-besluiten.md
echo "klaar" > DONE.md
t "exact row but no 'wacht op besluit' in DONE.md blocks" 2 "$(run)"; reset
echo "Wacht op besluit: NEN013 Zorg.Aanvraag" > DONE.md
t "NEN013 recorded as open decision lets stop" 0 "$(run)"
printf '#!/bin/sh\necho "SECR001 error config.json: secret"\nexit 1\n' > checks/check.sh; printf '| SECR001 | config.json | x | y | z | |\n' >> docs/open-besluiten.md
t "secret finding can never be parked" 2 "$(run)"; reset
printf '#!/bin/sh\necho "CE0106 error Zorg.Flow: no role"\nexit 1\n' > checks/check.sh; printf '| CE0106 | Zorg.Flow | x | y | z | |\n' >> docs/open-besluiten.md
t "model error is never a human decision" 2 "$(run)"; reset

# No git: the tester gate always applies.
rm -rf .git; printf '#!/bin/sh\nexit 0\n' > checks/check.sh; rm -f docs/verify/report.md .claude/.stop-state/passed
t "without git a tester report is required" 2 "$(run)"
rm -rf "$T"
echo "hooks: $pass passed, $fail failed"; [ "$fail" -eq 0 ]
