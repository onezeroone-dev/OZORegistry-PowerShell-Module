# Get-OZORegistryKey

Module: [OZORegistry](../README.md)

Gets an object that represents a registry key, for reading and changing its values.

## Syntax

### Default (Default)

```Syntax
Get-OZORegistryKey
    [-Key] <String>
    [-Display]
    [<CommonParameters>]
```

## Description

The `Get-OZORegistryKey` function returns an [OZORegistryKey](OZORegistryKey.md) object that represents a registry key, whether or not the key exists yet. Use the object's methods to read the value and type of each name, to stage names to add, update or remove, and then to write the staged changes with `ProcessChanges()`. Nothing is written to the registry until you call `ProcessChanges()`.

Before you use `ProcessChanges()`, know these three things:

- **It requires Administrator privileges**, even for keys in `HKEY_CURRENT_USER`. In a session that isn't elevated, it writes nothing and returns False.
- **It makes the key match the object.** It adds new names, then updates changed values, then removes the named values that you removed with `RemoveKeyName()`. If any add or update fails, it removes nothing. See [OZORegistryKey](OZORegistryKey.md#remarks) for the details.
- **Changes made by others in the meantime are overwritten.** It writes the object over the key as it is when you call it. If another process changed a value after the object read the key, the old value is put back; if it removed a value, or the whole key, they are re-created; and `ProcessChanges()` still returns True. Values that another process added are kept. Call `ProcessChanges()` soon after you get the object. A fix is planned.
- **The `(default)` value is outside the module.** The object never reads, changes or removes a key's `(default)` value. A value whose name is the literal text `(default)` is a known exception; see Known issues.

Writing needs an elevated session, so check [where your changes go](../README.md#where-your-changes-go): `HKCU:\` is the elevated account's hive, `HKCR:\` usually writes machine-wide, and 32-bit PowerShell writes to `WOW6432Node`.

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

These commands, run in an elevated session, stage two new names and then write them, creating the `OZO-Docs-Example` key. Each method returns True on success. Because the key doesn't exist yet, the first command also logs an error that the key couldn't be read; this is expected.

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

These commands, run in an elevated session after Example 3, change the value of `Version`, remove `Acronym`, and write both changes. To remove the example key afterwards, run `Remove-Item -LiteralPath "HKCU:\Software\OZO-Docs-Example" -Recurse`.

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
- `ProcessChanges()` requires Administrator privileges even for keys in `HKEY_CURRENT_USER`, which Windows lets an ordinary user write.
- `ProcessChanges()` puts back values that another process changed or removed after the object read the key (re-creating the key if it was deleted), and still returns True. Values that another process added are kept. A fix is planned.
- A value whose name is the literal text `(default)` is read like any other, but writing or removing a value with that name acts on the key's unnamed default value instead.

## Related Links

- [OZORegistryKey class](OZORegistryKey.md)
- [OZORegistryKeyName class](OZORegistryKeyName.md)
- [Write-OZORegistryKeyNameValue](Write-OZORegistryKeyNameValue.md)
- [OZORegistry module](../README.md)
