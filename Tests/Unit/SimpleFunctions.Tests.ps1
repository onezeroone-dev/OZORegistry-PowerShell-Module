BeforeAll {
    # Load the module under test
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Import-OZORegistryUnderTest.ps1")

    Function Add-OZOTestValue {
        # Creates a value directly with the registry provider (not through the module)
        Param ([String]$Path, [String]$Name, [Object]$Value, [String]$Kind)
        $null = Microsoft.PowerShell.Management\New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Kind -ErrorAction Stop
    }
    Function Get-OZOTestKind {
        # Returns the RegistryValueKind of a value, read with .NET
        Param ([String]$Path, [String]$Name)
        return (Get-Item -LiteralPath $Path).GetValueKind($Name).ToString()
    }
    Function Get-OZOTestRaw {
        # Returns the raw value, unexpanded, read with .NET
        Param ([String]$Path, [String]$Name)
        return (Get-Item -LiteralPath $Path).GetValue($Name, $null, "DoNotExpandEnvironmentNames")
    }
}

Describe "Read-OZORegistryKeyNameValue and Read-OZORegistryKeyNameType" {
    BeforeEach {
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1")
        $script:Key = New-OZOTestKey
        Add-OZOTestValue -Path $script:Key.Drive -Name "Str" -Value "plain" -Kind String
        Add-OZOTestValue -Path $script:Key.Drive -Name "Dw" -Value 42 -Kind DWord
        Add-OZOTestValue -Path $script:Key.Drive -Name "Multi" -Value ([String[]]@("a", "b")) -Kind MultiString
    }
    It "reads a value with the long and the short key form" {
        Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Str" | Should -BeExactly "plain"
        Read-OZORegistryKeyNameValue -Key $script:Key.Short -Name "Str" | Should -BeExactly "plain"
    }
    It "reads a DWORD as Int32" {
        $Value = Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Dw"
        $Value | Should -BeOfType [Int32]
        $Value | Should -Be 42
    }
    It "writes a multi-string value to the pipeline one string at a time (unchanged 1.0.x behaviour)" {
        @(Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Multi") | Should -Be @("a", "b")
    }
    It "reads types" {
        Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Str" | Should -BeExactly "String"
        Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Dw" | Should -BeExactly "Dword"
        Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Multi" | Should -BeExactly "MultString"
    }
    It "reads from a key that also has a (default) value (B3)" {
        Microsoft.PowerShell.Management\Set-Item -LiteralPath $script:Key.Drive -Value "dv"
        Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Str" | Should -BeExactly "plain"
        Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Str" | Should -BeExactly "String"
    }
    It "reads with a lowercase short hive name (B7)" {
        Read-OZORegistryKeyNameValue -Key ("hkcu:" + $script:Key.Short.Substring(5)) -Name "Str" | Should -BeExactly "plain"
    }
    It "returns the in-band status strings" {
        Read-OZORegistryKeyNameValue -Key "NoBackslash" -Name "Str" | Should -BeExactly "Key path is not valid"
        Read-OZORegistryKeyNameValue -Key (New-OZOTestKey -DoNotCreate).Long -Name "Str" | Should -BeExactly "Key not found"
        Read-OZORegistryKeyNameValue -Key (New-OZOTestKey).Long -Name "Str" | Should -BeExactly "Could not read key names"
        Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Missing" | Should -BeExactly "Name not found in Key"
        Read-OZORegistryKeyNameType -Key "NoBackslash" -Name "Str" | Should -BeExactly "Key path is not valid"
        Read-OZORegistryKeyNameType -Key (New-OZOTestKey -DoNotCreate).Long -Name "Str" | Should -BeExactly "Key not found"
        Read-OZORegistryKeyNameType -Key (New-OZOTestKey).Long -Name "Str" | Should -BeExactly "Could not read key names"
    }
    It "returns 'Unsupported' from Read-OZORegistryKeyNameType for a missing name (held: unchanged 1.0.x behaviour, open question)" {
        Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Missing" | Should -BeExactly "Unsupported"
    }
    It "never writes to the registry" {
        $null = Read-OZORegistryKeyNameValue -Key $script:Key.Long -Name "Str"
        $null = Read-OZORegistryKeyNameType -Key $script:Key.Long -Name "Str"
        Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 0 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 0 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 0 -Exactly
        Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 0 -Exactly
    }
}

Describe "Write-OZORegistryKeyNameValue" {
    BeforeEach {
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1")
    }
    It "adds a value to an existing key and returns True" {
        $Key = New-OZOTestKey
        Add-OZOTestValue -Path $Key.Drive -Name "Keep" -Value "k" -Kind String
        $Result = @(Write-OZORegistryKeyNameValue -Key $Key.Long -Name "Acronym" -Value "OZO")
        $Result.Count | Should -Be 1
        $Result[0] | Should -BeOfType [Boolean]
        $Result[0] | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "Acronym" | Should -BeExactly "OZO"
        Get-OZOTestRaw -Path $Key.Drive -Name "Keep" | Should -BeExactly "k"
    }
    It "creates a key that doesn't exist" {
        $Key = New-OZOTestKey -DoNotCreate
        Write-OZORegistryKeyNameValue -Key $Key.Short -Name "A" -Value "x" | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
    }
    It "updates an existing value" {
        $Key = New-OZOTestKey
        Add-OZOTestValue -Path $Key.Drive -Name "Version" -Value "1.0.0" -Kind String
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "Version" -Value "2.0.0" | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "Version" | Should -BeExactly "2.0.0"
    }
    It "returns False, as its help says, when the value's type doesn't match the existing value (B16)" {
        $Key = New-OZOTestKey
        Add-OZOTestValue -Path $Key.Drive -Name "D" -Value 1 -Kind DWord
        $Result = @(Write-OZORegistryKeyNameValue -Key $Key.Long -Name "D" -Value "text")
        $Result.Count | Should -Be 1
        $Result[0] | Should -BeFalse
        Get-OZOTestRaw -Path $Key.Drive -Name "D" | Should -Be 1
    }
    It "writes a String[] value as REG_MULTI_SZ (B2)" {
        $Key = New-OZOTestKey
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "M" -Value ([String[]]@("a", "b")) | Should -BeTrue
        Get-OZOTestKind -Path $Key.Drive -Name "M" | Should -BeExactly "MultiString"
        Get-OZOTestRaw -Path $Key.Drive -Name "M" | Should -Be @("a", "b")
    }
    It "writes to a key whose only value is (default), returns True and keeps (default) (B5)" {
        $Key = New-OZOTestKey
        Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "A" -Value "x" | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
        Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
    }
    It "writes to a key that has a (default) value and named values (B3)" {
        $Key = New-OZOTestKey
        Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
        Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "B" -Value "y" | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
        Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
        Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "y"
    }
    It "writes with a lowercase short hive name (B7)" {
        $Key = New-OZOTestKey
        Write-OZORegistryKeyNameValue -Key ("hkcu:" + $Key.Short.Substring(5)) -Name "A" -Value "x" | Should -BeTrue
        Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
    }
    It "writes to HKCU when the session isn't elevated, to an existing key and a new one (D9, L4)" {
        $script:OZOTestIsAdministrator = $false
        $Key = New-OZOTestKey
        Write-OZORegistryKeyNameValue -Key $Key.Long -Name "A" -Value "x" | Should -BeTrue
        (Get-Item -LiteralPath $Key.Drive).GetValue("A") | Should -BeExactly "x"
        $New = New-OZOTestKey -DoNotCreate
        Write-OZORegistryKeyNameValue -Key $New.Short -Name "A" -Value "y" | Should -BeTrue
        (Get-Item -LiteralPath $New.Drive).GetValue("A") | Should -BeExactly "y"
        Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 0 -Exactly
    }
    It "writes nothing and returns False outside HKCU when the session isn't elevated" {
        $script:OZOTestIsAdministrator = $false
        $Path = ("HKLM:\SOFTWARE\OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N"))
        Write-OZORegistryKeyNameValue -Key $Path -Name "A" -Value "x" | Should -BeFalse
        ($script:OZOTestLogMessages -join "`n") | Should -Match 'requires Administrator privileges'
        Should -Invoke -ModuleName OZORegistry -CommandName New-Item -Times 0 -Exactly
    }

    Context "Type inference (held: -Type is ignored, D2 open question)" {
        It "infers <Kind> from a <Description> value" -ForEach @(
            @{ Description = "String"; Value = "text"; Kind = "String" }
            @{ Description = "String containing %"; Value = "%TEMP%\x"; Kind = "ExpandString" }
            @{ Description = "Int32"; Value = ([Int32]5); Kind = "DWord" }
            @{ Description = "Int64"; Value = ([Int64]5); Kind = "QWord" }
            @{ Description = "Byte[]"; Value = ([Byte[]](1, 2)); Kind = "Binary" }
        ) {
            $Key = New-OZOTestKey
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "V" -Value $Value | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly $Kind
        }
        It "ignores -Type <Type> and writes <Kind> for the value <Value>" -ForEach @(
            @{ Value = "5"; Type = "Dword"; Kind = "String" }
            @{ Value = "5"; Type = "Qword"; Kind = "String" }
            @{ Value = "%TEMP%"; Type = "String"; Kind = "ExpandString" }
            @{ Value = "plain"; Type = "ExpandString"; Kind = "String" }
            @{ Value = ([Int32]5); Type = "String"; Kind = "DWord" }
        ) {
            $Key = New-OZOTestKey
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "V" -Value $Value -Type $Type | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly $Kind
        }
        It "writes an untyped array of strings as one REG_SZ string joined with spaces" {
            $Key = New-OZOTestKey
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "V" -Value @("a", "b") | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly "String"
            Get-OZOTestRaw -Path $Key.Drive -Name "V" | Should -BeExactly "a b"
        }
    }
}
