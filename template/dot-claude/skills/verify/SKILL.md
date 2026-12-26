---
name: verify
description: Have the independent tester agent run the app and walk the changed flows as each affected role before you report work done or commit. Use after every model change, and when asked to check that a change works.
---
# Verify the change in the running app (NEN 7510 8.25, 8.29)

Checks prove the model is consistent; the walk proves the feature works and the access rules hold for real users. The builder does not test its own work: a separate tester does, with a fresh view, from the spec.

1. `checks/check.sh` passes.
   - Page URLs: set a page's URL without the `p/` prefix (`patient/{Patient/Id}`); Mendix serves it at `/p/patient/...`. A URL value starting with `p/` ends up at `/p/p/...`.
2. Ask the `tester` subagent (Agent tool, `subagent_type: tester`; foreground or background) to verify. Do not ask it to resend or recompute the hash: the Stop hook reads the tester's own reply or hand-back. Give it the spec section or task and the roles the change touches; do not tell it what you expect to pass.
3. The tester writes `docs/verify/report.md` with the model signature it tested. Fix every FAIL in the model, then ask the tester again: a report counts only for the exact model it tested (`tools/model-sig`), and the Stop hook will not let you finish without a current one.
4. What the tester checks per role: what the role may see and do works; a patient without a relationship (or with an ended one) is invisible, also through search, a direct URL and published APIs; viewing, searching and exporting wrote an inzage event (skill `inzage-logging`); reading an own patient's dossier content by guid from the browser console (`mx.data.get`) is refused or logged; break-the-glass asks a reason and is logged; the built-in administrator cannot sign in with the default password `1` (NEN032; a successful sign-in is a FAIL: set a random model admin password at build, skill `user-lifecycle`).
5. If the report says `partial` (everything that ran passed, some checks cannot run in a test session) or `blocked` (the app or the browser could not run), list those checks in `DONE.md` as "not verified" with the reason. A step the tester could not run is reported as not verified, never as passed.
6. Copy the tester's table into `DONE.md` or the pull request.

How the tester runs the app: `tools/acceptance --serve` builds a throw-away copy with the synthetic users and seed of `tests/verify/`, starts it on a free port (or `--port`/`--admin-port`) and prints the URL; never `mendix app run`, which runs in the sandbox and cannot write its caches; `tools/acceptance --stop` stops it. Browser walks are `tests/verify/<name>.js`, run as exactly `node tests/verify/<name>.js`. Both forms run outside the sandbox, where the browser can start, only when they are the whole Bash call.
