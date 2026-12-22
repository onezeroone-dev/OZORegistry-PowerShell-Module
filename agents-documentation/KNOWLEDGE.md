# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

General PowerShell and Pester pitfalls live in
`~/Git/Orchestrator/claude/knowledge/powershell-pitfalls.md`; read it before
PowerShell or Pester work. This file keeps only what's specific to
OZORegistry.

## Environment and commands

- **Tests:** Pester 5.5+ suite in `Tests/` (301 tests, 2026-12-21). From the
  repo root, in a session that is **not** elevated (the runner refuses an
  elevated one), run both:

  ```powershell
  pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
  ```

  Exit 0 only when the whole run passed; otherwise the failed test,
  container and block count (at least 1). **Verified** 2026-12-21: 301
  passed, exit 0, in pwsh 7.6.11 and Windows PowerShell 5.1.26100 (Pester
  6.2.0; Pshelly, on top of cb6c392: the deleted-key fix at psm1:847, its
  tests, the N1 pin, the LICENSE check, and the opt-in "/" refusal (L2) with
  the I1 pin; uncommitted). Contesta audited the
  1.2.0 build three times (Green and sound); the tests for her surviving
  mutants W1, H1 and A5/A6 are in and kill them in both editions.
- **Static checks:** `Invoke-ScriptAnalyzer -Path . -Recurse -Settings
  .\PSScriptAnalyzerSettings.psd1` (Error and Warning). **Verified**
  2026-12-21, PSScriptAnalyzer 1.25.0: no findings at any severity (the
  Information finding PSUseOutputTypeCorrectly seen 2026-12-08 is gone;
  Contesta). The analyser barely reads class method
  bodies, where most of this module's logic lives.
- **Dependencies:** `RequiredModules` = OZO 1.6.0 (for
  `Get-OZOUserInteractive`, `Test-OZOLocalAdministrator`) and OZOLogger
  1.0.2 (for `New-OZOLogger`). Importing the repo manifest loads the
  installed copies (on the workstation 2026-12-08: OZO 1.8.0, OZOLogger
  1.1.0). **Verified**.
- `.gitignore` lists `temp.ps1` and `registrykeyvalueclass.ps1`, the human's
  local scratch files.
- **Manifest encoding:** UTF-8 with BOM since 1.1.0 (a test checks it). It
  was plain ASCII before, not UTF-16 as the 2026-12-07 sweep assumed.
  **Verified** 2026-12-08.

## Test safety layers

Unit tests must never touch the real registry outside Pester's
`TestRegistry:` drive. **Verified** 2026-12-08 (Pshelly).

- `Tests/Support/Import-OZORegistryUnderTest.ps1` imports the repo copy
  once per session and refuses to run if another copy is loaded;
  `New-OZOTestKey` makes a GUID-named key under `TestRegistry:` and returns
  its `Long` (`HKEY_CURRENT_USER\...`), `Short` (`HKCU:\...`) and `Drive`
  forms.
- `Tests/Support/Register-OZORegistryTestDoubles.ps1` (dot-source in
  `BeforeEach`) mocks, in OZORegistry's scope: `New-OZOLogger` (a fake
  logger that records messages in `$script:OZOTestLogMessages`, so no
  events are written), `Test-OZOLocalAdministrator`
  (`$script:OZOTestIsAdministrator`, default True), `Get-OZOUserInteractive`
  (`$script:OZOTestIsInteractive`, default False) and `Out-Host`; and wraps
  `New-Item`, `New-ItemProperty`, `Set-ItemProperty`, `Remove-ItemProperty`,
  `Set-Item` and `Remove-Item` in a guard that throws for any target outside
  `Registry::<TestRegistry root>\`.
- Since 1.2.0 the guards call the real cmdlet through
  `Invoke-OZOTestRealCommand`, which runs it in the module's session state,
  so it sees the `-WhatIf` the module's code sees (before, the guard mocks
  dropped it, so a `-WhatIf` test would have really written). It passes the
  `CmdletInfo`, not the name: inside the module, even
  `Microsoft.PowerShell.Management\New-Item` reached the mock again and
  recursed until "call depth overflow" (Pester 6.2.0). **Verified**
  2026-12-21 on 7 and 5.1 (mutant B: both default-path `-WhatIf` tests fail
  when the guard calls the cmdlet from the test's scope).
- The four private .NET wrappers (`Open-OZORegistryKeyHandle`,
  `New-OZORegistryKeyHandle`, `Set-OZORegistryKeyHandleValue`,
  `Remove-OZORegistryKeyHandleValue`) are mocked with
  `Assert-OZOTestRegistryHandleTarget` (checks `KeyPath` and the handle's
  real `Name`), then the saved real function runs. The AST coverage test
  allows `SetValue`, `DeleteValue`, `CreateSubKey`, `OpenSubKey`,
  `OpenBaseKey` and the like only inside those wrappers, never in a class
  method. Since D10 it checks every member access, not only calls, by the
  member's unquoted name, so `.'SetValue'(...)` and `.DeleteValue.Invoke(...)`
  are caught too, and it refuses any member whose name is computed at run
  time (`$h.$m(...)`) outside the wrappers. **Verified** by mutants in a
  class method (all three fail the test). Since 2026-12-21 it also refuses
  any string constant, quoted or bare, that names one of those members
  outside the wrappers, so `.PSObject.Methods['SetValue'].Invoke(...)` and
  `ForEach-Object -MemberName SetValue` are caught (Contesta's A5 and A6;
  **Verified** on 7 and 5.1). A name built at run time from a string with
  a variable in it (`"Set$x"`) is still beyond a static check.
- Canaries in `Module.Tests.ps1` ("Test safety layer"): the mocks reach the
  class methods, and a write to an HKCU path outside TestRegistry is refused
  (and cleaned up if the guard ever fails).
- The runner refuses an elevated session, so even a broken guard can't
  write to HKLM.

## Architecture and key facts

- `Get-OZORegistryKey` returns an `OZORegistryKey`; its constructor
  validates the path, reads the key and wraps each named value in an
  `OZORegistryKeyName` (type chosen by constructor overload from the .NET
  type of the value; since 1.1.0 `String`/`ExpandString` come from the
  registry's value kind). `AddKeyName`, `UpdateKeyName` and `RemoveKeyName`
  change the in-memory `Names` list; `ProcessChanges()` makes the registry
  match it, **deleting any existing named value not in `Names`** (since
  1.1.0 only when `namesRead` is True). **Verified**.
- The `(default)` value is outside the module's model since 1.1.0: never
  read into `Names`, never written or removed. A key whose only value is
  `(default)` still reports `namesRead` False, as in 1.0.x. **Verified**.
- After a fully successful `ProcessChanges()`, the object re-reads the key
  and its names (so `keyExists` is True for a key it created, and values
  another process added are in `Names` and survive later rounds). After a
  partial failure it keeps `Names`, so pending changes aren't lost.
  **Verified** by tests.
- `ProcessChanges()` (both paths) writes to HKEY_CURRENT_USER without
  elevation since 1.2.0 (D9, L4): hidden `CanWrite()` is True for a
  `keyPath` starting `Registry::HKEY_CURRENT_USER\` (`ValidateKeyPath`
  stores `HKCU:\`, `hkcu:\` and `HKEY_CURRENT_USER\` in any case in that
  form; `-match` is case-insensitive) and calls
  `Test-OZOLocalAdministrator` only for other hives, which still need it.
  `HKEY_USERS\<own SID>` and HKCR (which can write to HKCU's classes)
  still need elevation, as D9 says "HKCU only". **Verified** by tests in
  every spelling, both paths; a refusal row for an HKLM key whose path
  contains `Registry::HKEY_CURRENT_USER\` later on pins the `^` anchor.
- Status is returned in-band as strings ("Key path is not valid", "Key not
  found", "Could not read key names", "Name not found in Key", "Unhandled
  type", and "Unsupported" from `ReturnKeyNameType` for a missing name),
  indistinguishable from a value with the same text. **Verified**.
- Type names: the module reports and accepts `MultString`; since 1.1.0 it
  maps it to `MultiString` when talking to Windows, and `-Type` also accepts
  `MultiString`. **Verified**.
- PowerShell class methods do **not** turn non-terminating errors into
  terminating ones: a cmdlet inside a class method's `Try` needs
  `-ErrorAction Stop`. **Verified** 2026-12-08 on 5.1 and 7.

## PendingChangesOnly (1.2.0, D8)

- **Default untouched.** `ProcessChanges()` starts with a two-line dispatch
  to the hidden `ProcessPendingChanges()` when `PendingChangesOnly` is True;
  the rest of its body is byte-for-byte 1.1.0. The constructors share a
  hidden `Initialize()` (the old constructor body, moved). **Verified** by
  the unchanged suite and `git diff`.
- **Pending names**, recorded in both modes by `AddKeyName`, `UpdateKeyName`
  (when it stages) and `RemoveKeyName`: hidden `pendingNames`. At write time
  each name becomes Add, Update, Remove or None by comparing `Names` with
  `readValues` (value and kind at read, filled by `ReadKeyNames`). None
  (for example added then removed) is dropped without touching the key.
- **Conflict check** per change, live state through the handle. Every
  comparison (`StatesEqual`: the None drop, "already done" and the conflict
  check) compares value **and kind** since D10: REG_SZ "5" where DWORD 5
  is staged is a conflict, not done; a name removed and added back with
  the same data as another kind is an Update, so "Type mismatch". Kinds
  compare case-insensitively (`Dword` = `DWord`). Live equals target, done
  without writing; live differs from read, skipped with a Warning and
  False; an update that would change the kind, "Type mismatch" as on the
  default path. A key deleted after the read: nothing added, Warning,
  False; an update to it logs "Another process deleted <key> after it was
  read; skipped the change to <name>", and a removal counts as done
  (True). Skipped changes stay pending (the read state isn't refreshed),
  so later calls keep returning False; applied changes refresh
  `readValues`/`readNames` from the live key (tests T1, T2 and the
  cross-mode tests pin this). `keyExists` is never set False by a failed or
  declined opt-in run (psm1:847 only promotes it to True, for a key the run
  created), so a key deleted after the read stays refused on every later
  call; a successful run rereads it, and that counts as getting the key
  again (N1, the human 2026-12-21): after a removal from a deleted key
  succeeds (True, `keyExists` False), a later add creates the key.
  **Verified** by tests (fails on cb6c392 plus the docs work: 2 tests).
- **`-WhatIf`:** a private wrapper called from a class method resolves
  `$WhatIfPreference` exactly as a compiled cmdlet there does: probed in 8
  caller shapes on 7.6.11 and 5.1.26100 (caller's local scope, function or
  other-module function with `-WhatIf`, `using module` instance: neither
  sees it; global, module script scope, a script block run in the module:
  both see it). **`-Confirm` behaves the same:** a `-Confirm` on the
  caller's advanced function, advanced script or other-module function, or
  `$ConfirmPreference = 'Low'` in a local child scope, doesn't reach
  `ProcessChanges()` (it writes, True, no prompt); a global
  `$ConfirmPreference = 'Low'` does prompt. **Verified** 2026-12-21 on 7 and
  5.1, both paths, no-host runspace, scratch HKCU key (Contesta). In such a
  probe, a preference set by `AddScript` is global, not local. In tests, mutant C (wrappers ignoring `ShouldProcess`) fails
  all three opt-in `-WhatIf` tests. Since D10, `Set-`/`Remove-OZORegistryKeyHandleValue`
  return True when they wrote and False when `ShouldProcess` declined
  (`-WhatIf`, or a No at a `-Confirm` prompt); `ApplyPendingChange` returns
  Applied, Declined or Failed. A declined change leaves the object as it
  was (still pending, read state unchanged) and doesn't make the result
  False, so under `-WhatIf` the opt-in returns True and keeps every staged
  change, for existing and missing keys, and a later real run on the same
  object writes them (it creates a missing key then). The default path
  still clears them for an existing key and returns False for a missing
  one ("Error creating A ... Cannot find path"). A test double for these
  wrappers that returns nothing reads as "declined": pass the real
  wrapper's output through. **Verified**.
- **A declined key declines its values (D10 addendum, fixed 2026-12-21).**
  When `-WhatIf` or a No to "New Item" at a `-Confirm` prompt stops a
  missing key being created, `Set-OZORegistryKeyHandleValue` gets no handle:
  it writes nothing, never asks about the value, and returns False
  (declined), so the opt-in returns True and keeps every staged change; a
  later run creates the key and writes them. Under `-WhatIf` it still
  reports "What if: ... Set Property" for each value. Before the fix, a No
  then a Yes called `SetValue` on a null handle ("Failed to add ...",
  False). **Verified** by tests (wrapper answers mocked; a copy of the real
  wrapper run in a runspace with no host, where any prompt throws) and by a
  live prompt with piped answers on 7.6.11 and 5.1.26100 (fixed: one prompt,
  True, nothing written; 5fc0308: two prompts, False). That the `-WhatIf`
  line still appears is **Verified** in both editions' run output
  (Contesta) and by a test that runs a copy of the wrapper, taken from the
  module's AST, in a child process of the same edition and captures its
  "What if: ... Set Property" line (a runspace with no host drops it).
- **Testing `-Confirm`:** a real prompt can't run in the suite, so the
  tests mock each wrapper's answer (Yes runs the real wrapper with
  `-Confirm:$false`; No returns what the real wrapper returns when declined).
  To prove a wrapper doesn't ask, run a copy of its definition in a
  `[PowerShell]::Create()` runspace (no host: a prompt throws "the host
  program ... does not support user interaction"). Copy the function, never
  import the module there: in 5.1 that rebinds the module's classes and
  hides the mocks from every later test (19 Write-OZORegistryKeyNameValue
  failures seen). **Verified** 2026-12-21 on 7 and 5.1.
- **A "/" in the key path (PaulBlart L2, the human 2026-12-21):** the
  opt-in path refuses it before anything else touches the registry
  (`ProcessPendingChanges`, the `ElseIf` after the invalid-path check):
  Error "The key path <path> contains a "/" character, which isn't a key
  separator when PendingChangesOnly is True; no changes were written. Use
  "\" between key names.", False, no handle opened or created, staged
  changes kept. Why: .NET (`OpenSubKey`, `CreateSubKey`) and provider reads
  (`Get-Item`/`Test-Path -LiteralPath`) take "/" literally as part of a key
  name, but `New-Item` treats it as a separator (`X/Y` creates `X\Y`; fails
  if `X` is missing). Reads at Get time are unchanged: they already take
  "/" literally, so they don't disagree with .NET. The default path is
  unchanged (it reads `X/Y` literally but `New-Item` writes `X\Y`: a
  1.3.0 question). **Verified** by probes on scratch HKCU keys in 7.6.11
  and 5.1.26100, and by 6 tests that fail on the code without the check.
- **`HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\x` (PaulBlart I1):** treated as
  HKCU (no elevation asked); the opt-in path's .NET location is hive
  CurrentUser; `New-Item` doesn't resolve `..` across hives (it fails, "The
  registry key at the specified path does not exist.", probed with an
  HKCU-to-HKCU `..` path) and reads don't either. Pinned by a mocked test
  (no real write) on both paths. **Verified** (probe) / pinned (test).
- **Errors:** the wrappers rethrow the .NET base exception, so logs read
  "Failed to add N to P. <.NET message>", not "Exception calling SetValue".
  A missing parent fails with New-Item's text, "The registry key at the
  specified path does not exist." (checked: same in 7 and 5.1).
- **Module logging:** `Set-OZORegistryKeyHandleValue -Value` is bound like
  `New-ItemProperty -Value` on the default path, so with module logging on,
  values appear in event 4103 on both paths (Inferred from the
  powershell-pitfalls entry; not tested here).

## Bugs found in 1.0.1 and their status

Characterisation run of the suite on 1.0.1 (commit `1120150`): 58 failures
in pwsh 7, 59 in 5.1. IDs match DECISIONS.md D3 and the test titles.

- **B1 fixed:** `Convert-OZORegistryPath` wasn't exported (manifest named
  the non-existent `Convert-OZORegistryString`; now an alias).
- **B2 fixed:** `MultString` rejected by `New-ItemProperty`; MultString
  updates always "type mismatch".
- **B3 fixed:** a key with `(default)` plus named values threw "Multiple
  ambiguous overloads" in the constructor and in every function.
- **B5 fixed:** write to a key whose only value was `(default)` succeeded
  but returned False (tried to remove `(default)`).
- **B6 fixed:** `Set-ItemProperty` without `-ErrorAction Stop`: a failed
  update returned True. (Was "Inferred"; now proven by a test that fails on
  1.0.1.)
- **B7 fixed:** lowercase short hive (`hkcu:\...`) passed validation but
  wasn't converted, so the key "didn't exist".
- **B8 fixed:** `Convert-OZORegistryPath` help promised pipeline input;
  the parameter didn't take it.
- **B9 fixed:** REG_SZ containing `%` reported as ExpandString (and
  couldn't be updated: type mismatch); REG_EXPAND_SZ without `%` reported as
  String.
- **B10 fixed:** `ProcessChanges()` on an invalid path threw in 5.1
  (`Test-Path -Path ''`); returned False in 7.
- **B11 fixed:** a key created by `ProcessChanges()` still read as "Key not
  found" afterwards.
- **B12 fixed:** values compared with `-ne`: case-only changes were never
  written (case-insensitive), and array/ExpandString values were rewritten
  every time.
- **B13 fixed (data loss):** `Remove-ItemProperty -Path ... -Name 'a*'`
  removed every value matching the wildcard.
- **B14 fixed:** key paths containing `[`/`]` couldn't be read or written
  (`-Path` wildcards).
- **B16 fixed:** `Write-OZORegistryKeyNameValue` returned nothing (not
  False) on a type mismatch.
- **Data-loss hypothesis (2026-12-04): mechanism confirmed, guarded.** With
  `namesRead` False and a non-empty key, 1.0.1's `ProcessChanges()` deleted
  every named value (test "doesn't remove values when the names couldn't
  all be read" fails on 1.0.1). No natural trigger was found in 1.0.1 (the
  only count-mismatch case, `(default)`, threw first), but 1.1.0 removes
  nothing unless the names were read.
- **Held (behaviour unchanged, characterised by tests titled "held"):**
  - M1 (PaulBlart, MEDIUM; Contesta F1): 1.1.0 at `5247644` removed values
    another process added after the read (it iterated the live handle; 1.0.1
    iterated the read-time `Key.Property` and kept them). **Fixed
    2026-12-08:** removals use the read-time snapshot `readNames`. Still
    held: a value another process changed is put back (1.0.1 too), a value
    it removed is re-created (1.0.1 threw), a deleted key is re-created
    with every name read (1.0.1 too), and True is returned. L1: a value
    literally named `(default)` is read, but update/remove/add act on the
    unnamed default. Design for both (and L3):
    `plans/ozoregistry-powershell-module-pending-changes-plan-1.md`.
  - Kinds .NET can't read (REG_LINK 6, REG_RESOURCE_LIST 8, 9, 10:
    `GetValue` returns `$null`) are listed with type `Unknown` and no value
    (F2, fixed 2026-12-08; they made the constructor throw before). Never
    written or re-created; `UpdateKeyName` refuses them; removed only if the caller
    removes the name. REG_NONE (0) and REG_DWORD_BIG_ENDIAN (5) read as
    Binary, and an update fails with "Type mismatch" (characterised).
  - Windows PowerShell 5.1: `Get-Item -LiteralPath` returns nothing, with
    no error, for a missing key whose name has `[ ]` when a similar key
    exists (`App[1]` vs `App1`); `ReadKey()` now treats `$null` as missing
    (M27, fixed 2026-12-08).
  - `Write-OZORegistryKeyNameValue -Type` is ignored (D2). `-Value '5'
    -Type Dword` writes REG_SZ "5"; `-Type String` with `5` writes DWORD; a
    string containing `%` becomes ExpandString whatever `-Type` says.
  - An untyped array (`-Value @('a','b')`) is written as REG_SZ "a b".
  - `ReturnKeyNameType` / `Read-OZORegistryKeyNameType` return
    "Unsupported" (not "Name not found in Key") for a missing name.
  - An empty key, or one with only `(default)`, reports "Could not read key
    names" rather than "Name not found in Key".
  - The constructor logs an **Error** ("could not be read") for a key that
    simply doesn't exist yet, the normal first step of creating one.
  - `SetDisplay($true)` turns on the table display but not the logger's
    console output.
  - Log text typos ("namues"): fixed in the M3 docs pass (Commela,
    2026-12-08), with the missing space in "Failed to create registry key"
    and the missing full stop in "Failed to add"; no test asserted the old
    text.
- **Hypothesis:** values of kinds the module doesn't model (REG_NONE,
  REG_DWORD_BIG_ENDIAN, REG_LINK...) are read as `Binary` (byte array);
  updating one fails with "type mismatch". Seen for REG_NONE on 2026-12-08
  (reported as Binary); update path untested.

## Contesta's mutants (2026-12-08; harnesses in the scratchpad, not kept)

Round 1 at 5247644 and round 2 at 198ddc0, each mutant on a scratch copy in
a child-process Pester run. **Killed:** M01 ValuesEqual case-insensitive;
M02b array element comparison removed; M03 numeric equal always True; M04
kind override for String/ExpandString removed; M05 `""` default-name filter
removed; M06 removals after a failed add/update; M07 removals when names
weren't read; M08 `Remove-ItemProperty -Path`; M09 no `-ErrorAction Stop`
on Set-ItemProperty; M10 MultString mapping; M11 no re-read after success;
M12 Names cleared after a partial failure; M13 HasName case-sensitive; M14
console output; M15 hive case; M16 ValueFromPipeline off; M17 MultString
as String; M18 Write's final return; M19 keyPathValid check (5.1 only, by
design); M20-M23 log message and sentinel; M24 pending-changes message;
M25 -Display ignored; M26 ReadKey `-Path`; M27 Test-Path `-Path`; M28
elevation bypassed; M29 duplicate-add check; M30 update type check; M31
RemoveKeyName no-op; M33 no clear before re-read; M34 Return in new key;
M35 environment expansion; M36 alias removed; M37 manifest aliases; M38
status string; M39 Dword as Int64; M40 `%` typing; M41 Display when
non-interactive; M42 update type check forced. **Survived:** M32
count-mismatch clear (unreachable). Round 2 new: N01 removal iterates live
names; N02 readNames never filled; N03 readNames not cleared; N04 removal
guard dropped; N05/N06 Unknown guard in UpdateKeyName; N07 Unknown removed
without RemoveKeyName; N08 ReadKey `$null` check (5.1 only, by design); N09
Unknown typed as Binary; N10 Unknown skipped; N11 Unknown rewritten. Final
run at d684b3f: N03, N04, F3a (new-key loop skip removed), F3b (add-loop
guard removed), F3ab (both): all killed in both editions.

Note: `HKCU:\Software\Pester` holds 9 empty leftover keys (probably
Pester's TestRegistry roots from killed runs); harmless. **Hypothesis**.

## Security review of 1.2.0 (PaulBlart, 2026-12-21)

No critical or high. Fixed for 1.2.0: M1 (docs: a caller's `-WhatIf`/`-Confirm` doesn't reach `ProcessChanges()`; see "PendingChangesOnly", `-WhatIf` bullet), L1 (docs: the elevation check is a convenience, not a security boundary), L2 (code: opt-in refuses "/"). Info, no change:
- **I1:** `..` in a key path doesn't climb out of a hive (probed both editions). **Verified.**
- **I2:** the conflict check is a check, not a lock (read-to-write window; no gain for an attacker who could overwrite anyway).
- **I3:** `CreateSubKey` opens a key another process created in the window; the real precondition is a weak parent ACL.
- **I4:** registry symbolic links: not probed; from memory, Windows blocks user-hive links into machine hives. **Hypothesis.**
- **I5:** the opt-in path never logs a value (**Verified**); the default path's `New-ItemProperty` conversion error echoes the value, unreachable today, reachable once `-Type` is honoured (1.3.0: log a fixed message).
- **I6:** `HKEY_USERS\<SID>` and `HKCR:` still need elevation; an elevated session as another account writes to that account's HKCU, as in 1.1.0.
