# Copyright (C) 2025-2026 Andy Lievertz
# This module is free software, released under the GNU General Public License,
# version 3 only (GPL-3.0-only). It comes with no warranty, to the extent permitted
# by law; see sections 15 and 16 of the licence:
# https://www.gnu.org/licenses/gpl-3.0.html
# SPDX-License-Identifier: GPL-3.0-only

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
    [Boolean] $PendingChangesOnly = $false
    # PROPERTIES: Strings
    [String]  $keyPath      = $null
    # PROPERTIES: Hidden PSCustomObjects
    Hidden [PSCustomObject] $Key    = $null
    Hidden [PSCustomObject] $Logger = $null
    # PROPERTIES: Hidden PSCustomObject Lists
    Hidden [System.Collections.Generic.List[PSCustomObject]] $Names = @()
    # PROPERTIES: Hidden String Lists (the named values in the key when it was last read; ProcessChanges removes only these)
    Hidden [System.Collections.Generic.List[String]] $readNames = @()
    # PROPERTIES: Hidden String Lists (the names that AddKeyName, UpdateKeyName and RemoveKeyName changed since the last successful ProcessChanges; recorded in both modes, applied only when PendingChangesOnly is True)
    Hidden [System.Collections.Generic.List[String]] $pendingNames = @()
    # PROPERTIES: Hidden Hashtables (the value and kind of each named value when the key was last read, by name, not case-sensitive; the conflict check compares the key with these)
    Hidden [Hashtable] $readValues = @{}
    # METHODS: Constructor method
    OZORegistryKey([String]$KeyPath,[Boolean]$Display) {
        # Initialize the object, writing the whole key in ProcessChanges (the default)
        $this.Initialize($KeyPath,$Display,$false)
    }
    # METHODS: Constructor method (PendingChangesOnly)
    OZORegistryKey([String]$KeyPath,[Boolean]$Display,[Boolean]$PendingChangesOnly) {
        # Initialize the object, writing only the pending changes in ProcessChanges if PendingChangesOnly is True
        $this.Initialize($KeyPath,$Display,$PendingChangesOnly)
    }
    # METHODS: Initialize method (the constructors' shared body)
    Hidden [Void] Initialize([String]$KeyPath,[Boolean]$Display,[Boolean]$PendingChangesOnly) {
        # Set properties
        $this.Display = $Display
        $this.PendingChangesOnly = $PendingChangesOnly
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
    # METHODS: CanWrite method
    Hidden [Boolean] CanWrite() {
        # Determine if the key is in HKEY_CURRENT_USER (ValidateKeyPath stores every accepted form, HKCU:\ or HKEY_CURRENT_USER\ in any letter case, as Registry::HKEY_CURRENT_USER\...); the current user's own hive needs no elevation
        If ([String]::IsNullOrEmpty($this.keyPath) -eq $false -And $this.keyPath -match '^Registry::HKEY_CURRENT_USER\\') {
            # Key is in HKEY_CURRENT_USER; return true
            return $true
        }
        # Return true if the operator is a local Administrator, which every other hive needs
        return ((Test-OZOLocalAdministrator) -eq $true)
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
        # Remember the value and kind of each named value, for the conflict check when PendingChangesOnly is True
        $this.readValues.Clear()
        ForEach ($valueName in $valueNames) { $this.readValues[$valueName] = [PSCustomObject]@{ Value = $this.Key.GetValue($valueName,$null,"DoNotExpandEnvironmentNames"); Kind = $this.Key.GetValueKind($valueName).ToString() } }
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
    # METHODS: ReadValueState method
    Hidden static [PSCustomObject] ReadValueState([Object]$RegistryKey,[String]$Name) {
        # Determine if there is no key, or the key has no value with this exact name (names are not case-sensitive)
        If ($null -eq $RegistryKey -Or @($RegistryKey.GetValueNames()) -NotContains $Name) {
            # No value; return null
            return $null
        }
        # Return the value, unexpanded, and its kind
        return [PSCustomObject]@{
            Value = $RegistryKey.GetValue($Name,$null,"DoNotExpandEnvironmentNames")
            Kind  = $RegistryKey.GetValueKind($Name).ToString()
        }
    }
    # METHODS: StatesEqual method
    Hidden static [Boolean] StatesEqual([PSCustomObject]$Left,[PSCustomObject]$Right) {
        # Determine if either state is null (no value)
        If ($null -eq $Left -Or $null -eq $Right) {
            # A value is missing; return true only if both are missing
            return ($null -eq $Left -And $null -eq $Right)
        }
        # Determine if the kinds differ (REG_SZ "5" is not DWORD 5; RegistryValueKind names, compared without regard to case, so Dword matches DWord)
        If ($Left.Kind -ne $Right.Kind) {
            # Kinds differ; return false
            return $false
        }
        # Return a comparison of the values
        return [OZORegistryKey]::ValuesEqual($Left.Value,$Right.Value)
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
    # METHODS: SetPendingChangesOnly method
    [Void] SetPendingChangesOnly([Boolean]$PendingChangesOnlyBool) {
        # Determine if PendingChangesOnlyBool is true
        If ($PendingChangesOnlyBool -eq $true) {
            # PendingChangesOnlyBool is true; set PendingChangesOnly
            $this.PendingChangesOnly = $true
        } Else {
            # PendingChangesOnlyBool is false; set PendingChangesOnly
            $this.PendingChangesOnly = $false
        }
    }
    # METHODS: RecordPendingName method
    Hidden [Void] RecordPendingName([String]$Name) {
        # Determine if the name is not already pending (names are not case-sensitive)
        If ($this.pendingNames -NotContains $Name) {
            # Name is not pending; add it
            $this.pendingNames.Add($Name)
        }
    }
    # METHODS: RemovePendingName method
    Hidden [Void] RemovePendingName([String]$Name) {
        # Iterate over the pending names that match Name (names are not case-sensitive), and remove each
        ForEach ($pendingName in @($this.pendingNames | Where-Object { $_ -eq $Name })) { $null = $this.pendingNames.Remove($pendingName) }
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
            # Names does not contain Name; add it, and record the name as pending
            $this.Names.Add(([OZORegistryKeyName]::new($Name,$Value)))
            $this.RecordPendingName($Name)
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
            # Names contains Name; remove it, and record the name as pending
            $this.Names.Remove(($this.Names | Where-Object {$_.Name -eq $Name}))
            $this.RecordPendingName($Name)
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
                # Types match; update the value, and record the name as pending
                ($this.Names | Where-Object {$_.Name -eq $Name}).Value = $Value
                $this.RecordPendingName($Name)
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
        # Determine if PendingChangesOnly is true; if so, write only the pending changes, through one registry key handle, and return
        If ($this.PendingChangesOnly -eq $true) { return $this.ProcessPendingChanges() }
        # Control variable
        [Boolean] $Return = $true
        # Local variables
        [String[]] $valueNames = @()
        # Determine if the operator can write to the key (any user in HKEY_CURRENT_USER; a local Administrator in every other hive)
        If ($this.CanWrite() -eq $true) {
            # Operator can write to the key; determine if the key path is not valid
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
            # Operator is not a local Administrator and the key is outside HKEY_CURRENT_USER; log and set return
            $this.Logger.Write("Writing registry keys requires Administrator privileges.","Error")
            $Return = $false
        }
        # Display the key for user-interactive sessions
        $this.DisplayKey()
        # Return
        return $Return
    }
    # METHODS: NewPendingChange method
    Hidden [PSCustomObject] NewPendingChange([String]$Name) {
        # Local variables
        [String]         $Action      = "None"
        [PSCustomObject] $keyName     = $null
        [PSCustomObject] $readState   = $null
        [PSCustomObject] $targetState = $null
        # Determine if Names contains the name; if so, get it
        If ($this.HasName($Name) -eq $true) { $keyName = @($this.Names | Where-Object { $_.Name -eq $Name })[0] }
        # Determine if the name has a type this module can write; if so, its value and kind are the state to write
        If ($null -ne $keyName -And $keyName.Type -ne "Unknown") { $targetState = [PSCustomObject]@{ Value = $keyName.Value; Kind = [OZORegistryKey]::ConvertToValueKind($keyName.Type) } }
        # Determine if the key had the name when it was read; if so, get its value and kind then
        If ($this.readValues.ContainsKey($Name) -eq $true) { $readState = $this.readValues[$Name] }
        # Determine if the name has a type this module can't write (type Unknown); never write it
        If ($null -ne $keyName -And $keyName.Type -eq "Unknown") {
            # Unknown type; nothing to do
            $Action = "None"
        # ElseIf determine if the value and kind to write are those that were read (for example, a name added and then removed)
        } ElseIf ([OZORegistryKey]::StatesEqual($targetState,$readState) -eq $true) {
            # Nothing changed; nothing to do
            $Action = "None"
        # ElseIf determine if the key didn't have the name when it was read
        } ElseIf ($null -eq $readState) {
            # Name is new; add it
            $Action = "Add"
        # ElseIf determine if the name was removed
        } ElseIf ($null -eq $targetState) {
            # Name was removed; remove it
            $Action = "Remove"
        } Else {
            # Name has a new value; update it
            $Action = "Update"
        }
        # Return the change
        return [PSCustomObject]@{ Name = $Name; Action = $Action; Read = $readState; Target = $targetState }
    }
    # METHODS: ApplyPendingChange method (returns Applied, Declined when -WhatIf or a No at a -Confirm prompt stopped the write, or Failed)
    Hidden [String] ApplyPendingChange([Object]$KeyHandle,[PSCustomObject]$Change) {
        # Control variables
        [Boolean] $Return  = $true
        [Boolean] $Written = $true
        # Local variables
        [PSCustomObject] $liveState = [OZORegistryKey]::ReadValueState($KeyHandle,$Change.Name)
        # Determine if the name is empty, which is the (default) value; the module never writes or removes it
        If ([String]::IsNullOrEmpty($Change.Name) -eq $true) {
            # Empty name; log and set return
            $this.Logger.Write(("Skipped a change to the (default) value of " + $this.keyPath + "; this module never writes or removes it."),"Error")
            $Return = $false
        # ElseIf determine if the key already has the value, of the same kind, to write (or already lacks a removed value)
        } ElseIf ([OZORegistryKey]::StatesEqual($liveState,$Change.Target) -eq $true) {
            # Already done; nothing to write
        # ElseIf determine if another process changed (value or kind), added or removed the value since it was read (the conflict check)
        } ElseIf ([OZORegistryKey]::StatesEqual($liveState,$Change.Read) -eq $false) {
            # Another process changed it; determine if there is no handle, because another process deleted the key after it was read
            If ($null -eq $KeyHandle) {
                # Key deleted; log
                $this.Logger.Write(("Another process deleted " + $this.keyPath + " after it was read; skipped the change to " + $Change.Name + ". Get the key again to start over."),"Warning")
            } Else {
                # Value changed; log
                $this.Logger.Write(("Another process changed " + $Change.Name + " in " + $this.keyPath + " after it was read; skipped the change. Get the key again to start over."),"Warning")
            }
            # Skip the change; set return
            $Return = $false
        # ElseIf determine if an update would change the value's kind
        } ElseIf ($Change.Action -eq "Update" -And $Change.Target.Kind -ne $Change.Read.Kind) {
            # Kinds differ; log and set return
            $this.Logger.Write(("Type mismatch when attempting to update " + $Change.Name + " in " + $this.keyPath + "."),"Error")
            $Return = $false
        # ElseIf determine if the change is a removal
        } ElseIf ($Change.Action -eq "Remove") {
            # Removal; try to remove the value
            Try {
                $Written = [Boolean](Remove-OZORegistryKeyHandleValue -KeyHandle $KeyHandle -KeyPath $this.keyPath -Name $Change.Name -ErrorAction Stop)
                # Success, or declined (False)
            } Catch {
                # Failure; log the reason (the exception message, never the value) and set return
                $this.Logger.Write(("Failed to remove " + $Change.Name + " from " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                $Return = $false
            }
        } Else {
            # Add or update; try to write the value with its kind
            Try {
                $Written = [Boolean](Set-OZORegistryKeyHandleValue -KeyHandle $KeyHandle -KeyPath $this.keyPath -Name $Change.Name -Value $Change.Target.Value -Kind $Change.Target.Kind -ErrorAction Stop)
                # Success, or declined (False)
            } Catch {
                # Failure; determine if the change was an add, then log the reason (the exception message, never the value) and set return
                If ($Change.Action -eq "Add") {
                    # Add; log
                    $this.Logger.Write(("Failed to add " + $Change.Name + " to " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                } Else {
                    # Update; log
                    $this.Logger.Write(("Unable to update " + $Change.Name + " in " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                }
                $Return = $false
            }
        }
        # Determine if the change failed or was skipped; if so, return Failed
        If ($Return -eq $false) { return "Failed" }
        # Determine if -WhatIf or a No at a -Confirm prompt stopped the write; if so, the object is unchanged (the name stays pending, and the read-time state stays), so a later run writes it; return Declined
        If ($Written -eq $false) { return "Declined" }
        # Change applied; the name is no longer pending, and what the key holds now is the new read-time state for a later conflict check
        $this.RemovePendingName($Change.Name)
        $liveState = [OZORegistryKey]::ReadValueState($KeyHandle,$Change.Name)
        # Determine if the key no longer has the name
        If ($null -eq $liveState) {
            # Name is gone; forget it (names are not case-sensitive)
            $this.readValues.Remove($Change.Name)
            ForEach ($readName in @($this.readNames | Where-Object { $_ -eq $Change.Name })) { $null = $this.readNames.Remove($readName) }
        } Else {
            # Name is there; remember its value and kind
            $this.readValues[$Change.Name] = $liveState
            # Determine if the name is new to readNames; if so, add it
            If ($this.readNames -NotContains $Change.Name) { $this.readNames.Add($Change.Name) }
        }
        # Return
        return "Applied"
    }
    # METHODS: ProcessPendingChanges method
    Hidden [Boolean] ProcessPendingChanges() {
        # Control variables
        [Boolean] $Return   = $true
        [Boolean] $Declined = $false
        # Local variables
        [Object] $keyHandle = $null
        [System.Collections.Generic.List[PSCustomObject]] $Changes = @()
        # Determine if the operator can write to the key (any user in HKEY_CURRENT_USER; a local Administrator in every other hive)
        If ($this.CanWrite() -eq $true) {
            # Operator can write to the key; determine if the key path is not valid
            If ($this.keyPathValid -eq $false) {
                # Key path is not valid; log and set return
                $this.Logger.Write("The key path is not valid; no changes were written.","Error")
                $Return = $false
            # ElseIf determine if the key path contains a / character (the registry provider's New-Item treats / as a key separator, but the .NET handle this path uses would create a key whose name contains it); if so, refuse rather than write somewhere the default path wouldn't
            } ElseIf ($this.keyPath.Contains("/") -eq $true) {
                # Key path contains a / character; log the path (never a value) and set return
                $this.Logger.Write(("The key path " + $this.keyPath + " contains a `"/`" character, which isn't a key separator when PendingChangesOnly is True; no changes were written. Use `"\`" between key names."),"Error")
                $Return = $false
            } Else {
                # Key path is valid; iterate over the actions in the order they are written: adds, then updates, then removals
                ForEach ($Action in @("Add","Update","Remove")) {
                    # Iterate over the pending names, to collect the changes for this action
                    ForEach ($pendingName in $this.pendingNames) {
                        # Get the change for the name
                        $Change = $this.NewPendingChange($pendingName)
                        # Determine if the change is for this action; if so, collect it
                        If ($Change.Action -eq $Action) { $Changes.Add($Change) }
                    }
                }
                # Iterate over a copy of the pending names, to drop those with nothing to write (for example, a name added and then removed); the registry isn't touched for them, whatever another process did
                ForEach ($pendingName in @($this.pendingNames)) {
                    # Determine if the name has nothing to write; if so, it is no longer pending
                    If ($this.NewPendingChange($pendingName).Action -eq "None") { $this.RemovePendingName($pendingName) }
                }
                # Open one handle for every change, closed on every path
                Try {
                    # Try to open the key for writing
                    Try {
                        $keyHandle = Open-OZORegistryKeyHandle -KeyPath $this.keyPath -ErrorAction Stop
                        # Success
                    } Catch {
                        # Failure; log the reason (the exception message, never a value) and set return
                        $this.Logger.Write(("Failed to open registry key " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                        $Return = $false
                    }
                    # Determine if the key was opened or doesn't exist, and there are names to add to a key that doesn't exist
                    If ($Return -eq $true -And $null -eq $keyHandle -And @($Changes | Where-Object { $_.Action -eq "Add" }).Count -gt 0) {
                        # Key doesn't exist; determine if it existed when it was read
                        If ($this.keyExists -eq $true) {
                            # Another process deleted the key after it was read (the conflict check); log and set return, so nothing is added
                            $this.Logger.Write(("Another process deleted " + $this.keyPath + " after it was read; no names were added. Get the key again to start over."),"Warning")
                            $Return = $false
                        } Else {
                            # Key didn't exist when it was read; try to create it (its parent key must exist, as with New-Item)
                            Try {
                                $keyHandle = New-OZORegistryKeyHandle -KeyPath $this.keyPath -ErrorAction Stop
                                # Success; determine if -WhatIf or a No at a -Confirm prompt stopped the key being created (no handle); if so, set declined (with no handle, Set-OZORegistryKeyHandleValue writes nothing and never asks, so each value is declined too)
                                If ($null -eq $keyHandle) { $Declined = $true }
                            } Catch {
                                # Failure; log the reason (the exception message, never a value) and set return
                                $this.Logger.Write(("Failed to create registry key " + $this.keyPath + ". " + $_.Exception.Message),"Error")
                                $Return = $false
                            }
                        }
                    }
                    # Determine if the key is ready (or was deliberately not created, under -WhatIf)
                    If ($Return -eq $true) {
                        # Key is ready; iterate over the adds and updates
                        ForEach ($Change in @($Changes | Where-Object { $_.Action -ne "Remove" })) {
                            # Apply the change; determine if it failed (set return) or was declined (set declined)
                            Switch ($this.ApplyPendingChange($keyHandle,$Change)) {
                                "Failed"   { $Return   = $false }
                                "Declined" { $Declined = $true  }
                            }
                        }
                    }
                    # Determine if every add and update succeeded; removals come last, and only then, so nothing is removed after a failure
                    If ($Return -eq $true) {
                        # Adds and updates succeeded; iterate over the removals
                        ForEach ($Change in @($Changes | Where-Object { $_.Action -eq "Remove" })) {
                            # Apply the change; determine if it failed (set return) or was declined (set declined)
                            Switch ($this.ApplyPendingChange($keyHandle,$Change)) {
                                "Failed"   { $Return   = $false }
                                "Declined" { $Declined = $true  }
                            }
                        }
                    }
                } Finally {
                    # Determine if a handle is open; if so, close it
                    If ($null -ne $keyHandle) { $keyHandle.Dispose() }
                }
            }
            # Determine if all changes were written, none failed and none was declined
            If ($Return -eq $true -And $Declined -eq $false) {
                # All changes were written; clear the pending names, and reread the key and its names, so the object matches the registry
                $this.pendingNames.Clear()
                $this.keyExists = $this.ReadKey()
                $this.Names.Clear()
                $this.namesRead = ($this.keyExists -And $this.ReadKeyNames())
            } Else {
                # Some changes failed, or -WhatIf or a No at a -Confirm prompt stopped them (the return stays True for those); reread the key but keep Names and the names still pending, so a later ProcessChanges writes them; determine if the key exists now (for example, because this call created it); if so, set keyExists (never set it False here: a key that existed when it was last read, and that another process deleted since, is refused by later calls rather than re-created, until a successful run reads the key again, as above)
                If ($this.ReadKey() -eq $true) { $this.keyExists = $true }
            }
        } Else {
            # Operator is not a local Administrator and the key is outside HKEY_CURRENT_USER; log and set return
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

# PRIVATE FUNCTIONS (not exported; the registry key handle that ProcessChanges uses when PendingChangesOnly is True)

# Get-OZORegistryKeyLocation function
Function Get-OZORegistryKeyLocation {
    <#
        .SYNOPSIS
        Splits a key path into its hive and its subkey path.
        .DESCRIPTION
        The Get-OZORegistryKeyLocation function takes a key path in the form the OZORegistryKey class stores it (Registry::HKEY_LOCAL_MACHINE\...) and returns an object with Hive (a Microsoft.Win32.RegistryHive) and SubKey (the path below the hive, without leading or trailing backslashes). It throws for a path that doesn't start with one of the five hives.
        .PARAMETER KeyPath
        Specifies the key path, in the Registry::HKEY_... form.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param (
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$KeyPath
    )
    # Map the long name of each hive to its .NET hive
    $Hives = @{
        "HKEY_CLASSES_ROOT"   = [Microsoft.Win32.RegistryHive]::ClassesRoot
        "HKEY_CURRENT_USER"   = [Microsoft.Win32.RegistryHive]::CurrentUser
        "HKEY_LOCAL_MACHINE"  = [Microsoft.Win32.RegistryHive]::LocalMachine
        "HKEY_USERS"          = [Microsoft.Win32.RegistryHive]::Users
        "HKEY_CURRENT_CONFIG" = [Microsoft.Win32.RegistryHive]::CurrentConfig
    }
    # Remove the provider prefix, then split off the hive name at the first backslash
    [String]   $Path  = ($KeyPath -replace '^Registry::','')
    [String[]] $Parts = $Path.Split([Char[]]@('\'),2)
    # Determine if the first part is not a hive name
    If ($Hives.ContainsKey($Parts[0]) -eq $false) {
        # Not a hive; throw
        throw [System.ArgumentException]::new(("The key path " + $KeyPath + " doesn't start with a registry hive."))
    }
    # Return the hive and the subkey path
    [String] $SubKey = ""
    If ($Parts.Count -gt 1) { $SubKey = $Parts[1].Trim('\') }
    return [PSCustomObject]@{ Hive = $Hives[$Parts[0]]; SubKey = $SubKey }
}

# Open-OZORegistryKeyHandle function
Function Open-OZORegistryKeyHandle {
    <#
        .SYNOPSIS
        Opens a registry key for reading and writing.
        .DESCRIPTION
        The Open-OZORegistryKeyHandle function returns a writable Microsoft.Win32.RegistryKey for the key, in the default registry view of the process, or nothing if the key doesn't exist. Opening a key changes nothing, so it doesn't support -WhatIf. The caller must dispose of the handle. It is the one place the module opens a key handle, so the unit tests can check its target.
        .PARAMETER KeyPath
        Specifies the key path, in the Registry::HKEY_... form.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([Microsoft.Win32.RegistryKey])]
    Param (
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$KeyPath
    )
    # Get the hive and subkey path
    $Location = Get-OZORegistryKeyLocation -KeyPath $KeyPath
    # Open the hive, then the key for writing; OpenSubKey returns nothing for a key that doesn't exist
    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($Location.Hive,[Microsoft.Win32.RegistryView]::Default)
    Try {
        # Determine if the key is the hive itself
        If ([String]::IsNullOrEmpty($Location.SubKey) -eq $true) {
            # Key is the hive; return a second handle to it
            return $baseKey.OpenSubKey("",$true)
        }
        # Return the key
        return $baseKey.OpenSubKey($Location.SubKey,$true)
    } Finally {
        # Close the hive handle
        $baseKey.Dispose()
    }
}

# New-OZORegistryKeyHandle function
Function New-OZORegistryKeyHandle {
    <#
        .SYNOPSIS
        Creates a registry key whose parent key exists, and opens it for writing.
        .DESCRIPTION
        The New-OZORegistryKeyHandle function creates the key and returns a writable Microsoft.Win32.RegistryKey for it. Unlike RegistryKey.CreateSubKey, it never creates missing parent keys: like New-Item, it fails with "The registry key at the specified path does not exist." when the parent key doesn't exist. Under -WhatIf, it creates nothing and returns nothing.
        .PARAMETER KeyPath
        Specifies the key path, in the Registry::HKEY_... form.
    #>

    # Parameters
    [CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact="Medium")]
    [OutputType([Microsoft.Win32.RegistryKey])]
    Param (
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$KeyPath
    )
    # Determine if ShouldProcess confirms creating the key (the same operation and target text as New-Item)
    If ($PSCmdlet.ShouldProcess(("Item: " + ($KeyPath -replace '^Registry::','')),"New Item")) {
        # Confirmed; get the hive, the parent's subkey path and the new key's name
        $Location  = Get-OZORegistryKeyLocation -KeyPath $KeyPath
        [Int32]  $lastSlash = $Location.SubKey.LastIndexOf('\')
        [String] $parentKey = ""
        [String] $leafKey   = $Location.SubKey
        If ($lastSlash -ge 0) {
            $parentKey = $Location.SubKey.Substring(0,$lastSlash)
            $leafKey   = $Location.SubKey.Substring($lastSlash + 1)
        }
        # Open the hive, then the parent key
        $baseKey   = [Microsoft.Win32.RegistryKey]::OpenBaseKey($Location.Hive,[Microsoft.Win32.RegistryView]::Default)
        $parentHandle = $null
        Try {
            $parentHandle = $baseKey.OpenSubKey($parentKey,$true)
            # Determine if the parent key doesn't exist
            If ($null -eq $parentHandle) {
                # No parent; fail as New-Item does, rather than create it
                throw [System.ArgumentException]::new("The registry key at the specified path does not exist.")
            }
            # Create the key below its parent, and return it, open for writing
            return $parentHandle.CreateSubKey($leafKey)
        } Catch {
            # Failure; raise the .NET exception itself (not PowerShell's "Exception calling" wrapper) in the caller's statement
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new($_.Exception.GetBaseException(),"OZORegistryNewKeyFailed",[System.Management.Automation.ErrorCategory]::WriteError,$KeyPath))
        } Finally {
            # Close the parent and hive handles
            If ($null -ne $parentHandle) { $parentHandle.Dispose() }
            $baseKey.Dispose()
        }
    }
    # ShouldProcess declined; return nothing
    return $null
}

# Set-OZORegistryKeyHandleValue function
Function Set-OZORegistryKeyHandleValue {
    <#
        .SYNOPSIS
        Writes a named value, with its kind, through an open registry key handle.
        .DESCRIPTION
        The Set-OZORegistryKeyHandleValue function calls RegistryKey.SetValue with the exact name, so wildcard characters and a value literally named (default) mean what they say. It refuses the empty name, which is the key's (default) value. It returns True when it wrote the value, and False when -WhatIf or a No at a -Confirm prompt stopped it (it then writes nothing). With no handle, because -WhatIf or a No at a -Confirm prompt stopped the key being created, it writes nothing, never asks, reports the write under -WhatIf, and returns False.
        .PARAMETER KeyHandle
        Specifies the open, writable key. It is null when -WhatIf or a No at a -Confirm prompt stopped the key being created.
        .PARAMETER KeyPath
        Specifies the key path, in the Registry::HKEY_... form, for the -WhatIf and -Confirm messages.
        .PARAMETER Name
        Specifies the value's name.
        .PARAMETER Value
        Specifies the data to write.
        .PARAMETER Kind
        Specifies the registry value kind.
    #>

    # Parameters
    [CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact="Medium")]
    [OutputType([Boolean])]
    Param (
        [Parameter(Mandatory=$true)][AllowNull()][Object]$KeyHandle,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$KeyPath,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$Name,
        [Parameter(Mandatory=$true)][AllowNull()][AllowEmptyString()][AllowEmptyCollection()][Object]$Value,
        [Parameter(Mandatory=$true)][ValidateSet("Binary","DWord","ExpandString","MultiString","QWord","String")][String]$Kind
    )
    # Determine if there is no handle, because -WhatIf or a No at a -Confirm prompt stopped the key being created
    If ($null -eq $KeyHandle) {
        # No key to write to; determine if -WhatIf is in effect, and if so report the write it would make (ShouldProcess only reports under -WhatIf); never ask at a -Confirm prompt, because the key was declined; return false, as declined
        If ([Boolean]$WhatIfPreference -eq $true) { $null = $PSCmdlet.ShouldProcess(("Item: " + ($KeyPath -replace '^Registry::','') + " Property: " + $Name),"Set Property") }
        return $false
    }
    # Determine if ShouldProcess confirms writing the value (the same operation and target text as Set-ItemProperty; never the value)
    If ($PSCmdlet.ShouldProcess(("Item: " + ($KeyPath -replace '^Registry::','') + " Property: " + $Name),"Set Property")) {
        # Confirmed; try to write the value
        Try {
            $KeyHandle.SetValue($Name,$Value,[Microsoft.Win32.RegistryValueKind]$Kind)
        } Catch {
            # Failure; raise the .NET exception itself (not PowerShell's "Exception calling" wrapper) in the caller's statement
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new($_.Exception.GetBaseException(),"OZORegistrySetValueFailed",[System.Management.Automation.ErrorCategory]::WriteError,$Name))
        }
        # Written; return true
        return $true
    }
    # ShouldProcess declined; return false
    return $false
}

# Remove-OZORegistryKeyHandleValue function
Function Remove-OZORegistryKeyHandleValue {
    <#
        .SYNOPSIS
        Removes a named value through an open registry key handle.
        .DESCRIPTION
        The Remove-OZORegistryKeyHandleValue function calls RegistryKey.DeleteValue with the exact name, so wildcard characters and a value literally named (default) mean what they say, and does nothing if the value is already gone. It refuses the empty name, which is the key's (default) value. It returns True when it removed the value (or the value was already gone), and False when -WhatIf or a No at a -Confirm prompt stopped it (it then removes nothing).
        .PARAMETER KeyHandle
        Specifies the open, writable key.
        .PARAMETER KeyPath
        Specifies the key path, in the Registry::HKEY_... form, for the -WhatIf and -Confirm messages.
        .PARAMETER Name
        Specifies the value's name.
    #>

    # Parameters
    [CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact="Medium")]
    [OutputType([Boolean])]
    Param (
        [Parameter(Mandatory=$true)][AllowNull()][Object]$KeyHandle,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$KeyPath,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][String]$Name
    )
    # Determine if ShouldProcess confirms removing the value (the same operation and target text as Remove-ItemProperty)
    If ($PSCmdlet.ShouldProcess(("Item: " + ($KeyPath -replace '^Registry::','') + " Property: " + $Name),"Remove Property")) {
        # Confirmed; try to remove the value
        Try {
            $KeyHandle.DeleteValue($Name,$false)
        } Catch {
            # Failure; raise the .NET exception itself (not PowerShell's "Exception calling" wrapper) in the caller's statement
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new($_.Exception.GetBaseException(),"OZORegistryRemoveValueFailed",[System.Management.Automation.ErrorCategory]::WriteError,$Name))
        }
        # Removed (or already gone); return true
        return $true
    }
    # ShouldProcess declined; return false
    return $false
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
        The Get-OZORegistryKey function returns an OZORegistryKey object that represents a registry key, whether or not the key exists yet. Use the object's methods to read the value and type of each name, to stage names to add, update or remove, and then to write the staged changes with ProcessChanges(). ProcessChanges() writes to keys in HKEY_CURRENT_USER in any session (version 1.2.0 and later), and to keys in the other hives only in an elevated (Administrator) session. By default, it makes the key's named values match the object: it adds new names, then updates changed values, then removes every named value that isn't in the object, but removes nothing if an add or update fails. It writes the object over the key as it is when called, so it puts back values another process changed or removed after the object read the key (re-creating a deleted key), but keeps values another process added, because it removes only values that were in the key when the object read it. With -PendingChangesOnly, ProcessChanges() writes only the names you added, updated or removed, through one registry key handle, and leaves every other value alone, whoever changed it; if another process changed (in value or in kind), added or removed a name you changed after the object last read the key (when you got it, or at the end of a successful ProcessChanges()), or deleted the key, it skips that change, logs a warning and returns False. A skipped change stays staged, so after a False, get the key again and stage your changes again. Under -WhatIf, or after a No at a -Confirm prompt, it writes nothing for the declined changes, keeps them staged and returns True, so a later ProcessChanges() writes them. With or without -PendingChangesOnly, ProcessChanges() sees -WhatIf only through a $WhatIfPreference set in the global scope (for example, at the prompt) or in the module's own scope, as the registry cmdlets do when called from a method; a -WhatIf or -Confirm passed to your own function or script doesn't reach it, so if your function supports -WhatIf, check $PSCmdlet.ShouldProcess() yourself before calling ProcessChanges(). The (default) value is never read, changed or removed.
        .PARAMETER Key
        Specifies the registry key, in the short (HKLM:\...) or long (HKEY_LOCAL_MACHINE\...) format. The key can be an existing key or a new one.
        .PARAMETER Display
        Indicates that this function, and the object it returns, write messages and a table of the key's names and values to the console. The console output appears only in user-interactive sessions, and a transcript records it.
        .PARAMETER PendingChangesOnly
        Indicates that ProcessChanges() writes only the changes made through the object's AddKeyName, UpdateKeyName and RemoveKeyName methods, and never puts back or removes values that another process changed, added or removed. A name you changed that another process also changed after the object read the key (in value or in kind, so a String "5" where it read a Dword 5 counts as changed) is skipped, with a warning, and ProcessChanges() returns False; get the key again to start over. The conflict check is a check, not a lock: a change another process makes between the check and the write is still overwritten. Under -WhatIf, or after a No at a -Confirm prompt, the declined changes stay staged and ProcessChanges() returns True; a No to creating a missing key also skips that key's values without asking. Only a $WhatIfPreference set in the global scope or the module's own scope reaches ProcessChanges(); a -WhatIf or -Confirm passed to your own function doesn't, so if your function supports -WhatIf, check $PSCmdlet.ShouldProcess() yourself before calling ProcessChanges(). The key's parent key must exist. A key path that contains "/" is refused, because "/" isn't a key separator here: ProcessChanges() logs an error asking for "\" between key names, writes nothing (it doesn't create or open the key), keeps the staged changes and returns False. The object's PendingChangesOnly property and SetPendingChangesOnly() method show and change this setting.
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
        These commands stage a new name and write it, creating the key if it doesn't exist. Each method returns True on success.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example"
        $ozoRegistryKey.UpdateKeyName("Version","2.0.0")
        $ozoRegistryKey.RemoveKeyName("Acronym")
        $ozoRegistryKey.ProcessChanges()
        These commands update one name, remove another and write both changes.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
        $ozoRegistryKey.UpdateKeyName("Version","3.0.0")
        $ozoRegistryKey.ProcessChanges()
        These commands write only the new Version value. Values that another process added, changed or removed in the key since it was read are left as they are; if that process also changed Version, nothing is written and ProcessChanges() returns False.
        .EXAMPLE
        $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
        $null = $ozoRegistryKey.UpdateKeyName("Version","4.0.0")
        If ($ozoRegistryKey.ProcessChanges() -eq $false) {
            $ozoRegistryKey = Get-OZORegistryKey -Key "HKCU:\Software\OZO-Docs-Example" -PendingChangesOnly
            If ($ozoRegistryKey.UpdateKeyName("Version","4.0.0") -eq $true) { $ozoRegistryKey.ProcessChanges() }
        }
        These commands write a new Version value. If ProcessChanges() returns False, because another process changed Version or deleted the key after the object read it, they get the key again, which reads what the other process wrote, then stage the change again and write it. Calling ProcessChanges() again on the first object isn't enough, because the skipped change stays staged against the old read. Retry only if your value should replace the other process's; UpdateKeyName() returns False if the other process changed the value's type.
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
        [Parameter(Mandatory=$false,HelpMessage="Indicates that this function, and the object it returns, write messages and a table of the key's names and values to the console. The console output appears only in user-interactive sessions, and a transcript records it.")][Switch]$Display,
        [Parameter(Mandatory=$false,HelpMessage="Indicates that ProcessChanges() writes only the changes made through the object, and never puts back or removes values that another process changed, added or removed.")][Switch]$PendingChangesOnly
    )
    # Determine if PendingChangesOnly is set
    If ($PendingChangesOnly -eq $true) {
        # PendingChangesOnly is set; return an OZORegistryKey object that writes only the pending changes, with console output if Display is set
        $PSCmdlet.WriteObject(([OZORegistryKey]::new($Key,($Display -eq $true),$true)))
    # ElseIf determine if Display is set
    } ElseIf ($Display -eq $true ) {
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
        The Write-OZORegistryKeyNameValue function adds a name and its value to a registry key, or updates the value of a name that already exists. If the key doesn't exist, the function creates it; its parent key must already exist. The registry type comes from the .NET type of the value: a String is written as String, or as ExpandString if it contains a % character; an Int32 as Dword; an Int64 as Qword; a String[] as MultString; and a Byte[] as Binary. An update must keep the name's type. The function writes to keys in HKEY_CURRENT_USER in any session (version 1.2.0 and later), and to keys in the other hives only in an elevated (Administrator) session. It returns True on success and False on failure, typically because the types don't match or, outside HKEY_CURRENT_USER, the session isn't elevated.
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
        This command writes the String value OZO to the Acronym name, creating the key if it doesn't exist, and returns True.
        .EXAMPLE
        Write-OZORegistryKeyNameValue -Key "HKCU:\Software\OZO-Docs-Example" -Name "Servers" -Value ([String[]]@("one","two"))
        This command writes a MultString value with two strings.
        .INPUTS
        None. You can't pipe objects to this function.
        .OUTPUTS
        System.Boolean. This function returns True on success and False on failure.
        .LINK
        https://github.com/onezeroone-dev/OZORegistry-PowerShell-Module/blob/main/Documentation/Write-OZORegistryKeyNameValue.md
        .NOTES
        Requires Administrator privileges for keys outside HKEY_CURRENT_USER. Messages are written to the One Zero One event log provider when it is available; otherwise, they are written to the Microsoft-Windows-PowerShell provider with event ID 4100.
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
