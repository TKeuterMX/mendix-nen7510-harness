#!/usr/bin/env bash
# Build the NEN fixture app with the official Mendix CLI (Mendix 11.18).
#   tests/fixture/build.sh [--clean] [out-dir]
# Without --clean: one planted defect per NEN rule (defects.scm). With --clean: the same app with every defect fixed
# (clean.scm). Default out-dir: <repo>/test-app/defects or <repo>/test-app/clean (gitignored scratch).
set -eu
export DENO_NO_UPDATE_CHECK=1
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
variant=defects
[ "${1:-}" = "--clean" ] && { variant=clean; shift; }
out=${1:-"$repo/test-app/$variant"}
mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
case "$out" in
  "$repo"/test-app/*|/tmp/*|"${TMPDIR:-/tmp}"*) rm -rf "$out" ;;
  *) [ ! -e "$out" ] || { echo "build.sh: $out exists; remove it or pick a path under test-app/" >&2; exit 2; } ;;
esac
mkdir -p "$(dirname "$out")"
tmp="$out.new"; rm -rf "$tmp"
"$mendix" app create --target-version 11.18 --app-name NenFixture --output-dir "$tmp" >/dev/null
"$mendix" script run "$tmp/NenFixture.mpr" "$here/$variant.scm" --value >"$tmp.log" 2>&1 || {
  echo "build.sh: $variant.scm failed:" >&2; cat "$tmp.log" >&2; exit 2; }
grep -q 'app-saved' "$tmp.log" || { echo "build.sh: $variant.scm did not save:" >&2; cat "$tmp.log" >&2; exit 2; }
rm -f "$tmp.log"
# checks/dossier-entities.txt (docs/CONTRACTS.md). Defects: lists Notitie (not tagged) and leaves out Afspraak (tagged),
# so NEN013 (b) fires both ways. Clean: exactly the persistent tagged set, Patient marked identity ([PATIENT-IDENTITY]);
# the non-persistent NotitieWeergave and NoodtoegangAanvraag (tagged) are not listed: they inherit the classification.
mkdir -p "$tmp/checks"
if [ "$variant" = clean ]; then
  printf '# Dossier entities ([NEN7513]); change only by PR\nZorg.Patient identity\nZorg.Afspraak\nZorg.Notitie\n' >"$tmp/checks/dossier-entities.txt"
  # NEN040: the clean fixture's static login page is Dutch (the defects fixture keeps the blank app's English page).
  sed -i.bak -e 's/>Sign in</>Inloggen</g' -e 's/>User name</>Gebruikersnaam</g' -e 's/>Password</>Wachtwoord</g' \
    -e 's/placeholder="User name"/placeholder="Gebruikersnaam"/' -e 's/placeholder="Password"/placeholder="Wachtwoord"/' \
    -e 's/<html>/<html lang="nl">/' -e 's/<html lang="[^"]*"/<html lang="nl"/' "$tmp/theme/web/login.html" && rm -f "$tmp/theme/web/login.html.bak"
else
  printf 'Zorg.Patient\nZorg.Notitie\n' >"$tmp/checks/dossier-entities.txt"
fi
mv "$tmp" "$out"
echo "$out/NenFixture.mpr"
