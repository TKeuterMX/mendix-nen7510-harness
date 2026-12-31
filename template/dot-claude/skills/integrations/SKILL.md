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
- One patient per call, identified by an **opaque reference**, never by the BSN in the URL: `patient/{patientRef}`, where `PatientRef` is a random UUID String attribute on the identity entity (indexed, set once in the create flow, never the Mendix object id and never derived from the BSN). Paths and query strings end up in access logs, proxies, monitoring and browser history, outside the field encryption and outside the NEN 7513 log; a BSN there undoes both (NEN035, NEN036). The receiver gets the reference through the agreed exchange (for example in the referral or a lookup the receiver is authorised for), recorded in `docs/uitwisseldossier.md`. No bulk or list operations on patient entities (NEN035); bulk exchange needs a NEN 7512 agreement and a person's decision.
- **When the receiver's contract requires the BSN** (for example an interface spec that prescribes `patient/{bsn}`): put the BSN in the body of a `POST` (never in the path or query), only over mutual TLS with the receiver's UZI or PKIoverheid certificate, normalise it and compute the blind index at once, retrieve on `BSNHash`, and log the exchange with the HMAC (`IdentificatorType 'BSN-HMAC'`, `Identificator $Hash`), never the number. Write a decision note in `docs/decisions/` (contract reference, why the opaque reference is not possible, the mitigations: request-body logging off at proxy and APM, mTLS-only route) and leave the approval as an open question for the privacy officer in `docs/open-besluiten.md`. If the contract insists on the BSN in the path, that is a residual risk for the privacy officer to accept in `docs/risicoanalyse.md`, never an agent decision; build the opaque or POST variant until then.
- The microflow keeps `applyEntityAccess` on **and** puts the treatment relation in its retrieve explicitly (NEN035): `[PatientRef = $patientRef][Zorg.Patient_Behandelrelatie/Zorg.Behandelrelatie/Zorg.Behandelrelatie_Account = '[%CurrentUser%]']`, or, in the contract-BSN variant, `[BSNHash = $Hash]` with the same relation path (the BSN itself is encrypted, skill `field-encryption`). Entity access alone is invisible in review, and a sub-flow without it would leak.
- Each operation is allowed to the narrowest role.
- The generated documentation (`/rest-doc/`, `/api-doc/`, `/odata-doc/`, `/ws-doc/`) answers without a login and names every service and operation. Close these paths in every environment except local (Mendix Cloud: path-based access restriction "deny all" on each path; elsewhere the reverse proxy), and record it in the release checklist. `tools/probe` lists which are open (balie-app, v0.3.8: `/rest-doc/` named `NEN7513Reviews`).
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
