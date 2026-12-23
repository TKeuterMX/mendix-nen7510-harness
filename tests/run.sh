#!/usr/bin/env bash
# Regression test for the NEN checks: builds the defect and the clean fixture (Mendix 11.18, official Mendix CLI),
# runs checks/check.sh on both and asserts that every rule fires on the defect app and none on the clean app.
# Also runs the bsn-scan unit tests. Prints a PASS/FAIL table with timings. Exit 0 = all pass.
#   tests/run.sh [--no-build]     --no-build reuses test-app/defects and test-app/clean
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
check="$repo/template/checks/check.sh"
rules="NEN001 NEN002 NEN003 NEN004 NEN005 NEN006 NEN007 NEN008 NEN009 NEN010 NEN011 NEN012 NEN013 NEN014 NEN015 NEN016
 NEN017 NEN018 NEN019 NEN020 NEN021 NEN022 NEN024 NEN026 NEN031"
fail=0
now() { python3 -c 'import time; print(time.time())'; }
secs() { python3 -c "print('%.1fs' % ($2 - $1))"; }
row() { printf '%-34s %-5s %s\n' "$1" "$2" "$3"; [ "$2" = PASS ] || fail=1; }

printf '%-34s %-5s %s\n' "TEST" "RESULT" "DETAIL"
if [ "${1:-}" != "--no-build" ]; then
  for v in defects clean; do
    t=$(now); flag=""; [ "$v" = clean ] && flag="--clean"
    if "$here/fixture/build.sh" $flag >/tmp/nen-build-$v.log 2>&1; then row "build $v fixture" PASS "$(secs "$t" "$(now)")"
    else row "build $v fixture" FAIL "see /tmp/nen-build-$v.log"; fi
  done
fi

out=$(mktemp -d "${TMPDIR:-/tmp}/nen-run.XXXXXX"); trap 'rm -rf "$out"' EXIT
for v in defects clean; do
  for mode in full fast; do
    flag=""; [ "$mode" = fast ] && flag="--fast"
    t=$(now)
    "$check" $flag --sarif "$out/$v-$mode.sarif" --json "$out/$v-$mode.json" "$repo/test-app/$v" >"$out/$v-$mode.txt" 2>&1
    rc=$?; d=$(secs "$t" "$(now)")
    want=1; [ "$v" = clean ] && want=0
    if [ "$rc" = "$want" ]; then row "check.sh $flag $v: exit $want" PASS "$d"
    else row "check.sh $flag $v: exit $want" FAIL "exit $rc after $d; see below"; tail -5 "$out/$v-$mode.txt"; fi
  done
done

for r in $rules; do
  hit_d=$(grep -c "^$r " "$out/defects-full.txt")
  hit_c=$(grep -c "^$r " "$out/clean-full.txt")
  if [ "$hit_d" -ge 1 ] && [ "$hit_c" = 0 ]; then row "$r fires on defects, not on clean" PASS "defects $hit_d, clean $hit_c"
  else row "$r fires on defects, not on clean" FAIL "defects $hit_d, clean $hit_c"; fi
done

if python3 -c "import json,sys; d=json.load(open(sys.argv[1])); r=[x for x in d['runs'] if x['tool']['driver']['name']=='nen7510-harness']; sys.exit(0 if r and len(r[0]['results'])>=40 else 1)" "$out/defects-full.sarif"
then row "SARIF holds app check + NEN run" PASS "$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))['runs']), 'runs')" "$out/defects-full.sarif")"
else row "SARIF holds app check + NEN run" FAIL "$out/defects-full.sarif"; fi

# Planted variants that one rule must report (several defects share a rule; each must show up on its own).
for pat in "NEN010 .*nanoflow data source" "NEN010 .*fail-open" "NEN010 .*logs no inzage" "NEN012 .*ACT_Afspraak_Patient" \
           "NEN013 .*Zorg.Afspraak: tagged" "NEN013 .*Zorg.Notitie: listed" "NEN018 .*REST operation" "NEN018 .*SOAP operation" \
           "NEN020 .*Data grid 2" "NEN020 .*export button" "NEN022 .*http://" "NEN022 .*literal password" \
           "NEN031 .*BCrypt" "NEN031 .*strict page URL" "NEN009 .*Patient_Export"; do
  if grep -qE "^$pat" "$out/defects-full.txt"; then row "variant: ${pat%% *} ${pat#* .\*}" PASS ""
  else row "variant: ${pat%% *} ${pat#* .\*}" FAIL "not in defects output"; fi
done

# --json per docs/CONTRACTS.md
if python3 - "$out/defects-full.json" "$out/clean-full.json" <<'PY'
import json, sys
for p in sys.argv[1:]:
    d = json.load(open(p))
    assert set(d) >= {"harness_version", "app", "generated", "mode", "summary", "findings", "exceptions", "timing_s"}, p
    assert set(d["summary"]) == {"errors", "warnings", "excepted"}
    for f in d["findings"]:
        assert set(f) == {"rule", "severity", "target", "message", "control", "source", "excepted"}, f
        assert f["source"] in ("nen", "appcheck", "bsn", "exceptions")
d, c = (json.load(open(p)) for p in sys.argv[1:])
assert d["summary"]["errors"] > 0 and c["summary"]["errors"] == 0 and d["mode"] == "full"
PY
then row "--json matches CONTRACTS" PASS ""; else row "--json matches CONTRACTS" FAIL "see above"; fi

# Exceptions register: a valid row excepts NEN015, an expired one gives EXC001, an incomplete one EXC002.
exc="$repo/test-app/defects/checks/exceptions.tsv"
tab=$(printf '\t')
hdr="rule${tab}target${tab}reason${tab}owner${tab}approved_by${tab}expires"
{ echo "$hdr"; echo "# privacy officer"; echo "NEN015${tab}Zorg.Afspraak${tab}Privacy officer reviews all appointments${tab}@privacy${tab}@ciso${tab}2099-12-31"
  echo "NEN026${tab}*${tab}${tab}@beheer${tab}@ciso${tab}2099-12-31"; } >"$exc"
"$check" --fast --json "$out/exc-valid.json" --sarif "$out/exc-valid.sarif" "$repo/test-app/defects" >"$out/exc-valid.txt" 2>&1
{ echo "$hdr"; echo "NEN015${tab}Zorg.Afspraak${tab}Privacy officer reviews all appointments${tab}@privacy${tab}@ciso${tab}2020-01-31"; } >"$exc"
"$check" --fast --json "$out/exc-expired.json" "$repo/test-app/defects" >"$out/exc-expired.txt" 2>&1; rc_exp=$?
rm -f "$exc"
if python3 - "$out/exc-valid.json" "$out/exc-valid.sarif" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
n = [f for f in d["findings"] if f["rule"] == "NEN015"]
assert n and all(f["excepted"] for f in n), n
assert d["summary"]["excepted"] == len([f for f in d["findings"] if f["excepted"]]) >= 1
assert any(x["rule"] == "NEN015" and x["used"] for x in d["exceptions"])
s = json.load(open(sys.argv[2]))
r = [x for run in s["runs"] if run["tool"]["driver"]["name"] == "nen7510-harness" for x in run["results"] if x["ruleId"] == "NEN015"]
assert r and all(x.get("suppressions") for x in r)
PY
then row "valid exception excepts NEN015 (+SARIF)" PASS "$(grep -c '^NEN015 excepted' "$out/exc-valid.txt") excepted"
else row "valid exception excepts NEN015 (+SARIF)" FAIL "$out/exc-valid.txt"; fi
if grep -q '^EXC002 error' "$out/exc-valid.txt" && grep -q '^NEN026 error' "$out/exc-valid.txt"
then row "incomplete exception row: EXC002" PASS "and NEN026 not excepted"; else row "incomplete exception row: EXC002" FAIL ""; fi
if [ "$rc_exp" = 1 ] && grep -q '^EXC001 error' "$out/exc-expired.txt" && grep -q '^NEN015 error' "$out/exc-expired.txt"
then row "expired exception: EXC001, NEN015 fails" PASS ""; else row "expired exception: EXC001, NEN015 fails" FAIL "exit $rc_exp"; fi

t=$(now)
if python3 -I "$here/test_bsn_scan.py" >"$out/bsn.txt" 2>&1; then row "bsn-scan unit tests" PASS "$(grep -o 'Ran [0-9]* tests' "$out/bsn.txt"), $(secs "$t" "$(now)")"
else row "bsn-scan unit tests" FAIL "$(tail -3 "$out/bsn.txt")"; fi

echo
grep '^timing' "$out/defects-fast.txt" | sed 's/^/defects --fast /'
grep '^timing' "$out/defects-full.txt" | sed 's/^/defects full   /'
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
