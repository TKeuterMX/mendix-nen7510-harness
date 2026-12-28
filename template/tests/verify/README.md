# tests/verify: the tester's own checks

The `tester` agent (`.claude/agents/tester.md`) writes and runs these; they are not the protected acceptance tests in `tests/acceptance/`.

- `users.json`: synthetic users, same format as `tests/acceptance/users.json`: `{"entity": "Administration.Account", "users": [{"key": "zv1", "name": "zv1", "roles": ["Zorgverlener"], "password_env": "VFY_PW_ZV1", "note": "..."}]}`. No passwords in the file; `tools/acceptance --serve` generates them and writes them outside the repo.
- `seed.scm`: synthetic data as an after-startup microflow, applied to a throw-away copy only. Same form as `tests/acceptance/seed.scm`: `(create-module! 'VerifySeed)`, `(create-microflow! 'VerifySeed '(microflow ASU_Seed (returns Boolean) ...))`, then `(seed-after-startup! 'VerifySeed.ASU_Seed)`. The users exist when it runs.
- `<name>.js`: a Playwright walk. Read `.nen7510-cache/verify-run.json` for `url` and `passwords_file`. Write it with the Write tool and run it as its own Bash call of exactly `node tests/verify/<name>.js` (no `cd`, `&&`, pipe or heredoc: a compound command runs in the sandbox, where Chromium cannot start).

Start: `tools/acceptance --serve`. Stop: `tools/acceptance --stop`. Report: `docs/verify/report.md`.

Every walk that opens a dossier also runs the data-API probe (`.claude/agents/tester.md` step 4): `mx.data.get` by guid and by XPath on an own patient's content entity, from the browser console. Pass: refused or empty, or a new inzage event. Content without a new event is a FAIL, even for a patient the user treats.

Field encryption (skill `field-encryption`): after seeding, `tools/acceptance --scan-db <seeded BSNs>` searches the throw-away run's database files (the runtime's built-in HSQLDB under the run's `app/data/database`, also in `verify-run.json` as `database_dir`) for each value and prints it masked. Pass: every value `absent` (exit 0). `FOUND` (exit 1) is a FAIL: a database dump or backup shows that BSN. Then a search by the full BSN must still find the patient. Start the app with `--const Encryption.EncryptionKey=@random --const <Module>.BlindIndexKey=@random`.
