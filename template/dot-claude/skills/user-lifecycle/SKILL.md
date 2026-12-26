---
name: user-lifecycle
description: Accounts follow the person - provisioning and deprovisioning through the identity provider, expiry for non-payroll staff, periodic recertification of who holds which role, and no shared or local accounts. Use when building sign-in, user roles, user management or admin screens.
---
# User lifecycle (NEN 7510 5.16, 5.18, 8.2, 8.5)

Leavers and staff outside the payroll (locums, interns, external specialists, suppliers) keeping working accounts is one of the most common audit findings in Dutch care. The app should make the right thing automatic.

## Build it like this
- Sign-in through the identity provider in `keuzes.md` (`idp`), with SSO so clinical work stays fast. Slow sign-in breeds shared accounts and other workarounds.
- Roles follow from IdP groups (mapped at sign-in), not from manual assignment in the app, where the IdP supports it. A user removed or disabled in the IdP loses access at the next sign-in; also run a scheduled deactivation of app accounts not seen in the IdP for N days (constant).
- Non-payroll staff get an end date on their account (attribute plus scheduled deactivation).
- No local accounts in production besides the break-glass administrator, whose use is logged and reviewed. No shared or generic accounts: every action must be traceable to a person (NEN 7513).
- Broad roles (for example "specialist sees all records") are a recorded exception (`checks/exceptions.tsv`, with owner and expiry), never a silent default.

## Built-in administrator
A new app has the administrator `MxAdmin` with model password `1`, and that account exists in every environment the package goes to (8.5, NEN032). At build, run `tools/set-admin-password` once: it sets a random 32-character model password that nobody sees. Never type, print or store an admin password yourself (not in scripts, files, commits or your reply), and never leave `1` as "a deployment decision": each environment sets its own admin password at deploy (Mendix Cloud: Environments > Change admin password), on top of a model value that is already unguessable. The check cannot read the password (the CLI redacts it), so NEN032 stays a warning; the tester's sign-in probe with `1` is the proof, and a successful sign-in is a FAIL.

## Recertification
Provide an overview "gebruikers per rol" (user, role, department, last sign-in, end date) for managers, with an export. The organisation reviews it at the frequency of its profile and records the outcome; the quarterly report asks for it.
