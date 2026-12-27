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

## SSO: what `keuzes.md` asks of you (`sso_by_agent`)
- `yes`: build sign-in with the OIDC SSO module (Marketplace, platform-supported) against the `idp` in `keuzes.md`; roles from IdP groups; local sign-in only where the spec keeps it.
- `prepare`: a person finishes the IdP side (app registration, secrets, group ids), you prepare everything else, and you say in `DONE.md` that SSO is prepared, not live:
  1. Constants without default value in your own module, one per setting: `SSO_DiscoveryUrl` (for Entra ID `https://login.microsoftonline.com/<tenant>/v2.0/.well-known/openid-configuration`), `SSO_ClientId`, `SSO_ClientSecret` (never a default, rule NEN008), and per user role a `SSO_Group_<Role>` (the IdP group id that grants it).
  2. A section `## SSO (<idp>)` in `docs/integrations.md`: redirect URL (`<app-url>/oauth/v2/callback` for the OIDC SSO module), the claims you need (`sub`, `email`, `name`, `groups` or `roles`), the group-to-role table, who registers the app at the IdP, and the steps left for a person: install the OIDC SSO module, enter the client in its admin page, set the constants per environment, test one sign-in per role.
  3. Keep local sign-in working where the spec asks for it, and leave no local account in the seed that would stay in production.
- `no`: local accounts only; write why in `docs/decisions/` (8.5).

## Account manager role (for example `Beheerder`)
A role that creates accounts and links them to care professionals. This is the form that worked (pilot 7, after three failed tester rounds on other settings):
1. Give the user role the module role `Administration.Administrator` (Account overview and `Account_New`).
2. Set the roles it may hand out, and only those: `(transform! role (lambda (r) (with r 'manageableRoles '(Zorgverlener))))` with plain user role names. Never `manageAllRoles`: that lets the role make itself or anyone an administrator.
3. `(transform! role (lambda (r) (with r 'manageUsersWithoutRoles #t)))`: a new account has no role until it is saved, so without this `Administration.Account_New` opens with read-only fields and an empty role list.
   The pilot-7 app also had `System.Administrator` on the role; it is not shown to be needed. Leave it out, and add it only when the tester still sees read-only fields after steps 1-3.
4. Read it back (`user-role-view` or the security element view) and let the tester create an account as the manager and sign in with it.

Linking a person to an account (for example `Zorgverlener_Account`) moves that person's treatment relationships, and so patient access, to another login. Every such change is saved only by a save microflow (the page's Save button calls it; no default Save button and no commit elsewhere): to keep the old value, let the page edit a non-persistent helper and let the microflow apply it to the professional. The microflow writes an append-only record: who changed it, when, which professional, the old and the new account name, and the reason. Give user roles no write or delete rights on that record and only the privacy officer and security officer read access (NEN 7510 5.18, 8.15). The tester checks that a relink writes one record.

## Built-in administrator
A new app has the administrator `MxAdmin` with model password `1`, and that account exists in every environment the package goes to (8.5, NEN032). At build, run `tools/set-admin-password` once: it sets a random 32-character model password that nobody sees. Never type, print or store an admin password yourself (not in scripts, files, commits or your reply), and never leave `1` as "a deployment decision": each environment sets its own admin password at deploy (Mendix Cloud: Environments > Change admin password), on top of a model value that is already unguessable. The check cannot read the password (the CLI redacts it), so NEN032 stays a warning; the tester's sign-in probe with `1` is the proof, and a successful sign-in is a FAIL.

## Recertification
Provide an overview "gebruikers per rol" (user, role, department, last sign-in, end date) for managers, with an export. The organisation reviews it at the frequency of its profile and records the outcome; the quarterly report asks for it.
