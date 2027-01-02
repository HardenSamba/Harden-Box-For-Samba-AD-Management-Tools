#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# Move-HMADConfiguration: the configurations of the domain taken out of the former folders of SYSVOL,
# and the domain controller it is done on (Get-HMADTargetDirectory). SYSVOL is a table in memory, one
# for each domain controller.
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
            # The domain controllers, as the configuration of the forest gives them.
            $Topology = [OADUCReplicationTopology]::new()
            $Topology.Servers = foreach ($Name in 'dc1', 'dc2', 'rodc1') {
                [OADUCReplicationServer]@{ Name = $Name.ToUpperInvariant(); DnsHostName = "$Name.contoso.com"; IsDomainController = $true; IsReadOnly = $Name -eq 'rodc1' }
            }
            $Directory.ReplicationTopology = $Topology
            $Directory
        }
        function Set-TestFile { param([string]$Path, [string]$Text, [string]$Server = 'dc1') $script:Sysvol["$Server.contoso.com|contoso.com\$Path"] = [System.Text.Encoding]::UTF8.GetBytes($Text) }
        function Get-TestFile {
            param([string]$Path, [string]$Server = 'dc1')
            $Bytes = $script:Sysvol["$Server.contoso.com|contoso.com\$Path"]
            if ($null -ne $Bytes) { [System.Text.Encoding]::UTF8.GetString($Bytes) }
        }
        $GroupPolicy = "@{ NewGpo = @{ Status = 'UserOnly' } }"
        $DirectoryText = "@{ Log = @{ Level = 'Error' } }"
    }

    Describe 'Move-HMADConfiguration' {
        BeforeEach {
            $script:Sysvol = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
            $script:Calls = [System.Collections.Generic.List[string]]::new()
            $script:Audited = [System.Collections.Generic.List[object]]::new()
            Mock Read-OADUCSysvolItem { $Key = "$($Directory.Server)|$Path"; if ($script:Sysvol.ContainsKey($Key)) { , $script:Sysvol[$Key] } }
            Mock Write-OADUCSysvolItem { $script:Calls.Add("write $($Directory.Server) $Path"); $script:Sysvol["$($Directory.Server)|$Base\$Path"] = $Bytes }
            Mock Remove-OADUCSysvolItem { $script:Calls.Add("delete $($Directory.Server) $Path"); $script:Sysvol.Remove("$($Directory.Server)|$Path") }
            Mock Remove-OADUCSysvolFolder { $script:Calls.Add("rmdir $($Directory.Server) $Path"); $true }
            Mock Write-OADUCAuditEntry { $script:Audited.Add(@{ Action = $Action; Target = $Target; Details = $Details }) }
            Mock Invoke-OADUCAddOnBeforeChange { }
            Mock Get-OADUCDirectory { throw 'The domain of the computer is not for the tests.' }
            $Directory = New-TestDirectory
        }
        AfterAll { Use-OADUCDomainConfiguration -Directory $null }

        It 'Moves both files byte for byte: written, read back, and only then the former one deleted, with its folder' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Set-TestFile 'OADUC\Configuration.psd1' $DirectoryText
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false)
            @($Result | ForEach-Object { "$($_.Name) $($_.State)" }) | Should -Be @('GroupPolicy.psd1 Moved', 'Directory.psd1 Moved')
            $Result[0].PSTypeNames | Should -Contain 'HMAD.ConfigurationMove'
            $Result[0].From | Should -Be '\\dc1.contoso.com\SYSVOL\contoso.com\PSGPOTools\Configuration.psd1'
            $Result[0].To | Should -Be '\\dc1.contoso.com\SYSVOL\contoso.com\HMAD\GroupPolicy.psd1'
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be $GroupPolicy
            Get-TestFile 'HMAD\Directory.psd1' | Should -Be $DirectoryText
            $script:Sysvol.Count | Should -Be 2
            $script:Calls | Should -Be @(
                'write dc1.contoso.com HMAD\GroupPolicy.psd1', 'delete dc1.contoso.com contoso.com\PSGPOTools\Configuration.psd1', 'rmdir dc1.contoso.com contoso.com\PSGPOTools'
                'write dc1.contoso.com HMAD\Directory.psd1', 'delete dc1.contoso.com contoso.com\OADUC\Configuration.psd1', 'rmdir dc1.contoso.com contoso.com\OADUC')
            @($script:Audited | ForEach-Object { "$($_.Action) $($_.Target) $($_.Details.MovedFrom)" })[0] |
                Should -Be 'SaveConfiguration \\dc1.contoso.com\SYSVOL\contoso.com\HMAD\GroupPolicy.psd1 \\dc1.contoso.com\SYSVOL\contoso.com\PSGPOTools\Configuration.psd1'
            $script:Audited.Count | Should -Be 2
            # The configuration in use is read from its new place.
            (Get-OADUCConfigurationState).Path | Should -Be '\\dc1.contoso.com\SYSVOL\contoso.com\HMAD\Directory.psd1'

            # Once more: nothing is left to move.
            $script:Calls.Clear()
            @(Move-HMADConfiguration -Directory $Directory -Confirm:$false | ForEach-Object State) | Should -Be @('AlreadyThere', 'AlreadyThere')
            $script:Calls.Count | Should -Be 0
        }

        It 'Changes nothing with -WhatIf, nor for a domain that has none' {
            @(Move-HMADConfiguration -Directory $Directory -Confirm:$false | ForEach-Object State) | Should -Be @('None', 'None')
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            @(Move-HMADConfiguration -Directory $Directory -WhatIf | ForEach-Object State) | Should -Be @('Skipped', 'None')
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be $GroupPolicy
            $script:Calls.Count | Should -Be 0
            $script:Audited.Count | Should -Be 0
        }

        It 'Overwrites nothing when both files are there and differ, unless -Force; the same content is the former one deleted' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Set-TestFile 'HMAD\GroupPolicy.psd1' '@{ Audit = @{ Enabled = $true } }'
            Set-TestFile 'OADUC\Configuration.psd1' $DirectoryText
            Set-TestFile 'HMAD\Directory.psd1' $DirectoryText
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false)
            @($Result.State) | Should -Be @('Conflict', 'AlreadyThere')
            $Result[0].Message | Should -BeLike '*it is the one in use*-Force*'
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be $GroupPolicy
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be '@{ Audit = @{ Enabled = $true } }'
            Get-TestFile 'OADUC\Configuration.psd1' | Should -BeNullOrEmpty
            $script:Calls | Should -Not -Contain 'write dc1.contoso.com HMAD\Directory.psd1'

            (Move-HMADConfiguration -Directory $Directory -Force -Confirm:$false)[0].State | Should -Be 'Moved'
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be $GroupPolicy
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -BeNullOrEmpty
        }

        It 'Deletes a former file without any setting, which an older console made again, and never puts it over the new one: <Name>' -ForEach @(
            @{ Name = 'the one a console creates'; Text = "# HMAD: configuration of the domain`n@{`n}`n" }
            @{ Name = 'an empty file'; Text = '' }
        ) {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $Text
            Set-TestFile 'HMAD\GroupPolicy.psd1' $GroupPolicy
            (Move-HMADConfiguration -Directory $Directory -Force -Confirm:$false)[0].State | Should -Be 'AlreadyThere'
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be $GroupPolicy
            $script:Calls | Should -Be @('delete dc1.contoso.com contoso.com\PSGPOTools\Configuration.psd1', 'rmdir dc1.contoso.com contoso.com\PSGPOTools')
        }

        It 'Takes a former file it cannot use for what it is, not for an empty one' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' '@{ Workflow = '
            Set-TestFile 'HMAD\GroupPolicy.psd1' $GroupPolicy
            (Move-HMADConfiguration -Directory $Directory -Confirm:$false)[0].State | Should -Be 'Conflict'
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be '@{ Workflow = '
        }

        It 'Takes an empty new file for none, as the consoles do' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Set-TestFile 'HMAD\GroupPolicy.psd1' ''
            (Move-HMADConfiguration -Directory $Directory -Confirm:$false)[0].State | Should -Be 'Moved'
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be $GroupPolicy
        }

        It 'Keeps the former file when what is read back is not what was written, and goes on with the other one' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Set-TestFile 'OADUC\Configuration.psd1' $DirectoryText
            Mock Write-OADUCSysvolItem { $script:Sysvol["$($Directory.Server)|$Base\$Path"] = [byte[]](64) } -ParameterFilter { $Path -eq 'HMAD\GroupPolicy.psd1' }
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable Problems)
            @($Result.State) | Should -Be @('Failed', 'Moved')
            "$Problems" | Should -BeLike '*is not what was written: the former file stays*'
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be $GroupPolicy
        }

        It 'Does not take a file it cannot read for a file that is not there: <Refused>' -ForEach @(
            @{ Refused = 'contoso.com\PSGPOTools\Configuration.psd1' }
            @{ Refused = 'contoso.com\HMAD\GroupPolicy.psd1' }
        ) {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            $script:RefusedPath = $Refused
            Mock Read-OADUCSysvolItem { throw 'smbclient //dc1.contoso.com/SYSVOL failed: NT_STATUS_ACCESS_DENIED' } -ParameterFilter { $Path -eq $script:RefusedPath }
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false -ErrorAction SilentlyContinue)
            $Result[0].State | Should -Be 'Failed'
            $Result[0].Message | Should -BeLike '*NT_STATUS_ACCESS_DENIED*'
            $script:Calls.Count | Should -Be 0
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be $GroupPolicy
        }

        It 'Says when it may not write, or may not delete the former file' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Mock Remove-OADUCSysvolItem { throw 'smbclient //dc1.contoso.com/SYSVOL failed: NT_STATUS_ACCESS_DENIED' }
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false 3>$null)
            $Result[0].State | Should -Be 'Copied'
            $Result[0].Message | Should -BeLike '*the former one is not deleted*NT_STATUS_ACCESS_DENIED*'
            Get-TestFile 'HMAD\GroupPolicy.psd1' | Should -Be $GroupPolicy
            Should -Invoke Remove-OADUCSysvolFolder -Times 0 -Exactly

            $script:Sysvol.Clear()
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Mock Write-OADUCSysvolItem { throw 'smbclient //dc1.contoso.com/SYSVOL failed: NT_STATUS_ACCESS_DENIED' }
            (Move-HMADConfiguration -Directory $Directory -Confirm:$false -ErrorAction SilentlyContinue)[0].State | Should -Be 'Failed'
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be $GroupPolicy
        }

        It 'Does not delete a former file an older console saved meanwhile' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Mock Write-OADUCSysvolItem {
                $script:Sysvol["$($Directory.Server)|$Base\$Path"] = $Bytes
                Set-TestFile 'PSGPOTools\Configuration.psd1' '@{ changed = 1 }'
            }
            (Move-HMADConfiguration -Directory $Directory -Confirm:$false 3>$null)[0].State | Should -Be 'Copied'
            Get-TestFile 'PSGPOTools\Configuration.psd1' | Should -Be '@{ changed = 1 }'
        }

        It 'Works on the PDC emulator, or on the domain controller of -Server' {
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy 'dc2'
            $Read = New-TestDirectory -Server 'dc2.contoso.com'
            $Result = @(Move-HMADConfiguration -Directory $Read -Confirm:$false)
            $Result[0].Server | Should -Be 'dc1.contoso.com' -Because 'the PDC emulator, not the one the domain was read from'
            Get-TestFile 'PSGPOTools\Configuration.psd1' 'dc2' | Should -Be $GroupPolicy

            (Move-HMADConfiguration -Directory $Read -Server ([pscustomobject]@{ HostName = 'dc2.contoso.com'; IsReadOnly = $false }) -Confirm:$false)[0].State | Should -Be 'Moved'
            Get-TestFile 'HMAD\GroupPolicy.psd1' 'dc2' | Should -Be $GroupPolicy
        }

        It 'Has nothing to move for a directory in memory, and refuses a directory that is read only' {
            $Memory = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json')
            @(Move-HMADConfiguration -Directory $Memory -Confirm:$false | ForEach-Object State) | Should -Be @('None', 'None')
            Set-TestFile 'PSGPOTools\Configuration.psd1' $GroupPolicy
            $Directory.IsReadOnly = $true
            $Result = @(Move-HMADConfiguration -Directory $Directory -Confirm:$false -ErrorAction SilentlyContinue)
            $Result[0].State | Should -Be 'Failed'
            $script:Calls.Count | Should -Be 0
        }
    }

    Describe 'The domain controller the files of the domain are written on' {
        It 'Is the PDC emulator by default, the same directory when it was read from it' {
            $Directory = New-TestDirectory
            [object]::ReferenceEquals((Get-HMADTargetDirectory -Directory $Directory), $Directory) | Should -BeTrue
            $Read = New-TestDirectory -Server 'dc2.contoso.com'
            $Target = Get-HMADTargetDirectory -Directory $Read
            $Target.Server | Should -Be 'dc1.contoso.com'
            $Target.Account | Should -Be 'CONTOSO\admin'
            $Target.GetFormPath() | Should -Be '\\dc1.contoso.com\SYSVOL\contoso.com\HMAD\Forms.json'
            $Read.Server | Should -Be 'dc2.contoso.com' -Because 'the directory given is not changed'
        }

        It 'Is the one of -Server: a DNS name, a name of the domain, or an object of Get-ADDomainController' {
            $Directory = New-TestDirectory
            (Get-HMADTargetDirectory -Directory $Directory -Server 'dc2.contoso.com').Server | Should -Be 'dc2.contoso.com'
            (Get-HMADTargetDirectory -Directory $Directory -Server 'DC2').Server | Should -Be 'dc2.contoso.com'
            (Get-HMADTargetDirectory -Directory $Directory -Server ([pscustomobject]@{ HostName = 'dc2.contoso.com' })).Server | Should -Be 'dc2.contoso.com'
            [object]::ReferenceEquals((Get-HMADTargetDirectory -Directory $Directory -Server 'dc1.contoso.com'), $Directory) | Should -BeTrue
            # One the forest does not list yet: the name as it is given.
            (Get-HMADTargetDirectory -Directory $Directory -Server 'dc9').Server | Should -Be 'dc9.contoso.com'
        }

        It 'Refuses a read-only domain controller, what is not a name, and a PDC emulator that is not known' {
            $Directory = New-TestDirectory
            { Get-HMADTargetDirectory -Directory $Directory -Server 'rodc1.contoso.com' } | Should -Throw -ExpectedMessage 'rodc1.contoso.com is a read-only domain controller*'
            { Get-HMADTargetDirectory -Directory $Directory -Server ([pscustomobject]@{ HostName = 'dc2.contoso.com'; IsReadOnly = $true }) } | Should -Throw -ExpectedMessage 'dc2.contoso.com is a read-only domain controller*'
            { Get-HMADTargetDirectory -Directory $Directory -Server 'dc1/SYSVOL" -c "del *' } | Should -Throw -ExpectedMessage '*is not the DNS name of a domain controller.'
            { Get-HMADTargetDirectory -Directory $Directory -Server '10.0.0.1' } | Should -Throw -ExpectedMessage '*is not the DNS name of a domain controller.'
            { Get-HMADTargetDirectory -Directory $Directory -Server ([pscustomobject]@{ Name = 'x' }) } | Should -Throw -ExpectedMessage '-Server takes the DNS name*'
            { Get-HMADTargetDirectory -Directory (New-TestDirectory -PdcEmulator '') } | Should -Throw -ExpectedMessage 'The PDC emulator of contoso.com is not known: give the domain controller with -Server.'
        }

        It 'Is the directory itself when it is in memory' {
            $Memory = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json')
            [object]::ReferenceEquals((Get-HMADTargetDirectory -Directory $Memory -Server 'dc2.contoso.com'), $Memory) | Should -BeTrue
        }
    }

    Describe 'An empty folder of SYSVOL deleted' {
        It 'Uses rmdir of smbclient, which leaves a folder that holds something' -Skip:$IsWindows {
            Mock Assert-OADUCKerberosOnly { }
            Mock Get-Command { [pscustomobject]@{ Source = '/usr/bin/smbclient' } } -ParameterFilter { $Name -eq 'smbclient' }
            $script:Output = ''
            Mock Invoke-OADUCNativeCommand { $script:Arguments = $ArgumentList; @{ ExitCode = $(if ($script:Output) { 1 } else { 0 }); Output = @($script:Output); Error = '' } }
            $Directory = New-TestDirectory
            Remove-OADUCSysvolFolder -Directory $Directory -Share 'SYSVOL' -Path 'contoso.com\PSGPOTools' | Should -BeTrue
            $script:Arguments[-1] | Should -Be 'rmdir "contoso.com\PSGPOTools"'
            $script:Output = 'NT_STATUS_DIRECTORY_NOT_EMPTY removing remote directory file \contoso.com\PSGPOTools'
            Remove-OADUCSysvolFolder -Directory $Directory -Share 'SYSVOL' -Path 'contoso.com\PSGPOTools' | Should -BeFalse
            $script:Output = 'NT_STATUS_ACCESS_DENIED removing remote directory file \contoso.com\PSGPOTools'
            { Remove-OADUCSysvolFolder -Directory $Directory -Share 'SYSVOL' -Path 'contoso.com\PSGPOTools' } | Should -Throw -ExpectedMessage '*NT_STATUS_ACCESS_DENIED*'
        }
    }
}
