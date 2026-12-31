# Demonstrability tools (aantoonbaarheid)

Command-line tools that let the team answer a NEN 7510 auditor. Auditors test four things; each of the first four tools covers one, and `tools/acceptance` produces the test evidence (8.29) they take in:

| Auditor tests | Question | Tool | Output |
|---|---|---|---|
| Design (*opzet*) | How is it arranged, who does what, how often? | `tools/dossier` | `docs/nen7510-ontwikkeldossier.md` |
| Existence (*bestaan*) | Is it in place for this release? | `tools/evidence <version>` | `docs/releases/<version>/` + `evidence.zip` |
| Operating effectiveness (*werking*, 6–12 months) | Did it work every time, across the period? | `tools/audit` | sampling results on screen (`--json` for files) |
| Improvement (*verbetering*) | Does the organisation measure and improve? | `tools/kwartaalrapport` | `docs/rapportages/<quarter>.md` |

There is no separate log store. The system of record is git (history, `Assisted-by:` and `Reviewed-by:` trailers, tags), the PR/review data of the forge, the CI check results and the release evidence. The output documents are in Dutch because the auditors are.

Requirements: `git`, `bash`, Python 3 (standard library only; the wrappers run `python3 -I`). Optional: `gh` (GitHub reviews), the official Mendix CLI `mendix` (role matrix, modules, Mendix version). `mxcli` is never used.

## `tools/dossier`
Writes the development dossier: per in-scope control a 5W+H description (wie, wat, waar, wanneer, waarom, hoe), the evidence location, and Statement of Applicability rows, including "n.v.t., omdat …" where a choice moves a control to a supplier (e.g. `hosting=mendix-cloud` → physical security, back-up, network). Its header says plainly what the harness covers and what stays with the organisation's ISMS.

- Inputs: `.nen7510-choices` (choices and `owner_product`, `owner_dev`, `owner_security`, `owner_privacy`, `owner_management`; `owner` is the fallback for security/dev), `tools/data/controls.json` (derived from the harness's `CONTROL-MAP.md`; change both together), `tools/data/profiles.json`.
- Frequencies come from `profile` = `klein` | `middel` | `ziekenhuis`: log review (noodtoegang and steekproef), access recertification, pentest, restore test, management review, exception review. They are proposals ("voorstel, pas aan"): the organisation sets the binding values in its ISMS.
- Regenerate after every change to the choices (`tools/dossier`, or `--stdout`).

## `tools/evidence <version> [--since <prev-tag>]`
Builds the release evidence pack defined in `docs/CONTRACTS.md` of the harness. Run it in the release step, after tagging (it uses the tag when it exists, else `HEAD`).

```
tools/evidence v1.4.0 --approver @po --target "Mendix Cloud productie" --rollback "Vorige deployment terugzetten"
```

- Writes `docs/releases/<version>/summary.md` and `manifest.json` (commit these) and `evidence.zip` (attach it to the release; a `.gitignore` next to it keeps it out of git).
- The zip holds `checks.json` + `checks.sarif` (runs `checks/check.sh --json --sarif`, or reuses `--checks-json/--checks-sarif` from CI; a failed or missing run is recorded as "niet uitgevoerd"), `changes.json` (commits since the previous tag: authors, `Assisted-by` trailers and AI co-authors, merges, tier, PRs with approvers), `role-matrix.json` + `role-matrix-diff.md` (security level, user roles, entity access per module role, via a read-only `mendix script run` of `lib/inventory.scm`; diffed against the previous release's zip), `sbom.json` (CycloneDX 1.5: `userlib/*.jar`, `widgets/*.mpk` with sha256, modules with Marketplace versions), `components.md`, `exceptions.tsv`, `keuzes.md`, `tests.json` (`--tests` or `tests/results.json`), `release.json` (approver, target, rollback; asked on a terminal when not passed).
- Acceptance tests: `tests.json` from `--tests`, else `docs/releases/_current/tests.json` (written by `tools/acceptance`), else `tests/results.json`. `summary.md` shows passed/failed/skipped, the failed tests and the ZAP counts; failed or not-run tests make the pack incomplete (exit 1). No tests.json = "niet aangeleverd", not incomplete.
- Agent sessions: every `docs/agent-sessions/*.json` (SessionEnd hook) whose `ended` lies after the previous release tag goes into the zip under `agent-sessions/`, with a totals table in `summary.md` (sessions, models, tool calls, files touched, denials, Stop-hook returns).
- Prepared vs commissioned (v0.3.5): a green NEN038 (SSO/MFA) or NEN035 (services with patient data) is shown as `voorbereid`; `in gebruik genomen` needs proof from the target environment: `--commissioned sso-mfa=<IdP policy export>` and/or `--commissioned exchange=<receiver approval>` (the files go into the zip under `commissioning/`).
- `manifest.json` lists the sha256 of every file in the zip and of the zip itself; `summary.md` states the sha256 of the zip and of `manifest.json`. A change to any of them is detectable.
- Exit 0 = complete; 1 = written but incomplete (no approver, target or rollback plan; checks failed or not run); 2 = error.
- Previous role matrix: `docs/releases/<prev>/evidence.zip` if present locally, `--previous-zip`, or `gh release download` on GitHub. Without it the diff says "nulmeting".

## `tools/acceptance [--app <dir>] [--port N] [--admin-port N] [--const Module.Name=value ...] [--keep-running] [--zap] [--out <file>]`
Runs `tests/acceptance/*.spec.js` against the real app (8.26, 8.29) and writes `tests.json` (default `docs/releases/_current/tests.json`): `{generated, app, status, url, runner, results: [{spec, test, status: passed|failed|skipped, duration_ms, error}], zap, summary}`.

1. Copies the app to a temporary folder and applies an overlay to that copy only (`mendix script run`): the users in `tests/acceptance/users.json` become demo users, `tests/acceptance/seed.scm` adds synthetic data through an after-startup microflow. The model in git never changes, so no test code reaches production.
2. Builds a portable package (`mendix app build`) and starts it with `bin/start` on free ports, or `--port`/`--admin-port` (`mendix app run` has no port option); waits for the runtime. `--const Module.Name=value` (repeatable) sets a constant in the throw-away copy and passes `MX_Module_Name` to the runtime (test values only). Deno's cache (`DENO_DIR`, used by the CLI's web-extension build) goes to `.nen7510-cache/deno`, so a sandbox that only allows writes in the project works.
3. Sets each test user's password through the runtime admin API (`update_admin_user`) from the environment variable `users.json` names; unset = random, for that run only.
4. Runs the specs: Node test runner + `playwright` library, or `npx playwright test` for specs that import `@playwright/test`. Installs Playwright from `tests/acceptance/package.json` when missing.
5. `--zap`: OWASP ZAP baseline (`ghcr.io/zaproxy/zaproxy:2.17.0`, unauthenticated spider + passive scan). Alerts become results; high risk = failed. Without docker: `"zap": {"status": "niet uitgevoerd"}` and exit 1, never a silent pass.
6. Stops the app it started (admin `shutdown`, then its process group), unless `--keep-running`.

Exit 0 = all passed; 1 = a test failed or ZAP was asked and did not run; 2 = could not run (tests.json says "niet uitgevoerd" with the reason). Needs the official Mendix CLI with the app's toolchain, a JDK (`JAVA_HOME`, else `/usr/libexec/java_home -v 21+`), Node 20+; docker for `--zap`. Logs of a failed run stay in the temporary folder it prints.

## `tools/probe [--entity Module.Entity ...] [--page /p/url ...] [--admin NAME] [--ids N]`
Standard security probes for the tester agent (skill `verify`), against the app that `tools/acceptance --serve` runs: the built-in administrator with password `1` (NEN032), per test user a legacy `/xas/` XPath read and reads by object id over each entity's id range (strict mode does not stop those; NEN033, NEN 7513), and the login page's `lang` and leftover English texts (NEN040). Entities default to `checks/dossier-entities.txt`; `--page` adds pages whose objects the probe should see. Prints a matrix and writes `tests/verify/probe.json`; the tester judges the numbers against its seed. Node 20+ and Playwright (from `tests/acceptance` or `tests/verify`). Since v0.3.9 it also lists every object the pages sent to the browser, per type (compare the patients with the log), and signs in again when a page ended the session; since v0.4.0 it reports which documentation paths (`/rest-doc/`, `/api-doc/`, `/odata-doc/`, `/ws-doc/`) answer without a login. Every login ends with a real logout. Run it as one Bash call (excluded from the sandbox, like `tools/acceptance`).

## `tools/verify-env up | down | status`
Starts the tester's helper processes (an EPD mock, a fault proxy that delays or drops answers, ...) from one file, `tests/verify/helpers.json`: each helper has a `name` and a `command` with `{port}` (its own free port) and `{port:<other>}`; `consts` maps model constants to values with the same placeholders. `up` picks free ports (never 8080/8081/8091), starts each from the project root, waits until its port answers and writes `.nen7510-cache/helpers.json`; `tools/acceptance --serve` then adds the resolved constants by itself (an explicit `--const` wins). `down` stops only what it started. No fixed temp paths or ports in test scripts: they read the ports from `.nen7510-cache/helpers.json` (balie-app, v0.3.8: scripts pointed at folders and ports of a previous round). Run it as one Bash call.

## `tools/set-admin-password --disposable <app-copy-dir>`
Gives the built-in administrator (ProjectSecurity `adminPassword`; `MxAdmin` with password `1` in a new app) a random 32-character password from `/dev/urandom` in a **disposable copy** only: a build job's checkout before `mendix app build`, or a throw-away test copy (8.5, NEN032). Without `--disposable`, or pointed at the project itself (`CLAUDE_PROJECT_DIR`, `NEN7510_PROJECT`), it exits 2: the model you commit keeps its value (v0.3.5; a value there is readable in git and breaks the clean commit the evidence needs; an empty one is CE0129). The value goes through a temporary script (mode 600) that is deleted right away; it is never printed or written into the repo, prompts or commits. `tools/acceptance` does the same in its own copy (tests.json `copy_overlay`). Each environment sets its own admin password at deploy.

## `tools/audit`
Answers sampling questions over git and `docs/releases/`. Every subcommand has `--help` and `--json`.

| Command | Auditor question |
|---|---|
| `changes --path critical\|<glob> --since --until` | Who changed security-relevant parts, and who reviewed it? Critical = REVIEW.md tier critical (`keuzes.md`, `REVIEW.md`, `AGENTS.md`, `.claude/`, `checks/`, `tools/`, `tests/acceptance/`, CI files, `javasource/`, `javascriptsource/`) plus model changes (`*.mpr`, `mprcontents/`). Flags `TEKORT` when a change has fewer reviewers than its tier needs (critical 2, routine 1). |
| `ai --since` | Which changes were AI-assisted, and were they reviewed? |
| `sessions --since --until` | Which AI agent sessions ran, with which models, how many tool calls, files touched and denials? (`docs/agent-sessions/`) |
| `exceptions [--expired]` | Which findings are accepted, by whom, until when? `--expired` exits 1 when any expired. |
| `releases --since` | Which releases went out, with check status, approver and evidence hash? |
| `steekproef --period <from>..<to> --n 5 [--seed N]` | Draws N random releases and checks each: summary and manifest present, hashes match, checks passed (or excepted), no expired exceptions, approver and rollback plan present. Prints PASS/FAIL per item and the seed, so the auditor can re-run the same sample. Exit 1 on any FAIL. |
| `verify <version> [--zip path]` | Is this evidence unchanged? Recomputes every hash. |

Reviewers come from, in order: GitHub (`gh`, when `vcs_ci=github` and `gh auth status` works), or `Reviewed-by:`/`Approved-by:` trailers in commits and merge commits (the manual record for GitLab, Azure DevOps and Team Server). Without either, the output says "niet beschikbaar, leg handmatig vast".

## `tools/kwartaalrapport [--quarter 2027Q1]`
Writes the quarterly report: releases and findings per release, exceptions (active, expired, expiring next quarter), review coverage, AI share of changes, log and management reviews performed against the profile's expected count, open improvement actions (overdue flagged), and a management review section (NEN 7510-1 9.3) with inputs and outputs to fill in. `--init` creates the two input files below when missing.

Inputs, besides git and `docs/releases/`:

- `docs/logreview/*.csv`: one row per review done, header `date,type,reviewer,outcome`. `type` is one of `noodtoegang`, `steekproef`, `patientverzoek`, `hercertificering`, `hersteltest`, `pentest`, `directiebeoordeling`, `uitzonderingen`. `outcome` starts with `ok`, `afwijking` or `incident`, optionally followed by `: text`. The app's log module (or an Advanced Audit Trail / SIEM export) can write it; a person may add rows by hand.
- `docs/verbeteracties.md`: a Markdown table `| id | datum | bron | actie | eigenaar | deadline | status |`; status `open`, `bezig` or `gesloten`.

## Limits
- Review data is read automatically from GitHub only. On GitLab, Azure DevOps and Team Server, record approvals with `Reviewed-by:` trailers in the merge commit (or add them to the release by hand).
- Model changes are detected per file (`.mpr`, `mprcontents/`); whether a change touched roles or access shows in `role-matrix-diff.md` per release, not per commit.
- The role-matrix diff needs the previous release's `evidence.zip` (local, `--previous-zip`, or a GitHub release asset).
- The SBOM lists module versions only for Marketplace modules (the model stores no version for own modules) and parses jar versions from file names.
- Environment overrides for tests: `NEN7510_PROJECT` (project root), `NEN7510_TODAY` (YYYY-MM-DD), `NEN7510_NO_GH=1`.
