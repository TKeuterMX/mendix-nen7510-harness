# NEN 7510 harness for Mendix + AI

A controlled, verifiable development method for AI-assisted Mendix development in Dutch healthcare. It is aligned with **NEN 7510**, takes **NEN 7513** and **NEN 7512** into account, and is supported by automated development controls and audit evidence. Install it into a Mendix app project and you get:
- **rules the agent follows** (instructions; an agent can still skip them);
- **local guardrails** (deny rules and hooks). They apply in Claude Code only, and a determined user or creative shell command can get around them;
- **automated checks on the Mendix model** (40 NEN rules plus scans). They read the model, not runtime behaviour;
- **CI checks from a pinned harness version.** A pull request cannot weaken them *if* your platform has branch protection with the check required, CODEOWNERS with real people, and nobody bypasses them as admin. You set that up; the harness cannot;
- **development evidence** as input for your audit: choices, reviews, check results and release packs. Whether it is enough is up to your organisation and your auditor. Human approvals stay human.

As much as possible is taken off your hands. Where there is a real choice, you make it explicitly, and the choice itself is recorded as audit evidence.

> **There is no such thing as a NEN 7510-certified app.** NEN 7510 certifies the *organisation* that builds and runs an app, for a scope (NEN: "Een los softwareproduct kan geen NEN 7510-certificaat krijgen"). This harness makes the development part of that organisation's ISMS concrete and checkable. It does not guarantee compliance. The mapping to the standards has not yet been validated by an independent NEN 7510 auditor.

**What the BSN guard does and does not do.** The guard blocks real-looking BSNs in prompts, commands and files. It is one specific safeguard. It does not prove that no patient data reaches the AI: names, diagnoses, letters, screenshots, logs and support tickets carry no BSN. Those are handled first by synthetic test data, by keeping the agent away from production environments, and by a controlled AI processing contract (`model_access`, `beleid/leveranciersregister.md`).

**Status:** a starting point for teams, open for use and feedback (January 2027). In our own tests an agent with the harness left far fewer security defects than the same agent without it, and it took more time and tokens: the separate tester runs the app and probes it as each role. It does not replace review and testing by people, and it keeps improving with what teams report (GitHub issues).
- **Tooling:** only the official, platform-supported Mendix CLI (`mendix`, 0.9.0-beta). Apps on Mendix 11.12 and later.
- **Test status:**
  - 40 model rules (NEN001–NEN045), with one fixture app per defect class: 148 check tests (`tests/run.sh`).
  - 131 tool tests incl. setup (`tests/tools/run.sh`), 75 hook tests (`tests/hooks/run.sh`), a real end-to-end acceptance run (6 example specs), an end-to-end probe test (`tests/acceptance-runner/probe.sh`) and vulnerability/secret-scan tests.
  - All green: `tests/all.sh`.

---

## Contents
1. [Why this exists](#1-why-this-exists)
2. [What you get](#2-what-you-get)
3. [Quick start](#3-quick-start)
4. [The choices you make](#4-the-choices-you-make)
5. [How a team works with it](#5-how-a-team-works-with-it)
6. [The checks (rule reference)](#6-the-checks-rule-reference)
7. [Exceptions and the dossier lock file](#7-exceptions-and-the-dossier-lock-file)
8. [Answering the auditor](#8-answering-the-auditor)
9. [What is enforced where (per AI tool)](#9-what-is-enforced-where-per-ai-tool)
10. [CI: checks a pull request cannot weaken](#10-ci-checks-a-pull-request-cannot-weaken)
11. [Companion module: NEN7513InzageLog](#11-companion-module-nen7513inzagelog)
12. [Optional add-ons](#12-optional-add-ons)
13. [Limitations and known gaps](#13-limitations-and-known-gaps)
14. [Repository layout](#14-repository-layout)
15. [Testing and updating the harness](#15-testing-and-updating-the-harness)
16. [Design sources](#16-design-sources)
17. [FAQ](#17-faq)
18. [License and disclaimer](#18-license-and-disclaimer)

---

## 1. Why this exists
- **Healthcare organisations must be able to *show* that they work according to NEN 7510.** A certificate is not mandatory, but regular independent assessment is. In May 2026 the Dutch inspectorate ([IGJ, 27 May 2026](https://www.igj.nl/documenten/2026/05/27/inspectie-maakt-zich-zorgen-over-informatiebeveiliging-in-de-ggz)) examined a selected group of 87 larger mental-healthcare (GGZ) organisations whose position was unclear. Only **6 of 87** could demonstrate it. That group is not the whole market, so do not read it as a market-wide figure.
- **AI coding agents speed up building, but not secure building.** In Veracode's 2025 study, 45% of AI-generated code samples contained an OWASP Top 10 flaw. Reviewers then face bigger changes, written faster.
- **Mendix removes whole classes of flaws, not all of them.** The platform handles injection and XSS, hosting, encryption and backups. The decisions that matter most in healthcare stay with the team: who may read which patient's record, whether every view is logged, and how emergency access works.
  - *Measured while building this harness:* `mendix app check` reports **0 errors** on a test app full of exactly these security defects. The NEN rules in this harness catch all of them.
- **Auditors ask for evidence over time, not intentions.** They want to see design, existence, operating effectiveness and improvement (*opzet, bestaan, werking, verbetering*). Most teams have to reconstruct that evidence before every audit. This harness produces it as a by-product of working.

## 2. What you get
| Layer | What | Where (in your app project) |
|---|---|---|
| **Instructions** | Short rules for the agent, each with its reason and control number. Ten skills with building patterns: access model on the treatment relationship, NEN 7513 inzage logging, field encryption (backup on the street), break-the-glass, synthetic test data, integrations (NEN 7512), intent → spec, verify, continuity, user lifecycle. A separate `tester` agent that runs the app and tests the builder's work from the spec. | `AGENTS.md`, `CLAUDE.md`, `.claude/skills/`, `.claude/agents/tester.md` |
| **Enforcement** (Claude Code only) | Deny rules and hooks: no secrets, no real BSNs in prompts, commands or files, no dump of the whole environment into the transcript (`env`, `printenv`, `set`), no force-push, no push to main, no merge, no edits to checks, CI, tools, acceptance tests or recorded choices. A Stop hook sends the agent back while checks fail (only NEN013 classification and exceptions may wait for a person in `docs/open-besluiten.md`) and while no current tester report exists. | `.claude/settings.json`, `.claude/hooks/` |
| **Checks** | One command, about 6 seconds on a small app. It runs `mendix app check` with security recommendations, 40 NEN rules on the Mendix model, a BSN scan and a secret scan, and writes text, JSON and SARIF. | `checks/check.sh` |
| **CI and review** | The checks run from the *pinned harness version*, so a PR cannot weaken them once branch protection requires the job (you set that up). A fresh agent reviews first, against risk tiers. CODEOWNERS covers the critical paths, and AI-written commits must carry an `Assisted-by` trailer. | `.github/` (or GitLab / Azure DevOps), `REVIEW.md`, `CODEOWNERS` |
| **Evidence** | Recorded choices and owners. A generated development dossier (5W+H per control, SoA lines). Per-release evidence packs with hashes. Audit queries with repeatable sampling. A quarterly report for management review. | `keuzes.md`, `tools/`, `docs/` |
| **Policy templates** (Dutch) | Development policy incl. AI, supplier register with AI fields, test-data policy, log review, incident procedure (three separate assessments: security incident, data breach, Cbw), RACI, training record | `beleid/` |
| **Evidence templates** (Dutch) | Application risk analysis with release criteria, business authorisation model, NEN 7512 exchange dossier per integration, intent, spec, components, release checklist | `docs/` |

Every part maps to a control, and the map gives each control an assurance level, its source, the evidence and what stays with the organisation: [docs/CONTROL-MAP.md](docs/CONTROL-MAP.md).

The harness has three parts that can be adopted separately (they are still in one repository): the **development harness** (agent rules, skills, model checks), the **NEN7513InzageLog** module, and **development assurance** (evidence, reports, approvals, management review). Teams with other agents or CI can take the parts that fit.

## 3. Quick start

**Prerequisites:** macOS or Linux, `bash`, `git`, `python3`. You also need the official Mendix CLI `mendix` 0.9.0-beta. `gh` is optional, for GitHub review data in the evidence. To build and run the app you also need a JDK and MxBuild; `mendix toolchain` handles those.

```sh
# 1. Install the official Mendix CLI (pinned)
curl -fsSL https://artifacts.rnd.mendix.com/mendix-cli/channels/install.sh | sh -s -- --version 0.9.0-beta

# 2. Get the harness
git clone https://github.com/TKeuterMX/mendix-nen7510-harness.git ~/Mendix/nen7510-harness

# 3. Create an app (or use your existing 11.12+ app)
mendix app create --target-version 11.18 --app-name ZorgApp --output-dir ~/work/zorg-app

# 4. Install the harness into it: you answer every choice, there are no defaults
~/Mendix/nen7510-harness/bin/setup ~/work/zorg-app

# 5. Record the bootstrap baseline (red on a blank app: expected), and generate your development dossier
cd ~/work/zorg-app
mkdir -p docs/bootstrap && checks/check.sh --json docs/bootstrap/baseline.json
tools/dossier
```

**Next steps:**
1. Mark every entity that holds patient data with `[NEN7513]` in its documentation, and list it in `checks/dossier-entities.txt`. Setup already wrote the patient identity entity you named there (`<Entity> identity`); give that entity `[PATIENT-IDENTITY]` too.
2. Commit everything in one pull request with two reviewers.
3. Using Claude Code? Add the user-level settings in [docs/claude-code-user-settings.md](docs/claude-code-user-settings.md). Auto mode rules and the sandbox live in your own settings, not in the repo. The same file has a four-step smoke test that proves the guardrails work. Sandbox note: the sandbox allows writes only in the project and `TMPDIR`; `tools/acceptance` therefore keeps Deno's cache in `.nen7510-cache/deno` (`DENO_DIR`), and the tester starts the app only through it, never with `mendix app run`.

To run setup without prompts (for example in a script), pass every choice with `--set key=value`. Section 4 lists the keys.

## 4. The choices you make
`bin/setup` asks each question and accepts no default, because your auditor will ask about each one. It writes the answers to `keuzes.md` (Dutch, human-readable, including the consequences of your choices) and to `.nen7510-choices` (machine-readable). Changing a choice later is tier *critical*: it needs a pull request approved by a CODEOWNER.

| Key | Question | Options |
|---|---|---|
| `ai_tool` | Which AI tool does the team use? | `claude-code`, `github-copilot`, `cursor`, `maia-only` |
| `model_access` | How does the tool reach the model? | `enterprise-zdr`, `own-gateway`, `azure-openai-eu`, `bedrock-eu`, `vertex-eu`, `maia` |
| `hosting` | Where does the app run? | `mendix-cloud`, `private-cloud`, `on-premises` |
| `vcs_ci` | Where are code and CI? | `github`, `gitlab`, `azure-devops`, `team-server` (no CI: weaker) |
| `log_store` | Where is the NEN 7513 inzage log kept? | `app-entity`, `advanced-audit-trail`, `siem` |
| `idp` | How do staff sign in? | `entra-id`, `other-oidc`, `saml` |
| `sso_by_agent` | Does the AI agent build the SSO link with that IdP? | `yes`, `prepare` (constants without value, `docs/integrations.md` SSO section, steps for a person), `no` (local accounts, reason in `docs/decisions/`) |
| `mfa` | Must sign-in outside local test use multi-factor authentication? | `idp-enforced` (recommended: MFA by IdP conditional access; the app refuses a token without MFA in `amr`/`acr` where sent), `none-with-reason` (with `mfa_reason`, a risk-analysis reference; becomes an exception a person approves, NEN038) |
| `rest_auth_patient_data` | How do published services with patient data authenticate? | `oauth`, `mtls`, `basic-over-tls-with-reason` (weaker; reason in `docs/decisions/`), `none` |
| `anonymous` | May the app be used without signing in? | `no`, `yes` (with a recorded reason) |
| `review` | Who reviews every pull request first? | `claude-code-action`, `copilot-review`, `human-only` |
| `qsm` | Use QSM (paid Mendix add-on)? | `no`, `yes` |
| `profile` | Which care profile fits the organisation? | `klein`, `middel`, `ziekenhuis` |
| `rto` / `rpo` | Maximum downtime / data loss | `1h` `4h` `24h` `72h` / `15m` `1h` `24h` |
| `field_encryption` | Which personal data does the app encrypt per field (backup on the street)? | `bsn+health+contact` (recommended: BSN, date of birth, address and contact details, dossier free text), `bsn+health` (BSN and dossier free text), `none-with-reason` (needs `field_encryption_reason=<risk-analysis reference>`; NEN036 blocks until a person records the exception) |
| `name_search` | How is the patient name stored? | `plain` (readable: partial name search works, a dump shows names), `exact-hash` (encrypted plus a blind index on the normalised surname: exact surname search only, no partial search, no sort on name) |
| `app_language` | In which language does the app work? | `nl_NL` (Dutch: `dd-MM-yyyy`, Dutch system texts; recommended for Dutch healthcare), `en_GB`, `en_US`; NEN040 checks the default language and the static login page |
| `identity_entity` | Which entity is the patient identity entity (name, BSN, date of birth only)? | `Module.Entity`, e.g. `Zorg.Patient`; written as `<Entity> identity` into `checks/dossier-entities.txt`, so the agent never parks this decision. `none` (v0.3.8) with `identity_reason` (why, and which system is the source): the app stores no patient data; then every persistent `[NEN7513]` entity fails NEN013 |
| `feedback_widget` | What does the app do with the blank app's FeedbackModule (feedback with a screenshot to the Mendix Portal)? | `remove` (recommended; NEN042 warns while the module is there), `keep-with-reason` (+ `feedback_reason`) |
| `app_ai` | Does the app itself use AI (GenAI, Agent Commons, chat)? | `none`, `mendix-genai-eu`, `other-with-reason` (+ `app_ai_reason`); skill `ai-in-app` |
| `dossier_content` (optional) | Which entities are dossier content, classified now? | `Module.E1,Module.E2`; each written as a line into `checks/dossier-entities.txt`. Not given: the agent proposes them in `docs/open-besluiten.md` and a person decides later |
| `owner`, `owner_product`, `owner_security`, `owner_privacy`, `owner_dev`, `owner_management` | Who owns what | free text (names or handles) |

**What the choices change:**
- **`ai_tool`** decides whether hooks and deny rules apply. Only Claude Code has them; with other tools CI is the hard control.
- **`vcs_ci`** decides which pipeline is installed.
- **`field_encryption`** and **`name_search`** decide which attributes NEN036 requires to be encrypted (skill `field-encryption`, Marketplace modules Encryption and Community Commons, keys per environment). A full BSN stays searchable through a keyed blind index; a partial BSN does not.
- **`sso_by_agent`**, **`mfa`** and **`log_store`** decide what NEN038 and NEN039 require: sign-in outside local test through the IdP with a local-login gate that defaults to off; `sso_by_agent=no` and `mfa=none-with-reason` become exceptions a person approves; with `log_store=app-entity` the app seals the NEN 7513 log in a hash chain (an external store is the tamper-evident copy otherwise).
- **`hosting`** decides which controls the dossier marks "n.v.t., omdat de leverancier…".
- **`profile`** sets the frequencies below. They are proposals, so set your own in your ISMS. The profile follows from the organisation; the risk of one app follows from `docs/risicoanalyse.md`, which can raise the bar for that app.
- **`idp`** records intent, not proof. The evidence for authentication and accounts is: the deployed IdP and app configuration, the policies actually applied (MFA, conditional access), periodic role review, a joiner/mover/leaver process, how temporary and external staff get and lose access, and how service identities are managed. Mendix (platform, SSO module), your infrastructure team (IdP, policies) and the organisation (HR process, role owners) each own a part; record who owns what in `beleid/raci.md`. Skill `user-lifecycle` covers the app side.

| Activity | klein | middel | ziekenhuis |
|---|---|---|---|
| Review of emergency access (break-the-glass) | weekly | every working day | daily, within 1 working day of each use |
| Sample review of the inzage log | quarterly | monthly | monthly, plus targeted checks on VIP records |
| Access recertification | half-yearly | quarterly for critical roles, half-yearly otherwise | quarterly |
| Pentest | yearly and after a major change | yearly and after a major change | yearly and before every release that changes access, integrations or authentication |
| Restore test | yearly | half-yearly | quarterly |
| Management review | yearly | yearly | half-yearly |
| Exception review | quarterly | monthly | monthly |

## 5. How a team works with it
People own intent, approval, merges and releases. The agent drafts, builds, checks and prepares.

```
 intent.md ──► spec.md ──► build ──► checks/check.sh ──► verify ──► pull request ──► review ──► merge ──► release
  (person      (agent,      (agent,    (Stop hook sends    (walk the    (PR template,   (fresh agent   (person)   (person: tools/evidence,
   accepts)     person       mendix     the agent back     flow per     Assisted-by)    first, then                 approver, rollback plan)
                signs off)   CLI)       until green)       role)                        1–2 people)
```

0. **Bootstrap** (once, from install to the first green check). A blank or existing app cannot be green before the first AI change: the identity entity you named at setup does not exist yet, and the security baseline is not built. So the start is a recorded stage, not an exception:
   - **Record the baseline** right after setup: `checks/check.sh --json docs/bootstrap/baseline.json` (exit 1 is expected), committed with the harness install in the first critical-tier pull request. That file is the evidence of where the app started.
   - **Allowed scope until the first green full check:** only what an accepted `docs/intent.md` and signed-off `docs/spec.md` ask for (domain model, identity entity, roles and access, logging) and closing baseline findings. Not allowed: exceptions to get green, removing `[NEN7513]` tags, changing `checks/`, CI or `keuzes.md`.
   - **Exit:** the first full `checks/check.sh` without errors. From then on step 4 applies to every change. NEN013 decisions and exceptions wait for a person in `docs/open-besluiten.md` and keep blocking merge and release; nothing merges or releases red, bootstrap included.
1. **Intent.** The agent drafts `docs/intent.md` (who, what, why, risk tier). A person accepts it or closes it.
2. **Spec.** The `intent-spec` skill writes `docs/spec.md`. Its sections are mandatory, so security, privacy and logging are decided before the build:
   - access matrix: roles × entities, with the XPath scope;
   - NEN 7513 logging;
   - privacy and DPIA;
   - integrations and their NEN 7512 trust level;
   - acceptance tests, including negative security cases.

   A person signs off. The acceptance tests go into `tests/acceptance/`, which the agent may not edit.
3. **Build.** The agent builds with the official Mendix CLI, following the skills.
4. **Check.** `checks/check.sh` runs. The Stop hook sends the agent back while it fails, at most three times, then hands over to a person; giving up is only allowed with "not verified" in `DONE.md` (one extra try to write it, then the hook stops anyway). Errors are shown before warnings; a model held open by another process (the agent's own CLI session) is checked on a copy, and a lock is never counted as a try. A finding only a person may decide (does this entity hold patient data, NEN013; an exception) goes into `docs/open-besluiten.md` with a proposal; the agent then stops with "wacht op besluit" in `DONE.md`, and CI blocks the merge until a person records the decision.
5. **Verify, by someone else.** The builder does not test its own work (four-eyes, 8.25/8.29). The `verify` skill hands the change to the `tester` agent, which works from the spec with a fresh context: it writes synthetic users and seed data in `tests/verify/`, starts a throw-away copy with `tools/acceptance --serve`, walks every role in a browser (a patient without or with an ended treatment relationship must stay invisible, also through search, direct URLs and APIs; opening a record must write an inzage event), stops the app and writes `docs/verify/report.md` with the model signature it tested. The Stop hook does not let the builder finish a model change without a current report from the tester (passed; or partial or blocked, written up as "not verified"). Without any tester report "not verified" is no way out: the hook sends the builder back up to six times and then writes "NIET GEVERIFIEERD: geen tester-run" into `DONE.md` itself. A tester still running in the background lets the turn end without counting a try, so its hand-back can arrive. The report must be byte for byte the one the tester returned (its sha256 is in the tester's reply or, for a background tester, its hand-back message in the session transcript). This is developer verification by a second agent, not independent acceptance: the protected acceptance tests in `tests/acceptance/` and the human release approval stay separate steps. Run the tester in a disposable environment with synthetic data only.
6. **Pull request.** Small, one intent per branch. AI commits carry `Assisted-by: <tool> <model>`. The PR template asks for the risk tier and the evidence.
7. **Review.** The tier follows from the paths touched, not from the author. A fresh agent reviews first against `REVIEW.md` (at most five nits). Then one person reviews, or two for tier *critical*, one of them a CODEOWNER.
8. **Release.** A person approves and deploys. `tools/evidence <version> --approver … --target … --rollback "…"` writes the release evidence and reports four states: evidence generated, evidence complete for the profile, release criteria met (checks passed, acceptance tests passed on exactly this commit, no expired exceptions, and more per profile in `tools/data/profiles.json`), and independently approved (the approver is not an author of the release). It exits 0 only when the release criteria are met; an incomplete pack is still written for investigation. A green NEN038 (SSO/MFA) or NEN035 (services with patient data) shows up as **voorbereid** (prepared), not as **in gebruik genomen** (commissioned): that needs proof from the target environment, `--commissioned sso-mfa=<IdP policy export>` and `--commissioned exchange=<receiver approval>`, which go into the pack. Follow `docs/releasechecklist.md`.

**Risk tiers** (`REVIEW.md`):

| Tier | Examples | Human review |
|---|---|---|
| exploration | prototypes on a branch that never merges; docs | none |
| routine | pages, layout, texts, non-patient entities | one person |
| critical | roles, access rules, XPath, strict mode, security level, logging, field encryption and keys, break-the-glass, services, custom Java/JavaScript, `keuzes.md`, `.claude/`, `checks/`, CI | two people, one a CODEOWNER |

## 6. The checks (rule reference)
`checks/check.sh [--fast] [--json file] [--sarif file] [app-dir]` exits 0 on pass, 1 on findings and 2 when a part could not run (then the summary says INCOMPLETE, never "0 errors"). It runs:
- `mendix app check` with best-practice and security recommendations. Its errors fail the run; its warnings are reported but do not fail it.
- The NEN rules: read-only Scheme scripts run through `mendix script run`.
- The BSN scan of every git-tracked text file.

Rules look at the app's own modules, plus the `NEN7513InzageLog` module even when it comes from the Marketplace. Dossier entities are the ones whose documentation contains `[NEN7513]`; the patient identity entity (name, BSN, date of birth) also carries `[PATIENT-IDENTITY]`, all other persistent dossier entities hold content that no user role may read.

| Rule | Severity | Detects | Control |
|---|---|---|---|
| NEN001 | error | Persistent entity without access rules (dossier content entities excepted: they get none, NEN033) | 8.3 |
| NEN002 | error | Dossier entity read by a role without any XPath constraint (rules add up, so one open rule shows every row) | 8.3 |
| NEN003 | error | Strict mode off: the client could send any XPath retrieve and bypass the logged data sources | 8.3 |
| NEN004 | error | Security level not Production | 8.3 |
| NEN005 | warning | Anonymous access on | 8.5 |
| NEN006 | error | Demo users enabled | 8.5 |
| NEN007 | error | Published REST or OData service without authentication | 8.26 |
| NEN008 | error | Constant named like a secret with a default value (the value is never printed) | 8.9, 5.17 |
| NEN009 | error | Page or snippet reads a dossier entity directly (database/XPath source) instead of through a logging microflow | 8.15, NEN 7513 |
| NEN010 | error | Data source on a dossier entity that is a nanoflow, does not call the inzage log, or calls it fail-open (a flow that only creates a new non-persistent object, such as an empty input form, is not a read) | 8.15, NEN 7513 |
| NEN011 | warning | Java or JavaScript actions (escape the model's protection; need a recorded reason) | 8.28 |
| NEN012 | error | Microflow callable by a user role retrieves dossier data without entity access (incl. association retrieves); a `[DOSSIER-VIEW]` flow is accepted only when it applies entity access, logs and returns a non-persistent entity | 8.3 |
| NEN013 | error | Dossier-like entity without the tag, or tagged set ≠ `checks/dossier-entities.txt` (also the `[PATIENT-IDENTITY]` set vs its `identity` lines) | 5.12, NEN 7513 |
| NEN014 | error | Anonymous (guest) role can read dossier data | 8.3, 8.5 |
| NEN015 | error | Read rule on a dossier entity whose XPath does not involve `[%CurrentUser%]` (no treatment-relationship scoping) | 8.3 |
| NEN016 | error | Published OData exposes a dossier entity without a read microflow, so the exchange is not logged | 8.15, NEN 7513 |
| NEN017 | error | Published SOAP web service without authentication | 8.26, 8.5 |
| NEN018 | error | Service entry point (REST, SOAP, OData) retrieves dossier data without entity access | 8.3, 8.26 |
| NEN019 | error | Offline profile synchronises dossier data to the device | 8.1, 8.3 |
| NEN020 | error | Excel/CSV export on a grid over dossier data (classic grid and Data grid 2) | 8.12, NEN 7513 |
| NEN021 | error | Test, seed or demo module reachable in production | 8.31, 8.33 |
| NEN022 | error/warning | Consumed service over `http://` or with a literal password; v0.3.8: also a Call REST address (CLI 0.9.0 keeps it in `customLocationTemplate`, which the rule missed), and a warning for a literal address that is not taken from a constant | 8.24, 8.9 |
| NEN024 | warning | Role design that widens access (`manageAllRoles` on a non-admin role, guest sharing a clinical module role); `manageAllRoles` only in an app without a clinical role, else NEN037. Also a non-clinical role (privacy officer, manager) that reads every row (no XPath) of an entity linked to the `[PATIENT-IDENTITY]` entity, such as treatment relations or emergency accesses with their free-text reasons | 5.15, 5.18 |
| NEN026 | error | A user role can create, change or delete inzage-log records | 8.15, NEN 7513 |
| NEN027 | warning | Microflow marked `[BREAK-THE-GLASS]` (emergency access): listed for CODEOWNER review. NEN012/NEN018 accept such a flow only when it logs the access and takes a reason. | 8.3, break-the-glass |
| NEN032 | warning | Admin account `MxAdmin` with a password and no after-startup flow that sets or disables it (the CLI cannot read the password itself; the acceptance example and the tester test the default "1" at runtime; each environment sets its own at deploy; the model in git is never changed, `tools/acceptance` and `tools/set-admin-password --disposable` randomise it in throw-away copies only) | 8.5 |
| NEN031 | error | Password hashing other than BCrypt, or strict page URL check off | 8.5, 8.24 |
| NEN033 | error | Persistent dossier content entity readable by a user role, with or without XPath: the client reads it by id (`mx.data.get`) without an inzage event (found by the proof's data-API test, Dec 2026). Skips non-persistent view entities and the `[PATIENT-IDENTITY]` entity; flags an identity entity with content attributes | 8.3, 8.15, NEN 7513 |
| NEN034 | error | A page outside the NEN7513InzageLog module shows `InzageEvent.Identificator` (full BSN of every logged view; all six December pilot runs built such an overview). Use the module's `Dossier_Overview`/`Logcontrole_Overview`, or show `IdentificatorWeergave` with a filter v0.3.6: also an own log or review overview that shows a BSN-named attribute (not masked/hashed) next to a user attribute (pilot 10: decrypted BSN per viewed patient). | 8.15, 5.34, NEN 7513 |
| NEN035 | error/warning | REST operations and file exports with patient data: no treatment-relation XPath (`[%CurrentUser%]`) in the flow (error), a REST operation without `{parameter}` that returns a patient list (error), an export without `DeleteAfterDownload` (warning) v0.3.6: an export file entity (a `FileDocument` created in a download flow) readable without an owner XPath (error). | 8.3, 8.12, NEN 7512/7513 |
| NEN036 | error/warning | Field encryption (`field_encryption`, `name_search`): a persistent attribute with a BSN (any entity), date of birth, address/contact details or dossier free text (`[NEN7513]` entities) not marked `[ENCRYPTED]`; an `[ENCRYPTED]` attribute that is not a String; an encrypted BSN without an indexed `<Attr>Hash` blind index; an XPath or sort on an encrypted attribute; a callable microflow that decrypts without logging; an encryption-key constant with a default; a plain BSN passed to the NEN 7513 log (identifier or `Zoekvraag`). A type fixed by the interface contract (a DateTime date of birth) may stay when marked `[ENCRYPTED-IN: <Companion>]` with an `[ENCRYPTED]` String companion and a before-commit that clears it. With an encrypted BSN: a log search on `Identificator` that does not hash the entered BSN, and the module's `Dossier_Overview`/`ACT_Dossier_Zoeken` open to a user role (they search and log the typed BSN). `none-with-reason`: one error `field-encryption` for a person, the rest warnings | 8.24, 5.34 |
| NEN037 | error | Account management that escalates to patient data (December 2026 proof: the manager had `Administration.Administrator`, made a clinician account and signed in with it). A user role other than the administrator role that holds `Administration.Administrator`; has `manageAllRoles` while a clinical role exists; may grant a clinical role without a `[ROLE-GRANT]` flow it may call that writes a `[ROLE-AUDIT]` record; or manages roles while clinical itself. Also a `[ROLE-AUDIT]` entity a user role may create, change or delete, or that no user role reads; and a member (association or attribute) that a `[ROLE-GRANT]` flow changes, such as the care-professional–account link of the relink flow, that a user role may write through entity access (the client API would bypass the audit; pilot 9) v0.3.6: a `[ROLE-GRANT]` flow without a decision on `$currentUser` (self-grant guard; pilot 10: the manager could make its own account clinical). | 5.18, 8.2, 8.15 |
| NEN038 | error | Sign-in outside local test (`idp`, `sso_by_agent`, `mfa`): a local-login gate constant (`LokaalInloggenToegestaan`) that defaults to true; with `sso_by_agent=yes/prepare` no SSO configuration (OIDC/SAML module or `SSO_*` constants) or no gate constant; `sso_by_agent=no` (location `sso`) and `mfa=none-with-reason` (location `mfa`) as one error each that a person clears with an exception. MFA itself is enforced at the IdP (evidence, not lintable) | 8.5, 5.17 |
| NEN039 | error | NEN 7513 log not tamper-evident with `log_store=app-entity`: no `[LOG-CHAIN]` seal entity, or one without `Volgnummer`/`VorigeHash`/`Hash` or the association to `InzageEvent`, writable by a user role, without a sealing flow that calls HMAC, or without a `[LOG-CHAIN-VERIFY]` flow. Retention: a flow that deletes events must be `[LOG-RETENTION]`, delete the seals sorted on `Volgnummer`, write an HMAC-sealed `[LOG-CHAIN-CHECKPOINT]` (`Volgnummer`, `Hash`, `Zegel`; read by the verify flow, append-only); the module's own clean-up (`OpschonenAan`) not switched on in the model v0.3.6: a chain without any retention (module clean-up off, no `[LOG-RETENTION]` flow) is a warning. v0.4.0: warning when the end of the chain is not watched (no `[LOG-CHAIN-HEAD]` entity read by the verification; deleting the newest events with their seals went unnoticed in the balie-app). | 8.15, NEN 7513 |
| NEN040 | error | App language (`app_language`, default `nl_NL`): the app's default language differs from the setup choice, or with a Dutch choice `theme/web/login.html` keeps the blank app's English texts (pilot 10: both apps stayed `en_US`: English login, platform texts and `MM/dd/yyyy` on a Dutch spec). Fix: `(set-default-language! "nl_NL")`, which also fills Mendix's built-in Dutch system texts | 5.10 |
| NEN041 | error | A flow a user role may call that gets patient data from an external system (Call REST, REST operation, web service, import) and returns or creates `[NEN7513]` objects without logging (`Log_Inzage`, `Log_Zoekactie`, `Log_Uitwisseling`, up to 3 levels down). Feedback balie-app: live EPD data in a non-persistent entity had no finding | 8.15, NEN 7513 |
| NEN042 | warning/error | FeedbackModule (screenshot feedback to the Mendix Portal) in the app while `feedback_widget=remove` (warning), or a feedback widget on a page or layout of the app (error) | 8.12, 5.14 |
| NEN043 | error | A microflow or nanoflow with patient data that changes another system (Call REST POST/PUT/PATCH/DELETE, a consumed REST operation with such a method, a web service call) without `NEN7513InzageLog.Log_Opdracht` on every path before the call, or without `Log_Uitkomst` after it or in its error handler. A microflow is one transaction: a log written in it is lost when the app stops before the answer (balie-app, v0.3.8). | 8.15, NEN 7513 |
| NEN044 | warning | A popup opened on a new, uncommitted object (Create object button, or a show-page after a create without commit) that keeps the default close action Cancel changes: Escape or the X rolls the object back and the row vanishes from the list behind it. | 8.25 |
| NEN045 | warning | A list view on the default page size of 10, or a Data grid 2 with virtual scrolling and no row count: nothing shows the user that there are more rows. | 8.25 |
| BSN001 | error | A 9-digit number that passes the elfproef, near a patient word, in a tracked file (test BSNs starting with 999 pass) | 5.34, 8.33 |
| SECR001 | error | Secret in a tracked file: private key, cloud or Git token, or a high-entropy password/token assignment (values masked; gitleaks merged when installed) | 5.17, 8.9, 8.12 |
| VULN001 | error | Known vulnerability (CVSS ≥ 7, HIGH/CRITICAL or unrated) in a JAR, widget or module, from OSV, with the fixed version (full mode) | 8.8 |
| VULN002 | warning | Known vulnerability with a lower rating | 8.8 |
| VULN000 / VULN003 | warning / info | OSV not reachable (the scan is never silently skipped) / components that could not be scanned | 8.8 |
| EXC001 / EXC002 | error | Expired / incomplete exception | 8.25 |

The rule numbers have gaps (NEN023, NEN025, NEN028–NEN030) on purpose: those numbers are reserved for rules on the roadmap. Each rule file starts with a header that gives its control and the reason for it.

## 7. Exceptions and the dossier lock file
- **`checks/exceptions.tsv`** is the exceptions register: rule, target, reason, owner, approver and expiry date.
  - Setup creates it empty, with the header and instructions, so "no exceptions" is a recorded state, not a missing file.
  - A matching finding is reported as `excepted`, does not fail the run, and shows up as a suppression in SARIF.
  - An expired row (EXC001) or an incomplete row (EXC002) fails the run, and the finding it covered counts again.
  - Typical use: a privacy-officer role that must read every record for log review (NEN015).
- **`checks/dossier-entities.txt`** lists every dossier entity. It must match the tags exactly, so nobody, human or agent, can switch rules off by quietly removing a `[NEN7513]` tag.
- **Protection:** the agent cannot edit either file (deny rule), and both are CODEOWNER paths. Exceptions appear in the release evidence and the quarterly report.

## 8. Answering the auditor
No new log store is introduced: git history, pull requests and reviews, CI results, the release evidence and the app's inzage log are the system of record. The tools make them readable and queryable.

| The auditor asks | You run | You show |
|---|---|---|
| *How do you meet control X?* (design, *opzet*) | `tools/dossier` | `docs/nen7510-ontwikkeldossier.md`: per control a 5W+H description (wie, wat, waar, wanneer, waarom, hoe), owners, frequencies, the evidence location, and SoA lines incl. "n.v.t., omdat …". It also states what the harness does *not* cover. |
| *Show that it was in place in this release* (existence, *bestaan*) | `tools/evidence <version> --approver … --target … --rollback "…"` | `docs/releases/<version>/summary.md` and `manifest.json` (committed), plus `evidence.zip` (release attachment). The zip holds: check results (JSON, SARIF), changes since the previous release with authors, reviewers, approvals and `Assisted-by` trailers, the role matrix and its diff against the previous release, the SBOM, exceptions, `keuzes.md` and the release record. Everything is hashed. |
| *Show that it worked over the period* (operating effectiveness, *werking*) | `tools/audit changes --path critical --since …`, `tools/audit ai`, `tools/audit exceptions --expired`, `tools/audit releases`, `tools/audit steekproef --period 2027-01-01..2027-06-30 --n 5` | Changes to critical paths with their reviewers. AI changes with their review count. A repeatable random sample (with seed) of releases, checked item by item the way an auditor would. `tools/audit verify <version>` recomputes all hashes and names any file that changed. |
| *Show that the security requirements were tested* | `tools/acceptance [--zap]` | `tests.json` with every acceptance test per role (incl. negative security cases) and the ZAP baseline, included in the release evidence |
| *Which changes did an AI agent make, and who checked them?* | `tools/audit sessions --since …`, `tools/audit ai` | One record per agent session (model, tool use, files touched, denials, Stop-hook returns; never prompt content), linked to the commits and reviews |
| *Show that you improve* (PDCA, *verbetering*) | `tools/kwartaalrapport --quarter 2027Q1` | Trends in findings and exceptions, review coverage, AI share, log reviews and break-the-glass reviews done versus what the profile requires, open improvement actions, and the input for management review (NEN 7510-1 9.3). |

Log reviews done in the app are exported by the companion module as CSV (`date,type,reviewer,outcome`) into `docs/logreview/`, where the quarterly report counts them. This matters because logging alone does not satisfy NEN 7513: someone has to look. Research in Dutch hospitals found emergency access logged in 87.5% of cases but reviewed regularly in only 28.6%.

**Where the release evidence lives:** the summary and the manifest (with the zip's hash) are committed, so they last as long as the repository. The full zip is a release attachment. CI artifacts expire too soon for a three-year certification cycle.

## 9. What is enforced where (per AI tool)
| | Claude Code | GitHub Copilot / Cursor | Maia only | Cloud threads / Projects |
|---|---|---|---|---|
| `AGENTS.md` rules and skills | yes | yes (adapter points to `AGENTS.md`) | no (Studio Pro) | yes |
| Deny rules and hooks (BSN guard, Stop hook) | yes | **no** | no | **no** |
| `checks/check.sh` | locally and in CI | in CI (run locally by hand) | in CI | in CI |
| Pinned CI checks, CODEOWNERS, branch protection | yes | yes | yes | yes |

Only CI and code-owner review apply to every tool and every person. Do not merge without them.

## 10. CI: checks a pull request cannot weaken
This holds only with the platform settings at the end of this section. Without required checks and branch protection, a pull request can still be merged with red or missing checks.

- **Pinned harness.** `.nen7510-harness` records the harness version, its repository and a hash of `checks/`. The CI job does four things:
  1. installs the pinned Mendix CLI and verifies the installer's sha256;
  2. clones the harness at the pinned version;
  3. recomputes the hash of the project's `checks/` and fails on a mismatch;
  4. runs the **harness's own copy** of the checks, with the project's exceptions and dossier list.
- **Hardening.** GitHub Actions are pinned to commit SHAs. AI-looking commits without an `Assisted-by` trailer fail the job.
- **Secret scan of the history:** gitleaks (pinned) scans every commit of the pull request. GitHub organisations need a free `GITLEAKS_LICENSE` secret (gitleaks.io); personal accounts do not. Accept an old, rotated leak only via `.gitleaksignore` (a CODEOWNER path).
- **Acceptance tests in CI:** `bin/setup` installs `.github/workflows/nen7510-acceptance.yml` with `vcs_ci=github` (manual and on release tags): it builds the app with the pinned CLI and MxBuild, runs `tools/acceptance` and keeps `tests.json`. GitLab and Azure DevOps have no bundled acceptance job yet (setup says so): run `tools/acceptance` on the release commit in your own release job and keep `tests.json`.
- **Platform files:**
  - GitHub: `.github/workflows/nen7510-checks.yml` (SARIF to code scanning), and optionally `claude-review.yml`.
  - GitLab: `.gitlab-ci.yml`.
  - Azure DevOps: `azure-pipelines.yml`.
  - Team Server only: a pre-push hook. That is weaker, because it can be skipped; record reviews per release.

**Set this up in your platform** (the harness cannot do it for you):
- [ ] Branch protection on `main`: pull request required, the check job required by name, code-owner review, resolved conversations, up-to-date branch, also for admins.
- [ ] Deploy keys and production secrets only in an environment that the default branch alone can use.
- [ ] `CODEOWNERS` with real handles (setup fills in what you gave it). It covers the model (`*.mpr`, `mprcontents/`), `theme/`, `themesource/`, `widgets/`, `javasource/`, `javascriptsource/`, `vendor/`, `.nen7510-choices`, `keuzes.md`, `checks/` (incl. `dossier-entities.txt` and `exceptions.tsv`), `tests/acceptance/`, CI and tools. Check with a test PR that a model change requests the code owner.

## 11. Companion module: NEN7513InzageLog
A separate Mendix module (Marketplace, in preparation; Mendix 11.12+). Until it is on the Marketplace, the harness ships the package: `bin/setup` puts it in `vendor/modules/NEN7513InzageLog.mpk`, and the `inzage-logging` skill imports it with the official CLI. Tested in a realistic healthcare app: 48 of 48 scenario checks passed, including tamper attempts, SIEM outage, retention and 10,000 events, and it imports with 0 errors in 11.12, 11.16 and 11.18. It logs viewing, searching and exchanging of patient data on the server.

- **Version 1.1** (v0.3.9; breaking: `Log_Zoekactie` and `Log_Uitwisseling` take `Autorisatieprotocol` and `Toelichting`). Source and changes: `NEN7513InzageLog` repository, README "Changes in 1.1".
- **Microflows:** `Log_Inzage`, `Log_Zoekactie`, `Log_Uitwisseling`, `Log_Gebeurtenis`, and for a change in another system `Log_Opdracht` (commits in its own transaction before the call, through the module's one Java action) and `Log_Uitkomst` (uitgevoerd, geweigerd, onbekend).
- **Fields:** the NEN 7513 fields, with masked display of the identifier.
- **Integrity:**
  - Append-only, also against the app's own microflows, through a before-commit guard.
  - Fail-closed: if logging fails, the caller's transaction rolls back.
  - Emergency access without a reason and exchange without a receiver are refused.
- **Review queue:** for the reviewer role, with emergency access first, plus `Steekproef_Maken` for samples. Reviews are append-only, and nobody may review their own access.
- **"Wie zag dit dossier":** an overview for auditors and reviewers. Each lookup is itself logged. Times to the second; both overviews are also snippets (`Logcontrole_Snippet`, `Dossier_Overview_Snippet`) for the app's own layout.
- **CSV export** of reviews for the quarterly report.
- **Storage:** `LogStore` is `AppEntity` (default) or `Forward` (asynchronous POST to your SIEM with retry). With Advanced Audit Trail, the commit is captured as well.
- **Retention:** a scheduled cleanup that deletes only when explicitly switched on, and logs every run. The module's default (1825 days, cleanup off) is a placeholder, not a retention decision: see `beleid/logcontrole.md`.

With field encryption the app passes the BSN's blind index (`BSNHash`, type `BSN-HMAC`) as identifier, never the BSN, because the log sits in the same database backup (NEN036; skill `field-encryption`).

The harness rules NEN009, NEN010, NEN016 and NEN026 expect this module, or your own module with the same shape. The module itself passes all harness checks with 0 errors and 0 warnings.

## 12. Optional add-ons
These are paid Mendix products. The harness works fully without them.
- **Advanced Audit Trail:** unchangeable, searchable storage (Kafka/OpenSearch) for change history and for the inzage events.
- **QSM (Sigrid):** quality and security monitoring, including OWASP Top 10 risks. With `qsm=yes`, `keuzes.md` reminds you to add the QSM report to each release's evidence.

## 13. Limitations and known gaps
These are stated plainly so that nobody has to find them for you:
- **Scope.** The harness covers the development side. The ISMS itself, the risk analysis, the full Statement of Applicability, HR, physical security, endpoint management and the pentest stay with the organisation.
- **Assurance level.** Most controls reach *Configured* or *Implemented*; some are *Verified* by tests. None is *Operationally demonstrated* or *Independently assessed* by the harness alone: that takes your evidence over a period and an auditor. See the levels in [docs/CONTROL-MAP.md](docs/CONTROL-MAP.md).
- **Local enforcement.** Hooks and deny rules apply only in Claude Code, and can be bypassed through creative shell commands. CI and code-owner review are the hard controls.
- **Field encryption.** NEN036 checks markers and name patterns, not whether the before-commit really encrypts; the tester's `tools/acceptance --scan-db` checks the seeded BSNs at runtime, on the built-in HSQLDB of the throw-away run only (not Postgres or production). Names (with `name_search=plain`), structured values and attribute names outside the word lists stay readable in a dump. The NEN7513InzageLog module stores what the app passes as identifier: pass the blind index, and its BSN lookup page then needs the hash (backlog).
- **Patient data without a BSN.** The BSN guard does not catch names, diagnoses, letters or screenshots. Synthetic data, environment separation and the AI processing contract carry that risk.
- **Evidence completeness and provenance.** Since v0.3.0 a release pack reports four separate states (generated, evidence complete, release criteria met, independently approved) and only counts acceptance results run on the released commit with a clean work tree ([docs/CONTRACTS.md](docs/CONTRACTS.md)). On GitHub, `tests.json` gets a signed build-provenance attestation on release tags. Still open: correspondence between the released commit and the package actually deployed (the deploy step is the customer's), and independent retention of the evidence (store `evidence.zip` outside the repository under the organisation's retention policy).
- **Checksums are not provenance.** Hashes show that a pack did not change. They do not show who made it, from which inputs, or that the tested build is the deployed one.
- **NEN 7512.** The integration guidance and `docs/uitwisseldossier.md` support secure exchange; they are not a validated NEN 7512 implementation.
- **Vulnerability scan:** Marketplace modules and widgets without npm metadata are listed but not scanned; a JAR without `pom.properties` is only identified when its name is known. An exception for `lib@version` also covers vulnerabilities published later for that version, so give it a short expiry.
- **Acceptance runner:** ZAP runs unauthenticated (spider and passive scan); the example specs assume Mendix list views and `/login.html`, so adapt them; passwords come from environment variables and must meet the app's password policy.
- **Agent sessions:** the SessionEnd hook records Claude Code sessions only; other tools leave no session record.
- **Not lintable:**
  - session timeout and security headers (Portal/runtime settings: use a deployment checklist);
  - whom a workflow task targets;
  - sudo reads inside Java or OQL (review).
  - whether a break-the-glass lookup logs its not-found branch and answers neutrally (no BSN oracle), and whether the UI language and date formats follow the spec: skills `break-the-glass` and `intent-spec`, tester probes;
  - whether a clinical role grant needs a second approver: NEN037 sees the audited `[ROLE-GRANT]` flow, not an approval step.
- **Rule limits:**
  - Association retrieves are judged conservatively: flagged when either end is a dossier entity.
  - The rules read the model, not runtime behaviour: `verify` and the pentest cover that.
- **Review data.** It is read automatically from GitHub only (via `gh`). On other platforms, record approvals as `Reviewed-by:` trailers.
- **Versions.** The Mendix CLI is beta (0.9.0); `docs/MENDIX-CLI-NOTES.md` records its quirks. The macOS CDN has no MxBuild 11.12, so running the module locally needs an 11.18 copy.
- **Legal.** This is not legal advice, and certification bodies may weigh evidence differently.

## 14. Repository layout
```
bin/setup               install into an app project (asks every choice)
bin/checks-hash         hash of checks/ used by setup and CI
ci/                     GitHub, GitLab, Azure DevOps and Team Server pipelines; pinned-checks.sh
adapters/               Copilot and Cursor instructions (point to AGENTS.md)
template/               what setup installs (dot-claude/ becomes .claude/)
  AGENTS.md CLAUDE.md REVIEW.md
  dot-claude/           settings.json (deny rules, hooks), hooks/, skills/ (10), agents/tester.md
  checks/               check.sh, nen-rules/*.scm, report.py, bsn-scan.py, exceptions.tsv, dossier-entities.txt
  tools/                dossier, evidence, audit, kwartaalrapport, acceptance (--serve/--stop), model-sig (+ data/controls.json, data/profiles.json)
  docs/                 intent, spec, components, integrations, uitwisseldossier, risicoanalyse, autorisatiemodel, open-besluiten, decisions, releasechecklist
  beleid/               Dutch ISMS policy templates
  tests/acceptance/     protected acceptance tests
  tests/verify/         the tester agent's own users, seed and browser walks
docs/                   CONTROL-MAP.md, CONTRACTS.md, MENDIX-CLI-NOTES.md, claude-code-user-settings.md
tests/                  fixture apps with planted defects, rule tests, tool tests, Stop-hook tests (tests/all.sh)
  acceptance-runner/    end-to-end run of tools/acceptance on a small patient app (slow; needs MxBuild); scan-db.sh proves --scan-db sees a plain BSN
```

## 15. Testing and updating the harness
- **`tests/all.sh`** builds two fixture apps with the official CLI, one with a planted defect per rule variant and one clean. It asserts that every rule fires on the first and none on the second, and tests exceptions, JSON and SARIF, the BSN scan (120 check tests), all tools and `bin/setup` (113 tests) and the hooks (56 tests). Use `--no-build` to reuse the fixtures.
- **Upgrading a project:** pull the new harness version, then run `bin/setup <app> --force --dry-run` with the same `--set` values (they are listed in `.nen7510-choices`) to see what would change, and then without `--dry-run`. `--force` updates only **managed** files (checks and rules, tools, hooks, skills, agents, `AGENTS.md`, `CLAUDE.md`, `REVIEW.md`, CI files, adapters, the companion module, `.nen7510-harness`). It never overwrites **project-owned** files (`docs/`, `beleid/`, acceptance specs and data in `tests/acceptance/`, `tests/verify/` data, the allowlists, `keuzes.md`, `.nen7510-choices`, `CODEOWNERS`, the PR template, `checks/dossier-entities.txt`, `checks/exceptions.tsv`): when the harness version differs, it writes `<file>.new` next to it and lists those at the end. Merge each `.new` by hand and delete it. With unchanged choices `keuzes.md` keeps its original record. Commit the changed files and the new `.nen7510-harness` in one critical-tier pull request, and CI then checks against the new version.
- **Adding a rule:**
  1. add `template/checks/nen-rules/NENxxx.scm` with a header (control and why);
  2. plant the defect in `tests/fixture/defects.scm`, keep `clean.scm` clean, and add the assertion in `tests/run.sh`;
  3. add the rule to `docs/CONTROL-MAP.md` and `template/tools/data/controls.json`.

## 16. Design sources

### Standards and laws (editions)
This is the one place that lists which edition the harness cites. Before you make a formal claim, check two more things per row with your auditor or lawyer: which version the law designates for the legal obligation, and which edition your certification body audits against. They can differ from the latest publication. The harness does not claim to know them.

| Standard or law | Edition cited by the harness | Still to verify |
|---|---|---|
| NEN 7510-1 (ISMS) | NEN 7510-1:2024 | designated version for the legal obligation; certification edition; transition dates |
| NEN 7510-2 (controls) | NEN 7510-2:2024 (numbering as ISO/IEC 27002:2022); amendment A1:2026 as cited by NEN, to verify | designated version; certification edition; amendment A1 status and content |
| NEN 7513 (access logging) | NEN 7513:2024 | designated version; certification edition |
| NEN 7512 (trust in exchange) | no edition cited | latest edition; designated version; certification edition |
| AVG / GDPR | Regulation (EU) 2016/679 | — |
| Wabvpz, Besluit elektronische gegevensverwerking door zorgaanbieders | current text, not checked article by article | which NEN editions the Besluit designates |
| WGBO, Wegiz | not used for specific claims | applicability per app |
| Cyberbeveiligingswet (NIS2) | NIS2 Directive (EU) 2022/2555, art. 23 deadlines | commencement date, whether the organisation is in scope, significant-incident thresholds, reporting route |
| EU AI Act | Regulation (EU) 2024/1689, art. 4 (AI literacy) cited in the training template | applicability depends on the AI system and the organisation's role |
| MDR | not covered | whether the app qualifies as medical device software |

- **NEN standards:** NEN 7510-1 and NEN 7510-2 (ISO/IEC 27001/27002:2022 plus healthcare additions), NEN 7513 (logging, based on ISO 27789), NEN 7512. Editions: see the table above.
- **Anthropic: *The path to an AI-native SDLC: where and how to start*:**
  - risk tiers;
  - intent → spec;
  - people approve merges and releases;
  - "write a policy as a skill before you enforce it; use a hook for each rule that has no exceptions";
  - re-run evals when a rule, skill or model changes.
- **Anthropic: *Rethinking Claude Code best practices*:**
  - short rule files with reasons;
  - hard rules as deny rules, hooks and CI;
  - one fast check script, a `verify` skill, and a Stop hook that returns with exit 2;
  - protected enforcement files;
  - `REVIEW.md` with a nit cap, CODEOWNERS and branch protection;
  - cloud threads do not load hooks.
- **Wirken (2012), *Information security in Dutch hospitals*, Utrecht University:**
  - emergency access logged but rarely reviewed;
  - logs read only on suspicion;
  - record exceptions;
  - leavers and non-payroll accounts;
  - effort that stops after the audit.
- **Van de Walle, Spanjers & De Wit (2006), *Stakeholder perceptions and standards for information security risks*, ISCRAM:**
  - no group sees all risks;
  - availability as the dominant risk;
  - untested updates;
  - unclear ownership.
- **Van Welie (2024), *Legislation within cybersecurity: preparing for NIS2*, Tilburg University / BDO:**
  - setup, existence and operating effectiveness;
  - controls in 5W+H;
  - supplier assurance reports;
  - Cbw reporting deadlines;
  - effort proportional to size.
- **IGJ (27 May 2026):** *Inspectie maakt zich zorgen over informatiebeveiliging in de ggz* (6 of 87 in a selected group of larger GGZ organisations).
- **Veracode (2025):** *GenAI Code Security Report*.

## 17. FAQ
**Is my app NEN 7510-certified once I use this?**
No. No app can be. Your organisation can be certified, or independently assessed, for a scope that includes building and running the app. This harness supplies the development part of that evidence.

**Does it replace a pentest or our ISMS?**
No. It covers secure development, and states what remains yours.

**We build in Studio Pro, partly without AI. Does it still help?**
Yes. The checks, CI, exceptions register, evidence and tools work on any 11.12+ app, whoever or whatever changed the model. Only the agent rules and hooks are AI-specific.

**Can the agent switch a rule off?**
Not quietly, provided your platform is set up as in section 10. Checks, tools, CI, exceptions and the dossier list are protected in three places: by deny rules locally (Claude Code only), by CODEOWNERS on the paths, and by the pinned hash in CI.

**Does the BSN guard keep patient data out of the AI?**
Only data with a BSN. See the note at the top: synthetic data, no agent access to production and a controlled AI contract do the rest.

**Why only the official Mendix CLI?**
It is platform-supported, writes the model with Mendix's own engine, and runs the same check as Studio Pro. One engine means the checks see what Studio Pro and MxBuild see.

**What does it cost to run?**
Nothing beyond your own tools. The checks take seconds. The add-ons are optional.

## 18. License and disclaimer
MIT, see [LICENSE](LICENSE). This harness is a tool for your own risk analysis, Statement of Applicability and audit preparation. It is not legal advice, and it does not guarantee certification.
