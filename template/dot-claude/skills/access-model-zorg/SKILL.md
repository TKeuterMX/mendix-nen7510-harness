---
name: access-model-zorg
description: Design or change who may see patient data in this Mendix app - treatment relationship, roles, identity vs dossier content entities, entity access rules with XPath, strict mode, microflow entity access. Use before creating or changing any entity with patient data, a user role, an access rule or a microflow that reads patient data.
---
# Access model for healthcare (NEN 7510 8.3, 8.27)

A care professional sees a patient's data only while they have an active treatment relationship with that patient, or during logged emergency access (skill `break-the-glass`). Everything below makes that true in the model, so it holds for pages, microflows, the client API and services alike.

## Start from the business authorisation model
Who has a right to which data in care practice is a decision of the care organisation, not of the developer. It lives in `docs/autorisatiemodel.md` (multidisciplinary teams, replacement, on-call, referrals, representatives, minors, admin staff, shared treatment, emergency access, other organisations). Read it before you design roles. When a situation the spec needs is empty there, do not invent the rule: write it as an open question for the product owner. The technical role matrix (spec section 3) follows that model; a technically consistent model can still grant the wrong people access.

## Domain model (adapt names, keep the shape)
- `Patient`: the **identity entity**, only name, BSN, date of birth and the relations. Documentation `[NEN7513] [PATIENT-IDENTITY]`. BSN and date of birth are encrypted Strings (`[ENCRYPTED]`), the BSN with a blind index `BSNHash` (skill `field-encryption`, NEN036): read access decides who may see them, encryption protects them in a database backup.
- Every entity with dossier **content** (`Notitie`, `Meting`, `Uitslag`, `Verwijzing` ...) linked to `Patient`, marked `[NEN7513]` only. Put no content attribute on the identity entity (NEN033 checks the names).
- One non-persistent view entity per content entity a page shows (`NotitieWeergave`), marked `[NEN7513]` (skill `inzage-logging`).
- `Zorgverlener` linked 1-1 to `Administration.Account` (or your IdP user entity).
- `Behandelrelatie`: `Patient` *-1, `Zorgverlener` *-1, `Start`, `Einde` (optional). Decide "active" in the XPath on the dates, not with a stored `Actief` flag: a flag updated by a nightly job keeps access open for up to a day after the end date (found in testing).
- `Noodtoegang` (skill `break-the-glass`).

## Access rules
Two kinds of `[NEN7513]` entity, two kinds of rule. Choose per entity, explicitly, and write the choice in the role matrix:

| Entity | User roles get | Why |
|---|---|---|
| Identity (`[PATIENT-IDENTITY]`, decided by a person in `checks/dossier-entities.txt`) | one read rule with the treatment-relation XPath below | lists and search need it; the proof judged an identity-only read acceptable |
| Content (everything else that is persistent) | **no access rule at all** (NEN033); pages read copies via a `[DOSSIER-VIEW]` microflow | strict mode refuses client XPath retrieves but not reads by guid: with any read rule, even an XPath one, the user reads the rows from the browser console (`mx.data.get`) and no inzage event is written (proof data-API test, December 2026) |
| Non-persistent view entity | read-only, no XPath needed | no rows to read by id; filled only by the logging microflow |

Rules add up: one read rule without XPath shows every row, whatever the other rules say. So each role gets exactly one read rule on the identity entity, with this XPath:

```
[(Zorg.Behandelrelatie_Patient/Zorg.Behandelrelatie[Start <= '[%CurrentDateTime%]' and (Einde = empty or Einde > '[%CurrentDateTime%]')]
    /Zorg.Behandelrelatie_Zorgverlener/Zorg.Zorgverlener
    /Zorg.Zorgverlener_Account = '[%CurrentUser%]')
 or
 (Zorg.Noodtoegang_Patient/Zorg.Noodtoegang[VerlooptOp > '[%CurrentDateTime%]']
    /Zorg.Noodtoegang_Account = '[%CurrentUser%]')]
```

One outer predicate, the two paths in parentheses joined by `or`. Two bracketed predicates joined by `or` (`[...] or [...]`) fail `mendix app check` with CE7802 "unexpected text after the constraint" (review v0.3.5; the form above passes on Mendix 11.18 with security level production). With app security off, app check does not report access-rule XPath errors: check after `set-security-level!`.

- The data-source microflow re-reads the patient with entity access, so this same XPath decides access to the content too (skill `inzage-logging`). An XPath read rule on a content entity is not enough: it limits which rows, not whether the read is logged.
- Content is written through a callable save microflow (entity access on, re-reads the patient) that calls a non-callable sub-microflow; no user role gets write or create on a content entity. On the identity entity, grant write only on the members a role edits; create and delete only to roles that need them.
- No role reads `Behandelrelatie` or `Noodtoegang` of others, except a privacy-officer role for review, and that role reads only what review needs (proof pilot 9: both apps gave the privacy officer every row, free-text reasons included; NEN024 (c) warns): an XPath that limits the rows (`[Beoordeling = empty]`, a period), member access on the review fields only (who, when, patient reference, reason category; not the clinical free text unless the review needs it), or non-persistent copies built by a review flow that logs the view. The privacy officer never reads dossier content.
- Never put an `[ENCRYPTED]` attribute in an access-rule XPath (it never matches); use `BSNHash` or an association.
- Index every attribute and association used in these XPaths (single-attribute index per attribute: `Start`, `Einde`, `VerlooptOp`).
- Write the grants with the official CLI's security skill: `mendix skills show mendix-security` (`grant!`, `set-entity-access!`, `entity-access-view`). Read `entity-access-view` back after each change.

## Roles without a treatment relationship (desk, planning, secretariat)
A desk employee (balie) checks patients in, a planner moves appointments: they have no treatment relationship and must not get emergency access as a work-around. Give them **access by appointment** instead:
- Scope: patients with an appointment at the employee's own department (association from the employee to `Afdeling`) today, or in the planning window the spec names; XPath on the identity entity: `[Zorg.Afspraak_Patient/Zorg.Afspraak[Zorg.Afspraak_Afdeling/Zorg.Afdeling/Zorg.Afdeling_Medewerker/Zorg.Medewerker/Zorg.Medewerker_Account = '[%CurrentUser%]' and Datum >= '[%BeginOfCurrentDay%]' and Datum < '[%BeginOfTomorrow%]']]` (adapt names; the treatment relationship rule stays for clinicians).
- Minimal fields: a non-persistent view with name, date of birth and appointment time; no BSN unless the spec says why, never dossier content.
- Every list is logged: the data-source flow calls `Log_Zoekactie` with the patients it returns (skill `inzage-logging`; with a live source, step 9).
- In the role matrix (`docs/autorisatiemodel.md`, row "Administratieve medewerkers") and in the spec's access table, with the reason. Acceptance tests: the desk sees today's patients of its own department only; not yesterday's, not another department's, not by URL or by id (the tester's `tools/probe` shows reads by id per user).

## App security
- Security level Production, strict mode on, demo users off, anonymous access off (unless `keuzes.md` says yes, and then the anonymous role reads no `[NEN7513]` entity).
- Account management is its own role with its own module role, never `Administration.Administrator` and never clinical itself; a clinical role is granted only through an audited `[ROLE-GRANT]` flow that writes an append-only `[ROLE-AUDIT]` record (skill `user-lifecycle`, NEN037).
- Every microflow that a user role may run keeps `applyEntityAccess` on. A microflow without it runs as system and reads past the rules; if one is truly needed (a nightly job, the copy step of a `[DOSSIER-VIEW]` flow), give it no user role.

## Done when
- `checks/check.sh` passes (NEN001–NEN004, NEN012, NEN015, NEN033 and NEN037 cover this skill).
- The acceptance tests prove a professional without a relationship sees nothing, and one with an ended relationship sees nothing after the end date; reading an own patient's content by guid from the console is refused.
- Every situation in `docs/autorisatiemodel.md` that applies to this app maps to a role or rule, and has a test.
