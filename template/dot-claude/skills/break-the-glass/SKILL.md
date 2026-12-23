---
name: break-the-glass
description: Emergency access to a patient without a treatment relationship, with a reason, a time limit, logging and review afterwards. Use when building or changing emergency access ("noodtoegang", "break the glass").
---
# Emergency access (break-the-glass)

A professional may need a patient's data without a treatment relationship, in an emergency. NEN 7510 allows it when it is justified, limited in time, logged and checked afterwards.

## Flow
1. The professional searches a patient they have no relationship with and sees only identifying data (name, date of birth) through a separate, minimal view entity or a non-persistent object.
2. "Noodtoegang" asks for a reason: an enumeration (spoed, waarneming, overig) plus a mandatory text.
3. A microflow creates `Noodtoegang` (`Patient`, `Account`, `Reden`, `Toelichting`, `GestartOp`, `VerlooptOp` = now + the period in a constant, for example 12 hours).
4. It calls `NEN7513InzageLog.Log_Inzage` with authorisation protocol "noodtoegang" and the reason.
5. The access rules (skill `access-model-zorg`) admit the professional while `VerlooptOp` lies ahead.
6. A scheduled event lists the day's emergency accesses for the privacy officer, who records the review outcome on each `Noodtoegang` (`Beoordeling`, `BeoordeeldDoor`, `BeoordeeldOp`).

## Rules
- No role may change or delete a `Noodtoegang` except the review fields, which only the privacy-officer role writes.
- The period is a constant, so the organisation sets it, not the developer.
- The acceptance tests cover: access granted with a reason, refused without one, gone after expiry, logged every time.
