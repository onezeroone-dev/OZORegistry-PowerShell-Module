# Convert-OZORegistryPath

Module: [OZORegistry](../README.md)

Converts a registry path between the short and long hive formats.

## Syntax

### Default (Default)

```Syntax
Convert-OZORegistryPath
    [-RegistryPath] <String>
    [<CommonParameters>]
```

## Aliases

This function has the following alias:

- `Convert-OZORegistryString`

## Description

The `Convert-OZORegistryPath` function converts a registry path that starts with a short hive name, such as `HKLM:\`, to the long format, such as `HKEY_LOCAL_MACHINE\`, and converts a path in the long format to the short format. It recognizes these hives in any letter case:

| Short format | Long format |
|--------------|-------------|
| `HKCR:` | `HKEY_CLASSES_ROOT` |
| `HKCU:` | `HKEY_CURRENT_USER` |
| `HKLM:` | `HKEY_LOCAL_MACHINE` |
| `HKU:` | `HKEY_USERS` |
| `HKCC:` | `HKEY_CURRENT_CONFIG` |

Only the hive at the start of the path changes; the rest of the path is returned as it was given. A path that doesn't start with a recognized hive is returned unchanged.

## Examples

### Example 1: Convert a long path to the short format

```powershell
Convert-OZORegistryPath -RegistryPath "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion"
```

```Output
HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion
```

This command converts a path that starts with `HKEY_LOCAL_MACHINE` to the short format.

### Example 2: Convert a short path to the long format

```powershell
Convert-OZORegistryPath -RegistryPath "HKCU:\Software\Microsoft\Windows\CurrentVersion"
```

```Output
HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion
```

This command converts a path that starts with `HKCU:` to the long format.

### Example 3: Convert paths from the pipeline

```powershell
"HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One", "hkcu:\Software\Example" | Convert-OZORegistryPath
```

```Output
HKLM:\SOFTWARE\One Zero One
HKEY_CURRENT_USER\Software\Example
```

This command converts two piped paths, one in each format. The lowercase `hkcu:` is recognized.

## Parameters

### -RegistryPath

Specifies the registry path to convert. You can pipe one or more paths to this function.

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
| Value from pipeline: | True |
| Value from pipeline by property name: | False |
| Value from remaining arguments: | False |

### CommonParameters

This function supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_commonparameters).

## Inputs

### System.String

You can pipe registry paths to this function.

## Outputs

### System.String

This function returns the converted path for each input path.

## Notes

- Version 1.1.0 is the first version that exports this function. In versions 1.0.0 and 1.0.1 it wasn't available outside the module, and the name the module manifest listed instead, `Convert-OZORegistryString`, didn't exist. Since 1.1.0, `Convert-OZORegistryString` is an alias of this function, so scripts written for that name work.

## Related Links

- [Get-OZORegistryKey](Get-OZORegistryKey.md)
- [OZORegistry module](../README.md)
