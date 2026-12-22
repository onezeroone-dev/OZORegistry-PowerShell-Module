# Get-OZORegistryKey

Module: [OZORegistry](../README.md)

Gets an object that represents a registry key, for reading and changing its values.

## Syntax

### Default (Default)

```Syntax
Get-OZORegistryKey
    [-Key] <String>
    [-Display]
    [-PendingChangesOnly]
    [<CommonParameters>]
```

## Description

The `Get-OZORegistryKey` function returns an [OZORegistryKey](OZORegistryKey.md) object that represents a registry key, whether or not the key exists yet. Use the object's methods to read the value and type of each name, to stage names to add, update or remove, and then to write the staged changes with `ProcessChanges()`. Nothing is written to the registry until you call `ProcessChanges()`.

Before you use `ProcessChanges()`, know these four things:

- **Outside `HKEY_CURRENT_USER`, it requires Administrator privileges.** For a key in any other hive, in a session that isn't elevated, it writes nothing, logs an error and returns False. Since version 1.2.0, any session can write to `HKEY_CURRENT_USER`. This check is a convenience, not a security boundary: the permissions on each key decide what a session can actually write, in any hive.
- **It makes the key match the object.** It adds new names, then updates changed values, then removes the named values that you removed with `RemoveKeyName()`. If any add or update fails, it removes nothing. See [OZORegistryKey](OZORegistryKey.md#remarks) for the details.
- **Changes made by others in the meantime are overwritten.** It writes the object over the key as it is when you call it. If another process changed a value after the object read the key, the old value is put back; if it removed a value, or the whole key, they are re-created; and `ProcessChanges()` still returns True. Values that another process added are kept. This is still the default, so existing scripts keep working. To protect other processes' changes, use `Get-OZORegistryKey -PendingChangesOnly` (version 1.2.0 and later), which writes only the changes you made through the object and leaves every other value alone; if another process also changed a name you changed, it skips that change, logs a warning and returns False; get the key again before you retry (see Examples 5 and 6). Otherwise, call `ProcessChanges()` soon after you get the object.
- **The `(default)` value is outside the module.** The object never reads, changes or removes a key's `(default)` value. A value whose name is the literal text `(default)` is a known exception; see Known issues.

Check [where your changes go](../README.md#where-your-changes-go): `HKCU:\` is the hive of the account the session runs as (in an elevated session, possibly another account), `HKCR:\` usually writes machine-wide, and 32-bit PowerShell writes to `WOW6432Node`.

This function, and the object it returns, are the most flexible way to use this module. For a single value, [Read-OZORegistryKeyNameValue](Read-OZORegistryKeyNameValue.md) and [Write-OZORegistryKeyNameValue](Write-OZORegistryKeyNameValue.md) are simpler.

## Examples

### Example 1: Get a key and show its names

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion" -Display
```

```Output
Using key path Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion.
Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion exists and all names read.

Name                     Type         Value
----                     ----         -----
ProgramFilesDir          String       C:\Program Files
CommonFilesDir           String       C:\Program Files\Common Files
ProgramFilesDir (x86)    String       C:\Program Files (x86)
CommonFilesDir (x86)     String       C:\Program Files (x86)\Common Files
CommonW6432Dir           String       C:\Program Files\Common Files
DevicePath               ExpandString %SystemRoot%\inf
MediaPathUnexpanded      ExpandString %SystemRoot%\Media
ProgramFilesPath         ExpandString %ProgramFiles%
ProgramW6432Dir          String       C:\Program Files
SM_ConfigureProgramsName String       Set Program Access and Defaults
SM_GamesName             String       Games
```

This command gets an object that represents the `CurrentVersion` key. Because of `-Display`, it writes its messages and a table of the key's names and values to the console. The names and values differ from one computer to another. Without `-Display`, the function writes nothing to the console.

### Example 2: Read the value and type of a name

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion"
$ozoRegistryKey.ReturnKeyNameValue("ProgramFilesDir")
$ozoRegistryKey.ReturnKeyNameType("ProgramFilesDir")
```

```Output
C:\Program Files
String
```

These commands get the value and the type of the `ProgramFilesDir` name.

### Example 3: Create a key with two names

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
$ozoRegistryKey.AddKeyName("Version","1.0.0")
$ozoRegistryKey.AddKeyName("Acronym","OZO")
$ozoRegistryKey.ProcessChanges()
```

```Output
True
True
True
```

These commands stage two new names and then write them, creating the `OZO-Docs-Example` key. Each method returns True on success. Because the key doesn't exist yet, the first command also logs an error that the key couldn't be read; this is expected.

### Example 4: Update one name and remove another

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
$ozoRegistryKey.UpdateKeyName("Version","2.0.0")
$ozoRegistryKey.RemoveKeyName("Acronym")
$ozoRegistryKey.ProcessChanges()
```

```Output
True
True
True
```

These commands, run after Example 3, change the value of `Version`, remove `Acronym`, and write both changes. To remove the example key afterwards, run `Remove-Item -LiteralPath "HKCU:\Software\OZO-Docs-Example" -Recurse`.

### Example 5: Write only your own changes

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
$ozoRegistryKey.UpdateKeyName("Version","3.0.0")
$ozoRegistryKey.ProcessChanges()
```

```Output
True
True
```

These commands, run after Example 3, write only the new value of `Version`. Values that another process added, changed or removed in the key since the object read it are left as they are. If that process also changed `Version`, nothing is written for it: `ProcessChanges()` logs a warning and returns False, and you get the key again to start over, as Example 6 shows.

### Example 6: Get the key again after a conflict

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
$null = $ozoRegistryKey.UpdateKeyName("Version","4.0.0")
If ($ozoRegistryKey.ProcessChanges() -eq $false) {
    # Another process changed Version or deleted the key; read the key again and stage the change again
    $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
    If ($ozoRegistryKey.UpdateKeyName("Version","4.0.0") -eq $true) { $ozoRegistryKey.ProcessChanges() }
}
```

These commands, run after Example 3, write a new value of `Version`; when the first `ProcessChanges()` succeeds, they show nothing. If it returns False, because another process changed `Version` (its value or its kind) or deleted the key after the object read it, the commands get the key again, which reads what the other process wrote, then stage the change again and write it. Calling `ProcessChanges()` again on the first object isn't enough: the skipped change stays staged against the old read. Retry only if your value should replace the other process's. `UpdateKeyName()` returns False, and stages nothing, if the other process changed the value to another type; if it deleted the key, the second object adds `Version` to a new key.

## Parameters

### -Display

Indicates that this function, and the object it returns, write messages and a table of the key's names and values to the console. The console output appears only in user-interactive sessions, and a transcript records it. The object's methods show the table again after each change while `Display` is True. Don't use `-Display` for keys that hold secrets.

#### Parameter properties

| | |
|---|---|
| Type: | SwitchParameter |
| Default value: | False |
| Supports wildcards: | False |
| DontShow: | False |

#### Parameter sets

(All)

| | |
|---|---|
| Position: | Named |
| Mandatory: | False |
| Value from pipeline: | False |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### -Key

Specifies the registry key, in the short (`HKLM:\...`) or long (`HKEY_LOCAL_MACHINE\...`) format. The key can be an existing key or a new one. See [Convert-OZORegistryPath](Convert-OZORegistryPath.md) for the hives the module recognizes.

#### Parameter properties

| | |
|---|---|
| Type: | String |
| Default value: | None |
| Supports wildcards: | False |
| DontShow: | False |

#### Parameter sets

(All)

| | |
|---|---|
| Position: | 0 |
| Mandatory: | True |
| Value from pipeline: | False |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### -PendingChangesOnly

Indicates that the object's `ProcessChanges()` method writes only the changes made through its `AddKeyName()`, `UpdateKeyName()` and `RemoveKeyName()` methods, through one registry key handle, and never puts back or removes a value that another process changed, added or removed. Before each change, it checks the name against the key as the object read it: if another process changed that name in the meantime (its value or its kind, so a String `"5"` where it read a Dword `5` counts as changed), added it or removed it, it skips the change, logs a warning and returns False, and the change stays pending; get the key again to start over (Example 6). If another process deleted the key after the object last read it (when you got the object, or at the end of a successful `ProcessChanges()`), nothing is added or updated, and the warning says the key was deleted. A change that another process already made, with the same value and kind, is treated as done. As without this parameter, it adds, then updates, then removes, and removes nothing if an add or update fails, and the key's parent must already exist. The conflict check is a check, not a lock: a change another process makes between the check and the write is still overwritten. A key path that contains `/` is refused, because `/` isn't a key separator on this path: `ProcessChanges()` logs an error asking for `\` between key names, writes nothing (it doesn't create or open the key), keeps the staged changes and returns False; `Get-OZORegistryKey` still reads such a path, taking `/` as part of a key name. It honours `-WhatIf` and `-Confirm` as the registry cmdlets do, and like them sees only a `$WhatIfPreference` set in the global scope (for example, at the prompt) or in the module's own scope; a `-WhatIf` or `-Confirm` passed to your own function or script doesn't reach it. If your function supports `-WhatIf`, check `$PSCmdlet.ShouldProcess()` yourself before calling `ProcessChanges()`. It keeps declined changes: under `-WhatIf`, or after a No at a `-Confirm` prompt, nothing is written for them, they stay staged and `ProcessChanges()` returns True, so a later call writes them. A No to creating a key that doesn't exist yet also skips that key's values, without asking about each one. The object's `PendingChangesOnly` property and `SetPendingChangesOnly()` method show and change the setting. Available in version 1.2.0 and later.

#### Parameter properties

| | |
|---|---|
| Type: | SwitchParameter |
| Default value: | False |
| Supports wildcards: | False |
| DontShow: | False |

#### Parameter sets

(All)

| | |
|---|---|
| Position: | Named |
| Mandatory: | False |
| Value from pipeline: | False |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### CommonParameters

This function supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_commonparameters).

## Inputs

### None

You can't pipe objects to this function.

## Outputs

### OZORegistryKey

This function returns an object that represents the registry key. See the [OZORegistryKey class](OZORegistryKey.md) for its properties and methods.

## Notes

- Messages are written to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md): to the One Zero One provider when it is available, and otherwise to the Microsoft-Windows-PowerShell provider with event ID 4100.
- When `ProcessChanges()` creates a key, the key's parent must already exist.

### Known issues

- When the key doesn't exist yet, the function logs an Error that the key couldn't be read, even though creating a new key is a normal use.
- By default, `ProcessChanges()` puts back values that another process changed or removed after the object read the key (re-creating the key if it was deleted), and still returns True. Values that another process added are kept. Use `-PendingChangesOnly` to avoid this.
- By default, a value whose name is the literal text `(default)` is read like any other, but writing or removing a value with that name acts on the key's unnamed default value instead. With `-PendingChangesOnly`, it acts on the value with that name.

## Related Links

- [OZORegistryKey class](OZORegistryKey.md)
- [OZORegistryKeyName class](OZORegistryKeyName.md)
- [Write-OZORegistryKeyNameValue](Write-OZORegistryKeyNameValue.md)
- [OZORegistry module](../README.md)
