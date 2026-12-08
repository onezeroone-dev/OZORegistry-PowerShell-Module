# OZORegistry PowerShell Module Installation, Usage, and Guidance
This module provides functions and classes for interacting with the Microsoft Windows Registry.

- [The Registry](#the-registry)
- [Installation](#installation)
- [Usage](#usage)
- [Logging](#logging)
- [Running the tests](#running-the-tests)
- [License](#license)
- [Trademarks](#trademarks)
- [Security](#security)
- [Acknowledgements](#acknowledgements)

## The Registry
<img src="OZORegistryKey.png" alt="The Registry Editor showing the One Zero One key." width="600">

### Definitions

|Term|Definition|
|----|----------|
|Hive|The registry is composed of several _hives_ that each contain a hierarchy of keys. The image above shows the `HKEY_LOCAL_MACHINE` _hive_.|
|Key|Each hive contains a hierarchy of _keys_ that may contain other keys, and may contain zero or more _names_. The image above shows the `One Zero One` key in the `SOFTWARE` key in the `HKEY_LOCAL_MACHINE` hive.|
|Name|Each key contains zero or more unique _names_. The image above shows the `(default)` and `Acronym` names in the `One Zero One` key.|
|Value|Each name may be empty but will usually contain a _value_. The image above shows that the `Acronym` name contains the _value_ `OZO`.|
|Type|Each name has a _type_. Valid registry types are `Binary`, `Dword`, `ExpandString`, `MultiString`, `Qword`, and `String`. The image above shows the `REG_SZ` _type_ (String) for the `Acronym` name.|

### Types in the Registry vs. PowerShell
Each registry key name has a type. This table details the relationship between registry name types and PowerShell data types to help you align the data you are reading or writing in PowerShell with the corresponding registry data.

|Registry Type|Registry Display|PowerShell Type|Description|
|-------------|----------------|---------------|-----------|
|Binary|REG_BINARY|Byte[]|Byte array|
|Dword|REG_DWORD|Int32|32-bit unsigned integer|
|ExpandString|REG_EXPAND_SZ|String|String that will be expanded when retrieved|
|MultString|REG_MULTI_SZ|String[]|String array|
|Qword|REG_QWORD|Int64|64-bit unsigned integer|
|String|REG_SZ|String|A regular string|

### Paths
Registry paths are generally expressed using one of two common formats, e.g., for `HKEY_LOCAL_MACHINE`:

- `HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One`
- `HKLM:\SOFTWARE\One Zero One`

Either format is acceptable for all functions in this module.

## Installation
This module is published to [PowerShell Gallery](https://learn.microsoft.com/en-us/powershell/scripting/gallery/overview?view=powershell-5.1). Ensure your system is configured for this repository then execute the following in an _Administrator_ PowerShell:

```powershell
Install-Module OZORegistry
```

Upgrading from version 1.0.1 or earlier, which was signed with an older code-signing certificate, needs an extra step; see [upgrading from version 1.0.1 or earlier in the change log](CHANGELOG.md#upgrading-from-version-101-or-earlier).

## Usage
### Importing
Import this module in your script or console to make the functions available for use:

```powershell
Import-Module OZORegistry
```

### Simple Functions
- [Convert-OZORegistryPath](Documentation/Convert-OZORegistryPath.md) converts a registry string from one format to another.
- [Read-OZORegistryKeyNameValue](Documentation/Read-OZORegistryKeyNameValue.md) is a simple function for returning the value from a single registry key name.
- [Read-OZORegistryKeyNameType](Documentation/Read-OZORegistryKeyNameType.md) is a simple function for returning the data _type_ from a single registry key name.
- [Write-OZORegistryKeyNameValue](Documentation/Write-OZORegistryKeyNameValue.md) is a simple function for adding or updating the value for a single registry key name.

### Advanced Functions
- [Get-OZORegistryKey](Documentation/Get-OZORegistryKey.md) returns an `OZORegistryKey` object that represents a registry key (whether existing or not). The resulting object contains methods for reading, adding, updating, and removing key values; and a method for processing (writing) the changes to the registry. This function (and resulting object) is the most robust and flexible use of this module.

### Classes
- [OZORegistryKey](Documentation/OZORegistryKey.md)
- [OZORegistryKeyName](Documentation/OZORegistryKeyName.md)

## Logging
Messages as written to the Windows Event Viewer [_One Zero One_](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module/blob/main/README.md) provider when available. Otherwise, messages are written to the _Microsoft-Windows-PowerShell_ provider under event ID 4100.

## Running the tests
The unit tests are in the `Tests` folder and use [Pester](https://pester.dev) 5.5 or later. They write to the registry only under Pester's temporary `TestRegistry:` drive (a key under `HKEY_CURRENT_USER\Software\Pester` that Pester removes), and replace the administrator check and the event log with test doubles, so they never need Administrator rights. From the repository root, in a session that isn't elevated, run them in both PowerShell 7 and Windows PowerShell 5.1:

```powershell
pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
```

The script exits with 0 only when every test passes, and refuses to run in an elevated session. To install Pester, run `Install-Module -Name Pester -Scope CurrentUser -Force -SkipPublisherCheck`; `-Force` is needed beside the Pester 3.4.0 that comes with Windows.

To check the code with [PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview), run:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

## License
Copyright (C) 2025-2026 Andy Lievertz.

This module is free software, released under the [GNU General Public License, version 2 only (GPL-2.0-only)](LICENSE). It comes with no warranty, to the extent permitted by law; see sections 11 and 12 of the licence.

## Trademarks
Microsoft, Windows and PowerShell are trademarks of the Microsoft group of companies. This project isn't affiliated with, sponsored by or endorsed by Microsoft; these names are used only to identify the software that the module works with.

## Security
To report a security problem, see [SECURITY.md](SECURITY.md).

## Acknowledgements
Special thanks to my employer, [Sonic Healthcare USA](https://sonichealthcareusa.com), who supports the growth of my PowerShell skillset and enables me to contribute portions of my work product to the PowerShell community.
