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
    "failIfUnavailable": true
  }
}
```

Check after installing:
1. Open a new session in the project root and run `/permissions`: the repo's deny rules must be listed.
2. Ask Claude to run `touch ../hello.txt`: the sandbox must refuse.
3. Ask Claude to write a file with `patient BSN 111111110`: the bsn-guard hook must block it.
4. Break a check on purpose (for example remove an access rule) and ask Claude to finish: the Stop hook must send it back.

Cloud sessions and Projects threads do not load the repo's deny rules or hooks. There the CI job and code-owner review are the hard controls; do not merge without them.
