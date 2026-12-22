<#
    .SYNOPSIS
    Replaces every command OZORegistry uses from its dependencies and every registry-writing cmdlet with test doubles.
    .DESCRIPTION
    Dot-source this script in a BeforeEach block (Pester mocks must be defined inside a block). It defines these mocks in the OZORegistry module's scope:

    - New-OZOLogger returns a fake logger that records each message in its Messages list and also adds it to $script:OZOTestLogMessages, so no Windows event is written.
    - Test-OZOLocalAdministrator returns $script:OZOTestIsAdministrator (True unless a test sets it), so the tests run unelevated.
    - Get-OZOUserInteractive returns $script:OZOTestIsInteractive (False unless a test sets it), and Out-Host records what it receives in $script:OZOTestHostOutput instead of writing to the console.
    - New-Item, New-ItemProperty, Set-ItemProperty, Remove-ItemProperty, Set-Item, Remove-Item, Rename-ItemProperty, Copy-Item, Copy-ItemProperty, Move-Item, Move-ItemProperty and Clear-ItemProperty check that every target (each element of Path, LiteralPath and Destination) lies inside Pester's TestRegistry: drive and throw otherwise, then call the real cmdlet in the module's session state (Invoke-OZOTestRealCommand), so it sees the -WhatIf and -Confirm preferences that the module's code sees. This is a safety layer: a regression that builds the wrong path fails the test instead of writing elsewhere in the registry.
    - The module's private .NET wrappers (Open-OZORegistryKeyHandle, New-OZORegistryKeyHandle, Set-OZORegistryKeyHandleValue and Remove-OZORegistryKeyHandleValue), the only places it opens, creates or writes a key through a RegistryKey handle, check their KeyPath and the handle they were given (Assert-OZOTestRegistryHandleTarget), then run the real wrapper, which is bound to the module, so it too sees the module's preferences. A wrapper the module doesn't have (older code) isn't mocked.

    It needs Assert-OZOTestRegistryTarget, Assert-OZOTestRegistryHandleTarget and Invoke-OZOTestRealCommand, which Import-OZORegistryUnderTest.ps1 defines.
    .EXAMPLE
    BeforeEach { . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1") }
#>
# Reset the state the test doubles record and read
$script:OZOTestLogMessages = [System.Collections.Generic.List[String]]::new()
$script:OZOTestHostOutput = [System.Collections.Generic.List[Object]]::new()
$script:OZOTestIsAdministrator = $true
$script:OZOTestIsInteractive = $false

# Replace the logger with a fake that records messages
Mock -ModuleName OZORegistry -CommandName New-OZOLogger -MockWith {
    $Logger = [PSCustomObject]@{ Messages = [System.Collections.Generic.List[String]]::new(); ConsoleOutput = "on" }
    $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value {
        Param ([String]$Message, [String]$Level)
        $this.Messages.Add(($Level + ": " + $Message))
        $script:OZOTestLogMessages.Add(($Level + ": " + $Message))
    }
    $Logger | Add-Member -MemberType ScriptMethod -Name SetConsoleOutput -Value {
        Param ([String]$Setting)
        $this.ConsoleOutput = $Setting
    }
    return $Logger
}
# Replace the administrator and interactive-session checks, and the host output
Mock -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -MockWith { return $script:OZOTestIsAdministrator }
Mock -ModuleName OZORegistry -CommandName Get-OZOUserInteractive -MockWith { return $script:OZOTestIsInteractive }
Mock -ModuleName OZORegistry -CommandName Out-Host -MockWith { $script:OZOTestHostOutput.Add($InputObject) }
# Guard every registry-writing cmdlet, then pass the call to the real one
Mock -ModuleName OZORegistry -CommandName New-Item -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\New-Item -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName New-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\New-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Set-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Remove-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Remove-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Set-Item -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Set-Item -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Remove-Item -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Remove-Item -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Rename-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Rename-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Copy-Item -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Copy-Item -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Copy-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Copy-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Move-Item -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Move-Item -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Move-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Move-ItemProperty -BoundParameters $PesterBoundParameters }
Mock -ModuleName OZORegistry -CommandName Clear-ItemProperty -MockWith { Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Invoke-OZOTestRealCommand -Command Microsoft.PowerShell.Management\Clear-ItemProperty -BoundParameters $PesterBoundParameters }
# Guard each private .NET wrapper: check its targets, then run the real wrapper (saved before mocking, so the mock can call it)
$script:OZOTestRealWrappers = @{}
ForEach ($OZOTestWrapper in @("Open-OZORegistryKeyHandle", "New-OZORegistryKeyHandle", "Set-OZORegistryKeyHandleValue", "Remove-OZORegistryKeyHandleValue")) {
    $OZOTestReal = (& (Get-Module -Name OZORegistry) { Param ($N) Get-Command -Name $N -CommandType Function -ErrorAction SilentlyContinue } $OZOTestWrapper)
    If ($null -ne $OZOTestReal) {
        $script:OZOTestRealWrappers[$OZOTestWrapper] = $OZOTestReal
        Mock -ModuleName OZORegistry -CommandName $OZOTestWrapper -MockWith ([ScriptBlock]::Create('Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; $OZOTestRealWrapper = $script:OZOTestRealWrappers["' + $OZOTestWrapper + '"]; & $OZOTestRealWrapper @PesterBoundParameters'))
    }
}
