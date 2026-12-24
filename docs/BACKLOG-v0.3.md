# Backlog (from the proof and its preparation)

Done in v0.2.1 (tuned on spec S1 after the pilot): sandbox allows localhost and excludes only browser-test commands (tested), no-feature-drop and not-verified rules in AGENTS.md, 9-digit test BSNs, page URLs without `p/`, break-the-glass helpers covered, actionable NEN020 message, NEN032 default admin password (warning), acceptance example for MxAdmin.

Done in v0.2.2 (pilot 2): browser checks of the agent live in the writable `tests/verify/` (excluded from the sandbox as `node tests/verify/*`), `tests/acceptance/` stays protected; `registry.npmjs.org` allowed so Playwright can be installed.

Done in v0.2.3 (pilot 3): Opus skipped the browser walk ("time limit", port and seed trouble) while Sonnet did it with workarounds. Verification now belongs to a separate `tester` agent (fresh context, works from the spec); `tools/acceptance --serve/--stop` starts a seeded throw-away copy in one command; the Stop hook requires a tester report for the current model (`tools/model-sig`); `check.sh` finds a JDK itself.

Open:

- NEN009/NEN020: export via a nanoflow that calls a logging microflow is flagged; decide whether a server-side logged export through a nanoflow trigger is acceptable or must be a microflow.
- NEN012: flags a sub-microflow of the break-the-glass flow (`SUB_Noodtoegang_Maak`); let the marker on the calling flow cover its sub-microflows.
- New rule: default administrator password (MxAdmin "1") or demo admin reachable (found by J1b on the gold app).
- Skill access-model-zorg: "active" via XPath on Start/Einde instead of a stored flag (already changed after v0.2.0).
- Findings from the pilot and the full proof: to be added.
- **Pilot (critical):** the sandbox settings in docs/claude-code-user-settings.md block localhost, so the agent cannot run the verify walk (browser, REST, download). Both B pilot runs skipped verification and shipped an export that fails (HTTP 560, missing create right on the FileDocument). Allow local binding/localhost in the sandbox network settings and test the verify skill under the sandbox.
- **Pilot:** AGENTS.md/skill test-data: seed BSNs must be 9 digits with elfproef (B-sonnet produced 8-digit test BSNs); add a check (NEN rule or bsn helper) on TestData generators.
- **Pilot:** page URL contract: agent set URLs as `p/...` (doubling the prefix). Mention in a skill that page URL values are without the `p/` prefix.
- **Pilot:** export must log per patient (A runs logged no or one event without patient) — harness B did this right; keep NEN020 but accept a server-side microflow export that logs per patient.
