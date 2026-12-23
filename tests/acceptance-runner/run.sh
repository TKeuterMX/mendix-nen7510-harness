#!/usr/bin/env bash
# End-to-end test of tools/acceptance on this machine: builds a small patient app with the official Mendix CLI
# (app.scm: treatment relationship, inzage log, break-the-glass, privacy-officer page), installs the template's tools/
# and tests/acceptance/ into it, and runs tools/acceptance against it.
#   tests/acceptance-runner/run.sh [--broken] [--zap] [extra tools/acceptance options]
# --broken plants defects (patient access without the treatment-relationship XPath, no inzage event on opening,
# break-the-glass without the reason check) to prove the example specs fail on them: expect exit 1.
# Needs: mendix 0.9.0-beta with an 11.18 toolchain (mendix toolchain list), a JDK 21+, Node 20+, npm (Playwright 1.66.1
# + chromium: npx playwright install chromium), python3; docker for --zap. Exit = tools/acceptance's exit code.
set -u
export DENO_NO_UPDATE_CHECK=1
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
out="$repo/test-app/acceptance"
scm="$here/app.scm"
if [ "${1:-}" = "--broken" ]; then
  shift; scm="$repo/test-app/app-broken.scm"; mkdir -p "$repo/test-app"
  sed -e "s|'read-only '(xpath \"\[Zorg.Patient_Behandelaar = '\[%CurrentUser%\]'\]\")|'read-only|" \
      -e "s|(1 call Zorg.SUB_Inzage_Log (Actie \"'Geopend'\") (PatientNaam \"\$Patient/Naam\"))|(1 log info \"'Zorg'\" \"geen inzage-event\")|" \
      -e "s|(1 decision \"\$Noodtoegang/Reden != empty and trim(\$Noodtoegang/Reden) != ''\"|(1 decision \"true\"|" \
      "$here/app.scm" >"$scm"
  [ "$(diff "$here/app.scm" "$scm" | grep -c '^>')" = 3 ] || { echo "run.sh: --broken did not plant all 3 defects" >&2; diff "$here/app.scm" "$scm"; exit 2; }
fi
rm -rf "$out" "$out.new"; mkdir -p "$repo/test-app"
"$mendix" app create --target-version 11.18 --app-name AccApp --output-dir "$out.new" >/dev/null || { echo "run.sh: app create failed" >&2; exit 2; }
"$mendix" script run "$out.new/AccApp.mpr" "$scm" --value >"$out.log" 2>&1 && grep -q app-saved "$out.log" \
  || { echo "run.sh: app.scm failed:" >&2; cat "$out.log" >&2; exit 2; }
rm -f "$out.log"; mv "$out.new" "$out"
cp -R "$repo/template/tools" "$out/tools"; rm -rf "$out/tools/lib/__pycache__"
mkdir -p "$out/tests"; cp -R "$repo/template/tests/acceptance" "$out/tests/acceptance"
# Reuse a cached node_modules between runs (Playwright download is ~10 MB, browsers live in the Playwright cache).
cache="$repo/test-app/.acceptance-node_modules"
[ -d "$cache" ] && cp -R "$cache" "$out/tests/acceptance/node_modules"
NEN7510_PROJECT="$out" "$out/tools/acceptance" --app "$out" "$@"
rc=$?
[ -d "$cache" ] || [ ! -d "$out/tests/acceptance/node_modules" ] || cp -R "$out/tests/acceptance/node_modules" "$cache"
echo "== tests.json: $out/docs/releases/_current/tests.json"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("status"), d["summary"]); [print("  %-8s %s :: %s%s" % (r["status"], r["spec"], r["test"], ("  -- " + r["error"].splitlines()[0][:150]) if r.get("error") else "")) for r in d["results"]]; print("reason:", d.get("reason","")[:1500]) if d.get("reason") else None' "$out/docs/releases/_current/tests.json"
exit $rc
