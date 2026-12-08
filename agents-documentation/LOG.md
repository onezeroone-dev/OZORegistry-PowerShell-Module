# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-08

- Agents: consultant, Pshelly, Commela, PaulBlart, Lawra, Contesta
- Pshelly: Pester suite on TestRegistry with guard mocks; 1.1.0 fixes B1-B16
  (including wildcard data loss, B13), licence notices, UTF-8 manifest.
- PaulBlart: no critical/high; L2 (add, update, then remove), I4 fixed; M1
  (TOCTOU), L1, L3, L4 held with a pending-changes plan for the human.
- Contesta found 1.1.0 had made late-added values deletable (F1, fixed back
  to 1.0.1's behaviour), Unknown value kinds crashing (F2, fixed) and F3;
  final run Green and sound, 199 passed in both editions.

## 2026-12-04

- Agents: consultant, Pshelly
- Onboarding: Pshelly read the module and docs, ran PSScriptAnalyzer (1
  warning), and probed a throwaway HKCU key in pwsh 7 and 5.1 with fakes:
  `Convert-OZORegistryPath` not exported, `MultString` rejected, default
  value plus names throws, `-Type` ignored, lowercase paths fail. No tests.
- Created `agents-documentation/` and the onboarding plan; added the agent
  documentation pointer to the repo-root `CLAUDE.md`. No code or project
  docs changed.
