# OZORegistry

OZORegistry is a PowerShell module for reading and writing the Windows registry. Simple functions read or write one value; for more control, `Get-OZORegistryKey` returns an object that stages adds, updates and removals for a key and then writes them together. Every function accepts both the short (`HKLM:\...`) and the long (`HKEY_LOCAL_MACHINE\...`) path formats. It's aimed at administrators and script authors who manage registry settings with PowerShell.

- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Getting started](#getting-started)
- [Before you write to the registry](#before-you-write-to-the-registry)
- [The registry](#the-registry)
- [Functions](#functions)
- [Classes](#classes)
- [Logging](#logging)
- [Running the tests](#running-the-tests)
- [Changelog](#changelog)
- [License](#license)
- [Trademarks](#trademarks)
- [Security](#security)
- [Acknowledgements](#acknowledgements)

## Prerequisites

- Windows, with Windows PowerShell 5.1 or PowerShell 7. The unit tests are run in both.
- The [OZO](https://www.powershellgallery.com/packages/OZO) module, version 1.6.0 or later, and the [OZOLogger](https://www.powershellgallery.com/packages/OZOLogger) module, version 1.0.2 or later. `Install-Module` installs them with OZORegistry.
- Administrator privileges to write to any hive except `HKEY_CURRENT_USER`. Since version 1.2.0, writing to `HKEY_CURRENT_USER` doesn't need them. Reading doesn't need them, unless the key's permissions do.

## Installation

The module is published to the [PowerShell Gallery](https://learn.microsoft.com/powershell/gallery/overview). In an elevated (Administrator) PowerShell session, run:

```powershell
Install-Module -Name OZORegistry
Import-Module -Name OZORegistry
```

Upgrading from version 1.0.1 or earlier, which was signed with an older code-signing certificate, needs an extra step: follow [Verified upgrade across the code-signing certificate change](Documentation/Verified-Upgrade.md). The [upgrading notes in the change log](CHANGELOG.md#upgrading-from-version-101-or-earlier) explain why.

## Getting started

Read a value and its type:

```powershell
Read-OZORegistryKeyNameValue -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
Read-OZORegistryKeyNameType -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
```

```Output
C:\Program Files
String
```

Write a value. The function creates the key if it doesn't exist, and returns True on success. A key in `HKEY_CURRENT_USER`, as here, needs no elevation (version 1.2.0 and later):

```powershell
Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Acronym" -Value "OZO"
```

```Output
True
```

To remove the example key afterwards, run `Remove-Item -LiteralPath "HKCU:\Software\OZO-Docs-Example" -Recurse`.

## Before you write to the registry

- **Writing outside `HKEY_CURRENT_USER` requires Administrator privileges.** For a key in any other hive, in a session that isn't elevated, the write functions and methods write nothing, log an error and return False. Since version 1.2.0, any session can write to `HKEY_CURRENT_USER` (version 1.1.0 and earlier required elevation there too). This check is a convenience, not a security boundary: the permissions on each key decide what a session can actually write, in any hive.
- **`ProcessChanges()` makes the key match the object.** An [OZORegistryKey](Documentation/OZORegistryKey.md) object from `Get-OZORegistryKey` holds a list of the key's named values. Its `ProcessChanges()` method writes that list to the key: it adds new names, then updates changed values, then removes the named values that you removed from the list. If any add or update fails, it removes nothing. `Write-OZORegistryKeyNameValue` changes only the name you give it.
- **Changes made by others in the meantime are overwritten.** `ProcessChanges()` writes the list over the key as it is when you call it. If another process changed a value after the object read the key, the old value is put back; if it removed a value, or the whole key, they are re-created; and `ProcessChanges()` still returns True. Values that another process added are kept, because only values that were in the key when the object read it can be removed. This is still the default, so existing scripts keep working. To protect other processes' changes, use `Get-OZORegistryKey -PendingChangesOnly` (version 1.2.0 and later), which writes only the changes you made through the object and leaves every other value alone; if another process also changed a name you changed, it skips that change, logs a warning and returns False (see [Writing only your own changes](#writing-only-your-own-changes)). Otherwise, call `ProcessChanges()` soon after you get the object.
- **The `(default)` value is outside the module.** No function or method reads, changes or removes a key's `(default)` value. One exception is a known issue: a value whose name is the literal text `(default)` is read like any other, but writing or removing a value with that name acts on the key's unnamed default value instead. With `-PendingChangesOnly`, it acts on the value with that name.
- **The type comes from the value.** The `-Type` parameter of `Write-OZORegistryKeyNameValue` is accepted but ignored in this version; cast the value to the type you want, as [Types in the registry and PowerShell](#types-in-the-registry-and-powershell) shows.
- **`-Display` shows values on the console.** The table of names that `Get-OZORegistryKey -Display` shows includes every value, and a transcript (`Start-Transcript`) records it. Don't use `-Display` for keys that hold secrets.

### Writing only your own changes

With `Get-OZORegistryKey -PendingChangesOnly` (version 1.2.0 and later), `ProcessChanges()` writes only the names you added, updated or removed through the object, and checks each one first against the key as the object read it:

- **A conflict is skipped.** If another process changed the name (its value or its kind), added it or removed it after the object read the key, `ProcessChanges()` skips that change, logs a warning and returns False. The kind counts: a String `"5"` where the object read a Dword `5` is a conflict. This is a check, not a lock: a change another process makes in the brief moment between the check and the write is still overwritten.
- **A deleted key is not re-created.** If another process deleted the key after the object last read it (when you got the object, or at the end of a successful `ProcessChanges()`), nothing is added or updated, and the warning says that the key was deleted.
- **A change already made counts as done.** If the key already holds exactly what you staged, value and kind, nothing is written for it.
- **After a False, get the key again.** A skipped change stays staged against the old read, so calling `ProcessChanges()` again on the same object doesn't resolve it. Get the key again, which reads what the other process wrote, and stage your change again only if it should replace theirs.
- **`-WhatIf` and `-Confirm` keep your changes staged.** Under `-WhatIf` (for example, after `$WhatIfPreference = $true` at the prompt), or after a No at a `-Confirm` prompt, nothing is written for the declined changes, they stay staged and `ProcessChanges()` returns True, so a later call writes them. A No to creating a key that doesn't exist yet also skips that key's values, without asking about each one. Without `-PendingChangesOnly`, `ProcessChanges()` works as in version 1.1.0.
- **A `-WhatIf` on your own function doesn't reach `ProcessChanges()`.** `ProcessChanges()` honours `-WhatIf` as the registry cmdlets do, and like them it sees only a `$WhatIfPreference` set in the global scope (for example, at the prompt) or in the module's own scope. A `-WhatIf` or `-Confirm` passed to your own function or script doesn't reach it, with or without `-PendingChangesOnly`. If your function supports `-WhatIf`, check `$PSCmdlet.ShouldProcess()` yourself before calling `ProcessChanges()`.
- **Use `\` between key names.** A key path that contains `/` is refused: `ProcessChanges()` logs an error, writes nothing (it doesn't create or open the key), keeps your staged changes and returns False. `Get-OZORegistryKey` still reads such a path, taking `/` as part of a key name, and without `-PendingChangesOnly`, `ProcessChanges()` is unchanged.

For example, this script writes a new `Version` value and, if another process got there first, starts again from what that process wrote:

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
$null = $ozoRegistryKey.UpdateKeyName("Version", "4.0.0")
If ($ozoRegistryKey.ProcessChanges() -eq $false) {
    # Another process changed Version or deleted the key; read the key again and stage the change again
    $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
    If ($ozoRegistryKey.UpdateKeyName("Version", "4.0.0") -eq $true) { $ozoRegistryKey.ProcessChanges() }
}
```

`UpdateKeyName()` returns False, and stages nothing, if the other process changed the value to another type. If the other process deleted the key, the second object adds `Version` to a new key.

### Where your changes go

Some paths don't lead where you might expect, especially in an elevated session:

- **`HKEY_CURRENT_USER` is the hive of the account the session runs as.** In a session elevated as another account, `HKCU:\` is that account's hive, not the signed-in user's. In a script that runs as SYSTEM, it is `HKEY_USERS\S-1-5-18` (also shown as `HKEY_USERS\.DEFAULT`). To write to the signed-in user's hive, run in that user's own session, which needs no elevation since version 1.2.0.
- **Only `HKEY_CURRENT_USER` is exempt from elevation.** Writing to your own hive by another path, such as `HKEY_USERS\<your SID>`, still needs an elevated session.
- **`HKEY_CLASSES_ROOT` usually writes machine-wide.** `HKCR:\` is a merged view of `HKEY_LOCAL_MACHINE\Software\Classes` and `HKEY_CURRENT_USER\Software\Classes`, and new keys written in an elevated session usually go to `HKEY_LOCAL_MACHINE\Software\Classes`, which affects every user. To choose, write to one of those two paths directly; writing through `HKCR:\` always needs an elevated session.
- **32-bit PowerShell sees the 32-bit registry.** On 64-bit Windows, 32-bit PowerShell is redirected from `HKEY_LOCAL_MACHINE\SOFTWARE` to `HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node`. Use 64-bit PowerShell to read and write the 64-bit keys.

## The registry

<img src="OZORegistryKey.png" alt="Registry Editor with the key HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One selected. The key has two names: (Default), of type REG_SZ with no value set, and Acronym, of type REG_SZ with the value OZO." width="600">

### Definitions

| Term | Definition |
|------|------------|
| Hive | The registry is made of several _hives_, each holding a hierarchy of keys. The image above shows the `HKEY_LOCAL_MACHINE` hive. |
| Key | Each hive holds a hierarchy of _keys_. A key can hold other keys and zero or more _names_. The image above shows the `One Zero One` key, in the `SOFTWARE` key of the `HKEY_LOCAL_MACHINE` hive. |
| Name | Each name in a key is unique. The image above shows the `(Default)` and `Acronym` names in the `One Zero One` key. Windows calls these "values"; this module calls them names, and calls their data the value. |
| Value | The data that a name holds. The image above shows that the `Acronym` name holds the value `OZO`. |
| Type | Each name has a _type_. The image above shows that `Acronym` has the type `REG_SZ`, which this module calls `String`. |

### Types in the registry and PowerShell

Each name has a registry type. This table shows the name this module uses for each type, how Registry Editor shows it, and the PowerShell (.NET) type of its value. When you write a value, its PowerShell type decides the registry type, so cast it when needed.

| Module type | Registry Editor type | PowerShell type | Description |
|-------------|----------------------|-----------------|-------------|
| `Binary` | `REG_BINARY` | `Byte[]` | An array of bytes, such as `[Byte[]](1,2,3)`. |
| `Dword` | `REG_DWORD` | `Int32` | A 32-bit number, such as `5`. The registry stores it unsigned; PowerShell reads values above 2,147,483,647 as negative numbers. |
| `ExpandString` | `REG_EXPAND_SZ` | `String` | A string that holds environment variables, such as `%SystemRoot%\inf`. The module reads it without expanding them, and writes any string that contains `%` as this type. |
| `MultString` | `REG_MULTI_SZ` | `String[]` | An array of strings, such as `[String[]]@("one","two")`. The module spells this type `MultString`; Windows spells it `MultiString`, and `Write-OZORegistryKeyNameValue -Type` accepts both. |
| `Qword` | `REG_QWORD` | `Int64` | A 64-bit number, such as `[Int64]10`. The registry stores it unsigned; PowerShell reads values above 9,223,372,036,854,775,807 as negative numbers. |
| `String` | `REG_SZ` | `String` | A string, such as `"OZO"`. |
| `Unknown` | `REG_LINK`, `REG_RESOURCE_LIST`, `REG_FULL_RESOURCE_DESCRIPTOR` or `REG_RESOURCE_REQUIREMENTS_LIST` | None | A kind of value that .NET can't read. The module reports its type as `Unknown` and returns `Unhandled type` for its value. It never writes such a value, and removes it only when you remove its name with `RemoveKeyName()`. |

### Paths

Registry paths are written in one of two formats. For example, for the `HKEY_LOCAL_MACHINE` hive:

- `HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One`
- `HKLM:\SOFTWARE\One Zero One`

Every function in this module accepts either format. [Convert-OZORegistryPath](Documentation/Convert-OZORegistryPath.md) converts between them and lists the hives the module recognizes.

## Functions

| Function | Description |
|----------|-------------|
| [Convert-OZORegistryPath](Documentation/Convert-OZORegistryPath.md) | Converts a registry path between the short and long hive formats. Also available as `Convert-OZORegistryString`. |
| [Get-OZORegistryKey](Documentation/Get-OZORegistryKey.md) | Gets an object that represents a registry key, for reading and changing its values. |
| [Read-OZORegistryKeyNameType](Documentation/Read-OZORegistryKeyNameType.md) | Gets the type of one name in a registry key. |
| [Read-OZORegistryKeyNameValue](Documentation/Read-OZORegistryKeyNameValue.md) | Gets the value of one name in a registry key. |
| [Write-OZORegistryKeyNameValue](Documentation/Write-OZORegistryKeyNameValue.md) | Adds or updates one name in a registry key. |

Only `Convert-OZORegistryPath` accepts pipeline input.

## Classes

| Class | Description |
|-------|-------------|
| [OZORegistryKey](Documentation/OZORegistryKey.md) | Represents a registry key, and stages changes to its named values until they are written. |
| [OZORegistryKeyName](Documentation/OZORegistryKeyName.md) | Represents one named value in a registry key: its name, type and value. |

## Logging

The module writes its messages to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md): to the One Zero One provider when it is available, and otherwise to the Microsoft-Windows-PowerShell provider with event ID 4100. Messages appear on the console only when you use the `-Display` parameter of `Get-OZORegistryKey` in a user-interactive session.

Log messages name the registry key paths and value names the module works with; the module doesn't log the values itself. A path under `HKEY_USERS` contains a user's security identifier (SID), such as `HKEY_USERS\S-1-5-21-...`, which identifies a person in your directory and so is personal data under laws such as the GDPR. These messages can be read by anyone who can read the event log; see [What not to log](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md#what-not-to-log) in the OZOLogger documentation for who that is, and check that your organisation's retention and privacy rules cover them.

## Running the tests

The unit tests are in the `Tests` folder and use [Pester](https://pester.dev) 5.5 or later. They write to the registry only under Pester's temporary `TestRegistry:` drive (a key under `HKEY_CURRENT_USER\Software\Pester` that Pester removes), and replace the administrator check and the event log with test doubles, so they never need Administrator rights. From the repository root, in a session that isn't elevated, run them in both PowerShell 7 and Windows PowerShell 5.1:

```powershell
pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
```

The script exits with 0 only when every test passes, and refuses to run in an elevated session. To install Pester, run `Install-Module -Name Pester -Scope CurrentUser -Force -SkipPublisherCheck`; `-Force` is needed beside the Pester 3.4.0 that comes with Windows.

To check the code with [PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview), run:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## License

Copyright (C) 2025-2026 Andy Lievertz.

This module is free software, released under the [GNU General Public License, version 3 only (GPL-3.0-only)](LICENSE). It comes with no warranty, to the extent permitted by law; see sections 15 and 16 of the licence. Version 1.2.0 is the first release under version 3; versions 1.1.0 and earlier were released under version 2 of the licence, and keep the licence they shipped with.

## Trademarks

Microsoft, PowerShell and Windows are trademarks of the Microsoft group of companies. Anthropic, Claude and Claude Code are trademarks of Anthropic PBC. This project isn't affiliated with, sponsored by or endorsed by either organisation; their names are used only to identify the software that the module works with or was built with.

## Security

To report a security problem, see [SECURITY.md](SECURITY.md).

## Acknowledgements

Special thanks to my employer, [Sonic Healthcare USA](https://sonichealthcareusa.com), who supports the growth of my PowerShell skillset and enables me to contribute portions of my work product to the PowerShell community.

The maintainer wrote versions 1.0.0 and 1.0.1 of this module. Version 1.1.0 and later were developed with Claude (Anthropic) through Claude Code. The maintainer directed that work and remains responsible for the whole module.
