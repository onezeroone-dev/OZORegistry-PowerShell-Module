# Status: resume here

Last handoff: 2026-12-08

**Released: v1.1.0** (2026-12-08, merge `3de0a26`,
https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/releases/tag/v1.1.0).
Not yet on the PowerShell Gallery: the human signs and publishes (next
step 1).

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

1. **The human:** sign (Sectigo) and publish 1.1.0 with
   OZO-Publish-PowerShell 2.0.0 (set OZORegistry to 1.1.0 in its config).
   Then the consultant verifies: `powershell.exe -NoProfile -File
   .\ozo-publish-powershell.ps1 -Name OZORegistry -VerifyOnly` in that repo,
   plus the Verified-Upgrade steps 1-3 (`Documentation/Verified-Upgrade.md`)
   on a fresh `Save-Module`. That also settles "Done but unverified" below.
2. **Pending-changes redesign (1.2.0)** after the human approves
   [plans/ozoregistry-powershell-module-pending-changes-plan-1.md](plans/ozoregistry-powershell-module-pending-changes-plan-1.md):
   M1 (ProcessChanges still reverts values other processes changed and
   re-creates removed values or a deleted key, returning True), L1 (a value
   literally named `(default)` hits the unnamed default), L3 (one handle).
   The AST guard-coverage test will go red then by design: the guard needs a
   .NET wrapper first.
3. **Screenshot:** `OZORegistryKey.png` doesn't meet Microsoft's conditions
   (no "Used with permission from Microsoft." caption; shows third-party
   names). Retake it on the AD lab client
   (`~/Git/Orchestrator/claude/knowledge/documentation-legal.md`), Commela
   adds the caption.

## Done but unverified

- The Verified-Upgrade page's procedure was tested by Pshelly on other
  modules' real Gallery files, not on OZORegistry 1.1.0 (unpublished).
- Linux and macOS: Core is declared, but the module is Windows-registry only.

## Open questions

- Approve the pending-changes plan; option (a) (pending changes only by
  default, `ProcessChanges($true)` keeps 1.1.0's sync) or (b); include the
  conflict check?
- L4: drop the elevation check for HKCU? (PaulBlart: no security loss;
  elevated HKCU is the elevated account's hive.)
- D2: honour `-Type` when passed (Pshelly's recommendation)?
- Keep "Unsupported" from ReturnKeyNameType, or "Name not found in Key"?
  Drop the Error-level log for a key that doesn't exist yet? SupportsShouldProcess
  on Write-OZORegistryKeyNameValue?
