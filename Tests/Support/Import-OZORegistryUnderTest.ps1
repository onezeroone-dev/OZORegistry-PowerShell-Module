<#
    .SYNOPSIS
    Loads the OZORegistry module from this repository for the unit tests, and defines the test helpers.
    .DESCRIPTION
    Imports OZORegistry\OZORegistry.psd1 from the repository, only once per session (Windows PowerShell 5.1 binds class methods to the first import, so a second import would hide the mocks from them). If an OZORegistry module from another path (for example the copy installed from the PowerShell Gallery) is already loaded, the script throws, so the tests can never run against the wrong copy. The manifest's RequiredModules (OZO and OZOLogger) load from the installed copies; the tests replace every command they use from those modules with test doubles (see Register-OZORegistryTestDoubles.ps1).

    It also sets $OZOTestPsd1Path and $OZOTestPsm1Path, the full paths of the manifest and module file, and defines:
    - New-OZOTestKey, which creates a new, uniquely named key under Pester's TestRegistry: drive and returns its paths in every form the module accepts.
    - Invoke-OZOInModule, which runs a script block inside the module, where its classes are visible.
    - Assert-OZOTestRegistryTarget, which the write guards in Register-OZORegistryTestDoubles.ps1 use.
    .EXAMPLE
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Import-OZORegistryUnderTest.ps1")
    Dot-source this script in a BeforeAll block to load the module under test.
#>
# Get the full paths of the module manifest and module file
$OZOTestPsd1Path = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\OZORegistry\OZORegistry.psd1")).ProviderPath
$OZOTestPsm1Path = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\OZORegistry\OZORegistry.psm1")).ProviderPath
# Get any OZORegistry module that is already loaded
$OZOTestLoaded = @(Get-Module -Name OZORegistry)
# Determine if no OZORegistry module is loaded
If ($OZOTestLoaded.Count -eq 0) {
    # Not loaded; import the repository copy into the global scope
    Import-Module -Name $OZOTestPsd1Path -Global -ErrorAction Stop
} ElseIf (@($OZOTestLoaded | Where-Object { $_.Path -ne $OZOTestPsm1Path }).Count -gt 0) {
    # Another copy is loaded; refuse to test it
    throw ("An OZORegistry module from another path is loaded (" + (($OZOTestLoaded | ForEach-Object { $_.Path }) -join ", ") + "). Run the tests in a new session with -NoProfile.")
}

Function New-OZOTestKey {
    <#
        .SYNOPSIS
        Creates a new, uniquely named registry key under TestRegistry: and returns its paths.
        .DESCRIPTION
        Returns an object with Drive (the TestRegistry: path, for checking results with the registry provider), Long (the HKEY_CURRENT_USER\... form), Short (the HKCU:\... form) and Name (the key's leaf name). With -DoNotCreate, the paths are returned but the key isn't created.
        .PARAMETER DoNotCreate
        Returns the paths of a key that doesn't exist yet.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper that creates keys only under the TestRegistry: drive, which Pester removes after the run.')]
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $false)][Switch]$DoNotCreate
    )
    # Build a unique leaf name, and the long path from the TestRegistry drive's root
    $Leaf = ("K" + [Guid]::NewGuid().ToString("N"))
    $Root = (Get-PSDrive -Name TestRegistry -ErrorAction Stop).Root
    $Long = ($Root + "\" + $Leaf)
    # Determine if the key should be created
    If ($DoNotCreate -eq $false) {
        # Create the key
        $null = New-Item -Path ("TestRegistry:\" + $Leaf) -ErrorAction Stop
    }
    # Return the paths
    return [PSCustomObject]@{
        Drive = ("TestRegistry:\" + $Leaf)
        Long  = $Long
        Short = ("HKCU:" + $Long.Substring("HKEY_CURRENT_USER".Length))
        Name  = $Leaf
    }
}

Function Invoke-OZOInModule {
    <#
        .SYNOPSIS
        Runs a script block inside the OZORegistry module, where its classes are visible.
        .PARAMETER ScriptBlock
        The code to run. It receives ArgumentList as its arguments.
        .PARAMETER ArgumentList
        The arguments to pass to the script block.
    #>
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $true)][ScriptBlock]$ScriptBlock,
        [Parameter(Mandatory = $false)][Object[]]$ArgumentList = @()
    )
    # Run the script block in the module's scope, passing each argument without unrolling arrays
    & (Get-Module -Name OZORegistry) ([ScriptBlock]::Create($ScriptBlock.ToString())) @ArgumentList
}

Function Assert-OZOTestRegistryTarget {
    <#
        .SYNOPSIS
        Throws unless every Path, LiteralPath and Destination in the given bound parameters lies inside the TestRegistry: drive.
        .DESCRIPTION
        Checks every element of each path parameter, not only the first, and requires at least one path, so a call with no target (or an array that hides a second target) is refused.
        .PARAMETER BoundParameters
        The mocked command's $PesterBoundParameters.
    #>
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$BoundParameters
    )
    # Collect every target the module passed, from every path parameter
    $Targets = [System.Collections.Generic.List[String]]::new()
    ForEach ($Parameter in @("Path", "LiteralPath", "Destination")) {
        If ($BoundParameters.Contains($Parameter) -eq $true) {
            ForEach ($Element in @($BoundParameters[$Parameter])) { $Targets.Add([String]$Element) }
        }
    }
    # Get the allowed prefix, the TestRegistry drive's root in the module's Registry:: form
    $Root = ("Registry::" + (Get-PSDrive -Name TestRegistry -ErrorAction Stop).Root + "\")
    # Determine if there is no target at all
    If ($Targets.Count -eq 0) {
        throw "Test safety: refused a registry write with no target path"
    }
    # Iterate over the targets; refuse any that is empty or outside TestRegistry
    ForEach ($Target in $Targets) {
        If ([String]::IsNullOrEmpty($Target) -eq $true -or $Target.StartsWith($Root, [StringComparison]::OrdinalIgnoreCase) -eq $false) {
            throw ("Test safety: refused a registry write outside TestRegistry: '" + $Target + "'")
        }
    }
}
