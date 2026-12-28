# Working on this Mendix app

This app processes health data and falls under NEN 7510. The team's choices (AI tool, model access, hosting, CI, log store) are in `keuzes.md`; read it before you plan. Risk tiers and review rules are in `REVIEW.md`.

## Tools
- Use the official Mendix CLI (`mendix`) for every model read, change, check, build and run, through its MCP tools `read` and `apply` or `mendix script run`. One platform-supported engine writes and checks the model, so what you write is what Studio Pro and MxBuild see. Load its skills first (`mendix skills list`); `mendix-security` and `mendix-review` matter most here.
- Skills live in `.claude/skills/<name>/SKILL.md`. Claude Code loads them by name; with other tools, read the file the rule names.
- Run `checks/check.sh` before you call work done. CI runs the harness's pinned copy of the same checks and blocks the merge on a failure, so passing it locally saves a round trip. It takes under two minutes. Security warnings from `mendix app check` alone do not block; the NEN rules do.
- `checks/dossier-entities.txt` names the patient identity entity a person chose at setup (`<Module.Entity> identity`): build that entity with that name and mark it `[NEN7513] [PATIENT-IDENTITY]`. Other persistent entities with patient data are classified by a person (below), unless setup already listed them; non-persistent copies and input forms inherit the classification and are never parked.
- A finding only a person may decide (whether an entity holds patient data, NEN013; a false positive or accepted risk) goes in `docs/open-besluiten.md`: rule, location, your proposal and reason. A person records the decision in `checks/dossier-entities.txt` or `checks/exceptions.tsv` (reason, owner, approver, expiry). You may not edit those files, and you may not remove a `[NEN7513]` tag to make a rule pass. Then stop and write in `DONE.md` which decisions are open ("wacht op besluit"); do not claim the work is done.
- Do not test your own work: a separate tester runs the app and walks the changed flows (skill `verify`; in Claude Code the `tester` agent, with other tools a fresh session that follows `.claude/agents/tester.md`). Start it in the foreground (`run_in_background: false`) and wait for its reply; do not end your turn while it runs. Its report `docs/verify/report.md` counts only for the model it tested.

## Rules, and why
- Keep patient data out of prompts, context, files and commits. Use the `test-data` skill for synthetic patients. Real data in a prompt leaves the organisation (5.34, 8.12), and real data in test breaks 8.33.
- Give every persistent entity least-privilege access rules, with one exception: dossier content entities get no access rule for any user role. The patient identity entity gets row-level XPath scoping on the treatment relationship (skill `access-model-zorg`). The client API can fetch every object a role may read by its id, whatever the pages show and whatever the XPath, without any logging (8.3).
- Keep strict mode on. Without it the client can reach objects outside your pages.
- Let users reach dossier content only as non-persistent copies built by a `[DOSSIER-VIEW]` microflow that writes an inzage event (skill `inzage-logging`). NEN 7513 requires a record of who viewed which patient, and direct read access bypasses it.
- Encrypt sensitive personal data per field, as `keuzes.md` says (`field_encryption`, `name_search`; skill `field-encryption`): BSN, date of birth, address and contact details and dossier free text are Strings marked `[ENCRYPTED]`, encrypted in a before-commit with the Encryption module; the BSN gets a blind index `BSNHash` (HMAC, own key) for full-BSN search. Decrypt only where the read is logged, never search or sort on an encrypted attribute, and keep the keys out of the model and git. A database backup that ends up outside the organisation must not show who the patients are or what is wrong with them (8.24, AVG art. 32); access rules do not protect a dump.
- Emergency access goes through the `break-the-glass` skill: a reason, a time limit and a log entry, reviewed afterwards.
- The built-in administrator never keeps the model password `1`: run `tools/set-admin-password` once at build (random, never shown or stored outside the model; skill `user-lifecycle`). Each environment sets its own at deploy.
- Sign-in goes through the identity provider with SSO, roles follow from it, and accounts end when the person leaves (skill `user-lifecycle`). Slow or awkward security in clinical flows breeds shared accounts and workarounds, so keep it fast.
- Flows that care depends on get a fallback and every release a rollback plan (skill `continuity`): when the app is down, care must go on.
- Published REST, OData and SOAP services require authentication. Secrets live in constants that are set per environment, never in default values or code (8.9).
- Write custom Java or JavaScript only with a reason in `docs/decisions/`. It escapes the model's protection against injection and XSS, so it gets a CODEOWNERS reviewer.
- Use Marketplace modules that are Platform- or Partner-supported, or listed in `docs/components.md` with a reason (5.21, 8.28).
- One intent per branch, small commits, and the trailer `Assisted-by: <tool> <model>` on commits you wrote. Reviewers need small, traceable changes (8.32).
- Changes to security, access rules, logging or integrations are tier *critical* in `REVIEW.md`: propose a plan and wait for approval before you change the model.
- Never drop or weaken a feature the spec asks for to make a check pass. Build the compliant variant (the skills show how); if you cannot, keep the feature, record the open finding in `DONE.md` and ask a person for an exception. A check that passes because the feature is gone is a failure.
- If the tester ran but could not run some checks (`partial`) or the app (`blocked`), or the Stop hook gave up on the checks after three tries, write that in `DONE.md` as "not verified" with the reason; never report a flow as working that you did not see work. "Not verified" never replaces a tester run: without any tester report for the current model the Stop hook keeps sending you back.
- People merge to main and deploy. You prepare the pull request.

## Mendix CLI forms that cost earlier runs several tries (CLI 0.9.0-beta)
- An association from your entity to `Administration.Account` (or `System.User`) is one-to-many, owned by your entity: `(Zorgverlener_Account Zorg.Zorgverlener Administration.Account)`. `one-to-one` is refused (MML5008: it would write to the Administration module). "One account per person" is a rule you enforce in the save microflow.
- `goto` is not a step but an option on the step before the jump target: `(5 change-list Resultaat set "$Alle" (goto 8)) ... (8 merge)`. A step that would fall through into a branch target needs `(goto <n>)` or a `(n merge)` in between.
- Step labels are whole numbers or identifiers: `5b`, `3b` and `9.5` are refused (MML1001); renumber or use `l5a`.
- Manageable roles of a user role: `(transform! role (lambda (r) (with r 'manageableRoles '(Zorgverlener))))` with plain user role names (the MML5002 message asks for qualified names, but this form is the one that works; `set-properties!` and `set-manageable-roles!` fail). Recipe for an account manager: skill `user-lifecycle`.
- Page URL: `(transform! 'Zorg.Patient_Zoeken (lambda (r) (with r 'url "patienten")))`; there is no `set-page-url!`.
- A changed step is replaced with `remove-step!` + `insert-step!` (MML5009), not edited in place.

## New work
Start from `docs/intent.md` (what and why). Once a person accepts it, write `docs/spec.md` with the `intent-spec` skill. The spec carries the security, privacy and NEN 7513 sections that the acceptance tests are built from.
