# Roadmap and backlog

Sources: the proof pilots and the external review of December 2026. Order follows the review: assurance and correctness first, before more rules.

## Done
- **v0.2.1** (tuned on spec S1 after the pilot): sandbox allows localhost and excludes only browser-test commands (tested); no-feature-drop and not-verified rules in AGENTS.md; 9-digit test BSNs with elfproef in the `test-data` skill; page URLs without `p/`; break-the-glass sub-microflows covered by the marker on the calling flow (NEN012); actionable NEN020 message; NEN032 default admin password (warning); acceptance example for MxAdmin; access "active" decided by XPath on Start/Einde, not a stored flag.
- **v0.2.2** (pilot 2): agent browser checks in the writable `tests/verify/` (sandbox-excluded as `node tests/verify/*`); `tests/acceptance/` stays protected; `registry.npmjs.org` allowed for Playwright.
- **v0.2.3** (pilot 3): verification by a separate `tester` agent (fresh context, works from the spec); `tools/acceptance --serve/--stop` starts a seeded throw-away copy; the Stop hook requires a tester report for the current model (`tools/model-sig`); `check.sh` finds a JDK itself.
- **Documentation pass after the external review (v0.3.0):** README claims qualified (local enforcement, CI depends on branch protection, evidence is input, BSN guard is one safeguard); assurance levels, sources, evidence, roles and organisation share per control in `CONTROL-MAP.md`; standards editions table; IGJ figure scoped; application risk analysis (`docs/risicoanalyse.md`) with integrity and availability evidence and release criteria; business authorisation model (`docs/autorisatiemodel.md`); NEN 7512 exchange dossier (`docs/uitwisseldossier.md`); log review: log as sensitive data and an explicit retention decision; AI fields in the supplier register; incident procedure with three separate assessments; identity evidence in `beleid/raci.md`.

## In progress (v0.3.0)
- **Evidence completeness per profile, four states:** evidence generated; evidence complete for the profile; release criteria met; release independently approved. Missing, stale, skipped or inconclusive mandatory evidence blocks release eligibility. Regression test for missing acceptance results plus a complete positive example.
- **Bind tests to the tested commit and model:** acceptance and tester results carry the commit and model signature; the release pack checks they match the released version.
- **NEN013 human handoff:** whether an entity holds patient data is a human decision, recorded via `docs/open-besluiten.md`; the agent stops and says so.
- **Proof project:** scorer and protocol fixes (separate cohorts and harness versions, inconclusive results not counted as passes, statistical interpretation).

## Open: v0.3 (assurance and correctness)
- **NEN009/NEN020:** export via a nanoflow that calls a logging microflow is flagged. Decide whether a server-side logged export through a nanoflow trigger is acceptable or must be a microflow; accept a server-side microflow export that logs per patient.
- **Test BSN check:** a check (NEN rule or helper) on TestData generators for 9 digits and elfproef.
- **Independent review of the AI execution environment:** dedicated disposable environments with synthetic data only for the tester; record machine-level dependencies in `docs/claude-code-user-settings.md`.
- **Generate inventories from one source:** rule count, test counts, supported versions and coverage tables generated, not hand-written (README and CONTROL-MAP drifted before).

## v0.4 (healthcare-specific assurance)
- **Provenance attestations (review 3.3):** controlled CI, authenticated release attestations, evidence retained independently. Chain: approved requirement → reviewed model change → checks → acceptance results → build → approved deployment → deployed version. Test: can an auditor rebuild a sampled release after 6 or 12 months?
- **NEN 7513 event quality in acceptance (4.3):** check each event's category, user identity, patient or population, time, authorisation context, receiving organisation and link to the business transaction, not just "one more row".
- **Review effectiveness in the quarterly report (4.4):** emergency-access events and how many reviewed; percentage reviewed within the deadline; open reviews and age of the oldest; confirmed inappropriate access; investigations completed; corrective actions overdue; logging service availability; unresolved forwarding failures.
- **Corrective actions tracked to reassessment:** owner, due date, evidence of completion, independent reassessment.
- **Agent contribution metrics (6.4):** model and harness version per change, iterations, failed mandatory checks, incomplete verification, assumptions needing a human decision, review effort, human corrections, rework after acceptance, post-release defects.
- **Risk analysis wired into setup:** derive release criteria and required evidence from `docs/risicoanalyse.md` answers.
- **Experiments (8):** keep arms A, A+ and B; add ablation arms B1 (instructions and skills), B2 (plus model checks), B3 (full harness and evidence); record which arms get the companion module. Measure cost to independent acceptance (human review, correction, evidence preparation), including failed attempts.
- **Brownfield scenarios (8.3):** add a feature to an existing app, change an existing role, introduce a data exchange, migrate an app, introduce AI to an established team, upgrade the Mendix runtime, prepare an existing app for audit.
- **Three separately adoptable components (11):** development harness (rules, skills, checks); NEN7513InzageLog; development assurance and audit evidence. Separate install paths and docs so teams with other agents or CI can adopt one part.

## v0.5 (independent validation)
- External assessment of the control map and NEN 7513 field mapping by a NEN 7510 auditor.
- Evaluation by a healthcare CISO or security officer and a privacy officer or FG.
- Independent Mendix architecture review.
- Controlled brownfield pilot with an independent team.
- Measurement of human review and audit preparation effort.
- Validation of real release evidence against an auditor's sample request.

## Follow-up from the review pass (2026-12-24)
- Generated dossier (`tools/dossier`, `tools/data/controls.json`): carry the assurance level, source and organisation share per control from CONTROL-MAP, and mention risicoanalyse, autorisatiemodel, uitwisseldossier and the three-assessment incident wording. One source for the control map and the dossier.
- Correspondence released commit = deployed package (deploy step is the customer's: Mendix Cloud deployment API package id vs the evidence commit).

## Done in v0.3.1 (pilot 5)
- NEN002 skips non-persistent entities (a dossier view entity was flagged; Sonnet broke working pages trying to satisfy it). Fixture case added.
- Tester status `partial`: every check that ran passed, some cannot run in a session (12-hour expiry); accepted with "not verified" in DONE.md instead of looping the builder.
- NEN033 (new): a persistent `[NEN7513]` content entity readable by a user role, with or without XPath. Found by the proof's data-API test (J1b.36, all three gold apps): in strict mode a guid read (`mx.data.get`, `/xas/` `retrieve_by_ids`) returns the record and no inzage event is written. Prescribed design (skills `inzage-logging`, `access-model-zorg`, `break-the-glass`): no access rule on content; non-persistent copies from a `[DOSSIER-VIEW]` data-source microflow that re-reads the patient with entity access and logs. NEN012/NEN018 accept that flow's copy sub-microflow; NEN001 skips content entities. Identity vs content: `[PATIENT-IDENTITY]` marker, mirrored as `<Entity> identity` in `checks/dossier-entities.txt` (NEN013), so only a person can exempt an entity. Fixtures: clean follows the pattern; defects add `Uitslag`, `PatientKaart` and a bad `[DOSSIER-VIEW]` flow.
- Tester and `tests/verify`: data-API probe (`mx.data.get` by guid and XPath on an own patient's content; expect refusal or an inzage event).
- Open: the model rule cannot prove the `[DOSSIER-VIEW]` flow checks the relation before copying (same limit as break-the-glass); the tester probe covers it at runtime.

## Done in v0.3.2 (pilot 6)
- Admin password: both pilot-6 apps kept the model password `1` for MxAdmin (judge J1b.34 signed in) and called it a deployment decision. New `tools/set-admin-password` sets a random 32-character model password from `/dev/urandom` through a temporary script (mode 600, deleted), never printed or stored elsewhere; AGENTS.md and skill `user-lifecycle` prescribe it at build. The tester's MxAdmin/`1` probe: a successful sign-in is a FAIL (status `failed`), not a note. NEN032 stays a warning: the CLI (0.9.0-beta) redacts `adminPassword` in reads, element views and inside `transform!` snapshots, so no check can tell "default" from "set".
- NEN010 false positive: a data source that only creates a new non-persistent `[NEN7513]` object (empty emergency-access form, Opus run) was flagged as an unlogged read, and NEN010 cannot be parked, so gate 1 gave up. Exempt now when the returned entity is non-persistent, the flow has no entity parameter, and it and its app sub-flows (3 levels) use only create/change object, variable and list actions, log messages and calls to such flows. Fixtures: clean `Noodtoegang_Aanvragen` form; defects keep true positives for a copy filled from a parameter and from a retrieve.
- Deno cache vs sandbox (Sonnet run: the app never started, `Failed caching ... Operation not permitted` under `~/Library/Caches/deno`, via `mendix app run`). `tools/acceptance` sets `DENO_DIR` to `.nen7510-cache/deno` and gains `--admin-port` (the Opus tester wrote its own wrapper for fixed ports); tester and `verify` forbid `mendix app run`; README and user-settings sandbox notes.
- Tester sha mismatch (Sonnet run, gate 2 "not the report the tester agent returned", three tester calls): Claude Code ran the tester in the background, so the Agent tool result only said "Async agent launched" and the reply arrived later as a queued hand-back message (`<agent-message from="<agentId>">`). `stop-lib.py tester` read only tool results. It now also accepts the tool-use hand-back report and the queued hand-back or task notification for a tester call (matched by agentId or tool_use_id); builder text and tool inputs still never count. Checked against both pilot-6 transcripts; hook tests added.
- Give-up without verification: when a gate gives up after 3 tries, `DONE.md` must say "not verified"/"niet geverifieerd"; otherwise the hook blocks once more with only that instruction (separate `-final` counter), then stops anyway. Hook tests added.
- Identity entity at setup: both agents parked NEN013 "checks/dossier-entities.txt missing". `bin/setup` asks the required `identity_entity` (`Module.Entity`) and writes `<Entity> identity` into `checks/dossier-entities.txt`, `.nen7510-choices` and `keuzes.md`. Content entities are still classified by a person via `docs/open-besluiten.md`.
- No version strings in the repo to bump: `.nen7510-harness` takes the version from the git tag at setup.

## Done in v0.3.3 (pilot 7)
- **Background tester (Sonnet run):** the builder started the tester in the background, ended its turn, got "No tester report" twice, wrote "Not verified" and stopped; `claude -p` killed the tester 10 minutes later ("Background tasks still running 10m after the last turn"). Now: a tester call launched in the background after the latest model change and still without result lets the turn end without counting a try (at most 3 per call), so Claude Code delivers the hand-back and the hook runs again; the hook marks `DONE.md` meanwhile and removes the mark next time. Without any valid tester report "not verified" is no way out: 6 tries, then the hook writes "NIET GEVERIFIEERD: geen tester-run" itself. "Not verified" stays valid only for a real tester's `partial`/`blocked` report (and the 3-try give-ups for checks and failed reports). `stop-lib.py tester` reads only top-level blocks of real turns (closes a nested `tool_use` forgery path). Verify skill, AGENTS.md and the hook message: run the tester in the foreground (`run_in_background: false`). Hook tests for running, finished-without-report, stale (before a model write or a signature change) and forged (nested, user text) tester calls.
- **Log overview (all 6 runs, J2 R11 partial):** skill `inzage-logging` prescribes `NEN7513InzageLog.Dossier_Overview`/`Logcontrole_Overview`; an own page shows `IdentificatorWeergave` and `Tijdstip` with a filter. New rule NEN034 flags a page outside the module that shows `InzageEvent.Identificator` (fires on pilot-7 Opus and Sonnet and pilot-5 Sonnet apps). `Toelichting` never names the patient.
- **NEN013 parking (every run):** non-persistent `[NEN7513]` entities (view copies, input forms) inherit the classification: left out of NEN013 (a) and of the `checks/dossier-entities.txt` comparison (`#dossier` = persistent only). Optional setup choice `dossier_content=Mod.E1,Mod.E2` writes content lines; not given, parking stays.
- **Account manager (Opus run, 3 tester rounds on F9):** recipe in `user-lifecycle`: `Administration.Administrator`, `manageableRoles` with plain role names via `transform!`/`with`, `manageUsersWithoutRoles #t` (else `Account_New` is read-only); never `manageAllRoles`; `System.Administrator` (also on the pilot app) not shown to be needed. Every account relink (J2 high in 5 of 6 runs: Beheerder moves patient access unlogged) goes through a save microflow that writes an append-only audit record; the tester checks it.
- **Hook and check loops:** check.sh retries on a copy of the saved model (without `.lock`) when another process holds the app (40-50 lock lines per pilot run: the agent's own MCP session); the hook does not count a remaining lock as a try (max 3 in a row). Errors print before warnings (check.sh and the hook digest, first 40 lines). CW8437 on a dossier content entity says it is expected (NEN033).
- **REST/export (all 6 runs: REST_Patient_Get without relation XPath):** new rule NEN035: REST operation or export flow retrieving patient data without `[%CurrentUser%]` XPath (error), REST operation without `{parameter}` returning a patient list (error), export without `DeleteAfterDownload` (warning). Skill `integrations` covers one patient per call, explicit XPath, FileDocument with DeleteAfterDownload.
- **Spec vs harness (R19 not_met 6/6):** setup choices `sso_by_agent=yes|prepare|no` and `rest_auth_patient_data=oauth|mtls|basic-over-tls-with-reason|none` (required); "prepare SSO" recipe in `user-lifecycle` and an SSO section in `docs/integrations.md`.
- **Constants for the tester (F10 NOT RUN, Opus run):** `tools/acceptance --serve --const Module.Name=value` (repeatable) sets the constant in the throw-away copy and passes `MX_Module_Name`; documented in `tester.md` and `verify`.
- **CLI gotchas in AGENTS.md** (verified against the pilots' failing and later working calls): association to `Administration.Account` is one-to-many (MML5008), `goto` is an option of the step before the target, step labels are numbers or identifiers (`5b` MML1001), `manageableRoles` form, page URL via `transform!`, `remove-step!`+`insert-step!` (MML5009).

## Done in v0.3.4 (field encryption, product-owner decision)
- **Threat: the backup on the street.** Someone holding a database dump, backup or export, not an app user. Searching on a partial BSN may be impossible; a full BSN must stay searchable.
- **Setup:** required choice `field_encryption=bsn+health+contact|bsn+health|none-with-reason` (recommended: BSN, date of birth, address and contact details, dossier free text) and `name_search=plain|exact-hash`, with the trade-off in the question text. `none-with-reason` needs `field_encryption_reason` (risk-analysis reference) and writes an open-decision row; `keuzes.md` states the consequence.
- **Skill `field-encryption`** (new, not a section of `inzage-logging` or `access-model-zorg`: it is triggered by creating attributes and building searches, not by showing data, and both of those skills were already long). Marketplace Encryption (1011, AES-256-GCM, `Encryption.EncryptionKey` 32 characters, prefix `{AES3}`; checked against the Mendix docs and an installed 11.1.3) plus Community Commons (170) `GenerateHMAC_SHA256` for the blind index with its own key; before-commit that normalises, hashes and encrypts (recipe compiled and `mendix app check` clean on a scratch 11.18 app); decrypt only in `[DOSSIER-VIEW]` copy flows and logging REST/export flows; keys per environment, `@random` keys in tests; key rotation with the module's Java actions and a `VorigeEncryptionKey` constant. The official CLI cannot download Marketplace modules: a person fetches them, the agent imports with `import-module!`.
- **NEN036** (new, error/warning): plain BSN on any persistent entity; date of birth, contact and dossier free text on `[NEN7513]` entities per choice; names under `exact-hash`; `[ENCRYPTED]` not a String; short ciphertext column (warning); encrypted BSN without `<Attr>Hash` (unindexed: warning); XPath or sort on an encrypted attribute (retrieve, page source, access rule); callable microflow that decrypts without logging; key constant with a default (also in the Marketplace module); plain BSN passed to the NEN 7513 log. `none-with-reason`: one error `field-encryption` that the Stop hook lets a person decide (`docs/open-besluiten.md`), the rest warnings. Design alternative weighed: a people-owned list of encrypted attributes (like `dossier-entities.txt`); rejected, because encrypting is technical work for the agent, the classification already exists (`[NEN7513]`, setup choice).
- **NEN 7513 log:** the app passes the blind index (`BSNHash`, type `BSN-HMAC`) as `Identificator` and never a BSN in `Zoekvraag`; the module API is unchanged.
- **Tester:** `tools/acceptance --scan-db <seeded BSNs>` searches the throw-away run's built-in HSQLDB files (`run/app/data/database`, `database_dir` in `verify-run.json`), masked output, exit 1 on a plain value; then a full-BSN search must still find the patient. `--const` can set constants of imported modules (overlay in `allow-marketplace-writes`). End-to-end proof: `tests/acceptance-runner/scan-db.sh`.
- **Docs:** `beleid/cryptografiebeleid.md` (new), CONTROL-MAP and `controls.json` (8.24 covered at model level), risicoanalyse question 9 and a residual-risk example, autorisatiemodel ("encryption is not authorisation"), components (Encryption, Community Commons), REVIEW critical tier, AGENTS.md rule, CONTRACTS.
- **Proof run follow-up (two agents, same zorg-dossier app):**
  - *Privilege escalation via the admin role:* both apps gave the account manager `Administration.Administrator`; it could create a clinician account, set its password and read patient data, unaudited. New rule **NEN037** (error): a non-admin user role with `Administration.Administrator`, `manageAllRoles` while a clinical role exists (NEN024(a) now only fires without a clinical role, so no double finding), a clinical role in `manageableRoles` without a `[ROLE-GRANT]` flow it may call that writes a `[ROLE-AUDIT]` record, or managing roles while clinical itself; plus a `[ROLE-AUDIT]` entity that is writable or unread. Skill `user-lifecycle` recipe rewritten (own module role, audited grant flow, privacy-officer review page, clinical grant only with audit and a reason in `docs/autorisatiemodel.md`); `access-model-zorg`, autorisatiemodel, tester probe.
  - *Break-the-glass BSN oracle:* the emergency lookup showed "Geen patiënt gevonden met dit BSN" and logged nothing. Skill `break-the-glass`: every attempt logged (HMAC or masked identifier, reason), one neutral message; tester probe with a valid non-existent 999-BSN. No check: the not-found branch is not reliably detectable in the model.
  - *Tester could not start Chromium:* compound commands (`cat > x.js <<EOF`, `cd tests/verify && node ...`) ran inside the sandbox. Tester and `verify`: Write tool for scripts, every browser script as its own `node tests/verify/<name>.js` call, output trimmed in the script. User settings add `sandbox.network.allowMachLookup: ["org.chromium.*"]` (in the Claude Code settings schema) as a second line.
  - *Language and timestamps:* one app kept English (login page, system texts, `MM/dd/yyyy`) for a Dutch spec, and the log page showed only dates. Skill `intent-spec` (default language and formats follow the spec, `set-default-language!`, translate system texts), `inzage-logging` (log views date and time to the second), tester checks both. No check: the CLI reads the default language, but the spec's language is not in the model.
- **SSO with MFA mandatory outside local test (owner decision):** required setup choice `mfa=idp-enforced|none-with-reason` (+ `mfa_reason`, open-decision row `NEN038 | mfa`); `sso_by_agent=no` also becomes an exception (`NEN038 | sso`). New rule **NEN038** (error): local-login gate constant `LokaalInloggenToegestaan` defaulting to true; no SSO configuration or no gate with `sso_by_agent=yes/prepare`; the two opt-outs. Skill `user-lifecycle` (gate + after-startup deactivation of local accounts, conditional access at the IdP, provisioning flow via `GlobalUserProvisioningMicroflow` (OIDC SSO 5.0+) that refuses tokens without MFA in `amr`/`acr`, `ACRValues` 2.3+), tester gate probe, `beleid/toegangsbeleid.md` (new), CONTROL-MAP 8.5, `controls.json`; Stop hook treats NEN038 `mfa`/`sso` as human decisions.
- **Tamper-evident NEN 7513 log (owner decision):** with `log_store=app-entity` the app seals each `InzageEvent` in a hash chain: `[LOG-CHAIN]` seal entity (gapless `Volgnummer`, `VorigeHash`, HMAC-SHA256 `Hash` with `LogChainKey` per environment), single-threaded scheduled sealer, `[LOG-CHAIN-VERIFY]` flow and privacy-officer page reporting the first broken link, gap or unsealed event, daily anchor outside the database. Built as an app-side seal, not inside the module package (concurrency, published package with its own tests). New rule **NEN039** (error); skill `inzage-logging`, tester, `beleid/logcontrole.md`, CONTROL-MAP and `controls.json` 8.15.

## Done in v0.3.5 (proof pilot 9: Opus and Sonnet built the zorg-dossier app with v0.3.4)
- **Contract-typed attributes (NEN036):** the spec's interface contract required `Zorg.Patient.Geboortedatum` as DateTime; both agents encrypted it into a companion String and cleared the DateTime in the before-commit, yet NEN036 fired on name and type. New marker `[ENCRYPTED-IN: <Companion>]`: accepted only when the companion is an `[ENCRYPTED]` String on the same entity, a before-commit event handler (or a callee, 2 levels) changes the typed attribute to `empty`, and, for a BSN, a blind index exists; otherwise one error with the reasons. Plain storage stays an error; XPath or sort on the cleared attribute is an error like one on an encrypted attribute. Recipe in skill `field-encryption`. Alternative weighed: a person's exception per attribute; rejected, because the pattern is technical, recurring and checkable.
- **Privacy-officer log search vs blind index (NEN036 (g), (h)):** the PO's per-patient search compared the typed BSN with the stored HMAC (found nothing, both apps), and the module's `Dossier_Overview` wrote the typed BSN into the log (Sonnet; `--scan-db` FOUND). With an encrypted BSN: error for a log search on `Identificator` without an HMAC/blind-index call or a `*Hash` comparison, and for `NEN7513InzageLog.Dossier_Overview`/`ACT_Dossier_Zoeken` open to a user role; (g) also covers a BSN passed as `Zoekvraag`. Skills `inzage-logging` and `field-encryption` (own lookup: normalise, HMAC, search, log only the hash; the full BSN only after decrypting from the patient, NEN034), tester: search by full BSN returns events, `--scan-db` after the PO search.
- **Retention vs hash chain (NEN039 (f)-(h)):** the clean-up deleted old events but kept their seals, so verification reported tampering. Retention now runs in a `[LOG-RETENTION]` flow that deletes seals with their events from the head in `Volgnummer` order and writes an HMAC-sealed, append-only `[LOG-CHAIN-CHECKPOINT]` (`Volgnummer`, `Hash` of the last deleted seal, `Zegel`) where verification starts; the module's own clean-up stays off. NEN039 checks the flow, the checkpoint entity, that the verify flow reads it, and `OpschonenAan` not true in the model. Tester: run retention, then the chain check is OK.
- **Login page language:** `theme/web/login.html` is static theme HTML, not translated by the app language (Opus app stayed English). Skill `intent-spec` (translate `login.html` texts and `lang`, the login error is the system text `Login failed`/the runtime's message via the app language), tester check on the login page and the wrong-password message. No check: the CLI reads the model, not theme files.
- **Relink bypass (NEN037 (f)):** the Beheerder could change the Zorgverlener–Account association through entity access (client API), past the audited relink flow. A member (association or attribute) that a `[ROLE-GRANT]` flow changes (2 levels; `[ROLE-AUDIT]` members excepted) must not be writable by any user role through entity access. The relink flow is a `[ROLE-GRANT]` flow. Skill `user-lifecycle`, tester probe (client API write attempt).
- **Privacy officer over-broad read (NEN024 (c), warning):** both apps gave the PO unconstrained read on `Behandelrelatie` and `Noodtoegang`, free-text reasons included. Warning for a non-clinical role with a read rule without XPath on a persistent entity linked to the `[PATIENT-IDENTITY]` entity. Skills `access-model-zorg` and `break-the-glass` (review fields only, XPath-limited, or copies from a logging review flow).

### v0.3.5, independent review (GPT Astra in Codex built "Wijkdossier" with the harness, runs r1 and r2)
- **XPath pattern (H05):** the relationship-OR-emergency read rule in skill `access-model-zorg` used two bracketed predicates joined by `or`: CE7802 in `mendix app check` (only reported with app security on). Now one outer predicate with parenthesised paths; proven on a blank 11.18 app (0 errors).
- **Sort direction (H04):** the official CLI 11.18 silently stores `desc` and `descending` in a microflow retrieve as ascending; only `Descending` persists. Skill `inzage-logging` and the fixture use `Descending` and say to read it back with `microflow-view`.
- **Companion search removal (M02):** revoking the roles of `Dossier_Overview`/`ACT_Dossier_Zoeken` left CE0557/CE0106 (buttons still pointing at them) and CW7665. Skill `field-encryption` now removes the `dossierButton` and the four search documents; verified on a fresh import of the shipped `.mpk` (0 errors, no CW7665).
- **NEN036 labels (M03):** string literals passed as `Zoekvraag`/`Identificator` are labels, not values (`'Noodtoegang: zoeken op BSN'` passes); a literal with an 8- or 9-digit number still fails. Fixture rows both ways.
- **Setup (M01/F09, H01/F02, H03/F04, F05, L02):** `--set` values with spaces round-trip; GitHub installs `nen7510-acceptance.yml` too (GitLab/Azure: note, no bundled job); CODEOWNERS covers `*.mpr`, `mprcontents/`, `theme/`, `themesource/`, `widgets/`, Java/JavaScript, `vendor/`, `.nen7510-choices`, the registers; managed vs project-owned files, `--force` writes `.new` for project-owned files, `--dry-run`; no `__pycache__`/`.DS_Store`; an empty exceptions register with header. 27 setup tests in `tests/tools/run.sh`.
- **Admin password (H08):** never written into the committed model (readable in git, breaks the clean commit; empty is CE0129). `tools/acceptance` gives its copy a random one (`copy_overlay` in tests.json); `tools/set-admin-password` requires `--disposable` and refuses the project itself; each environment sets its own at deploy (release checklist).
- **Opaque patient reference (F06):** skill `integrations` prescribes `patient/{patientRef}` (random UUID on the identity entity), never a BSN in path or query; a contract that mandates the BSN gets it in a POST body over mTLS, logged as HMAC, with a decision note and the privacy officer's approval. Proof spec S1 (`patient/{bsn}`) is such a contract.
- **Bootstrap stage (M07/F03):** a recorded baseline (`docs/bootstrap/baseline.json`), allowed scope until the first green full check, no exceptions to get green, NEN013 and every error keep blocking merge and release (README section 5 step 0, AGENTS.md, setup output).
- **Prepared vs commissioned (H06):** `tools/evidence --commissioned sso-mfa=|exchange=`; summary and manifest show per control `voorbereid` vs `in gebruik genomen`; release checklist asks for the latter before production.
- **Counts (L01):** README rule and test counts match the suites (34 rules; 120 check, 113 tool, 56 hook tests); CONTROL-MAP no longer says commit binding is missing.

### Deferred to v0.4 (from this review)
- **Codex adapter and portability (H10/F08):** record requested policy and observed capabilities separately; an editor-independent preflight, a CI-verifiable tester handoff, session records beyond Claude Code.
- **Browser preflight (H09):** check writable caches, browser launch, ports and PID ownership before the tester starts; separate runtime assertions from UI results; handle denied process inspection on shutdown.
- **Test manifest (M06/F07):** bind tester and acceptance results to a manifest of model, theme, `javascriptsource/`, `javasource/`, widgets, test inputs, CLI and package hashes instead of the model signature alone; generate README counts from it.
- **Package provenance (M05):** package manifest with digests and supplier confirmation for Marketplace modules; group third-party Java/JS actions by verified provenance.
- **Administrative audit pattern (M08):** a separate administrative projection and audit event type for staff oversight (teams, roles), apart from patient searches in the NEN 7513 log.

## Done in v0.3.6 (proof pilot 10: Opus and Sonnet built the zorg-dossier app with v0.3.5)
- **Stop gate, build work:** check errors that are build work now get 8 tries (was 3) before "not verified" ends the gate. Sonnet stopped at 42 of 90 minutes after three unchanged tries and left NEN039 (hash chain) unbuilt "for time budget". The gate message names unbuilt controls as build work with a recipe.
- **NEN040 app language (new rule):** setup choice `app_language` (`nl_NL` default, `en_GB`, `en_US`). Error when the default language differs, or with a Dutch choice when `theme/web/login.html` keeps the English texts. Both pilot 10 apps stayed `en_US` (English platform texts and wrong-password message, `MM/dd/yyyy` on the module's Logcontrole), although skill intent-spec gave the recipe. `(set-default-language! "nl_NL")` also fills Mendix's built-in Dutch system texts (checked: `mendix.signin.username` = "Gebruikersnaam").
- **NEN037 (g) self-grant guard:** a `[ROLE-GRANT]` flow needs a decision on `$currentUser` (Opus: the Beheerder could make its own account Zorgverlener and then use break-the-glass on any BSN; J2 high).
- **NEN034 (b):** an own log or review overview that shows a BSN-named attribute next to a user attribute (Sonnet: the privacy officer's `/p/inzage` showed the decrypted full BSN per viewed patient). Search boxes (input) do not count.
- **NEN035 (d):** an export file entity readable without an owner XPath (Sonnet: every Zorgverlener could read every export, contents included).
- **NEN039 (i):** warning for a chain without any retention (Opus: module clean-up off, no `[LOG-RETENTION]` flow, so the log never shrinks). The J2 point "retention breaks the chain" in that run was a misreading: the reviewer took the decision branch `(true 5)` for the constant's value.
- **Emergency-access protocol:** the `[DOSSIER-VIEW]` flows log `Noodtoegang` when the patient is visible only through an unexpired emergency access (Opus logged `Behandelrelatie`, so the views were missing from the emergency review). Skills break-the-glass, inzage-logging and verify.
- **Retest loop:** update `DONE.md` before every tester re-run, retest only the fixed FAILs and the flows the fix touched, and hand over after three rounds with the same FAIL (Opus spent its last 25 minutes in full re-walks and hit the time limit).
- Rules checked against the two pilot 10 apps before release: Opus now gets NEN037 (g) plus the NEN039 (i) warning; Sonnet gets NEN034 (b), NEN035 (d), NEN037 (g), NEN039 and NEN040.
- CLI note: `(action DownloadFileAction (fileDocumentVariableName "E"))` without the inner parentheses ends in internal error MML2900; `(action (DownloadFileAction ...))` works.

## Open after v0.3.4
- **NEN7513InzageLog 1.1 (published API change):** hash the identifier inside the module (own key constant, same normalisation) so `Dossier_Overview` accepts a BSN and `IdentificatorWeergave` masks the real BSN instead of the hash; until then the privacy officer needs an app-side lookup (skill `inzage-logging`).
- **NEN036 runtime gap:** the rule sees markers, not that the before-commit encrypts; detect a before-commit event on entities with `[ENCRYPTED]` attributes that calls `Encryption.Encrypt`.
- **Scan coverage:** `--scan-db` only covers the built-in HSQLDB of the throw-away run; add a Postgres variant (pg_dump of the test database) for CI.
- **Encrypted file documents** (PGP part of the Encryption module) for uploaded letters and scans: not covered yet.
- **NEN7513InzageLog 1.1, native hash chain:** move the seal into the module (attributes on `InzageEvent`, sealing in the module's own scheduled event, verification page in the module) and let NEN039 accept either; keep the app-side `[LOG-CHAIN]` seal working for 1.0. `tools/acceptance` could verify the chain straight from the HSQLDB files (not built: the tester uses the verification page).
- **NEN038 follow-ups:** detect that the after-startup flow reads the gate and deactivates local accounts, and that the provisioning flow checks `amr`/`acr`; verify the OIDC SSO token/claims access path for the MFA check on a real Entra ID tenant.
- **NEN037 follow-ups:** detect whether the `[ROLE-GRANT]` flow really changes `System.User.UserRoles` and records old roles and reason (now: marker plus a create of a `[ROLE-AUDIT]` entity); optional four-eyes approval for clinical grants; a language check if a setup choice `ui_language` is added (the CLI exposes `(default-language)` cheaply).
- **Pilot check:** run a pilot with `field_encryption=bsn+health+contact` and confirm agents build the before-commit and the blind-index search without loops.

## Done in v0.3.7 (benchmark findings: faster tester and checks, same controls)
Benchmark 2026-12-29 (54 runs, arms A/A+/B): B cost ~2.5x and took 65 vs ~22 min. The checks themselves cost 2-6 min
per run; the tester took 50-70% of a B run (5-12 app starts, 12-34 hand-written Playwright runs), and 4 of 18 B runs
stopped after 15-21 min saying their 90 minutes were over, after repeated stop-hook rounds without building anything.
- Stop hook: shows the session time from the transcript ("Session time so far: N min"), puts the first build-work error
  first as "Start with:", and says so when the agent stops again without any model change.
- `tools/acceptance --serve`: reuses a running app when model, users, seed, constants and ports are the same; rebuilds
  by itself when they differ (no more "stop it first" error round).
- New `tools/probe`: standard probes the tester used to hand-write: default admin password, legacy /xas/ XPath read,
  reads by object id over each entity's id range per user (strict mode does not stop those), login page language.
  E2E test `tests/acceptance-runner/probe.sh`: clean app 0 foreign patients by id, planted defect 2.
- Tester agent: keeps the app running, runs `tools/probe` before its walk, one script per role or flow, and on a retest
  reruns its existing scripts unchanged instead of rewriting them.
- Sandbox exclusions: `tools/probe *` added (docs/claude-code-user-settings.md).
Open for v0.4: start-run/agent timeouts must kill the agent's process group (orphaned `mendix mcp serve` locks the
model); give agents their own GRADLE_USER_HOME when several experiments share a Mac; measure v0.3.7 on a pilot.

## Done in v0.3.8 (feedback from the balie-app session, 2026-12-30)
- NEN041 (new, error): a callable flow that gets patient data from an external system (Call REST, REST operation, web
  service, import) and returns or creates `[NEN7513]` objects must log (Log_Inzage/Log_Zoekactie/Log_Uitwisseling).
- NEN022: Call REST addresses are in `customLocationTemplate` in CLI 0.9.0; the rule read `customLocation` and missed
  every literal http:// address. Fixed; plus a warning for a literal address not taken from a constant.
- `identity_entity=none` (+ `identity_reason`): an app that stores no patient data can go green; the line `none identity`
  makes every persistent `[NEN7513]` entity and `[PATIENT-IDENTITY]` mark an NEN013 error.
- NEN042 (new): FeedbackModule warning (default `feedback_widget=remove`), error for a feedback widget on an app page or
  layout (that error path has no fixture: the CLI cannot place the widget; tested only by reading). Setup choice
  `feedback_widget`.
- Skill `ai-in-app` (new) and setup choice `app_ai`; spec section 8 "AI in de app"; AGENTS.md rules for live sources
  and AI in the app.
- Skills: `inzage-logging` step 9 (live source), `access-model-zorg` "access by appointment" for desk roles,
  `intent-spec` one approval round for intent + spec + proposed choices; spec template now has the same ten sections
  as the skill (Taal en formaten added), acceptance tests refer to section 9.
Open for v0.4: a rule for AI tool microflows (entity access, logging, confirmation) after checking on a real Agent
Commons app whether tools run with the user's or system rights; example acceptance test for the desk role.

## Done in v0.3.9 (independent test and repair round of the balie-app, 2026-12-30; points 9-20, 26)
- NEN7513InzageLog 1.1: `Log_Zoekactie` and `Log_Uitwisseling` take the protocol and an explanation (a receptionist is
  not `Behandelrelatie`; breaking change); `Log_Opdracht` commits an "opdracht" event in its own transaction before a
  change in another system, `Log_Uitkomst` logs uitgevoerd / geweigerd / onbekend; log pages show the time to the
  second, a count and Dutch captions, their content is in snippets for the app's own layout, and the review actions
  no longer open fixed module pages.
- Skill `inzage-logging`: raw live answers in entities without an access rule, readable copies only for logged rows
  (29 names went to the browser for one logged hit); step 10 for changes in another system.
- Skill `user-lifecycle` "Ending sessions": deactivation, role change and a new password end open sessions and login
  tokens (Java templates `JA_Sessies_Afmelden`, `EigenTransactie`; deleting `System.Session` ends nothing).
- Tester: open-session check, patients sent to the browser vs logged, never print the environment.
- Hook `env-guard.sh` refuses `env`, `printenv`, `set`, `export -p`, `declare -p`, `compgen -v`, `/proc/*/environ`
  (a CI token reached a tester transcript).
- `tools/probe`: signs in again when a page ended the session (false 401s), reports every object sent to the browser
  per type. `tools/acceptance --const Name=@env:VAR | @file:path` keeps secrets off the command line.
- `bin/setup --force` refuses a dirty working tree (`--allow-dirty` overrides), asks for confirmation on a terminal,
  and never writes the person-owned `checks/dossier-entities.txt` on an upgrade (it prints a proposal).

## Done in v0.4.0 (balie-app points 13, 15, 16, 20, 21, 23-25, 27)
- NEN043 (new, error): a flow with patient data that changes another system logs `Log_Opdracht` on every path before
  the call and `Log_Uitkomst` after it or in its error handler (path check over sequence, error-handler and loop flows).
- NEN044 (new, warning): popup on a new uncommitted object with the default close action (Escape drops the row).
- NEN045 (new, warning): list view on the default page size of 10; Data grid 2 with virtual scrolling and no row count.
  NEN044/045 skip the NEN7513InzageLog module (its pages are tested in its own repository).
- NEN039 (j), warning: no `[LOG-CHAIN-HEAD]` (signed last state) read by the verification; skill `inzage-logging` 4b
  (never move the head when the check fails; re-check when retention ran during the check), anchor compared in the
  verification, retention repeats batches until nothing old is left (with a time budget and an alert).
- Skill `integrations` and the release checklist: `/rest-doc/`, `/api-doc/`, `/odata-doc/`, `/ws-doc/` closed outside
  local; `tools/probe` reports which answer without a login.
- `tools/verify-env up|down|status` (new): mock EPD, fault proxy and other helpers from `tests/verify/helpers.json` on
  free ports; `tools/acceptance --serve` takes their constants. `tools/acceptance --kill`: SIGKILL that keeps the
  database files for `--scan-db` (the "opdracht" event must survive a crash).
- Tester: busy session ended, page open across midnight, cut-off chain end, lost EPD answer logs `Onbekend`, crash test.
- CLI forms in AGENTS.md and `docs/MENDIX-CLI-NOTES.md` (step numbers vs labels, Java object parameters, `set-microflow!`
  resets entity access, `set-page!` MML5003 with Data grid 2, `create-java-action!` throws until filled,
  `newHttpMethod`).
Open: a rule for AI tool microflows (after checking a real Agent Commons app); example acceptance test for a desk role;
an NEN043 fixture with `Log_Uitkomst` in an error handler; NEN7513InzageLog: hash the identifier inside the module.

