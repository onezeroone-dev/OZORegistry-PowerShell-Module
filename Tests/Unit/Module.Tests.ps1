BeforeAll {
    # Load the module under test and read the manifest
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Import-OZORegistryUnderTest.ps1")
    $script:Manifest = Import-PowerShellDataFile -LiteralPath $OZOTestPsd1Path
    $script:RepoRoot = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..")).ProviderPath
    $script:ChangelogPath = Join-Path -Path $script:RepoRoot -ChildPath "CHANGELOG.md"
    $script:Exported = @(
        "Convert-OZORegistryPath",
        "Get-OZORegistryKey",
        "Read-OZORegistryKeyNameType",
        "Read-OZORegistryKeyNameValue",
        "Write-OZORegistryKeyNameValue"
    )
}

Describe "Module files" {
    It "parses the .psm1 without errors" {
        $Tokens = $null
        $ParseErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($OZOTestPsm1Path, [ref]$Tokens, [ref]$ParseErrors)
        $ParseErrors | Should -BeNullOrEmpty
    }
    It "has a manifest that Test-ModuleManifest accepts" {
        { Test-ModuleManifest -Path $OZOTestPsd1Path -ErrorAction Stop } | Should -Not -Throw
    }
    It "keeps the .psd1 encoded as UTF-8 with a byte order mark" {
        $Bytes = [System.IO.File]::ReadAllBytes($OZOTestPsd1Path)
        $Bytes[0] | Should -Be 0xEF
        $Bytes[1] | Should -Be 0xBB
        $Bytes[2] | Should -Be 0xBF
        @($Bytes | Where-Object { $_ -eq 0 }).Count | Should -Be 0
    }
    It "keeps the .psd1 and .psm1 content ASCII after any byte order mark" {
        ForEach ($Path in @($OZOTestPsd1Path, $OZOTestPsm1Path)) {
            $Bytes = [System.IO.File]::ReadAllBytes($Path)
            $Start = 0
            If ($Bytes.Count -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) { $Start = 3 }
            @($Bytes[$Start..($Bytes.Count - 1)] | Where-Object { $_ -gt 127 }).Count | Should -Be 0 -Because $Path
        }
    }
    It "has no trailing whitespace in the .psm1" {
        @(Get-Content -LiteralPath $OZOTestPsm1Path | Where-Object { $_ -match '[ \t]+$' }).Count | Should -Be 0
    }
    It "sets strict mode in the .psm1" {
        (Get-Content -LiteralPath $OZOTestPsm1Path -Raw) | Should -Match '(?m)^Set-StrictMode -Version Latest\r?$'
    }
    It "carries the GPL-3.0-only notice and SPDX identifier at the top of the .psm1" {
        $Head = @(Get-Content -LiteralPath $OZOTestPsm1Path -TotalCount 6)
        $Head[0] | Should -Match '^# Copyright \(C\) 2025-\d{4} Andy Lievertz$'
        ($Head -join "`n") | Should -Match 'version 3 only \(GPL-3\.0-only\)'
        $Head[5] | Should -BeExactly '# SPDX-License-Identifier: GPL-3.0-only'
    }
    It "points the .psm1 notice to sections 15 and 16 of the GPL-3.0 and its URL" {
        $Head = @(Get-Content -LiteralPath $OZOTestPsm1Path -TotalCount 6)
        $Head[3] | Should -Match 'sections 15 and 16 of the licence'
        $Head[4] | Should -BeExactly '# https://www.gnu.org/licenses/gpl-3.0.html'
    }
    It "has the GPL-3.0 text, unchanged from gnu.org, as the repository LICENSE" {
        # Compare with LF line endings: the gnu.org text (and the Git blob) is LF, the working tree CRLF
        $RootLicense = Join-Path -Path $script:RepoRoot -ChildPath "LICENSE"
        $Text = [System.IO.File]::ReadAllText($RootLicense).Replace("`r`n", "`n")
        ($Text -split "`n")[1] | Should -Match '^\s+Version 3, 29 June 2007$'
        $Sha256 = [System.Security.Cryptography.SHA256]::Create()
        Try {
            $Hash = -join ($Sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)) | ForEach-Object { $_.ToString("x2") })
        } Finally {
            $Sha256.Dispose()
        }
        # SHA-256 of https://www.gnu.org/licenses/gpl-3.0.txt (OZO-OneZeroOne-Release agents-documentation/SOURCES.md)
        $Hash | Should -BeExactly "3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986"
    }
    It "ships a copy of the repository LICENSE in the module folder" {
        $ModuleLicense = Join-Path -Path (Split-Path -Path $OZOTestPsd1Path -Parent) -ChildPath "LICENSE"
        $RootLicense = Join-Path -Path $script:RepoRoot -ChildPath "LICENSE"
        Test-Path -LiteralPath $ModuleLicense -PathType Leaf | Should -BeTrue
        (Get-FileHash -LiteralPath $ModuleLicense).Hash | Should -Be (Get-FileHash -LiteralPath $RootLicense).Hash
    }
    It "loads the repository copy, not an installed one" {
        (Get-Module -Name OZORegistry).Path | Should -Be $OZOTestPsm1Path
    }
}

Describe "Module manifest" {
    It "uses OZORegistry.psm1 as the root module" {
        $script:Manifest.RootModule | Should -Be "OZORegistry.psm1"
    }
    It "still supports Windows PowerShell 5.1" {
        $script:Manifest.PowerShellVersion | Should -Be "5.1"
    }
    It "declares both Windows PowerShell (Desktop) and PowerShell 7 (Core)" {
        $script:Manifest.CompatiblePSEditions | Should -Contain "Desktop"
        $script:Manifest.CompatiblePSEditions | Should -Contain "Core"
    }
    It "states the copyright holder and GPL-3.0-only" {
        $script:Manifest.Copyright | Should -Match '^Copyright \(C\) 2025-\d{4} Andy Lievertz\.'
        $script:Manifest.Copyright | Should -Match 'GPL-3\.0-only'
    }
    It "still requires <Name> <Version> or later" -ForEach @(
        @{ Name = "OZO"; Version = "1.6.0" }
        @{ Name = "OZOLogger"; Version = "1.0.2" }
    ) {
        $Required = @($script:Manifest.RequiredModules | Where-Object { $_.ModuleName -eq $Name })
        $Required.Count | Should -Be 1
        $Required[0].ModuleVersion | Should -Be $Version
    }
    It "has an explicit FunctionsToExport list with no wildcards" {
        @($script:Manifest.FunctionsToExport).Count | Should -BeGreaterThan 0
        $script:Manifest.FunctionsToExport | Should -Not -Contain "*"
    }
    It "exports no variables by wildcard" {
        @($script:Manifest.VariablesToExport).Count | Should -Be 0
    }
    It "has the same version as the newest CHANGELOG entry" {
        $Versions = @(Get-Content -LiteralPath $script:ChangelogPath | Where-Object { $_ -match '^\|[^|]+\|(\d+\.\d+\.\d+)\|' } | ForEach-Object { [Version]$Matches[1] })
        $Versions.Count | Should -BeGreaterThan 0
        [Version]$script:Manifest.ModuleVersion | Should -Be ($Versions | Sort-Object -Descending | Select-Object -First 1)
    }
    It "points its URIs at this repository" {
        ForEach ($Uri in @($script:Manifest.PrivateData.PSData.LicenseUri, $script:Manifest.PrivateData.PSData.ProjectUri, $script:Manifest.PrivateData.PSData.ReleaseNotes, $script:Manifest.HelpInfoURI)) {
            $Uri | Should -Match '^https://github\.com/onezeroone-dev/OZORegistry-PowerShell-Module(/|$)'
        }
    }
}

Describe "Public API (backwards compatibility guard)" {
    It "exports exactly the five documented functions (B1)" {
        @((Get-Module -Name OZORegistry).ExportedFunctions.Keys | Sort-Object) | Should -Be ($script:Exported | Sort-Object)
        @($script:Manifest.FunctionsToExport | Sort-Object) | Should -Be ($script:Exported | Sort-Object)
    }
    It "keeps Convert-OZORegistryString, the name 1.0.x advertised, as an alias of Convert-OZORegistryPath (B1)" {
        @($script:Manifest.AliasesToExport) | Should -Be @("Convert-OZORegistryString")
        @((Get-Module -Name OZORegistry).ExportedAliases.Keys) | Should -Be @("Convert-OZORegistryString")
        (Get-Alias -Name Convert-OZORegistryString).ResolvedCommand.Name | Should -Be "Convert-OZORegistryPath"
        Convert-OZORegistryString -RegistryPath "HKLM:\SOFTWARE\One Zero One" | Should -BeExactly "HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One"
    }
    It "exports no cmdlets or variables" {
        @((Get-Module -Name OZORegistry).ExportedCmdlets.Keys).Count | Should -Be 0
        @((Get-Module -Name OZORegistry).ExportedVariables.Keys).Count | Should -Be 0
    }
    It "keeps <Function> parameter <Name> as <Type>, mandatory: <Mandatory>" -ForEach @(
        @{ Function = "Convert-OZORegistryPath"; Name = "RegistryPath"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Get-OZORegistryKey"; Name = "Key"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Get-OZORegistryKey"; Name = "Display"; Type = "System.Management.Automation.SwitchParameter"; Mandatory = $false }
        @{ Function = "Get-OZORegistryKey"; Name = "PendingChangesOnly"; Type = "System.Management.Automation.SwitchParameter"; Mandatory = $false }
        @{ Function = "Read-OZORegistryKeyNameValue"; Name = "Key"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Read-OZORegistryKeyNameValue"; Name = "Name"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Read-OZORegistryKeyNameType"; Name = "Key"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Read-OZORegistryKeyNameType"; Name = "Name"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Write-OZORegistryKeyNameValue"; Name = "Key"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Write-OZORegistryKeyNameValue"; Name = "Name"; Type = "System.String"; Mandatory = $true }
        @{ Function = "Write-OZORegistryKeyNameValue"; Name = "Value"; Type = "System.Object"; Mandatory = $true }
        @{ Function = "Write-OZORegistryKeyNameValue"; Name = "Type"; Type = "System.String"; Mandatory = $false }
    ) {
        $Parameter = (Get-Command -Name $Function).Parameters[$Name]
        $Parameter | Should -Not -BeNullOrEmpty
        $Parameter.ParameterType.FullName | Should -Be $Type
        @($Parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.Mandatory }).Count -gt 0 | Should -Be $Mandatory
    }
    It "keeps every 1.0.x value of Write-OZORegistryKeyNameValue -Type valid, and accepts MultiString too (B2)" {
        $ValidValues = @((Get-Command -Name Write-OZORegistryKeyNameValue).Parameters["Type"].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues })
        ForEach ($Value in @("Binary", "Dword", "ExpandString", "MultString", "MultiString", "Qword", "String")) {
            $ValidValues | Should -Contain $Value
        }
    }
    It "keeps the public members of OZORegistryKey" {
        $Members = Invoke-OZOInModule -ScriptBlock { [OZORegistryKey].GetMembers() | ForEach-Object { $_.Name } }
        ForEach ($Member in @("Display", "keyExists", "keyPathValid", "namesRead", "keyPath", "SetDisplay", "DisplayKey", "ReturnKeyNameValue", "ReturnKeyNameType", "AddKeyName", "RemoveKeyName", "UpdateKeyName", "ProcessChanges", "PendingChangesOnly", "SetPendingChangesOnly")) {
            $Members | Should -Contain $Member
        }
    }
    It "keeps the Name and Type properties of OZORegistryKeyName" {
        $Members = Invoke-OZOInModule -ScriptBlock { [OZORegistryKeyName].GetMembers() | ForEach-Object { $_.Name } }
        $Members | Should -Contain "Name"
        $Members | Should -Contain "Type"
    }
}

Describe "Help links" {
    It "points the .LINK of <Function> at its Documentation page in this repository" -ForEach @(
        @{ Function = "Convert-OZORegistryPath" }
        @{ Function = "Get-OZORegistryKey" }
        @{ Function = "Read-OZORegistryKeyNameType" }
        @{ Function = "Read-OZORegistryKeyNameValue" }
        @{ Function = "Write-OZORegistryKeyNameValue" }
    ) {
        $Uris = @((Get-Help -Name $Function -Full).relatedLinks.navigationLink | Where-Object { $null -ne $_ } | ForEach-Object { $_.uri } | Where-Object { [String]::IsNullOrEmpty($_) -eq $false })
        $Uris.Count | Should -Be 1
        $Uris[0] | Should -BeExactly ("https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/" + $Function + ".md")
        Test-Path -LiteralPath (Join-Path -Path $script:RepoRoot -ChildPath ("Documentation\" + $Function + ".md")) -PathType Leaf | Should -BeTrue
    }
    It "keeps code comments out of the help of <Function>" -ForEach @(
        @{ Function = "Read-OZORegistryKeyNameType" }
        @{ Function = "Read-OZORegistryKeyNameValue" }
        @{ Function = "Write-OZORegistryKeyNameValue" }
    ) {
        ((Get-Help -Name $Function -Full).alertSet | Out-String -Width 4096) | Should -Not -Match 'Parameters'
    }
}

Describe "Test safety layer coverage" {
    It "guards every item cmdlet that the module calls, and makes .NET registry handle calls only in guarded private wrappers" {
        $OZOTestTokens = $null
        $OZOTestErrors = $null
        $ModuleAst = [System.Management.Automation.Language.Parser]::ParseFile($OZOTestPsm1Path, [ref]$OZOTestTokens, [ref]$OZOTestErrors)
        $Called = @($ModuleAst.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -match '^(New|Set|Remove|Rename|Copy|Move|Clear)-Item' } | Sort-Object -Unique)
        $Called.Count | Should -BeGreaterThan 0
        $DoublesPath = Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1"
        $DoublesAst = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $DoublesPath).ProviderPath, [ref]$OZOTestTokens, [ref]$OZOTestErrors)
        $Guarded = @($DoublesAst.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -eq "Mock" }, $true) | Where-Object { $_.Extent.Text -match 'Assert-OZOTestRegistryTarget' } | ForEach-Object { $_.CommandElements[($_.CommandElements.IndexOf(($_.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq "CommandName" })) + 1)].Value })
        ForEach ($Command in $Called) {
            $Guarded | Should -Contain $Command -Because "the module calls $Command"
        }
        # The wrappers that the doubles guard: the string constants of the ForEach over $OZOTestWrapper, whose mock calls Assert-OZOTestRegistryHandleTarget
        $WrapperLoop = @($DoublesAst.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.ForEachStatementAst] -and $Node.Variable.VariablePath.UserPath -eq "OZOTestWrapper" }, $true))
        $WrapperLoop.Count | Should -Be 1
        $WrapperLoop[0].Body.Extent.Text | Should -Match 'Assert-OZOTestRegistryHandleTarget'
        $GuardedWrappers = @($WrapperLoop[0].Condition.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value })
        # Every .NET member that opens, creates or changes a key or value must be used only inside a guarded wrapper function, never in a class method or another function: any member access naming one (a call, a quoted name such as .'SetValue'(), or a method reference such as .DeleteValue.Invoke()), any member whose name is computed at run time, which this test can't check, and any string constant naming one, quoted or bare (for example .PSObject.Methods['SetValue'].Invoke() or ForEach-Object -MemberName SetValue)
        $WriteMembers = '^(SetValue|DeleteValue|DeleteSubKey|DeleteSubKeyTree|CreateSubKey|OpenSubKey|OpenBaseKey|OpenRemoteBaseKey|SetAccessControl|Flush)$'
        $DotNetWrites = @($ModuleAst.FindAll({ Param ($Node) ($Node -is [System.Management.Automation.Language.MemberExpressionAst] -and ($Node.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $Node.Member.Value -match $WriteMembers)) -or ($Node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $Node.Value -match $WriteMembers) }, $true))
        $DotNetWrites.Count | Should -BeGreaterThan 0
        ForEach ($Call in $DotNetWrites) {
            # What the failure message names: the member of a member access, or the string constant itself
            $Text = $(If ($Call -is [System.Management.Automation.Language.MemberExpressionAst]) { $Call.Member.Extent.Text } Else { $Call.Extent.Text })
            $Parent = $Call.Parent
            While ($null -ne $Parent -and $Parent -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $Parent = $Parent.Parent }
            $Parent | Should -Not -BeNullOrEmpty -Because ("line " + $Call.Extent.StartLineNumber + " uses " + $Text + " outside any function")
            $Parent.Parent | Should -Not -BeOfType [System.Management.Automation.Language.FunctionMemberAst] -Because ("line " + $Call.Extent.StartLineNumber + " uses " + $Text + " in a class method, where no mock can guard it")
            $GuardedWrappers | Should -Contain $Parent.Name -Because ("line " + $Call.Extent.StartLineNumber + " uses " + $Text + " in " + $Parent.Name + ", which the test doubles don't guard")
        }
        # Every guarded wrapper exists in the module, so a renamed wrapper can't silently lose its guard
        $ModuleFunctions = @($ModuleAst.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Parent -isnot [System.Management.Automation.Language.FunctionMemberAst] }, $false) | ForEach-Object { $_.Name })
        ForEach ($Wrapper in $GuardedWrappers) {
            $ModuleFunctions | Should -Contain $Wrapper
        }
    }
    It "declares SupportsShouldProcess on every wrapper that creates or changes a key or value" -ForEach @(
        @{ Wrapper = "New-OZORegistryKeyHandle" }
        @{ Wrapper = "Set-OZORegistryKeyHandleValue" }
        @{ Wrapper = "Remove-OZORegistryKeyHandleValue" }
    ) {
        $Info = & (Get-Module -Name OZORegistry) { Param ($N) Get-Command -Name $N -CommandType Function } $Wrapper
        $Info.Parameters.ContainsKey("WhatIf") | Should -BeTrue
        $Info.Parameters.ContainsKey("Confirm") | Should -BeTrue
        @((Get-Module -Name OZORegistry).ExportedFunctions.Keys) | Should -Not -Contain $Wrapper
    }
}

Describe "Test safety layer" {
    BeforeEach {
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1")
    }
    It "reaches the class methods with the test doubles" {
        $Key = New-OZOTestKey
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "Canary" -Value "ok" | Should -BeTrue
        Should -Invoke -ModuleName OZORegistry -CommandName New-OZOLogger -Times 1 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName Get-OZOUserInteractive
        Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 1 -Exactly
        $script:OZOTestLogMessages.Count | Should -BeGreaterThan 0
    }
    It "reaches the class methods with the administrator check, for a key outside HKCU" {
        $script:OZOTestIsAdministrator = $false
        Write-OZORegistryKeyNameValue -Key ("HKLM:\SOFTWARE\OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N")) -Name "Canary" -Value "no" | Should -BeFalse
        Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 1 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName New-Item -Times 0 -Exactly
    }
    It "refuses a target outside TestRegistry in any element of a path array, and a call with no target" {
        $Inside = ("Registry::" + (Get-PSDrive -Name TestRegistry).Root + "\K")
        { Assert-OZOTestRegistryTarget -BoundParameters @{ LiteralPath = @($Inside) } } | Should -Not -Throw
        { Assert-OZOTestRegistryTarget -BoundParameters @{ LiteralPath = @($Inside, "Registry::HKEY_CURRENT_USER\Software\X") } } | Should -Throw "*refused*"
        { Assert-OZOTestRegistryTarget -BoundParameters @{ Path = @($Inside); Destination = "Registry::HKEY_CURRENT_USER\Software\X" } } | Should -Throw "*refused*"
        { Assert-OZOTestRegistryTarget -BoundParameters @{ Name = "A" } } | Should -Throw "*no target*"
    }
    It "guards <Command> in the module's scope" -ForEach @(
        @{ Command = "Rename-ItemProperty"; Extra = @{ Name = "A"; NewName = "B" } }
        @{ Command = "Copy-Item"; Extra = @{ Destination = "X" } }
        @{ Command = "Copy-ItemProperty"; Extra = @{ Name = "A"; Destination = "X" } }
        @{ Command = "Move-Item"; Extra = @{ Destination = "X" } }
        @{ Command = "Move-ItemProperty"; Extra = @{ Name = "A"; Destination = "X" } }
        @{ Command = "Clear-ItemProperty"; Extra = @{ Name = "A" } }
    ) {
        # Every mandatory parameter is supplied, so nothing can prompt
        $Splat = @{ LiteralPath = "Registry::HKEY_CURRENT_USER\Software\OZORegistryTestSafetyNeverCreated"; ErrorAction = "Stop" } + $Extra
        { & (Get-Module -Name OZORegistry) { Param ($C, $S) & $C @S } $Command $Splat } | Should -Throw "*Test safety*"
    }
    It "reaches the private .NET wrappers with the test doubles, when PendingChangesOnly is on" {
        $Key = New-OZOTestKey -DoNotCreate
        $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
        $null = $Object.AddKeyName("Canary", "ok")
        $Object.ProcessChanges() | Should -BeTrue
        Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 1 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 1 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 1 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 0 -Exactly
    }
    It "refuses a handle whose key lies outside TestRegistry, even when KeyPath is inside" {
        $Inside = ("Registry::" + (Get-PSDrive -Name TestRegistry).Root + "\K")
        $Outside = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Software")
        Try {
            { Assert-OZOTestRegistryHandleTarget -BoundParameters @{ KeyPath = $Inside; KeyHandle = $Outside } } | Should -Throw "*refused*"
            { Assert-OZOTestRegistryHandleTarget -BoundParameters @{ KeyPath = "Registry::HKEY_CURRENT_USER\Software\X" } } | Should -Throw "*refused*"
            { Assert-OZOTestRegistryHandleTarget -BoundParameters @{ Name = "A" } } | Should -Throw "*refused*"
            { Assert-OZOTestRegistryHandleTarget -BoundParameters @{ KeyPath = $Inside; KeyHandle = $null } } | Should -Not -Throw
        } Finally {
            $Outside.Dispose()
        }
    }
    It "refuses a write outside TestRegistry when PendingChangesOnly is on" {
        $Outside = ("HKCU:\Software\OZORegistryTestSafety" + [Guid]::NewGuid().ToString("N"))
        Try {
            $Object = Get-OZORegistryKey -Key $Outside -PendingChangesOnly
            $null = $Object.AddKeyName("Canary", "no")
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Outside | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Failed to open registry key .*Test safety'
        } Finally {
            # Remove the key if the guard ever failed
            If (Test-Path -LiteralPath $Outside) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Outside -Recurse -Force }
        }
    }
    It "refuses a write outside TestRegistry" {
        $Outside = ("HKCU:\Software\OZORegistryTestSafety" + [Guid]::NewGuid().ToString("N"))
        Try {
            Write-OZORegistryKeyNameValue -Key $Outside -Name "Canary" -Value "no" | Should -BeFalse
            Test-Path -LiteralPath $Outside | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Failed to create registry key'
        } Finally {
            # Remove the key if the guard ever failed
            If (Test-Path -LiteralPath $Outside) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Outside -Recurse -Force }
        }
    }
}
