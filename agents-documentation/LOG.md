# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-21 (consultant: merge-release 1.2.0, Gallery publish verified)

- Agents: consultant only.
- Squash-merged PR #4 into `main` (merge commit `823344c`); released v1.2.0, "Version 1.2.0": https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.2.0. Tag checked against GitHub's. `development` rebuilt from `main`.
- Pre-merge: 301 tests passed in pwsh 7 (consultant re-run, matching Contesta's); SECURITY.md, private reporting and immutable releases on. The human published to the Gallery (OZO-Publish-PowerShell v2.1.1, JSON `Version` 1.2.0 in `fc6d768`). Verified: `-VerifyOnly` said Verified (17 files; `LICENSE` unsigned, as expected); the Verified-Upgrade step 1 check over `Save-Module` passed every row (OZORegistry 1.2.0, OZO 1.9.1, OZOLogger 1.2.1); the packaged `LICENSE` is byte-identical to the tag and, with LF line endings, hashes to the pinned GPL-3.0 value. `Install-Module` wasn't run (it would install into the human's profile); `Save-Module` covers the same package.

## 2026-12-21 (consultant session: 1.2.0 docs, reviews, review fixes; ready to release)

- Agents: consultant, Commela (twice), Pshelly (three jobs), Contesta (two runs), PaulBlart, Lawra.
- Commela: 1.2.0 docs and the GPL-3.0-only switch (LICENSE from the Internet Archive capture, hash-checked; gnu.org timed out); found the deleted-key re-creation bug (entry below). Later the review-fix docs (M1, L1, I2, L2, Trademarks).
- PaulBlart: no critical or high (KNOWLEDGE.md, "Security review of 1.2.0"). Lawra: licence switch clean. The human: N1 keep, L2 refuse on opt-in, `LicenseUri` on main (D11).
- Contesta's final run: Green and sound, 301 tests, both editions, PSSA no findings; "/" mutants L2a (block removed), L2b (`\` instead of `/`), L2c (adds only), L2d (`keyExists` False only), L2e (logs but returns True) all killed in 7 and 5.1. `-Confirm` on a caller's function doesn't reach `ProcessChanges()`: Verified.

## 2026-12-21 (Pshelly: deleted-key re-creation fix; Contesta re-audit; N1 pinned)

- Agents: Pshelly (twice), Contesta. Bug: on the opt-in path, after the "deleted" False, the failure branch reread `keyExists` as False, so a second `ProcessChanges()` re-created the key and wrote the adds (M1). Fix, psm1:842: `If ($this.ReadKey() -eq $true) { $this.keyExists = $true }` (never True to False there). Default path untouched.
- Four tests (`OZORegistryKey.Tests.ps1`, context "PendingChangesOnly: other processes' changes (M1)"): second call after the deleted False refuses again; an add after a skipped update to a deleted key refuses; a key the object created and another process then deleted is refused; a key created by another process after a `-WhatIf`-declined creation is written into. On the unfixed code (pwsh 7): 287 passed, 2 failed (the first two). Mutant `$null = $this.ReadKey()` at :842: 2 failed (the third, and the existing -Confirm Yes-key test).
- Contesta's re-audit: Green and sound, 289/289 in both editions; K1-K4 (mutants of psm1:842) all killed in pwsh 7 and 5.1 (these K1-K4 aren't the earlier K2/K3 kind mutants): K1 `$this.keyExists = $this.ReadKey()` (the old line) exit 2, by the two D9 "called again" / "added after an update skipped" tests; K2 `$null = $this.ReadKey()` exit 2, by "self-created key ... partly failed run" and the `-Confirm` "Yes to creating the key" test; K3 `$null = $this.ReadKey(); $this.keyExists = $true` exit 3, by the `-WhatIf`-declined test and two D10 tests; K4 `...; $this.keyExists = $false` exit 6, by three new and three D10 tests. The old line fails in 5.1 too.
- N1 (the human: keep, pin, reword): a removal from a deleted key succeeds (True), the run rereads (`keyExists` False), and a later add creates the key; pinned by a test. Docs and help now say the object "last read" the key "when you got it, or at the end of a successful `ProcessChanges()`" (README, OZORegistryKey.md, Get-OZORegistryKey.md, psm1 help, CHANGELOG). `Module.Tests.ps1`: LICENSE line 2 is "Version 3, 29 June 2007" and its SHA-256 with LF endings is gnu.org's (fails on the GPL-2.0 LICENSE); the psm1 notice names sections 15 and 16 and the GPL-3.0 URL.
- 292 tests, exit 0, in pwsh 7.6.11 and 5.1.26100; PSScriptAnalyzer 1.25.0: 0 findings. Uncommitted.
- Later (Pshelly, PaulBlart L2, the human's decision): the opt-in path refuses a key path containing "/" (Error at psm1:762, False, no handle, staged changes kept; default path and Get-time reads unchanged; psm1:842 is now :847). 9 tests in context "PendingChangesOnly: a / in the key path (PaulBlart L2)": 6 fail on the code without the check in both editions (exit 6), plus a default-path pin and the I1 `HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\x` pin (mocked writes). 301 tests, exit 0, in pwsh 7.6.11 and 5.1.26100; PSScriptAnalyzer 1.25.0: 0 findings. Uncommitted.

## 2026-12-21 (consultant session: -Confirm fix, audit, missing tests)

- Agents: consultant, Pshelly (twice), Contesta.
- Pshelly fixed the D10 `-Confirm` declined-key bug in `Set-OZORegistryKeyHandleValue` (null handle: no write, no value prompt, `-WhatIf` still reports, returns False = Declined); 282 tests both editions. Contesta's rerun and audit of v1.1.0..working tree: Green and sound; mutants W1, H1 survived, W5 equivalent. Pshelly added the three missing tests (285).
- General knowledge to `claude/knowledge/powershell-pitfalls.md` (Pester): class modules imported in a second runspace break 5.1 mocks; a host-less runspace proves "never prompts" and drops What-if lines (capture those in a child process).
- Line endings of DECISIONS.md and STATUS.md set to CRLF in the working tree (were LF; `.gitattributes` says CRLF).

## 2026-12-21 (Pshelly: the three tests from Contesta's second audit)

- Agents: Pshelly. Tests only, no module change. `OZORegistryKey.Tests.ps1`: a `-WhatIf` test that runs a copy of `Set-OZORegistryKeyHandleValue` (from the module's AST) with a null handle in a child process of the same edition and asserts its "What if: ... Set Property" line and False (kills W1); two refusal rows for `HKLM:\SOFTWARE\Registry::HKEY_CURRENT_USER\x`, both paths (kill H1). `Module.Tests.ps1`: the AST coverage test also refuses string constants naming a write member outside the wrappers (kills A5, A6; no false positives on the current code).
- Each mutant was a tracked-file copy in scratch, run with the full suite in a child process, in pwsh 7.6.11 and 5.1.26100: baseline 285 passed; W1, A5, A6 1 failure each, H1 2, each only the new test. Repo module untouched (SHA-256 checked).
- 285 tests, exit 0, in both editions; PSScriptAnalyzer 1.25.0: 0 findings. KNOWLEDGE.md: the `-WhatIf` report for a declined key is now Verified. Uncommitted.

## 2026-12-21 (Contesta: rerun and audit of the whole 1.2.0 change, v1.1.0..working tree)

- Agents: Contesta. On 5fc0308 plus Pshelly's uncommitted D10 declined-key fix, unelevated: 282 passed, exit 0, in pwsh 7.6.11 and 5.1.26100.10248 (Pester 6.2.0); PSScriptAnalyzer 1.25.0: 0 findings. Verdict: **Green and sound**, with three missing tests (below). Working tree restored and checked (SHA-256 and `git diff` identical to Pshelly's).
- Mutants, each a tracked-file copy in a child process (pwsh 7; W1, W3, H1 also 5.1). Killed: W2 (null-handle branch asks under `-Confirm`), W3 (null-handle branch removed: the old bug), W4 (null branch returns True), D1 (declined clears pending), D2 (declined counted as Failed), D4/D5 (declined Remove/Set wrapper returns True), H2 (`-cmatch`), H3 (HKEY_USERS exempted too), K2 (kind ignored in StatesEqual), K3 (Update kind check removed). A5 (`.PSObject.Methods['SetValue'].Invoke`) and A6 (`ForEach-Object -MemberName SetValue`) in a class method: killed by 16 behavioural tests, but the AST coverage test passes them.
- Survived: W1 (drop the `-WhatIf` report for a value in a key not created, psm1:1071), in 7 and 5.1, as Pshelly said; H1 (`^` anchor dropped from CanWrite's match, psm1:120), in 7 and 5.1; W5 (psm1:798 `$Declined = $true` removed): equivalent, since each add's wrapper then returns False (declined) anyway.
- Missing tests, for Pshelly: a child-process test that captures the W1 `What if:` line (probed: distinguishes W1 in 7 and 5.1); a refusal row for a non-HKCU path that contains `Registry::HKEY_CURRENT_USER\` (kills H1); the AST test should also refuse a string constant naming a write member outside the wrappers (kills A5, A6). The `-WhatIf` report itself is now **Verified** in both editions' run output.

## 2026-12-21 (1.2.0: D10 addendum, the -Confirm declined-key fix)

- Agents: Pshelly. Opt-in only: when `-WhatIf` or a No at `-Confirm` stops a missing key being created, `Set-OZORegistryKeyHandleValue` (no handle) writes nothing, never asks about the value and returns False, so the opt-in returns True and keeps the staged changes (before: a No then a Yes called `SetValue` on a null handle, "Failed to add", False). `-WhatIf` still reports each value. Default path untouched.
- 5 new tests (Context "PendingChangesOnly: -Confirm answers (D10)": No/Yes, No/No, Yes-key/No-to-one-value, and a no-host runspace proving the wrapper never asks under `-Confirm` or `-WhatIf`) plus a `-WhatIf` assertion. At 5fc0308: 2 fail in 7 and 5.1 (No/Yes; no-host `-Confirm`); No/No and Yes/No already behaved and are pinned.
- 282 tests, exit 0, in pwsh 7.6.11 and 5.1.26100; PSScriptAnalyzer 1.25.0 clean. Live prompt with piped answers, 7 and 5.1: fixed asks once, True; 5fc0308 asks twice, False. Uncommitted.
- For Commela (adds to the list): on the opt-in path, a No to creating a missing key at a `-Confirm` prompt skips that key's values without asking, returns True and keeps the staged changes, as `-WhatIf` does.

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
