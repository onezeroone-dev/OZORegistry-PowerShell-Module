# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-21 (consultant: Contesta's 1.2.0 audit; the human's answers D9, D10)

- Agents: the consultant, Contesta, Pshelly (her entry below).
- Contesta at 99660ad: 244 passed in 7 and 5.1, Green but hollow in places. Killed: C1 C2 C3 C5 C8 C10 C11 C12 R6b R7b N2 D1 D2 D3 D4 W2 W4 W5 A1 A2 (AST), A3 `'SetValue'` and A4 `.Invoke` (behavioural only; AST missed them). Survived: C6 empty name, C7 remove failure True, C9 update message, R1/R2 readValues refresh, R3b/R4b readNames upkeep, C4/N4 kind ignored; equivalent or unreachable R5b N1b N3 N5 W3. Pshelly's later tests kill R1 R2 R4a R4b C6 C7 C9 (her entry).
- Probe P5 (opt-in `-WhatIf` on a missing key cleared the staged change, so a following real run wrote nothing) led the human to D10.
- The human answered every open question (D9, D10); 1.3.0 items are M7.

## 2026-12-21 (1.2.0: D9 HKCU elevation, D10 -WhatIf and kind, Contesta's tests)

- Agents: Pshelly. HKCU writes no longer need elevation (both paths, every spelling; other hives still do). Opt-in only: `-WhatIf` returns True and keeps the staged changes (wrappers now return whether they wrote; a declined change stays pending), and every conflict-check comparison includes the kind. A change skipped because the key was deleted now says so.
- Added Contesta's missing tests (T1, T2, C6, C7, C9, cross-mode readNames, P2, P2b, P6, P7) and hardened the AST coverage test (quoted members, `.Invoke`, computed names).
- 277 tests, exit 0, in pwsh 7.6.11 and 5.1.26100; PSScriptAnalyzer 1.25.0 clean. 16 new tests fail on 99660ad; mutants R1, R2, R4a, R4b, C6, C7, C9, case-sensitive kind, all-hives exemption, declined-as-applied and three AST mutants killed. Uncommitted.

## 2026-12-21 (1.2.0 build: PendingChangesOnly)

- Agents: Pshelly. The human chose way forward A (D8) after the first run's checkpoint.
- Built the opt-in (`-PendingChangesOnly`, one handle, conflict check, L1/L3 fixed there) behind private `SupportsShouldProcess` .NET wrappers; the default `ProcessChanges()` is untouched (only a two-line dispatch at its top).
- Guard mocks now call the real cmdlets in the module's session state, so `-WhatIf` reaches them (the old guards dropped it); the four wrappers are guarded; the AST coverage test now allows .NET calls only in guarded wrappers.
- 244 tests, exit 0, in pwsh 7.6.11 and 5.1.26100 (Pester 6.2.0); PSScriptAnalyzer 1.25.0 clean. 43 new tests fail on HEAD; mutants (dispatch removed, guards dropping `-WhatIf`, wrappers ignoring `ShouldProcess`) killed. Uncommitted.

## 2026-12-19 (README credit: Claude only)

Agents: the consultant, Commela (README edit), Lawra (wording review).
- Acknowledgements in the root README now credits Claude (Anthropic) and Claude Code only,
  not individual agents (the human's decision; wording rules in Orchestrator
  `claude/agents/commela.md`). Contributors below stays the internal record.
- Documentation only; no tests run. Before a release, check the credit's versions
  ("Version N was" versus "and later") still match.

## 2026-12-08 (release 1.1.0)

- Agents: consultant
- Working-tree line endings fixed (17 files LF or mixed on disk; index already LF; re-checked out as CRLF, nothing to commit).
- merge-release: PR #3 squash-merged as `3de0a26`; release v1.1.0 at https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.1.0. `development` rebuilt from `main`. The human published 1.1.0 to the Gallery; the consultant verified it (`-VerifyOnly`: Verified; Verified-Upgrade check with dependencies: 0 failures).

## 2026-12-08 (night, docs only)

- Agents: consultant
- `Documentation/Verified-Upgrade.md` updated from the shared copy (`~/Git/Orchestrator/claude/knowledge/verified-module-upgrade-public.md`): it now also pins OZO 1.9.0's unsigned `OZO.psd1` (SHA-256 6E8CCD72...663E). OZO 1.9.1, OZOLogger 1.2.1 and OZOAD 1.1.1 were republished fully signed the same night (OZO-Publish-PowerShell's LOG). Docs only; no test run needed. This repo's next merge-release publishes with OZO-Publish-PowerShell 2.0.0.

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
