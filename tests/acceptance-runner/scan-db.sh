#!/usr/bin/env bash
# End-to-end test of tools/acceptance --scan-db (field encryption, skill field-encryption): builds the small patient app
# of app.scm (plain BSN, no encryption), seeds one synthetic patient through tools/acceptance --serve, and expects
# --scan-db to find that BSN (exit 1) and not an unseeded one. Proves the scan sees the throw-away run's database.
#   tests/acceptance-runner/scan-db.sh [--port N --admin-port M]   (default 18510/18511)
# Needs what run.sh needs (mendix with an 11.18 toolchain, JDK 21+). Exit 0 = the scan behaved as expected.
set -u
export DENO_NO_UPDATE_CHECK=1
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../.." && pwd)
mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
port=18510; aport=18511
while [ $# -gt 0 ]; do case "$1" in --port) shift; port=$1;; --admin-port) shift; aport=$1;; esac; shift; done
out="$repo/test-app/scan"
rm -rf "$out"; mkdir -p "$repo/test-app"
"$mendix" app create --target-version 11.18 --app-name AccApp --output-dir "$out" >/dev/null || { echo "app create failed" >&2; exit 2; }
"$mendix" script run "$out/AccApp.mpr" "$here/app.scm" --value 2>&1 | grep -q app-saved || { echo "app.scm failed" >&2; exit 2; }
cp -R "$repo/template/tools" "$out/tools"; rm -rf "$out/tools/lib/__pycache__"
mkdir -p "$out/tests/verify"
printf '{"entity": "Administration.Account", "users": [{"key": "zv1", "name": "zv1", "roles": ["Zorgverlener"], "password_env": "VFY_PW_ZV1"}]}\n' >"$out/tests/verify/users.json"
cat >"$out/tests/verify/seed.scm" <<'S'
(create-module! 'VerifySeed)
(create-microflow! 'VerifySeed
  '(microflow ASU_Seed (returns Boolean)
     (1 create P Zorg.Patient (set Zorg.Patient.Naam "'Jan Testpatient'") (set Zorg.Patient.BSN "'999990019'") (commit))
     (2 end "true")))
(seed-after-startup! 'VerifySeed.ASU_Seed)
S
NEN7510_PROJECT="$out" "$out/tools/acceptance" --app "$out" --serve --port "$port" --admin-port "$aport" || exit 2
NEN7510_PROJECT="$out" "$out/tools/acceptance" --app "$out" --scan-db 999990019 999990027 | tee "$out/scan.txt"; rc=${PIPESTATUS[0]}
NEN7510_PROJECT="$out" "$out/tools/acceptance" --app "$out" --stop
if [ "$rc" = 1 ] && grep -q '^FOUND 999\*\*\*\*19' "$out/scan.txt" && grep -q '^absent 999\*\*\*\*27' "$out/scan.txt"; then
  echo "PASS scan-db finds the seeded plain BSN and not the unseeded one"; exit 0
fi
echo "FAIL scan-db (exit $rc)"; exit 1
