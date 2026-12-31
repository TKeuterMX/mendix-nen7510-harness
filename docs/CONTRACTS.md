# Internal contracts between harness parts

The files and formats that the parts of the harness hand to each other. Change them only together with every consumer.

## Installed project layout (after `bin/setup`)
| Path | Owner | Protected (deny + CODEOWNERS) |
|---|---|---|
| `keuzes.md`, `.nen7510-choices` | setup (people change via PR) | yes |
| `checks/` (check.sh, nen-rules/, bsn-scan.py, secret-scan.py, vuln-scan.py, report.py) | harness | yes |
| `checks/bsn-allowlist.txt`, `checks/secret-allowlist.txt` | people, via PR (excluded from the checks hash) | yes |
| `checks/exceptions.tsv` | people, via PR | yes |
| `checks/dossier-entities.txt` | setup writes the identity line; then people, via PR | yes |
| `tools/` (audit, evidence, dossier, quarterly report) | harness | yes |
| `docs/releases/<version>/` | `tools/evidence` | written by CI/release step only |
| `.nen7510-harness` | setup | yes |
| `docs/bootstrap/baseline.json` | people: `check.sh --json` right after setup, committed with the install (bootstrap stage, README section 5 step 0) | via PR |
| `<file>.new` | `setup --force`: the newer harness version of a project-owned file; a person merges it and deletes the `.new` | n/a |

**Managed vs project-owned (v0.3.5).** Managed (`setup --force` updates them): `checks/` scripts and `nen-rules/`, `tools/`, `.claude/hooks/`, `.claude/agents/`, `.claude/skills/`, `.claude/settings.json`, `AGENTS.md`, `CLAUDE.md`, `REVIEW.md`, CI files and adapters, `tests/acceptance/lib/`, `tests/acceptance/README.md`, `tests/verify/README.md`, `vendor/modules/NEN7513InzageLog.mpk`, `.nen7510-harness`. Project-owned (never overwritten; a differing harness version goes to `<file>.new`): `docs/`, `beleid/`, `tests/acceptance/` specs, `users.json`, `seed.scm`, `app.json`, `package.json`, `tests/verify/` data, the allowlists, `checks/exceptions.tsv`, `checks/dossier-entities.txt`, `keuzes.md`, `.nen7510-choices`, `CODEOWNERS`, `.github/pull_request_template.md`. `setup --force --dry-run` prints the plan and writes nothing. Setup never copies `__pycache__`, `*.pyc` or `.DS_Store`.

## `.nen7510-choices`
Shell-style `key=value` lines, one per choice; the value is literal to the end of the line (spaces kept, no quotes, never sourced: `owner_product=P. de Wit`): `ai_tool, model_access, hosting, vcs_ci, log_store, idp, sso_by_agent, mfa, rest_auth_patient_data, anonymous, review, qsm, profile, rto, rpo, field_encryption, name_search, app_language, feedback_widget, app_ai, identity_entity, dossier_content` (optional, comma-separated) `, field_encryption_reason` (only with `field_encryption=none-with-reason`) `, mfa_reason` (only with `mfa=none-with-reason`) `, owner_*`. `check.sh` reads `field_encryption` and `name_search` (`nen-field-encryption` / `nen-name-search`, NEN036), `sso_by_agent` and `mfa` (`nen-sso-by-agent` / `nen-mfa`, NEN038) `log_store` (`nen-log-store`, NEN039) and `app_language` (`nen-app-language`, NEN040); a missing file or unknown value means the strictest (`bsn+health+contact`, `plain`, `yes`, `idp-enforced`, `app-entity`) and `nl_NL`. `keuzes.md` is the human-readable form of the same choices.

## `.nen7510-harness`
```
version=<git tag or commit of the harness>
repo=<harness git URL>
checks_sha256=<sha256 over the sorted file list + contents of checks/ excluding exceptions.tsv, dossier-entities.txt, bsn-allowlist.txt and secret-allowlist.txt>
```
CI fetches the harness at `version`, recomputes the hash of the project's `checks/`, fails on a mismatch, and runs the harness's own copy of the checks.

`incomplete` lists parts that could not run; then the exit code is 2 and the text summary says INCOMPLETE, never "0 errors". `timing_s.vuln` only in full mode (the OSV scan is skipped with `--fast`).

## `checks/exceptions.tsv`
Tab-separated, header line, `#` comments allowed. `bin/setup` creates it with the header and two comment lines and no rows (an empty register is a recorded state; v0.3.5):
```
rule	target	reason	owner	approved_by	expires
NEN015	Zorg.Patient	Privacy officer reads all records for log review (role Zorg.PrivacyOfficer)	@privacy	@ciso	2027-06-30
```
- `target` matches the finding's `target` exactly; `*` matches any target of that rule.
- A matching finding is reported with `excepted: true` and does not fail the run.
- An expired exception (expires < today) yields an `EXC001` error. A row with an empty field yields an `EXC002` error.

## `checks/dossier-entities.txt`
One qualified entity name per line (`Zorg.Patient`). Must equal the set of **persistent** entities whose documentation contains `[NEN7513]` (check.sh prints them as `#dossier|...`; a non-persistent `[NEN7513]` entity, such as a `[DOSSIER-VIEW]` copy or an input form, inherits the classification of the data it carries, is never listed and needs no decision; the dossier rules still apply to it):
an entity tagged but not listed, or listed but not tagged, is an `NEN013` error. So removing a tag cannot silently switch rules off.
A line may carry a second word `identity` (`Zorg.Patient identity`): that entity is the patient identity entity. The line `none identity` (setup `identity_entity=none` with `identity_reason`, v0.3.8) says the app stores no patient data: then every persistent `[NEN7513]` entity and every `[PATIENT-IDENTITY]` mark is an `NEN013` error, and no other line counts. `bin/setup` asks for it (`identity_entity`, required) and writes that line when it creates the file (it appends it when the file has no identity line, and never replaces another one); the person answering setup makes that decision. Content entities: setup writes one line per entity of the optional choice `dossier_content` (the person answering setup decides); otherwise a person adds them later via `docs/open-besluiten.md`. The set of such lines must equal the entities whose documentation contains `[PATIENT-IDENTITY]` (check.sh prints them as `#identity|...`); each difference is an `NEN013` error. NEN033 skips identity entities (they may be read under a treatment-relation XPath) and reports every other persistent dossier entity that a user role can read, so only a person can exempt one.

Model markers in documentation: `[ENCRYPTED]` on an attribute (encrypted String, NEN036; a searchable one has a companion String `<Attr>Hash`, the HMAC blind index), `[ENCRYPTED-IN: <Companion>]` on an attribute whose type the interface contract fixes (for example a DateTime date of birth): `<Companion>` is an `[ENCRYPTED]` String on the same entity and a before-commit event handler sets the typed attribute to `empty` (NEN036), `[NEN7513]` (dossier entity), `[PATIENT-IDENTITY]` (identity entity, see above), `[BREAK-THE-GLASS]` (emergency-access microflow, NEN012/NEN027), `[DOSSIER-VIEW]` (data-source microflow that applies entity access, logs the inzage and returns a non-persistent entity; NEN012/NEN018 accept the sub-microflows it calls), `[ROLE-GRANT]` (the microflow that grants or changes roles, and the one that links or relinks a person to an account; it creates a `[ROLE-AUDIT]` record; no user role may write a member it changes through entity access (NEN037); NEN037 accepts a clinical role in a manager's `manageableRoles` only when a `[ROLE-GRANT]` flow the manager may call writes one), `[LOG-CHAIN]` (persistent append-only seal entity of the NEN 7513 hash chain: `Volgnummer` Integer/Long, `VorigeHash` and `Hash` String, association to `NEN7513InzageLog.InzageEvent`; NEN039), `[LOG-CHAIN-VERIFY]` (the microflow that recomputes the chain and reports the first broken link or gap; NEN039), `[LOG-RETENTION]` (the microflow that applies the log retention: deletes events with their seals from the head in `Volgnummer` order and writes a checkpoint; NEN039), `[LOG-CHAIN-CHECKPOINT]` (persistent append-only entity: `Volgnummer` and `Hash` of the last deleted seal, `Zegel` String = HMAC over the checkpoint; the `[LOG-CHAIN-VERIFY]` flow starts there; NEN039), `[LOG-CHAIN-HEAD]` (v0.4.0, persistent append-only signed last state of the chain: `Volgnummer`, `Hash`, `Zegel` = HMAC; written by the sealing flow, read by the `[LOG-CHAIN-VERIFY]` flow, which reports a chain shorter than the head; NEN039 warning), `[ROLE-AUDIT]` (persistent append-only role-change audit: no user role creates, writes or deletes it, at least one user role, the privacy officer, reads it; NEN037).

## `check.sh --json <file>`
```json
{
  "harness_version": "...", "app": "path", "generated": "ISO-8601", "mode": "fast|full",
  "summary": {"errors": 0, "warnings": 0, "excepted": 0},
  "findings": [
    {"rule": "NEN002", "severity": "error|warning|info", "target": "Zorg.Afspraak",
     "message": "...", "control": "8.3", "source": "nen|appcheck|bsn|secrets|vuln|exceptions", "excepted": false}
  ],
  "exceptions": [{"rule": "...", "target": "...", "reason": "...", "owner": "...", "approved_by": "...", "expires": "YYYY-MM-DD", "used": true}],
  "timing_s": {"appcheck": 0, "nen": 0, "bsn": 0, "secrets": 0, "vuln": 0},
  "incomplete": [{"source": "nen", "reason": "..."}]
}
```

## Release evidence (`tools/evidence <version>`)
Writes `docs/releases/<version>/`:
- `summary.md`: human-readable summary (Dutch) of everything below, plus the sha256 of `evidence.zip`.
- `manifest.json`: the list of files in the pack with their sha256.

And builds `evidence.zip` (to attach to the release, not committed), holding `checks.json`, `checks.sarif`, `role-matrix.json`, `role-matrix-diff.md`, `changes.json` (commits and PRs since the previous release, with authors, reviewers, approvals and `Assisted-by` trailers), `sbom.json`, `components.md`, `exceptions.tsv`, `keuzes.md`, `tests.json` (if any), `release.json` (approver, deploy target, rollback plan), `inventory.json` (the model inventory behind the role matrix and SBOM).

`manifest.json` carries `status`, four separate states (a pack can be generated without being release-eligible):
```json
"status": {"generated": true, "evidence_complete": false, "release_criteria_met": false,
           "independently_approved": true | false | "onbekend", "approval_detail": "text", "profile": "middel",
           "criteria": [{"criterion": "Acceptatietests uitgevoerd en geslaagd", "met": false, "detail": "niet aangeleverd"}]}
```
- `evidence_complete`: every input the profile requires is present and was executed (checks ran, acceptance tests ran, ZAP ran when the profile requires it, model inventory available, approver, target and rollback recorded).
- `release_criteria_met`: checks passed; acceptance tests from `tools/acceptance` (`tool` field, non-empty `results`) passed **on the released commit with a clean work tree** (`tests.json` `commit` = release commit, `dirty` false: no tracked changes and no untracked model files); ZAP without high alerts where required; role matrix and inventory read from the released commit (`inventory.json` `commit`, `dirty`); no expired or incomplete exception; target and rollback recorded. Missing, stale, skipped or inconclusive mandatory evidence counts as not met.
- `independently_approved`: an approver is recorded, is not an author of a change in the release (compared on normalised name and e-mail), and every PR has its required reviewers. `onbekend` when the approver looks like an author (shared name part), when reviews cannot be checked (no GitHub data or trailers), or when model changes have no PR or review data. The approver is free text: the organisation remains responsible for its authenticity. `tools/evidence` does not verify the GitHub attestation; an auditor does (`gh attestation verify`).
- `commissioning` (v0.3.5): per external control (`sso-mfa`: NEN038; `exchange`: NEN035) one of `niet van toepassing` (setup choices: `sso_by_agent=no` or `mfa=none-with-reason`; `rest_auth_patient_data=none`), `niet voorbereid` (an open error of that rule, or checks did not run), `voorbereid` (the rule is green) or `in gebruik genomen` (green **and** a proof file from the target environment given with `--commissioned sso-mfa=<IdP policy export>` / `--commissioned exchange=<receiver approval>`, stored in `evidence.zip` as `commissioning/<key>-<file>`). Shown in `summary.md`; not a release criterion of its own: `docs/releasechecklist.md` asks for "in gebruik genomen" before production.
- Criteria per profile: `tools/data/profiles.json` `release_criteria` (proposal; the organisation decides). `complete` (older field) = `evidence_complete` and `release_criteria_met`.
Exit code: 0 only when the release criteria are met; 1 otherwise, with the unmet criteria on stderr. The pack is written either way, for investigation.

## `tests.json` (acceptance and DAST, `tools/acceptance`)
Written to `docs/releases/_current/tests.json` (gitignored; CI artifact) or `--out`. `tools/evidence` copies it into `evidence.zip` and summarises it.
```json
{"generated": "ISO-8601", "app": "path", "tool": "tools/acceptance", "commit": "git HEAD at test time", "dirty": false, "model_sig": "tools/model-sig", "results": [{"spec": "file", "test": "name", "status": "passed|failed|skipped", "duration_ms": 0, "error": ""}],
 "summary": {"passed": 0, "failed": 0, "skipped": 0}, "zap": {"ran": true, "high": 0, "medium": 0, "low": 0},
 "copy_overlay": {"admin_password": "random, throw-away copy only", "constants": ["Module.Name"]}}
```
`copy_overlay` (v0.3.5) records what the overlay changed in the throw-away copy: the built-in administrator always gets a random password there (never shown; the model in git keeps its value), plus the `--const` names (never their values).

On release tags, `ci/github/nen7510-acceptance.yml` also signs `tests.json` with GitHub build provenance (`gh attestation verify tests.json --repo <owner>/<repo>`): which workflow, at which commit, produced it.

## Open decisions (`docs/open-besluiten.md`)
One table row per finding only a person may decide: `| rule | location | proposal | reason | requested | decision |`. Only NEN013 (classification), EXC001/EXC002 (exceptions) NEN036 at location `field-encryption` (setup chose `field_encryption=none-with-reason`) and NEN038 at locations `mfa` (setup chose `mfa=none-with-reason`) and `sso` (setup chose `sso_by_agent=no`) qualify; `bin/setup` writes those rows. NEN036 and NEN038 at any other location never do. The Stop hook (`.claude/hooks/stop-lib.py pending`) lets the agent stop when at least one error was parsed, every remaining error is one of those with a row whose rule and location cells match exactly (rows under the `Regel | Locatie` header), and `DONE.md` says "wacht op besluit". All other errors keep sending the agent back. CI keeps blocking until a person records the decision in `checks/dossier-entities.txt` or `checks/exceptions.tsv` and removes the row.

## Tester report (`docs/verify/report.md`, tester agent)
First two lines, then a table `requirement | role | check | result | evidence` (result PASS, FAIL or NOT RUN):
```
model-sig: <tools/model-sig: 16 hex, sha of *.mpr and mprcontents/>
status: passed | partial | failed | blocked
```
The tester ends its reply with `tester-report-sha256: <sha256 of report.md>`. The Stop hook accepts the report when model-sig equals the current model, status is passed (or partial or blocked, with "not verified" in `DONE.md`; only these two statuses of a real tester report make "not verified" a way out; partial = every check that ran passed, some could not run in a test session), and that sha256 of the current file appears in the tester's reply in this session's transcript (`stop-lib.py tester`): the tool result of an Agent call with `subagent_type` tester, its hand-back report, or, for a background agent, the hand-back message (`<agent-message from="<agentId>">`, queue-operation or queued_command attachment) or task notification (`<tool-use-id>`) that Claude Code queues for that call. The builder can write the file but cannot forge those entries; its own text and tool inputs (for example SendMessage) never count. Only top-level blocks of real assistant and user turns count (a `tool_use` or `tool_result` nested inside another tool's input or result, or in a subagent's progress entry, is ignored). `.nen7510-cache/verify-run.json` (mode 600, gitignored) holds the running app of `tools/acceptance --serve`: url, pid, admin port and password, users, `passwords_file` (outside the repo). `tools/acceptance --const Module.Name=value` (repeatable) sets a constant in the throw-away copy (`defaultValue` via the overlay script, inside `allow-marketplace-writes` so a constant of an imported module such as `Encryption.EncryptionKey` can be set) and passes `MX_Module_Name` to the runtime; test values only; the value `@random` generates a throw-away 32-character key. `verify-run.json` also holds `database_dir` (the run's built-in HSQLDB files). `tools/acceptance --scan-db V1 V2 ...` searches those files for the plain values (UTF-8 and UTF-16) and prints one line per value, masked (`FOUND 999****19 in default.log` or `absent 999****27`), then a `scan-db:` summary; exit 0 none found, 1 found, 2 cannot scan.

## Stop hook give-up (`.claude/hooks/on-stop.sh`)
State lives in `.claude/.stop-state/`. A pass resets the counters of its gate.
- **Checks** (counter `tries`) and **a real tester report** that is `failed`, or `partial`/`blocked` without the `DONE.md` note (counter `vtries`): the agent is sent back at most three times. On the third failure the agent may stop only when `DONE.md` contains "not verified" or "niet geverifieerd"; otherwise the hook blocks once more with only that instruction (counter `<name>-final`) and then stops anyway.
- **A lock** ("already open in another process": another process holds the model) is not counted as a try, at most 3 times in a row (counter `locks`), then it counts like any failure. `check.sh` itself first retries on a copy of the saved model (without the `.lock` file), so this is rare.
- **No valid tester report** (missing, for another model, or not returned by a tester in this session; counter `ntries`): "not verified" is no way out. The hook sends the agent back up to 6 times (`NOTEST_MAX`); on the 6th it appends `NIET GEVERIFIEERD: geen tester-run (stop-hook) ...` to `DONE.md` itself and stops. Six, not three: a tester run takes several turns (start, walk, report), and a builder that only needs to start the tester once should never reach the bound; it still ends a run that never verifies.
- **Tester still running** (`stop-lib.py tester` state `running`): a tester call launched in the background (`async_launched`) with no tool result, hand-back or task notification yet, made after the latest model change. The hook exits 0 without counting a try, so Claude Code can deliver the hand-back (in `claude -p` it waits up to 10 minutes after the last turn for background agents, `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS`) and the Stop hook runs again. At most 3 times per tester call (`running-<id>`); it appends `NIET GEVERIFIEERD: de tester liep nog ... (stop-hook)` to `DONE.md`, which the next hook run removes, so a session that ends before the hand-back is honestly marked. "After the latest model change" = after the last model-writing tool call in the transcript (`mcp__mendix__apply`, a Bash `mendix script run`/`app create`/`module`/`import` or `tools/set-admin-password`, an Edit/Write on `*.mpr` or `mprcontents/`) and after the transcript line of the last stop before the hook saw the model signature change (`change-line`). Limit: a model change made another way (for example a script that writes `mprcontents/` without `mendix` in its command) between that stop and the tester call is not seen, so a stale call may get the turn end once; the report is still checked against the current model signature before anything passes.
Lines the hook writes into `DONE.md` carry `(stop-hook)`; every hook run removes them first, so they never count as the agent's own "not verified".

## Agent sessions (`docs/agent-sessions/YYYY-MM-DD_<id8>.json`, SessionEnd hook)
Keys: `session_id, tool, started, ended, models, turns, tool_counts, files_touched, denials, stop_hook_returns, git_head_end, end_reason`. Metadata only, never prompt or code content. `tools/evidence` puts the sessions since the previous tag under `agent-sessions/` in `evidence.zip`; `tools/audit sessions` lists them.
