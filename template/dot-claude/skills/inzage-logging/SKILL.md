---
name: inzage-logging
description: Log who viewed, searched or exchanged which patient's data (NEN 7513). Use when a page, microflow or service shows, searches or sends data of an entity marked [NEN7513], or when building the "who viewed my record" overview.
---
# Inzage logging (NEN 7513, NEN 7510 8.15)

NEN 7513 requires a record of every access to a patient's data: viewing, searching and, since 2024, exchanging. Mendix has no event on reading data, and the Audit Trail modules (also Advanced Audit Trail) log only changes. So the app logs on the server, in the microflows that hand dossier data to a user.

## The pattern
1. Pages never read a `[NEN7513]` entity with a database or XPath data source (rule NEN009). They use a microflow data source.
2. That microflow retrieves the data (with entity access), then calls `NEN7513InzageLog.Log_Inzage` once per patient per page open, not once per object.
3. A search microflow calls `NEN7513InzageLog.Log_Zoekactie` with the search terms and the patients in the result.
4. A service that sends patient data calls `NEN7513InzageLog.Log_Uitwisseling` with the receiving party and trace id.
5. Logging happens in microflows only, never in nanoflows or JavaScript: the client could skip it.

Install the module first if the app does not have it: the harness put the package in `vendor/modules/NEN7513InzageLog.mpk`; import it with the official CLI (`mendix skills show mendix-modules`, `import-module!`), then give the privacy-officer user role the module roles `Reviewer` and `Auditor`. Its README lists the microflow parameters.

If you cannot use the module, model the event yourself with these fields (NEN 7513 mandatory fields): event code (access / search / exchange), action code (read, create, update, delete), date and time, user id, user role, patient identifier type and identifier, authorisation protocol, source system; and when they apply: treatment-relationship protocol, consent profile, responsible user, search query.

## Where the log goes (keuzes.md, `log_store`)
- `app-entity`: the module stores events append-only. No user role may write or delete them; only a privacy-officer role reads them.
- `advanced-audit-trail`: the module commits the event object, and Advanced Audit Trail (paid Mendix add-on) keeps it unchangeable in Kafka/OpenSearch.
- `siem`: the module forwards each event to the SIEM endpoint configured in constants (no default values).

## The patient's right to know
Build the overview "wie heeft mijn dossier ingezien" for the privacy officer, filtered per patient, so the organisation can answer a patient's request.

## Done when
- Rules NEN009 and NEN010 pass.
- The verify walk shows a new log entry after opening a patient, and one for a search.
- `beleid/logcontrole.md` names who samples the log and how often (8.16): logging alone does not satisfy NEN 7513.
