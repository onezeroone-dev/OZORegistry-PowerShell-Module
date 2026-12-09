BeforeAll {
    # Load the module under test
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\Import-OZORegistryUnderTest.ps1")
}

Describe "Convert-OZORegistryPath" {
    It "converts <In> to <Out>" -ForEach @(
        @{ In = "HKCR:\.txt"; Out = "HKEY_CLASSES_ROOT\.txt" }
        @{ In = "HKCU:\Software\One Zero One"; Out = "HKEY_CURRENT_USER\Software\One Zero One" }
        @{ In = "HKLM:\SOFTWARE\One Zero One"; Out = "HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One" }
        @{ In = "HKU:\.DEFAULT\Software"; Out = "HKEY_USERS\.DEFAULT\Software" }
        @{ In = "HKCC:\System"; Out = "HKEY_CURRENT_CONFIG\System" }
        @{ In = "HKEY_CLASSES_ROOT\.txt"; Out = "HKCR:\.txt" }
        @{ In = "HKEY_CURRENT_USER\Software\One Zero One"; Out = "HKCU:\Software\One Zero One" }
        @{ In = "HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One"; Out = "HKLM:\SOFTWARE\One Zero One" }
        @{ In = "HKEY_USERS\.DEFAULT\Software"; Out = "HKU:\.DEFAULT\Software" }
        @{ In = "HKEY_CURRENT_CONFIG\System"; Out = "HKCC:\System" }
    ) {
        Convert-OZORegistryPath -RegistryPath $In | Should -BeExactly $Out
    }
    It "returns an invalid path unmodified" {
        Convert-OZORegistryPath -RegistryPath "C:\Windows" | Should -BeExactly "C:\Windows"
        Convert-OZORegistryPath -RegistryPath "HKLM:" | Should -BeExactly "HKLM:"
    }
    It "converts a lowercase hive name, which validation already accepts (B7)" {
        Convert-OZORegistryPath -RegistryPath "hkcu:\Software\X" | Should -BeExactly "HKEY_CURRENT_USER\Software\X"
        Convert-OZORegistryPath -RegistryPath "hkey_local_machine\SOFTWARE\X" | Should -BeExactly "HKLM:\SOFTWARE\X"
    }
    It "changes only the hive at the start of the path (B7)" {
        Convert-OZORegistryPath -RegistryPath "HKCU:\Software\HKCU:\X" | Should -BeExactly "HKEY_CURRENT_USER\Software\HKCU:\X"
    }
    It "takes paths from the pipeline, as its help says, and converts each one (B8)" {
        $Results = @("HKLM:\SOFTWARE\A", "HKEY_CURRENT_USER\Software\B" | Convert-OZORegistryPath)
        $Results.Count | Should -Be 2
        $Results[0] | Should -BeExactly "HKEY_LOCAL_MACHINE\SOFTWARE\A"
        $Results[1] | Should -BeExactly "HKCU:\Software\B"
    }
    It "returns a String" {
        (Convert-OZORegistryPath -RegistryPath "HKLM:\SOFTWARE").GetType() | Should -Be ([String])
    }
}
