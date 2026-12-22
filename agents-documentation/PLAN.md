# Plan

## Goal

OZORegistry is well understood by the agents, its confirmed bugs are fixed
with regression tests and without breaking existing callers, it never
changes registry values the caller didn't ask it to, its comments and docs
follow the OZO house style, and it has a Pester suite on `TestRegistry:`
that runs in pwsh 7 and Windows PowerShell 5.1.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Understand the project** (2026-12-08): the staging model and
  every function's failure modes are pinned by tests; KNOWLEDGE.md. Plan:
  [plans/ozoregistry-powershell-module-onboarding-plan-1.md](plans/ozoregistry-powershell-module-onboarding-plan-1.md)
- [x] **M2: Initial code review** (2026-12-08): B1-B16 fixed under the
  consultant's broken-to-correct rule (D3); PaulBlart's review (D5) and
  Contesta's audits (D6) fixed; behaviour changes held for the human.
- [x] **M3: Comments and documentation pass with Commela** (2026-12-08):
  help, Documentation pages, README, Verified-Upgrade page; Lawra passed.
- [x] **M4: Automated test suite** (2026-12-08): 199 Pester tests on
  TestRegistry, guarded; Contesta Green and sound.
- [x] **M5: Release 1.1.0** (2026-12-08): merged and released on GitHub;
  Gallery publish by the human.
- [x] **M6: Pending-changes redesign (1.2.0)**: done 2026-12-21, released v1.2.0 and on the Gallery, verified (LOG.md). M1 remainder, L1, L3; plan
  [plans/ozoregistry-powershell-module-pending-changes-plan-1.md](plans/ozoregistry-powershell-module-pending-changes-plan-1.md)
  approved by the human 2026-12-21: option (b), conflict check included (D7);
  way forward A (D8). Built by Pshelly 2026-12-21 (244 tests green in 7 and
  5.1). Contesta's audit 2026-12-21: Green but hollow in places. The human's
  answers (D9, D10) and her missing tests built by Pshelly the same day: 277
  tests green in 7 and 5.1. The `-Confirm` declined-key fix (D10) and
  Contesta's rerun 2026-12-21: Green and sound; her three missing tests
  added the same day (285 tests, both editions). Commela's docs and the
  GPL-3.0-only switch, PaulBlart's and Lawra's reviews, and the review fixes
  (D11) 2026-12-21: Contesta's final run Green and sound, 301 tests, both
  editions. Next: merge-release and the Gallery publish.
- [ ] **M7: 1.3.0 behaviour fixes** (D9): honour `-Type` when passed (D2),
  "Name not found in Key" from `ReturnKeyNameType`, Information log for a
  key that doesn't exist yet, `SupportsShouldProcess` on
  `Write-OZORegistryKeyNameValue`.

## Plan variants

| Plan file | Status | Notes |
|---|---|---|
| `plans/ozoregistry-powershell-module-onboarding-plan-1.md` | Done 2026-12-08 | Onboarding plan written by Pshelly, 2026-12-04 |
| `plans/ozoregistry-powershell-module-pending-changes-plan-1.md` | Done 2026-12-21 (v1.2.0) | Written by Pshelly, 2026-12-08; option (b), conflict check included (D7); way forward A (D8) |
