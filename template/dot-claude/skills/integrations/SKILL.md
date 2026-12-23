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

## NEN 7512 trust level
For each connection, record in `docs/integrations.md`: the parties, the data, the trust level NEN 7512 requires (how sure both sides must be of each other's identity) and how the authentication meets it. This is the evidence an auditor asks for.

Syntax and options: `mendix skills show mendix-integrations`.
