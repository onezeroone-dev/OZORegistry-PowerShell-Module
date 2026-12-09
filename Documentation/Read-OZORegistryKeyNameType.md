# Read-OZORegistryKeyNameType

Module: [OZORegistry](../README.md)

Gets the type of one name in a registry key.

## Syntax

### Default (Default)

```Syntax
Read-OZORegistryKeyNameType
    [-Key] <String>
    [-Name] <String>
    [<CommonParameters>]
```

## Description

The `Read-OZORegistryKeyNameType` function returns the type of one name in a registry key: `Binary`, `Dword`, `ExpandString`, `MultString`, `Qword` or `String` (see [Types in the registry and PowerShell](../README.md#types-in-the-registry-and-powershell)). The module spells the multi-string type `MultString`. A value of a kind that .NET can't read, such as `REG_LINK` or `REG_RESOURCE_LIST`, has the type `Unknown`.

If the type can't be returned, the function returns one of these status strings instead:

| Status string | Meaning |
|---------------|---------|
| `Key path is not valid` | The key doesn't start with a recognized hive. |
| `Key not found` | The key doesn't exist, or can't be read. |
| `Could not read key names` | The key has no named values, or some of its names couldn't be read. |
| `Unsupported` | The key doesn't contain the name. |

## Examples

### Example 1: Get the type of a String value

```powershell
Read-OZORegistryKeyNameType -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
```

```Output
String
```

This command gets the type of the `ProgramFilesDir` name.

### Example 2: Get the type of an ExpandString value

```powershell
Read-OZORegistryKeyNameType -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "DevicePath"
```

```Output
ExpandString
```

This command gets the type of the `DevicePath` name, which is stored as `REG_EXPAND_SZ`.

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

Specifies the name whose type to get. Names aren't case-sensitive.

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

### System.String

This function returns the type, or a status string.

## Notes

- Reading doesn't require Administrator privileges, unless the key's permissions require them.
- In 32-bit PowerShell on 64-bit Windows, `HKEY_LOCAL_MACHINE\SOFTWARE` is redirected to `HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node`; see [where your changes go](../README.md#where-your-changes-go).
- Messages are written to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md): to the One Zero One provider when it is available, and otherwise to the Microsoft-Windows-PowerShell provider with event ID 4100.

### Known issues

- For a name the key doesn't contain, the function returns `Unsupported`, where [Read-OZORegistryKeyNameValue](Read-OZORegistryKeyNameValue.md) returns `Name not found in Key`.
- A key with no named values returns `Could not read key names`.
- Registry types the module doesn't model, such as `REG_NONE`, are reported as `Binary`.

## Related Links

- [Read-OZORegistryKeyNameValue](Read-OZORegistryKeyNameValue.md)
- [Write-OZORegistryKeyNameValue](Write-OZORegistryKeyNameValue.md)
- [OZORegistry module](../README.md)
