---
name: integrations
description: Publish or consume REST, OData or other services that carry patient data, with authentication, secrets per environment, NEN 7512 trust level and exchange logging. Use when adding or changing any published or consumed service.
---
# Integrations (NEN 7510 5.14, 8.9, 8.26; NEN 7512; NEN 7513 exchange events)

## Published services (REST, OData)
- Authentication is always on (rule NEN007). For patient data follow `rest_auth_patient_data` in `keuzes.md`:
  - `oauth`: OAuth 2.0 / OIDC client credentials (token from the IdP, scopes per operation);
  - `mtls`: mutual TLS with UZI or PKIoverheid certificates (set at the hosting layer; the app checks the client);
  - `basic-over-tls-with-reason`: HTTP basic with the user's own account, TLS only, and the reason in `docs/decisions/` (for example: the spec prescribes it for an internal link). Say in `docs/integrations.md` that this is weaker than `oauth`;
  - `none`: no published service carries patient data; do not add one without a new choice.
  Basic authentication for non-patient data only over TLS.
- One patient per call: an operation that returns patient data takes the patient as a path parameter (`patient/{bsn}`). No bulk or list operations on patient entities (NEN035); bulk exchange needs a NEN 7512 agreement and a person's decision.
- The microflow keeps `applyEntityAccess` on **and** puts the treatment relation in its retrieve explicitly, on the BSN's blind index (the BSN itself is encrypted, skill `field-encryption`): compute `$Hash` from the normalised `$bsn` like the save does, then `[BSNHash = $Hash][Zorg.Patient_Behandelrelatie/Zorg.Behandelrelatie/Zorg.Behandelrelatie_Account = '[%CurrentUser%]']` (NEN035). Entity access alone is invisible in review, and a sub-flow without it would leak.
- Each operation is allowed to the narrowest role.
- An operation that returns patient data calls `NEN7513InzageLog.Log_Uitwisseling` (receiving party, trace id; identifier `$P/BSNHash`), and decrypts the fields it returns only after that call (NEN036).

## File exports (Excel, CSV, PDF)
- A server-side microflow builds the file: retrieve with the explicit treatment-relation XPath (NEN035), log an exchange per patient (`Log_Uitwisseling`), never a grid's Excel/CSV button on dossier data (NEN020).
- The file is a `System.FileDocument` specialisation with `DeleteAfterDownload` set to true before the Download file action, so the copy is gone after the download (NEN035 warns otherwise). No user role reads or writes the export entity directly; the download goes through the microflow.

## Consumed services
- Endpoints, client ids and secrets are constants without a default value, set per environment in the Mendix Portal or your deployment pipeline (rule NEN008). Never in code, never in the model's default value, never in a prompt.
- TLS only; for healthcare parties prefer mutual TLS with UZI or PKIoverheid certificates.

## NEN 7512 trust level and the exchange dossier
- For each connection, add a line to `docs/integrations.md`: the parties, the data, the trust level, the authentication and the exchange logging.
- For each connection that exchanges health data with another organisation, also fill a block in `docs/uitwisseldossier.md` (12 items: purpose, parties, data, legal basis, identity assurance, authorisation, integrity, availability, logging, incident handling, supplier duties, termination).
- You can draft the technical items (authentication, logging, integrity, availability). Purpose, legal basis, the trust level and the agreements with the other party are decisions for people: leave them as open questions for the product owner and the privacy officer, do not fill them in yourself.
- Be honest about what this is: guidance for secure integrations. It is not a validated NEN 7512 implementation; the trust requirements and the evidence still need independent validation.

Syntax and options: `mendix skills show mendix-integrations`.
