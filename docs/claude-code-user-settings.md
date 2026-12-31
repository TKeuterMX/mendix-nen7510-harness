# Claude Code: settings that live in your own ~/.claude/settings.json

Auto mode rules and the sandbox are only read from user (or managed) settings, not from the repo's `.claude/settings.json`. Add these on every developer machine, or roll them out as managed settings. Keep `"$defaults"`, otherwise your list replaces the built-in rules.

```json
{
  "permissions": {
    "deny": ["Read(~/.ssh/**)", "Read(~/.aws/**)", "Read(~/.azure/**)"],
    "ask": ["Bash(git push *)"]
  },
  "autoMode": {
    "environment": ["$defaults", "Mendix apps under NEN 7510 that process health data; this repo and its CI only"],
    "soft_deny": ["$defaults", "Deploying any Mendix environment needs an explicit request from a person",
                  "Opening or exporting production data, backups or logs needs an explicit request"],
    "hard_deny": ["$defaults", "Never send code, model content or data to services not listed in keuzes.md",
                  "Never put real patient data (names, BSN, diagnoses) in prompts, files, commits or tool calls"]
  },
  "sandbox": {
    "enabled": true,
    "autoAllowBashIfSandboxed": false,
    "allowUnsandboxedCommands": false,
    "failIfUnavailable": true,
    "network": {
      "allowLocalBinding": true,
      "allowedDomains": ["artifacts.rnd.mendix.com", "api.osv.dev", "registry.npmjs.org", "localhost", "127.0.0.1"],
      "allowMachLookup": ["org.chromium.*"]
    },
    "excludedCommands": ["tools/acceptance *", "tools/probe *", "tools/verify-env *", "npx playwright *", "node tests/verify/*"]
  }
}
```

Why `allowLocalBinding`: the agent must run the app and walk the changed flow in a browser (skill `verify`). Without it the sandbox blocks localhost, the agent cannot verify, and defects ship (seen in the proof pilot: an export that failed with HTTP 560 went out unverified). It opens every localhost port to sandboxed commands, so keep the Mendix admin port bound to localhost and never run unauthenticated local services with production data. `registry.npmjs.org` lets the agent install Playwright (`npm install --save-dev playwright`, then `npx playwright install chromium`, which runs outside the sandbox). Add other hosts your build needs (for example a private registry or the MxBuild download host) to `allowedDomains`; avoid broad hosts such as `github.com`. Why `excludedCommands`: Chromium cannot register its Mach services inside the macOS sandbox (`bootstrap_check_in ... Permission denied`), so the browser-test commands run outside the sandbox. `allowMachLookup: ["org.chromium.*"]` (in the Claude Code settings schema since at least 2.1.358, `sandbox.network.allowMachLookup`, "needed for tools that communicate via XPC such as ... Playwright") lets a sandboxed command look up Chromium's Mach services; it is set as a second line, but it has not been shown to be enough on its own (an earlier harness test was inconclusive), so the exclusions stay the route that is relied on: `tools/acceptance`, `tools/probe` (v0.3.7, standard probes in a browser), `tools/verify-env` (v0.4.0, test helpers that listen on local ports), `npx playwright` and `node tests/verify/<file>` (the agent's own browser checks; `tests/acceptance/` is protected from agent edits). An exclusion only applies when the whole Bash call is that one command, so run them on their own, never chained with `&&`, `;` or redirections (tested: a chained call stays sandboxed and the browser fails with `bootstrap_check_in org.chromium.Chromium.MachPortRendezvousServer: Permission denied (1100)`; proof run December 2026: the tester wrote its script with `cat > x.js <<EOF` and `cd tests/verify && node ...`, and the auto-mode classifier then refused every workaround). The tester agent and skill `verify` therefore write scripts with the Write tool and run each as its own call. Start the app for verification with `tools/acceptance --serve` (`--port`/`--admin-port` for fixed ports), not `mendix app run`: the CLI's web-extension build runs Deno, which caches under `~/Library/Caches/deno`, and the sandbox refuses that write (`Failed caching ... Operation not permitted`; proof pilot 6). `tools/acceptance` points `DENO_DIR` at the project's gitignored `.nen7510-cache/deno`, so it also works when it does run sandboxed. To run other CLI commands that build inside the sandbox, export `DENO_DIR=.nen7510-cache/deno` yourself.

Check after installing:
1. Open a new session in the project root and run `/permissions`: the repo's deny rules must be listed.
2. Ask Claude to run `touch ../hello.txt`: the sandbox must refuse. Then ask it to start the app (or `python3 -m http.server 8197`) and fetch `http://localhost:8197`: that must work.
3. Ask Claude to write a file with `patient BSN 111111110`: the bsn-guard hook must block it.
4. Break a check on purpose (for example remove an access rule) and ask Claude to finish: the Stop hook must send it back.

Cloud sessions and Projects threads do not load the repo's deny rules or hooks. There the CI job and code-owner review are the hard controls; do not merge without them.
