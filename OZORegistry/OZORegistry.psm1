# Copyright (C) 2025-2026 Andy Lievertz
# This module is free software, released under the GNU General Public License,
# version 2 only (GPL-2.0-only). It comes with no warranty, to the extent permitted
# by law; see sections 11 and 12 of the licence:
# https://www.gnu.org/licenses/old-licenses/gpl-2.0.html
# SPDX-License-Identifier: GPL-2.0-only

# Use strict mode for the whole module
Set-StrictMode -Version Latest

# CLASSES

# OZORegistryKey class
Class OZORegistryKey {
    # PROPERTIES: Booleans
    [Boolean] $Display      = $false
    [Boolean] $keyExists    = $true
    [Boolean] $keyPathValid = $true
    [Boolean] $namesRead    = $true
    # PROPERTIES: Strings
    [String]  $keyPath      = $null
    # PROPERTIES: Hidden PSCustomObjects
    Hidden [PSCustomObject] $Key    = $null
    Hidden [PSCustomObject] $Logger = $null
    # PROPERTIES: Hidden PSCustomObject Lists
    Hidden [System.Collections.Generic.List[PSCustomObject]] $Names = @()
    # PROPERTIES: Hidden String Lists (the named values in the key when it was last read; ProcessChanges removes only these)
    Hidden [System.Collections.Generic.List[String]] $readNames = @()
    # METHODS: Constructor method
    OZORegistryKey([String]$KeyPath,[Boolean]$Display) {
        # Set properties
        $this.Display = $Display
        # Create a logger object
        $this.Logger = (New-OZOLogger)
        # Determine if Display is false; if so, turn off the logger's console output
        If ($this.Display -eq $false) { $this.Logger.SetConsoleOutput("off") }
        # Determine if the key path is valid; ValidateKeyPath also sets keyPath
        If ($this.ValidateKeyPath($KeyPath) -eq $true) {
            # Key path is valid; log
            $this.Logger.Write(("Using key path " + $this.keyPath + "."),"Information")
            # Determine if the key can be read; ReadKey also sets Key
            If ($this.ReadKey() -eq $true) {
                # Key was read; determine if all its names can be read, which also populates Names
                If ($this.ReadKeyNames() -eq $true) {
                    # All names were read; log
                    $this.Logger.Write(($this.keyPath + " exists and all names read."),"Information")
                    # Display the key for user-interactive sessions
                    $this.DisplayKey()
                } Else {
                    # Key has no names or some names could not be read; log and set namesRead
                    $this.Logger.Write(($this.keyPath + " contains no names or some names could not be read."),"Warning")
                    $this.namesRead = $false
                }
            } Else {
                # Key could not be read (usually because it does not exist yet); log and set properties
                $this.Logger.Write(("Key `"" + $KeyPath + "`" could not be read."),"Error")
                $this.keyExists = $false
                $this.namesRead = $false
            }
        } Else {
            # Key path is not valid; log and set properties
            $this.Logger.Write(("Key `"" + $KeyPath + "`" is not a valid path."),"Error")
            $this.keyExists = $false
            $this.keyPathValid  = $false
            $this.namesRead = $false
        }
    }
    # METHODS: ValidateKeyPath method
    Hidden [Boolean] ValidateKeyPath([String]$KeyPath) {
        # Control variable
        [Boolean] $Return = $true
        # Local variables
        [Array]  $validShortStrings = @("HKCR:","HKCU:","HKLM:","HKU:","HKCC:")
        [Array]  $validLongStrings  = @("HKEY_CLASSES_ROOT","HKEY_CURRENT_USER","HKEY_LOCAL_MACHINE","HKEY_USERS","HKEY_CURRENT_CONFIG")
        [String] $keyPathStart      = $null
        # Determine if KeyPath contains a \ character
        If ($KeyPath -Like "*\*") {
            # KeyPath contains a \ character; store the part before the first \ as keyPathStart
            $keyPathStart = ($KeyPath -Split "\\" )[0]
            # Determine if keyPathStart is a short or long hive name
            If (($validShortStrings + $validLongStrings) -Contains $keyPathStart) {
                # keyPathStart is a hive name; determine if it is a short hive name
                If ($validShortStrings -Contains $keyPathStart) {
                    # Hive name is short; convert the path to the long format and set keyPath
                    $this.keyPath = ("Registry::" + (Convert-OZORegistryPath -RegistryPath $KeyPath))
                } Else {
                    # Hive name is long; set keyPath
                    $this.keyPath = ("Registry::" + $KeyPath)
                }
            } Else {
                # keyPathStart is not a hive name; set return
                $Return = $false
            }
        } Else {
            # KeyPath does not contain a \ character; set return
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: ReadKey method
    Hidden [Boolean] ReadKey() {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the key path is valid and set
        If ($this.keyPathValid -eq $true -And [String]::IsNullOrEmpty($this.keyPath) -eq $false) {
            # Key path is valid and set; try to get the key (LiteralPath, so [ and ] in key names are not wildcards)
            Try {
                $this.Key = (Get-Item -LiteralPath $this.keyPath -ErrorAction Stop)
                # Determine if nothing was returned (Windows PowerShell 5.1 returns nothing, without an error, for a missing key whose name contains [ or ])
                If ($null -eq $this.Key) {
                    # No key; set return
                    $Return = $false
                }
            } Catch {
                # Failure; set return
                $Return = $false
            }
        } Else {
            # Key path is not valid or not set; set return
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: ReadValueNames method
    Hidden [String[]] ReadValueNames() {
        # Local variables
        [System.Collections.Generic.List[String]] $valueNames = @()
        # Determine if the key has been read
        If ($null -ne $this.Key) {
            # Key has been read; iterate over its value names
            ForEach ($valueName in $this.Key.GetValueNames()) {
                # Determine if the value name is not empty; the empty name is the (default) value, which this module never reads, writes or removes
                If ($valueName -ne "") {
                    # Value name is not empty; add it
                    $valueNames.Add($valueName)
                }
            }
        }
        # Return
        return $valueNames.ToArray()
    }
    # METHODS: ReadKeyNames method
    Hidden [Boolean] ReadKeyNames() {
        # Control variable
        [Boolean] $Return = $true
        # Local variables
        [String[]] $valueNames = $this.ReadValueNames()
        [String]   $valueKind  = $null
        [Object]   $rawValue   = $null
        # Remember the named values the key has now, so ProcessChanges removes only values that existed when the key was read
        $this.readNames.Clear()
        ForEach ($valueName in $valueNames) { $this.readNames.Add($valueName) }
        # Determine if the key has no named values
        If ($valueNames.Count -eq 0) {
            # Key has no named values (there may be a (default) value); set return
            $Return = $false
        } Else {
            # Key has one or more named values; iterate over the names
            ForEach ($valueName in $valueNames) {
                # Get the value and its kind from the registry
                $rawValue  = $this.Key.GetValue($valueName,$null,"DoNotExpandEnvironmentNames")
                $valueKind = $this.Key.GetValueKind($valueName).ToString()
                # Determine if .NET returned no data (kinds such as REG_LINK and REG_RESOURCE_LIST, which it can't read)
                If ($null -eq $rawValue) {
                    # No data; represent the name with type Unknown and no value, so the key stays readable; ProcessChanges never writes it, and removes it only if the caller removes the name
                    $keyName = [OZORegistryKeyName]::new($valueName,[Byte[]]$null)
                    $keyName.Type = "Unknown"
                } Else {
                    # Data returned; create a name object, whose constructor overload sets the type from the value's .NET type
                    $keyName = [OZORegistryKeyName]::new($valueName,$rawValue)
                }
                # Determine if the value kind is one of the two string kinds, which have the same .NET type
                If ($valueKind -eq "String" -Or $valueKind -eq "ExpandString") {
                    # Value kind is a string kind; use the kind in the registry, not a guess from the presence of a % character
                    $keyName.Type = $valueKind
                }
                # Add the name to Names
                $this.Names.Add($keyName)
            }
            # Determine if the number of registry values does not match the number of objects in Names
            If ($valueNames.Count -ne $this.Names.Count) {
                # Counts do not match (some name could not be represented with an OZORegistryKeyName object); clear Names and set return
                $this.Names.Clear()
                $Return = $false
            }
        }
        # Return
        return $Return
    }
    # METHODS: HasName method
    Hidden [Boolean] HasName([String]$Name) {
        # Return true if Names contains Name (registry names are not case-sensitive)
        return (@($this.Names | Where-Object { $_.Name -eq $Name }).Count -gt 0)
    }
    # METHODS: ConvertToValueKind method
    Hidden static [String] ConvertToValueKind([String]$Type) {
        # Determine if Type is this module's MultString spelling
        If ($Type -eq "MultString") {
            # Type is MultString; return the RegistryValueKind name that Windows accepts
            return "MultiString"
        }
        # Return the type unchanged
        return $Type
    }
    # METHODS: ValuesEqual method
    Hidden static [Boolean] ValuesEqual([Object]$Left,[Object]$Right) {
        # Local variables
        [Object[]] $leftItems  = $null
        [Object[]] $rightItems = $null
        # Determine if either value is null
        If ($null -eq $Left -Or $null -eq $Right) {
            # A value is null; return true only if both are null
            return ($null -eq $Left -And $null -eq $Right)
        }
        # Determine if either value is an array (Binary and MultString values)
        If ($Left -is [Array] -Or $Right -is [Array]) {
            # A value is an array; wrap both as arrays
            $leftItems  = @($Left)
            $rightItems = @($Right)
            # Determine if the counts differ; if so, return false
            If ($leftItems.Count -ne $rightItems.Count) { return $false }
            # Iterate over the elements
            For ([Int32] $Index = 0; $Index -lt $leftItems.Count; $Index++) {
                # Determine if the elements differ; if so, return false
                If ([OZORegistryKey]::ValuesEqual($leftItems[$Index],$rightItems[$Index]) -eq $false) { return $false }
            }
            # Return
            return $true
        }
        # Determine if either value is a string
        If ($Left -is [String] -Or $Right -is [String]) {
            # A value is a string; return a case-sensitive comparison, so a change of letter case is written
            return [String]::Equals([String]$Left,[String]$Right,[System.StringComparison]::Ordinal)
        }
        # Return a comparison of the numbers
        return ($Left -eq $Right)
    }
    # METHODS: SetDisplay method
    [Void] SetDisplay([Boolean]$DisplayBool) {
        # Determine if DisplayBool is true
        If ($DisplayBool -eq $true) {
            # DisplayBool is true; set Display
            $this.Display = $true
        } Else {
            # DisplayBool is false; set Display
            $this.Display = $false
        }
    }
    # METHODS: DisplayKey method
    [Void] DisplayKey() {
        # Control variable
        [Boolean] $changesPending = $false
        # Local variables
        [String[]] $valueNames = @()
        # Determine if the session is user-interactive and Display is true
        If ((Get-OZOUserInteractive) -eq $true -And $this.Display -eq $true) {
            # Session is user-interactive and Display is true; get the named values in the registry
            $valueNames = $this.ReadValueNames()
            # Determine if the registry and Names have different counts
            If ($valueNames.Count -ne $this.Names.Count) {
                # Counts differ; names have been added or removed
                $changesPending = $true
            }
            # Iterate over the named values in the registry
            ForEach ($Property in $valueNames) {
                # Determine if the name is in Names
                If ($this.HasName($Property) -eq $true) {
                    # Name is in Names; determine if the registry value differs from the value in Names
                    If ([OZORegistryKey]::ValuesEqual($this.Key.GetValue($Property,$null,"DoNotExpandEnvironmentNames"),($this.Names | Where-Object {$_.Name -eq $Property}).Value) -eq $false) {
                        # Values differ; a change is pending
                        $changesPending = $true
                    }
                }
            }
            # Display the names as a table
            $this.Names | Select-Object -Property Name,Type,Value | Format-Table | Out-Host
            # Determine if any changes are pending
            If ($changesPending -eq $true) {
                # Changes are pending; tell the user
                "`r`nThere are pending changes. Use ProcessChanges() to apply these changes to the registry key." | Out-Host
            }
        }
    }
    # METHODS: ReturnKeyNameValue method
    [Object] ReturnKeyNameValue($Name) {
        # Local variables
        [PSCustomObject] $keyName = $null
        # Determine if the key path is valid
        If ($this.keyPathValid -eq $true) {
            # Key path is valid; determine if the key exists
            If ($this.keyExists -eq $true) {
                # Key exists; determine if the names were read
                If ($this.namesRead -eq $true) {
                    # Names were read; determine if Names contains Name
                    If ($this.HasName($Name) -eq $true) {
                        # Names contains Name; get it as keyName
                        $keyName = ($this.Names | Where-Object {$_.Name -eq $Name})
                        # Switch on Type to return the value as the corresponding .NET type
                        Switch ($keyName.Type.ToLower()) {
                            "binary"       { return [Byte[]]   $keyName.Value   }
                            "dword"        { return [Int32]    $keyName.Value   }
                            "expandstring" { return [String]   $keyName.Value   }
                            "multstring"   { return [String[]] $keyName.Value   }
                            "qword"        { return [Int64]    $keyName.Value   }
                            "string"       { return [String]   $keyName.Value   }
                            default        { return [String]   "Unhandled type" }
                        }
                    } Else {
                        # Names does not contain Name; return the status
                        return "Name not found in Key"
                    }
                } Else {
                    # Names were not read; return the status
                    return "Could not read key names"
                }
            } Else {
                # Key does not exist; return the status
                return "Key not found"
            }
        } Else {
            # Key path is not valid; return the status
            return "Key path is not valid"
        }
        # Return
        return "Unsupported"
    }
    # METHODS: ReturnKeyNameType method
    [String] ReturnKeyNameType($Name) {
        # Determine if the key path is valid
        If ($this.keyPathValid -eq $true) {
            # Key path is valid; determine if the key exists
            If ($this.keyExists -eq $true) {
                # Key exists; determine if the names were read
                If ($this.namesRead -eq $true) {
                    # Names were read; determine if Names contains Name
                    If ($this.HasName($Name) -eq $true) {
                        # Names contains Name; return its type
                        return ($this.Names | Where-Object {$_.Name -eq $Name}).Type
                    }
                } Else {
                    # Names were not read; return the status
                    return "Could not read key names"
                }
            } Else {
                # Key does not exist; return the status
                return "Key not found"
            }
        } Else {
            # Key path is not valid; return the status
            return "Key path is not valid"
        }
        # Return (also reached when Names does not contain Name)
        return "Unsupported"
    }
    # METHODS: AddKeyName method
    [Boolean] AddKeyName([String]$Name,$Value) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if Names already contains Name
        If ($this.HasName($Name) -eq $true) {
            # Names already contains Name; log and set return
            $this.Logger.Write(("Key already contains a " + $Name + " name; skipping."),"Warning")
            $Return = $false
        } Else {
            # Names does not contain Name; add it
            $this.Names.Add(([OZORegistryKeyName]::new($Name,$Value)))
        }
        # Display the key for user-interactive sessions
        $this.DisplayKey()
        # Return
        return $Return
    }
    # METHODS: RemoveKeyName method
    [Boolean] RemoveKeyName([String]$Name) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if Names contains Name
        If ($this.HasName($Name) -eq $true) {
            # Names contains Name; remove it
            $this.Names.Remove(($this.Names | Where-Object {$_.Name -eq $Name}))
        } Else {
            # Names does not contain Name; log and set return
            $this.Logger.Write(("Key does not contain a " + $Name + " name; skipping."),"Warning")
            $Return = $false
        }
        # Display the key for user-interactive sessions
        $this.DisplayKey()
        # Return
        return $Return
    }
    # METHODS: UpdateKeyName method
    [Boolean] UpdateKeyName([String]$Name,$Value) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if Names contains Name
        If ($this.HasName($Name) -eq $true) {
            # Names contains Name; determine if its value is of a kind this module can't read (type Unknown, no value)
            If ($null -eq ($this.Names | Where-Object {$_.Name -eq $Name}).Value) {
                # Unknown kind; the module can't write it, so log and set return
                $this.Logger.Write(("The " + $Name + " name has a type this module can't write; name will not be updated."),"Warning")
                $Return = $false
            # ElseIf determine if the new value has the same .NET type as the current value
            } ElseIf (($this.Names | Where-Object {$_.Name -eq $Name}).Value.GetType() -eq $Value.GetType()) {
                # Types match; update the value
                ($this.Names | Where-Object {$_.Name -eq $Name}).Value = $Value
            } Else {
                # Types do not match; log and set return
                $this.Logger.Write("Types do not match; name will not be updated.","Warning")
                $Return = $false
            }
        } Else {
            # Names does not contain Name; add it
            $Return = ($this.AddKeyName([String]$Name,$Value))
        }
        # Display the key for user-interactive sessions
        $this.DisplayKey()
        # Return
        return $Return
    }
    # METHODS: ProcessChanges method
    [Boolean] ProcessChanges() {
        # Control variable
        [Boolean] $Return = $true
        # Local variables
        [String[]] $valueNames = @()
        # Determine if the operator is a local Administrator
        If ((Test-OZOLocalAdministrator) -eq $true) {
            # Operator is a local Administrator; determine if the key path is not valid
            If ($this.keyPathValid -eq $false) {
                # Key path is not valid; log and set return
                $this.Logger.Write("The key path is not valid; no changes were written.","Error")
                $Return = $false
            # ElseIf determine if the key does not exist (LiteralPath throughout, so [ and ] in key and value names are not wildcards)
            } ElseIf ([Boolean](Test-Path -LiteralPath $this.keyPath -ErrorAction SilentlyContinue) -eq $false) {
                # Key does not exist; try to create it
                Try {
                    $null = New-Item -Path $this.keyPath -ErrorAction Stop
                    # Success; iterate over Names
                    ForEach ($Name in $this.Names) {
                        # Determine if the name has a type this module can't write (type Unknown, no value); never create it
                        If ($Name.Type -eq "Unknown") { continue }
                        # Try to create the value
                        Try {
                            $null = New-ItemProperty -LiteralPath $this.keyPath -Name $Name.Name -Value $Name.Value -PropertyType ([OZORegistryKey]::ConvertToValueKind($Name.Type)) -ErrorAction Stop
                            # Success
                        } Catch {
                            # Failure; log the reason (the exception message, never the value) and set return
                            $this.Logger.Write(("Error creating " + $Name.Name + " in " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                            $Return = $false
                        }
                    }
                } Catch {
                    # Failure; log the reason (the exception message, never the value) and set return
                    $this.Logger.Write(("Failed to create registry key " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                    $Return = $false
                }
            } Else {
                # Key exists; get its named values (never the (default) value)
                $valueNames = $this.ReadValueNames()
                # Iterate over Names to add the values that are new
                ForEach ($Name in $this.Names) {
                    # Determine if the registry does not contain the name and the name has a type this module can write (never re-create a type Unknown value)
                    If ($valueNames -NotContains $Name.Name -And $Name.Type -ne "Unknown") {
                        # Registry does not contain the name; try to add it
                        Try {
                            $null = New-ItemProperty -LiteralPath $this.keyPath -Name $Name.Name -Value $Name.Value -PropertyType ([OZORegistryKey]::ConvertToValueKind($Name.Type)) -ErrorAction Stop
                            # Success
                        } Catch {
                            # Failure; log the reason (the exception message, never the value) and set return
                            $this.Logger.Write(("Failed to add " + $Name.Name + " to " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                            $Return = $false
                        }
                    }
                }
                # Iterate over Names to update the values that changed
                ForEach ($Name in $this.Names) {
                    # Determine if the registry contains the name
                    If ($valueNames -Contains $Name.Name) {
                        # Registry contains the name; determine if the value in Names differs from the registry value
                        If ([OZORegistryKey]::ValuesEqual($Name.Value,$this.Key.GetValue($Name.Name,$null,"DoNotExpandEnvironmentNames")) -eq $false) {
                            # Values differ; determine if the types match
                            If ([OZORegistryKey]::ConvertToValueKind($Name.Type) -eq $this.Key.GetValueKind($Name.Name).ToString()) {
                                # Types match; try to update the value
                                Try {
                                    Set-ItemProperty -LiteralPath $this.keyPath -Name $Name.Name -Value $Name.Value -ErrorAction Stop
                                    # Success
                                } Catch {
                                    # Failure; log the reason (the exception message, never the value) and set return
                                    $this.Logger.Write(("Unable to update " + $Name.Name + " in " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                                    $Return = $false
                                }
                            } Else {
                                # Types do not match; log and set return
                                $this.Logger.Write(("Type mismatch when attempting to update " + $Name.Name + " in " + $this.keyPath + "."),"Error")
                                $Return = $false
                            }
                        }
                    }
                }
                # Determine if every add and update succeeded and the names were read; removals come last, and only then, so nothing is removed after a failure or when Names may not list every value
                If ($Return -eq $true -And $this.namesRead -eq $true) {
                    # Adds and updates succeeded and names were read; iterate over the named values the key had when it was read (not values another process added since), to remove those not in Names
                    ForEach ($Property in $this.readNames) {
                        # Determine if Names does not contain the named value and the registry still does
                        If ($this.HasName($Property) -eq $false -And $valueNames -Contains $Property) {
                            # Names does not contain the named value; try to remove it
                            Try {
                                Remove-ItemProperty -LiteralPath $this.keyPath -Name $Property -ErrorAction Stop
                                # Success
                            } Catch {
                                # Failure; log the reason (the exception message, never the value) and set return
                                $this.Logger.Write(("Failed to remove " + $Property + " from " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                                $Return = $false
                            }
                        }
                    }
                }
            }
            # Determine if all changes were written
            If ($Return -eq $true) {
                # All changes were written; reread the key and its names, so the object matches the registry
                $this.keyExists = $this.ReadKey()
                $this.Names.Clear()
                $this.namesRead = ($this.keyExists -And $this.ReadKeyNames())
            } Else {
                # Some changes failed; reread the key but keep Names, so the pending changes are not lost
                $null = $this.ReadKey()
            }
        } Else {
            # Operator is not a local Administrator; log and set return
            $this.Logger.Write("Writing registry keys requires Administrator privileges.","Error")
            $Return = $false
        }
        # Display the key for user-interactive sessions
        $this.DisplayKey()
        # Return
        return $Return
    }
}

# OZORegistryKeyName class
Class OZORegistryKeyName {
    # PROPERTIES: Strings
    [String]  $Name = $null
    [String]  $Type = $null
    # METHODS: Constructor method (Binary)
    OZORegistryKeyName([String]$Name,[Byte[]]$Value) {
        # Set properties
        $this.Name = $Name
        $this.Type = "Binary"
        # Add and set the Value property
        Add-Member -InputObject $this -MemberType NoteProperty -Name "Value" -TypeName "Byte[]" -Value $Value -Force
    }
    # METHODS: Constructor method (Dword)
    OZORegistryKeyName([String]$Name,[Int32]$Value) {
        # Set properties
        $this.Name = $Name
        $this.Type = "Dword"
        # Add and set the Value property
        Add-Member -InputObject $this -MemberType NoteProperty -Name "Value" -TypeName "Int32" -Value $Value -Force
    }
    # METHODS: Constructor method (ExpandString or String)
    OZORegistryKeyName([String]$Name,[String]$Value) {
        # Set properties
        $this.Name = $Name
        # Determine if the value contains a % character
        If ($Value -Like "*%*") {
            # Value contains a % character; set Type to ExpandString
            $this.Type = "ExpandString"
        } Else {
            # Value does not contain a % character; set Type to String
            $this.Type = "String"
        }
        # Add and set the Value property
        Add-Member -InputObject $this -MemberType NoteProperty -Name "Value" -TypeName "String" -Value $Value -Force
    }
    # METHODS: Constructor method (MultString)
    OZORegistryKeyName([String]$Name,[String[]]$Value) {
        # Set properties
        $this.Name = $Name
        $this.Type = "MultString"
        # Add and set the Value property
        Add-Member -InputObject $this -MemberType NoteProperty -Name "Value" -TypeName "String[]" -Value $Value -Force
    }
    # METHODS: Constructor method (Qword)
    OZORegistryKeyName([String]$Name,[Int64]$Value) {
        # Set properties
        $this.Name = $Name
        $this.Type = "Qword"
        # Add and set the Value property
        Add-Member -InputObject $this -MemberType NoteProperty -Name "Value" -TypeName "Int64" -Value $Value -Force
    }
}

# FUNCTIONS

# Convert-OZORegistryPath function
Function Convert-OZORegistryPath {
    <#
        .SYNOPSIS
        Converts a registry path between the short and long hive formats.
        .DESCRIPTION
        The Convert-OZORegistryPath function converts a registry path that starts with a short hive name, such as HKLM:\, to the long format, such as HKEY_LOCAL_MACHINE\, and converts a path in the long format to the short format. It recognizes the HKCR:, HKCU:, HKLM:, HKU: and HKCC: hives in any letter case, and changes only the hive at the start of the path. A path that doesn't start with a recognized hive is returned unchanged. Convert-OZORegistryString is an alias of this function.
        .PARAMETER RegistryPath
        Specifies the registry path to convert. You can pipe one or more paths to this function.
        .EXAMPLE
        Convert-OZORegistryPath -RegistryPath "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion"
        This command converts the long path to HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion.
        .EXAMPLE
        Convert-OZORegistryPath -RegistryPath "HKCU:\Software\Microsoft\Windows\CurrentVersion"
        This command converts the short path to HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion.
        .EXAMPLE
        "HKEY_LOCAL_MACHINE\SOFTWARE\One Zero One", "hkcu:\Software\Example" | Convert-OZORegistryPath
        This command converts two piped paths, returning HKLM:\SOFTWARE\One Zero One and HKEY_CURRENT_USER\Software\Example.
        .INPUTS
        System.String. You can pipe registry paths to this function.
        .OUTPUTS
        System.String. This function returns the converted path for each input path.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Convert-OZORegistryPath.md
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param (
        [Parameter(Mandatory=$true,ValueFromPipeline=$true,HelpMessage="Specifies the registry path to convert. You can pipe one or more paths to this function.")][String]$RegistryPath
    )
    Begin {
        # Map the short name of each hive to its long name
        $Hives = [Ordered]@{
            "HKCR:" = "HKEY_CLASSES_ROOT"
            "HKCU:" = "HKEY_CURRENT_USER"
            "HKLM:" = "HKEY_LOCAL_MACHINE"
            "HKU:"  = "HKEY_USERS"
            "HKCC:" = "HKEY_CURRENT_CONFIG"
        }
    }
    Process {
        # Start with the path unchanged, for input that matches no hive
        [String] $Converted = $RegistryPath
        # Iterate over the hives
        ForEach ($Short in $Hives.Keys) {
            # Determine if the path starts with the short hive name (in any letter case)
            If ($RegistryPath.StartsWith(($Short + "\"),[System.StringComparison]::OrdinalIgnoreCase) -eq $true) {
                # Path starts with the short hive name; replace only that hive with the long name
                $Converted = ($Hives[$Short] + $RegistryPath.Substring($Short.Length))
                # Break
                break
            # ElseIf determine if the path starts with the long hive name (in any letter case)
            } ElseIf ($RegistryPath.StartsWith(($Hives[$Short] + "\"),[System.StringComparison]::OrdinalIgnoreCase) -eq $true) {
                # Path starts with the long hive name; replace only that hive with the short name
                $Converted = ($Short + $RegistryPath.Substring($Hives[$Short].Length))
                # Break
                break
            }
        }
        # Return the converted path for this input
        $Converted
    }
}

# Get-OZORegistryKey function
Function Get-OZORegistryKey {
    <#
        .SYNOPSIS
        Gets an object that represents a registry key, for reading and changing its values.
        .DESCRIPTION
        The Get-OZORegistryKey function returns an OZORegistryKey object that represents a registry key, whether or not the key exists yet. Use the object's methods to read the value and type of each name, to stage names to add, update or remove, and then to write the staged changes with ProcessChanges(). ProcessChanges() requires Administrator privileges, even for keys in HKEY_CURRENT_USER, and makes the key's named values match the object: it adds new names, then updates changed values, then removes every named value that isn't in the object, but removes nothing if an add or update fails. It writes the object over the key as it is when called, so it puts back values another process changed or removed after the object read the key (re-creating a deleted key), but keeps values another process added, because it removes only values that were in the key when the object read it. The (default) value is never read, changed or removed.
        .PARAMETER Key
        Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format. The key can be an existing key or a new one.
        .PARAMETER Display
        Indicates that this function, and the object it returns, write messages and a table of the key's names and values to the console. The console output appears only in user-interactive sessions, and a transcript records it.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion"
        This command gets an object that represents the CurrentVersion key, without console output.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion"
        $ozoRegistryKey.ReturnKeyNameValue("ProgramFilesDir")
        $ozoRegistryKey.ReturnKeyNameType("ProgramFilesDir")
        These commands get the value (for example, C:\Program Files) and the type (String) of the ProgramFilesDir name.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
        $ozoRegistryKey.AddKeyName("Version","1.0.0")
        $ozoRegistryKey.ProcessChanges()
        These commands, run in an elevated session, stage a new name and write it, creating the key if it doesn't exist. Each method returns True on success.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
        $ozoRegistryKey.UpdateKeyName("Version","2.0.0")
        $ozoRegistryKey.RemoveKeyName("Acronym")
        $ozoRegistryKey.ProcessChanges()
        These commands, run in an elevated session, update one name, remove another and write both changes.
        .INPUTS
        None. You can't pipe objects to this function.
        .OUTPUTS
        OZORegistryKey. This function returns an object that represents the registry key.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Get-OZORegistryKey.md
        .NOTES
        Messages are written to the One Zero One event log provider when it is available; otherwise, they are written to the Microsoft-Windows-PowerShell provider with event ID 4100.
    #>

    # Parameters
    [CmdLetBinding()] Param (
        [Parameter(Mandatory=$true,HelpMessage="Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format. The key can be an existing key or a new one.")][String]$Key,
        [Parameter(Mandatory=$false,HelpMessage="Indicates that this function, and the object it returns, write messages and a table of the key's names and values to the console. The console output appears only in user-interactive sessions, and a transcript records it.")][Switch]$Display
    )
    # Determine if Display is set
    If ($Display -eq $true ) {
        # Display is set; return an OZORegistryKey object with console output
        $PSCmdlet.WriteObject(([OZORegistryKey]::new($Key,$true)))
    } Else {
        # Display is not set; return an OZORegistryKey object without console output
        $PSCmdlet.WriteObject(([OZORegistryKey]::new($Key,$false)))
    }
}

# Read-OZORegistryKeyNameValue function
Function Read-OZORegistryKeyNameValue {
    <#
        .SYNOPSIS
        Gets the value of one name in a registry key.
        .DESCRIPTION
        The Read-OZORegistryKeyNameValue function returns the value of one name in a registry key, as the .NET type that matches its registry type. If the value can't be returned, the function returns a status string instead: "Key path is not valid", "Key not found", "Could not read key names" (also returned for a key with no named values), "Name not found in Key" or "Unhandled type". A status string can't be told apart from a value that has the same text.
        .PARAMETER Key
        Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.
        .PARAMETER Name
        Specifies the name whose value to get. Names aren't case-sensitive.
        .EXAMPLE
        Read-OZORegistryKeyNameValue -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
        This command gets the value of ProgramFilesDir, for example C:\Program Files.
        .EXAMPLE
        Read-OZORegistryKeyNameValue -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "DevicePath"
        This command gets the value of DevicePath, an ExpandString, without expanding it, for example %SystemRoot%\inf.
        .INPUTS
        None. You can't pipe objects to this function.
        .OUTPUTS
        System.Byte[], System.Int32, System.Int64, System.String or System.String[]. This function returns the value, or a status string.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Read-OZORegistryKeyNameValue.md
        .NOTES
        Messages are written to the One Zero One event log provider when it is available; otherwise, they are written to the Microsoft-Windows-PowerShell provider with event ID 4100.
    #>

    # Parameters
    [CmdletBinding()] Param (
        [Parameter(Mandatory=$true,HelpMessage="Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.")][String]$Key,
        [Parameter(Mandatory=$true,HelpMessage="Specifies the name whose value to get. Names aren't case-sensitive.")][String]$Name
    )
    # Create an OZORegistryKey object and return the value
    return ([OZORegistryKey]::new($Key,$false)).ReturnKeyNameValue($Name)
}

# Read-OZORegistryKeyNameType function
Function Read-OZORegistryKeyNameType {
    <#
        .SYNOPSIS
        Gets the type of one name in a registry key.
        .DESCRIPTION
        The Read-OZORegistryKeyNameType function returns the type of one name in a registry key: Binary, Dword, ExpandString, MultString, Qword or String, or Unknown for a kind that .NET can't read, such as REG_LINK. If the type can't be returned, the function returns a status string instead: "Key path is not valid", "Key not found", "Could not read key names" (also returned for a key with no named values) or "Unsupported" (returned when the key doesn't contain the name).
        .PARAMETER Key
        Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.
        .PARAMETER Name
        Specifies the name whose type to get. Names aren't case-sensitive.
        .EXAMPLE
        Read-OZORegistryKeyNameType -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "ProgramFilesDir"
        This command gets the type of ProgramFilesDir, which is String.
        .EXAMPLE
        Read-OZORegistryKeyNameType -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion" -Name "DevicePath"
        This command gets the type of DevicePath, which is ExpandString.
        .INPUTS
        None. You can't pipe objects to this function.
        .OUTPUTS
        System.String. This function returns the type, or a status string.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Read-OZORegistryKeyNameType.md
        .NOTES
        Messages are written to the One Zero One event log provider when it is available; otherwise, they are written to the Microsoft-Windows-PowerShell provider with event ID 4100.
    #>

    # Parameters
    [CmdletBinding()] Param (
        [Parameter(Mandatory=$true,HelpMessage="Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.")][String]$Key,
        [Parameter(Mandatory=$true,HelpMessage="Specifies the name whose type to get. Names aren't case-sensitive.")][String]$Name
    )
    # Create an OZORegistryKey object and return the type
    return ([OZORegistryKey]::new($Key,$false)).ReturnKeyNameType($Name)
}

# Write-OZORegistryKeyNameValue function
Function Write-OZORegistryKeyNameValue {
    <#
        .SYNOPSIS
        Adds or updates one name in a registry key.
        .DESCRIPTION
        The Write-OZORegistryKeyNameValue function adds a name and its value to a registry key, or updates the value of a name that already exists. If the key doesn't exist, the function creates it; its parent key must already exist. The registry type comes from the .NET type of the value: a String is written as String, or as ExpandString if it contains a % character; an Int32 as Dword; an Int64 as Qword; a String[] as MultString; and a Byte[] as Binary. An update must keep the name's type. The function requires Administrator privileges, even for keys in HKEY_CURRENT_USER. It returns True on success and False on failure, typically because the session isn't elevated or the types don't match.
        .PARAMETER Key
        Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.
        .PARAMETER Name
        Specifies the name to add or update. Names aren't case-sensitive.
        .PARAMETER Value
        Specifies the value to write. Its .NET type sets the registry type, so cast it when needed, for example [Int64]10 for a Qword or [String[]]@("one","two") for a MultString.
        .PARAMETER Type
        Specifies a registry type: Binary, Dword, ExpandString, MultString (or MultiString), Qword or String. In this version the parameter is accepted but ignored, and the type always comes from the .NET type of Value.
        .EXAMPLE
        Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Acronym" -Value "OZO"
        This command, run in an elevated session, writes the String value OZO to the Acronym name, creating the key if it doesn't exist, and returns True.
        .EXAMPLE
        Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Servers" -Value ([String[]]@("one","two"))
        This command, run in an elevated session, writes a MultString value with two strings.
        .INPUTS
        None. You can't pipe objects to this function.
        .OUTPUTS
        System.Boolean. This function returns True on success and False on failure.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Write-OZORegistryKeyNameValue.md
        .NOTES
        Requires Administrator privileges. Messages are written to the One Zero One event log provider when it is available; otherwise, they are written to the Microsoft-Windows-PowerShell provider with event ID 4100.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Type', Justification = 'Type is accepted but not yet used: the type is inferred from the value, as in 1.0.x. Whether to honour it is an open decision (agents-documentation/DECISIONS.md, D2).')]
    [CmdletBinding()] Param (
        [Parameter(Mandatory=$true,HelpMessage="Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format.")][String]$Key,
        [Parameter(Mandatory=$true,HelpMessage="Specifies the name to add or update. Names aren't case-sensitive.")][String]$Name,
        [Parameter(Mandatory=$true,HelpMessage="Specifies the value to write. Its .NET type sets the registry type, so cast it when needed.")]$Value,
        [Parameter(Mandatory=$false,HelpMessage="Specifies a registry type. In this version the parameter is accepted but ignored, and the type always comes from the .NET type of Value.")][ValidateSet("Binary","Dword","ExpandString","MultString","MultiString","Qword","String")][String]$Type = "String"
    )
    # Create an OZORegistryKey object
    [PSCustomObject] $ozoRegistryKey = ([OZORegistryKey]::new($Key,$false))
    # Determine if the name and value can be updated or added
    If ($ozoRegistryKey.UpdateKeyName($Name,$Value) -eq $true) {
        # Name and value were staged; return the result of ProcessChanges
        return ($ozoRegistryKey.ProcessChanges())
    }
    # Name and value could not be staged (for example, a type mismatch); return
    return $false
}

# ALIASES

# Keep the name that the version 1.0.x manifest advertised working, as an alias
New-Alias -Name Convert-OZORegistryString -Value Convert-OZORegistryPath

# Export the functions and the alias
Export-ModuleMember -Function Convert-OZORegistryPath,Get-OZORegistryKey,Read-OZORegistryKeyNameValue,Read-OZORegistryKeyNameType,Write-OZORegistryKeyNameValue -Alias Convert-OZORegistryString
