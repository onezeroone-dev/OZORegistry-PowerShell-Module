# Status: resume here

Last handoff: 2026-12-21

**Released: v1.1.0** (2026-12-08,
https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.1.0),
on the PowerShell Gallery, fully signed and verified (history in
[LOG.md](LOG.md)).

**1.2.0: code and tests finished, docs next** (PLAN M6). It holds the opt-in
`-PendingChangesOnly` path (D7, D8); HKCU writes without elevation on both
paths (D9); on the opt-in path, `-WhatIf` and a `-Confirm` No keep the staged
changes and return True, a No to creating a missing key skips its values
without asking (D10 addendum, fixed 2026-12-21), and the conflict check
compares kind (D10). **Contesta's audit 2026-12-21: Green and sound** (282
tests); Pshelly then added the three tests she found missing (mutants W1,
H1, A5/A6 now killed): **285 tests, exit 0, in pwsh 7.6.11 and Windows
PowerShell 5.1.26100; PSScriptAnalyzer 1.25.0 clean.** Mutant table in
LOG.md (Contesta's and Pshelly's 2026-12-21 entries). GPL-3.0-only not yet
done (Commela, step 1).

Test command (repo root, unelevated): `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`
and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`
(from Git Bash, prefix `env -u PSModulePath`).

## Blocker

None.

## Next steps

1. **Commela: docs for every user-visible 1.2.0 change**, plus the
   **GPL-3.0-only switch** (D9). Her list:
   - HKCU writes need no elevation. The help still says otherwise at
     `OZORegistry/OZORegistry.psm1:1203` ("requires Administrator
     privileges, even for keys in HKEY_CURRENT_USER"), `:1222`, `:1228`,
     `:1233`, `:1342`, `:1353`, `:1356`, `:1364` (.NOTES) (Contesta's
     line numbers, 2026-12-21; recheck after edits).
   - `-WhatIf` and `-Confirm` on the opt-in path: staged changes kept,
     True; a No to creating a missing key skips that key's values without
     asking, and a later run writes them.
   - Kind in the conflict check (REG_SZ "5" vs DWORD 5 is a conflict).
   - The "deleted" warning; "after a False from the conflict check, get the
     key again", with an example.
   - Where: comment-based help, README, `Documentation/` pages, CHANGELOG row.
   - Licence: `LICENSE` from gnu.org (or the Internet Archive capture,
     hash-checked, if gnu.org is down: see OZO-OneZeroOne-Release
     SOURCES.md), README, headers, `.NOTES`, CHANGELOG.
   Docs only, so no test run needed after (check files parse, links resolve),
   unless she touches code; the AST tests read the module, so run the suite
   once anyway if `OZORegistry.psm1` changed.
2. **PaulBlart:** the new write path and the HKCU exemption. **Lawra:**
   licence switch and notices. Then commit and `merge-release` (1.2.0), and
   publish with OZO-Publish-PowerShell 2.0.0 or later.
3. **1.3.0 (PLAN M7, D9):** `-Type` honoured when passed, "Name not found
   in Key", Information log for a missing key, `SupportsShouldProcess` on
   `Write-OZORegistryKeyNameValue`. Pshelly, after 1.2.0 ships.
4. **Screenshot:** `OZORegistryKey.png` doesn't meet Microsoft's conditions;
   retake on the AD lab client
   (`~/Git/Orchestrator/claude/knowledge/documentation-legal.md`), Commela
   adds the caption.

## Done but unverified

- Linux and macOS: Core is declared, but the module is Windows-registry only.
- The `-Confirm` paths are tested with mocked `ShouldProcess` answers and a
  no-host runspace; Pshelly also drove a real prompt with piped answers on a
  scratch HKCU key (both editions), but no automated test can.
- Not probed: what `New-Item` would create from a path like
  `Registry::HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\...` (reads don't
  resolve it; Contesta).
- The AST coverage test can't see a write-member name built at run time
  (`"Set$x"`); behavioural guards cover it (KNOWLEDGE.md).

## Open questions

- None.
