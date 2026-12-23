---
name: intent-spec
description: Turn a request into docs/intent.md (what and why) and, once a person accepts it, docs/spec.md with security, privacy and NEN 7513 requirements and acceptance tests. Use at the start of every new feature or change of tier routine or critical.
---
# Intent and spec (NEN 7510 5.8, 8.26)

People own the intent; the agent drafts. Security and privacy requirements are written before the build, so the acceptance tests can check them (8.26).

## 1. Intent (`docs/intent.md`, one per change)
Who needs what and why, in the user's words; what is out of scope; the risk tier from `REVIEW.md`. Stop and ask a person to accept or close it.

## 2. Spec (`docs/spec.md`), only after the intent is accepted
Sections, all mandatory (write "n.v.t." with a reason when a section does not apply):
1. **Functional**: the flows, step by step.
2. **Data**: new or changed entities; which ones hold patient data (mark them `[NEN7513]`).
3. **Access**: a matrix of user roles × entities with create/read/write/delete and the XPath scope (skill `access-model-zorg`).
4. **Logging (NEN 7513)**: which actions log an inzage, search or exchange event (skill `inzage-logging`).
5. **Privacy**: data categories, purpose, retention, and whether the DPIA needs an update (ask the privacy officer).
6. **Integrations**: services published or consumed, authentication, NEN 7512 trust level (skill `integrations`).
7. **Acceptance tests**: Given/When/Then, including the negative security cases (no relationship → no access; ended relationship → no access; emergency access → logged).
8. **Risk tier** and the reviewers it needs.

A person signs off the spec. Then a person (or the agent, on request) writes the acceptance tests into `tests/acceptance/` and commits them; from then on the agent may not edit them (deny rule), so it cannot make a failing test pass by changing the test.
