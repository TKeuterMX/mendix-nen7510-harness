---
name: field-encryption
description: Encrypt sensitive personal data per attribute (BSN, date of birth, address and contact details, dossier free text) with the Marketplace Encryption module, search by full BSN through a keyed blind index, and manage the keys per environment. Use when creating or changing an attribute that holds a BSN, a date of birth, an address, contact details, a name or dossier text, when building a patient search, and when rule NEN036 fires.
---
# Field encryption (NEN 7510 8.24, AVG art. 32)

**Threat:** someone holds a database dump, a backup or an export ("the backup on the street"). Access rules and the inzage log protect against app users; they do nothing for a file outside the app. Disk or database encryption by the platform protects the disk, not the dump. So the app encrypts the sensitive fields itself, and the keys never sit next to the data: not in the model, not in git, not in the backup.

What gets encrypted follows `keuzes.md` (`field_encryption`, `name_search`; rule NEN036 reads them):

| Choice | Encrypt |
|---|---|
| `bsn+health+contact` (recommended) | BSN (every persistent entity), date of birth, address and contact details, and free text of dossier content (notes, results, reasons: Strings of 100+ characters on `[NEN7513]` content entities) |
| `bsn+health` | BSN and dossier free text; date of birth and address stay readable in a dump |
| `none-with-reason` | nothing; NEN036 reports one error `field-encryption` until a person records the exception (`checks/exceptions.tsv`, reason refers to `docs/risicoanalyse.md`). Do not build encryption then, and do not park other errors |
| `name_search=plain` | names stay readable (partial search works; a dump shows names) |
| `name_search=exact-hash` | names encrypted, plus `<Surname>Hash` on the normalised surname: exact surname search only, no partial search, no sort on name |

Structured values (enumerations, numbers, timestamps of events) stay plain: they cannot be searched or computed on once encrypted, and alone they do not identify a patient. Note them as residual risk in `docs/risicoanalyse.md`.

## Marker convention (what NEN036 checks)
- An encrypted attribute is a **String** with `[ENCRYPTED]` in its documentation. Length 200 or more for short values (the ciphertext carries prefix `{AES3}`, IV, tag and base64), unlimited for free text. A date of birth becomes an encrypted ISO string (`yyyy-MM-dd`); compute an age after decrypting, in the microflow.
- A searchable encrypted attribute (BSN always; the surname under `exact-hash`) has a companion **`<Attr>Hash`** String (64) on the same entity: the blind index. Give it an index (`add-index!`) and, for the BSN, a `unique` validation rule.
- **A type the interface contract fixes** (the spec says `Zorg.Patient.Geboortedatum` is a DateTime, for example for an API or an export another system reads): keep the typed attribute, but never store its value. Add a companion `<Attr>Versleuteld` (String 200+, `[ENCRYPTED]`), put `[ENCRYPTED-IN: <Attr>Versleuteld]` in the typed attribute's documentation, and let the before-commit encrypt the value into the companion and then set the typed attribute to `empty` (recipe below). NEN036 accepts the typed attribute only with all three (companion `[ENCRYPTED]` String, before-commit event handler that changes it to `empty`, and for a BSN a blind index); otherwise it reports the missing part. Where the contract needs the typed value (a REST response, a view copy), decrypt the companion in the logged flow and fill a non-persistent object; never search or sort on the typed attribute (it is always empty in the database). Do not ask for an exception for this: the pattern is the fix.
- No XPath constraint or sort on an `[ENCRYPTED]` attribute anywhere (retrieve, data source, access rule): it never matches, because every encryption uses a fresh IV. Search on `<Attr>Hash`; sort on something else.

## Install (once per app)
1. The Mendix CLI cannot download Marketplace modules: a person downloads **Encryption** (content ID 1011; 11.1.3 tested, needs Mendix 10.24+) and **Community Commons** (content ID 170; Encryption needs it, and it has the HMAC action) in Studio Pro or from the Marketplace, or puts the `.mpk` files in `vendor/modules/`. Import them with `import-module!` (official CLI, skill `mendix-modules`), each in its own `apply`, and list both in `docs/components.md` (Platform-supported). Ask the person when they are missing; until then NEN036 keeps failing, which is correct.
2. Keys are constants without a default value (NEN036 and NEN008 fail on a default):
   - `Encryption.EncryptionKey`: exactly 32 characters (AES-256, module 2.2.0 and later). `Encryption.EncryptionPrefix` stays `{AES3}`. Leave `LegacyEncryptionKey` empty unless you migrate data from a 16-character key.
   - `<Module>.BlindIndexKey` (your own module, String, no default): 32+ random characters, different from the encryption key. A plain SHA-256 of a BSN is not enough: there are only 10^9 BSNs, so anyone with the dump can hash them all in minutes. HMAC with a secret key makes that impossible without the key.
3. Per environment: Mendix Cloud constants (or the vault of your hosting), set by the person who deploys, never in git and never in the model. Locally and in tests: a throw-away value per run; the tester passes `--const Encryption.EncryptionKey=@random --const <Module>.BlindIndexKey=@random` to `tools/acceptance --serve`. Never write a key into a file, a prompt or `DONE.md`.

## Encrypt on save: one before-commit per entity
A before-commit event catches every path that commits (pages, REST, imports, the seed), not only the save microflow. `Encryption.Encrypt` skips a value that already starts with `{AES`, so calling it on every commit is safe.

```scheme
(create-microflow! 'Zorg
  '(microflow BCo_Patient_Versleutel
     (parameter Patient Zorg.Patient)
     (returns Boolean)
     (1 decision "$Patient/BSN != empty and not(startsWith($Patient/BSN, '{AES'))" (true 2) (false 6) (caption "Nieuw of gewijzigd BSN?"))
     (2 create-variable Norm String "replaceAll($Patient/BSN, '[^0-9]', '')")
     (3 java-action CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.BlindIndexKey") (valueToEncrypt "if length($Norm) = 8 then '0' + $Norm else $Norm") (result Hash))
     (4 call Encryption.Encrypt (Plain "if length($Norm) = 8 then '0' + $Norm else $Norm") (result Versleuteld))
     (5 change Patient (set Zorg.Patient.BSNHash "$Hash") (set Zorg.Patient.BSN "$Versleuteld"))
     (6 merge)
     (7 call Encryption.Encrypt (Plain "$Patient/Geboortedatum") (result GebVersleuteld))
     (8 change Patient (set Zorg.Patient.Geboortedatum "$GebVersleuteld"))
     (9 end "true")))
(add-event-handler! 'Zorg.Patient 'before 'commit 'Zorg.BCo_Patient_Versleutel)
(set-documentation! 'Zorg.Patient.BSN "BSN, versleuteld met de Encryption-module. [ENCRYPTED]")
(add-index! 'Zorg.Patient 'BSNHash)
(add-validation-rule! 'Zorg.Patient 'BSNHash 'unique "Dit BSN bestaat al.")
```
With a contract-typed date of birth (`Geboortedatum` DateTime, `[ENCRYPTED-IN: GeboortedatumVersleuteld]`), steps 7 and 8 become:
```scheme
     (7 decision "$Patient/Geboortedatum != empty" (true 8) (false 10))
     (8 call Encryption.Encrypt (Plain "formatDateTimeUTC($Patient/Geboortedatum, 'yyyy-MM-dd')") (result GebVersleuteld))
     (9 change Patient (set Zorg.Patient.GeboortedatumVersleuteld "$GebVersleuteld") (set Zorg.Patient.Geboortedatum "empty"))
     (10 merge)
     (11 end "true")))
(set-documentation! 'Zorg.Patient.Geboortedatum "Contractveld; de before-commit versleutelt naar GeboortedatumVersleuteld en maakt het leeg. [ENCRYPTED-IN: GeboortedatumVersleuteld]")
(set-documentation! 'Zorg.Patient.GeboortedatumVersleuteld "Geboortedatum (yyyy-MM-dd), versleuteld. [ENCRYPTED]")
```
The change to `empty` must be a literal `empty` in the same before-commit (or a sub-microflow it calls); that is what NEN036 looks for.

Guard each `Encryption.Encrypt` call on an optional attribute with a `!= empty` decision. Give the before-commit no user role (it runs on every commit anyway). Content entities get the same, one `Encryption.Encrypt` call per `[ENCRYPTED]` attribute. Normalise exactly the same way wherever you hash (save and search), or the hashes never match.

## Decrypt only where the read is logged
A decrypt is a view of patient data. Decrypt only:
- in the non-callable copy sub-microflow of a `[DOSSIER-VIEW]` flow (skill `inzage-logging`): `(call Encryption.Decrypt (Encrypted "$N/Tekst") (result T))`, then copy `$T` into the non-persistent view object;
- in a published REST or export microflow that already logs (`Log_Uitwisseling`, NEN035).
Never in a page data source, a nanoflow, or a callable microflow that does not log (NEN036). A page never binds an `[ENCRYPTED]` attribute directly: it would show ciphertext, and a "helpful" fix would decrypt without logging.

## Search by full BSN
The search microflow (entity access on, callable) normalises the entered BSN the same way, computes the HMAC with the same key, and retrieves `[BSNHash = $Hash]` together with the treatment-relation XPath; then it logs `Log_Zoekactie`. A partial BSN cannot be found, by design. With `name_search=exact-hash`, hash the normalised surname (`toLowerCase(trim(...))`, diacritics removed with CommunityCommons `StringSimplify`) and search `[AchternaamHash = $Hash]`.

## The NEN 7513 log
`NEN7513InzageLog` stores `Identificator`, and the log sits in the same backup. Pass the blind index, not the BSN: `(IdentificatorType "'BSN-HMAC'") (Identificator "$P/BSNHash")`, and never a BSN in `Zoekvraag` (`'Zoeken op BSN'`, not the number). NEN036 fails on a BSN attribute or BSN variable passed as identifier or `Zoekvraag`. The module masks `IdentificatorWeergave` from the last four characters of what you pass, so with a hash that mask is not a BSN fragment.

**Privacy officer's per-patient search ("wie zag dit dossier").** Both apps of proof pilot 9 got this wrong: they compared the typed BSN with the stored HMAC (always zero hits), and the module page `Dossier_Overview` wrote the typed BSN into a new log event in plain text. Build it like this (NEN036 (h) checks it):
1. An own page on a non-persistent form (`LogZoekopdracht`: BSN, period) and a callable microflow (entity access on, PO role only). It normalises the entered BSN exactly as the save does (digits only, 8 digits padded to 9), computes `CommunityCommons.GenerateHMAC_SHA256` with `@<Module>.BlindIndexKey`, and retrieves `NEN7513InzageLog.InzageEvent` with `[Identificator = $Hash][Tijdstip >= $Van][Tijdstip < $Tot]`. Clear the BSN on the form after hashing.
2. It logs its own search with the hash: `Log_Zoekactie` / `Log_Gebeurtenis` with `IdentificatorType 'BSN-HMAC'`, `Identificator $Hash`, `Zoekvraag 'Logcontrole: wie zag dit dossier'`. Never the entered BSN (the tester's `--scan-db` runs after this search).
3. The result shows `IdentificatorWeergave`, user, role and time to the second. When the PO must see whose dossier it is, retrieve the patient by `[BSNHash = $Hash]` and decrypt its BSN and name in the same logged flow into the non-persistent result; never bind `InzageEvent.Identificator` on a page (NEN034).
4. Remove the module's own per-patient search: NEN036 fails while a user role may use `NEN7513InzageLog.Dossier_Overview` or `ACT_Dossier_Zoeken` with an encrypted BSN. Only revoking their roles is not enough (review v0.3.5: the button `dossierButton` on `Logcontrole_Overview` and the search button on `Dossier_Overview` still point at them, so app check reports CE0557 and CE0106, and the emptied role lists give CW7665). They live in the harness's own companion module (module 1.1 will hash inside the module), so remove the button and the four search documents, button first, in one run:
   ```scheme
   (allow-marketplace-writes
     (remove-element! (widget 'NEN7513InzageLog.Logcontrole_Overview 'dossierButton))
     (remove-element! 'NEN7513InzageLog.Dossier_Overview)
     (remove-element! 'NEN7513InzageLog.ACT_Dossier_Zoeken)
     (remove-element! 'NEN7513InzageLog.DS_DossierZoekopdracht)
     (remove-element! 'NEN7513InzageLog.SUB_DossierZoekopdracht_Vul))
   ```
   If you put `Dossier_Overview` in a navigation menu, remove that menu item first (`remove-element!` refuses while something refers to the page). Then `mendix app check` shows no error and no CW7665 for `NEN7513InzageLog` (verified on a fresh import of `vendor/modules/NEN7513InzageLog.mpk`, Mendix 11.18). Keep `Logcontrole_Overview`; put your own search page next to it in the privacy officer's navigation. A later `'update` import of the module reports these removals as conflicts: keep `'ours`.

## Key rotation (documented in `beleid/cryptografiebeleid.md`)
Rotate the encryption key at least yearly, and at once when a key may have leaked. The module's Java actions take the key as a parameter, so a re-encrypt job needs no Java of your own:
1. Add a constant `<Module>.VorigeEncryptionKey` (no default), set it to the old key and `Encryption.EncryptionKey` to the new one in the target environment, in a maintenance window.
2. A re-encrypt microflow (no user role; started by a scheduled event or the after-startup of the rotation release) walks every entity with `[ENCRYPTED]` attributes in batches of 500: `java-action Encryption.DecryptString (value "$X/BSN") (key "@<Module>.VorigeEncryptionKey") (prefix "empty") (legacyKey "empty")`, then `java-action Encryption.EncryptString (value "$Plain") (key "@Encryption.EncryptionKey") (prefix "@Encryption.EncryptionPrefix")`, commits without events, and writes one audit record per entity with the count.
3. Blind-index key: rotating it means recomputing every `<Attr>Hash` from the decrypted value; do it in the same job (and log hashes in the NEN 7513 log change with it: record the switch date, so the privacy officer searches old events with the old hash).
4. Test the job first on a restored copy (the restore test of skill `continuity`); then clear `VorigeEncryptionKey`. Record date, key id (never the key) and counts.
5. Old backups stay encrypted with the old key: keep it in the vault, access-controlled, as long as those backups are kept, then destroy it.

## Done when
- NEN036 passes (or, with `none-with-reason`, a person recorded the exception).
- The tester's database scan (`tools/acceptance --scan-db <seeded BSNs>`), run after the walk including the privacy officer's log search, finds none of the seeded BSNs in plain text; a search by the full BSN still finds the patient, and the PO's log search by the full BSN returns that patient's events (skill `verify`).
- `beleid/cryptografiebeleid.md` names who holds the keys per environment and when they were last rotated.
