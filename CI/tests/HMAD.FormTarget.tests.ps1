#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The domain controller Import-HMADForm, Remove-HMADForm and Export-HMADForm work on: the PDC emulator,
# or the one of -Server, and never another one by itself. SYSVOL is a table in memory, one for each
# domain controller.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeAll {
        function New-TestDirectory {
            param([string]$Server = 'dc1.contoso.com', [string]$PdcEmulator = 'dc1.contoso.com')
            $Directory = [OADUCLdapDirectory]::new('contoso.com', 'DC=contoso,DC=com', $Server, 'Samba AD')
            $Directory.PdcEmulator = $PdcEmulator
            $Directory.Account = 'CONTOSO\admin'
            $Directory.IsDomainAdministrator = $true
            $Topology = [OADUCReplicationTopology]::new()
            $Topology.Servers = foreach ($Name in 'dc1', 'dc2', 'dc3', 'rodc1') {
                [OADUCReplicationServer]@{ Name = $Name.ToUpperInvariant(); DnsHostName = "$Name.contoso.com"; IsDomainController = $true; IsReadOnly = $Name -eq 'rodc1' }
            }
            $Directory.ReplicationTopology = $Topology
            $Directory
        }
        # The domain controllers that have a Forms.json.
        function Get-TestServer { @($script:Sysvol.Keys | ForEach-Object { ($_ -split '\.')[0] } | Sort-Object) }
        function Set-TestForm { param([string]$Server, [string]$Text = '{ "version": 1, "forms": {} }') $script:Sysvol["$Server.contoso.com|contoso.com\HMAD\Forms.json"] = [System.Text.Encoding]::UTF8.GetBytes($Text) }
        $script:FormFile = Join-Path $TestDrive 'Forms.json'
        '{ "version": 1, "forms": { "NewUser": { "fields": [ { "field": "givenName", "label": "Name" } ] } } }' | Set-Content -LiteralPath $script:FormFile
    }

    Describe 'The domain controller of the commands on Forms.json' {
        BeforeEach {
            $script:Sysvol = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
            # The domain controllers that do not answer, and those asked.
            $script:Silent = @()
            $script:Probed = [System.Collections.Generic.List[string]]::new()
            $script:Audited = [System.Collections.Generic.List[string]]::new()
            Mock Select-HMADListeningServer { foreach ($Each in $Name) { $script:Probed.Add("${Each}:$Port"); if ($Each -notin $script:Silent) { return $Each } } }
            Mock Read-OADUCSysvolItem {
                if ($Directory.Server -in $script:Silent) { throw "smbclient //$($Directory.Server)/SYSVOL failed: NT_STATUS_HOST_UNREACHABLE" }
                $Key = "$($Directory.Server)|$Path"
                if ($script:Sysvol.ContainsKey($Key)) { , $script:Sysvol[$Key] }
            }
            Mock Write-OADUCSysvolItem { $script:Sysvol["$($Directory.Server)|$Base\$Path"] = $Bytes }
            Mock Remove-OADUCSysvolItem { $script:Sysvol.Remove("$($Directory.Server)|$Path") }
            Mock Write-OADUCAuditEntry { $script:Audited.Add("$Action $Target") }
            Mock Invoke-OADUCAddOnBeforeChange { }
            Mock Get-OADUCDirectory { $script:Asked = $Server; New-TestDirectory -Server $(if ($Server) { $Server } else { 'dc1.contoso.com' }) }
        }
        AfterAll { Use-OADUCDomainConfiguration -Directory $null }

        It 'Import-HMADForm writes on the PDC emulator, whatever the one the directory was read from, and says what the others have' {
            Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Confirm:$false -WarningVariable Said -WarningAction SilentlyContinue
            Get-TestServer | Should -Be 'dc1'
            $script:Audited | Should -Be 'SaveForms \\dc1.contoso.com\SYSVOL\contoso.com\HMAD\Forms.json'
            "$Said" | Should -BeLike '\\dc1.contoso.com\SYSVOL\contoso.com\HMAD\Forms.json is changed on dc1.contoso.com only*once SYSVOL is replicated*'
        }

        It 'Import-HMADForm needs no -Directory: the domain of the computer, on its PDC emulator' {
            Import-HMADForm -Path $script:FormFile -Confirm:$false -WarningVariable Said
            Get-TestServer | Should -Be 'dc1'
            $script:Asked | Should -BeNullOrEmpty
            $Said | Should -BeNullOrEmpty -Because 'the consoles read the PDC emulator'
        }

        It 'Import-HMADForm -Server writes on this one only: <Case>' -ForEach @(
            @{ Case = 'a name'; Given = 'dc2.contoso.com' }
            @{ Case = 'an object of Get-ADDomainController'; Given = [pscustomobject]@{ HostName = 'dc2.contoso.com'; IsReadOnly = $false } }
        ) {
            Import-HMADForm -Path $script:FormFile -Server $Given -Confirm:$false -WarningVariable Said -WarningAction SilentlyContinue
            $script:Asked | Should -Be 'dc2.contoso.com' -Because 'the domain of -Server, which may not be the one of the computer'
            Get-TestServer | Should -Be 'dc2'
            "$Said" | Should -BeLike '*on dc2.contoso.com only*' -Because 'the consoles read the PDC emulator'

            $script:Sysvol.Clear()
            Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory) -Server $Given -Confirm:$false -WarningAction SilentlyContinue
            Get-TestServer | Should -Be 'dc2'
        }

        It 'Import-HMADForm writes nothing, on any domain controller, when the PDC emulator does not answer, and names -Server' {
            $script:Silent = 'dc1.contoso.com'
            { Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Confirm:$false } |
                Should -Throw -ExpectedMessage '*dc1.contoso.com, the PDC emulator of contoso.com, cannot be read: it does not answer on the port 445. Nothing is written. Give another domain controller with -Server, for example -Server dc2.contoso.com.'
            $script:Probed | Should -Be 'dc1.contoso.com:445'
            # The one the directory was read from, which does not answer any more.
            { Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory) -Confirm:$false } | Should -Throw -ExpectedMessage '*NT_STATUS_HOST_UNREACHABLE. Nothing is written. Give another domain controller with -Server.'
            $script:Sysvol.Count | Should -Be 0
            # What the error says to do works.
            Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Server 'dc2.contoso.com' -Confirm:$false -WarningAction SilentlyContinue
            Get-TestServer | Should -Be 'dc2'
        }

        It 'Import-HMADForm shows the path it writes' {
            $Shown = & { Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory -Server 'dc2.contoso.com') -WhatIf } *>&1
            $script:Sysvol.Count | Should -Be 0
            $Shown | Should -BeNullOrEmpty -Because '-WhatIf writes on the host'
            $Transcript = Join-Path $TestDrive "whatif-$([guid]::NewGuid()).txt"
            $null = Start-Transcript -LiteralPath $Transcript
            try { Import-HMADForm -Path $script:FormFile -Directory (New-TestDirectory -Server 'dc2.contoso.com') -WhatIf } finally { $null = Stop-Transcript }
            Get-Content -LiteralPath $Transcript -Raw | Should -BeLike '*\\dc1.contoso.com\SYSVOL\contoso.com\HMAD\Forms.json*'
        }

        It 'Refuses a read-only domain controller and an address, before anything is read' {
            { Import-HMADForm -Path $script:FormFile -Server 'rodc1.contoso.com' -Confirm:$false } | Should -Throw -ExpectedMessage 'rodc1.contoso.com is a read-only domain controller*'
            $script:Asked = 'nothing'
            { Import-HMADForm -Path $script:FormFile -Server ([pscustomobject]@{ HostName = 'rodc9.contoso.com'; IsReadOnly = $true }) -Confirm:$false } | Should -Throw -ExpectedMessage 'rodc9.contoso.com is a read-only*'
            { Remove-HMADForm -Server '10.0.0.1' -Confirm:$false } | Should -Throw -ExpectedMessage "'10.0.0.1' is not the DNS name of a domain controller."
            $script:Asked | Should -Be 'nothing'
            $script:Sysvol.Count | Should -Be 0
        }

        It 'Remove-HMADForm removes it on the PDC emulator, or on the one of -Server' {
            'dc1', 'dc2', 'dc3' | ForEach-Object { Set-TestForm $_ }
            Remove-HMADForm -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Confirm:$false -WarningVariable Said -WarningAction SilentlyContinue
            Get-TestServer | Should -Be @('dc2', 'dc3')
            "$Said" | Should -BeLike '*on dc1.contoso.com only*'
            Remove-HMADForm -Server 'dc3.contoso.com' -Confirm:$false -WarningAction SilentlyContinue
            Get-TestServer | Should -Be 'dc2'
            # There is none on the PDC emulator any more.
            $script:Audited.Clear()
            Remove-HMADForm -Confirm:$false
            $script:Audited.Count | Should -Be 0
            $script:Silent = 'dc1.contoso.com'
            { Remove-HMADForm -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Confirm:$false } | Should -Throw -ExpectedMessage '*Nothing is removed. Give another domain controller with -Server*'
            Get-TestServer | Should -Be 'dc2'
        }

        It 'Export-HMADForm saves the one of the PDC emulator, or of -Server' {
            Set-TestForm 'dc1' '{ "version": 1, "forms": {}, "//": "dc1" }'
            Set-TestForm 'dc2' '{ "version": 1, "forms": {}, "//": "dc2" }'
            $Path = Join-Path $TestDrive 'Saved.json'
            $null = Export-HMADForm -Directory (New-TestDirectory -Server 'dc2.contoso.com') -Path $Path -Force
            Get-Content -LiteralPath $Path -Raw | Should -BeLike '*dc1*' -Because 'the one Import-HMADForm would replace'
            $null = Export-HMADForm -Directory (New-TestDirectory) -Server 'dc2.contoso.com' -Path $Path -Force
            Get-Content -LiteralPath $Path -Raw | Should -BeLike '*dc2*'
            $null = Export-HMADForm -Server 'dc2.contoso.com' -Path $Path -Force
            Get-Content -LiteralPath $Path -Raw | Should -BeLike '*dc2*'
            { Export-HMADForm -Server 'dc3.contoso.com' -Path $Path -Force } | Should -Throw -ExpectedMessage '*has no Forms.json (\\dc3.contoso.com\SYSVOL\contoso.com\HMAD\Forms.json)*'
            { Export-HMADForm -Name NewUser -Server 'dc2.contoso.com' -Path $Path -Force } | Should -Throw
        }

        It 'Move-HMADConfiguration -Server needs no domain of the computer' {
            $script:Sysvol['dc2.contoso.com|contoso.com\OADUC\Configuration.psd1'] = [System.Text.Encoding]::UTF8.GetBytes("@{ Log = @{ Level = 'Error' } }")
            Mock Remove-OADUCSysvolFolder { $true }
            $Result = @(Move-HMADConfiguration -Server 'dc2.contoso.com' -Confirm:$false)
            $script:Asked | Should -Be 'dc2.contoso.com'
            @($Result.State) | Should -Be @('None', 'Moved')
            @($script:Sysvol.Keys) | Should -Be 'dc2.contoso.com|contoso.com\HMAD\Directory.psd1'
        }
    }
}
