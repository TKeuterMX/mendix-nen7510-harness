#!/usr/bin/env bash
# Tests for the demonstrability tools (template/tools): dossier, evidence, audit, kwartaalrapport.
# Builds a throw-away git repo with fake commits (some with Assisted-by trailers), merges with Reviewed-by trailers,
# tags, fake check JSON and fake releases, then asserts exit codes, key output lines and tamper detection.
# Needs only git, bash and python3. Optional: the official Mendix CLI + test-app/defects for the inventory test.
#   tests/tools/run.sh        exit 0 = all pass
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
fail=0; n=0
row() { n=$((n+1)); printf '%-58s %s\n' "$1" "$2"; [ "$2" = PASS ] || [ "$2" = SKIP ] || fail=1; }
# expect <name> <expected exit> <grep pattern or ''> -- command...
expect() {
  local name="$1" want="$2" pat="$3"; shift 4
  local out rc; out=$("$@" 2>&1); rc=$?
  if [ "$rc" != "$want" ]; then row "$name" FAIL; echo "    exit $rc, wanted $want; output:"; echo "$out" | head -15 | sed 's/^/    /'; return; fi
  if [ -n "$pat" ] && ! echo "$out" | grep -Eq -- "$pat"; then row "$name" FAIL; echo "    missing /$pat/ in:"; echo "$out" | head -20 | sed 's/^/    /'; return; fi
  row "$name" PASS
}
has() { # name file pattern
  if grep -Eq -- "$3" "$2" 2>/dev/null; then row "$1" PASS; else row "$1" FAIL; echo "    /$3/ not in $2"; fi
}

T=$(mktemp -d "${TMPDIR:-/tmp}/nen-tools-test.XXXXXX"); trap '[ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
P="$T/app"; mkdir -p "$P"
cp -R "$repo/template/tools" "$P/tools"; rm -rf "$P/tools/lib/__pycache__"
export NEN7510_PROJECT="$P" NEN7510_NO_GH=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
g() { git -C "$P" "$@"; }
commit() { # date author message [file content]...
  local d="$1" a="$2" m="$3"; shift 3
  while [ $# -gt 1 ]; do mkdir -p "$P/$(dirname "$1")"; printf '%s\n' "$2" >>"$P/$1"; g add "$1"; shift 2; done
  GIT_AUTHOR_DATE="$d" GIT_COMMITTER_DATE="$d" GIT_AUTHOR_NAME="$a" GIT_AUTHOR_EMAIL="$a@example.org" \
    GIT_COMMITTER_NAME="$a" GIT_COMMITTER_EMAIL="$a@example.org" g commit -q -m "$m"
}
merge() { # date branch message
  GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" GIT_AUTHOR_NAME=lead GIT_AUTHOR_EMAIL=lead@example.org \
    GIT_COMMITTER_NAME=lead GIT_COMMITTER_EMAIL=lead@example.org g merge -q --no-ff "$2" -m "$3"
}
g init -q -b main
cat >"$P/.nen7510-choices" <<'EOF'
ai_tool=claude-code
model_access=enterprise-zdr
hosting=mendix-cloud
vcs_ci=gitlab
log_store=advanced-audit-trail
idp=entra-id
anonymous=no
review=claude-code-action
qsm=yes
profile=ziekenhuis
owner_privacy=@privacy
owner_security=@ciso
owner_product=@po
EOF
printf '# Keuzes\n' >"$P/keuzes.md"
printf 'rule\ttarget\treason\towner\tapproved_by\texpires\nNEN015\tZorg.Patient\tPrivacy officer leest voor logcontrole\t@privacy\t@ciso\t2027-06-30\nNEN002\tZorg.Oud\tTijdelijk\t@dev\t@ciso\t2026-12-20\n' \
  >"$P/exceptions.tmp"
commit "2026-12-01T10:00:00" alice "Initial harness" keuzes.md "x" .nen7510-choices "" tools/.keep ""
mkdir -p "$P/checks"; mv "$P/exceptions.tmp" "$P/checks/exceptions.tsv"; g add checks; commit "2026-12-01T11:00:00" alice "Add exceptions"
GIT_COMMITTER_DATE="2026-12-01T12:00:00" g tag v1.0.0
# Feature 1: AI-assisted model change (critical), merged with two reviewers.
g checkout -q -b feat1
commit "2026-12-05T10:00:00" bob "Add patient access rule

Assisted-by: claude-code claude-opus-5-5" mprcontents/a.mxunit "rule"
commit "2026-12-05T11:00:00" bob "Page text" themesource/x.scss "c"
g checkout -q main
merge "2026-12-06T09:00:00" feat1 "Merge pull request #1 from team/feat1

Reviewed-by: carol
Reviewed-by: dave"
# Feature 2: routine human change, merged with one reviewer.
g checkout -q -b feat2
commit "2026-12-07T10:00:00" carol "Layout tweak" themesource/y.scss "d"
g checkout -q main
merge "2026-12-08T09:00:00" feat2 "Merge pull request #2 from team/feat2

Reviewed-by: bob"
GIT_COMMITTER_DATE="2026-12-08T12:00:00" g tag v1.1.0
# Feature 3: AI-assisted custom Java (critical) with only one reviewer.
g checkout -q -b feat3
commit "2026-12-10T10:00:00" bob "Custom Java action

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" javasource/zorg/A.java "class A{}"
g checkout -q main
merge "2026-12-11T09:00:00" feat3 "Merge pull request #3 from team/feat3

Reviewed-by: carol"

cat >"$T/checks-ok.json" <<'EOF'
{"harness_version":"test","app":".","generated":"2026-12-08T12:00:00Z","mode":"full",
 "summary":{"errors":0,"warnings":2,"excepted":1},
 "findings":[{"rule":"NEN015","severity":"error","target":"Zorg.Patient","message":"m","control":"8.3","source":"nen","excepted":true}],
 "exceptions":[],"timing_s":{"appcheck":1,"nen":1,"bsn":0}}
EOF
cat >"$T/checks-bad.json" <<'EOF'
{"harness_version":"test","app":".","generated":"2026-12-11T12:00:00Z","mode":"full",
 "summary":{"errors":1,"warnings":0,"excepted":0},
 "findings":[{"rule":"NEN002","severity":"error","target":"Zorg.Afspraak","message":"no row scoping","control":"8.3","source":"nen","excepted":false}],
 "exceptions":[],"timing_s":{}}
EOF
echo '{"passed": 12, "failed": 0}' >"$T/tests.json"
# Two agent sessions (SessionEnd hook format): one before v1.1.0, one between v1.1.0 and v1.2.0.
mkdir -p "$P/docs/agent-sessions"
cat >"$P/docs/agent-sessions/2026-12-05_aaaa1111.json" <<'EOF2'
{"session_id":"aaaa1111-0000","tool":"claude-code","started":"2026-12-05T09:00:00+01:00","ended":"2026-12-05T10:30:00+01:00",
 "models":["claude-opus-5-5"],"turns":12,"tool_counts":{"Bash":4,"Edit":3},"files_touched":["mprcontents/a.mxunit","docs/spec.md"],
 "denials":1,"stop_hook_returns":2,"git_head_end":"abc123"}
EOF2
cat >"$P/docs/agent-sessions/2026-12-09_bbbb2222.json" <<'EOF2'
{"session_id":"bbbb2222-0000","tool":"claude-code","started":"2026-12-09T09:00:00Z","ended":"2026-12-09T11:00:00Z",
 "models":["claude-sonnet-5"],"turns":5,"tool_counts":{"Read":2},"files_touched":["javasource/zorg/A.java"],
 "denials":0,"stop_hook_returns":0,"git_head_end":"def456"}
EOF2

printf '%-58s %s\n' TEST RESULT
# --help on every tool
for t in dossier evidence audit kwartaalrapport acceptance; do expect "$t --help" 0 "usage: tools/$t" -- "$P/tools/$t" --help; done
expect "acceptance --const without Module.Name=value exits 2" 2 "verwacht Module.Naam=waarde" -- "$P/tools/acceptance" --serve --const NoDot=1
# --serve reuse (v0.3.7): same model, users, seed, constants -> the running app is reused; a dead pid -> rebuilt.
cat >"$T/serve-test.py" <<'EOF3'
import json, os, subprocess, sys, types
sys.path.insert(0, sys.argv[1]); import acceptance as a
root = sys.argv[2]; st = os.path.join(root, ".nen7510-cache", "verify-run.json"); os.makedirs(os.path.dirname(st), exist_ok=True)
args = types.SimpleNamespace(dir=None, const=["Zorg.X=1"], port=None, admin_port=None)
p = subprocess.Popen(["sleep", "60"])
json.dump({"url": "http://127.0.0.1:1", "pid": p.pid, "inputs": a.serve_inputs(args, root, os.path.join(root, "tests", "verify"))}, open(st, "w"))
rc = a.serve(args, root, st); print("rc", rc); p.kill()
EOF3
expect "acceptance --serve reuses a running app with the same inputs" 0 "hergebruikt, niet opnieuw gebouwd" -- python3 -I "$T/serve-test.py" "$P/tools/lib" "$P"
rm -f "$P/.nen7510-cache/verify-run.json" "$T/serve-test.py"
expect "acceptance --const @env and @file read the value off the command line" 0 "\[\('M.A', 'uit-env'\), \('M.B', 'uit-bestand'\)\]" -- \
  env XT_SECRET=uit-env python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); open(sys.argv[2], "w").write("uit-bestand\n"); import acceptance as a; print(a.parse_consts(["M.A=@env:XT_SECRET", "M.B=@file:" + sys.argv[2]]))' "$P/tools/lib" "$T/const-file"
expect "acceptance --const @env of a missing variable exits 2" 2 "bestaat niet" -- "$P/tools/acceptance" --serve --const M.A=@env:XT_DOES_NOT_EXIST
# tools/verify-env (v0.4.0): helpers from tests/verify/helpers.json on free ports; acceptance takes their constants.
VE=$T/verify-env; mkdir -p "$VE/tests/verify"
printf '%s' '{"helpers":[{"name":"epd","command":"python3 -m http.server {port} --bind 127.0.0.1"}],"consts":{"Zorg.EpdUrl":"http://127.0.0.1:{port:epd}"}}' > "$VE/tests/verify/helpers.json"
expect "verify-env up starts a helper and resolves its constant" 0 "const    Zorg.EpdUrl=http://127.0.0.1:[0-9]+" -- sh -c "cd '$VE' && '$P/tools/verify-env' up"
expect "acceptance takes the verify-env constant (explicit --const wins)" 0 "\['Zorg.X=2', 'Zorg.EpdUrl=http://127.0.0.1:[0-9]+'\]" -- \
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import acceptance as a; print(a.helper_consts(sys.argv[2], ["Zorg.X=2"]))' "$P/tools/lib" "$VE"
expect "acceptance --kill without a served app exits 2" 2 "geen app van --serve gevonden" -- "$P/tools/acceptance" --app "$VE" --kill
expect "verify-env down stops it" 0 "stopped  epd" -- sh -c "cd '$VE' && '$P/tools/verify-env' down"
expect "acceptance --const sets the constant in the overlay" 0 "transform! 'TestData.TestWachtwoord .*defaultValue \"t-1\"" -- \
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import acceptance as a; print(a.overlay_script({}, [], "", a.parse_consts(["TestData.TestWachtwoord=t-1"])))' "$P/tools/lib"

# dossier
expect "dossier writes the file" 0 "written docs/nen7510-ontwikkeldossier.md" -- "$P/tools/dossier"
D="$P/docs/nen7510-ontwikkeldossier.md"
has "dossier: header says what stays with the ISMS" "$D" "Niet:.*ISMS van de organisatie"
has "dossier: 5W+H for 8.32" "$D" "^### 8.32 Wijzigingsbeheer"
has "dossier: wie filled from owners" "$D" "Privacy officer: @privacy"
has "dossier: frequency from profile ziekenhuis" "$D" "dagelijks, binnen 1 werkdag na elke noodtoegang \(voorstel"
has "dossier: SoA n.v.t. for physical (mendix-cloud)" "$D" "7.1-7.14 .*Deels n.v.t. .*n.v.t., omdat de app in Mendix Cloud draait"
has "dossier: log_store note (Advanced Audit Trail)" "$D" "Advanced Audit Trail"
has "dossier: QSM note" "$D" "QSM \(add-on"

# evidence v1.1.0 (since v1.0.0): complete, release criteria met, independently approved
export NEN7510_TODAY=2026-12-08
cat >"$T/tests-v110.json" <<EOF2
{"generated":"2026-12-08T11:00:00+00:00","app":"app","tool":"tools/acceptance","status":"passed","commit":"$(g rev-parse 'v1.1.0^{commit}')","dirty":false,
 "results":[{"spec":"example-behandelrelatie.spec.js","test":"t","status":"passed","duration_ms":1,"error":null}],
 "summary":{"passed":12,"failed":0,"skipped":0,"total":12,"zap":"uitgevoerd"},"zap":{"status":"uitgevoerd","high":0,"medium":0,"low":1,"info":0}}
EOF2
cat >"$T/inventory.json" <<EOF2
{"status":"ok","source":"test","commit":"$(g rev-parse 'v1.1.0^{commit}')","dirty":false,"mendix_version":"11.18.0","security_level":"production","anonymous_role":null,
 "user_roles":{"Zorgverlener":["Zorg.Zorgverlener"]},"access":[{"entity":"Zorg.Patient","role":"Zorg.Zorgverlener","rights":["read"],"xpath":"[x]"}],
 "modules":[{"name":"Zorg","marketplace":false,"version":null}],"widgets":[]}
EOF2
expect "evidence v1.1.0 complete (exit 0)" 0 "written docs/releases/v1.1.0/summary.md" -- \
  "$P/tools/evidence" v1.1.0 --since v1.0.0 --approver @po --target "Mendix Cloud productie" \
  --rollback "Vorige deployment terugzetten via Mendix Portal" --checks-json "$T/checks-ok.json" --tests "$T/tests-v110.json" --inventory "$T/inventory.json"
R="$P/docs/releases/v1.1.0"
has "evidence: summary states zip hash" "$R/summary.md" "sha256 van evidence.zip: \`[0-9a-f]{64}\`"
has "evidence: summary counts AI commits" "$R/summary.md" "Commits: 3 \(waarvan 1 met AI"
has "evidence: summary review from trailers" "$R/summary.md" "Reviewed-by/Approved-by-trailers"
has "evidence: PR #1 critical meets 2 reviewers" "$R/summary.md" "\| #1 \| .* \| critical \| carol, dave \| 2 \| ja \|"
has "evidence: release criteria met (profile ziekenhuis)" "$R/summary.md" "Release-eisen \(profiel ziekenhuis\) \| voldaan"
has "evidence: independently approved" "$R/summary.md" "Onafhankelijk goedgekeurd \| ja"
has "evidence: tested version bound to release commit" "$R/summary.md" "Geteste versie = vrijgegeven versie \| ja \| getest op de vrijgegeven commit"
has "evidence: manifest lists tests.json" "$R/manifest.json" '"name": "tests.json"'
has "evidence: .gitignore keeps zip out of git" "$R/.gitignore" "^evidence.zip$"
has "evidence: summary shows acceptance tests" "$R/summary.md" "Status: \*\*geslaagd\*\*. Geslaagd: 12, gefaald: 0"
has "evidence: green NEN038 counts as voorbereid, not in gebruik" "$R/summary.md" "^\| SSO en MFA bij de identiteitsprovider \| \*\*voorbereid\*\* \| NEN038 groen \| nodig: export"
has "evidence: summary agent-session table" "$R/summary.md" "^\| 1 \| claude-opus-5-5 \| 7 \| 2 \| 1 \| 2 \|$"
if python3 -I -B -c 'import sys,zipfile; n=zipfile.ZipFile(sys.argv[1]).namelist(); sys.exit(0 if "agent-sessions/2026-12-05_aaaa1111.json" in n and "agent-sessions/2026-12-09_bbbb2222.json" not in n else 1)' "$R/evidence.zip"
then row "evidence: zip holds only the sessions of this release" PASS; else row "evidence: zip holds only the sessions of this release" FAIL; fi
if python3 -I -B -c 'import json,sys,zipfile; z=zipfile.ZipFile(sys.argv[1]); c=json.loads(z.read("changes.json")); a=[x for x in c["commits"] if x["assisted_by"]]; sys.exit(0 if a and a[0]["assisted_by"]==["claude-code claude-opus-5-5"] and "exceptions.tsv" in z.namelist() else 1)' "$R/evidence.zip"
then row "evidence: changes.json carries Assisted-by trailer" PASS; else row "evidence: changes.json carries Assisted-by trailer" FAIL; fi
expect "evidence refuses to overwrite" 2 "already exists" -- "$P/tools/evidence" v1.1.0 --no-mendix --checks-json "$T/checks-ok.json"

# evidence v1.2.0: no approver, failed checks -> written but exit 1
export NEN7510_TODAY=2026-12-11
GIT_COMMITTER_DATE="2026-12-11T12:00:00" g tag v1.2.0
mkdir -p "$P/docs/releases/_current"
cat >"$P/docs/releases/_current/tests.json" <<'EOF2'
{"generated":"2026-12-11T10:00:00+00:00","app":"app","tool":"tools/acceptance","status":"failed","results":[
 {"spec":"example-behandelrelatie.spec.js","test":"zonder behandelrelatie: niet via de directe URL","status":"failed","duration_ms":1700,"error":"\"Jan Testpatient\" is visible"},
 {"spec":"example-noodtoegang.spec.js","test":"noodtoegang zonder reden wordt geweigerd","status":"passed","duration_ms":2000,"error":null},
 {"spec":"zap-baseline","test":"CSP Header Not Set (10038)","status":"passed","duration_ms":0,"risk":"medium","error":"medium: 1"}],
 "summary":{"passed":2,"failed":1,"skipped":0,"total":3,"zap":"uitgevoerd"},
 "zap":{"status":"uitgevoerd","high":0,"medium":1,"low":0,"info":0}}
EOF2
expect "evidence v1.2.0 not release-eligible (exit 1)" 1 "niet vrijgeefbaar: goedkeurder ontbreekt.*Modelchecks uitgevoerd en geslaagd: failed.*Acceptatietests uitgevoerd en geslaagd: failed.*noemt geen commit" -- \
  "$P/tools/evidence" v1.2.0 --target acceptatie --rollback "redeploy v1.1.0" --checks-json "$T/checks-bad.json" --no-mendix </dev/null
has "evidence: missing approver flagged in summary" "$P/docs/releases/v1.2.0/summary.md" "Goedgekeurd door \| \*\*ONTBREEKT\*\*"
has "evidence: default --since = previous tag" "$P/docs/releases/v1.2.0/summary.md" "Vorige release: \`v1.1.0\`"
has "evidence: PR #3 critical with 1 reviewer flagged" "$P/docs/releases/v1.2.0/summary.md" "\| #3 \| .* \| critical \| carol \| 2 \| \*\*nee\*\* \|"
has "evidence: picks up docs/releases/_current/tests.json" "$P/docs/releases/v1.2.0/summary.md" "Status: \*\*niet geslaagd\*\*. Geslaagd: 2, gefaald: 1"
has "evidence: summary lists the failed acceptance test" "$P/docs/releases/v1.2.0/summary.md" "\| example-behandelrelatie.spec.js \| zonder behandelrelatie: niet via de directe URL \|"
has "evidence: summary shows ZAP counts" "$P/docs/releases/v1.2.0/summary.md" "OWASP ZAP baseline: uitgevoerd \(hoog 0, middel 1, laag 0, info 0\)"
has "evidence: v1.2.0 session table (second session only)" "$P/docs/releases/v1.2.0/summary.md" "^\| 1 \| claude-sonnet-5 \| 2 \| 1 \| 0 \| 0 \|$"
has "evidence: manifest records test status" "$P/docs/releases/v1.2.0/manifest.json" '"status": "failed"'
has "evidence: v1.2.0 without inventory not complete" "$P/docs/releases/v1.2.0/summary.md" "Rolmatrix en componenteninventaris van de vrijgegeven versie \| \*\*nee\*\*"
# release_status unit cases: missing tests, tests on another commit, approver who is also an author
if python3 -I -B - "$repo/template/tools/lib" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import evidence as e
rel = {"commit": "a"*40, "approver": "bob", "target": "prod", "rollback": "r"}
ok_t = {"status": "passed", "commit": "a"*40, "dirty": False, "tool": "tools/acceptance", "n_results": 3}
ch = {"review_source": "trailers", "commits": [{"author": "Bob Builder", "email": "bob@x.nl"}],
      "stats": {"authors": ["Bob Builder"], "prs": 0, "prs_meeting_review_requirement": 0, "model_changes": 1}}
c = {"status": "passed"}; rm = {"status": "ok"}; inv = {"commit": "a"*40, "dirty": False}
crit = {"acceptance_tests": "required", "zap": "optional"}
rs = lambda t, r=rel, i=inv, cr=crit: e.release_status(r, c, t, rm, [], ch, cr, [], i)
s1 = rs({"status": "niet aangeleverd"})
s2 = rs(dict(ok_t, commit="b"*40))
s3 = rs(ok_t, dict(rel, approver="bob@x.nl"))
s4 = rs(dict(ok_t, dirty=True))
s5 = rs({"status": "passed", "commit": "a"*40, "dirty": False})              # hand-made tests.json
s6 = rs(ok_t, i={"commit": "c"*40, "dirty": False})                           # inventory of another commit
s7 = rs(ok_t, dict(rel, approver="B. Builder"))                               # looks like the author
s8 = rs(ok_t, dict(rel, approver="carol"))                                    # model change, no review data
s9 = rs({"status": "niet aangeleverd"}, cr={"acceptance_tests": "optional", "zap": "optional"})
assert not s1["evidence_complete"] and not s1["release_criteria_met"], s1
assert s2["evidence_complete"] and not s2["release_criteria_met"], s2
assert s3["release_criteria_met"] and s3["independently_approved"] is False, s3
assert not s4["release_criteria_met"], s4
assert not s5["release_criteria_met"], s5
assert not s6["release_criteria_met"], s6
assert s7["independently_approved"] == "onbekend", s7
assert s8["independently_approved"] == "onbekend", s8
assert s9["release_criteria_met"], s9
PY
then row "evidence: release_status (9 cases: tests, inventory, approver)" PASS; else row "evidence: release_status (9 cases: tests, inventory, approver)" FAIL; fi

# evidence when checks/check.sh is absent or fails (no app): recorded, exit 1
export NEN7510_TODAY=2026-12-12
expect "evidence without checks records 'niet uitgevoerd'" 1 "Modelchecks uitgevoerd en geslaagd: niet uitgevoerd" -- \
  "$P/tools/evidence" v1.2.1 --approver @po --target prod --rollback plan --no-mendix
has "evidence: summary says checks not run" "$P/docs/releases/v1.2.1/summary.md" "Niet uitgevoerd:.*check.sh niet gevonden"
mkdir -p "$P/checks"; printf '#!/usr/bin/env bash\necho "check.sh: no .mpr found" >&2; exit 2\n' >"$P/checks/check.sh"
expect "evidence with failing check.sh records exit code" 1 "Modelchecks uitgevoerd en geslaagd: niet uitgevoerd" -- \
  "$P/tools/evidence" v1.2.2 --approver @po --target prod --rollback plan --no-mendix
has "evidence: check.sh exit 2 recorded" "$P/docs/releases/v1.2.2/summary.md" "gaf geen JSON \(exit 2\)"
rm "$P/checks/check.sh"

# audit verify + tamper detection
expect "audit verify v1.1.0 PASS" 0 "Verificatie v1.1.0: PASS" -- "$P/tools/audit" verify v1.1.0
cp "$R/evidence.zip" "$T/orig.zip"
python3 -I - "$R/evidence.zip" <<'EOF'
import sys, zipfile, shutil
src = sys.argv[1]; tmp = src + ".t"
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(tmp, "w") as zo:
    for n in zi.namelist():
        data = zi.read(n)
        if n == "release.json":
            data = data.replace(b"@po", b"@xx")
        zo.writestr(n, data)
shutil.move(tmp, src)
EOF
expect "audit verify detects tampered zip" 1 "FAIL hash evidence.zip = manifest.json" -- "$P/tools/audit" verify v1.1.0
expect "audit verify names the changed file" 1 "release.json gewijzigd" -- "$P/tools/audit" verify v1.1.0
cp "$T/orig.zip" "$R/evidence.zip"
cp "$R/manifest.json" "$T/orig.manifest"
sed -i.bak 's/"approver": "@po"/"approver": "@ceo"/' "$R/manifest.json"; rm -f "$R/manifest.json.bak"
expect "audit verify detects tampered manifest" 1 "FAIL hash manifest.json = summary.md" -- "$P/tools/audit" verify v1.1.0
cp "$T/orig.manifest" "$R/manifest.json"
mv "$R/evidence.zip" "$T/moved.zip"
expect "audit verify without zip warns" 0 "WARN evidence.zip hashcontrole" -- "$P/tools/audit" verify v1.1.0
expect "audit verify --zip elsewhere" 0 "PASS hash van elk bestand" -- "$P/tools/audit" verify v1.1.0 --zip "$T/moved.zip"
mv "$T/moved.zip" "$R/evidence.zip"

# audit queries
expect "audit changes critical lists the model change" 0 "bob .*AI .*carol, dave .*OK .*mprcontents/a.mxunit" -- \
  "$P/tools/audit" changes --path critical --since 2026-12-02
expect "audit changes flags Java with 1 reviewer" 0 "carol .*TEKORT .*javasource/zorg/A.java" -- \
  "$P/tools/audit" changes --path 'javasource/*'
expect "audit changes --until limits the window" 0 "Totaal: 1 wijzigingen" -- \
  "$P/tools/audit" changes --path critical --since 2026-12-02 --until 2026-12-08
expect "audit ai counts trailers and AI co-authors" 0 "AI-ondersteunde commits vanaf 2026-12-02: 2 van 4" -- \
  "$P/tools/audit" ai --since 2026-12-02
expect "audit exceptions lists all" 0 "Alle uitzonderingen .*: 2" -- "$P/tools/audit" exceptions
NEN7510_TODAY=2027-01-15 expect "audit exceptions --expired exits 1" 1 "NEN002 .*VERLOPEN" -- "$P/tools/audit" exceptions --expired
NEN7510_TODAY=2026-12-15 expect "audit exceptions --expired none: exit 0" 0 "Verlopen uitzonderingen .*: 0" -- "$P/tools/audit" exceptions --expired
expect "audit releases lists 4 with status" 0 "v1.2.0 .*checks failed .*goedkeurder ONTBREEKT" -- "$P/tools/audit" releases --since 2026-12-01
expect "audit sessions lists both" 0 "AI-agentsessies vanaf 2026-12-01: 2" -- "$P/tools/audit" sessions --since 2026-12-01
expect "audit sessions --since filters" 0 "Totaal: 2 toolaanroepen, 1 bestanden" -- "$P/tools/audit" sessions --since 2026-12-06
expect "audit sessions --json" 0 '"session_id": "aaaa1111-0000"' -- "$P/tools/audit" sessions --json
expect "evidence refuses version _current" 2 "version may hold" -- "$P/tools/evidence" _current --no-mendix
expect "audit releases --json" 0 '"version": "v1.1.0"' -- "$P/tools/audit" releases --json

# steekproef
expect "steekproef PASS on complete release" 0 "Resultaat: 1 PASS, 0 FAIL" -- \
  "$P/tools/audit" steekproef --period 2026-12-08..2026-12-08 --n 5 --seed 7
expect "steekproef FAIL on missing approver" 1 "FAIL goedkeurder vastgelegd +ontbreekt" -- \
  "$P/tools/audit" steekproef --period 2026-12-11..2026-12-11 --n 1 --seed 7
expect "steekproef over all releases fails overall" 1 "Resultaat: 1 PASS, 3 FAIL van 4" -- \
  "$P/tools/audit" steekproef --period 2026-12-01..2026-12-31 --n 10 --seed 1
s1=$("$P/tools/audit" steekproef --period 2026-12-01..2026-12-31 --n 2 --seed 42 2>&1 | grep -E '^v[0-9]' | tr '\n' ' ')
s2=$("$P/tools/audit" steekproef --period 2026-12-01..2026-12-31 --n 2 --seed 42 2>&1 | grep -E '^v[0-9]' | tr '\n' ' ')
[ -n "$s1" ] && [ "$s1" = "$s2" ] && row "steekproef is reproducible with --seed" PASS || row "steekproef is reproducible with --seed" FAIL

# kwartaalrapport
mkdir -p "$P/docs/logreview"
cat >"$P/docs/logreview/2026-12.csv" <<'EOF'
date,type,reviewer,outcome
2026-12-02,noodtoegang,@privacy,ok
2026-12-03,noodtoegang,@privacy,afwijking: geen reden ingevuld; actie VA-2
2026-12-15,steekproef,@privacy,ok
2026-12-20,uitzonderingen,@ciso,ok
2026-09-30,steekproef,@privacy,ok
EOF
expect "kwartaalrapport --init creates verbeteracties" 0 "written docs/verbeteracties.md" -- "$P/tools/kwartaalrapport" --init
printf '| VA-1 | 2026-11-01 | pentest | XSS in zoekveld oplossen | @dev | 2026-12-01 | open |\n| VA-2 | 2026-12-03 | logcontrole | Reden verplicht maken | @po | 2027-02-01 | bezig |\n| VA-0 | 2026-10-01 | audit | CODEOWNERS | @ciso | 2026-11-01 | gesloten |\n' >>"$P/docs/verbeteracties.md"
NEN7510_TODAY=2026-12-23 expect "kwartaalrapport 2026Q4 writes the report" 0 "written docs/rapportages/2026Q4.md" -- \
  "$P/tools/kwartaalrapport" --quarter 2026Q4
K="$P/docs/rapportages/2026Q4.md"
has "kwartaal: release count" "$K" "\| Releases \| 4 \(bewijs compleet en release-eisen voldaan: 1; onafhankelijk goedgekeurd: 1\)"
has "kwartaal: AI share" "$K" "Aandeel AI-ondersteund.*\| 2 \(33%\)"
has "kwartaal: review coverage from trailers" "$K" "2 van 3 wijzigingsverzoeken hadden de vereiste reviewers"
has "kwartaal: noodtoegang behind profile" "$K" "Controle noodtoegang .*\| 2 \| >= 60 \| 1 \| \*\*achter\*\*"
has "kwartaal: Q3 row excluded from Q4" "$K" "Steekproef inzagelog .*\| 1 \| >= 3 \|"
has "kwartaal: open actions with overdue" "$K" "Open: 2, waarvan over de deadline: 1"
has "kwartaal: management review 9.3 section" "$K" "Directiebeoordeling \(NEN 7510-1 9.3\)"
has "kwartaal: expired exception counted" "$K" "Verlopen op 2026-12-31: 1"
expect "kwartaalrapport rejects bad quarter" 2 "2027Q1" -- "$P/tools/kwartaalrapport" --quarter 2027-1

# v0.3.5 (review H06): prepared vs commissioned per external control
if python3 -I -B - "$repo/template/tools/lib" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import evidence as e
ch = {"sso_by_agent": "prepare", "mfa": "idp-enforced", "rest_auth_patient_data": "mtls"}
green = {"findings": []}
red = {"findings": [{"rule": "NEN035", "severity": "error", "excepted": False}]}
st = lambda c, k, g: {x["control"]: x["status"] for x in e.commissioning(c, k, g)}
assert st(ch, green, {}) == {"sso-mfa": "voorbereid", "exchange": "voorbereid"}
assert st(ch, green, {"exchange": "/tmp/akkoord.pdf"})["exchange"] == "in gebruik genomen"
assert st(ch, red, {"exchange": "/tmp/akkoord.pdf"})["exchange"] == "niet voorbereid"
assert st(dict(ch, rest_auth_patient_data="none", sso_by_agent="no"), green, {}) == {"sso-mfa": "niet van toepassing", "exchange": "niet van toepassing"}
assert st(ch, {"status": "niet uitgevoerd"}, {"sso-mfa": "x"})["sso-mfa"] == "niet voorbereid"
PY
then row "evidence: commissioning prepared/commissioned states" PASS; else row "evidence: commissioning prepared/commissioned states" FAIL; fi
expect "evidence --commissioned rejects an unknown control" 2 "expects sso-mfa=FILE" -- "$P/tools/evidence" v9.9.9 --commissioned idp=x --no-mendix

# v0.3.5 (review H08): the admin password goes into throw-away copies only, never into the committed model
expect "set-admin-password without --disposable exits 2" 2 "only for a disposable copy" -- "$P/tools/set-admin-password" "$P"
expect "set-admin-password refuses the project itself" 2 "is the project itself" -- "$P/tools/set-admin-password" --disposable "$P"
expect "acceptance overlay sets a random admin password in the copy" 0 "transform! \(car \(documents 'ProjectSecurity\)\).*adminPassword \"r-1\"" -- \
  python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import acceptance as a; print(a.overlay_script({}, [], "", (), admin_password="r-1"))' "$P/tools/lib"

# bin/setup (v0.3.5, review M01/F09, H01/F02, H03/F04, F05, L02): multi-word answers round-trip, the installed files per
# choice, CODEOWNERS covers the model, no machine artefacts, an empty exceptions register, and --force never overwrites
# a project-owned file.
SP="$T/setup-app"; mkdir -p "$SP"; git -C "$SP" init -q
setup_args=(--set ai_tool=claude-code --set model_access=enterprise-zdr --set hosting=mendix-cloud --set vcs_ci=github
  --set log_store=app-entity --set idp=entra-id --set sso_by_agent=prepare --set mfa=idp-enforced --set rest_auth_patient_data=mtls
  --set anonymous=no --set review=human-only --set qsm=no --set profile=middel --set rto=4h --set rpo=1h
  --set field_encryption=bsn+health+contact --set name_search=plain --set app_language=nl_NL --set feedback_widget=remove --set app_ai=none --set identity_entity=Zorg.Patient --set owner=@team-sec
  --set "owner_product=P. de Wit" --set "owner_security=S. Jansen" --set owner_privacy=@fg --set owner_dev=@dev --set "owner_management=D. van Dijk")
expect "setup installs non-interactively (exit 0)" 0 "Bootstrap: record the baseline" -- "$repo/bin/setup" "$SP" "${setup_args[@]}"
has "setup: owner with spaces round-trips into .nen7510-choices" "$SP/.nen7510-choices" "^owner_product=P\. de Wit$"
has "setup: app_language into .nen7510-choices (NEN040)" "$SP/.nen7510-choices" "^app_language=nl_NL$"
has "setup: feedback_widget into .nen7510-choices (NEN042)" "$SP/.nen7510-choices" "^feedback_widget=remove$"
has "setup: app_ai into .nen7510-choices (skill ai-in-app)" "$SP/.nen7510-choices" "^app_ai=none$"
# identity_entity=none (v0.3.8): needs a reason; writes "none identity"; dossier_content is refused with it.
SN="$T/setup-none"; mkdir -p "$SN"; git -C "$SN" init -q
none_args=(); for a in "${setup_args[@]}"; do [ "$a" = "identity_entity=Zorg.Patient" ] && a="identity_entity=none"; none_args+=("$a"); done
expect "setup: identity_entity=none without a reason exits 2" 2 "identity_entity=none needs a reason" -- "$repo/bin/setup" "$SN" "${none_args[@]}"
expect "setup: identity_entity=none with a reason installs" 0 "identity_entity=none: the app stores no patient data" -- "$repo/bin/setup" "$SN" "${none_args[@]}" --set "identity_reason=EPD is leidend, alleen live gelezen"
has "setup: none identity in checks/dossier-entities.txt" "$SN/checks/dossier-entities.txt" "^none identity$"
has "setup: the none reason in keuzes.md" "$SN/keuzes.md" "de app slaat geen patiëntgegevens op. Reden: EPD is leidend"
ai_args=(); for a in "${setup_args[@]}"; do [ "$a" = "app_ai=none" ] && a="app_ai=other-with-reason"; ai_args+=("$a"); done
mkdir -p "$T/setup-ai"
expect "setup: app_ai=other-with-reason without a reason exits 2" 2 "missing choice app_ai_reason" -- "$repo/bin/setup" "$T/setup-ai" "${ai_args[@]}"
has "setup: owner with spaces in keuzes.md" "$SP/keuzes.md" "^\| Directie \(ISMS\) \| D\. van Dijk \|$"
for f in .github/workflows/nen7510-checks.yml .github/workflows/nen7510-acceptance.yml .github/pull_request_template.md \
         .github/CODEOWNERS checks/check.sh tools/acceptance .claude/settings.json vendor/modules/NEN7513InzageLog.mpk; do
  if [ -f "$SP/$f" ]; then row "setup installs $f" PASS; else row "setup installs $f" FAIL; fi
done
for pat in '^/\*\.mpr ' '^/mprcontents/ ' '^/theme/ ' '^/javascriptsource/ ' '^/javasource/ ' '^/\.nen7510-choices ' \
           '^/checks/dossier-entities\.txt ' '^/checks/exceptions\.tsv '; do
  has "setup: CODEOWNERS covers ${pat#^/}" "$SP/.github/CODEOWNERS" "$pat+@team-sec$"
done
if [ -z "$(find "$SP" \( -name __pycache__ -o -name '*.pyc' -o -name .DS_Store \) -print)" ]; then row "setup copies no __pycache__/.pyc/.DS_Store" PASS
else row "setup copies no __pycache__/.pyc/.DS_Store" FAIL; fi
has "setup: empty exceptions register with header" "$SP/checks/exceptions.tsv" "^rule	target	reason	owner	approved_by	expires$"
if [ "$(grep -cv '^#' "$SP/checks/exceptions.tsv")" = 1 ]; then row "setup: exceptions register holds no rows" PASS; else row "setup: exceptions register holds no rows" FAIL; fi
printf 'Eigen spec van het team\n' >"$SP/docs/spec.md"; printf '# lokaal\n' >>"$SP/tools/model-sig"
before=$(cd "$SP" && find . -type f ! -path './.git/*' | sort | xargs shasum | shasum)
expect "setup --force --dry-run lists the managed update" 0 "would update  tools/model-sig" -- "$repo/bin/setup" "$SP" "${setup_args[@]}" --force --dry-run
after=$(cd "$SP" && find . -type f ! -path './.git/*' | sort | xargs shasum | shasum)
if [ "$before" = "$after" ]; then row "setup --dry-run writes nothing" PASS; else row "setup --dry-run writes nothing" FAIL; fi
expect "setup --force keeps a project-owned file, writes .new" 0 "kept     docs/spec.md; harness version in docs/spec.md.new" -- "$repo/bin/setup" "$SP" "${setup_args[@]}" --force
has "setup --force: project-owned docs/spec.md untouched" "$SP/docs/spec.md" "^Eigen spec van het team$"
if cmp -s "$SP/docs/spec.md.new" "$repo/template/docs/spec.md" && cmp -s "$SP/tools/model-sig" "$repo/template/tools/model-sig"
then row "setup --force: .new holds the harness version; managed file updated" PASS
else row "setup --force: .new holds the harness version; managed file updated" FAIL; fi

# v0.3.9: an upgrade refuses a dirty git tree and never writes the person-owned dossier-entities.txt
SG=$T/setup-git; mkdir -p "$SG"; "$repo/bin/setup" "$SG" "${setup_args[@]}" >/dev/null 2>&1
( cd "$SG" && git init -q && git add -A && git -c user.email=t@t -c user.name=t commit -qm init )
printf '# alleen commentaar\n' > "$SG/checks/dossier-entities.txt"; ( cd "$SG" && git -c user.email=t@t -c user.name=t commit -qam leeg )
echo x >> "$SG/docs/spec.md"
expect "setup --force refuses a dirty working tree (exit 3)" 3 "refusing to upgrade: .* has uncommitted changes" -- "$repo/bin/setup" "$SG" "${setup_args[@]}" --force
( cd "$SG" && git checkout -q -- docs/spec.md )
expect "setup --force proposes, never writes, the identity line" 0 "proposal checks/dossier-entities.txt names no identity entity" -- "$repo/bin/setup" "$SG" "${setup_args[@]}" --force
if grep -q identity "$SG/checks/dossier-entities.txt"; then row "setup --force leaves dossier-entities.txt unchanged" FAIL; else row "setup --force leaves dossier-entities.txt unchanged" PASS; fi

# Optional: model inventory with the official Mendix CLI on the defect fixture (read-only)
if command -v mendix >/dev/null 2>&1 && [ -d "$repo/test-app/defects" ]; then
  out=$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import evidence as e; i=e.mendix_inventory(sys.argv[2], False); print(i["status"], i.get("security_level"), i.get("mendix_version"), len(i["access"]), any(m["name"]=="Zorg" for m in i["modules"]), len(i["widgets"]), i.get("reason",""))' \
    "$repo/template/tools/lib" "$repo/test-app/defects" 2>&1)
  case "$out" in "ok prototype 11."*" True "*) row "inventory via mendix script run (test-app/defects)" PASS ;;
    *) row "inventory via mendix script run (test-app/defects)" FAIL; echo "    $out" ;; esac
else
  row "inventory via mendix script run (no CLI or fixture)" SKIP
fi

echo
[ "$fail" = 0 ] && echo "ALL $n TESTS PASS" || echo "SOME TESTS FAILED"
exit "$fail"
