---
name: inzage-logging
description: Log who viewed, searched or exchanged which patient's data (NEN 7513). Use when a page, microflow or service shows, searches or sends data of an entity marked [NEN7513], when a page must show dossier content (non-persistent copies from a [DOSSIER-VIEW] microflow), or when building the "who viewed my record" overview.
---
# Inzage logging (NEN 7513, NEN 7510 8.15)

NEN 7513 requires a record of every access to a patient's data: viewing, searching and, since 2024, exchanging. Mendix has no event on reading data, and the Audit Trail modules (also Advanced Audit Trail) log only changes. So the app logs on the server, in the microflows that hand dossier data to a user.

## The pattern
Strict mode refuses XPath retrieves from the browser, but not reads by object id: a role with any read rule on an entity (also one with a treatment-relation XPath) can read its rows from the console (`mx.data.get({guid})`, the `/xas/` action `retrieve_by_ids`), and no page microflow runs, so nothing is logged. The proof's data-API test found this on all three reference apps (December 2026). So dossier content is never readable by a user role; pages show copies.

1. Split the patient data. The **identity entity** (`Patient`: name, BSN, date of birth only) is marked `[NEN7513] [PATIENT-IDENTITY]` and keeps one read rule with the treatment-relation XPath (skill `access-model-zorg`). Every **content entity** (`Notitie`, `Uitslag`, `Afspraak`, `Meting` ...) is marked `[NEN7513]` and gets **no access rule for any user role** (NEN033 fails on any read rule, with or without XPath). Whether an entity is identity is a person's decision: propose it in `docs/open-besluiten.md`; a person adds the line `<Entity> identity` to `checks/dossier-entities.txt` (NEN013).
2. For each content entity a page shows, add a **non-persistent view entity** (`NotitieWeergave`) with the attributes the page needs, marked `[NEN7513]`, read-only for the roles that view it. A non-persistent copy or input object (an emergency-access request form) inherits the classification of the data it carries: it is not listed in `checks/dossier-entities.txt` and needs no NEN013 decision, so do not park it in `docs/open-besluiten.md`.
3. A **data-source microflow** (`DS_Notitie_Patient`, parameter `Patient`, returns a list of `NotitieWeergave`), callable by the viewing roles, with entity access ON:
   - re-retrieves the patient by id (`[id = $Patient]`, first): entity access applies the treatment relation or emergency access, so an empty result means no access; return an empty list then;
   - calls `NEN7513InzageLog.Log_Inzage` once for that patient (error handling Rollback, so no log means no data); `Toelichting` names what was viewed ("Notities"), never the patient's name or BSN (those are in the identifier fields already). The identifier is the BSN's blind index (`$P/BSNHash`, type `'BSN-HMAC'`), never the BSN itself: the log sits in the same database backup (skill `field-encryption`, NEN036);
   - calls a sub-microflow (`SUB_NotitieWeergave_Maak`) with **no user role and entity access off** that retrieves the content over the patient and copies it into view objects, decrypting each `[ENCRYPTED]` attribute with `Encryption.Decrypt` on the way (the only place a page's dossier data is decrypted, so every decrypt is logged);
   - has `[DOSSIER-VIEW]` in its documentation. NEN012 accepts its sub-microflow only when the marked flow applies entity access, logs and returns a non-persistent entity.
4. The page uses that microflow as its data source (list view, Data grid 2, or a data view on a `DossierWeergave` with associated copies). Never a database or XPath source on a `[NEN7513]` entity (NEN009).
5. Edits go the same way: the page edits a non-persistent copy, a callable save microflow (entity access on) re-checks the patient and calls a non-callable sub-microflow that writes the content entity.
6. A search microflow calls `NEN7513InzageLog.Log_Zoekactie` with the search terms and the patients in the result (their `BSNHash` values, comma-separated). Never put a BSN in the search terms: write what was searched (`'Zoeken op BSN'`). A BSN search retrieves on the blind index (skill `field-encryption`).
7. A service that sends patient data calls `NEN7513InzageLog.Log_Uitwisseling` with the receiving party and trace id.
8. Logging happens in microflows only, never in nanoflows or JavaScript: the client could skip it.
9. **Live source** (patient data read from an EPD or other system at request time, stored nowhere in the app; `keuzes.md` may say `identity_entity=none`). There is no persistent `Patient` to re-retrieve, so step 3 changes: the data-source microflow (callable, entity access on) calls the source (Call REST or a consumed REST operation, address from a constant, https; NEN022), maps the answer into non-persistent `[NEN7513]` view objects, and calls the log flow **before it returns them**: `Log_Inzage` per patient whose dossier is shown, `Log_Zoekactie` for a list or search (the patients in the result, by the source's patient number when there is no BSN hash: `IdentificatorType` `'EPD-patientnummer'`), `Log_Uitwisseling` when the app sends data on. Error handling Rollback on the log call: no log, no data. The access decision comes from the source (it returns only what this user may see) or from your own check on the answer (department, today); write which one in the spec. NEN041 fails a callable flow that returns or creates `[NEN7513]` objects from an external call without one of these log calls. Never store the answer in a persistent entity to "cache" it: with `identity_entity=none` that fails NEN013.

Build it with the official Mendix CLI in one `apply` (names are examples):
```scheme
(add-domain! '(domain Zorg (entities (NotitieWeergave (attributes (Datum DateTime) (Tekst String 2000)) (persistable #f)))))
(set-documentation! 'Zorg.NotitieWeergave "Kopie van een notitie voor weergave. [NEN7513]")
(revoke! 'Zorg.Notitie 'Zorg.Zorgverlener)                 ; every user role: no rule left on the content entity
(grant! 'Zorg.NotitieWeergave 'Zorg.Zorgverlener 'read-only)
(create-microflow! 'Zorg '(microflow SUB_NotitieWeergave_Maak
   (parameter Patient Zorg.Patient) (returns (list Zorg.NotitieWeergave))
   (1 retrieve Notities (from Zorg.Notitie) (where "[Zorg.Notitie_Patient = $Patient]"))
   (2 create-list Lijst Zorg.NotitieWeergave)
   (3 loop N (in Notities)
      (l0 call Encryption.Decrypt (Encrypted "$N/Tekst") (result T))
      (l1 create W Zorg.NotitieWeergave (set Zorg.NotitieWeergave.Datum "$N/Datum") (set Zorg.NotitieWeergave.Tekst "$T"))
      (l2 change-list Lijst add "$W"))
   (4 end "$Lijst")))
(create-microflow! 'Zorg '(microflow DS_Notitie_Patient
   (parameter Patient Zorg.Patient) (returns (list Zorg.NotitieWeergave))
   (1 retrieve P (from Zorg.Patient) (where "[id = $Patient]") (first))
   (2 decision "$P != empty" (true 3) (false 6) (caption "Behandelrelatie?"))
   (3 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'BSN-HMAC'") (Identificator "$P/BSNHash")
      (Autorisatieprotocol "NEN7513InzageLog.ENUM_Autorisatieprotocol.Behandelrelatie") (Toelichting "'Notities'"))
   (4 call Zorg.SUB_NotitieWeergave_Maak (Patient "$P") (result L))
   (5 end "$L")
   (6 create-list Leeg Zorg.NotitieWeergave)
   (7 end "$Leeg")))
(set-documentation! 'Zorg.DS_Notitie_Patient "Notities als kopie, logt de inzage. [DOSSIER-VIEW]")
(transform! 'Zorg.DS_Notitie_Patient (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Notitie_Patient 'Zorg.Zorgverlener)
```
The protocol is the ground for this view, not a constant: with an emergency access and no treatment relation it is `Noodtoegang` (skill `break-the-glass`, step 5).
Then point the page's list at it: `(microflow-source 'Zorg.DS_Notitie_Patient '(Patient (page-parameter Patient)))`. Read back `entity-access-view` for the content entity (no rule for user roles) and `microflow-view` for both flows.

Install the module first if the app does not have it: the harness put the package in `vendor/modules/NEN7513InzageLog.mpk`; import it with the official CLI (`mendix skills show mendix-modules`, `import-module!`), then give the privacy-officer user role the module roles `Reviewer` and `Auditor`. Its README lists the microflow parameters.

If you cannot use the module, model the event yourself with these fields (NEN 7513 mandatory fields): event code (access / search / exchange), action code (read, create, update, delete), date and time, user id, user role, patient identifier type and identifier, authorisation protocol, source system; and when they apply: treatment-relationship protocol, consent profile, responsible user, search query.

## Where the log goes (keuzes.md, `log_store`)
- `app-entity`: the module stores events append-only. No user role may write or delete them; only a privacy-officer role reads them. Seal them in a hash chain (below, NEN039): append-only inside the app does not stop someone with database access.
- `advanced-audit-trail`: the module commits the event object, and Advanced Audit Trail (paid Mendix add-on) keeps it unchangeable in Kafka/OpenSearch.
- `siem`: the module forwards each event to the SIEM endpoint configured in constants (no default values).

## Tamper-evident log (`log_store=app-entity`; NEN039)
Append-only in the app stops users, not someone with database or backup access: they can change or delete rows and nobody would notice. Seal every event in a hash chain, outside the module (the module is a published package; native chaining is planned for its version 1.1):
1. **Seal entity** in your own module, marked `[LOG-CHAIN]`: `LogZegel` with `Volgnummer` (Long, indexed), `VorigeHash` (String 64), `Hash` (String 64), `GezegeldOp` (DateTime) and an association `LogZegel_InzageEvent` to `NEN7513InzageLog.InzageEvent`. No user role may create, change or delete it; the privacy officer reads it.
2. **Key** `<Module>.LogChainKey` (String, no default, NEN008), 32+ random characters, different from the encryption and blind-index keys, set per environment and kept out of the database and git (`beleid/cryptografiebeleid.md`). Without the key nobody can recompute a valid chain after an edit.
3. **Sealing flow**, single-threaded: a scheduled event every minute calls `SUB_LogKeten_Verzegel` (no user role). It retrieves the last seal (`(sort (Zorg.LogZegel.Volgnummer Descending)) (first)`; the sort takes the qualified attribute name and the exact token `Descending`: the official CLI 11.18 silently stores `desc` and `descending` as ascending, which picks the first seal instead of the last. Read the retrieve back with `microflow-view` and expect `(sort (Zorg.LogZegel.Volgnummer Descending))`), then the events without a seal (`[not(Zorg.LogZegel_InzageEvent/Zorg.LogZegel)]`, sorted by `Tijdstip`, then `createdDate`, at most 500), and per event: `Volgnummer` = previous + 1, `VorigeHash` = the previous `Hash` (`'GENESIS'` for the first), `Hash` = `CommunityCommons.GenerateHMAC_SHA256` with the key over `Volgnummer|VorigeHash|canonical`, where canonical joins the event's fields with `|` in a fixed order: `Gebeurteniscode, Actiecode, Tijdstip` (`formatDateTimeUTC($E/Tijdstip, 'yyyy-MM-dd''T''HH:mm:ss.SSS')`), `GebruikerId, GebruikerNaam, GebruikerRol, VerantwoordelijkeGebruiker, IdentificatorType, Identificator, Autorisatieprotocol, Behandelrelatieprotocol, Toestemmingsprofiel, Zoekvraag, Bron, Ontvanger, TraceerId, Toelichting` (empty as `''`). Commit per batch. Sealing after the fact, not inside `Log_Inzage`, avoids two concurrent log calls taking the same number or previous hash.
4. **Verification flow** marked `[LOG-CHAIN-VERIFY]` (`SUB_LogKeten_Controleer`), called from a privacy-officer page `LogKeten_Controle` and by a daily scheduled event. It starts at the latest retention checkpoint (step 6), when there is one: it recomputes the checkpoint's `Zegel`, expects the first remaining seal to have `Volgnummer` = checkpoint `Volgnummer` + 1 and `VorigeHash` = checkpoint `Hash`, and otherwise starts at `'GENESIS'` and 1. Then it walks the seals by `Volgnummer` in batches and reports the first problem: a gap or duplicate in `Volgnummer`, a `VorigeHash` that is not the previous `Hash`, a recomputed `Hash` that differs (an edited event or seal), a seal whose event is gone (retention deletes seals with their events, so this is always a finding), a checkpoint whose `Zegel` does not match or that does not join the first remaining seal, and events older than 10 minutes without a seal (inserted afterwards, or the sealer is down). Show date and time to the second; log each run with `Log_Gebeurtenis`; a failure goes to the privacy officer as an incident (`beleid/incidentprocedure.md`).
5. **Anchor** the latest seal outside the database once a day: send `Volgnummer`, `Hash` and the time to a store the database administrators cannot change (the external log store, a write-once bucket, or a mail to the privacy officer's mailbox), so that cutting off the newest events and seals is noticed too. Record where in `beleid/logcontrole.md`.
6. **Retention** (`[LOG-RETENTION]`, NEN039; proof pilot 9: a clean-up deleted old events but kept their seals, so every later check reported tampering). Never switch on the module's own clean-up (`NEN7513InzageLog.OpschonenAan` stays `false` in every environment): it deletes events, not seals. Build `SUB_LogKeten_Opschonen` (no user role), started by a scheduled event, marked `[LOG-RETENTION]`:
   - the boundary is now minus the retention period (`beleid/logcontrole.md`, a constant `<Module>.BewaartermijnDagen`);
   - retrieve the oldest seals in order, `(sort (Zorg.LogZegel.Volgnummer))` (ascending is the default; `microflow-view` shows no direction for it), at most 500 per batch, and stop at the first seal whose event is younger than the boundary: delete only from the head, never from the middle, so the remaining chain stays contiguous;
   - per batch, in one transaction: delete each seal together with its event (retrieve the event over `LogZegel_InzageEvent`), and create one checkpoint `LogKetenStart` marked `[LOG-CHAIN-CHECKPOINT]` (`Volgnummer` and `Hash` of the last deleted seal, `Grensdatum`, `VerwijderdOp`, `Aantal`, and `Zegel` = HMAC with `LogChainKey` over `Volgnummer|Hash|Grensdatum|Zegel of the previous checkpoint`), so nobody without the key can forge a later start point;
   - the checkpoint entity is append-only like the seals (no user role creates, changes or deletes it; the privacy officer reads it); keep every checkpoint;
   - log each run with `Log_Gebeurtenis` (count, boundary) and include the latest checkpoint in the daily anchor (step 5).
7. The tester opens `LogKeten_Controle` after the walk (status OK, seal count = event count) and checks that no user role can change a seal; then it starts the retention flow with a short period (`--const <Module>.BewaartermijnDagen=0` or a test button for the admin) and checks again: still OK, starting at the new checkpoint.

When to prefer an external store (`log_store=advanced-audit-trail` or `siem` with write-once retention): when the database administrators are not independent of the people being logged, for large organisations, or when the risk analysis asks for it. The external store is then the tamper-evident copy and NEN039 does not apply; keep the in-app log for the patient's right to know.

## The patient's right to know, and log review
Use the module's own pages; do not build a log overview yourself:
- `NEN7513InzageLog.Dossier_Overview`: "wie heeft dit dossier ingezien", searched per patient identifier and period, for the patient's request (privacy officer, module role `Reviewer`).
- `NEN7513InzageLog.Logcontrole_Overview`: samples and reviews for log control (8.16; module roles `Reviewer`, `Auditor`).
Put them in the privacy officer's navigation. **With field encryption** the log holds the blind index, and module 1.0's `Dossier_Overview` searches the identifier as typed and logs it in plain text: remove it with its button on `Logcontrole_Overview` (recipe in skill `field-encryption`, step 4: revoking its roles alone leaves CE0106/CE0557) and build the privacy officer's own lookup that hashes the entered BSN and logs only the hash (recipe: skill `field-encryption`, "Privacy officer's per-patient search"; NEN036 (h)). Module 1.1 will hash inside the module. If the spec demands an own page (other URL or layout), it shows `IdentificatorWeergave` (masked, `****1234`) and `Tijdstip` as date and time to the second (custom format `dd-MM-yyyy HH:mm:ss`, not the date-only default; NEN 7513 reconstructs a sequence of events), never `Identificator` (the full BSN), and it opens with a filter (patient identifier and period) instead of listing every event. A page outside the module that shows `InzageEvent.Identificator` is an NEN034 error: a full-BSN list of everyone's viewings is itself a new store of patient data that nobody needs.

## Done when
- Rules NEN009, NEN010, NEN012, NEN033, NEN034, NEN036 and NEN039 pass.
- The verify walk shows a new log entry after opening a patient, and one for a search; reading an own patient's content entity by guid from the console (`mx.data.get`) is refused.
- Every log view you build (inzage, role-change audit, emergency-access review) shows date and time to the second, and the app's texts and date formats follow the spec's language (skill `intent-spec`).
- `beleid/logcontrole.md` names who samples the log and how often (8.16): logging alone does not satisfy NEN 7513.
