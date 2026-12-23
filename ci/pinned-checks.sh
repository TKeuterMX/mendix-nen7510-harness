#!/usr/bin/env bash
# Shared by the GitLab and Azure DevOps pipelines (GitHub inlines the same steps): install the pinned Mendix CLI,
# fetch the harness version pinned in .nen7510-harness, verify checks/ against it, and run the harness's own copy.
# A pull request cannot weaken the checks it is judged by. The checks include the OSV vulnerability scan (needs
# https://api.osv.dev, else warning VULN000; set NEN_OSV_URL to a mirror or NEN_OSV_OFFLINE to an OSV dump) and the
# secret scan of the current files; the git history is scanned by the pipeline's own gitleaks job/step.
set -eu
MENDIX_CLI_VERSION="${MENDIX_CLI_VERSION:-0.9.0-beta}"
MENDIX_INSTALLER_SHA256="${MENDIX_INSTALLER_SHA256:-3371db5b64480de77f4a8559a7bac98fa485723518bed8c2894cb90b4e10f023}"
out="${1:-.}"
curl -fsSL https://artifacts.rnd.mendix.com/mendix-cli/channels/install.sh -o /tmp/mx-install.sh
echo "$MENDIX_INSTALLER_SHA256  /tmp/mx-install.sh" | sha256sum -c -
sh /tmp/mx-install.sh --version "$MENDIX_CLI_VERSION"; export PATH="$HOME/.local/bin:$PATH"
. ./.nen7510-harness
[ -n "$repo" ] || { echo ".nen7510-harness has no repo"; exit 1; }
git clone --quiet "$repo" /tmp/harness && git -C /tmp/harness checkout --quiet "$version"
[ "$(bash /tmp/harness/bin/checks-hash checks)" = "$checks_sha256" ] || { echo "checks/ differs from harness $version: not allowed"; exit 1; }
cp -R /tmp/harness/template/checks /tmp/checks
for f in exceptions.tsv dossier-entities.txt bsn-allowlist.txt secret-allowlist.txt; do [ -f "checks/$f" ] && cp "checks/$f" /tmp/checks/; done; true
bash /tmp/checks/check.sh --sarif "$out/nen7510.sarif" --json "$out/nen7510.json" "$PWD"
