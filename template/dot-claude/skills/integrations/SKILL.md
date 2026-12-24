---
name: integrations
description: Publish or consume REST, OData or other services that carry patient data, with authentication, secrets per environment, NEN 7512 trust level and exchange logging. Use when adding or changing any published or consumed service.
---
# Integrations (NEN 7510 5.14, 8.9, 8.26; NEN 7512; NEN 7513 exchange events)

## Published services (REST, OData)
- Authentication is always on (rule NEN007). For patient data use OAuth 2.0 / OIDC client credentials or mutual TLS; basic authentication only for non-patient data and only over TLS.
- Each operation is allowed to the narrowest role, and its microflow keeps `applyEntityAccess` on.
- An operation that returns patient data calls `NEN7513InzageLog.Log_Uitwisseling` (receiving party, trace id).

## Consumed services
- Endpoints, client ids and secrets are constants without a default value, set per environment in the Mendix Portal or your deployment pipeline (rule NEN008). Never in code, never in the model's default value, never in a prompt.
- TLS only; for healthcare parties prefer mutual TLS with UZI or PKIoverheid certificates.

## NEN 7512 trust level and the exchange dossier
- For each connection, add a line to `docs/integrations.md`: the parties, the data, the trust level, the authentication and the exchange logging.
- For each connection that exchanges health data with another organisation, also fill a block in `docs/uitwisseldossier.md` (12 items: purpose, parties, data, legal basis, identity assurance, authorisation, integrity, availability, logging, incident handling, supplier duties, termination).
- You can draft the technical items (authentication, logging, integrity, availability). Purpose, legal basis, the trust level and the agreements with the other party are decisions for people: leave them as open questions for the product owner and the privacy officer, do not fill them in yourself.
- Be honest about what this is: guidance for secure integrations. It is not a validated NEN 7512 implementation; the trust requirements and the evidence still need independent validation.

Syntax and options: `mendix skills show mendix-integrations`.
