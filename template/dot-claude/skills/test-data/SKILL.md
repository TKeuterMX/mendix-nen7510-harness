---
name: test-data
description: Create synthetic patients and dossier data for development, tests and demos. Use whenever the app, a test or a demo needs patient-like data, and never use or copy production data instead.
---
# Synthetic test data (NEN 7510 8.33, 5.34)

Test and acceptance environments hold synthetic data only. A copy of production needs production-level security and explicit approval, and conflicts with the purpose limitation of the GDPR; this harness does not support it.

## How
- Put generators in a separate module `TestData` (excluded from production through a constant check, or removed before release), never in the customer's own modules.
- BSN: generate exactly 9-digit numbers (keep leading digits; store as String, never Integer) that start with 999 and pass the elfproef (the weighted sum 9..2 of the first eight digits minus the last digit is divisible by 11). Numbers starting with 999 are reserved for testing, and the bsn-guard hook and `checks/bsn-scan.py` let them through.
- Names, addresses, dates: from fixed Dutch lists in the generator, combined at random, with dates relative to today so the data stays current.
- Diagnoses and notes: plain invented text, no real case descriptions.
- Seed per scenario (a handful of patients with and without treatment relationships, one emergency access) so the acceptance tests and the verify walk have known data.

## Check it
After seeding, retrieve a few patients and check the BSN length (9) and the elfproef in the verify walk; a wrong test BSN hides bugs in validation and search.

## Never
- Import a production export, even "anonymised", without written approval of the privacy officer recorded in `docs/decisions/`.
- Paste real records into a prompt to "make the data realistic".
