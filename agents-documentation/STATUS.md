# Status: resume here

Last handoff: 2026-12-21

**Released: v1.1.0** (2026-12-08,
https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.1.0),
on the PowerShell Gallery, fully signed and verified (history in
[LOG.md](LOG.md)).

**1.2.0 in progress** (PLAN M6). Pshelly built `-PendingChangesOnly` (D8);
Contesta's audit found it Green but hollow in places. The human then
answered every open question (DECISIONS D9, D10), and Pshelly built those
answers plus Contesta's missing tests: **277 tests, exit 0, in pwsh 7.6.11
and Windows PowerShell 5.1.26100; PSScriptAnalyzer clean** (Pshelly's run;
16 new tests fail on 99660ad; every mutant killed, LOG.md).
1.2.0 now holds: the opt-in path; HKCU writes without elevation (both
paths); on the opt-in path, `-WhatIf` and a `-Confirm` No keep the staged
changes, and the conflict check compares kind; GPL-3.0-only (not yet done,
Commela).

Test command (repo root, unelevated): `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`
and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`
(from Git Bash, prefix `env -u PSModulePath`).

## Blocker

None.

## Next steps

1. **Pshelly: the `-Confirm` declined-key bug (D10 addendum).** On the
   opt-in path, a No to creating a missing key then a Yes to "Set Property"
   calls `SetValue` on a null handle ("Failed to add", False, nothing
   written). Skip the value writes when key creation was declined; add a
   test (mock `ShouldProcess` answers, since a real prompt can't run). Same
   job: rerun both editions and PSScriptAnalyzer.
2. **Contesta: rerun and audit** the whole 1.2.0 change (focus: the HKCU
   exemption's path matching, the Applied/Declined/Failed plumbing, the
   hardened AST test). Green and sound before docs.
3. **Commela:** help, README, Documentation pages and the CHANGELOG row for
   every user-visible change (Pshelly's "For Commela" list is in LOG.md's
   2026-12-21 Pshelly entry and KNOWLEDGE.md: HKCU, `-WhatIf`/`-Confirm`
   on the opt-in, kind in the conflict check, the "deleted" warning, and
   "after a False from the conflict check, get the key again" with an
   example). Also the **GPL-3.0-only switch** (D9): `LICENSE` from
   gnu.org (or the Internet Archive capture, hash-checked, if gnu.org is
   still down: see OZO-OneZeroOne-Release SOURCES.md), README, headers,
   `.NOTES`, CHANGELOG.
4. **PaulBlart:** the new write path and the HKCU exemption. **Lawra:**
   licence switch and notices. Then commit and `merge-release` (1.2.0).
5. **1.3.0 (PLAN M7, D9):** `-Type` honoured when passed, "Name not found
   in Key", Information log for a missing key, `SupportsShouldProcess` on
   `Write-OZORegistryKeyNameValue`. For Pshelly, after 1.2.0 ships.
6. **Screenshot:** `OZORegistryKey.png` doesn't meet Microsoft's conditions;
   retake on the AD lab client
   (`~/Git/Orchestrator/claude/knowledge/documentation-legal.md`), Commela
   adds the caption.

## Done but unverified

- Linux and macOS: Core is declared, but the module is Windows-registry only.
- Pshelly's 277-test run is her own; Contesta hasn't audited the D9/D10
  changes yet (step 2).
- The `-Confirm` paths can't be driven by a real prompt in tests.

## Open questions

- None open. A proposed pitfall from Pshelly (a private `SupportsShouldProcess`
  wrapper should return whether it acted; class methods can't see
  `$PSCmdlet`) is recorded in `claude/knowledge/powershell-pitfalls.md`.
