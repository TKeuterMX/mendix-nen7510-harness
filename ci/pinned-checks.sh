#!/usr/bin/env bash
# Shared by the GitLab and Azure DevOps pipelines (GitHub inlines the same steps): install the pinned Mendix CLI,
# fetch the harness version pinned in .nen7510-harness, verify checks/ against it, and run the harness's own copy.
# A pull request cannot weaken the checks it is judged by.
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
cp checks/exceptions.tsv checks/dossier-entities.txt /tmp/checks/ 2>/dev/null || true
bash /tmp/checks/check.sh --sarif "$out/nen7510.sarif" --json "$out/nen7510.json" "$PWD"
