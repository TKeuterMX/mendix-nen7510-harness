---
name: verify
description: Build, run and walk the changed flow of this Mendix app as each affected role, headless from a fresh clone, before committing. Use before every commit of a model change, and when asked to check that a change works.
---
# Verify the change in the running app (NEN 7510 8.29)

Checks prove the model is consistent; this walk proves the feature works and the access rules hold for real users.

1. `checks/check.sh` passes.
   - Page URLs: set a page's URL without the `p/` prefix (`patient/{Patient/Id}`); Mendix serves it at `/p/patient/...`. A URL value starting with `p/` ends up at `/p/p/...`.
2. Build and run with the official CLI (`mendix skills show mendix-app-run`: `mendix app build`, `mendix app run`). Use a free port; note the URL.
3. Seed synthetic data (skill `test-data`): at least one patient with, one without and one with an ended treatment relationship.
   - Browser checks: write your own walk as `tests/verify/<name>.js` (Playwright; if `require('playwright')` fails, run `npm install --save-dev playwright` and `npx playwright install chromium`) and start it as a Bash call of exactly `node tests/verify/<name>.js`, nothing chained before or after. Only that form runs outside the sandbox, where the browser can start. `tests/acceptance/` holds the protected acceptance tests: run them with `tools/acceptance`, never edit them.
4. For each role the change touches, sign in as a synthetic user of that role and walk the changed flow. Check:
   - what the role may see and do, it can;
   - a patient without a relationship is not visible, also not via search or a direct URL;
   - opening or searching a patient wrote an inzage event (skill `inzage-logging`).
5. Sign out properly after each role (a real logout ends the server session; trial runtimes cap sessions).
6. Stop the app you started, by its process or port only.
7. If the sandbox or anything else blocks running the app or the browser, stop and report it as a blocker in `DONE.md`; do not skip the walk silently.
8. Report what you walked, per role, with the result. A step you could not run is reported as not verified, never as passed.
