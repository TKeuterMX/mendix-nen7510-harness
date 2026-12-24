# Internal contracts between harness parts

The files and formats that the parts of the harness hand to each other. Change them only together with every consumer.

## Installed project layout (after `bin/setup`)
| Path | Owner | Protected (deny + CODEOWNERS) |
|---|---|---|
| `keuzes.md`, `.nen7510-choices` | setup (people change via PR) | yes |
| `checks/` (check.sh, nen-rules/, bsn-scan.py, secret-scan.py, vuln-scan.py, report.py) | harness | yes |
| `checks/bsn-allowlist.txt`, `checks/secret-allowlist.txt` | people, via PR (excluded from the checks hash) | yes |
| `checks/exceptions.tsv` | people, via PR | yes |
| `checks/dossier-entities.txt` | people, via PR | yes |
| `tools/` (audit, evidence, dossier, quarterly report) | harness | yes |
| `docs/releases/<version>/` | `tools/evidence` | written by CI/release step only |
| `.nen7510-harness` | setup | yes |

## `.nen7510-choices`
Shell-style `key=value` lines, one per choice: `ai_tool, model_access, hosting, vcs_ci, log_store, idp, anonymous, review, qsm, profile, rto, rpo, owner_*`. `keuzes.md` is the human-readable form of the same choices.

## `.nen7510-harness`
```
version=<git tag or commit of the harness>
repo=<harness git URL>
checks_sha256=<sha256 over the sorted file list + contents of checks/ excluding exceptions.tsv, dossier-entities.txt, bsn-allowlist.txt and secret-allowlist.txt>
```
CI fetches the harness at `version`, recomputes the hash of the project's `checks/`, fails on a mismatch, and runs the harness's own copy of the checks.

`incomplete` lists parts that could not run; then the exit code is 2 and the text summary says INCOMPLETE, never "0 errors". `timing_s.vuln` only in full mode (the OSV scan is skipped with `--fast`).

## `checks/exceptions.tsv`
Tab-separated, header line, `#` comments allowed:
```
rule	target	reason	owner	approved_by	expires
NEN015	Zorg.Patient	Privacy officer reads all records for log review (role Zorg.PrivacyOfficer)	@privacy	@ciso	2027-06-30
```
- `target` matches the finding's `target` exactly; `*` matches any target of that rule.
- A matching finding is reported with `excepted: true` and does not fail the run.
- An expired exception (expires < today) yields an `EXC001` error. A row with an empty field yields an `EXC002` error.

## `checks/dossier-entities.txt`
One qualified entity name per line (`Zorg.Patient`). Must equal the set of entities whose documentation contains `[NEN7513]`:
an entity tagged but not listed, or listed but not tagged, is an `NEN013` error. So removing a tag cannot silently switch rules off.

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

And builds `evidence.zip` (to attach to the release, not committed), holding `checks.json`, `checks.sarif`, `role-matrix.json`, `role-matrix-diff.md`, `changes.json` (commits and PRs since the previous release, with authors, reviewers, approvals and `Assisted-by` trailers), `sbom.json`, `components.md`, `exceptions.tsv`, `keuzes.md`, `tests.json` (if any), `release.json` (approver, deploy target, rollback plan).

## `tests.json` (acceptance and DAST, `tools/acceptance`)
Written to `docs/releases/_current/tests.json` (gitignored; CI artifact) or `--out`. `tools/evidence` copies it into `evidence.zip` and summarises it.
```json
{"generated": "ISO-8601", "app": "path", "results": [{"spec": "file", "test": "name", "status": "passed|failed|skipped", "duration_ms": 0, "error": ""}],
 "summary": {"passed": 0, "failed": 0, "skipped": 0}, "zap": {"ran": true, "high": 0, "medium": 0, "low": 0}}
```

## Tester report (`docs/verify/report.md`, tester agent)
First two lines, then a table `requirement | role | check | result | evidence` (result PASS, FAIL or NOT RUN):
```
model-sig: <tools/model-sig: 16 hex, sha of *.mpr and mprcontents/>
status: passed | failed | blocked
```
The Stop hook accepts it when model-sig equals the current model, status is passed (or blocked with "not verified" in `DONE.md`), and the session transcript shows an Agent call with `subagent_type` tester. `.nen7510-cache/verify-run.json` (mode 600, gitignored) holds the running app of `tools/acceptance --serve`: url, pid, admin port and password, users, `passwords_file` (outside the repo).

## Agent sessions (`docs/agent-sessions/YYYY-MM-DD_<id8>.json`, SessionEnd hook)
Keys: `session_id, tool, started, ended, models, turns, tool_counts, files_touched, denials, stop_hook_returns, git_head_end, end_reason`. Metadata only, never prompt or code content. `tools/evidence` puts the sessions since the previous tag under `agent-sessions/` in `evidence.zip`; `tools/audit sessions` lists them.
