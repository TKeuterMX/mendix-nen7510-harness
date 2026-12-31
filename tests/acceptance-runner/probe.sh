#!/usr/bin/env bash
# End-to-end test of tools/probe and the --serve reuse (v0.3.7). Builds the patient app of app.scm through run.sh
# (clean, then --broken: patient access without the treatment-relationship XPath), serves it with the users of
# tests/acceptance, and expects tools/probe to show: the built-in admin with password "1" refused; the care professional
# without a relationship reads 0 patients by id on the clean app and 2 on the broken one. A second --serve with the
# same inputs must reuse the running app.
#   tests/acceptance-runner/probe.sh        Needs what run.sh needs. Exit 0 = everything as expected.
set -u
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../.." && pwd); app="$repo/test-app/acceptance"
fail=0; ok() { echo "PASS $1"; }; bad() { echo "FAIL $1"; fail=1; }
probe() { # $1 label, $2 expected patients read by id by acc_zorgverlener2
  ( cd "$app" && export NEN7510_PROJECT="$app"
    [ -e node_modules ] || ln -s tests/acceptance/node_modules node_modules
    tools/acceptance --app . --serve --dir tests/acceptance >/dev/null 2>&1 || { echo "serve failed"; exit 2; }
    tools/acceptance --app . --serve --dir tests/acceptance 2>&1 | grep -q "hergebruikt" && echo REUSED
    tools/probe --entity Zorg.Patient --entity Zorg.InzageLog > probe.txt 2>&1; echo "probe rc=$?"
    pid=$(python3 -c 'import json;print(json.load(open(".nen7510-cache/verify-run.json"))["pid"])' 2>/dev/null)
    tools/acceptance --app . --kill >/dev/null 2>&1; kill -0 "$pid" 2>/dev/null && echo "KILL left the app running" || echo KILLED
    tools/acceptance --app . --scan-db 999990019 2>&1 | head -1
    tools/acceptance --app . --stop >/dev/null 2>&1 ) > "$repo/test-app/probe-$1.out"
  out="$repo/test-app/probe-$1.out"; p="$app/probe.txt"
  grep -q REUSED "$out" && ok "$1: second --serve reuses the app" || bad "$1: second --serve did not reuse"
  grep -q 'probe rc=0' "$out" && ok "$1: probe ran" || bad "$1: probe did not run ($(cat "$out" "$p" 2>/dev/null | tail -3))"
  grep -q 'admin-default: MxAdmin with password "1": refused' "$p" && ok "$1: default admin refused" || bad "$1: default admin not refused"
  grep -q 'objects sent to the browser per user' "$p" && grep -Eq '^acc_zorgverlener +.*Zorg\.Patient: [0-9]+' "$p" && ok "$1: probe lists the objects sent to the browser (v0.3.9)" || bad "$1: no objects-sent summary"
  grep -q '^KILLED' "$out" && grep -q '^FOUND 999' "$out" && ok "$1: --kill stops hard and keeps the database for --scan-db (v0.4.0)" || bad "$1: --kill/--scan-db ($(grep -E 'KILL|FOUND|absent|scan' "$out" | head -2))"
  grep -q '^doc-paths open without login' "$p" && ok "$1: probe reports the documentation paths (v0.4.0)" || bad "$1: no doc-paths line"
  n=$(grep -m1 '^acc_zorgverlener2 ' "$p" | sed -E 's/^acc_zorgverlener2 +[0-9]+ \/ [^/]+\/ ([0-9]+) of.*/\1/')
  [ "$n" = "$2" ] && ok "$1: user without relationship reads $2 patients by id" || bad "$1: user without relationship reads '$n' patients by id, expected $2"
}
bash "$here/run.sh" >/dev/null 2>&1; probe clean 0
bash "$here/run.sh" --broken >/dev/null 2>&1; probe broken 2
exit $fail
