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
