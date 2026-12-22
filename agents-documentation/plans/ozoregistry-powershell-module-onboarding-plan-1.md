# OZORegistry PowerShell Module: onboarding plan (variant 1)

Status: **Done** 2026-12-08. M1 to M5 finished; the pending-changes redesign has its own plan.

Written by Pshelly, 2026-12-04.

OZORegistry is published to the PowerShell Gallery and writes to the
registry, so two constraints shape everything: **backwards compatibility**
(names, parameters, class members and return strings stay), and **no
surprise writes** (the module must never change or delete a value the
caller didn't ask it to). Because of the second, this plan recommends
building the test suite (D) before fixing bugs (B).

## A. Read and understand the project (M1)

Done in onboarding on 2026-12-04, recorded in
[../KNOWLEDGE.md](../KNOWLEDGE.md). To refresh it:

1. Read the root `README.md` (its registry primer is good), `CHANGELOG.md`,
   the manifest and `OZORegistry.psm1`, class first.
2. Skim `Documentation/`.
3. Re-run probes only on a throwaway HKCU key or `TestRegistry:`.

## B. Initial code review (M2, Pshelly)

**Scope:** `OZORegistry/OZORegistry.psm1` and the manifest.

**Checks:** PSScriptAnalyzer (add a settings file, knowing it barely reads
class methods); 5.1 and 7 (Windows-only by nature: declare it); error
handling (`-ErrorAction Stop` inside every `Try`); `ShouldProcess` on
everything that writes (`Write-OZORegistryKeyNameValue`,
`ProcessChanges()`); type handling end to end; strict mode.

**Public API to protect:** `Convert-OZORegistryPath` (to be exported) and
the `Convert-OZORegistryString` name already in the manifest (make it an
alias), `Get-OZORegistryKey`, `Read-OZORegistryKeyNameValue`,
`Read-OZORegistryKeyNameType`, `Write-OZORegistryKeyNameValue`; the
`OZORegistryKey` members (`Display`, `keyExists`, `keyPathValid`,
`namesRead`, `keyPath`, `SetDisplay`, `DisplayKey`, `ReturnKeyNameValue`,
`ReturnKeyNameType`, `AddKeyName`, `RemoveKeyName`, `UpdateKeyName`,
`ProcessChanges`) and `OZORegistryKeyName` (`Name`, `Type`, `Value`); the
in-band status strings; the type name `MultString`.

**Must fix candidates already verified** (details in KNOWLEDGE.md):

1. Export `Convert-OZORegistryPath`; keep `Convert-OZORegistryString` as an
   alias in `AliasesToExport` so the advertised name works too.
2. `MultString`: map it to `MultiString` when talking to Windows, accept
   both spellings in `ValidateSet`, keep reporting `MultString` where
   callers already see it (or decide with the human).
3. Keys with a `(default)` value plus named values make the constructor
   throw. Handle `(default)` explicitly (its real value name is the empty
   string) and give the class a constructor path for `$null`.
4. `Write-OZORegistryKeyNameValue -Type` is ignored. Honour it (see the
   open question in STATUS.md on whether that's opt-in).
5. `ProcessChanges()` reports False when nothing failed but `(default)`
   couldn't be removed; and it should never try to delete `(default)` or any
   value the caller didn't remove. Confirm or rule out the data-loss
   hypothesis in KNOWLEDGE.md with a test first.
6. `Set-ItemProperty` without `-ErrorAction Stop` inside `Try`.
7. Lowercase short paths fail (case-sensitive `Replace`).

**Should fix / consider candidates:** `SupportsShouldProcess` and
`ConfirmImpact` for writes; read the value kind with `GetValueKind()`
instead of inferring from the .NET type (a REG_SZ containing `%` is
reported as ExpandString today); allow HKCU writes without elevation
(opt-in); array comparison in `ProcessChanges()`; `DisplayKey()` writes
formatted tables to the host from inside constructors; `VariablesToExport =
'*'`; the many "Unhandled type"/"Key not found" strings could get an opt-in
`-ErrorAction`-friendly mode; typos in log messages ("namues").

**Output:** findings grouped **must fix / should fix / consider**, each with
`path:line`, why and the fix, to the human before changes.

## C. Comments and documentation pass (M3, with Commela)

- Comments in the OZOTaskScheduler house style; real `.SYNOPSIS` text.
- Help and docs errors seen during onboarding: `Convert-OZORegistryPath`
  examples use `-Path` (the parameter is `-RegistryPath`) and show the wrong
  output hive (HKEY_LOCAL_MACHINE becomes HKCU:); a `Get-OZORegistryKey`
  example calls `DisplayKeyValues()` and `UpdateName()`, which don't exist;
  `Write-OZORegistryKeyNameValue`'s example calls
  `Write-OZORegistryKeyValueData -Value -Data`; the README type table spells
  `MultString` and calls DWORD "unsigned" next to the signed `Int32`; the
  CHANGELOG names `Convert-OZORegistryString`.
- Document the elevation requirement and the "ProcessChanges makes the key
  match Names" semantics prominently.
- Add the README credits section from the Contributors list.

## D. Automated test suite (M4): CRITICAL

There are **no automated tests**, for a published module that writes to the
registry. Under the global testing standard that is a critical gap.

Proposed Pester 5 suite:

- `Tests/Invoke-UnitTests.ps1` (Pester 5.5+ imported explicitly; runs under
  `pwsh -NoProfile -File` and `powershell.exe -NoProfile -ExecutionPolicy
  Bypass -File`; exits with the failure count). Document the command in the
  README and KNOWLEDGE.md.
- All registry work under Pester's `TestRegistry:` (a temporary key under
  HKCU that Pester deletes), addressed through the module's
  `HKEY_CURRENT_USER\...` form so path conversion is exercised.
- `Mock -ModuleName OZORegistry Test-OZOLocalAdministrator` (True and
  False) and `Mock -ModuleName OZOLogger New-WinEvent` (or stub OZOLogger),
  so tests run unelevated and write no events.
- Characterisation tests first, one `Describe` per verified bug, marked as
  expected failures until fixed; then one regression test per fix.
- Every value kind round-tripped (String, ExpandString, Binary, DWord,
  MultiString, QWord), keys with and without `(default)`, empty keys, new
  keys, removal, and a guard that no value outside the change set is ever
  removed.
- Module test: exports and aliases match the docs (catches the
  `Convert-OZORegistryString` class of bug).
- HKLM writes and real elevation belong in the lab
  (`~/Git/Orchestrator/claude/labs/ozo-ad-lab.md`), as a separate
  integration set.
- Pitfall from OZOTaskScheduler: in 5.1, import a module with classes only
  once per session, or class methods won't see the mocks.

## Teammates

- **Commela:** section C.
- **PaulBlart:** a module that runs elevated and deletes registry values it
  infers are unwanted is worth a short look once the data-loss hypothesis
  is tested.
- **Lawra:** licence and attribution check before the next Gallery release.
- **Contesta:** once the suite is meant to be complete.
