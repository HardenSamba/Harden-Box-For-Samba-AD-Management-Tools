#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The configurations of the domain in the folder HMAD of SYSVOL: GroupPolicy.psd1 and Directory.psd1,
# read before the files of HMAD until 1.0.0-preview4 (PSGPOTools\Configuration.psd1,
# OADUC\Configuration.psd1), and always written there. SYSVOL is a table in memory.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Sides = @(
        @{ Side = 'GPO console'; New = 'HMAD\GroupPolicy.psd1'; Former = 'PSGPOTools\Configuration.psd1'; Setting = 'NewGpo.Status'; Value = 'UserOnly'; Other = 'ComputerOnly'; Default = 'Enabled' }
        @{ Side = 'AD editor'; New = 'HMAD\Directory.psd1'; Former = 'OADUC\Configuration.psd1'; Setting = 'Log.Level'; Value = 'Error'; Other = 'Verbose'; Default = 'Warning' }
    )

    BeforeAll {
        # The same calls for both sides.
        function New-TestDirectory {
            param([string]$Side)
            $Directory = if ($Side -eq 'GPO console') { [GPOToolsLdapDirectory]::new('contoso.com', 'DC=contoso,DC=com', 'dc1.contoso.com', 'Samba AD') }
                else { [OADUCLdapDirectory]::new('contoso.com', 'DC=contoso,DC=com', 'dc1.contoso.com', 'Samba AD') }
            $Directory.IsDomainAdministrator = $true
            $Directory
        }
        function Get-TestState { param([string]$Side) if ($Side -eq 'GPO console') { Get-PSGPOConfigurationState } else { Get-OADUCConfigurationState } }
        function Read-TestConfiguration {
            param([string]$Side, $Directory)
            if ($Side -eq 'GPO console') { Use-PSGPODomainConfiguration -Directory $Directory -Force } else { Use-OADUCDomainConfiguration -Directory $Directory -Force }
        }
        function Save-TestConfiguration {
            param([string]$Side, $Directory, [hashtable]$Values)
            if ($Side -eq 'GPO console') { Save-PSGPODomainConfiguration -Directory $Directory -Values $Values } else { Save-OADUCDomainConfiguration -Directory $Directory -Values $Values }
        }
        function Initialize-TestConfiguration {
            param([string]$Side, $Directory)
            if ($Side -eq 'GPO console') { Initialize-PSGPODomainConfiguration -Directory $Directory } else { Initialize-OADUCDomainConfiguration -Directory $Directory }
        }
        function Get-TestValue {
            param([string]$Side, [string]$Setting)
            $Data = if ($Side -eq 'GPO console') { Get-PSGPOConfigurationData } else { Get-OADUCConfigurationData }
            foreach ($Key in $Setting -split '\.') { $Data = $Data[$Key] }
            $Data
        }
        # The text of a configuration that sets one value.
        function New-TestText {
            param([string]$Setting, [string]$Value)
            $Group, $Name = $Setting -split '\.'
            "@{ $Group = @{ $Name = '$Value' } }"
        }
        function Set-TestFile { param([string]$Path, [string]$Text) $script:Sysvol["contoso.com\$Path"] = [System.Text.Encoding]::UTF8.GetBytes($Text) }
        function Get-TestFile { param([string]$Path) $Bytes = $script:Sysvol["contoso.com\$Path"]; if ($null -ne $Bytes) { [System.Text.Encoding]::UTF8.GetString($Bytes) } }

        $Read = {
            $script:Reads.Add($Path)
            if ($script:Refused.Contains($Path)) { throw "smbclient //dc1.contoso.com/SYSVOL failed: NT_STATUS_ACCESS_DENIED opening remote file $Path" }
            if ($script:Sysvol.ContainsKey($Path)) { , $script:Sysvol[$Path] }
        }
        $Write = { $script:Sysvol["$Base\$Path"] = $Bytes }
        $Remove = { $script:Sysvol.Remove($Path) }
    }

    Describe 'The configuration of the domain in the folder HMAD: <Side>' -ForEach $Sides {
        BeforeEach {
            $script:Sysvol = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
            $script:Refused = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $script:Reads = [System.Collections.Generic.List[string]]::new()
            foreach ($Name in 'PSGPO', 'OADUC') {
                Mock "Read-${Name}SysvolItem" $Read
                Mock "Write-${Name}SysvolItem" $Write
                Mock "Remove-${Name}SysvolItem" $Remove
                Mock "Write-${Name}AuditEntry" { $script:Audited = @{ Action = $Action; Target = $Target; Details = $Details } }
                Mock "Invoke-${Name}AddOnBeforeChange" { }
            }
            Mock New-PSGPODirectoryConnection { [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name Dispose -Value { } -PassThru }
            Mock Test-PSGPODomainCreationDelegated { $false }
            $Directory = New-TestDirectory $Side
        }
        AfterAll {
            Use-PSGPODomainConfiguration -Directory $null
            Use-OADUCDomainConfiguration -Directory $null
        }

        It 'Reads the new file, and does not ask for the former one' {
            Set-TestFile $New (New-TestText $Setting $Value)
            Set-TestFile $Former (New-TestText $Setting $Other)
            Read-TestConfiguration $Side $Directory
            Get-TestValue $Side $Setting | Should -Be $Value
            (Get-TestState $Side).Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New"
            $script:Reads | Should -Be @("contoso.com\$New")
        }

        It 'Reads the former file while the new one is not there, and says so' {
            Set-TestFile $Former (New-TestText $Setting $Value)
            Read-TestConfiguration $Side $Directory
            Get-TestValue $Side $Setting | Should -Be $Value
            (Get-TestState $Side).Exists | Should -BeTrue
            (Get-TestState $Side).Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$Former"
            $Directory.GetConfigurationPath() | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$Former"
            $Directory.GetConfigurationTarget() | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New" -Because 'what is saved goes to the folder HMAD'
        }

        It 'Gives the new file when there is none' {
            Read-TestConfiguration $Side $Directory
            (Get-TestState $Side).Exists | Should -BeFalse
            (Get-TestState $Side).Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New"
            Get-TestValue $Side $Setting | Should -Be $Default
        }

        It 'Does not take a file it cannot read for a file that is not there: the former one is not used instead' {
            Set-TestFile $Former (New-TestText $Setting $Value)
            $null = $script:Refused.Add("contoso.com\$New")
            Read-TestConfiguration $Side $Directory 3>$null
            $State = Get-TestState $Side
            $State.Problem | Should -BeLike '*NT_STATUS_ACCESS_DENIED*'
            $State.Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New"
            Get-TestValue $Side $Setting | Should -Be $Default
            $script:Reads | Should -Not -Contain "contoso.com\$Former"
        }

        It 'Names the former file when that one cannot be read, or is not PowerShell data' {
            $null = $script:Refused.Add("contoso.com\$Former")
            Read-TestConfiguration $Side $Directory 3>$null
            (Get-TestState $Side).Problem | Should -BeLike '*NT_STATUS_ACCESS_DENIED*'
            (Get-TestState $Side).Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$Former"

            $script:Refused.Clear()
            Set-TestFile $Former '@{ not data'
            Read-TestConfiguration $Side $Directory 3>$null
            (Get-TestState $Side).Problem | Should -BeLike "it is not PowerShell data: The file 'Configuration.psd1' could not be parsed*"
            Set-TestFile $New '@{ not data'
            Read-TestConfiguration $Side $Directory 3>$null
            (Get-TestState $Side).Problem | Should -BeLike "it is not PowerShell data: The file '$($New -replace '^.*\\')' could not be parsed*"
        }

        It 'Saves in the folder HMAD with everything the former file had, which stays as it is' {
            $Text = (New-TestText $Setting $Value) -replace ' \}$', "; AddOns = @{ Fabrikam = @{ Level = 2 } }; Later = @{ Key = 'kept' } }"
            Set-TestFile $Former $Text
            Read-TestConfiguration $Side $Directory 3>$null
            Save-TestConfiguration $Side $Directory @{ $Setting = $Other } 3>$null
            Get-TestFile $Former | Should -Be $Text
            $Saved = Get-TestFile $New
            $Saved | Should -BeLike "*'$Other'*"
            $Saved | Should -BeLike '*Fabrikam*' -Because 'the settings of the add-ons of the former file are kept'
            $Saved | Should -BeLike "*Later*'kept'*" -Because 'those of a newer console too'
            (Get-TestState $Side).Path | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New"
            Get-TestValue $Side $Setting | Should -Be $Other
            $script:Audited.Action | Should -Be 'SaveConfiguration'
            $script:Audited.Target | Should -Be "\\dc1.contoso.com\SYSVOL\contoso.com\$New"
        }

        It 'Leaves a former file that could not be used where it is when another configuration is saved' {
            Set-TestFile $Former '@{ not data'
            Read-TestConfiguration $Side $Directory 3>$null
            Save-TestConfiguration $Side $Directory @{ $Setting = $Value } 3>$null
            Get-TestFile $Former | Should -Be '@{ not data'
            Get-TestValue $Side $Setting | Should -Be $Value
        }

        It 'Says where it writes when it cannot: the folder HMAD, not the file read' {
            Set-TestFile $Former (New-TestText $Setting $Value)
            foreach ($Name in 'PSGPO', 'OADUC') { Mock "Write-${Name}SysvolItem" { throw 'smbclient //dc1/SYSVOL failed: NT_STATUS_ACCESS_DENIED' } }
            Read-TestConfiguration $Side $Directory
            { Save-TestConfiguration $Side $Directory @{ $Setting = $Other } } | Should -Throw -ExpectedMessage "*cannot write the configuration of the domain \\dc1.contoso.com\SYSVOL\contoso.com\${New}: only the administrators*"
        }

        It 'Removes the configuration without bringing the former one back' {
            Set-TestFile $Former (New-TestText $Setting $Value)
            Set-TestFile $New (New-TestText $Setting $Other)
            $Directory.WriteConfigurationFile($null)
            Read-TestConfiguration $Side $Directory
            Get-TestValue $Side $Setting | Should -Be $Default
            (Get-TestState $Side).Path | Should -BeLike "*\$New"
            Get-TestFile $Former | Should -Be (New-TestText $Setting $Value)
            $script:Audited.Details.Removed | Should -BeTrue

            # The former file may be there when it cannot be read.
            $script:Sysvol.Clear()
            $null = $script:Refused.Add("contoso.com\$Former")
            $Directory.WriteConfigurationFile($null)
            Get-TestFile $New | Should -BeLike '*@{}*'

            # Without one, the file is deleted.
            $script:Refused.Clear()
            $Directory.WriteConfigurationFile($null)
            $script:Sysvol.Count | Should -Be 0
        }

        It 'Creates no configuration that would hide a former one, read or not' {
            Set-TestFile $Former (New-TestText $Setting $Value)
            Read-TestConfiguration $Side $Directory
            Initialize-TestConfiguration $Side $Directory | Should -BeFalse
            Get-TestFile $New | Should -BeNullOrEmpty

            $null = $script:Refused.Add("contoso.com\$Former")
            Read-TestConfiguration $Side $Directory 3>$null
            Initialize-TestConfiguration $Side $Directory 3>$null | Should -BeFalse
            Get-TestFile $New | Should -BeNullOrEmpty
        }

        It 'Creates none on a domain controller that is not the PDC emulator: the one of the domain may not be copied there yet' {
            $Directory.PdcEmulator = 'dc2.contoso.com'
            $Output = @(Initialize-TestConfiguration $Side $Directory 3>&1)
            $Output | Should -Be @($false) -Because 'no warning at each start either'
            $script:Sysvol.Count | Should -Be 0
            # The copy of SYSVOL brings the former file: it is the one in use.
            Set-TestFile $Former (New-TestText $Setting $Value)
            Read-TestConfiguration $Side $Directory
            Get-TestValue $Side $Setting | Should -Be $Value

            $script:Sysvol.Clear()
            Read-TestConfiguration $Side $Directory
            $Directory.PdcEmulator = 'DC1.contoso.com'
            Initialize-TestConfiguration $Side $Directory | Should -BeTrue
            Get-TestFile $New | Should -Not -BeNullOrEmpty
        }

        It 'Creates none either when another console wrote one since the domain was read' {
            Read-TestConfiguration $Side $Directory
            Set-TestFile $New (New-TestText $Setting $Value)
            Initialize-TestConfiguration $Side $Directory | Should -BeFalse
            Get-TestFile $New | Should -Be (New-TestText $Setting $Value)
            Get-TestValue $Side $Setting | Should -Be $Value
        }
    }
}
