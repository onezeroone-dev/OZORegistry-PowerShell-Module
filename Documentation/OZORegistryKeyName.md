# OZORegistryKeyName class

Module: [OZORegistry](../README.md)

Represents one named value in a registry key: its name, type and value.

## Definition

```powershell
class OZORegistryKeyName
```

The [OZORegistryKey](OZORegistryKey.md) class creates these objects for each named value it reads, and for each name you stage with `AddKeyName()` or `UpdateKeyName()`. The class is for the module's internal use; you don't need to create its objects yourself.

## Remarks

- The constructor that PowerShell chooses, and so the `Type`, depends on the .NET type of the value. A String that contains a `%` character gets the type `ExpandString`; any other String gets `String`.
- When `OZORegistryKey` reads a String or ExpandString value from the registry, it sets `Type` from the value's kind in the registry instead, so a `REG_SZ` value that contains `%` stays a `String`.
- The module spells the multi-string type `MultString`, and writes it to Windows as `MultiString` (`REG_MULTI_SZ`).
- An array that isn't typed as `[String[]]`, such as `@("one","two")`, matches the String constructor and is stored as one String.

## Constructors

| Name | Description |
|------|-------------|
| `OZORegistryKeyName(String, Byte[])` | Creates a name (the first argument) with a `Binary` value. |
| `OZORegistryKeyName(String, Int32)` | Creates a name with a `Dword` value. |
| `OZORegistryKeyName(String, Int64)` | Creates a name with a `Qword` value. |
| `OZORegistryKeyName(String, String)` | Creates a name with a `String` value, or an `ExpandString` value if it contains `%`. |
| `OZORegistryKeyName(String, String[])` | Creates a name with a `MultString` value. |

## Properties

| Name | Type | Description |
|------|------|-------------|
| `Name` | String | The name of the value in the registry key. |
| `Type` | String | The registry type: `Binary`, `Dword`, `ExpandString`, `MultString`, `Qword` or `String`. |
| `Value` | Byte[], Int32, Int64, String or String[] | The value. The constructor adds this property with the .NET type of the value. |

## Methods

This class has no methods of its own.

## Related Links

- [OZORegistryKey class](OZORegistryKey.md)
- [OZORegistry module](../README.md)
