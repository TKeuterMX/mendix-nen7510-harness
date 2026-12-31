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
 NEN017 NEN018 NEN019 NEN020 NEN021 NEN022 NEN024 NEN026 NEN031 NEN032 NEN033 NEN034 NEN035 NEN036 NEN037 NEN038 NEN039 NEN040 NEN041
 NEN043 NEN044 NEN045"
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

# v0.3.3: errors are printed before warnings; CW8437 on a dossier content entity says it is expected (NEN033).
last_err=$(grep -nE '^[A-Z]+[0-9]+ error ' "$out/defects-full.txt" | tail -1 | cut -d: -f1)
first_warn=$(grep -nE '^[A-Z]+[0-9]+ warning ' "$out/defects-full.txt" | head -1 | cut -d: -f1)
if [ -n "$last_err" ] && [ -n "$first_warn" ] && [ "$last_err" -lt "$first_warn" ]; then row "errors printed before warnings" PASS "last error line $last_err, first warning $first_warn"
else row "errors printed before warnings" FAIL "last error $last_err, first warning $first_warn"; fi
if grep -q "^CW8437 warning .*'Zorg.Notitie'.*\[expected: dossier content entity" "$out/clean-full.txt"; then row "CW8437 on content entity marked expected" PASS ""
else row "CW8437 on content entity marked expected" FAIL "not in clean output"; fi
# A model held open by another mendix process (the agent's own MCP session): check.sh checks a copy, exit as usual.
printf '(import (scheme base) (mendix))\n(define (spin n) (if (> n 0) (spin (- n 1)) (quote done)))\n(spin 400000000)\n' >"$out/hold.scm"
mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
"$mendix" script run "$repo/test-app/clean/NenFixture.mpr" "$out/hold.scm" --value --time 120 --fuel 100000000000 >/dev/null 2>&1 &
hold=$!; sleep 4
"$check" --fast "$repo/test-app/clean" >"$out/clean-locked.txt" 2>&1; rc=$?
kill "$hold" 2>/dev/null; wait "$hold" 2>/dev/null
if [ "$rc" = 0 ] && grep -q "checked a copy of the saved model" "$out/clean-locked.txt"; then row "app open elsewhere: check.sh checks a copy" PASS ""
else row "app open elsewhere: check.sh checks a copy" FAIL "exit $rc"; tail -3 "$out/clean-locked.txt"; fi

# NEN027 (break-the-glass review list) is a warning that also fires on the clean app: there it lists the one correct
# marked flow, which NEN012 accepts. So: on both apps, exactly one warning on clean, and clean still exits 0 (above).
hit_d=$(grep -c "^NEN027 warning" "$out/defects-full.txt"); hit_c=$(grep -c "^NEN027 warning" "$out/clean-full.txt")
if [ "$hit_d" -ge 1 ] && [ "$hit_c" = 1 ] && grep -q "^NEN027 warning Zorg.ACT_Noodtoegang_Aanvragen" "$out/clean-full.txt" \
   && [ "$(grep -c '^NEN027 ' "$out/clean-full.txt")" = 1 ]
then row "NEN027 lists marked flows (clean: 1)" PASS "defects $hit_d, clean $hit_c"
else row "NEN027 lists marked flows (clean: 1)" FAIL "defects $hit_d, clean $hit_c"; fi

# Planted variants that one rule must report (several defects share a rule; each must show up on its own).
for pat in "NEN010 .*nanoflow data source" "NEN010 .*fail-open" "NEN010 .*logs no inzage" \
           "NEN010 .*DS_PatientKopie_Param returns dossier data" "NEN010 .*DS_PatientKopie_Retrieve returns dossier data" "NEN012 .*ACT_Afspraak_Patient" \
           "NEN012 .*ACT_Noodtoegang_ZonderLog: break-the-glass marker without logging/reason" \
           "NEN013 .*Zorg.Afspraak: tagged" "NEN013 .*Zorg.Notitie: listed" "NEN018 .*REST operation" "NEN018 .*SOAP operation" \
           "NEN012 .*SUB_Noodtoegang_Open: callable" "NEN020 .*Data grid 2" "NEN020 .*export button" "NEN020 .*Log_Uitwisseling" \
           "NEN032 warning ProjectSecurity: administrator account MxAdmin" "NEN022 .*http://" "NEN022 .*literal password" \
           "NEN022 error Zorg.DS_Agenda: calls a service over plain http://" "NEN022 warning Zorg.DS_AgendaLetterlijk: calls a service at a literal address" \
           "NEN041 error Zorg.DS_Agenda: callable by Zorg.Zorgverlener, gets Zorg.AfspraakWeergave from an external system and logs no inzage" \
           "NEN031 .*BCrypt" "NEN031 .*strict page URL" "NEN009 .*Patient_Export" \
           "NEN033 .*Zorg.Uitslag: dossier content readable" "NEN033 .*Zorg.PatientKaart: marked \\[PATIENT-IDENTITY\\] but holds" \
           "NEN012 .*DS_Uitslag_ZonderLog: dossier-view marker" "NEN013 .*Zorg.PatientKaart: marked \\[PATIENT-IDENTITY\\] but not listed" \
           "NEN035 .*without a \\{parameter\\} returns a list" "NEN035 .*PRS_Patienten: published REST operation retrieves patient data" \
           "NEN034 .*Zorg.Inzage_Overzicht: shows" \
           "NEN036 error Zorg.Patient.BSN: persistent attribute holds a BSN" "NEN036 error Zorg.Patient.Geboortedatum: persistent attribute holds a date of birth" \
           "NEN036 error Zorg.Afspraak.Reden: persistent attribute holds dossier free text" "NEN036 error Zorg.Client.Geboortedatum: marked \\[ENCRYPTED\\] but not a String" \
           "NEN036 error Zorg.Client.Burgerservicenummer: encrypted BSN without blind index" "NEN036 warning Zorg.Client.Burgerservicenummer: encrypted String shorter" \
           "NEN036 error Zorg.ACT_Client_Zoek: XPath on encrypted" "NEN036 error Zorg.ACT_Client_Zoek: callable by a user role and decrypts" \
           "NEN036 error Encryption.EncryptionKey: encryption key constant has a default" "NEN036 error Zorg.SUB_Patient_LogBsn: passes \\\$Patient/BSN to the NEN 7513 log" \
           "NEN037 error Accountbeheer: .*holds Administration.Administrator" "NEN037 error Beheerder: .*may grant clinical role Zorgverlener without" \
           "NEN037 error Zorgverlener: .*may manage all roles.*manages roles and is a clinical role itself" "NEN037 error Zorg.RolLog: role-change audit: .* may create" \
           "NEN038 error Zorg.LokaalInloggenToegestaan: local password login gate defaults to true" "NEN038 error sso: sso_by_agent=yes but no SSO configuration" \
           "NEN039 error Zorg.LogKeten: log hash chain incomplete: no Integer/Long Volgnummer.*no association.*Zorg.Beheerder may create.*no sealing microflow.*no \\[LOG-CHAIN-VERIFY\\]" \
           "NEN036 error Zorg.Afspraak.Geboortedatum: marked \\[ENCRYPTED-IN: GeboortedatumTekst\\] but companion GeboortedatumTekst is not a String marked \\[ENCRYPTED\\]; no before-commit event handler" \
           "NEN036 error Zorg.SUB_Log_ZoekPatient: searches NEN7513InzageLog.InzageEvent on Identificator without hashing" \
           "NEN036 error Zorg.SUB_Log_ZoekPatient: passes \\\$Bsn to the NEN 7513 log.*Zoekvraag" \
           "NEN036 error Zorg.SUB_Log_BsnLiteral: passes 'Zoeken op 123456782' to the NEN 7513 log" \
           "NEN036 error NEN7513InzageLog.Dossier_Overview: NEN7513InzageLog.Gebruiker may use the module's per-patient log search" \
           "NEN039 error Zorg.SUB_Log_Opschonen: log retention breaks the hash chain: not marked \\[LOG-RETENTION\\]; no retrieve of the seals sorted on Volgnummer.*no \\[LOG-CHAIN-CHECKPOINT\\] record.*no HMAC" \
           "NEN039 error NEN7513InzageLog.InzageEvent: log retention without a \\[LOG-CHAIN-CHECKPOINT\\] entity" \
           "NEN039 error NEN7513InzageLog.OpschonenAan: the module's own log clean-up is switched on" \
           "NEN039 warning NEN7513InzageLog.InzageEvent: the end of the log chain is not watched: no \\[LOG-CHAIN-HEAD\\]" \
           "NEN037 error Zorg.Medewerker: Zorg.Beheerder may change Zorg.Medewerker_Account through entity access" \
           "NEN034 error Zorg.Inzage_Review: log overview shows the full BSN \\(Zorg.InzageRegel.PatientBSN\\) next to the user" \
           "NEN035 error Zorg.ExportBestand: export file readable by Zorg.Beheerder without an owner XPath" \
           "NEN037 error Zorg.ACT_Medewerker_Koppelen: \\[ROLE-GRANT\\] flow without a self-grant guard" \
           "NEN040 error Settings: the app's default language is en_US, the setup chose app_language=nl_NL" "NEN040 error theme/web/login.html: login page texts are English" \
           "NEN024 warning Zorg.Behandelrelatie: non-clinical user role Beheerder reads every row" \
           "NEN043 error Zorg.ACT_Afspraak_Boek: changes another system \\(Call REST POST\\) with patient data and calls no Log_Opdracht" \
           "NEN043 error Zorg.ACT_Afspraak_Annuleer: changes another system \\(Call REST DELETE\\) with patient data and logs no Log_Uitkomst" \
           "NEN043 error Zorg.ACT_Afspraak_Wijzig: changes another system \\(Zorg.CRS_Epd.WijzigAfspraak \\(PUT\\)\\)" \
           "NEN043 error Zorg.ACT_Afspraak_Verzet: changes another system \\(Call REST POST\\) with patient data and reaches it on a path without Log_Opdracht" \
           "NEN044 warning Zorg.Afspraak_Nieuw_Popup: popup opened on a new uncommitted object by Zorg.ACT_Afspraak_Nieuw" \
           "NEN044 warning Zorg.Afspraak_Knop_Popup: popup opened on a new uncommitted object by a Create object button on Zorg.Afspraak_Start" \
           "NEN045 warning Zorg.Patient_Overview: list view patientList stays on the default page size of 10" \
           "NEN045 warning Zorg.Patient_Grid2: Data grid 2 patientGrid2 uses virtual scrolling without the number of rows"; do
  if grep -qE "^$pat" "$out/defects-full.txt"; then row "variant: ${pat%% *} ${pat#* .\*}" PASS ""
  else row "variant: ${pat%% *} ${pat#* .\*}" FAIL "not in defects output"; fi
done

# NEN042 (v0.3.8): FeedbackModule from the blank app warns while feedback_widget=remove (default); keep-with-reason clears it.
if grep -q '^NEN042 warning FeedbackModule' "$out/defects-full.txt"; then row "NEN042 warns on FeedbackModule (default remove)" PASS ""
else row "NEN042 warns on FeedbackModule (default remove)" FAIL "$(grep '^NEN042' "$out/defects-full.txt" | head -2)"; fi
printf 'feedback_widget=keep-with-reason\n' >"$repo/test-app/defects/.nen7510-choices"
"$check" --fast "$repo/test-app/defects" >"$out/fb-keep.txt" 2>&1; rm -f "$repo/test-app/defects/.nen7510-choices"
if ! grep -q '^NEN042 ' "$out/fb-keep.txt"; then row "NEN042 keep-with-reason: no finding" PASS ""; else row "NEN042 keep-with-reason: no finding" FAIL "$(grep '^NEN042' "$out/fb-keep.txt" | head -2)"; fi
# NEN013 with "none identity" (setup identity_entity=none, v0.3.8): every persistent [NEN7513] entity is an error.
cp "$repo/test-app/clean/checks/dossier-entities.txt" "$out/de.bak"
printf '# no patient data stored\nnone identity\n' >"$repo/test-app/clean/checks/dossier-entities.txt"
"$check" --fast "$repo/test-app/clean" >"$out/id-none.txt" 2>&1; cp "$out/de.bak" "$repo/test-app/clean/checks/dossier-entities.txt"
if grep -q '^NEN013 error Zorg.Notitie: persistent \[NEN7513\] entity, while checks/dossier-entities.txt says the app stores no patient data' "$out/id-none.txt" \
   && grep -q '^NEN013 error Zorg.Patient: marked \[PATIENT-IDENTITY\]' "$out/id-none.txt"
then row "NEN013 none identity: stored patient data fails" PASS "$(grep -c '^NEN013 error' "$out/id-none.txt") errors"
else row "NEN013 none identity: stored patient data fails" FAIL "$(grep '^NEN013' "$out/id-none.txt" | head -3)"; fi
python3 -I -c 'import sys,os,tempfile; sys.path.insert(0, sys.argv[1]); import report as r; d=tempfile.mkdtemp(); os.makedirs(d+"/checks"); open(d+"/checks/dossier-entities.txt","w").write("none identity\n"); sys.exit(0 if r.dossier_findings(d, set(), set()) == [] else 1)' "$repo/template/checks" \
  && row "NEN013 none identity: no stored patient data is clean" PASS "" || row "NEN013 none identity: no stored patient data is clean" FAIL ""

# NEN036 follows the setup choices in .nen7510-choices. none-with-reason (defects): one error "field-encryption" for a
# person, the plain-attribute findings become warnings. name_search=exact-hash (clean): the plain Naam is reported.
printf 'field_encryption=none-with-reason\nname_search=plain\n' >"$repo/test-app/defects/.nen7510-choices"
"$check" --fast "$repo/test-app/defects" >"$out/fe-none.txt" 2>&1
rm -f "$repo/test-app/defects/.nen7510-choices"
if grep -q '^NEN036 error field-encryption: field_encryption=none-with-reason' "$out/fe-none.txt" \
   && grep -q '^NEN036 warning Zorg.Patient.BSN: persistent attribute holds a BSN' "$out/fe-none.txt" \
   && ! grep -q '^NEN036 error Zorg.Patient.BSN' "$out/fe-none.txt" && grep -q '^NEN036 error Encryption.EncryptionKey' "$out/fe-none.txt"
then row "NEN036 none-with-reason: 1 error for a person" PASS "attribute findings as warnings"
else row "NEN036 none-with-reason: 1 error for a person" FAIL "$(grep '^NEN036' "$out/fe-none.txt" | head -3)"; fi
printf 'field_encryption=bsn+health\nname_search=exact-hash\n' >"$repo/test-app/clean/.nen7510-choices"
"$check" --fast "$repo/test-app/clean" >"$out/fe-hash.txt" 2>&1; rc_h=$?
rm -f "$repo/test-app/clean/.nen7510-choices"
if [ "$rc_h" = 1 ] && grep -q '^NEN036 error Zorg.Patient.Naam: persistent attribute holds a name' "$out/fe-hash.txt"
then row "NEN036 name_search=exact-hash: plain Naam fails" PASS ""
else row "NEN036 name_search=exact-hash: plain Naam fails" FAIL "exit $rc_h"; fi

# NEN038 opt-outs (human decisions at locations sso and mfa) and NEN039 silent with an external log store.
printf 'sso_by_agent=no\nmfa=none-with-reason\nlog_store=siem\n' >"$repo/test-app/clean/.nen7510-choices"
"$check" --fast "$repo/test-app/clean" >"$out/sso-no.txt" 2>&1; rc_s=$?
rm -f "$repo/test-app/clean/.nen7510-choices"
if [ "$rc_s" = 1 ] && grep -q '^NEN038 error sso: sso_by_agent=no' "$out/sso-no.txt" && grep -q '^NEN038 error mfa: mfa=none-with-reason' "$out/sso-no.txt" \
   && [ "$(grep -c '^NEN038 ' "$out/sso-no.txt")" = 2 ]
then row "NEN038 sso=no, mfa=none-with-reason: 2 errors" PASS ""
else row "NEN038 sso=no, mfa=none-with-reason: 2 errors" FAIL "exit $rc_s; $(grep '^NEN038' "$out/sso-no.txt" | head -3)"; fi
printf 'log_store=siem\n' >"$repo/test-app/defects/.nen7510-choices"
"$check" --fast "$repo/test-app/defects" >"$out/log-siem.txt" 2>&1
rm -f "$repo/test-app/defects/.nen7510-choices"
if ! grep -q '^NEN039 ' "$out/log-siem.txt" && grep -q '^NEN038 ' "$out/log-siem.txt"; then row "NEN039 silent with log_store=siem" PASS ""
else row "NEN039 silent with log_store=siem" FAIL "$(grep '^NEN039' "$out/log-siem.txt" | head -2)"; fi
# v0.3.6 (pilot 10): a chain without any retention (clean copy minus its [LOG-RETENTION] flow) warns, never errors.
cp -R "$repo/test-app/clean" "$out/noret"; rm -f "$out/noret/"*.lock
printf '(import (scheme base) (mendix))\n(remove-element! (quote Zorg.SUB_LogKeten_Opschonen))\n(save!)\n' >"$out/noret.scm"
"$mendix" script run "$out/noret/NenFixture.mpr" "$out/noret.scm" --value >/dev/null 2>&1
"$check" --fast "$out/noret" >"$out/noret.txt" 2>&1; rc_r=$?
if [ "$rc_r" = 0 ] && grep -q '^NEN039 warning NEN7513InzageLog.InzageEvent: no \[LOG-RETENTION\] flow' "$out/noret.txt"
then row "NEN039 chain without retention: warning only" PASS ""
else row "NEN039 chain without retention: warning only" FAIL "exit $rc_r; $(grep '^NEN039' "$out/noret.txt" | head -2)"; fi

# --json per docs/CONTRACTS.md
if python3 - "$out/defects-full.json" "$out/clean-full.json" <<'PY'
import json, sys
for p in sys.argv[1:]:
    d = json.load(open(p))
    assert set(d) >= {"harness_version", "app", "generated", "mode", "summary", "findings", "exceptions", "timing_s"}, p
    assert set(d["summary"]) == {"errors", "warnings", "excepted"}
    for f in d["findings"]:
        assert set(f) == {"rule", "severity", "target", "message", "control", "source", "excepted"}, f
        assert f["source"] in ("nen", "appcheck", "bsn", "exceptions", "vuln", "secrets")
d, c = (json.load(open(p)) for p in sys.argv[1:])
assert d["summary"]["errors"] > 0 and c["summary"]["errors"] == 0 and d["mode"] == "full"
assert {"vuln", "secrets"} <= set(d["timing_s"]), d["timing_s"]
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

# A part that cannot run (here: the app is locked, so the NEN rule run fails) must not read as a pass: exit 2 and
# "summary: INCOMPLETE - NEN rules could not run (...)", never "0 errors". A stub mendix fails only "script run".
stub="$out/stub-bin"; mkdir -p "$stub"
real_mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
printf '#!/usr/bin/env bash\nif [ "$1 $2" = "script run" ]; then echo "error: the app is locked by another process (Studio Pro)" >&2; exit 1; fi\nexec "%s" "$@"\n' "$real_mendix" >"$stub/mendix"
chmod +x "$stub/mendix"
PATH="$stub:$PATH" "$check" --fast --json "$out/locked.json" "$repo/test-app/clean" >"$out/locked.txt" 2>&1; rc_l=$?
sum=$(grep '^summary:' "$out/locked.txt")
if [ "$rc_l" = 2 ] && echo "$sum" | grep -q '^summary: INCOMPLETE - NEN rules could not run (all .*locked' \
   && ! grep -qE '^summary:.*[^0-9]0 errors' "$out/locked.txt" \
   && python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert [i['source'] for i in d['incomplete']]==['NEN rules']" "$out/locked.json"
then row "locked app: NEN source INCOMPLETE" PASS "exit 2"
else row "locked app: NEN source INCOMPLETE" FAIL "exit $rc_l; $sum"; fi

t=$(now)
if python3 -I "$here/test_bsn_scan.py" >"$out/bsn.txt" 2>&1; then row "bsn-scan unit tests" PASS "$(grep -o 'Ran [0-9]* tests' "$out/bsn.txt"), $(secs "$t" "$(now)")"
else row "bsn-scan unit tests" FAIL "$(tail -3 "$out/bsn.txt")"; fi

# Vulnerability (8.8) and secret (5.17/8.9/8.12) scans: wiring in check.sh, then the unit/integration suite.
if grep -q '^vuln scan: skipped (--fast)' "$out/defects-fast.txt" && grep -q '^vuln scan: .*components queried' "$out/defects-full.txt"
then row "vuln scan: full only, skipped in --fast" PASS "$(sed -n 's/^vuln scan: //p' "$out/defects-full.txt")"
else row "vuln scan: full only, skipped in --fast" FAIL "$(grep '^vuln scan' "$out/defects-full.txt" "$out/defects-fast.txt")"; fi
if grep -q '^secret scan: engines builtin' "$out/defects-fast.txt" && grep -q '^secret scan: engines builtin' "$out/clean-full.txt"
then row "secret scan runs in --fast and full" PASS "$(sed -n 's/^secret scan: //p' "$out/defects-fast.txt")"
else row "secret scan runs in --fast and full" FAIL ""; fi
t=$(now)
python3 -I "$here/vuln/test_scans.py" >"$out/scans.txt" 2>&1; rc_s=$?
for tc in test_offline_high_low_clean:"OSV offline: HIGH, LOW, clean jar" test_network_failure_is_a_warning_not_a_pass:"OSV unreachable: VULN000 warning" \
          test_online_and_cache:"OSV online (mock) + 24h cache" test_exception_suppresses_vuln001:"exception suppresses VULN001 (+SARIF)" \
          test_cvss3:"CVSS v3 score, rating, versions" test_positives_negatives_masking:"secrets: positives, negatives, masked" \
          test_allowlist:"secrets: allowlist" test_gitleaks_merge:"secrets: gitleaks merged when installed"; do
  name=${tc%%:*}; label=${tc#*:}
  if grep -qE "^(FAIL|ERROR): $name " "$out/scans.txt"; then row "$label" FAIL "tests/vuln/test_scans.py $name"
  else row "$label" PASS ""; fi
done
if [ "$rc_s" = 0 ]; then row "vuln + secret scan suite" PASS "$(grep -o 'Ran [0-9]* tests' "$out/scans.txt"), $(secs "$t" "$(now)")"
else row "vuln + secret scan suite" FAIL "$(tail -3 "$out/scans.txt")"; fi

echo
grep '^timing' "$out/defects-fast.txt" | sed 's/^/defects --fast /'
grep '^timing' "$out/defects-full.txt" | sed 's/^/defects full   /'
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
