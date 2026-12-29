---
name: break-the-glass
description: Emergency access to a patient without a treatment relationship, with a reason, a time limit, logging and review afterwards. Use when building or changing emergency access ("noodtoegang", "break the glass").
---
# Emergency access (break-the-glass)

A professional may need a patient's data without a treatment relationship, in an emergency. NEN 7510 allows it when it is justified, limited in time, logged and checked afterwards.

## Flow
1. The professional searches a patient they have no relationship with and sees only identifying data (name, date of birth) through a non-persistent object built by the search microflow (the identity entity's read rule does not admit them yet).
   Every emergency lookup is logged, found or not (step 1a), and the user sees one neutral answer.
1a. **No BSN oracle.** A December 2026 proof app looked the patient up by BSN, logged nothing when none was found and said "Geen patiënt gevonden met dit BSN": any clinician could probe, unlogged, which BSNs are patients here. So the lookup microflow:
   - asks the reason before the lookup (or in the same form), not after a hit;
   - normalises the entered BSN and computes its blind index as the save does (skill `field-encryption`), and retrieves on `[BSNHash = $Hash]`;
   - logs the attempt before any decision on the result, in every outcome (found, not found, found but refused): `NEN7513InzageLog.Log_Zoekactie` with search terms `'Noodtoegang: zoeken op BSN'` plus the reason (never the BSN itself), the result as the patient's `BSNHash` or empty, and creates a `NoodtoegangPoging` (`Account`, `Tijdstip`, `GevraagdeIdentificator` = the HMAC of the entered BSN, or masked `****1234` without field encryption, `Gevonden`, `Reden`) that no user role may change or delete; the privacy officer reads it;
   - shows the same neutral message for "no such patient" and "no access" (for example "Geen toegang tot dit dossier mogelijk. Je poging is vastgelegd."), with no different wording, timing branch or page;
   - the daily review (step 6) also lists not-found attempts per user, so repeated probing stands out; where the risk analysis asks for it, a constant caps attempts per user per hour.
2. "Noodtoegang" asks for a reason: an enumeration (spoed, waarneming, overig) plus a mandatory text.
3. A microflow creates `Noodtoegang` (`Patient`, `Account`, `Reden`, `Toelichting`, `GestartOp`, `VerlooptOp` = now + the period in a constant, for example 12 hours).
4. It calls `NEN7513InzageLog.Log_Inzage` with authorisation protocol "noodtoegang" and the reason.
5. The read rule on the identity entity (skill `access-model-zorg`) admits the professional while `VerlooptOp` lies ahead; the `[DOSSIER-VIEW]` data-source microflows re-read the patient with entity access, so they show the content (as copies, logged) for that period too. Never add a read rule on a content entity for emergency access.
   Those `[DOSSIER-VIEW]` flows choose the protocol per view (proof pilot 10: one app logged every emergency view as `Behandelrelatie`, which kept it out of the privacy officer's emergency review): retrieve the active treatment relation first; with one, log `NEN7513InzageLog.ENUM_Autorisatieprotocol.Behandelrelatie`; without one (the patient is visible only through an unexpired `Noodtoegang`), log `ENUM_Autorisatieprotocol.Noodtoegang` with the `Noodtoegang` reason in `Toelichting`. The tester opens a patient through emergency access and checks the logged protocol.
6. A scheduled event lists the day's emergency accesses for the privacy officer, who records the review outcome on each `Noodtoegang` (`Beoordeling`, `BeoordeeldDoor`, `BeoordeeldOp`).

## Marking the flow
The microflow that grants emergency access must find a patient without a relationship, so it reads dossier data without entity access. Put `[BREAK-THE-GLASS]` in its documentation: the checks then accept it only when it logs the access and takes a reason (NEN012), and list it for review (NEN027). Keep it to one such microflow per app; it is tier critical.

## Rules
- No role may change or delete a `Noodtoegang` except the review fields, which only the privacy-officer role writes.
- The privacy officer reads `Noodtoegang` for review only: an XPath on the open or recent ones (`[Beoordeling = empty]` or `[GestartOp >= '[%BeginOfCurrentDay%] - 30 * [%DayLength%]']`) and read access on the review and reason fields, not on any other patient data; a read rule without XPath for a non-clinical role is NEN024 (c).
- The period is a constant, so the organisation sets it, not the developer.
- The acceptance tests cover: access granted with a reason, refused without one, gone after expiry, logged every time, and a lookup of a BSN that exists nowhere: logged (one `NoodtoegangPoging`/search event more), with the same message as a refused lookup.
- The checks cannot see whether a not-found branch logs, so the tester probes it (skill `verify`).
