# Control map: NEN 7510 controls and the harness

Every part of the harness exists for a control. This table is the source of truth. It says how hard each guarantee is, where it comes from, what evidence it leaves and what stays with the organisation. A part without a control does not belong here; a control without a part is listed under *Gaps*.

- **Numbering** follows ISO/IEC 27002:2022 as used in NEN 7510-2:2024 (cited edition NEN 7510-2:2024+A1:2026; see the editions table in the README, section 16). NEN 7510-1 clauses follow the ISO/IEC 27001:2022 structure.
- **Not validated.** This mapping was made by the harness authors. It awaits validation by an independent, experienced NEN 7510 auditor against the full standards. Use it as input for your Statement of Applicability, not as a replacement.
- **Model level, not runtime.** "Verified" below means the harness's own tests show the check or tool behaves as intended on fixture apps. It says nothing about actual patient access or logging in your production app. That needs your own acceptance results and operational evidence.

## Assurance levels
The column *Harness reaches* gives the highest level the harness can reach on its own. The two top levels always need the organisation.

| Level | Meaning |
|---|---|
| **Documented** | The requirement is written down (skill, template, policy). |
| **Configured** | A supporting measure is configured (deny rule, hook, CODEOWNERS, pipeline file). |
| **Implemented** | The expected implementation is present (tool, module, check) and runs. |
| **Verified** | Tests show the expected behaviour (fixture apps with planted defects, tool tests, module scenario tests). |
| **Operationally demonstrated** | Evidence shows effective operation over a defined period. Needs your reviews, releases and log reviews over time. |
| **Independently assessed** | A qualified independent reviewer assessed the evidence. Needs your auditor. |

## Enforcement
| Mechanism | Meaning |
|---|---|
| **instruction** | A rule in `AGENTS.md` or a skill. The agent follows it, but it can skip it. |
| **hook** | A Claude Code deny rule or hook. It blocks locally, in Claude Code only. It does not apply in Copilot, Cursor or cloud threads, and creative shell commands can get around it. |
| **check** | A rule in `checks/check.sh` (40 NEN rules NEN001–NEN045, BSN001, SECR001, VULN00x, EXC00x). It fails locally through the Stop hook (except NEN013 and EXC00x findings recorded for a person in `docs/open-besluiten.md`) and always in CI. |
| **CI** | It blocks the merge for every tool and person, **only if** the customer's platform requires the job in branch protection, CODEOWNERS has real people and admins cannot bypass it. |
| **evidence** | Generated for the auditor by `tools/` (dossier, release evidence, audit queries, quarterly report). |

## Sources
| Code | Meaning |
|---|---|
| 7510-1 | NEN 7510-1 clause (ISMS) |
| 7510-2 | NEN 7510-2 control |
| 7512 / 7513 | NEN 7512 / NEN 7513 |
| law | AVG, Cyberbeveiligingswet, AI Act (article given) |
| Mendix | Mendix platform practice |
| baseline | The harness's own choice, stricter than or beside the standards |

Roles: PO = product owner, Dev = development team or partner, SO = security officer, PrO = privacy officer (or FG), Mgt = management. Same names as `beleid/raci.md`.

## Development controls
| Control (source) | Harness part (enforced by) | Harness reaches | Evidence | Role | Stays with the organisation |
|---|---|---|---|---|---|
| 5.8 Security in project management (7510-2) | `intent.md` → `spec.md` with security, privacy and NEN 7513 sections, skill `intent-spec`; `docs/risicoanalyse.md` per app (instruction, review) | Documented | signed spec per change; risk analysis with release criteria | PO | approving specs; residual-risk decisions |
| 5.9 Inventory (7510-2) | SBOM and module list in the release evidence; `docs/components.md` (evidence) | Implemented | `evidence.zip` (SBOM); components register | Dev | the application inventory across all systems |
| 5.14 Information transfer (7510-2, 7512) | Skill `integrations`; `docs/integrations.md`, `docs/uitwisseldossier.md`; NEN007, NEN017 (no auth), NEN022 (http:// or literal password) (check, instruction) | Verified for the auth checks; Documented for trust and the exchange dossier | check results; one exchange dossier per integration | PO, SO | legal basis, agreements with the other party, NEN 7512 trust decisions; NEN 7512 support is guidance pending validation |
| 5.15 / 8.3 Access control (7510-2, Mendix) | NEN001, NEN002, NEN003, NEN004, NEN012, NEN014, NEN015, NEN018, NEN033, NEN035 (check, CI) | Verified (model level) | check results; role matrix and its diff per release; acceptance results | Dev, PO | the business authorisation model (`docs/autorisatiemodel.md`), approved by care professionals |
| 5.16–5.18 Identity, authentication, access rights (7510-2) | Skill `user-lifecycle` (account-manager recipe: own module role, never `Administration.Administrator` or `manageAllRoles`, clinical roles granted only through an audited `[ROLE-GRANT]` flow with an append-only `[ROLE-AUDIT]` record and a privacy-officer review page; audit record on every account relink, itself a `[ROLE-GRANT]` flow whose members no user role may write through entity access; SSO per setup choice `sso_by_agent`); NEN006 (demo users), NEN024 (over-privileged roles; a non-clinical role reading every treatment relation or emergency access, warning), NEN037 (account management that escalates to patient data; members managed by a `[ROLE-GRANT]` flow writable through the client API); recertification frequency per profile (check, instruction, evidence) | Verified for NEN006/NEN024/NEN037; Documented for the lifecycle | check results; recertification records | PO, SO | joiner/mover/leaver, temporary and external staff, service identities, periodic role review |
| 5.19–5.23 Suppliers, cloud (7510-2, law: AVG art. 28, Cbw supply chain) | `keuzes.md` (AI tool, model access, hosting); `beleid/leveranciersregister.md` with AI fields (evidence) | Documented | filled register with assurance reports and processing agreements | SO | assessing suppliers; contracts; assurance for direct model access or an own gateway |
| 5.24–5.28 Incidents (7510-2, law: AVG art. 33/34, Cbw) | `beleid/incidentprocedure.md`: three separate assessments per event (evidence) | Documented | incident register with the three assessments | SO, PrO | the incident process; legal check of Cbw applicability, thresholds and route |
| 5.29 / 5.30 Continuity (7510-2) | Skill `continuity`; RTO/RPO in `keuzes.md`; restore test per profile; rollback plan per release; integrity and availability evidence in `docs/risicoanalyse.md` (instruction, evidence) | Documented | restore test with measured vs agreed RTO/RPO; clinical fallback procedure | PO, Mgt | running the restore tests; clinical fallback; agreeing RTO/RPO with care |
| 5.34 / 8.12 Privacy, data leakage (7510-2, law: AVG art. 25/32) | BSN guard on prompts, Bash and file tools (hook); NEN042 (FeedbackModule screenshots, v0.3.8); skill `ai-in-app` (AI inside the app, v0.3.8); BSN001 and SECR001 scans, gitleaks over the history in CI (check, CI); NEN019 (offline sync), NEN020 (exports), NEN035 (no bulk REST on patient data, export files deleted after download), NEN034 (no full-BSN log overview), NEN036 (field encryption) (check) | Verified for the scans; Configured for the hook | check results; CI logs | Dev, PrO | patient data without a BSN (names, diagnoses, screenshots, letters): synthetic data, environment separation, AI contract; the DPIA |
| 6.3 Training (7510-2, law: AI Act art. 4) | `beleid/training.md` (evidence) | Documented | filled training record | Mgt | delivering and recording training |
| 8.2 / 8.31 Privileged access, separation (7510-2) | Deny rules (secrets, force-push, push to main, merge, edits to checks, CI, tools and evidence); branch protection; no production credentials in the agent environment (hook, CI, instruction) | Configured | settings in the repo; branch protection settings | Dev, SO | branch protection and production secrets in the platform; machine-level settings (`docs/claude-code-user-settings.md`) |
| 8.4 Access to source code (7510-2) | CODEOWNERS on critical paths; protected `checks/`, `tools/`, CI and `.nen7510-harness` (CI) | Configured | CODEOWNERS; review records | SO | real CODEOWNERS; who has admin rights on the repository |
| 8.5 Secure authentication (7510-2) | NEN005, NEN014, NEN031, NEN032; NEN038 (sign-in outside local test through the IdP: SSO configuration present, local-login gate `LokaalInloggenToegestaan` default false; opt-outs `mfa=none-with-reason` and `sso_by_agent=no` are exceptions a person approves); choices `idp`, `sso_by_agent`, `mfa`; skill `user-lifecycle` (MFA by IdP conditional access, the app refuses a token without MFA in `amr`/`acr` where sent); `beleid/toegangsbeleid.md`; tester probes the gate (check, instruction, evidence) | Verified for the model rules and the gate; Documented for MFA at the IdP | check results; IdP conditional-access policy export per release; tester report (gate) | SO | IdP, MFA policies, session settings in the Portal; the model cannot show that the IdP enforces MFA |
| 8.8 Technical vulnerabilities (7510-2) | VULN001/VULN002: JARs, widgets and modules against OSV; SBOM in every release (check, CI, evidence) | Verified | scan results per release | Dev | patching the platform and runtime; components the scan cannot see |
| 8.9 Configuration (7510-2) | NEN008 (secret in a constant default), NEN021 (test module reachable in production) (check) | Verified | check results | Dev | runtime settings per environment |
| 8.15 Logging (7510-2, 7513) | Module `NEN7513InzageLog`; NEN041 (live external patient data logged, v0.3.8), NEN043 (a change in another system logged in its own transaction before the call, v0.4.0), NEN039 chain head (cut-off end noticed, v0.4.0), NEN009, NEN010, NEN016, NEN026, NEN034 (no full-BSN log overview outside the module), NEN037 (role-change audit append-only and readable by the privacy officer); NEN039 (tamper-evident log with `log_store=app-entity`: `[LOG-CHAIN]` seals with gapless `Volgnummer` and HMAC chain, sealing and `[LOG-CHAIN-VERIFY]` microflows, daily anchor outside the database; retention through a `[LOG-RETENTION]` flow that deletes seals with their events from the head and writes an HMAC-sealed `[LOG-CHAIN-CHECKPOINT]`, module clean-up off); NEN036 (the privacy officer's per-patient log search hashes the entered BSN; the module's `Dossier_Overview` closed while the BSN is encrypted); log views show date and time to the second (skill `inzage-logging`, tester); NEN033 (no read access on dossier content, so every view passes a logging `[DOSSIER-VIEW]` microflow; found by the proof's data-API test, J1b.36) (check, CI) | Verified (model level; module scenario tests 48/48) | check results; acceptance results with an inzage event | Dev, PrO | event quality at runtime; retention decision (`beleid/logcontrole.md`); the log store as sensitive data in the DPIA |
| 8.16 Monitoring, log review (7510-2, 7513) | Review queue in the module; `beleid/logcontrole.md`; review frequency per profile; review counts in the quarterly report (evidence) | Implemented | review exports in `docs/logreview/`; quarterly report | PrO | actually reviewing; follow-up of findings; coverage metrics (on the roadmap) |
| 8.24 Use of cryptography: field-level encryption (7510-2, law: AVG art. 32) | Setup choice `field_encryption` (required) and `name_search`; skill `field-encryption` (Marketplace Encryption module, AES-256-GCM; blind index HMAC-SHA256 with its own key for full-BSN search; decrypt only in logged flows; keys per environment, rotation); NEN036 (check; a contract-typed attribute via `[ENCRYPTED-IN: <Companion>]` plus a before-commit that clears it); tester database scan `tools/acceptance --scan-db` after seeding; `beleid/cryptografiebeleid.md` (instruction, check, evidence) | Verified (model level: NEN036 on the fixtures; the scan finds a plain BSN in a throw-away HSQLDB run) | check results; tester report with the scan; key register and rotation log | Dev, SO | keys in the vault per environment, who holds them, rotation; disk, backup and network encryption of the environment (hosting); validation of the module |
| 8.25 Secure development life cycle (7510-2) | `beleid/ontwikkelbeleid.md`, this harness, `keuzes.md`, the ontwikkeldossier (evidence) | Implemented | ontwikkeldossier; recorded choices | Dev, SO | adopting the policy in the ISMS |
| 8.26 Application security requirements (7510-2) | `spec.md` security section; acceptance tests protected from agent edits, run by `tools/acceptance` (CI on release tags) (instruction, hook, CI, evidence) | Implemented | `tests.json` in the release evidence | PO, Dev | release criteria per app. At v0.2.3 a pack can be "complete" without acceptance results; fixed in v0.3.0 |
| 8.27 Secure architecture (7510-2) | Skill `access-model-zorg`; `docs/decisions/` (instruction) | Documented | decision records | Dev | architecture review |
| 8.28 Secure coding (7510-2, Mendix) | `mendix app check` with security recommendations plus all NEN rules; NEN011 (Java/JavaScript); fresh-agent review against `REVIEW.md`; `docs/components.md` and SBOM (check, CI, evidence) | Verified for the checks; Configured for the review | check results; review records | Dev | human review quality |
| 8.29 Security testing (7510-2) | Skill `verify` and the separate `tester` agent (fresh context, `tools/acceptance --serve`, report bound to the model signature; Stop hook requires it); `tools/acceptance` with negative tests per role and a ZAP baseline; releasechecklist; pentest frequency per profile (instruction, hook, CI, evidence) | Implemented | `docs/verify/report.md`; `tests.json`; pentest report | Dev, SO | independent acceptance and the pentest. The tester agent is developer verification by a second agent, not independent approval |
| 8.30 Outsourced development (7510-2) | The harness, `keuzes.md` with the partner as owner, contract clause in `beleid/ontwikkelbeleid.md` (evidence) | Documented | contract; partner's evidence | PO | the contract and auditing the partner |
| 8.32 Change management (7510-2) | Agent-session records (SessionEnd hook, `tools/audit sessions`); small PRs; `Assisted-by` trailer (CI check); PR template; release evidence with reviewers, approvals and role-matrix diff; `tools/audit steekproef` (CI, evidence) | Implemented | release evidence; audit queries | PO, Dev | approving releases; deploying; binding the tested build to the deployed one (v0.3.0, provenance later) |
| 8.33 Test information (7510-2) | Skill `test-data`; BSN guard; BSN001; `beleid/testdatabeleid.md` (hook, check, instruction) | Verified for BSN001; Documented for synthetic data | check results; decisions on any production copy | Dev, PrO | keeping production data out of test, also without a BSN |
| Treatment relationship (healthcare practice; to verify against the NEN 7510-2 healthcare additions) | Skill `access-model-zorg`; NEN015, NEN002 on the identity entity, NEN033 on content (check) | Verified (model level) | check results; acceptance tests with ended and missing relationships | PO, PrO | which relationships count (`docs/autorisatiemodel.md`) |
| Break-the-glass (7510-2 8.3, 7513) | Skill `break-the-glass`. NEN012/NEN018 accept a `[BREAK-THE-GLASS]` flow only when it logs the access and takes a reason; the marker covers its non-callable sub-microflows along the call path (up to 3 levels). NEN027 lists every marked flow for CODEOWNER review. Every emergency lookup is logged, also when no patient is found, and found/not found/refused show one neutral message (no BSN oracle; skill and tester probe, no check). Logging and review queue in the module (check, instruction, evidence) | Verified (model level) | NEN027 list per release; review records per emergency access | PrO | reviewing every emergency access within the profile's deadline; the access period |
| Exceptions (baseline, 8.25) | `checks/exceptions.tsv` (EXC001 expired, EXC002 incomplete), in the release evidence and quarterly report; `checks/dossier-entities.txt` (NEN013) so tags cannot be dropped silently (check, CI, evidence) | Verified | exceptions register; release evidence | SO | approving exceptions; NEN013 classification decisions with human handoff (in progress v0.3.0) |

## ISMS and privacy links (the harness supplies input only)
| Requirement (source) | Harness input | Harness reaches | Stays with the organisation |
|---|---|---|---|
| Risk assessment and treatment (7510-1 6.1.2, 6.1.3) | `docs/risicoanalyse.md` per app: questions, controls, evidence, release criteria, residual-risk owner | Documented | the ISMS-wide risk analysis and treatment plan; Statement of Applicability |
| Internal audit (7510-1 9.2) | `tools/audit` queries and repeatable samples | Implemented | planning and doing the audit |
| Management review (7510-1 9.3) | `tools/kwartaalrapport` | Implemented | holding the review and deciding |
| Nonconformity and corrective action (7510-1 10.2) | improvement actions in the quarterly report | Documented | owner, due date, evidence of completion, reassessment |
| DPIA (law: AVG art. 35) | spec section 5; `beleid/logcontrole.md` (the log store is sensitive) | Documented | doing the DPIA |
| Breach notification (law: AVG art. 33/34) | `beleid/incidentprocedure.md` | Documented | the assessment, notification and register |

## Demonstrating compliance (opzet, bestaan, werking, verbetering)
| Auditor question | Answer | Who closes the gap |
|---|---|---|
| How do you meet control X? (design, *opzet*) | `tools/dossier` → `docs/nen7510-ontwikkeldossier.md`: 5W+H per control, owners, frequencies, SoA lines incl. "n.v.t., omdat …" | harness |
| Show that it was in place in this release (existence, *bestaan*) | `tools/evidence <version>` → `docs/releases/<version>/` plus `evidence.zip` with hashes | harness, with acceptance results supplied |
| Show that it worked over the period (operating effectiveness, *werking*) | `tools/audit changes / ai / exceptions / releases`, `tools/audit steekproef --period … --n 5` (repeatable sample with seed); `tools/audit verify` detects changed files | organisation: evidence over a period |
| Show that you improve (PDCA, *verbetering*) | `tools/kwartaalrapport` → trends, review coverage, log reviews versus profile, improvement actions, management review input (NEN 7510-1 9.3) | organisation: corrective actions tracked to reassessment |

## Gaps (known, on the roadmap: [BACKLOG-v0.3.md](BACKLOG-v0.3.md))
- Evidence binding: `tools/evidence` counts acceptance results and the model inventory only from the released commit with a clean work tree (`commit`, `dirty`); the GitHub attestation of `tests.json` is checked by the auditor (`gh attestation verify`), not by the tool.
- Prepared vs commissioned (v0.3.5): a green NEN038 or NEN035 shows the model is **prepared** (SSO configuration and gate, MFA claim check; single-patient, scoped, logged services). Whether the IdP enforces MFA for this app and whether a receiver accepted the mTLS/OAuth exchange is **commissioned** only with proof from the target environment (`tools/evidence --commissioned`); the pack shows both states per control.
- Admin password (v0.3.5): the model value in git is not a control and is never changed in the committed model; each environment sets its own at deploy (release checklist), and `tools/acceptance` / `tools/set-admin-password --disposable` randomise it in throw-away copies only. NEN032 stays a warning; the release checklist carries the per-environment record.
- Provenance: hashes show integrity, not who generated a pack, from which inputs, or that the tested build was deployed.
- NEN 7513 event quality at runtime is not checked field by field; review effectiveness (population, coverage, age, findings) is not yet in the quarterly report.
- Vulnerability scan coverage: Marketplace modules and widgets without npm metadata are listed but not scanned (8.8).
- ZAP runs unauthenticated; an authenticated DAST scan per role is not built.
- Agent-session records exist for Claude Code only.
- Field encryption: NEN036 sees markers and names, and for `[ENCRYPTED-IN]` that a before-commit clears the typed attribute, not that it encrypts; the runtime scan covers the throw-away HSQLDB run, not production or Postgres. The NEN7513InzageLog module's own BSN lookup (`Dossier_Overview`) does not hash the entered BSN yet: NEN036 requires it removed (with its button) and an own lookup (module 1.1 on the backlog).
- Not lintable: whether a break-the-glass lookup logs its not-found branch and shows a neutral message (tester probe); whether the UI language and date formats follow the spec (the CLI reads the default language, but the spec's language is not in the model, and `theme/web/login.html` is static HTML outside the model: skill `intent-spec`, tester); whether a clinical grant needs a second approver (NEN037 sees the audited flow, not an approval step).
- Not lintable: session timeout and security headers (Mendix Portal and runtime settings: deployment checklist), and whom a workflow task targets (review).

## Out of scope (the organisation's own ISMS)
The ISMS itself (NEN 7510-1), the ISMS-wide risk analysis and the full Statement of Applicability, physical security, HR, endpoint management, the identity lifecycle in the IdP, and the pentest itself.

## Design sources
- Anthropic, *The path to an AI-native SDLC: where and how to start*: risk tiers, intent → spec, humans approve merges and releases, policies as skills before hooks, evals re-run when rules or models change.
- Anthropic, *Rethinking Claude Code best practices*: short rule files with reasons, hard rules as deny rules, hooks and CI, one fast check script, a `verify` skill, a Stop hook with exit 2, protected enforcement files, `REVIEW.md` with a nit cap, CODEOWNERS and branch protection. Cloud threads do not load hooks or deny rules.
- Wirken (2012), *Information security in Dutch hospitals*, Utrecht University: emergency access logged but rarely reviewed (28.6%), logs only read on suspicion, exceptions to be recorded, leavers and non-payroll accounts, compliance that stops after the audit.
- Van de Walle, Spanjers and De Wit (2006), *Stakeholder perceptions and standards for information security risks*, ISCRAM: no group sees all risks, availability as the dominant risk, untested updates, unclear ownership.
- Van Welie (2024), *Legislation within cybersecurity: preparing for NIS2*, Tilburg University / BDO: setup, existence and operating effectiveness; controls in 5W+H; supplier assurance reports; Cbw reporting deadlines; effort proportional to size.
- External review of the harness (December 2026): assurance levels, source separation, application risk, NEN 7512 dossier, AI supplier fields, incident assessments.
- The NEN 7510 mapping of the one-pager *NEN 7510 en Mendix: wie dekt wat?* (Siemens · Mendix, December 2026).
