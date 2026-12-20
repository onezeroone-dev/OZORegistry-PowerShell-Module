# Session log

Newest first. Use 3–6 lines per session.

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
