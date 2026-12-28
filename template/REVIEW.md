# Review policy

A finding counts only with evidence: the module and document (or file and line), and what goes wrong for which user or patient. Leave out what `checks/check.sh` already checks.

## Risk tiers
The tier follows from the paths and documents that a change touches, not from the author's own judgement. CODEOWNERS lists the critical paths.

| Tier | Examples | Human review |
|---|---|---|
| exploration | prototypes on a branch that never merges; docs | none |
| routine | pages, layout, texts, non-patient entities, microflows without security impact | one person |
| critical | user and module roles, entity access rules, XPath constraints, strict mode, security level, inzage logging, field encryption (`[ENCRYPTED]` attributes, blind indexes, key constants, decrypt calls), break-the-glass, published or consumed services, custom Java/JavaScript, `keuzes.md`, `.claude/`, `checks/`, CI files | two people, one of them a CODEOWNER |

## What counts as a failure here
- A role can read or change patient data without a treatment relationship.
- Dossier data reaches a user without an inzage event.
- A service is published without authentication, or a secret sits in a default value or in code.
- Real patient data in test data, fixtures, prompts or commits.
- An acceptance test changed to make it pass.

## Style
Style and naming are a nit. Report five nits at most.

## Order
A fresh agent reviews first (Claude Code `/code-review` and `/security-review`, or the CI review action). The agent that wrote the change fixes the findings. People approve, merge and deploy.
