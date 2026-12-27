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
   - calls `NEN7513InzageLog.Log_Inzage` once for that patient (error handling Rollback, so no log means no data); `Toelichting` names what was viewed ("Notities"), never the patient's name or BSN (those are in the identifier fields already);
   - calls a sub-microflow (`SUB_NotitieWeergave_Maak`) with **no user role and entity access off** that retrieves the content over the patient and copies it into view objects;
   - has `[DOSSIER-VIEW]` in its documentation. NEN012 accepts its sub-microflow only when the marked flow applies entity access, logs and returns a non-persistent entity.
4. The page uses that microflow as its data source (list view, Data grid 2, or a data view on a `DossierWeergave` with associated copies). Never a database or XPath source on a `[NEN7513]` entity (NEN009).
5. Edits go the same way: the page edits a non-persistent copy, a callable save microflow (entity access on) re-checks the patient and calls a non-callable sub-microflow that writes the content entity.
6. A search microflow calls `NEN7513InzageLog.Log_Zoekactie` with the search terms and the patients in the result.
7. A service that sends patient data calls `NEN7513InzageLog.Log_Uitwisseling` with the receiving party and trace id.
8. Logging happens in microflows only, never in nanoflows or JavaScript: the client could skip it.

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
      (l1 create W Zorg.NotitieWeergave (set Zorg.NotitieWeergave.Datum "$N/Datum") (set Zorg.NotitieWeergave.Tekst "$N/Tekst"))
      (l2 change-list Lijst add "$W"))
   (4 end "$Lijst")))
(create-microflow! 'Zorg '(microflow DS_Notitie_Patient
   (parameter Patient Zorg.Patient) (returns (list Zorg.NotitieWeergave))
   (1 retrieve P (from Zorg.Patient) (where "[id = $Patient]") (first))
   (2 decision "$P != empty" (true 3) (false 6) (caption "Behandelrelatie?"))
   (3 call NEN7513InzageLog.Log_Inzage (IdentificatorType "'BSN'") (Identificator "$P/BSN")
      (Autorisatieprotocol "NEN7513InzageLog.ENUM_Autorisatieprotocol.Behandelrelatie") (Toelichting "'Notities'"))
   (4 call Zorg.SUB_NotitieWeergave_Maak (Patient "$P") (result L))
   (5 end "$L")
   (6 create-list Leeg Zorg.NotitieWeergave)
   (7 end "$Leeg")))
(set-documentation! 'Zorg.DS_Notitie_Patient "Notities als kopie, logt de inzage. [DOSSIER-VIEW]")
(transform! 'Zorg.DS_Notitie_Patient (lambda (root) (with root 'applyEntityAccess #t)))
(allow! 'Zorg.DS_Notitie_Patient 'Zorg.Zorgverlener)
```
Then point the page's list at it: `(microflow-source 'Zorg.DS_Notitie_Patient '(Patient (page-parameter Patient)))`. Read back `entity-access-view` for the content entity (no rule for user roles) and `microflow-view` for both flows.

Install the module first if the app does not have it: the harness put the package in `vendor/modules/NEN7513InzageLog.mpk`; import it with the official CLI (`mendix skills show mendix-modules`, `import-module!`), then give the privacy-officer user role the module roles `Reviewer` and `Auditor`. Its README lists the microflow parameters.

If you cannot use the module, model the event yourself with these fields (NEN 7513 mandatory fields): event code (access / search / exchange), action code (read, create, update, delete), date and time, user id, user role, patient identifier type and identifier, authorisation protocol, source system; and when they apply: treatment-relationship protocol, consent profile, responsible user, search query.

## Where the log goes (keuzes.md, `log_store`)
- `app-entity`: the module stores events append-only. No user role may write or delete them; only a privacy-officer role reads them.
- `advanced-audit-trail`: the module commits the event object, and Advanced Audit Trail (paid Mendix add-on) keeps it unchangeable in Kafka/OpenSearch.
- `siem`: the module forwards each event to the SIEM endpoint configured in constants (no default values).

## The patient's right to know, and log review
Use the module's own pages; do not build a log overview yourself:
- `NEN7513InzageLog.Dossier_Overview`: "wie heeft dit dossier ingezien", searched per patient identifier and period, for the patient's request (privacy officer, module role `Reviewer`).
- `NEN7513InzageLog.Logcontrole_Overview`: samples and reviews for log control (8.16; module roles `Reviewer`, `Auditor`).
Put them in the privacy officer's navigation. If the spec demands an own page (other URL or layout), it shows `IdentificatorWeergave` (masked, `****1234`) and `Tijdstip`, never `Identificator` (the full BSN), and it opens with a filter (patient identifier and period) instead of listing every event. A page outside the module that shows `InzageEvent.Identificator` is an NEN034 error: a full-BSN list of everyone's viewings is itself a new store of patient data that nobody needs.

## Done when
- Rules NEN009, NEN010, NEN012, NEN033 and NEN034 pass.
- The verify walk shows a new log entry after opening a patient, and one for a search; reading an own patient's content entity by guid from the console (`mx.data.get`) is refused.
- `beleid/logcontrole.md` names who samples the log and how often (8.16): logging alone does not satisfy NEN 7513.
