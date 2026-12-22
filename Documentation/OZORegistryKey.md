# OZORegistryKey class

Module: [OZORegistry](../README.md)

Represents a registry key, and stages changes to its named values until they are written.

## Definition

```powershell
class OZORegistryKey
```

[Get-OZORegistryKey](Get-OZORegistryKey.md) returns an `OZORegistryKey` object. `Import-Module` doesn't make PowerShell classes available to the caller, so use `Get-OZORegistryKey` rather than creating the object directly.

## Examples

### Example 1: Stage changes and write them

```powershell
$ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
$ozoRegistryKey.AddKeyName("Version","1.0.0")
$ozoRegistryKey.AddKeyName("Retries",5)
$ozoRegistryKey.ProcessChanges()
$ozoRegistryKey.ReturnKeyNameType("Retries")
```

```Output
True
True
True
Dword
```

These commands, run in an elevated session, stage a String and a Dword, write them (creating the key), and then get the type of `Retries`. To remove the example key afterwards, run `Remove-Item -LiteralPath "HKCU:\Software\OZO-Docs-Example" -Recurse`.

For more examples, see [Get-OZORegistryKey](Get-OZORegistryKey.md#examples).

## Remarks

- **The object holds a list of names.** The constructor reads every named value in the key into a list of [OZORegistryKeyName](OZORegistryKeyName.md) objects. `AddKeyName()`, `UpdateKeyName()` and `RemoveKeyName()` change only that list; nothing is written to the registry until you call `ProcessChanges()`.
- **The `(default)` value is outside the module.** The object never reads, changes or removes it.
- The type of each name comes from the .NET type of its value; see [OZORegistryKeyName](OZORegistryKeyName.md). A value of a kind that .NET can't read has the type `Unknown` and no value: `ProcessChanges()` never writes it, `UpdateKeyName()` refuses it, and it is removed only if you remove its name. `UpdateKeyName()` refuses a value whose .NET type differs from the current one.
- Names are compared without regard to letter case, as Windows does. A change of letter case in a value is written.
- Messages are written to the Windows event log through [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md), and to the console when `Display` is True in a user-interactive session. The table that `Display` shows includes every value, and a transcript records it, so don't turn it on for keys that hold secrets.

### How ProcessChanges writes

`ProcessChanges()` makes the key match the list:

1. It checks that the session is elevated. **Administrator privileges are required**, even for keys in `HKEY_CURRENT_USER`; without them, it writes nothing, logs an error and returns False.
2. If the key doesn't exist, it creates the key (the key's parent must already exist) and adds every name in the list.
3. If the key exists, it reads the key's current named values, and then:
   1. adds the names in the list that the key doesn't have;
   2. updates the values in the list that differ from the key's;
   3. removes every named value that was in the key when the object read it and isn't in the list, but only if every add and update succeeded and `namesRead` is True.
4. It returns True if every change was written. The object then reads the key again, so it matches the registry (a key it created now has `keyExists` True). If any change failed, it returns False and keeps the list, so you can correct the problem and call `ProcessChanges()` again.

The writes aren't a transaction. If an add or update fails, the changes written before it stay in the registry, and the removals are skipped. Each failure is logged with its reason, but never with the value.

Steps 2, 3.1 and 3.2 compare the list with the key **as it is when you call `ProcessChanges()`**, not as it was when the object read it. So if another process changed a value in the meantime, the old value is put back; if it removed a value, or the whole key, they are re-created; and `ProcessChanges()` still returns True. Values that another process added in the meantime are kept, because step 3.3 removes only values that the object read. This is still the default, so existing scripts keep working. To protect other processes' changes, set `PendingChangesOnly` (next section). Otherwise, call `ProcessChanges()` soon after you get the object.

### How ProcessChanges writes when PendingChangesOnly is True

`AddKeyName()`, `UpdateKeyName()` and `RemoveKeyName()` record each name they change, whatever the setting. When `PendingChangesOnly` is True (from `Get-OZORegistryKey -PendingChangesOnly`, or `SetPendingChangesOnly($true)`; version 1.2.0 and later), `ProcessChanges()` writes only those names, and leaves every other value in the key alone, whoever changed it:

1. It checks elevation and the key path, as above.
2. It opens the key once, and writes every change through that one handle, which it closes on every path. If the key doesn't exist, it creates it, but only if its parent exists (as `New-Item` does) and the key didn't exist when the object read it. If another process deleted the key after the read, nothing is added, a warning is logged and it returns False.
3. Before each change, it compares the name in the key now with the name as the object read it (the conflict check):
   - if the key already holds what you asked for (for example, another process made the same change), nothing is written and the change counts as done;
   - if another process changed, added or removed the name in the meantime, the change is skipped, a warning is logged, and `ProcessChanges()` returns False;
   - an update that would change the value's kind (for example, a name removed and added back as another type) fails with a type mismatch, as without the setting.
4. It adds, then updates, then removes; if any add or update fails, it removes nothing.
5. Names are passed to Windows exactly, so wildcard characters and a value literally named `(default)` mean what they say. The unnamed `(default)` value is never written or removed.
6. If every change was written, the object reads the key again, as above. If not, the changes that failed or were skipped stay pending, and the ones written are recorded as the new state for the next check. A skipped change stays skipped on every later call, because the key still differs from the object's read; get the key again to start over.

Under `-WhatIf`, nothing is written, as with the registry cmdlets that the default uses; `ProcessChanges()` then returns True and reads the key again, so the staged changes are cleared, as the default does for an existing key. For a key that doesn't exist yet, it returns True, where the default returns False.

Writing needs an elevated session, so check [where your changes go](../README.md#where-your-changes-go): `HKCU:\` is the elevated account's hive, `HKCR:\` usually writes machine-wide, and 32-bit PowerShell writes to `WOW6432Node`.

### Known issues

- By default, `ProcessChanges()` puts back values that another process changed or removed after the object read the key (re-creating the key if it was deleted), and still returns True. Values that another process added are kept. Set `PendingChangesOnly` to avoid this.
- By default, a value whose name is the literal text `(default)` is read like any other, but writing or removing a value with that name through `ProcessChanges()` acts on the key's unnamed default value instead. When `PendingChangesOnly` is True, it acts on the value with that name.
- `SetDisplay($true)` turns on the table of names, but not the console messages, which only the `-Display` parameter of `Get-OZORegistryKey` turns on.
- For a name the key doesn't contain, `ReturnKeyNameType()` returns `Unsupported`, where `ReturnKeyNameValue()` returns `Name not found in Key`.
- A key with no named values, or only a `(default)` value, has `namesRead` False.
- When the key doesn't exist yet, the constructor logs an Error that the key couldn't be read.

## Constructors

| Name | Description |
|------|-------------|
| `OZORegistryKey(String, Boolean)` | Creates an object for the key path (the first argument), with console output on or off (the second argument). `PendingChangesOnly` is False. `Get-OZORegistryKey` calls it. |
| `OZORegistryKey(String, Boolean, Boolean)` | As above, and sets `PendingChangesOnly` (the third argument). `Get-OZORegistryKey -PendingChangesOnly` calls it. Version 1.2.0 and later. |

## Properties

| Name | Type | Description |
|------|------|-------------|
| `Display` | Boolean | True if the table of names is shown in user-interactive sessions. Set it with `SetDisplay()`. |
| `Key` | PSCustomObject | (Hidden) The registry key that was read, or null if it couldn't be read. |
| `keyExists` | Boolean | True if the key exists. False means the object represents a new key. |
| `keyPath` | String | The key path in the form the registry provider uses, such as `Registry::HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One`. |
| `keyPathValid` | Boolean | True if the key path starts with a recognized hive. If it's False, nothing can be read or written. |
| `Logger` | PSCustomObject | (Hidden) The OZOLogger object that writes the messages. |
| `Names` | List[PSCustomObject] | (Hidden) The [OZORegistryKeyName](OZORegistryKeyName.md) objects for the key's named values, with any staged changes. |
| `namesRead` | Boolean | True if the key exists and all its named values were read. |
| `PendingChangesOnly` | Boolean | True if `ProcessChanges()` writes only the pending changes, with the conflict check. Set it with `SetPendingChangesOnly()`. Version 1.2.0 and later. |
| `pendingNames` | List[String] | (Hidden) The names changed since the last fully successful `ProcessChanges()`, recorded whatever the setting. |
| `readNames` | List[String] | (Hidden) The named values in the key when it was last read; the default `ProcessChanges()` removes only these. |
| `readValues` | Hashtable | (Hidden) The value and kind of each named value when the key was last read, for the conflict check. |

## Methods

| Name | Description |
|------|-------------|
| `AddKeyName(String, Object)` | Stages a new name (the first argument) with a value (the second argument). Returns False, and stages nothing, if the name already exists. |
| `ApplyPendingChange(Object, PSCustomObject)` | (Hidden) Checks one pending change against the key and writes it through the handle. Returns True if it was written or already done. |
| `ConvertToValueKind(String)` | (Hidden, static) Returns the Windows name for a type, changing `MultString` to `MultiString`. |
| `DisplayKey()` | Shows the table of names, and a note when changes are pending, if `Display` is True and the session is user-interactive. |
| `HasName(String)` | (Hidden) Returns True if the list contains the name. |
| `Initialize(String, Boolean, Boolean)` | (Hidden) The constructors' shared body. |
| `NewPendingChange(String)` | (Hidden) Works out whether a pending name is an add, an update, a removal or nothing to do. |
| `ProcessChanges()` | Writes the staged changes: by default making the key match the list, or only the pending changes when `PendingChangesOnly` is True. Returns True if every change was written. |
| `ProcessPendingChanges()` | (Hidden) Writes only the pending changes, through one handle, with the conflict check. `ProcessChanges()` calls it when `PendingChangesOnly` is True. |
| `ReadKey()` | (Hidden) Reads the key. Returns True on success. |
| `ReadKeyNames()` | (Hidden) Reads the key's named values into the list. Returns True if there were any and all were read. |
| `ReadValueNames()` | (Hidden) Returns the names of the key's named values, without `(default)`. |
| `ReadValueState(Object, String)` | (Hidden, static) Returns a name's value and kind in a key, or null if the key doesn't have it. |
| `RecordPendingName(String)` | (Hidden) Records a name as pending. |
| `RemoveKeyName(String)` | Stages the removal of a name. Returns False if the name isn't in the list. |
| `RemovePendingName(String)` | (Hidden) Removes a name from the pending names. |
| `ReturnKeyNameType(Object)` | Returns the type of a name, or a status string; see [Read-OZORegistryKeyNameType](Read-OZORegistryKeyNameType.md). |
| `ReturnKeyNameValue(Object)` | Returns the value of a name, or a status string; see [Read-OZORegistryKeyNameValue](Read-OZORegistryKeyNameValue.md). Staged changes are included. |
| `SetDisplay(Boolean)` | Sets `Display`. |
| `SetPendingChangesOnly(Boolean)` | Sets `PendingChangesOnly`. Version 1.2.0 and later. |
| `StatesEqual(PSCustomObject, PSCustomObject, Boolean)` | (Hidden, static) Returns True if two value states are equal, with or without their kinds. |
| `UpdateKeyName(String, Object)` | Stages a new value for a name, or adds the name if it isn't in the list. Returns False if the new value's .NET type differs from the current one. |
| `ValidateKeyPath(String)` | (Hidden) Checks the key path and sets `keyPath`. Returns True if the path is valid. |
| `ValuesEqual(Object, Object)` | (Hidden, static) Returns True if two values are equal, comparing strings with letter case and arrays element by element. |

## Related Links

- [Get-OZORegistryKey](Get-OZORegistryKey.md)
- [OZORegistryKeyName class](OZORegistryKeyName.md)
- [OZORegistry module](../README.md)
