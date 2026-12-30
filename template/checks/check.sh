#!/usr/bin/env bash
# NEN 7510 / NEN 7513 checks for a Mendix app, in one command. Read-only: nothing here saves the model.
#
#   checks/check.sh [--fast] [--sarif out.sarif] [--json out.json] [app-dir-or-mpr]
#
# Runs five parts and prints one line per finding, "CODE severity Location: message (control X)":
#   a. mendix app check with security recommendations (and Best Practice unless --fast). Errors fail; warnings show,
#      except warnings in Marketplace modules (you do not own that code; errors there still fail).
#   b. the NEN rules in checks/nen-rules/*.scm, as one read-only script run of the official Mendix CLI.
#   c. checks/bsn-scan.py over the git-tracked files (real-looking BSNs).
#   d. checks/vuln-scan.py: JARs, widgets and Marketplace modules against OSV (control 8.8). Full mode only.
#      OSV unreachable (proxy) = warning VULN000, never a silent pass. NEN_OSV_OFFLINE=<dir> or NEN_OSV_URL=<url>
#      point it at an OSV dump or mirror.
#   e. checks/secret-scan.py over the git-tracked files (committed credentials; also gitleaks when installed).
# --fast skips Best Practice and its warnings and the vulnerability scan (pre-commit hook, under 2 minutes);
# CI runs without --fast.
# --sarif writes one SARIF 2.1.0 file: the app check runs plus a run "nen7510-harness" with the NEN and BSN findings.
# --json writes the machine-readable result of docs/CONTRACTS.md (findings, exceptions, timing).
# checks/exceptions.tsv excepts accepted findings (reported, not failing; EXC001 expired, EXC002 incomplete row).
# checks/dossier-entities.txt must list exactly the [NEN7513]-tagged entities, and mark exactly the [PATIENT-IDENTITY]
# ones with "identity" (else NEN013).
# A baseline checks/app-check-baseline.json (mendix app check --write-baseline) hides findings accepted before.
# Exit 0 = no error findings, 1 = error findings, 2 = tool error (CLI missing, app unreadable or locked, a rule broke);
# on exit 2 the summary reads "summary: INCOMPLETE - <part> could not run (<reason>)", never a bare error count.
# Only the official Mendix CLI (mendix, Mendix 11.12+) is used.
set -u
export DENO_NO_UPDATE_CHECK=1
# mendix app check needs a JDK (CE6208 without one). Find it when JAVA_HOME is unset or wrong.
if [ ! -x "${JAVA_HOME:-/nonexistent}/bin/java" ]; then
  jh=$(/usr/libexec/java_home -v 21+ 2>/dev/null) || jh=""
  [ -z "$jh" ] && command -v java >/dev/null 2>&1 && jh=$(cd "$(dirname "$(readlink -f "$(command -v java)" 2>/dev/null || command -v java)")/.." && pwd)
  [ -n "$jh" ] && export JAVA_HOME="$jh"
fi

here=$(cd "$(dirname "$0")" && pwd)
fast=0; sarif=""; json=""; app=""
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) fast=1 ;;
    --sarif) shift; sarif="${1:-}" ;;
    --json) shift; json="${1:-}" ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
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
# A part that could not run is written to incomplete.txt ("source|reason"): report.py then prints
# "summary: INCOMPLETE - ..." instead of an error count that would read as a pass.
incomplete() { tool_error=1; printf '%s|%s\n' "$1" "$(printf '%s' "$2" | tr '\n|' '  ' | cut -c1-200)" >>"$work/incomplete.txt"; }
t0=$(date +%s)

# The CLI refuses an app that another process holds open ("already open in another process"; the agent's own MCP
# session does that). The checks are read-only, so they then run on a copy of the saved model (without the .lock file).
lock_note=""
use_copy() {
  [ -z "$lock_note" ] || return 0
  rsync -a --exclude '*.lock' --exclude deployment --exclude .git --exclude node_modules --exclude theme-cache \
    --exclude .nen7510-cache --exclude .mendix-cache --exclude tests --exclude docs "$(dirname "$mpr")/" "$work/model/" 2>/dev/null \
    || { incomplete "model copy" "the app is open in another process and copying it failed"; return 1; }
  mpr="$work/model/$(basename "$mpr")"
  lock_note="the app was open in another process; checked a copy of the saved model"
  echo "check.sh: $lock_note" >&2
}
lockpid=$(sed -n 's/.*"ProcessId":\([0-9][0-9]*\).*/\1/p' "$mpr.lock" 2>/dev/null)
[ -n "$lockpid" ] && kill -0 "$lockpid" 2>/dev/null && use_copy

# a. mendix app check
flags="--enable-security-recommendations -w"
[ "$fast" = 1 ] || flags="$flags -b"
baseline=""
[ -f "$root/checks/app-check-baseline.json" ] && baseline="--baseline $root/checks/app-check-baseline.json"
# shellcheck disable=SC2086
"$mendix" app check "$mpr" $flags $baseline --read-only-cache --sarif "$work/appcheck.sarif" --fail-on error \
  >"$work/appcheck.txt" 2>&1
rc=$?
if [ "$rc" -gt 1 ] && grep -q "already open in another process" "$work/appcheck.txt" && use_copy; then
  # shellcheck disable=SC2086
  "$mendix" app check "$mpr" $flags $baseline --read-only-cache --sarif "$work/appcheck.sarif" --fail-on error \
    >"$work/appcheck.txt" 2>&1
  rc=$?
fi
if [ "$rc" -gt 1 ]; then
  echo "check.sh: mendix app check failed (exit $rc):" >&2; tail -5 "$work/appcheck.txt" >&2
  incomplete "app check" "exit $rc: $(grep -v '^[[:space:]]*$' "$work/appcheck.txt" | tail -1)"
fi
t1=$(date +%s)

# b. NEN rules: all rules in one run; if that run breaks, run each rule alone so one broken rule does not hide the rest.
rules_dir="$here/nen-rules"
# Setup choices the rules need (.nen7510-choices; docs/CONTRACTS.md). No file or an unknown value: the strictest
# (field_encryption=bsn+health+contact, name_search=plain, sso_by_agent=yes, mfa=idp-enforced, log_store=app-entity).
# NEN036 reads the first two, NEN038 sso_by_agent and mfa, NEN039 log_store, NEN040 app_language (default nl_NL),
# NEN042 feedback_widget (default remove); app_ai (default none) is recorded for the skill ai-in-app.
choice() { sed -n "s/^$1=//p" "$root/.nen7510-choices" 2>/dev/null | head -1; }
field_encryption=$(choice field_encryption)
case "$field_encryption" in bsn+health+contact|bsn+health|none-with-reason) ;; *) field_encryption="bsn+health+contact" ;; esac
name_search=$(choice name_search)
case "$name_search" in plain|exact-hash) ;; *) name_search="plain" ;; esac
sso_by_agent=$(choice sso_by_agent)
case "$sso_by_agent" in yes|prepare|no) ;; *) sso_by_agent="yes" ;; esac
mfa=$(choice mfa)
case "$mfa" in idp-enforced|none-with-reason) ;; *) mfa="idp-enforced" ;; esac
log_store=$(choice log_store)
case "$log_store" in app-entity|advanced-audit-trail|siem) ;; *) log_store="app-entity" ;; esac
app_language=$(choice app_language)
case "$app_language" in [a-z][a-z]_[A-Z][A-Z]) ;; *) app_language="nl_NL" ;; esac
feedback_widget=$(choice feedback_widget)   # NEN042 (v0.3.8)
case "$feedback_widget" in remove|keep-with-reason) ;; *) feedback_widget="remove" ;; esac
app_ai=$(choice app_ai)                     # skill ai-in-app (v0.3.8)
case "$app_ai" in none|mendix-genai-eu|other-with-reason) ;; *) app_ai="none" ;; esac
run_rules() { # $1 = output file, rest = rule files
  local out="$1"; shift
  local script="$work/rules.scm" f calls=""
  for f in "$@"; do calls="$calls ($(basename "$f" .scm | tr 'A-Z' 'a-z'))"; done
  { echo '(import (scheme base) (scheme char) (mendix))'
    echo "(define nen-field-encryption \"$field_encryption\")"
    echo "(define nen-name-search \"$name_search\")"
    echo "(define nen-sso-by-agent \"$sso_by_agent\")"
    echo "(define nen-mfa \"$mfa\")"
    echo "(define nen-log-store \"$log_store\")"
    echo "(define nen-app-language \"$app_language\")"
    echo "(define nen-feedback-widget \"$feedback_widget\")"
    echo "(define nen-app-ai \"$app_ai\")"
    cat "$rules_dir/_lib.scm" "$@"
    echo '(show (string-append "#modules|" (string-join (map nen-str (nen-module-names)) " ")))'
    echo '(show (string-append "#dossier|" (string-join (map nen-str (nen-dossier-persistent-names)) " ")))'
    echo '(show (string-append "#identity|" (string-join (map nen-str (nen-identity-names)) " ")))'
    echo "(for-each show (append$calls))"
    echo '"nen-rules-done"'
  } >"$script"
  "$mendix" script run "$mpr" "$script" --lines-only --value --output-limit 10000000 --time 600 --fuel 1000000000 >"$out" 2>"$out.err"
}
rule_files=$(ls "$rules_dir"/NEN*.scm)
# shellcheck disable=SC2086
if run_rules "$work/all.out" $rule_files && grep -q '"nen-rules-done"' "$work/all.out"; then
  grep -E '^"(NEN|#modules|#dossier|#identity)' "$work/all.out" >"$work/nen.txt"
else
  : >"$work/nen.txt"; failed_rules=""; first_err=""
  for f in $rule_files; do
    if run_rules "$work/one.out" "$f" && grep -q '"nen-rules-done"' "$work/one.out"; then
      grep -E '^"(NEN|#modules|#dossier|#identity)' "$work/one.out" | sort -u >>"$work/nen.txt"
    else
      echo "check.sh: rule $(basename "$f") failed:" >&2; head -5 "$work/one.out.err" "$work/one.out" >&2
      failed_rules="$failed_rules $(basename "$f" .scm)"
      [ -n "$first_err" ] || first_err=$(cat "$work/one.out.err" "$work/one.out" | grep -v '^[[:space:]]*$' | head -1)
    fi
  done
  if [ -n "$failed_rules" ]; then
    n_failed=$(echo $failed_rules | wc -w | tr -d ' '); n_all=$(echo $rule_files | wc -w | tr -d ' ')
    if [ "$n_failed" = "$n_all" ]; then incomplete "NEN rules" "all $n_all rules failed: $first_err"
    else incomplete "NEN rules" "$n_failed of $n_all rules failed:$failed_rules: $first_err"; fi
  fi
fi
# NEN040 on the static login page (theme HTML is outside the model; proof pilot 10): with a Dutch app_language the
# visible texts of theme/web/login.html must not be the blank app's English ones.
login="$root/theme/web/login.html"
if [ "${app_language%%_*}" = nl ] && [ -f "$login" ] && grep -Eq '>[[:space:]]*(Sign in|User name|Password)[[:space:]]*<|placeholder="(User name|Password)"' "$login"; then
  echo '"NEN040|error|theme/web/login.html|login page texts are English (Sign in, User name, Password): translate loginHeader, usernameLabel, passwordLabel, the placeholders and loginButton (Inloggen, Gebruikersnaam, Wachtwoord), set <html lang=\"nl\">, keep every id and script tag (skill intent-spec, step 7)|5.10"' >>"$work/nen.txt"
fi
t2=$(date +%s)

# c. BSN scan
python3 -I "$here/bsn-scan.py" --json "$root" >"$work/bsn.json"
[ $? -gt 1 ] && { echo "check.sh: bsn-scan failed" >&2; echo '[]' >"$work/bsn.json"; incomplete "BSN scan" "bsn-scan.py failed"; }
t3=$(date +%s)

# d. vulnerability scan (full mode only: it needs the network or an OSV dump)
if [ "$fast" = 1 ]; then
  echo '[]' >"$work/vuln.json"; vuln_note="skipped (--fast)"
else
  set -- --json --mpr "$mpr"
  [ -n "${NEN_OSV_OFFLINE:-}" ] && set -- "$@" --offline "$NEN_OSV_OFFLINE"
  [ -n "${NEN_OSV_URL:-}" ] && set -- "$@" --osv-url "$NEN_OSV_URL"
  python3 -I "$here/vuln-scan.py" "$@" "$root" >"$work/vuln.json" 2>"$work/vuln.err"
  [ $? -gt 1 ] && { echo "check.sh: vuln-scan failed:" >&2; tail -3 "$work/vuln.err" >&2; echo '[]' >"$work/vuln.json"
                    incomplete "vuln scan" "$(tail -1 "$work/vuln.err")"; }
  vuln_note=$(sed -n 's/^vuln-scan: //p' "$work/vuln.err" | tail -1)
fi
t4=$(date +%s)

# e. secret scan
python3 -I "$here/secret-scan.py" --json "$root" >"$work/secrets.json" 2>"$work/secrets.err"
[ $? -gt 1 ] && { echo "check.sh: secret-scan failed:" >&2; tail -3 "$work/secrets.err" >&2; echo '[]' >"$work/secrets.json"
                  incomplete "secret scan" "$(tail -1 "$work/secrets.err")"; }
secrets_note=$(sed -n 's/^secret-scan: //p' "$work/secrets.err" | tail -1)
t5=$(date +%s)

if [ "$fast" = 1 ]; then
  echo "{\"appcheck\": $((t1 - t0)), \"nen\": $((t2 - t1)), \"bsn\": $((t3 - t2)), \"secrets\": $((t5 - t4))}" >"$work/timing.json"
else
  echo "{\"appcheck\": $((t1 - t0)), \"nen\": $((t2 - t1)), \"bsn\": $((t3 - t2)), \"vuln\": $((t4 - t3)), \"secrets\": $((t5 - t4))}" >"$work/timing.json"
fi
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
[ -n "$lock_note" ] && echo "note: $lock_note"
echo "vuln scan: $vuln_note"
echo "secret scan: $secrets_note"
echo "timing: app check $((t1 - t0))s, NEN rules $((t2 - t1))s, BSN scan $((t3 - t2))s, vuln scan $((t4 - t3))s, secret scan $((t5 - t4))s, total $((t5 - t0))s$([ "$fast" = 1 ] && echo ' (--fast)')"
[ "$rc" -gt 1 ] && exit 2
[ "$tool_error" = 1 ] && exit 2
exit "$rc"
