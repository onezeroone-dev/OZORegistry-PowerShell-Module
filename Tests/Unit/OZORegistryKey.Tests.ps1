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
    Function Get-OZOTestValueName {
        # Returns the value names of a key, with "" for the default value
        Param ([String]$Path)
        return @((Get-Item -LiteralPath $Path).GetValueNames())
    }
    Function Add-OZOTestRawValue {
        # Creates a value of any registry kind number (for example 6, REG_LINK) with RegSetValueExW, which .NET's SetValue can't do; only under TestRegistry
        Param ([Object]$TestKey, [String]$Name, [Int32]$KindNumber, [Byte[]]$Data)
        If ($null -eq ("OZORegistryTest.Native" -as [Type])) {
            Add-Type -Namespace OZORegistryTest -Name Native -MemberDefinition '[DllImport("advapi32.dll", CharSet = CharSet.Unicode)] public static extern int RegSetValueExW(Microsoft.Win32.SafeHandles.SafeRegistryHandle hKey, string lpValueName, int Reserved, int dwType, byte[] lpData, int cbData);'
        }
        If ($TestKey.Long.StartsWith(((Get-PSDrive -Name TestRegistry).Root + "\"), [StringComparison]::OrdinalIgnoreCase) -eq $false) { throw "Test safety: raw values only under TestRegistry" }
        $OZOTestSubKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($TestKey.Long.Substring("HKEY_CURRENT_USER\".Length), $true)
        Try {
            [OZORegistryTest.Native]::RegSetValueExW($OZOTestSubKey.Handle, $Name, 0, $KindNumber, $Data, $Data.Length) | Should -Be 0
        } Finally {
            $OZOTestSubKey.Dispose()
        }
    }
}

Describe "OZORegistryKey" {
    BeforeEach {
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Register-OZORegistryTestDoubles.ps1")
    }

    Context "Constructor and path handling" {
        It "reads an existing key given in the long form" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.keyPathValid | Should -BeTrue
            $Object.keyExists | Should -BeTrue
            $Object.namesRead | Should -BeTrue
            $Object.keyPath | Should -BeExactly ("Registry::" + $Key.Long)
        }
        It "converts a key given in the short form to the long form" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Short
            $Object.keyPath | Should -BeExactly ("Registry::" + $Key.Long)
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "reads a key given with a lowercase short hive name (B7)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key ("hkcu:" + $Key.Short.Substring(5))
            $Object.keyExists | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "marks <Path> as not valid" -ForEach @(
            @{ Path = "NoBackslash" }
            @{ Path = "HKXX:\Software" }
            @{ Path = "C:\Windows" }
        ) {
            $Object = Get-OZORegistryKey -Key $Path
            $Object.keyPathValid | Should -BeFalse
            $Object.keyExists | Should -BeFalse
            $Object.namesRead | Should -BeFalse
        }
        It "marks a key that doesn't exist" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.keyPathValid | Should -BeTrue
            $Object.keyExists | Should -BeFalse
            $Object.namesRead | Should -BeFalse
        }
        It "reports an empty key as names not read (unchanged 1.0.x behaviour)" {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.keyExists | Should -BeTrue
            $Object.namesRead | Should -BeFalse
        }
        It "reports a key whose only value is (default) as names not read (unchanged 1.0.x behaviour)" {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.namesRead | Should -BeFalse
        }
        It "reads a key that has a (default) value and named values, without throwing (B3)" {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.namesRead | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
            $Object.ReturnKeyNameValue("(default)") | Should -BeExactly "Name not found in Key"
        }
        It "reads a key whose path contains wildcard characters (B14)" {
            $Key = New-OZOTestKey
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App[1]")
            Add-OZOTestValue -Path ($Key.Drive + "\App[1]") -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\App[1]")
            $Object.keyExists | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "turns console output off in the logger unless -Display is given" {
            $Key = New-OZOTestKey
            (Get-OZORegistryKey -Key $Key.Long).Logger.ConsoleOutput | Should -Be "off"
            (Get-OZORegistryKey -Key $Key.Long -Display).Logger.ConsoleOutput | Should -Be "on"
        }
    }

    Context "Reading each value kind" {
        BeforeEach {
            $script:Key = New-OZOTestKey
            Add-OZOTestValue -Path $script:Key.Drive -Name "Str" -Value "plain" -Kind String
            Add-OZOTestValue -Path $script:Key.Drive -Name "Exp" -Value "%SystemRoot%\x" -Kind ExpandString
            Add-OZOTestValue -Path $script:Key.Drive -Name "Bin" -Value ([Byte[]](1, 2, 3)) -Kind Binary
            Add-OZOTestValue -Path $script:Key.Drive -Name "Dw" -Value 42 -Kind DWord
            Add-OZOTestValue -Path $script:Key.Drive -Name "Multi" -Value ([String[]]@("a", "b")) -Kind MultiString
            Add-OZOTestValue -Path $script:Key.Drive -Name "Qw" -Value ([Int64]5000000000) -Kind QWord
            Add-OZOTestValue -Path $script:Key.Drive -Name "StrPct" -Value "50%" -Kind String
            Add-OZOTestValue -Path $script:Key.Drive -Name "ExpPlain" -Value "C:\x" -Kind ExpandString
            $script:Object = Get-OZORegistryKey -Key $script:Key.Long
        }
        It "reports <Name> as type <Type>" -ForEach @(
            @{ Name = "Str"; Type = "String" }
            @{ Name = "Exp"; Type = "ExpandString" }
            @{ Name = "Bin"; Type = "Binary" }
            @{ Name = "Dw"; Type = "Dword" }
            @{ Name = "Multi"; Type = "MultString" }
            @{ Name = "Qw"; Type = "Qword" }
        ) {
            $script:Object.ReturnKeyNameType($Name) | Should -BeExactly $Type
        }
        It "reports a REG_SZ value that contains % as String, the kind in the registry (B9)" {
            $script:Object.ReturnKeyNameType("StrPct") | Should -BeExactly "String"
        }
        It "reports a REG_EXPAND_SZ value without % as ExpandString, the kind in the registry (B9)" {
            $script:Object.ReturnKeyNameType("ExpPlain") | Should -BeExactly "ExpandString"
        }
        It "returns each value as its PowerShell type" {
            $script:Object.ReturnKeyNameValue("Str") | Should -BeExactly "plain"
            $script:Object.ReturnKeyNameValue("Exp") | Should -BeExactly "%SystemRoot%\x"
            $Bin = $script:Object.ReturnKeyNameValue("Bin")
            , $Bin | Should -BeOfType [Byte[]]
            $Bin | Should -Be @(1, 2, 3)
            $script:Object.ReturnKeyNameValue("Dw") | Should -BeOfType [Int32]
            $script:Object.ReturnKeyNameValue("Dw") | Should -Be 42
            $Multi = $script:Object.ReturnKeyNameValue("Multi")
            , $Multi | Should -BeOfType [String[]]
            $Multi | Should -Be @("a", "b")
            $script:Object.ReturnKeyNameValue("Qw") | Should -BeOfType [Int64]
            $script:Object.ReturnKeyNameValue("Qw") | Should -Be 5000000000
        }
        It "returns 'Name not found in Key' from ReturnKeyNameValue for a missing name" {
            $script:Object.ReturnKeyNameValue("Missing") | Should -BeExactly "Name not found in Key"
        }
        It "returns 'Unsupported' from ReturnKeyNameType for a missing name (held: unchanged 1.0.x behaviour, open question)" {
            $script:Object.ReturnKeyNameType("Missing") | Should -BeExactly "Unsupported"
        }
    }

    Context "Status strings" {
        It "returns '<Expected>' for a key that <Case>" -ForEach @(
            @{ Case = "has an invalid path"; Make = { "NoBackslash" }; Expected = "Key path is not valid" }
            @{ Case = "doesn't exist"; Make = { (New-OZOTestKey -DoNotCreate).Long }; Expected = "Key not found" }
            @{ Case = "has no values"; Make = { (New-OZOTestKey).Long }; Expected = "Could not read key names" }
        ) {
            $Object = Get-OZORegistryKey -Key (& $Make)
            $Object.ReturnKeyNameValue("A") | Should -BeExactly $Expected
            $Object.ReturnKeyNameType("A") | Should -BeExactly $Expected
        }
    }

    Context "Staging changes in memory" {
        BeforeEach {
            $script:Key = New-OZOTestKey
            Add-OZOTestValue -Path $script:Key.Drive -Name "A" -Value "x" -Kind String
            Add-OZOTestValue -Path $script:Key.Drive -Name "D" -Value 1 -Kind DWord
            $script:Object = Get-OZORegistryKey -Key $script:Key.Long
        }
        It "refuses to add a name that already exists" {
            $script:Object.AddKeyName("A", "y") | Should -BeFalse
            $script:Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "adds a new name" {
            $script:Object.AddKeyName("B", "y") | Should -BeTrue
            $script:Object.ReturnKeyNameValue("B") | Should -BeExactly "y"
        }
        It "refuses to remove a name that doesn't exist" {
            $script:Object.RemoveKeyName("Missing") | Should -BeFalse
        }
        It "removes a name" {
            $script:Object.RemoveKeyName("A") | Should -BeTrue
            $script:Object.ReturnKeyNameValue("A") | Should -BeExactly "Name not found in Key"
        }
        It "refuses to update a name with a value of another type" {
            $script:Object.UpdateKeyName("D", "text") | Should -BeFalse
            $script:Object.ReturnKeyNameValue("D") | Should -Be 1
        }
        It "adds the name when updating one that doesn't exist" {
            $script:Object.UpdateKeyName("New", 5) | Should -BeTrue
            $script:Object.ReturnKeyNameType("New") | Should -BeExactly "Dword"
        }
        It "changes nothing in the registry before ProcessChanges" {
            $null = $script:Object.UpdateKeyName("A", "changed")
            $null = $script:Object.RemoveKeyName("D")
            Get-OZOTestRaw -Path $script:Key.Drive -Name "A" | Should -BeExactly "x"
            Get-OZOTestValueName -Path $script:Key.Drive | Should -Contain "D"
        }
    }

    Context "ProcessChanges: elevation (D9, L4)" {
        It "writes to HKCU without elevation, with the key given as <Form>, on the <Mode> path" -ForEach @(
            @{ Form = "HKEY_CURRENT_USER"; Mode = "default"; PendingChangesOnly = $false; Convert = { Param ($K) $K.Long } }
            @{ Form = "HKCU:"; Mode = "default"; PendingChangesOnly = $false; Convert = { Param ($K) $K.Short } }
            @{ Form = "hkcu:"; Mode = "default"; PendingChangesOnly = $false; Convert = { Param ($K) ("hkcu:" + $K.Short.Substring(5)) } }
            @{ Form = "hkey_current_user"; Mode = "default"; PendingChangesOnly = $false; Convert = { Param ($K) ("hkey_current_user" + $K.Long.Substring(17)) } }
            @{ Form = "HKEY_CURRENT_USER"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true; Convert = { Param ($K) $K.Long } }
            @{ Form = "HKCU:"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true; Convert = { Param ($K) $K.Short } }
            @{ Form = "hkcu:"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true; Convert = { Param ($K) ("hkcu:" + $K.Short.Substring(5)) } }
            @{ Form = "hkey_current_user"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true; Convert = { Param ($K) ("hkey_current_user" + $K.Long.Substring(17)) } }
        ) {
            $script:OZOTestIsAdministrator = $false
            # An existing key: add, update and remove
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key (& $Convert $Key) -PendingChangesOnly:$PendingChangesOnly
            $null = $Object.AddKeyName("A", "a")
            $null = $Object.UpdateKeyName("U", "v")
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "U")
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "v"
            # A new key
            $New = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key (& $Convert $New) -PendingChangesOnly:$PendingChangesOnly
            $null = $Object.AddKeyName("A", "a")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $New.Drive -Name "A" | Should -BeExactly "a"
            ($script:OZOTestLogMessages -join "`n") | Should -Not -Match 'requires Administrator privileges'
            Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 0 -Exactly
        }
        It "still refuses to write to <Path> without elevation, on the <Mode> path" -ForEach @(
            @{ Path = "HKLM:\SOFTWARE"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKEY_LOCAL_MACHINE\SOFTWARE"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKEY_USERS\.DEFAULT\Software"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKCR:"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKCC:\Software"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKLM:\SOFTWARE"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
            @{ Path = "HKEY_USERS\.DEFAULT\Software"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
            @{ Path = "HKCR:"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
            @{ Path = "HKCC:\Software"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
            # A non-HKCU key whose path contains the HKCU prefix later on: the HKCU exemption must match only at the start
            @{ Path = "HKLM:\SOFTWARE\Registry::HKEY_CURRENT_USER\x"; Mode = "default"; PendingChangesOnly = $false }
            @{ Path = "HKLM:\SOFTWARE\Registry::HKEY_CURRENT_USER\x"; Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
        ) {
            $script:OZOTestIsAdministrator = $false
            # A key that is never created: the refusal comes first, and the guards and the unelevated runner refuse any write that gets past it
            $Object = Get-OZORegistryKey -Key ($Path + "\OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N")) -PendingChangesOnly:$PendingChangesOnly
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -eq "Error: Writing registry keys requires Administrator privileges." }).Count | Should -Be 1
            Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 1 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-Item -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 0 -Exactly
        }
    }

    Context "ProcessChanges: adding" {
        It "adds a <Type> value to an existing key as <Kind>" -ForEach @(
            @{ Type = "String"; Value = "text"; Kind = "String" }
            @{ Type = "ExpandString"; Value = "%TEMP%\x"; Kind = "ExpandString" }
            @{ Type = "Binary"; Value = ([Byte[]](9, 8)); Kind = "Binary" }
            @{ Type = "Dword"; Value = ([Int32]7); Kind = "DWord" }
            @{ Type = "MultString"; Value = ([String[]]@("p", "q")); Kind = "MultiString" }
            @{ Type = "Qword"; Value = ([Int64]7); Kind = "QWord" }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "Existing" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.AddKeyName("New", $Value) | Should -BeTrue
            $Object.ReturnKeyNameType("New") | Should -BeExactly $Type
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "New" | Should -BeExactly $Kind
            Get-OZOTestRaw -Path $Key.Drive -Name "New" | Should -Be $Value
            Get-OZOTestRaw -Path $Key.Drive -Name "Existing" | Should -BeExactly "keep"
        }
        It "creates a key that doesn't exist, with a MultString value (B2)" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("M", [String[]]@("a", "b"))
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "M" | Should -BeExactly "MultiString"
        }
        It "reports the new key as existing and readable after ProcessChanges creates it (B11)" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            $Object.keyExists | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "applies a second round of changes to a key that the first ProcessChanges created" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            $null = $Object.UpdateKeyName("A", "y")
            $null = $Object.AddKeyName("B", 2)
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "y"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -Be 2
        }
        It "returns False and logs an error when the parent key doesn't exist" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\Child")
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Failed to create registry key'
        }
        It "returns False without throwing for a key whose path isn't valid (B10: 1.0.1 threw in Windows PowerShell 5.1)" {
            $Object = Get-OZORegistryKey -Key "NoBackslash"
            $null = $Object.AddKeyName("A", "x")
            { $script:Result = $Object.ProcessChanges() } | Should -Not -Throw
            $script:Result | Should -BeFalse
        }
    }

    Context "ProcessChanges: updating" {
        It "updates a <Kind> value and keeps its kind" -ForEach @(
            @{ Kind = "String"; Old = "a"; New = "b" }
            @{ Kind = "ExpandString"; Old = "%TEMP%\a"; New = "%TEMP%\b" }
            @{ Kind = "Binary"; Old = ([Byte[]](1, 2)); New = ([Byte[]](3, 4, 5)) }
            @{ Kind = "DWord"; Old = ([Int32]1); New = ([Int32]2) }
            @{ Kind = "MultiString"; Old = ([String[]]@("a", "b")); New = ([String[]]@("c")) }
            @{ Kind = "QWord"; Old = ([Int64]1); New = ([Int64]2) }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value $Old -Kind $Kind
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.UpdateKeyName("V", $New) | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly $Kind
            Get-OZOTestRaw -Path $Key.Drive -Name "V" | Should -Be $New
        }
        It "writes a change of letter case only (B12)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value "abc" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("V", "ABC")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "V" | Should -BeExactly "ABC"
        }
        It "updates a REG_SZ value that contains % (B9)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value "50%" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("V", "75%")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "V" | Should -BeExactly "75%"
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly "String"
        }
        It "doesn't rewrite an unchanged <Kind> value (B12)" -ForEach @(
            @{ Kind = "String"; Value = "a" }
            @{ Kind = "ExpandString"; Value = "%TEMP%\a" }
            @{ Kind = "Binary"; Value = ([Byte[]](1, 2)) }
            @{ Kind = "MultiString"; Value = ([String[]]@("a", "b")) }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value $Value -Kind $Kind
            Add-OZOTestValue -Path $Key.Drive -Name "Other" -Value "o" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("Other", "changed")
            $Object.ProcessChanges() | Should -BeTrue
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.Name -eq "Other" }
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.Name -eq "V" }
        }
        It "returns False when an update fails with a non-terminating error (B6)" {
            # Make the real cmdlet fail with its own non-terminating error (a missing key), so -ErrorAction behaves as it would in production
            Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith {
                $Splat = @{}
                ForEach ($Parameter in $PesterBoundParameters.Keys) { $Splat[$Parameter] = $PesterBoundParameters[$Parameter] }
                ForEach ($PathParameter in @("Path", "LiteralPath")) {
                    If ($Splat.ContainsKey($PathParameter) -eq $true) { $Splat[$PathParameter] = ([String](@($Splat[$PathParameter])[0]) + "\MissingSubkey") }
                }
                Microsoft.PowerShell.Management\Set-ItemProperty @Splat
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("V", "b")
            & { $Object.ProcessChanges() } 2> $null | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Unable to update V'
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 1 -Exactly
        }
    }

    Context "ProcessChanges: removing and data safety" {
        It "removes a name that was removed, and nothing else" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "B" -Value "y" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("A")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("B")
        }
        It "never removes the (default) value, and reports success, on a key with named values (B5)" {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("B", "y")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 0 -Exactly
        }
        It "never removes the (default) value, and reports success, on a key whose only value is (default) (B5)" {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("B", "y")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "y"
        }
        It "removes only the named value when the name contains wildcard characters (B13)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "a*" -Value "star" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "abc" -Value "keep" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "a?" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("a*")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("a?", "abc")
        }
        It "updates only the named value when the name contains wildcard characters (guard: 1.0.1 already did)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "a*" -Value "star" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "abc" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("a*", "changed")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "a*" | Should -BeExactly "changed"
            Get-OZOTestRaw -Path $Key.Drive -Name "abc" | Should -BeExactly "keep"
        }
        It "writes to a key whose path contains wildcard characters (B14)" {
            $Key = New-OZOTestKey
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App[1]")
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App1")
            Add-OZOTestValue -Path ($Key.Drive + "\App1") -Name "A" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\App[1]")
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path ($Key.Drive + "\App[1]") -Name "A" | Should -BeExactly "x"
            Get-OZOTestRaw -Path ($Key.Drive + "\App1") -Name "A" | Should -BeExactly "keep"
        }
        It "doesn't remove values that another process added to a key it didn't read" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("Mine", "x")
            $null = Microsoft.PowerShell.Management\New-Item -Path $Key.Drive
            Add-OZOTestValue -Path $Key.Drive -Name "Theirs" -Value "keep" -Kind String
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "Theirs" | Should -BeExactly "keep"
            Get-OZOTestRaw -Path $Key.Drive -Name "Mine" | Should -BeExactly "x"
            # A second round must not remove the other process's value either
            $null = $Object.UpdateKeyName("Mine", "y")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "Theirs" | Should -BeExactly "keep"
            Get-OZOTestRaw -Path $Key.Drive -Name "Mine" | Should -BeExactly "y"
        }
        It "creates a new key whose path contains wildcard characters (B14)" {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\New[1]")
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path ($Key.Drive + "\New[1]") -Name "A" | Should -BeExactly "x"
        }
        It "doesn't remove values when the names couldn't all be read (data-loss guard)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            # Simulate the state ReadKeyNames leaves when it can't represent every value: names cleared, namesRead False
            $Object.Names.Clear()
            $Object.namesRead = $false
            $null = $Object.AddKeyName("B", "new")
            $null = $Object.ProcessChanges()
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "keep"
        }
    }

    Context "ProcessChanges: order, failure safety and logging" {
        It "keeps a removed value when an add fails (L2)" {
            Mock -ModuleName OZORegistry -CommandName New-ItemProperty -MockWith { throw "Injected add failure" }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "Z" -Value "z" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("X")
            $null = $Object.AddKeyName("Y", "y")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 0 -Exactly
        }
        It "keeps a removed value when an update fails (L2)" {
            Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith { throw "Injected update failure" }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("X")
            $null = $Object.UpdateKeyName("U", "changed")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
        }
        It "writes adds, then updates, then removals (L2)" {
            $script:Order = [System.Collections.Generic.List[String]]::new()
            Mock -ModuleName OZORegistry -CommandName New-ItemProperty -MockWith { $script:Order.Add("add"); Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Microsoft.PowerShell.Management\New-ItemProperty @PesterBoundParameters }
            Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith { $script:Order.Add("update"); Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Microsoft.PowerShell.Management\Set-ItemProperty @PesterBoundParameters }
            Mock -ModuleName OZORegistry -CommandName Remove-ItemProperty -MockWith { $script:Order.Add("remove"); Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters; Microsoft.PowerShell.Management\Remove-ItemProperty @PesterBoundParameters }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("X")
            $null = $Object.UpdateKeyName("U", "changed")
            $null = $Object.AddKeyName("Y", "y")
            $Object.ProcessChanges() | Should -BeTrue
            @($script:Order) | Should -Be @("add", "update", "remove")
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("U", "Y")
        }
        It "logs the reason when <Case> fails (I4)" -ForEach @(
            @{ Case = "creating a key"; Command = "New-Item"; Existing = $false; Change = { Param ($O) $null = $O.AddKeyName("A", "a") } }
            @{ Case = "creating a value in a new key"; Command = "New-ItemProperty"; Existing = $false; Change = { Param ($O) $null = $O.AddKeyName("A", "a") } }
            @{ Case = "adding a value"; Command = "New-ItemProperty"; Existing = $true; Change = { Param ($O) $null = $O.AddKeyName("A", "a") } }
            @{ Case = "updating a value"; Command = "Set-ItemProperty"; Existing = $true; Change = { Param ($O) $null = $O.UpdateKeyName("Old", "changed") } }
            @{ Case = "removing a value"; Command = "Remove-ItemProperty"; Existing = $true; Change = { Param ($O) $null = $O.RemoveKeyName("Old") } }
        ) {
            Mock -ModuleName OZORegistry -CommandName $Command -MockWith { throw "Injected reason 7f3c" }
            $Key = New-OZOTestKey -DoNotCreate:($Existing -eq $false)
            If ($Existing -eq $true) { Add-OZOTestValue -Path $Key.Drive -Name "Old" -Value "o" -Kind String }
            $Object = Get-OZORegistryKey -Key $Key.Long
            & $Change $Object
            $Object.ProcessChanges() | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: *Injected reason 7f3c*" }).Count | Should -Be 1
        }
        It "never writes a value to the log, on any path" {
            $Sentinel = ("Sentinel" + [Guid]::NewGuid().ToString("N"))
            # New key, value added
            $New = New-OZOTestKey -DoNotCreate
            Write-OZORegistryKeyNameValue -Key $New.Long -Name "S" -Value $Sentinel | Should -BeTrue
            # Existing key, value updated, read back and removed
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "S" -Value "old" -Kind String
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "S" -Value $Sentinel | Should -BeTrue
            Read-OZORegistryKeyNameValue -Key $Key.Long -Name "S" | Should -BeExactly $Sentinel
            $Object = Get-OZORegistryKey -Key $Key.Long -Display
            $null = $Object.RemoveKeyName("S")
            $Object.ProcessChanges() | Should -BeTrue
            # Type mismatch
            Add-OZOTestValue -Path $Key.Drive -Name "D" -Value 1 -Kind DWord
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "D" -Value $Sentinel | Should -BeFalse
            # Failed add, update and creation, each with the real cmdlet failing on a missing key
            Mock -ModuleName OZORegistry -CommandName New-ItemProperty -MockWith {
                $Splat = @{}
                ForEach ($Parameter in $PesterBoundParameters.Keys) { $Splat[$Parameter] = $PesterBoundParameters[$Parameter] }
                $Splat["LiteralPath"] = ([String]$Splat["LiteralPath"] + "\MissingSubkey\Deeper")
                Microsoft.PowerShell.Management\New-ItemProperty @Splat
            }
            Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith {
                $Splat = @{}
                ForEach ($Parameter in $PesterBoundParameters.Keys) { $Splat[$Parameter] = $PesterBoundParameters[$Parameter] }
                $Splat["LiteralPath"] = ([String]$Splat["LiteralPath"] + "\MissingSubkey\Deeper")
                Microsoft.PowerShell.Management\Set-ItemProperty @Splat
            }
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "A" -Value $Sentinel | Should -BeFalse
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "U" -Value $Sentinel | Should -BeFalse
            Write-OZORegistryKeyNameValue -Key (New-OZOTestKey -DoNotCreate).Long -Name "A" -Value $Sentinel | Should -BeFalse
            # Not elevated, outside HKCU (a key that is never created)
            $script:OZOTestIsAdministrator = $false
            Write-OZORegistryKeyNameValue -Key ("HKLM:\SOFTWARE\OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N")) -Name "A" -Value $Sentinel | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'requires Administrator privileges'
            # The log has messages, and none of them contains the value
            $script:OZOTestLogMessages.Count | Should -BeGreaterThan 10
            @($script:OZOTestLogMessages | Where-Object { $_.Contains($Sentinel) }) | Should -BeNullOrEmpty
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: *" }).Count | Should -BeGreaterThan 3
            # The failing pass-through mocks were really called
            Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Scope It
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Scope It
        }
    }

    Context "Held for the human: concurrent changes and a value named (default)" {
        It "keeps a value that another process added after the read (F1: 1.0.1 kept it; 1.1.0 before this fix removed it)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "Gone" -Value "g" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            Add-OZOTestValue -Path $Key.Drive -Name "Late" -Value "theirs" -Kind String
            $null = $Object.AddKeyName("B", "b")
            $null = $Object.RemoveKeyName("Gone")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "B", "Late")
        }
        It "reverts another process's change to a value it read (held: M1)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "mine" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "theirs"
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "mine"
        }
        It "re-creates a value another process removed (held: M1; 1.0.1 threw instead)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "A"
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
        }
        It "updates the unnamed default value, not a value literally named (default) (held: L1)" {
            $Key = New-OZOTestKey
            $SubKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($Key.Long.Substring("HKEY_CURRENT_USER\".Length), $true)
            Try { $SubKey.SetValue("(default)", "literal") } Finally { $SubKey.Dispose() }
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.ReturnKeyNameValue("(default)") | Should -BeExactly "literal"
            $null = $Object.UpdateKeyName("(default)", "changed")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "(default)" | Should -BeExactly "literal"
            Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "changed"
        }
    }

    Context "Kinds the module can't read (F2)" {
        It "reads a key that has a value of kind number <KindNumber> (<KindName>) without throwing, reporting it as Unknown" -ForEach @(
            @{ KindNumber = 6; KindName = "REG_LINK" }
            @{ KindNumber = 8; KindName = "REG_RESOURCE_LIST" }
            @{ KindNumber = 9; KindName = "REG_FULL_RESOURCE_DESCRIPTOR" }
            @{ KindNumber = 10; KindName = "REG_RESOURCE_REQUIREMENTS_LIST" }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestRawValue -TestKey $Key -Name "Odd" -KindNumber $KindNumber -Data ([Byte[]](1, 2, 3, 4))
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.namesRead | Should -BeTrue
            $Object.ReturnKeyNameType("Odd") | Should -BeExactly "Unknown"
            $Object.ReturnKeyNameValue("Odd") | Should -BeExactly "Unhandled type"
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "a"
            Read-OZORegistryKeyNameValue -Key $Key.Long -Name "A" | Should -BeExactly "a"
            Read-OZORegistryKeyNameType -Key $Key.Long -Name "Odd" | Should -BeExactly "Unknown"
        }
        It "never writes or removes such a value unless the caller removes it" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestRawValue -TestKey $Key -Name "Odd" -KindNumber 6 -Data ([Byte[]](1, 2, 3, 4))
            # Changes to other names leave it alone
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "A" -Value "b" | Should -BeTrue
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("C", "c")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestValueName -Path $Key.Drive | Should -Contain "Odd"
            Get-OZOTestKind -Path $Key.Drive -Name "Odd" | Should -BeExactly "Unknown"
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.Name -eq "Odd" }
            # Updating it is refused
            $Object.UpdateKeyName("Odd", "x") | Should -BeFalse
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "Odd" -Value "x" | Should -BeFalse
            Get-OZOTestKind -Path $Key.Drive -Name "Odd" | Should -BeExactly "Unknown"
            # Removing it, when asked, works
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.RemoveKeyName("Odd") | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestValueName -Path $Key.Drive | Should -Not -Contain "Odd"
        }
        It "reports REG_NONE and REG_DWORD_BIG_ENDIAN values as Binary and refuses to update them (characterisation)" -ForEach @(
            @{ KindNumber = 0 }
            @{ KindNumber = 5 }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestRawValue -TestKey $Key -Name "Raw" -KindNumber $KindNumber -Data ([Byte[]](1, 2, 3, 4))
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.ReturnKeyNameType("Raw") | Should -BeExactly "Binary"
            $Object.UpdateKeyName("Raw", [Byte[]](9, 9, 9, 9)) | Should -BeTrue
            $Object.ProcessChanges() | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Type mismatch when attempting to update Raw'
            @(Get-OZOTestRaw -Path $Key.Drive -Name "Raw") | Should -Be @(1, 2, 3, 4)
        }
    }

    Context "Unknown-kind values removed by another process (F3)" {
        It "doesn't re-create an Unknown-kind value that another process removed after the read" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestRawValue -TestKey $Key -Name "Odd" -KindNumber 6 -Data ([Byte[]](1, 2, 3, 4))
            $Object = Get-OZORegistryKey -Key $Key.Long
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "Odd"
            $null = $Object.AddKeyName("C", "c")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "C")
        }
        It "re-creates a deleted key without its Unknown-kind value" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestRawValue -TestKey $Key -Name "Odd" -KindNumber 6 -Data ([Byte[]](1, 2, 3, 4))
            $Object = Get-OZORegistryKey -Key $Key.Long
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.AddKeyName("C", "c")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "C")
        }
    }

    Context "Read-time snapshot of names (N03, N04)" {
        It "keeps a value that another process re-added after an earlier ProcessChanges removed it (N03)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeTrue
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "theirs" -Kind String
            $null = $Object.UpdateKeyName("A", "b")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "theirs"
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "b"
        }
        It "doesn't try to remove a value that another process already removed (N04)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.RemoveKeyName("X")
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "X"
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("A")
            @($script:OZOTestLogMessages | Where-Object { $_ -like "*Failed to remove*" }) | Should -BeNullOrEmpty
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 0 -Exactly
        }
    }

    Context "More update and failure paths" {
        It "updates a <Kind> value to another of the same length" -ForEach @(
            @{ Kind = "MultiString"; Old = ([String[]]@("a", "b")); New = ([String[]]@("a", "c")) }
            @{ Kind = "Binary"; Old = ([Byte[]](1, 2)); New = ([Byte[]](1, 3)) }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "V" -Value $Old -Kind $Kind
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.UpdateKeyName("V", $New) | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestRaw -Path $Key.Drive -Name "V") | Should -Be @($New)
        }
        It "keeps the staged changes after a partial failure, and a second ProcessChanges applies them" {
            $script:OZOTestSetCalls = 0
            Mock -ModuleName OZORegistry -CommandName Set-ItemProperty -MockWith {
                $script:OZOTestSetCalls++
                If ($script:OZOTestSetCalls -eq 1) { throw "Injected first-call failure" }
                Assert-OZOTestRegistryTarget -BoundParameters $PesterBoundParameters
                Microsoft.PowerShell.Management\Set-ItemProperty @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("U", "changed")
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "u"
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            $Object.ReturnKeyNameValue("U") | Should -BeExactly "changed"
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "changed"
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("U")
            $script:OZOTestSetCalls | Should -Be 2
        }
        It "doesn't change an expandable string when its name is removed and added back as a plain string (characterisation)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "E" -Value "%TEMP%\a" -Kind ExpandString
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.RemoveKeyName("E") | Should -BeTrue
            $Object.AddKeyName("E", "plain") | Should -BeTrue
            $Object.ReturnKeyNameType("E") | Should -BeExactly "String"
            $Object.ProcessChanges() | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Type mismatch when attempting to update E'
            Get-OZOTestRaw -Path $Key.Drive -Name "E" | Should -BeExactly "%TEMP%\a"
            Get-OZOTestKind -Path $Key.Drive -Name "E" | Should -BeExactly "ExpandString"
        }
        It "treats names as case-insensitive, as the registry does" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "Alpha" -Value "one" -Kind String
            Read-OZORegistryKeyNameValue -Key $Key.Long -Name "alpha" | Should -BeExactly "one"
            Write-OZORegistryKeyNameValue -Key $Key.Long -Name "ALPHA" -Value "two" | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("Alpha")
            Get-OZOTestRaw -Path $Key.Drive -Name "Alpha" | Should -BeExactly "two"
            (Get-OZORegistryKey -Key $Key.Long).AddKeyName("ALPHA", "three") | Should -BeFalse
        }
        It "re-creates the whole key, with every name it read, when another process deleted the key after the read (held: M1)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "B")
        }
        It "creates App[1] when it is missing, even though App1 exists (M27)" {
            $Key = New-OZOTestKey
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App1")
            Add-OZOTestValue -Path ($Key.Drive + "\App1") -Name "A" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\App[1]")
            $Object.keyExists | Should -BeFalse
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path ($Key.Drive + "\App[1]") -Name "A" | Should -BeExactly "x"
            Get-OZOTestRaw -Path ($Key.Drive + "\App1") -Name "A" | Should -BeExactly "keep"
        }
    }

    Context "Display" {
        It "shows the key on the host when the session is interactive and Display is on" {
            $script:OZOTestIsInteractive = $true
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -Display
            $null = $Object.UpdateKeyName("A", "y")
            Should -Invoke -ModuleName OZORegistry -CommandName Out-Host -Scope It
            ($script:OZOTestHostOutput | Out-String -Width 4096) | Should -Match 'pending changes'
        }
        It "shows nothing when Display is off, and SetDisplay turns it on" {
            $script:OZOTestIsInteractive = $true
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $Object.DisplayKey()
            Should -Invoke -ModuleName OZORegistry -CommandName Out-Host -Times 0 -Exactly -Scope It
            $Object.SetDisplay($true)
            $Object.Display | Should -BeTrue
            $Object.DisplayKey()
            Should -Invoke -ModuleName OZORegistry -CommandName Out-Host -Scope It
        }
        It "shows nothing in a session that isn't interactive" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -Display
            $Object.DisplayKey()
            Should -Invoke -ModuleName OZORegistry -CommandName Out-Host -Times 0 -Exactly -Scope It
        }
    }

    Context "-WhatIf on the default path (characterisation: 1.1.0 behaviour, pinned)" {
        It "returns True, writes nothing and clears the staged changes under -WhatIf set in the module's caller" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.UpdateKeyName("A", "changed")
            $null = $Object.RemoveKeyName("X")
            $null = $Object.AddKeyName("B", "b")
            $Result = Invoke-OZOInModule -ScriptBlock { Param ($O) $WhatIfPreference = $true; $O.ProcessChanges() } -ArgumentList $Object 6> $null
            $Result | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "X")
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "a"
            $Object.ReturnKeyNameValue("X") | Should -BeExactly "x"
            $Object.ReturnKeyNameValue("B") | Should -BeExactly "Name not found in Key"
            Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 1 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 1 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 1 -Exactly
        }
        It "doesn't create a new key under -WhatIf set in the module's script scope, and returns False because the value can't be created in a key that doesn't exist" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("A", "a")
            $Result = Invoke-OZOInModule -ScriptBlock { Param ($O) $script:WhatIfPreference = $true; Try { $O.ProcessChanges() } Finally { $script:WhatIfPreference = $false; Remove-Variable -Name WhatIfPreference -Scope Script } } -ArgumentList $Object 6> $null
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            Should -Invoke -ModuleName OZORegistry -CommandName New-Item -Times 1 -Exactly
            $Result | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Error creating A in .*Cannot find path'
            $Object.keyExists | Should -BeFalse
        }
    }

    Context "PendingChangesOnly: the opt-in API" {
        It "is off by default, on with -PendingChangesOnly, and changed by SetPendingChangesOnly" {
            $Key = New-OZOTestKey
            (Get-OZORegistryKey -Key $Key.Long).PendingChangesOnly | Should -BeFalse
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $Object.PendingChangesOnly | Should -BeTrue
            $Object.Display | Should -BeFalse
            $Object.SetPendingChangesOnly($false)
            $Object.PendingChangesOnly | Should -BeFalse
            $Object.SetPendingChangesOnly($true)
            $Object.PendingChangesOnly | Should -BeTrue
            (Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly -Display).Display | Should -BeTrue
        }
        It "has a constructor overload (String, Boolean, Boolean), and the two-argument constructor stays off" {
            $Key = New-OZOTestKey
            $Objects = Invoke-OZOInModule -ScriptBlock { Param ($P) @([OZORegistryKey]::new($P, $false, $true), [OZORegistryKey]::new($P, $false)) } -ArgumentList $Key.Long
            $Objects[0].PendingChangesOnly | Should -BeTrue
            $Objects[1].PendingChangesOnly | Should -BeFalse
        }
        It "records the pending changes whatever the mode, so turning it on later applies only them" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "mine" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long
            $null = $Object.AddKeyName("B", "b")
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "theirs"
            $Object.SetPendingChangesOnly($true)
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "theirs"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
        }
    }

    Context "PendingChangesOnly: a / in the key path (PaulBlart L2)" {
        It "refuses a key path containing / (<Case>) with adds pending, logs an Error, opens and creates no handle, and writes nothing" -ForEach @(
            @{ Case = "below the key, long form"; Suffix = "\G/H"; Short = $false }
            @{ Case = "below the key, short form"; Suffix = "\G/H"; Short = $true }
            @{ Case = "in the key's own name"; Suffix = "/G"; Short = $false }
        ) {
            $Key = New-OZOTestKey
            $Path = ($Key.Long + $Suffix)
            If ($Short -eq $true) { $Path = ($Key.Short + $Suffix) }
            $Object = Get-OZORegistryKey -Key $Path -PendingChangesOnly
            $null = $Object.AddKeyName("A", "secret-value-9c2e")
            $Object.ProcessChanges() | Should -BeFalse
            $Expected = ("Error: The key path Registry::" + $Key.Long + $Suffix + " contains a `"/`" character, which isn't a key separator when PendingChangesOnly is True; no changes were written. Use `"\`" between key names.")
            @($script:OZOTestLogMessages | Where-Object { $_ -ceq $Expected }).Count | Should -Be 1
            ($script:OZOTestLogMessages -join "`n") | Should -Not -Match 'secret-value-9c2e'
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 0 -Exactly
            # Nothing was created: no subkey of the test key, and no new key beside it
            $OZOTestRoot = (Get-PSDrive -Name TestRegistry).Root
            $OZOTestRootKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($OZOTestRoot.Substring("HKEY_CURRENT_USER\".Length))
            Try { @($OZOTestRootKey.GetSubKeyNames() | Where-Object { $_ -like ($Key.Name + "*") }) | Should -Be @($Key.Name) } Finally { $OZOTestRootKey.Dispose() }
            @(Get-ChildItem -LiteralPath $Key.Drive) | Should -HaveCount 0
            # The staged add is kept, as after any other refusal
            @($Object.pendingNames) | Should -Be @("A")
        }
        It "refuses a key path containing / with only <Case> pending, and leaves the key it read untouched" -ForEach @(
            @{ Case = "updates"; Change = { Param ($O) $null = $O.UpdateKeyName("U", "changed") } }
            @{ Case = "removals"; Change = { Param ($O) $null = $O.RemoveKeyName("X") } }
            @{ Case = "updates and removals"; Change = { Param ($O) $null = $O.UpdateKeyName("U", "changed"); $null = $O.RemoveKeyName("X") } }
        ) {
            # A key literally named G/H (reads take / literally, as .NET does), so the object reads it and stages changes to it
            $Key = New-OZOTestKey
            $OZOTestParent = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($Key.Long.Substring("HKEY_CURRENT_USER\".Length), $true)
            Try {
                $OZOTestLiteral = $OZOTestParent.CreateSubKey("G/H")
                Try { $OZOTestLiteral.SetValue("U", "u"); $OZOTestLiteral.SetValue("X", "x") } Finally { $OZOTestLiteral.Dispose() }
            } Finally { $OZOTestParent.Dispose() }
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\G/H") -PendingChangesOnly
            $Object.keyExists | Should -BeTrue
            & $Change $Object
            $Object.ProcessChanges() | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -clike "Error: The key path Registry::*\G/H contains a `"/`" character, which isn't a key separator when PendingChangesOnly is True; no changes were written.*" }).Count | Should -Be 1
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 0 -Exactly
            $OZOTestCheck = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey(($Key.Long.Substring("HKEY_CURRENT_USER\".Length) + "\G/H"))
            Try {
                $OZOTestCheck.GetValue("U") | Should -BeExactly "u"
                $OZOTestCheck.GetValue("X") | Should -BeExactly "x"
            } Finally { $OZOTestCheck.Dispose() }
            @($Object.pendingNames).Count | Should -BeGreaterThan 0
        }
        It "doesn't change the default path: a key path containing / still goes to New-Item, with no / Error" {
            $Key = New-OZOTestKey
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\X")
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\X/Y")
            $null = $Object.AddKeyName("A", "a")
            $null = $Object.ProcessChanges()
            ($script:OZOTestLogMessages -join "`n") | Should -Not -Match 'character, which isn''t a key separator'
            Should -Invoke -ModuleName OZORegistry -CommandName New-Item -Times 1 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 0 -Exactly
            # New-Item treats / as a key separator (1.1.0 behaviour, pinned; whether to refuse / here too is a 1.3.0 question)
            Test-Path -LiteralPath ($Key.Drive + "\X\Y") | Should -BeTrue
        }
        It "keeps HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\x in HKCU or fails, on the <Mode> path (PaulBlart I1; every write mocked)" -ForEach @(
            @{ Mode = "default"; PendingChangesOnly = $false }
            @{ Mode = "PendingChangesOnly"; PendingChangesOnly = $true }
        ) {
            $script:OZOTestIsAdministrator = $false
            $script:OZOTestTargets = [System.Collections.Generic.List[String]]::new()
            # No real write in this test: every write records its target and fails as New-Item does for this path (probed on 7.6.11 and 5.1, HKCU only, 2026-12-21)
            Mock -ModuleName OZORegistry -CommandName New-Item -MockWith { $script:OZOTestTargets.Add([String]$Path); throw "The registry key at the specified path does not exist." }
            Mock -ModuleName OZORegistry -CommandName New-ItemProperty -MockWith { $script:OZOTestTargets.Add([String]$LiteralPath); throw "Not reached" }
            Mock -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -MockWith { $script:OZOTestTargets.Add([String](Invoke-OZOInModule -ScriptBlock { Param ($P) (Get-OZORegistryKeyLocation -KeyPath $P).Hive } -ArgumentList $KeyPath)); return $null }
            Mock -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -MockWith { $script:OZOTestTargets.Add([String](Invoke-OZOInModule -ScriptBlock { Param ($P) (Get-OZORegistryKeyLocation -KeyPath $P).Hive } -ArgumentList $KeyPath)); throw "The registry key at the specified path does not exist." }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { $script:OZOTestTargets.Add("Set"); throw "Not reached" }
            $Leaf = ("OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N"))
            $Object = Get-OZORegistryKey -Key ("HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\" + $Leaf) -PendingChangesOnly:$PendingChangesOnly
            $Object.keyPathValid | Should -BeTrue
            $Object.keyExists | Should -BeFalse
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeFalse
            # Treated as HKCU (no elevation asked), and each target named stays in HKCU
            Should -Invoke -ModuleName OZORegistry -CommandName Test-OZOLocalAdministrator -Times 0 -Exactly
            $script:OZOTestTargets.Count | Should -BeGreaterThan 0
            ForEach ($OZOTestTarget in $script:OZOTestTargets) { $OZOTestTarget | Should -BeIn @(("Registry::HKEY_CURRENT_USER\..\HKEY_LOCAL_MACHINE\" + $Leaf), "CurrentUser") }
            Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            Test-Path -LiteralPath ("Registry::HKEY_LOCAL_MACHINE\" + $Leaf) | Should -BeFalse
        }
    }

    Context "PendingChangesOnly: other processes' changes (M1)" {
        It "keeps another process's change to a value it read but didn't change" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "mine" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "theirs"
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "theirs"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
        }
        It "doesn't re-create a value another process removed" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "A"
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("B")
        }
        It "keeps a value another process added" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Add-OZOTestValue -Path $Key.Drive -Name "Late" -Value "theirs" -Kind String
            $null = $Object.RemoveKeyName("A")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("Late")
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 1 -Exactly
        }
        It "doesn't re-create a key another process deleted, and returns False with a warning" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process deleted .* after it was read'
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
        }
        It "skips an update to a value another process changed, warns, returns False and removes nothing" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "theirs"
            $null = $Object.UpdateKeyName("A", "mine")
            $null = $Object.RemoveKeyName("X")
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "theirs"
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process changed A in .* after it was read; skipped the change'
            # The conflicting change stays pending, so a second call still refuses it
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "theirs"
        }
        It "skips removing a value another process changed" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "X" -Value "theirs"
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "theirs"
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "skips an update to a value whose kind another process changed" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "same" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "A"
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "same" -Kind ExpandString
            $null = $Object.UpdateKeyName("A", "mine")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestKind -Path $Key.Drive -Name "A" | Should -BeExactly "ExpandString"
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "same"
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process changed A in '
        }
        It "skips adding a name another process added with another value" {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Add-OZOTestValue -Path $Key.Drive -Name "B" -Value "theirs" -Kind String
            $null = $Object.AddKeyName("B", "mine")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "theirs"
        }
        It "treats a change that another process already made as done, without writing" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("A", "new")
            $null = $Object.RemoveKeyName("X")
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "new"
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "X"
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("A")
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 1 -Exactly
        }
        It "doesn't touch a name that was added and then removed, whatever another process did with it" {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("T", "t")
            $null = $Object.RemoveKeyName("T")
            Add-OZOTestValue -Path $Key.Drive -Name "T" -Value "theirs" -Kind String
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "T" | Should -BeExactly "theirs"
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 1 -Exactly
        }
        It "checks a later round against what it wrote, not against the first read" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("A", "b")
            $Object.ProcessChanges() | Should -BeTrue
            $null = $Object.UpdateKeyName("A", "c")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "c"
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 2 -Exactly
        }
        It "treats a value another process wrote with the same data but another kind as a conflict, not as done (D10, C4)" {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("B", ([Int32]5))
            Add-OZOTestValue -Path $Key.Drive -Name "B" -Value "5" -Kind String
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestKind -Path $Key.Drive -Name "B" | Should -BeExactly "String"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "5"
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process changed B in .* after it was read; skipped the change'
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            # The change stays staged, so a second call still refuses it
            $Object.ProcessChanges() | Should -BeFalse
        }
        It "doesn't drop a name removed and added back with the same data as another kind (D10, N4)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "D" -Value 5 -Kind DWord
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("D")
            $null = $Object.AddKeyName("D", "5")
            $Object.ProcessChanges() | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Error: Type mismatch when attempting to update D in '
            Get-OZOTestKind -Path $Key.Drive -Name "D" | Should -BeExactly "DWord"
            Get-OZOTestRaw -Path $Key.Drive -Name "D" | Should -Be 5
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "still treats the same data and kind as done, and an unchanged value as nothing to write (guard for D10)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "D" -Value 5 -Kind DWord
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("N", ([Int32]7))
            $null = $Object.RemoveKeyName("D")
            $null = $Object.AddKeyName("D", ([Int32]5))
            Add-OZOTestValue -Path $Key.Drive -Name "N" -Value 7 -Kind DWord
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "N" | Should -BeExactly "DWord"
            Get-OZOTestRaw -Path $Key.Drive -Name "D" | Should -Be 5
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "doesn't re-create a value another process removed when the caller updated it, and warns (P7: pinned)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "K" -Value "k" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-ItemProperty -LiteralPath $Key.Drive -Name "A"
            $null = $Object.UpdateKeyName("A", "b")
            $Object.ProcessChanges() | Should -BeFalse
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("K")
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process changed A in .* after it was read'
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "skips an update to a key another process deleted, saying the key was deleted (P2)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.UpdateKeyName("A", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process deleted .* after it was read; skipped the change to A\. Get the key again'
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
        }
        It "treats removing a value from a key another process deleted as done, and doesn't re-create the key (P2b: pinned)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.RemoveKeyName("A")
            $Object.ProcessChanges() | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            $Object.keyExists | Should -BeFalse
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
        }
        It "creates the key for a later add after a removal from a key another process deleted succeeded, because that run read the key again (N1: pinned)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.RemoveKeyName("A")
            $Object.ProcessChanges() | Should -BeTrue
            $Object.keyExists | Should -BeFalse
            # The successful run read the key again (it doesn't exist), which counts as getting the key again, so a later add creates it
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("B")
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
            $Object.keyExists | Should -BeTrue
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Warning: Another process deleted *" }).Count | Should -Be 0
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 1 -Exactly
        }
        It "keeps refusing to re-create a key another process deleted when ProcessChanges() is called again on the same object (D9)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            # The object still records that the key existed when it was read, so the second call refuses too
            $Object.ProcessChanges() | Should -BeFalse
            $Object.keyExists | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Warning: Another process deleted * after it was read; no names were added.*" }).Count | Should -Be 2
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "doesn't re-create a key another process deleted when a name is added after an update to it was skipped (D9)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $null = $Object.UpdateKeyName("A", "b")
            $Object.ProcessChanges() | Should -BeFalse
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process deleted .* after it was read; no names were added\.'
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "doesn't re-create a key it created itself when another process deletes it after a partly failed run" {
            $script:OZOTestFailName = "B"
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                If ($PesterBoundParameters.Name -eq $script:OZOTestFailName) { throw "Injected add failure 7a3d" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("A", "a")
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            # The key it created is now the state it read
            $Object.keyExists | Should -BeTrue
            Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Key.Drive -Recurse
            $script:OZOTestFailName = $null
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process deleted .* after it was read; no names were added\.'
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 1 -Exactly
        }
        It "writes into a key another process created after -WhatIf declined creating it" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("A", "a")
            $Result = Invoke-OZOInModule -ScriptBlock { Param ($O) $WhatIfPreference = $true; $O.ProcessChanges() } -ArgumentList $Object 6> $null
            $Result | Should -BeTrue
            $Object.keyExists | Should -BeFalse
            $null = Microsoft.PowerShell.Management\New-Item -Path $Key.Drive
            Add-OZOTestValue -Path $Key.Drive -Name "Theirs" -Value "t" -Kind String
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            Get-OZOTestRaw -Path $Key.Drive -Name "Theirs" | Should -BeExactly "t"
            # The key opened, so it wasn't created again
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 1 -Exactly
        }
    }

    Context "PendingChangesOnly: names and one handle (L1, L3)" {
        It "<Case> a value literally named (default), never the unnamed default value (L1)" -ForEach @(
            @{ Case = "adds"; Existing = $false; Change = { Param ($O) $null = $O.AddKeyName("(default)", "new") }; Expected = "new" }
            @{ Case = "updates"; Existing = $true; Change = { Param ($O) $null = $O.UpdateKeyName("(default)", "new") }; Expected = "new" }
            @{ Case = "removes"; Existing = $true; Change = { Param ($O) $null = $O.RemoveKeyName("(default)") }; Expected = $null }
        ) {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            If ($Existing -eq $true) {
                $SubKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($Key.Long.Substring("HKEY_CURRENT_USER\".Length), $true)
                Try { $SubKey.SetValue("(default)", "literal") } Finally { $SubKey.Dispose() }
            }
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            & $Change $Object
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
            Get-OZOTestRaw -Path $Key.Drive -Name "(default)" | Should -Be $Expected
        }
        It "writes adds, updates and removals through one handle, without the provider cmdlets, and closes it (L3)" {
            $script:OZOTestHandles = [System.Collections.Generic.List[Object]]::new()
            $script:Order = [System.Collections.Generic.List[String]]::new()
            Mock -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; $H = & $script:OZOTestRealWrappers["Open-OZORegistryKeyHandle"] @PesterBoundParameters; $script:OZOTestHandles.Add($H); $H }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { $script:Order.Add($PesterBoundParameters.Name); Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters }
            Mock -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -MockWith { $script:Order.Add($PesterBoundParameters.Name); Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["Remove-OZORegistryKeyHandleValue"] @PesterBoundParameters }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("X")
            $null = $Object.UpdateKeyName("U", "changed")
            $null = $Object.AddKeyName("Y", "y")
            $Object.ProcessChanges() | Should -BeTrue
            @($script:Order) | Should -Be @("Y", "U", "X")
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("U", "Y")
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 1 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName New-ItemProperty -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Set-ItemProperty -Times 0 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-ItemProperty -Times 0 -Exactly
            $script:OZOTestHandles.Count | Should -Be 1
            { $script:OZOTestHandles[0].GetValueNames() } | Should -Throw
        }
        It "closes the handle when a write fails, and removes nothing (L2)" {
            $script:OZOTestHandles = [System.Collections.Generic.List[Object]]::new()
            Mock -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; $H = & $script:OZOTestRealWrappers["Open-OZORegistryKeyHandle"] @PesterBoundParameters; $script:OZOTestHandles.Add($H); $H }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { throw "Injected write failure 5d1e" }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("X")
            $null = $Object.AddKeyName("Y", "y")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: Failed to add Y to *Injected write failure 5d1e*" }).Count | Should -Be 1
            { $script:OZOTestHandles[0].GetValueNames() } | Should -Throw
        }
        It "keeps the failed changes pending after a partial failure, and a second ProcessChanges applies them" {
            $script:OZOTestSetCalls = 0
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                $script:OZOTestSetCalls++
                If ($script:OZOTestSetCalls -eq 1) { throw "Injected first-call failure" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("U", "changed")
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "u"
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "changed"
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("U")
            $script:OZOTestSetCalls | Should -Be 2
        }
        It "removes only the named value when the name contains wildcard characters, in a key whose path contains them" {
            $Key = New-OZOTestKey
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App[1]")
            $null = Microsoft.PowerShell.Management\New-Item -Path ($Key.Drive + "\App1")
            Add-OZOTestValue -Path ($Key.Drive + "\App1") -Name "a*" -Value "keep" -Kind String
            Add-OZOTestValue -Path ($Key.Drive + "\App[1]") -Name "a*" -Value "star" -Kind String
            Add-OZOTestValue -Path ($Key.Drive + "\App[1]") -Name "abc" -Value "keep" -Kind String
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\App[1]") -PendingChangesOnly
            $null = $Object.RemoveKeyName("a*")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path ($Key.Drive + "\App[1]")) | Should -Be @("abc")
            Get-OZOTestRaw -Path ($Key.Drive + "\App1") -Name "a*" | Should -BeExactly "keep"
        }
        It "checks a later update against what a partly failed run wrote (T1, R1)" {
            $script:OZOTestFailName = "B"
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                If ($PesterBoundParameters.Name -eq $script:OZOTestFailName) { throw "Injected add failure 61c2" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("A", "b")
            $null = $Object.AddKeyName("B", "b")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "b"
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("A")
            $script:OZOTestFailName = $null
            $Object.UpdateKeyName("A", "c") | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "c"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
        }
        It "checks a later add against what a partly failed run removed (T2, R2, C7)" {
            $script:OZOTestFailName = "Y"
            Mock -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -MockWith {
                If ($PesterBoundParameters.Name -eq $script:OZOTestFailName) { throw "Injected remove failure 83ad" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Remove-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "Y" -Value "y" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("X")
            $null = $Object.RemoveKeyName("Y")
            $Object.ProcessChanges() | Should -BeFalse
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("Y")
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: Failed to remove Y from *Injected remove failure 83ad*" }).Count | Should -Be 1
            $script:OZOTestFailName = $null
            $Object.AddKeyName("X", "x2") | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("X")
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x2"
        }
        It "returns False and logs the reason once when a removal fails (C7)" {
            Mock -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -MockWith { throw "Injected remove failure 2e90" }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "x"
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: *" }).Count | Should -Be 1
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: Failed to remove X from *Injected remove failure 2e90*" }).Count | Should -Be 1
        }
        It "returns False and logs the reason once when an update fails (C9)" {
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { throw "Injected update failure 4b7e" }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "U" -Value "u" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("U", "v")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "U" | Should -BeExactly "u"
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: *" }).Count | Should -Be 1
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: Unable to update U in *Injected update failure 4b7e*" }).Count | Should -Be 1
        }
        It "refuses a staged change to the empty name, the (default) value, without calling the writer (C6)" {
            $Key = New-OZOTestKey
            Microsoft.PowerShell.Management\Set-Item -LiteralPath $Key.Drive -Value "dv"
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("", "x")
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "" | Should -BeExactly "dv"
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Error: Skipped a change to the \(default\) value'
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 0 -Exactly
        }
        It "lets the default path remove a value that a partly failed opt-in run added (cross-mode readNames: pinned)" {
            $script:OZOTestFailName = "Y"
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                If ($PesterBoundParameters.Name -eq $script:OZOTestFailName) { throw "Injected add failure 9a41" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "K" -Value "k" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("X", "x")
            $null = $Object.AddKeyName("Y", "y")
            $Object.ProcessChanges() | Should -BeFalse
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("K", "X")
            $Object.SetPendingChangesOnly($false)
            $null = $Object.RemoveKeyName("X")
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("K", "Y")
        }
        It "lets the default path keep a value that a partly failed opt-in run removed and another process added back (cross-mode readNames: pinned)" {
            $script:OZOTestFailName = "Y"
            Mock -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -MockWith {
                If ($PesterBoundParameters.Name -eq $script:OZOTestFailName) { throw "Injected remove failure 0c55" }
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                & $script:OZOTestRealWrappers["Remove-OZORegistryKeyHandleValue"] @PesterBoundParameters
            }
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "K" -Value "k" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "Y" -Value "y" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("X")
            $null = $Object.RemoveKeyName("Y")
            $Object.ProcessChanges() | Should -BeFalse
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "theirs" -Kind String
            $Object.SetPendingChangesOnly($false)
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("K", "X")
            Get-OZOTestRaw -Path $Key.Drive -Name "X" | Should -BeExactly "theirs"
        }
        It "writes a change of letter case only, in the value, and through a name given in another case (P6: pinned)" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "abc" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "Name" -Value "n" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $Object.UpdateKeyName("A", "ABC") | Should -BeTrue
            $Object.UpdateKeyName("NAME", "N2") | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "ABC"
            Get-OZOTestRaw -Path $Key.Drive -Name "Name" | Should -BeExactly "N2"
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "Name")
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 2 -Exactly
        }
    }

    Context "PendingChangesOnly: writing each kind and creating keys" {
        It "adds a <Type> value as <Kind> and updates it, keeping its kind" -ForEach @(
            @{ Type = "String"; Value = "text"; New = "other"; Kind = "String" }
            @{ Type = "ExpandString"; Value = "%TEMP%\x"; New = "%TEMP%\y"; Kind = "ExpandString" }
            @{ Type = "Binary"; Value = ([Byte[]](9, 8)); New = ([Byte[]](7)); Kind = "Binary" }
            @{ Type = "Dword"; Value = ([Int32]7); New = ([Int32]-1); Kind = "DWord" }
            @{ Type = "MultString"; Value = ([String[]]@("p", "q")); New = ([String[]]@("r")); Kind = "MultiString" }
            @{ Type = "Qword"; Value = ([Int64]7); New = ([Int64]8); Kind = "QWord" }
        ) {
            $Key = New-OZOTestKey
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("V", $Value)
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly $Kind
            @(Get-OZOTestRaw -Path $Key.Drive -Name "V") | Should -Be @($Value)
            $Object.UpdateKeyName("V", $New) | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "V" | Should -BeExactly $Kind
            @(Get-OZOTestRaw -Path $Key.Drive -Name "V") | Should -Be @($New)
        }
        It "creates a key whose parent exists, and reports it as existing afterwards" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "x"
            $Object.keyExists | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "x"
        }
        It "fails as New-Item does when the parent key doesn't exist, and doesn't create it" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key ($Key.Long + "\Child") -PendingChangesOnly
            $null = $Object.AddKeyName("A", "x")
            $Object.ProcessChanges() | Should -BeFalse
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Error: Failed to create registry key .*\. The registry key at the specified path does not exist\.'
        }
        It "refuses to change a value's kind when a name is removed and added back as another kind" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "E" -Value "%TEMP%\a" -Kind ExpandString
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.RemoveKeyName("E")
            $null = $Object.AddKeyName("E", "plain")
            $Object.ProcessChanges() | Should -BeFalse
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Type mismatch when attempting to update E'
            Get-OZOTestKind -Path $Key.Drive -Name "E" | Should -BeExactly "ExpandString"
        }
        It "never writes an Unknown-kind value, and removes it when asked" {
            $Key = New-OZOTestKey
            Add-OZOTestRawValue -TestKey $Key -Name "Odd" -KindNumber 6 -Data ([Byte[]](1, 2, 3, 4))
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("C", "c")
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestKind -Path $Key.Drive -Name "Odd" | Should -BeExactly "Unknown"
            $Object.RemoveKeyName("Odd") | Should -BeTrue
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("C")
        }
        It "writes nothing and returns False when the session isn't elevated outside HKCU, or the path isn't valid" {
            $Object = Get-OZORegistryKey -Key ("HKLM:\SOFTWARE\OZORegistryTestNeverCreated" + [Guid]::NewGuid().ToString("N")) -PendingChangesOnly
            $null = $Object.AddKeyName("A", "x")
            $script:OZOTestIsAdministrator = $false
            $Object.ProcessChanges() | Should -BeFalse
            $script:OZOTestIsAdministrator = $true
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'requires Administrator privileges'
            $Invalid = Get-OZORegistryKey -Key "NoBackslash" -PendingChangesOnly
            $null = $Invalid.AddKeyName("A", "x")
            $Invalid.ProcessChanges() | Should -BeFalse
            Should -Invoke -ModuleName OZORegistry -CommandName Open-OZORegistryKeyHandle -Times 0 -Exactly
        }
        It "never writes a value to the log, on any path" {
            $Sentinel = ("Sentinel" + [Guid]::NewGuid().ToString("N"))
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "D" -Value 1 -Kind DWord
            # Conflict
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value $Sentinel
            $null = $Object.UpdateKeyName("A", ($Sentinel + "2"))
            $Object.ProcessChanges() | Should -BeFalse
            # Success
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly -Display
            $null = $Object.UpdateKeyName("A", ($Sentinel + "3"))
            $Object.ProcessChanges() | Should -BeTrue
            # Failed write, with the real wrapper failing on a closed handle
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                $Splat = @{}
                ForEach ($Parameter in $PesterBoundParameters.Keys) { $Splat[$Parameter] = $PesterBoundParameters[$Parameter] }
                $Splat["KeyHandle"].Dispose()
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @Splat
            }
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("S", $Sentinel)
            $Object.ProcessChanges() | Should -BeFalse
            $script:OZOTestLogMessages.Count | Should -BeGreaterThan 5
            @($script:OZOTestLogMessages | Where-Object { $_.Contains($Sentinel) }) | Should -BeNullOrEmpty
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error: Failed to add S to *" }).Count | Should -Be 1
        }
    }

    Context "PendingChangesOnly: -WhatIf (D10)" {
        It "returns True, writes nothing and keeps the staged changes, so a later real run writes them, under -WhatIf set in <Where>" -ForEach @(
            @{ Where = "the module's caller"; Run = { Param ($O) $WhatIfPreference = $true; $O.ProcessChanges() } }
            @{ Where = "the module's script scope"; Run = { Param ($O) $script:WhatIfPreference = $true; Try { $O.ProcessChanges() } Finally { $script:WhatIfPreference = $false; Remove-Variable -Name WhatIfPreference -Scope Script } } }
        ) {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            Add-OZOTestValue -Path $Key.Drive -Name "X" -Value "x" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("A", "changed")
            $null = $Object.RemoveKeyName("X")
            $null = $Object.AddKeyName("B", "b")
            $Result = Invoke-OZOInModule -ScriptBlock $Run -ArgumentList $Object 6> $null
            $Result | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "X")
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            # The object still holds the staged changes
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "changed"
            $Object.ReturnKeyNameValue("B") | Should -BeExactly "b"
            $Object.ReturnKeyNameValue("X") | Should -BeExactly "Name not found in Key"
            # The real wrappers were reached, and their own ShouldProcess declined
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 2 -Exactly
            Should -Invoke -ModuleName OZORegistry -CommandName Remove-OZORegistryKeyHandleValue -Times 1 -Exactly
            # A real run on the same object writes them
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "B")
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "changed"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "changed"
        }
        It "doesn't create a new key under -WhatIf, returns True, and a later real run creates it" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.AddKeyName("A", "a")
            $Result = Invoke-OZOInModule -ScriptBlock { Param ($O) $WhatIfPreference = $true; $O.ProcessChanges() } -ArgumentList $Object 6> $null
            $Result | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            $Object.keyExists | Should -BeFalse
            Should -Invoke -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -Times 1 -Exactly
            # The value's wrapper was still reached, so -WhatIf reports the value it would write
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 1 -Exactly
            # A real run on the same object creates the key and writes the value
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            $Object.keyExists | Should -BeTrue
            $Object.ReturnKeyNameValue("A") | Should -BeExactly "a"
        }
        It "keeps a staged change under -WhatIf that the conflict check would refuse, and still refuses it in the real run" {
            $Key = New-OZOTestKey
            Add-OZOTestValue -Path $Key.Drive -Name "A" -Value "a" -Kind String
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            $null = $Object.UpdateKeyName("A", "mine")
            $Result = Invoke-OZOInModule -ScriptBlock { Param ($O) $WhatIfPreference = $true; $O.ProcessChanges() } -ArgumentList $Object 6> $null
            $Result | Should -BeTrue
            Microsoft.PowerShell.Management\Set-ItemProperty -LiteralPath $Key.Drive -Name "A" -Value "theirs"
            $Object.ProcessChanges() | Should -BeFalse
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "theirs"
            ($script:OZOTestLogMessages -join "`n") | Should -Match 'Warning: Another process changed A in '
        }
        It "reports the value it would write under -WhatIf when the key wasn't created (no handle), and returns False" {
            # Run a copy of the real wrapper, taken from the module file's AST, in a child process of the same edition: its host writes the "What if:" line to the redirected output, which a runspace with no host drops; the handle is null, so nothing touches the registry
            $Key = New-OZOTestKey -DoNotCreate
            $OZOTestTokens = $null
            $OZOTestErrors = $null
            $ModuleAst = [System.Management.Automation.Language.Parser]::ParseFile($OZOTestPsm1Path, [ref]$OZOTestTokens, [ref]$OZOTestErrors)
            $Definition = @($ModuleAst.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $Node.Name -eq "Set-OZORegistryKeyHandleValue" }, $true))
            $Definition.Count | Should -Be 1
            $ChildScript = ($Definition[0].Extent.Text + "`n" + '$OZOTestResult = Set-OZORegistryKeyHandleValue -KeyHandle $null -KeyPath ''Registry::' + $Key.Long.Replace("'", "''") + ''' -Name A -Value a -Kind String -WhatIf' + "`n" + '"OZOTestResult=" + $OZOTestResult.GetType().Name + ":" + $OZOTestResult')
            $Output = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -EncodedCommand ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($ChildScript))) 2>&1 | ForEach-Object { $_.ToString() })
            $LASTEXITCODE | Should -Be 0
            $Output | Should -Contain ('What if: Performing the operation "Set Property" on target "Item: ' + $Key.Long + ' Property: A".')
            $Output | Should -Contain "OZOTestResult=Boolean:False"
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
        }
    }

    Context "PendingChangesOnly: -Confirm answers (D10)" {
        # A real prompt can't run in a test, so each wrapper's mock gives the answer: Yes runs the real wrapper with -Confirm:$false (its ShouldProcess then returns True), No returns what the real wrapper returns when its ShouldProcess returns False
        It "writes nothing, never touches a missing key, returns True and keeps the staged changes after No to creating the key then Yes to its values; a later run writes them" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            # Forget the constructor's log (it logs an Error for a key that doesn't exist yet, held for 1.3.0)
            $script:OZOTestLogMessages.Clear()
            $null = $Object.AddKeyName("A", "a")
            $null = $Object.AddKeyName("B", 2)
            Mock -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; return $null }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters -Confirm:$false }
            $Object.ProcessChanges() | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error:*" -or $_ -like "Warning:*" }) | Should -BeNullOrEmpty
            $Object.keyExists | Should -BeFalse
            # Both changes are still staged (ReturnKeyNameValue reports "Key not found" for a key that doesn't exist, so look at Names)
            ($Object.Names | Where-Object { $_.Name -eq "A" }).Value | Should -BeExactly "a"
            ($Object.Names | Where-Object { $_.Name -eq "B" }).Value | Should -Be 2
            @($Object.pendingNames | Sort-Object) | Should -Be @("A", "B")
            # A later run, answered Yes throughout, creates the key and writes both
            Mock -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["New-OZORegistryKeyHandle"] @PesterBoundParameters -Confirm:$false }
            $Object.ProcessChanges() | Should -BeTrue
            Get-OZOTestRaw -Path $Key.Drive -Name "A" | Should -BeExactly "a"
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -Be 2
            Get-OZOTestKind -Path $Key.Drive -Name "B" | Should -BeExactly "DWord"
            $Object.keyExists | Should -BeTrue
        }
        It "writes nothing, returns True and keeps the staged change after No to creating the key then No to its value" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            # Forget the constructor's log (it logs an Error for a key that doesn't exist yet, held for 1.3.0)
            $script:OZOTestLogMessages.Clear()
            $null = $Object.AddKeyName("A", "a")
            Mock -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; return $null }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; return $false }
            $Object.ProcessChanges() | Should -BeTrue
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error:*" -or $_ -like "Warning:*" }) | Should -BeNullOrEmpty
            ($Object.Names | Where-Object { $_.Name -eq "A" }).Value | Should -BeExactly "a"
            @($Object.pendingNames) | Should -Be @("A")
        }
        It "writes the values answered Yes, keeps the one answered No staged and returns True after Yes to creating the key; a later run writes it" {
            $Key = New-OZOTestKey -DoNotCreate
            $Object = Get-OZORegistryKey -Key $Key.Long -PendingChangesOnly
            # Forget the constructor's log (it logs an Error for a key that doesn't exist yet, held for 1.3.0)
            $script:OZOTestLogMessages.Clear()
            $null = $Object.AddKeyName("A", "a")
            $null = $Object.AddKeyName("B", "b")
            Mock -ModuleName OZORegistry -CommandName New-OZORegistryKeyHandle -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["New-OZORegistryKeyHandle"] @PesterBoundParameters -Confirm:$false }
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith {
                Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters
                If ($PesterBoundParameters["Name"] -eq "B") { return $false }
                & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters -Confirm:$false
            }
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive) | Should -Be @("A")
            @($script:OZOTestLogMessages | Where-Object { $_ -like "Error:*" -or $_ -like "Warning:*" }) | Should -BeNullOrEmpty
            $Object.keyExists | Should -BeTrue
            ($Object.Names | Where-Object { $_.Name -eq "B" }).Value | Should -BeExactly "b"
            @($Object.pendingNames) | Should -Be @("B")
            # A later run, answered Yes throughout, writes the declined value and doesn't rewrite the other
            Mock -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -MockWith { Assert-OZOTestRegistryHandleTarget -BoundParameters $PesterBoundParameters; & $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"] @PesterBoundParameters -Confirm:$false }
            $Object.ProcessChanges() | Should -BeTrue
            @(Get-OZOTestValueName -Path $Key.Drive | Sort-Object) | Should -Be @("A", "B")
            Get-OZOTestRaw -Path $Key.Drive -Name "B" | Should -BeExactly "b"
            Should -Invoke -ModuleName OZORegistry -CommandName Set-OZORegistryKeyHandleValue -Times 3 -Exactly
        }
        It "never asks about a value, and writes nothing, when the key wasn't created (no handle), under <Switch>" -ForEach @(
            @{ Switch = "-Confirm"; Splat = @{ Confirm = $true } }
            @{ Switch = "-WhatIf"; Splat = @{ WhatIf = $true } }
        ) {
            # Run a copy of the real wrapper in a runspace with no host, where any prompt throws ("the host program ... does not support user interaction"), so a prompt can't hang the run; copy the function rather than import the module, because Windows PowerShell 5.1 binds class methods to the latest import, which would hide the mocks from later tests
            $Key = New-OZOTestKey -DoNotCreate
            $Runspace = [PowerShell]::Create()
            Try {
                $null = $Runspace.AddScript(('Param ($KeyPath, $Splat)' + "`n" + 'Function Set-OZORegistryKeyHandleValue {' + "`n" + $script:OZOTestRealWrappers["Set-OZORegistryKeyHandleValue"].Definition + "`n" + '}' + "`n" + 'Set-OZORegistryKeyHandleValue -KeyHandle $null -KeyPath $KeyPath -Name "A" -Value "a" -Kind String @Splat'))
                $null = $Runspace.AddArgument(("Registry::" + $Key.Long)).AddArgument($Splat)
                $Result = @($Runspace.Invoke())
                @($Runspace.Streams.Error | ForEach-Object { $_.ToString() }) | Should -BeNullOrEmpty
                $Result.Count | Should -Be 1
                $Result[0] | Should -BeFalse
            } Finally {
                $Runspace.Dispose()
            }
            Test-Path -LiteralPath $Key.Drive | Should -BeFalse
        }
    }
}
