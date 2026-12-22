# Status: resume here

Last handoff: 2026-12-21

**Released: v1.1.0** (2026-12-08, merge `3de0a26`,
https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.1.0).
On the PowerShell Gallery, fully signed (the human published it with
OZO-Publish-PowerShell 2.0.0). Verified 2026-12-08 by the consultant: the
tool's `-VerifyOnly` (Verified) and the independent Verified-Upgrade check
on a fresh `Save-Module` (OZORegistry 1.1.0, OZO 1.9.1, OZOLogger 1.2.1:
every `.psd1`/`.psm1` signed by Sectigo `19427FB7...529D`, timestamped; 0
failures).

OZORegistry **1.1.0** history: Pshelly built a
Pester suite on `TestRegistry:` with guard mocks that refuse any write
outside it, then fixed B1-B16 under the consultant's broken-to-correct rule
(D3), including a wildcard data-loss bug (B13). PaulBlart's review (no
critical or high) led to D5; Contesta's audits found that 1.1.0 itself had
made values added by other processes deletable (F1, restored to 1.0.1's
behaviour), that unusual value kinds crashed every function (F2) and F3;
all fixed (D6). Commela did the comments, help, Documentation pages,
README and the Verified-Upgrade page; Lawra passed the notices and privacy
wording. Contesta's final run: **Green and sound**, 199 passed, exit 0, in
pwsh 7.6.10 and Windows PowerShell 5.1.26100 (mutants in
[KNOWLEDGE.md](KNOWLEDGE.md)).

Test command (repo root, unelevated): `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`
and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`.

## Blocker

None.

## Next steps

1. **Pending-changes redesign (1.2.0): built; next Contesta's audit** (focus:
   the conflict branches in `ApplyPendingChange`, the `None` drop, the
   `readValues`/`readNames` refresh after a partial failure, and whether the
   AST coverage test catches a .NET write moved into a class method). Way forward A (D8): the default `ProcessChanges()` is untouched;
   `Get-OZORegistryKey -PendingChangesOnly` (plus the 3-argument
   constructor, `PendingChangesOnly` and `SetPendingChangesOnly()`) applies
   only the pending changes through one handle with the conflict check,
   fixing M1, L1 and L3 on that path. Pshelly, 2026-12-21: 244 tests, exit
   0, in pwsh 7.6.11 and Windows PowerShell 5.1.26100; PSScriptAnalyzer
   clean. Then Commela (help, README, Documentation pages, CHANGELOG row),
   PaulBlart (the new write path), commit, and merge-release.
   Plan: [plans/ozoregistry-powershell-module-pending-changes-plan-1.md](plans/ozoregistry-powershell-module-pending-changes-plan-1.md).
   Open for the human (D8): the opt-in returns True under `-WhatIf` for a
   key that doesn't exist yet (the default returns False); a change skipped
   by the conflict check stays pending until the caller gets the key again.
   Licence: global rules switch GPL-2.0-only repos to GPL-3.0-only at their
   next release; 1.2.0 still says GPL-2.0-only (not decided in this build).
2. **Screenshot:** `OZORegistryKey.png` doesn't meet Microsoft's conditions
   (no "Used with permission from Microsoft." caption; shows third-party
   names). Retake it on the AD lab client
   (`~/Git/Orchestrator/claude/knowledge/documentation-legal.md`), Commela
   adds the caption.

## Done but unverified

- Linux and macOS: Core is declared, but the module is Windows-registry only.

## Open questions

- L4: drop the elevation check for HKCU? (PaulBlart: no security loss;
  elevated HKCU is the elevated account's hive.)
- D2: honour `-Type` when passed (Pshelly's recommendation)?
- Keep "Unsupported" from ReturnKeyNameType, or "Name not found in Key"?
  Drop the Error-level log for a key that doesn't exist yet? SupportsShouldProcess
  on Write-OZORegistryKeyNameValue?
