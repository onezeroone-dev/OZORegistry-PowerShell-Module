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
|2025-Jun-04|1.0.1|Minor documentation corrections.|
|2025-Jun-01|1.0.0|Initial release including `Convert-OZORegistryString`,`Get-OZORegistryKey`,`Read-OZORegistryKeyNameValue`,`Read-OZORegistryKeyNameType`,and `Write-OZORegistryKeyNameValue`.|
