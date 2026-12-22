# Write-OZORegistryKeyNameValue

Module: [OZORegistry](../README.md)

Adds or updates one name in a registry key.

## Syntax

### Default (Default)

```Syntax
Write-OZORegistryKeyNameValue
    [-Key] <String>
    [-Name] <String>
    [-Value] <Object>
    [[-Type] <String>]
    [<CommonParameters>]
```

## Description

The `Write-OZORegistryKeyNameValue` function adds a name and its value to a registry key, or updates the value of a name that already exists. If the key doesn't exist, the function creates it; the key's parent must already exist. Other names in the key, and its `(default)` value, are left as they are.

**Outside `HKEY_CURRENT_USER`, this function requires Administrator privileges.** For a key in any other hive, in a session that isn't elevated, it writes nothing and returns False. Since version 1.2.0, any session can write to `HKEY_CURRENT_USER`; this check is a convenience, not a security boundary, and the permissions on each key decide what a session can actually write. Check [where your changes go](../README.md#where-your-changes-go): `HKCU:\` is the hive of the account the session runs as (in an elevated session, possibly another account), `HKCR:\` usually writes machine-wide, and 32-bit PowerShell writes to `WOW6432Node`.

The registry type comes from the .NET type of the value, so cast the value when you need a particular type:

| Value | Registry type written |
|-------|-----------------------|
| `[String]`, without a `%` character | `String` (`REG_SZ`) |
| `[String]`, with a `%` character | `ExpandString` (`REG_EXPAND_SZ`) |
| `[Int32]`, such as `5` | `Dword` (`REG_DWORD`) |
| `[Int64]`, such as `[Int64]10` | `Qword` (`REG_QWORD`) |
| `[String[]]`, such as `[String[]]@("one","two")` | `MultString` (`REG_MULTI_SZ`) |
| `[Byte[]]`, such as `[Byte[]](1,2,3)` | `Binary` (`REG_BINARY`) |

An update must keep the name's type: writing a String to a name that holds a Dword fails and returns False.

## Examples

### Example 1: Write a String value

```powershell
Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Acronym" -Value "OZO"
```

```Output
True
```

This command writes the String value `OZO` to the `Acronym` name, and creates the `OZO-Docs-Example` key if it doesn't exist.

### Example 2: Write a Dword and a MultString value

```powershell
Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Retries" -Value 5
Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Servers" -Value ([String[]]@("one","two"))
```

```Output
True
True
```

These commands write the number 5 as a Dword and two strings as a MultString. The `[String[]]` cast is needed: without it, the array is written as one String.

### Example 3: Try to change a value's type

```powershell
Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Retries" -Value "6"
```

```Output
False
```

This command, run after Example 2, fails because `Retries` holds a Dword and `"6"` is a String. To remove the example key afterwards, run `Remove-Item -LiteralPath "HKCU:\Software\OZO-Docs-Example" -Recurse`.

## Parameters

### -Key

Specifies the registry key, in the short (`HKLM:\...`) or long (`HKEY_LOCAL_MACHINE\...`) format.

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

### -Name

Specifies the name to add or update. Names aren't case-sensitive.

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
| Position: | 1 |
| Mandatory: | True |
| Value from pipeline: | False |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### -Type

Specifies a registry type: `Binary`, `Dword`, `ExpandString`, `MultString` (or `MultiString`), `Qword` or `String`. **In this version the parameter is accepted but ignored**, and the type always comes from the .NET type of `Value`; see the Known issues below.

#### Parameter properties

| | |
|---|---|
| Type: | String |
| Default value: | String (ignored) |
| Accepted values: | Binary, Dword, ExpandString, MultString, MultiString, Qword, String |
| Supports wildcards: | False |
| DontShow: | False |

#### Parameter sets

(All)

| | |
|---|---|
| Position: | 3 |
| Mandatory: | False |
| Value from pipeline: | False |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### -Value

Specifies the value to write. Its .NET type sets the registry type, so cast it when needed, for example `[Int64]10` for a Qword or `[String[]]@("one","two")` for a MultString.

#### Parameter properties

| | |
|---|---|
| Type: | Object |
| Default value: | None |
| Supports wildcards: | False |
| DontShow: | False |

#### Parameter sets

(All)

| | |
|---|---|
| Position: | 2 |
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

### System.Boolean

This function returns True on success and False on failure.

## Notes

- Messages are written to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md): to the One Zero One provider when it is available, and otherwise to the Microsoft-Windows-PowerShell provider with event ID 4100.
- Requires Administrator privileges for keys outside `HKEY_CURRENT_USER`.

### Known issues

- **`-Type` is ignored.** For example, `-Value "5" -Type Dword` writes the String `5`, and `-Value 5 -Type String` writes a Dword. A String that contains `%` is always written as an ExpandString. Until this changes, cast `Value` to the type you want, as the table in the Description shows.
- An array that isn't cast to `[String[]]`, such as `@("one","two")`, is written as one String (`one two`), not as a MultString.
- When the key doesn't exist yet, the function logs an Error that the key couldn't be read before it creates the key.
- Writing a value whose name is the literal text `(default)` writes the key's unnamed default value instead.

## Related Links

- [Read-OZORegistryKeyNameValue](Read-OZORegistryKeyNameValue.md)
- [Read-OZORegistryKeyNameType](Read-OZORegistryKeyNameType.md)
- [Get-OZORegistryKey](Get-OZORegistryKey.md)
- [OZORegistry module](../README.md)
