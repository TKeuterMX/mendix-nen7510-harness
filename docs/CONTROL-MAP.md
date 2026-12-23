# Control map: NEN 7510 controls and the harness

Every part of the harness exists for a control. This table is the source of truth. It says honestly how hard each guarantee is: a part without a control does not belong here, and a control without a part is listed under *Gaps*.

Numbering follows ISO/IEC 27002:2022, the basis of NEN 7510-2:2024+A1:2026.

## Enforcement levels
| Level | Meaning |
|---|---|
| **instruction** | A rule in `AGENTS.md` or a skill. The agent follows it, but it can skip it. |
| **hook** | A Claude Code deny rule or hook. It blocks locally, in Claude Code only. It does not apply in Copilot, Cursor or cloud threads. |
| **check** | A rule in `checks/check.sh` (NEN0xx, BSN001, EXC00x). It fails locally through the Stop hook and in CI. |
| **CI** | It blocks the merge, for every tool and person: pinned harness checks, branch protection and CODEOWNERS. |
| **evidence** | Generated for the auditor by `tools/` (dossier, release evidence, audit queries, quarterly report). |

## Development controls
| Control | What the auditor asks | Harness part | Enforced by |
|---|---|---|---|
| 5.8 Security in project management | Security requirements per change | `intent.md` → `spec.md` with security, privacy and NEN 7513 sections (skill `intent-spec`) | instruction, review |
| 5.9 Inventory | Which apps, modules, components | SBOM and module list in the release evidence; `docs/components.md` | evidence |
| 5.14 Information transfer, NEN 7512 | Secure exchange, trust level per connection | Skill `integrations`, `docs/integrations.md`; NEN007, NEN017 (no auth), NEN022 (http:// or literal password) | check, instruction |
| 5.15 / 8.3 Access control | Access enforced in the model, on the treatment relationship | NEN001 (no rules), NEN002 (read without XPath), NEN015 (dossier XPath without `[%CurrentUser%]`), NEN003 (strict mode), NEN004 (security level), NEN012 (callable microflow or association retrieve without entity access), NEN018 (service entry points without entity access), NEN014 (anonymous reads dossier) | check, CI |
| 5.16–5.18 Identity, authentication, access rights | Accounts follow the person; periodic recertification | Skill `user-lifecycle`; NEN006 (demo users), NEN024 (over-privileged roles); recertification frequency per profile | check, instruction, evidence |
| 5.19–5.23 Suppliers, cloud | Assessed suppliers with assurance reports | `keuzes.md` (AI tool, model access, hosting), `beleid/leveranciersregister.md` | evidence |
| 5.24–5.28 Incidents | Signals, registration, reporting deadlines | `beleid/incidentprocedure.md` (Cbw 24h/72h/1 month, GDPR 72h) | evidence |
| 5.29 / 5.30 Continuity | Care goes on when the app is down | Skill `continuity`, RTO/RPO in `keuzes.md`, restore test per profile, rollback plan per release | instruction, evidence |
| 5.34 / 8.12 Privacy, data leakage | No patient data or secrets where they do not belong | BSN guard on prompts, Bash and file tools (hook); BSN001 and SECR001 scans of the repo, gitleaks over the history in CI (check, CI); NEN019 (offline sync of dossier data), NEN020 (exports of dossier grids) | hook, check |
| 6.3 Training | Developers trained in secure Mendix + AI | `beleid/training.md` | evidence |
| 8.2 / 8.31 Privileged access, separation | Least privilege, also for agents; no production access | Deny rules (secrets, force-push, push to main, merge, edits to checks, CI, tools and evidence); branch protection; no production credentials in the agent environment | hook, CI, instruction |
| 8.4 Access to source code | Who may change the model and the rules | CODEOWNERS on critical paths, protected `checks/`, `tools/`, CI and `.nen7510-harness` | CI |
| 8.5 Secure authentication | SSO/MFA, no anonymous access to patient data | NEN005 (anonymous on), NEN014, NEN031 (weak password hashing, strict page URL check off); IdP choice | check |
| 8.8 Technical vulnerabilities | Platform and components up to date | VULN001/VULN002: JARs, widgets and modules against OSV (full checks and CI); SBOM in every release | check, CI, evidence |
| 8.9 Configuration | Safe settings per environment | NEN008 (secret in a constant's default value), NEN021 (test or seed module reachable in production) | check |
| 8.15 Logging (+ NEN 7513) | Who viewed, searched or exchanged which patient's data | Module `NEN7513InzageLog`; NEN009 (page reads dossier data without a microflow), NEN010 (data source without logging, nanoflow, or fail-open logging), NEN016 (OData exposes dossier data without a read microflow), NEN026 (writable log) | check, CI |
| 8.16 Monitoring, log review | The log is actually reviewed | Review queue in the module, `beleid/logcontrole.md`, review frequency per profile, review coverage in the quarterly report | evidence |
| 8.25 Secure development life cycle | A written SDLC that covers AI | `beleid/ontwikkelbeleid.md`, this harness, `keuzes.md`, the ontwikkeldossier | evidence |
| 8.26 Application security requirements | Requirements per app, tested | `spec.md` security section; acceptance tests protected from agent edits and run by `tools/acceptance` (CI workflow on release tags) | instruction, hook, CI, evidence |
| 8.27 Secure architecture | Principles | Skill `access-model-zorg`, `docs/decisions/` | instruction |
| 8.28 Secure coding | Review, scans, component policy | `mendix app check` with security recommendations plus all NEN rules; NEN011 (Java/JavaScript); fresh-agent review against `REVIEW.md`; components in `docs/components.md` and the SBOM | check, CI, evidence |
| 8.29 Security testing | Tested before release | Skill `verify`; `tools/acceptance` with negative security tests per role and a ZAP baseline; releasechecklist; pentest frequency per profile | instruction, CI, evidence |
| 8.30 Outsourced development | Partner works to the same standard | The harness itself, `keuzes.md` with the partner as owner, contract clause in `beleid/ontwikkelbeleid.md` | evidence |
| 8.32 Change management | Every release traceable to an approved change, also for AI changes | Agent-session records (SessionEnd hook, `tools/audit sessions`); small PRs, `Assisted-by` trailer (CI check on AI-looking commits), PR template, release evidence with reviewers, approvals and role-matrix diff, `tools/audit steekproef` | CI, evidence |
| 8.33 Test information | No production data in test | Skill `test-data`, BSN guard, BSN001 | hook, check, instruction |
| Treatment relationship | Access only with a relationship | Skill `access-model-zorg`; NEN015, NEN002 | check |
| Break-the-glass | Emergency access with reason, time limit, log and review | Skill `break-the-glass`; logging and review queue in the module. No lint rule checks the flow itself. | instruction, evidence |
| Exceptions | Deviations are recorded, approved and expire | `checks/exceptions.tsv` (EXC001 expired, EXC002 incomplete), listed in the release evidence and the quarterly report; `checks/dossier-entities.txt` (NEN013) so tags cannot be dropped silently | check, CI, evidence |

## Demonstrating compliance (opzet, bestaan, werking, verbetering)
| Auditor question | Answer |
|---|---|
| How do you meet control X? (design) | `tools/dossier` → `docs/nen7510-ontwikkeldossier.md`: 5W+H per control, owners, frequencies, SoA lines incl. "n.v.t., omdat …" |
| Show that it was in place in this release (existence) | `tools/evidence <version>` → `docs/releases/<version>/` plus `evidence.zip` with hashes |
| Show that it worked over the period (operating effectiveness) | `tools/audit changes / ai / exceptions / releases`, and `tools/audit steekproef --period … --n 5` (repeatable sample with seed); `tools/audit verify` detects tampering |
| Show that you improve (PDCA) | `tools/kwartaalrapport` → trends, review coverage, log reviews versus profile, improvement actions, management review input (NEN 7510-1 9.2/9.3) |

## Gaps (known, on the roadmap)
- Vulnerability scan coverage: Marketplace modules and widgets without npm metadata are listed but not scanned (8.8).
- ZAP runs unauthenticated; an authenticated DAST scan per role is not built.
- Agent-session records exist for Claude Code only.
- Not lintable: session timeout and security headers (Mendix Portal and runtime settings: deployment checklist), and whom a workflow task targets (review).

## Out of scope (the organisation's own ISMS)
The ISMS itself (NEN 7510-1), the risk analysis and the full Statement of Applicability, physical security, HR, endpoint management, and the pentest itself.

## Design sources
- Anthropic, *The path to an AI-native SDLC: where and how to start*: risk tiers, intent → spec, humans approve merges and releases, policies as skills before hooks, evals re-run when rules or models change.
- Anthropic, *Rethinking Claude Code best practices*: short rule files with reasons, hard rules as deny rules, hooks and CI, one fast check script, a `verify` skill, a Stop hook with exit 2, protected enforcement files, `REVIEW.md` with a nit cap, CODEOWNERS and branch protection. Cloud threads do not load hooks or deny rules.
- Wirken (2012), *Information security in Dutch hospitals*, Utrecht University: emergency access logged but rarely reviewed (28.6%), logs only read on suspicion, exceptions to be recorded, leavers and non-payroll accounts, compliance that stops after the audit.
- Van de Walle, Spanjers and De Wit (2006), *Stakeholder perceptions and standards for information security risks*, ISCRAM: no group sees all risks, availability as the dominant risk, untested updates, unclear ownership.
- Van Welie (2024), *Legislation within cybersecurity: preparing for NIS2*, Tilburg University / BDO: setup, existence and operating effectiveness; controls in 5W+H; supplier assurance reports; Cbw reporting deadlines; effort proportional to size.
- The NEN 7510 mapping of the one-pager *NEN 7510 en Mendix: wie dekt wat?* (Siemens · Mendix, December 2026).
