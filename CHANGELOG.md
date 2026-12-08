# OZORegistry PowerShell Module Change Log

## Upgrading from version 1.0.1 or earlier
The next release after version 1.0.1 will be signed with a new code-signing certificate, `CN=Lievertz Andrew Hubert` (issued by Sectigo). Version 1.0.1 and earlier were signed with `CN=Andrew Lievertz` (issued by SSL.com); that certificate expired on 2025-11-16, but its signatures stay valid through their timestamps. Because the publisher changed, `Install-Module` and `Update-Module` refuse to replace an installed version 1.0.1 or earlier: the error says the new version "is not catalog signed" and suggests `-SkipPublisherCheck`. This is PowerShellGet's guard against another publisher taking over a module, and it applies to the module's dependencies in the same way.

To upgrade, either uninstall the older versions first:

```powershell
Uninstall-Module -Name OZORegistry -AllVersions
Install-Module -Name OZORegistry
```

Or check the new version's signature first, and then install it with the publisher check skipped:

```powershell
Save-Module -Name OZORegistry -Path "$env:TEMP\OZORegistry-Check"
Get-ChildItem -Path "$env:TEMP\OZORegistry-Check\OZORegistry" -Filter '*.psm1' -Recurse | Get-AuthenticodeSignature | Format-List -Property Status, SignerCertificate
Install-Module -Name OZORegistry -SkipPublisherCheck
```

Skip the check only when the `Status` is `Valid` and the signer is `CN=Lievertz Andrew Hubert`.

## Versions
|Date|Version|Comment|
|----|-------|-------|
|2026-Dec-08|1.1.0|Exported `Convert-OZORegistryPath`, which version 1.0.x documented but didn't export; `Convert-OZORegistryString`, the name the 1.0.x manifest listed, now works as an alias of it. `Convert-OZORegistryPath` accepts a lowercase hive name and pipeline input, as its help says, and changes only the hive at the start of the path. Fixed reading and writing keys that have a `(default)` value as well as named values (an error in 1.0.x); the `(default)` value is never read, changed or removed, and writing to a key whose only value is `(default)` now reports success. Fixed writing `MultString` (REG_MULTI_SZ) values, which failed in 1.0.x; `-Type` also accepts `MultiString`. String values are now reported as `String` or `ExpandString` from their kind in the registry, not from whether they contain `%`, so a REG_SZ value containing `%` can be updated. Key and value names containing `*`, `?`, `[` or `]` are no longer treated as wildcards: removing a value named `a*` no longer removes every value whose name starts with `a`. `ProcessChanges()` writes a change of letter case, no longer rewrites unchanged multi-string, binary or expandable-string values, never removes values when the key's names couldn't all be read, returns False instead of throwing for an invalid key path in Windows PowerShell 5.1, and leaves the object matching the registry after success (a key it created now reads as existing). `Write-OZORegistryKeyNameValue` returns False instead of nothing when the value's type doesn't match the existing value. Declared Desktop and Core editions; added strict mode and Pester tests. Clarified licence notices: GPL-2.0-only (unchanged in substance from earlier versions, which named GPL version 2), and added a copyright line and a copy of the licence in the module folder. Rewrote the help and the documentation pages: every function has a real synopsis, and examples that used parameter and method names that don't exist are corrected; documented that writing requires Administrator privileges (even in `HKEY_CURRENT_USER`), that `ProcessChanges()` removes every named value that isn't in the object, that the `(default)` value is outside the module, and that `-Type` is accepted but ignored. Corrected a typo in a log message. `ProcessChanges()` now adds and updates values before it removes any, and removes nothing if an add or update fails. Error messages in the log now give the reason for a failure, but never the value. `ProcessChanges()` keeps values that another process added after the object read the key, as 1.0.x did. A key with a value of a kind .NET can't read (such as REG_LINK or REG_RESOURCE_LIST) no longer makes every function fail; such a value is reported as type `Unknown`, and is never written, and removed only when you remove its name. Fixed a missing key whose name contains `[` or `]` being reported as existing in Windows PowerShell 5.1. Known issues: `ProcessChanges()` puts back values that another process changed after the object read the key (as 1.0.x did) and re-creates values or a key that another process removed (1.0.x stopped with an error when a value had been removed), and still returns True; and writing or removing a value whose name is the literal text `(default)` acts on the key's unnamed default value instead. A fix for both is planned.|
|2025-Jun-04|1.0.1|Minor documentation corrections.|
|2025-Jun-01|1.0.0|Initial release including `Convert-OZORegistryString`, `Get-OZORegistryKey`, `Read-OZORegistryKeyNameValue`, `Read-OZORegistryKeyNameType`, and `Write-OZORegistryKeyNameValue`.|
