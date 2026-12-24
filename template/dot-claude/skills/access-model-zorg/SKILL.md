---
name: access-model-zorg
description: Design or change who may see patient data in this Mendix app - treatment relationship, roles, entity access rules with XPath, strict mode, microflow entity access. Use before creating or changing any entity with patient data, a user role, an access rule or a microflow that reads patient data.
---
# Access model for healthcare (NEN 7510 8.3, 8.27)

A care professional sees a patient's data only while they have an active treatment relationship with that patient, or during logged emergency access (skill `break-the-glass`). Everything below makes that true in the model, so it holds for pages, microflows, the client API and services alike.

## Start from the business authorisation model
Who has a right to which data in care practice is a decision of the care organisation, not of the developer. It lives in `docs/autorisatiemodel.md` (multidisciplinary teams, replacement, on-call, referrals, representatives, minors, admin staff, shared treatment, emergency access, other organisations). Read it before you design roles. When a situation the spec needs is empty there, do not invent the rule: write it as an open question for the product owner. The technical role matrix (spec section 3) follows that model; a technically consistent model can still grant the wrong people access.

## Domain model (adapt names, keep the shape)
- `Patient` (documentation contains `[NEN7513]`), and every entity that holds dossier content (`Notitie`, `Meting`, `Verwijzing` ...) linked to `Patient`, each marked `[NEN7513]`.
- `Zorgverlener` linked 1-1 to `Administration.Account` (or your IdP user entity).
- `Behandelrelatie`: `Patient` *-1, `Zorgverlener` *-1, `Start`, `Einde` (optional). Decide "active" in the XPath on the dates, not with a stored `Actief` flag: a flag updated by a nightly job keeps access open for up to a day after the end date (found in testing).
- `Noodtoegang` (skill `break-the-glass`).

## Access rules
Rules add up: one read rule without XPath shows every row, whatever the other rules say. So each role gets exactly one read rule on a `[NEN7513]` entity, with this XPath (shown for `Patient`; for dossier entities prefix the path to `Patient`):

```
[Zorg.Behandelrelatie_Patient/Zorg.Behandelrelatie[Start <= '[%CurrentDateTime%]' and (Einde = empty or Einde > '[%CurrentDateTime%]')]
   /Zorg.Behandelrelatie_Zorgverlener/Zorg.Zorgverlener
   /Zorg.Zorgverlener_Account = '[%CurrentUser%]']
or
[Zorg.Noodtoegang_Patient/Zorg.Noodtoegang[VerlooptOp > '[%CurrentDateTime%]']
   /Zorg.Noodtoegang_Account = '[%CurrentUser%]']
```

- Grant write only on the members a role edits; create and delete only to roles that need them.
- No role reads `Behandelrelatie` or `Noodtoegang` of others, except a privacy-officer role for review.
- Index every attribute and association used in these XPaths (single-attribute index per attribute: `Start`, `Einde`, `VerlooptOp`).
- Write the grants with the official CLI's security skill: `mendix skills show mendix-security` (`grant!`, `set-entity-access!`, `entity-access-view`). Read `entity-access-view` back after each change.

## App security
- Security level Production, strict mode on, demo users off, anonymous access off (unless `keuzes.md` says yes, and then the anonymous role reads no `[NEN7513]` entity).
- Every microflow that a user role may run keeps `applyEntityAccess` on. A microflow without it runs as system and reads past the rules; if one is truly needed (a nightly job), give it no user role.

## Done when
- `checks/check.sh` passes (NEN001–NEN004, NEN012 cover this skill).
- The acceptance tests prove a professional without a relationship sees nothing, and one with an ended relationship sees nothing after the end date.
- Every situation in `docs/autorisatiemodel.md` that applies to this app maps to a role or rule, and has a test.
