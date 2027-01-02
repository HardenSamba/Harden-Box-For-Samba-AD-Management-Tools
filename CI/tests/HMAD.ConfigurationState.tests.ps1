#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The configuration of each domain in one session: two directories of two domains keep their own
# audit log, workflow and settings, whichever was read last. SYSVOL is a table in memory, one for each
# domain controller.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Sides = @(@{ Side = 'GPO console'; Prefix = 'PSGPO'; File = 'GroupPolicy.psd1' }, @{ Side = 'AD editor'; Prefix = 'OADUC'; File = 'Directory.psd1' })

    BeforeAll {
        function New-TestDirectory {
            param([string]$Prefix, [string]$Domain = 'contoso.com', [string]$Server = "dc1.$Domain")
            $Dn = 'DC=' + ($Domain -replace '\.', ',DC=')
            $Directory = if ($Prefix -eq 'PSGPO') { [GPOToolsLdapDirectory]::new($Domain, $Dn, $Server, 'Samba AD') } else { [OADUCLdapDirectory]::new($Domain, $Dn, $Server, 'Samba AD') }
            $Directory.Account = 'admin'
            $Directory.AuditTier = 'Tier0'
            $Directory.IsDomainAdministrator = $true
            $Directory
        }
        function Set-TestFile {
            param([string]$Text, [string]$Domain = 'contoso.com', [string]$Server = "dc1.$Domain")
            $script:Sysvol["$Server|$Domain\HMAD\$File"] = [System.Text.Encoding]::UTF8.GetBytes($Text)
        }
        # The same calls for both sides.
        function Use-TestConfiguration { param($Directory, [switch]$Force) & "Use-${Prefix}DomainConfiguration" -Directory $Directory -Force:$Force }
        function Get-TestData { param($Directory) & "Get-${Prefix}ConfigurationData" -Directory $Directory }
        function Write-TestChange { param($Directory, [string]$Target) & "Write-${Prefix}AuditEntry" -Directory $Directory -Action 'Test' -Target $Target }
        # The text of the changes written below a folder.
        function Get-TestLog { param([string]$Path) "$(Get-ChildItem -LiteralPath $Path -Recurse -File -Filter '*.jsonl' -ErrorAction Ignore | Get-Content -Raw)" }

        $Read = {
            $script:Reads.Add("$($Directory.Server)|$Path")
            if ($script:Sysvol.ContainsKey("$($Directory.Server)|$Path")) { , $script:Sysvol["$($Directory.Server)|$Path"] }
        }
        $Write = { $script:Sysvol["$($Directory.Server)|$Base\$Path"] = $Bytes }
    }

    Describe 'The configuration of each domain: <Side>' -ForEach $Sides {
        BeforeEach {
            $script:Sysvol = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
            $script:Reads = [System.Collections.Generic.List[string]]::new()
            foreach ($Name in 'PSGPO', 'OADUC') {
                Mock "Read-${Name}SysvolItem" $Read
                Mock "Write-${Name}SysvolItem" $Write
                Mock "Invoke-${Name}AddOnBeforeChange" { }
            }
            $First = New-TestDirectory -Prefix $Prefix
            $Second = New-TestDirectory -Prefix $Prefix -Domain 'fabrikam.com'
        }
        AfterEach { & "Use-${Prefix}DomainConfiguration" -Directory $null }

        It 'Writes the changes of each directory to the audit log of its domain, whichever was read last' {
            $Logs = Join-Path $TestDrive "logs-$([guid]::NewGuid())"
            $null = New-Item -ItemType Directory -Path $Logs
            Set-TestFile "@{ Audit = @{ Path = '$Logs/contoso' } }"
            Set-TestFile "@{ Audit = @{ Path = '$Logs/fabrikam' } }" -Domain 'fabrikam.com'
            Use-TestConfiguration $First
            Use-TestConfiguration $Second
            Write-TestChange $First 'OU=Paris,DC=contoso,DC=com'
            Write-TestChange $Second 'OU=Lyon,DC=fabrikam,DC=com'
            Write-TestChange $First 'OU=Lille,DC=contoso,DC=com'
            $Contoso = Get-TestLog "$Logs/contoso"
            $Contoso | Should -Match 'OU=Paris'
            $Contoso | Should -Match 'OU=Lille'
            $Contoso | Should -Not -Match 'fabrikam'
            Get-TestLog "$Logs/fabrikam" | Should -Match 'OU=Lyon'
            Get-TestLog "$Logs/fabrikam" | Should -Not -Match 'contoso'
        }

        It 'Does not write to the audit log of a domain that has it off, when the other has it on' {
            $Logs = Join-Path $TestDrive "logs-$([guid]::NewGuid())"
            $null = New-Item -ItemType Directory -Path $Logs
            Set-TestFile "@{ Audit = @{ Path = '$Logs/contoso'; Enabled = `$false } }"
            Set-TestFile "@{ Audit = @{ Path = '$Logs/fabrikam' } }" -Domain 'fabrikam.com'
            Use-TestConfiguration $First
            Use-TestConfiguration $Second
            Write-TestChange $First 'OU=Paris,DC=contoso,DC=com'
            Get-TestLog $Logs | Should -BeNullOrEmpty
        }

        It 'Keeps the settings of each, and reads nothing again to go back to one' {
            Set-TestFile "@{ Log = @{ Level = 'Error' } }"
            Set-TestFile "@{ Log = @{ Level = 'Verbose' } }" -Domain 'fabrikam.com'
            Use-TestConfiguration $First
            Use-TestConfiguration $Second
            (Get-TestData $First).Log.Level | Should -Be 'Error'
            (Get-TestData $Second).Log.Level | Should -Be 'Verbose'
            (Get-TestData).Log.Level | Should -Be 'Verbose' -Because 'the last one put in use, for the code without a directory'
            $Before = $script:Reads.Count
            Use-TestConfiguration $First
            (Get-TestData).Log.Level | Should -Be 'Error' -Because 'the page of the first domain is shown again'
            $script:Reads.Count | Should -Be $Before

            # Changed by another console: read again with -Force only.
            Set-TestFile "@{ Log = @{ Level = 'Information' } }"
            Use-TestConfiguration $First
            (Get-TestData $First).Log.Level | Should -Be 'Error'
            Use-TestConfiguration $First -Force
            (Get-TestData $First).Log.Level | Should -Be 'Information'
            (Get-TestData $Second).Log.Level | Should -Be 'Verbose'
        }

        It 'Reads the one of a directory nobody has read yet, rather than use that of another domain' {
            Set-TestFile "@{ Log = @{ Level = 'Error' } }"
            Use-TestConfiguration $First
            (Get-TestData $Second).Log.Level | Should -Be 'Warning' -Because 'the default: this domain has no configuration'
            (Get-TestData).Log.Level | Should -Be 'Error' -Because 'the one in use did not change'
        }

        It 'Saves the one of its directory, in the domain of the directory, with what it does not know' {
            Set-TestFile "@{ Log = @{ Level = 'Error' }; AddOns = @{ Ticket = @{ Url = 'https://contoso.com' } } }"
            Set-TestFile "@{ Log = @{ Level = 'Verbose' } }" -Domain 'fabrikam.com'
            Use-TestConfiguration $First
            Use-TestConfiguration $Second
            Mock "Write-${Prefix}AuditEntry" { }
            & "Save-${Prefix}DomainConfiguration" -Directory $First -Values @{ 'Log.Level' = 'Information' }
            $Text = [System.Text.Encoding]::UTF8.GetString($script:Sysvol["dc1.contoso.com|contoso.com\HMAD\$File"])
            $Text | Should -Match 'Information'
            $Text | Should -Match 'Ticket = '
            [System.Text.Encoding]::UTF8.GetString($script:Sysvol["dc1.fabrikam.com|fabrikam.com\HMAD\$File"]) | Should -Be "@{ Log = @{ Level = 'Verbose' } }"
            (Get-TestData $Second).Log.Level | Should -Be 'Verbose'
        }

        It 'Gives what one page saves to the other pages of the same domain controller, not to those of another one' {
            Set-TestFile "@{ Log = @{ Level = 'Error' } }"
            Set-TestFile "@{ Log = @{ Level = 'Error' } }" -Server 'dc2.contoso.com'
            $Page = New-TestDirectory -Prefix $Prefix
            $Elsewhere = New-TestDirectory -Prefix $Prefix -Server 'dc2.contoso.com'
            foreach ($Each in $First, $Page, $Elsewhere) { Use-TestConfiguration $Each }
            Mock "Write-${Prefix}AuditEntry" { }
            & "Save-${Prefix}DomainConfiguration" -Directory $First -Values @{ 'Log.Level' = 'Information' }
            (Get-TestData $Page).Log.Level | Should -Be 'Information'
            (Get-TestData $Elsewhere).Log.Level | Should -Be 'Error' -Because 'SYSVOL is not replicated there yet'
        }

        It 'Keeps what each page has when another one of the same domain controller cannot read it' {
            $Logs = Join-Path $TestDrive "logs-$([guid]::NewGuid())"
            Set-TestFile "@{ Audit = @{ Path = '$Logs' } }"
            Use-TestConfiguration $First
            $Page = New-TestDirectory -Prefix $Prefix
            Mock "Read-${Prefix}SysvolItem" { throw 'smbclient failed: NT_STATUS_IO_TIMEOUT' }
            Use-TestConfiguration $Page 3>$null
            (& "Get-${Prefix}ConfigurationState" -Directory $Page).Problem | Should -BeLike '*NT_STATUS_IO_TIMEOUT*'
            Use-TestConfiguration $First
            (& "Get-${Prefix}ConfigurationState" -Directory $First).Problem | Should -BeNullOrEmpty
            (Get-TestData $First).Audit.Path | Should -Be $Logs -Because 'its changes go to the audit log of the domain'
        }

        It 'Frees the configuration with its directory' {
            # In a function: nothing of this test keeps the directory. In memory: the mocks of SYSVOL
            # would keep it (the calls they had).
            function New-TestReference {
                $Short = if ($Prefix -eq 'PSGPO') { [GPOToolsDirectory]::new('short.contoso.com') } else { [OADUCDirectory]::new('short.contoso.com') }
                Use-TestConfiguration $Short
                [System.WeakReference]::new((& "Get-${Prefix}ConfigurationState" -Directory $Short)), [System.WeakReference]::new($Short)
            }
            $References = New-TestReference
            Use-TestConfiguration $First
            for ($i = 0; $i -lt 20 -and @($References | Where-Object IsAlive).Count; $i++) {
                [System.GC]::Collect()
                [System.GC]::WaitForPendingFinalizers()
            }
            @($References | Where-Object IsAlive).Count | Should -Be 0
        }
    }

    Describe 'What the configuration decides for each domain' {
        BeforeEach {
            $script:Sysvol = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
            $script:Reads = [System.Collections.Generic.List[string]]::new()
            foreach ($Name in 'PSGPO', 'OADUC') { Mock "Read-${Name}SysvolItem" $Read }
        }
        AfterEach {
            Use-PSGPODomainConfiguration -Directory $null
            Use-OADUCDomainConfiguration -Directory $null
        }

        It 'The workflow, the folder of the backups, the label of the approved backups and the new GPOs' {
            $File = 'GroupPolicy.psd1'
            Set-TestFile "@{ Workflow = @{ Enabled = `$true; Approvers = 'GPO-Approvers'; Creators = 'GPO-Creators' }; Backup = @{ Path = '/srv/contoso'; ApprovedLabel = 'Signed' }; NewGpo = @{ Status = 'UserOnly' } }"
            $First = New-TestDirectory -Prefix 'PSGPO'
            $Second = New-TestDirectory -Prefix 'PSGPO' -Domain 'fabrikam.com'
            Use-PSGPODomainConfiguration -Directory $First
            Use-PSGPODomainConfiguration -Directory $Second
            $Workflow = Get-PSGPOWorkflowSetting -Directory $First
            $Workflow.Enabled | Should -BeTrue
            $Workflow.Approvers | Should -Be 'GPO-Approvers'
            (Get-PSGPOWorkflowSetting -Directory $Second).Enabled | Should -BeFalse
            Get-PSGPODefaultBackupPath -Directory $First | Should -Be '/srv/contoso'
            Get-PSGPODefaultBackupPath -Directory $Second | Should -Be (Get-PSGPOLocalBackupPath)
            Get-PSGPOApprovedLabel -Directory $First | Should -Be 'Signed'
            Get-PSGPOApprovedLabel -Directory $Second | Should -Be 'Approved'
        }

        It 'The roles and the DHCP servers' {
            $File = 'Directory.psd1'
            Set-TestFile "@{ Delegation = @{ Roles = @(@{ Name = 'Help desk'; Tasks = @('ResetUserPasswords') }) }; Dhcp = @{ Servers = @(@{ Name = 'dhcp1'; Kind = 'Kea'; Uri = 'http://127.0.0.1:8000/' }) } }"
            $First = New-TestDirectory -Prefix 'OADUC'
            $Second = New-TestDirectory -Prefix 'OADUC' -Domain 'fabrikam.com'
            Use-OADUCDomainConfiguration -Directory $First
            Use-OADUCDomainConfiguration -Directory $Second
            @(Get-OADUCDelegationRoleList -Directory $First).Name | Should -Be 'Help desk'
            @(Get-OADUCDelegationRoleList -Directory $Second).Count | Should -Be 0
            @(Get-OADUCDhcpServerEntry -Directory $First)[0]['Name'] | Should -Be 'dhcp1'
            @(Get-OADUCDhcpServerEntry -Directory $Second).Count | Should -Be 0
        }

        It 'A copy of a directory of a window (its worker, another domain controller) has the one of its domain, not read again' {
            $File = 'Directory.psd1'
            Set-TestFile "@{ Log = @{ Level = 'Error' } }"
            $First = New-TestDirectory -Prefix 'OADUC'
            Use-OADUCDomainConfiguration -Directory $First
            Use-OADUCDomainConfiguration -Directory (New-TestDirectory -Prefix 'OADUC' -Domain 'fabrikam.com')
            $Before = $script:Reads.Count
            $Copy = Copy-OADUCWorkerDirectory -Directory $First
            (Get-OADUCConfigurationData -Directory $Copy).Log.Level | Should -Be 'Error'
            [object]::ReferenceEquals((Get-OADUCConfigurationState -Directory $Copy).Directory, $Copy) | Should -BeTrue
            $script:Reads.Count | Should -Be $Before
        }
    }
}
