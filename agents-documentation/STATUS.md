# Status: resume here

Last handoff: 2026-12-21

**Released: v1.2.0** (2026-12-21,
https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.2.0;
merge commit `823344c`), **on the PowerShell Gallery, signed and verified**
(2026-12-21: `-VerifyOnly` Verified; the Verified-Upgrade procedure passed
every row; the packaged `LICENSE` matches the tag and is GPL-3.0). History
in [LOG.md](LOG.md).

1.2.0 holds the opt-in `-PendingChangesOnly` path (D7, D8, D10), HKCU writes
without elevation on both paths (D9), the GPL-3.0-only licence (D9), and the
2026-12-21 review fixes (D11).

- **Tests:** Contesta's final run 2026-12-21: **Green and sound, 301 tests,
  exit 0, in pwsh 7.6.11 and Windows PowerShell 5.1.26100; PSScriptAnalyzer
  1.25.0: no findings.** Mutants K1-K4 and L2a-L2e all killed (LOG.md).
- **PaulBlart** (2026-12-21): no critical or high. M1 (caller `-WhatIf`/
  `-Confirm` don't reach `ProcessChanges()`) and L1 fixed in the docs; L2
  fixed in code; I1-I6 info (KNOWLEDGE.md).
- **Lawra** (2026-12-21): licence switch clean; Trademarks line updated.
  `LicenseUri` stays on `main` (the human, D11).

Test command (repo root, unelevated): `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`
and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`
(from Git Bash, prefix `env -u PSModulePath`).

## Blocker

None.

## Next steps

1. **1.3.0 (PLAN M7, D9):** `-Type` honoured when passed, "Name not found
   in Key", Information log for a missing key, `SupportsShouldProcess` on
   `Write-OZORegistryKeyNameValue`. Also, from the 1.2.0 reviews: a "/" on the
   default path (reads `X/Y` as one key, `New-Item` writes `X\Y`; the human
   decides whether to reject it), PaulBlart I5 (once `-Type` is honoured a
   conversion error echoes the value into the log: log a fixed message), and
   PaulBlart M1's design idea, a way for a caller's `-WhatIf` to reach
   `ProcessChanges()` (the human decides). Pshelly, after 1.2.0 ships.
2. **Recheck `LICENSE` against gnu.org** when it answers (it timed out
   2026-12-21): `curl -fsSL https://www.gnu.org/licenses/gpl-3.0.txt | sha256sum`
   must give `3972dc97...b36986`; the test `Tests/Unit/Module.Tests.ps1`
   pins that hash.
3. **Screenshot:** `OZORegistryKey.png` doesn't meet Microsoft's conditions;
   retake on the AD lab client
   (`~/Git/Orchestrator/claude/knowledge/documentation-legal.md`), Commela
   adds the caption.

## Done but unverified

- Linux and macOS: Core is declared, but the module is Windows-registry only.
- The `-Confirm` paths are tested with mocked `ShouldProcess` answers and a
  no-host runspace; Pshelly also drove a real prompt with piped answers on a
  scratch HKCU key (both editions), but no automated test can.
- `HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\...`: probed HKCU-to-HKCU only
  (fails, `..` not resolved); the I1 tests pin the module's side with writes
  mocked. Not tried: a real `New-Item` towards HKLM, elevated.
- Registry symbolic links (PaulBlart I4): not probed.
- The AST coverage test can't see a write-member name built at run time
  (`"Set$x"`); behavioural guards cover it (KNOWLEDGE.md).

## Open questions

- None for 1.2.0. The 1.3.0 questions are in step 3.
