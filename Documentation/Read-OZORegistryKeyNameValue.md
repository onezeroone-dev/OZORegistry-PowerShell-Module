# Read-OZORegistryKeyNameValue

Module: [OZORegistry](../README.md)

Gets the value of one name in a registry key.

## Syntax

### Default (Default)

```Syntax
Read-OZORegistryKeyNameValue
    [-Key] <String>
    [-Name] <String>
    [<CommonParameters>]
```

## Description

The `Read-OZORegistryKeyNameValue` function returns the value of one name in a registry key, as the .NET type that matches its registry type (see [Types in the registry and PowerShell](../README.md#types-in-the-registry-and-powershell)). An `ExpandString` value is returned as stored, without expanding its environment variables.

If the value can't be returned, the function returns one of these status strings instead:

| Status string | Meaning |
|---------------|---------|
| `Key path is not valid` | The key doesn't start with a recognized hive. |
| `Key not found` | The key doesn't exist, or can't be read. |
| `Could not read key names` | The key has no named values, or some of its names couldn't be read. |
| `Name not found in Key` | The key doesn't contain the name. |
| `Unhandled type` | The value's type isn't one the module handles. |

## Examples

### Example 1: Get a String value

```powershell
Read-OZORegistryKeyNameValue -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
```

```Output
C:\Program Files
```

This command gets the value of the `ProgramFilesDir` name.

### Example 2: Get an ExpandString value without expanding it

```powershell
Read-OZORegistryKeyNameValue -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "DevicePath"
```

```Output
%SystemRoot%\inf
```

This command gets the value of the `DevicePath` name, an `ExpandString`, with `%SystemRoot%` left as it is.

### Example 3: Get a status string for a name that doesn't exist

```powershell
Read-OZORegistryKeyNameValue -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "NoSuchName"
```

```Output
Name not found in Key
```

This command asks for a name that the key doesn't contain, and gets a status string instead of a value.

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

Specifies the name whose value to get. Names aren't case-sensitive.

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

### CommonParameters

This function supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_commonparameters).

## Inputs

### None

You can't pipe objects to this function.

## Outputs

### System.Byte[], System.Int32, System.Int64, System.String or System.String[]

This function returns the value as the type that matches its registry type, or a status string.

## Notes

- Reading doesn't require Administrator privileges, unless the key's permissions require them.
- In 32-bit PowerShell on 64-bit Windows, `HKEY_LOCAL_MACHINE\SOFTWARE` is redirected to `HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node`; see [where your changes go](../README.md#where-your-changes-go).
- The `(default)` value of a key can't be read with this function.
- Messages are written to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md): to the One Zero One provider when it is available, and otherwise to the Microsoft-Windows-PowerShell provider with event ID 4100.

### Known issues

- A status string can't be told apart from a String value that has the same text.
- A key with no named values returns `Could not read key names` rather than `Name not found in Key`.

## Related Links

- [Read-OZORegistryKeyNameType](Read-OZORegistryKeyNameType.md)
- [Write-OZORegistryKeyNameValue](Write-OZORegistryKeyNameValue.md)
- [Get-OZORegistryKey](Get-OZORegistryKey.md)
- [OZORegistry module](../README.md)
