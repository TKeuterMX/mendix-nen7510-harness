#!/usr/bin/env bash
# NEN 7510 / NEN 7513 checks for a Mendix app, in one command. Read-only: nothing here saves the model.
#
#   checks/check.sh [--fast] [--sarif out.sarif] [--json out.json] [app-dir-or-mpr]
#
# Runs three parts and prints one line per finding, "CODE severity Location: message (control X)":
#   a. mendix app check with security recommendations (and Best Practice unless --fast). Errors fail; warnings show,
#      except warnings in Marketplace modules (you do not own that code; errors there still fail).
#   b. the NEN rules in checks/nen-rules/*.scm, as one read-only script run of the official Mendix CLI.
#   c. checks/bsn-scan.py over the git-tracked files (real-looking BSNs).
# --fast skips Best Practice and its warnings (pre-commit hook, under 2 minutes); CI runs without --fast.
# --sarif writes one SARIF 2.1.0 file: the app check runs plus a run "nen7510-harness" with the NEN and BSN findings.
# --json writes the machine-readable result of docs/CONTRACTS.md (findings, exceptions, timing).
# checks/exceptions.tsv excepts accepted findings (reported, not failing; EXC001 expired, EXC002 incomplete row).
# checks/dossier-entities.txt must list exactly the [NEN7513]-tagged entities (else NEN013).
# A baseline checks/app-check-baseline.json (mendix app check --write-baseline) hides findings accepted before.
# Exit 0 = no error findings, 1 = error findings, 2 = tool error (CLI missing, app unreadable, a rule broke).
# Only the official Mendix CLI (mendix, Mendix 11.12+) is used.
set -u
export DENO_NO_UPDATE_CHECK=1

here=$(cd "$(dirname "$0")" && pwd)
fast=0; sarif=""; json=""; app=""
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) fast=1 ;;
    --sarif) shift; sarif="${1:-}" ;;
    --json) shift; json="${1:-}" ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    -*) echo "check.sh: unknown option $1" >&2; exit 2 ;;
    *) app="$1" ;;
  esac
  shift
done
[ -n "$app" ] || app=$(dirname "$here")
if [ -d "$app" ]; then
  mpr=$(ls "$app"/*.mpr 2>/dev/null | head -1)
  root=$(cd "$app" && pwd)
else
  mpr="$app"; root=$(cd "$(dirname "$app")" && pwd)
fi
if [ -z "$mpr" ] || [ ! -f "$mpr" ]; then echo "check.sh: no .mpr found in $app" >&2; exit 2; fi
mendix=$(command -v mendix || echo "$HOME/.local/bin/mendix")
if [ ! -x "$mendix" ]; then echo "check.sh: the official Mendix CLI 'mendix' is not installed" >&2; exit 2; fi
case "$sarif" in ''|/*) ;; *) sarif="$PWD/$sarif" ;; esac
case "$json" in ''|/*) ;; *) json="$PWD/$json" ;; esac

work=$(mktemp -d "${TMPDIR:-/tmp}/nen-check.XXXXXX")
trap 'rm -rf "$work"' EXIT
tool_error=0
t0=$(date +%s)

# a. mendix app check
flags="--enable-security-recommendations -w"
[ "$fast" = 1 ] || flags="$flags -b"
baseline=""
[ -f "$root/checks/app-check-baseline.json" ] && baseline="--baseline $root/checks/app-check-baseline.json"
# shellcheck disable=SC2086
"$mendix" app check "$mpr" $flags $baseline --read-only-cache --sarif "$work/appcheck.sarif" --fail-on error \
  >"$work/appcheck.txt" 2>&1
rc=$?
if [ "$rc" -gt 1 ]; then
  echo "check.sh: mendix app check failed (exit $rc):" >&2; tail -5 "$work/appcheck.txt" >&2; tool_error=1
fi
t1=$(date +%s)

# b. NEN rules: all rules in one run; if that run breaks, run each rule alone so one broken rule does not hide the rest.
rules_dir="$here/nen-rules"
run_rules() { # $1 = output file, rest = rule files
  local out="$1"; shift
  local script="$work/rules.scm" f calls=""
  for f in "$@"; do calls="$calls ($(basename "$f" .scm | tr 'A-Z' 'a-z'))"; done
  { echo '(import (scheme base) (scheme char) (mendix))'
    cat "$rules_dir/_lib.scm" "$@"
    echo '(show (string-append "#modules|" (string-join (map nen-str (nen-module-names)) " ")))'
    echo '(show (string-append "#dossier|" (string-join (map nen-str (nen-dossier-names)) " ")))'
    echo "(for-each show (append$calls))"
    echo '"nen-rules-done"'
  } >"$script"
  "$mendix" script run "$mpr" "$script" --lines-only --value --output-limit 10000000 --time 600 --fuel 1000000000 >"$out" 2>"$out.err"
}
rule_files=$(ls "$rules_dir"/NEN*.scm)
# shellcheck disable=SC2086
if run_rules "$work/all.out" $rule_files && grep -q '"nen-rules-done"' "$work/all.out"; then
  grep -E '^"(NEN|#modules|#dossier)' "$work/all.out" >"$work/nen.txt"
else
  : >"$work/nen.txt"
  for f in $rule_files; do
    if run_rules "$work/one.out" "$f" && grep -q '"nen-rules-done"' "$work/one.out"; then
      grep -E '^"(NEN|#modules|#dossier)' "$work/one.out" | sort -u >>"$work/nen.txt"
    else
      echo "check.sh: rule $(basename "$f") failed:" >&2; head -5 "$work/one.out.err" "$work/one.out" >&2; tool_error=1
    fi
  done
fi
t2=$(date +%s)

# c. BSN scan
python3 -I "$here/bsn-scan.py" --json "$root" >"$work/bsn.json"
[ $? -gt 1 ] && { echo "check.sh: bsn-scan failed" >&2; echo '[]' >"$work/bsn.json"; tool_error=1; }
t3=$(date +%s)

echo "{\"appcheck\": $((t1 - t0)), \"nen\": $((t2 - t1)), \"bsn\": $((t3 - t2))}" >"$work/timing.json"
version=""
[ -f "$root/.nen7510-harness" ] && version=$(sed -n 's/^version=//p' "$root/.nen7510-harness" | head -1)
[ -n "$version" ] || version=$(git -C "$here" describe --tags --always 2>/dev/null || echo dev)
echo "$version" >"$work/version.txt"
mode=full; [ "$fast" = 1 ] && mode=fast
set -- "$work" --root "$root" --mode "$mode"
[ -n "$sarif" ] && set -- "$@" --sarif "$sarif"
[ -n "$json" ] && set -- "$@" --json "$json"
python3 -I "$here/report.py" "$@"
rc=$?
echo "timing: app check $((t1 - t0))s, NEN rules $((t2 - t1))s, BSN scan $((t3 - t2))s, total $((t3 - t0))s$([ "$fast" = 1 ] && echo ' (--fast)')"
[ "$rc" -gt 1 ] && exit 2
[ "$tool_error" = 1 ] && exit 2
exit "$rc"
