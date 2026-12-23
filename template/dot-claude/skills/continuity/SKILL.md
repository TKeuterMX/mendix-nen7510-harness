---
name: continuity
description: Keep care going when the app is down or degraded - RTO/RPO from keuzes.md, a fallback per critical flow, a tested restore and a rollback plan per release. Use when building a flow that care depends on, before a release, and when planning backups or downtime.
---
# Continuity (NEN 7510 5.29, 5.30, 8.13, 8.14)

In healthcare, availability is a patient-safety risk: a care process that stops because the app is down is the risk every stakeholder names first. The organisation sets the targets (`rto`, `rpo` in `keuzes.md`); the app must make them reachable.

## Per critical flow (marked in the spec as "kritiek voor zorg")
- Write down the fallback in `docs/continuiteit.md`: what care does while the app is down (paper form, read-only export, another system), who switches, and how data entered during downtime is brought back.
- Provide a read-only or export path for the minimum data care needs (for example today's appointments or the current medication list), produced on a schedule to a location that stays reachable, with the same access restrictions.
- Avoid single points of failure in the flow: external calls get a timeout and a clear error, never an endless wait.

## Per release
- Rollback plan in the release record (`tools/evidence --rollback "<plan>"`): the previous version stays deployable, and data migrations are reversible or have a tested restore.
- Model changes that migrate data (renamed or removed attributes or entities) are tier critical.

## Periodically (frequency from the profile, see the ontwikkeldossier)
- Restore test: restore a backup to a non-production environment, check that the app starts and the data is complete, and record date, duration (compare with RTO), data loss (compare with RPO) and the person who did it in `docs/continuiteit.md`.
- On Mendix Cloud the backup schedule is fixed (nightly, retention up to one year); an RPO tighter than 24 hours needs extra measures, so record them or adjust the RPO.
