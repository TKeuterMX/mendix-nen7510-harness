@AGENTS.md

## Claude Code
- Deny rules and hooks in `.claude/settings.json` enforce the hard rules (no secrets, no patient data, no merge or deploy, no edits to the checks). If one blocks you, report it; do not work around it.
- The Stop hook runs `checks/check.sh` and sends failures back to you. Fix them, or explain why you cannot.
- For a change of tier *critical*, ask a fresh subagent to review it against `REVIEW.md` before you open the pull request.
