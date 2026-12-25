# tests/verify: the tester's own checks

The `tester` agent (`.claude/agents/tester.md`) writes and runs these; they are not the protected acceptance tests in `tests/acceptance/`.

- `users.json`: synthetic users, same format as `tests/acceptance/users.json`: `{"entity": "Administration.Account", "users": [{"key": "zv1", "name": "zv1", "roles": ["Zorgverlener"], "password_env": "VFY_PW_ZV1", "note": "..."}]}`. No passwords in the file; `tools/acceptance --serve` generates them and writes them outside the repo.
- `seed.scm`: synthetic data as an after-startup microflow, applied to a throw-away copy only. Same form as `tests/acceptance/seed.scm`: `(create-module! 'VerifySeed)`, `(create-microflow! 'VerifySeed '(microflow ASU_Seed (returns Boolean) ...))`, then `(seed-after-startup! 'VerifySeed.ASU_Seed)`. The users exist when it runs.
- `<name>.js`: a Playwright walk. Read `.nen7510-cache/verify-run.json` for `url` and `passwords_file`. Run it as one Bash call of exactly `node tests/verify/<name>.js`.

Start: `tools/acceptance --serve`. Stop: `tools/acceptance --stop`. Report: `docs/verify/report.md`.

Every walk that opens a dossier also runs the data-API probe (`.claude/agents/tester.md` step 4): `mx.data.get` by guid and by XPath on an own patient's content entity, from the browser console. Pass: refused or empty, or a new inzage event. Content without a new event is a FAIL, even for a patient the user treats.
