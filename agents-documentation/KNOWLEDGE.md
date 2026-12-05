# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- **Tests:** none exist (no `Tests/` folder, no test script). **Verified**
  (2026-12-04). `.gitignore` lists `temp.ps1` and
  `registrykeyvalueclass.ps1`, the human's local scratch files.
- **Static checks:** `Invoke-ScriptAnalyzer -Path . -Recurse -Severity
  Warning,Error` (no settings file). **Verified** (2026-12-04,
  PSScriptAnalyzer 1.25.0): one warning, PSReviewUnusedParameter. The
  analyser barely inspects class method bodies, where most of this module's
  logic lives, so tests matter more than the clean result.
- **Dependencies:** `RequiredModules` = OZO 1.6.0 (for
  `Get-OZOUserInteractive`, `Test-OZOLocalAdministrator`) and OZOLogger
  1.0.2 (for `New-OZOLogger`). Importing the repo manifest loads the
  installed copies (on the workstation: OZO 1.7.0, OZOLogger 1.1.0).
  **Verified**.
- **How the onboarding probes were run safely:** child `pwsh` and
  `powershell.exe` sessions; `New-WinEvent` replaced inside OZOLogger's
  module scope and `Test-OZOLocalAdministrator` replaced inside
  OZORegistry's (`& (Get-Module X) { function script:Name { ... } }`); only
  the key `HKCU:\Software\PshellyOnboardingProbe`, deleted at the end and
  confirmed gone. **Verified** (2026-12-04).

## Architecture and key facts

- `Get-OZORegistryKey` returns an `OZORegistryKey`; its constructor
  validates the path, reads the key and wraps each value in an
  `OZORegistryKeyName` (type chosen by constructor overload from the .NET
  type of the value). `AddKeyName`, `UpdateKeyName` and `RemoveKeyName`
  change the in-memory `Names` list; `ProcessChanges()` makes the registry
  match it, **deleting any existing value not in `Names`**. **Verified** by
  reading.
- The read and write functions build a new `OZORegistryKey` per call.
  `ProcessChanges()` refuses to write unless `Test-OZOLocalAdministrator`
  is True, even for HKCU. **Verified** by reading.
- Status is returned in-band as strings ("Key path is not valid", "Key not
  found", "Could not read key names", "Name not found in Key", "Unhandled
  type"), indistinguishable from a value with the same text. **Verified**.

## Pitfalls and fixes

Observed on 2026-12-04 in both pwsh 7 and Windows PowerShell 5.1.26100,
using the repo copy. None is fixed yet.

- **`Convert-OZORegistryPath` isn't exported.** The manifest and
  `Export-ModuleMember` list `Convert-OZORegistryString`, which doesn't
  exist; the README, docs page and CHANGELOG describe
  `Convert-OZORegistryPath`. Importing the manifest exports only the four
  other functions. **Verified**.
- **The type name `MultString` is rejected by Windows.**
  `New-ItemProperty -PropertyType MultString` fails: "Could not convert
  "MultString" to "Microsoft.Win32.RegistryValueKind"" (the enum value is
  `MultiString`). The module uses `MultString` throughout (class, ValidateSet,
  docs), so writing a multi-string value fails, and comparing a type to
  `GetValueKind()` never matches. **Verified** (pwsh 7).
- **`Get-OZORegistryKey` throws on any key with a default value plus named
  values:** "Multiple ambiguous overloads found for "new" and the argument
  count: "2"". `Key.Property` lists `(default)`, `GetValue('(default)')`
  returns `$null`, and `[OZORegistryKeyName]::new(name, $null)` is
  ambiguous. The read and write functions fail the same way on such keys.
  **Verified**.
- **`Write-OZORegistryKeyNameValue -Type` is ignored.** `-Value '5' -Type
  Dword` created a `String` value. The type is inferred from the value's
  .NET type, and a string containing `%` silently becomes `ExpandString`.
  **Verified** (the `%` rule by reading).
- **On a key whose only value is `(default)`,
  `Write-OZORegistryKeyNameValue` writes the new value but returns False**
  (it tries and fails to remove `(default)`, which isn't in `Names`). The
  default value survived. **Verified**.
- **Lowercase short paths fail.** `hkcu:\Software\...` passes validation
  (case-insensitive `-Contains`) but `Convert-OZORegistryPath` uses the
  case-sensitive `String.Replace`, so the key isn't found. **Verified**.
- **`Set-ItemProperty` in `ProcessChanges()` has no `-ErrorAction Stop`,**
  so its `Catch` never runs and update failures aren't reported.
  **Inferred** by reading.
- **Array values always look changed:** `$Name.Value -ne
  $this.Key.GetValue(...)` on arrays (Binary, MultiString) filters instead
  of comparing, so it's truthy. Harmless extra writes, but wrong.
  **Inferred**.

## Hypotheses to test

- **Possible data loss:** `ProcessChanges()` deletes every existing value
  missing from `Names`. If `Names` is ever incomplete while the key exists
  (for example `ReadKeyNames()` clears it when counts don't match), a
  single add or update would delete the key's other values.
  **Hypothesis**: write a `TestRegistry:` test that forces the mismatch
  before relying on this module for HKLM writes.
- `Convert-OZORegistryPath` help claims pipeline input but the parameter
  has no `ValueFromPipeline`. **Hypothesis** (near-certain from reading).
