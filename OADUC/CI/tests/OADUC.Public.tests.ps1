#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The module as it is published: its manifest, the commands it exports, those that write support
# -WhatIf and -Confirm, and the help of each command.
BeforeAll {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
    # The help of a command of the module. Get-Help reads the whole file of a function each time, about
    # two seconds for a command of a module built in one file: the function is defined again, alone,
    # in the module.
    function Get-TestHelp {
        param([string]$Name)
        & (Get-Module HMAD) {
            param($CommandName, $Definition)
            . ([scriptblock]::Create($Definition))
            Get-Help -Name $CommandName -Full
        } $Name (Get-Command -Name "HMAD\$Name").ScriptBlock.Ast.Extent.Text
    }
}

Describe 'Module manifest' {
    It 'Targets PowerShell 7.4+ Core' {
        $Manifest = Test-ModuleManifest -Path $ModuleManifest
        $Manifest.PowerShellVersion | Should -Be ([version]'7.4')
        $Manifest.CompatiblePSEditions | Should -Be @('Core')
    }

    It 'Exports every command of OADUC, by its name' {
        # What HMAD exports in all: HMAD.Module.tests.ps1. Start-OADUC is an alias of Start-HMAD.
        $Exported = @((Get-Module HMAD).ExportedCommands.Keys)
        $Expected = @('Add-OADUCDhcpAuthorizedServer', 'Add-OADUCDhcpClass', 'Add-OADUCDhcpOptionDefinition', 'Add-OADUCDhcpReservation', 'Add-OADUCDnsRecord', 'Add-OADUCFineGrainedPasswordPolicySubject', 'Add-OADUCGroupMember', 'Add-OADUCObjectPermission', 'Convert-OADUCDnsZone', 'Disable-OADUCAccount', 'Disable-OADUCObjectInheritance', 'Enable-OADUCAccount', 'Enable-OADUCObjectInheritance', 'Find-OADUCObject', 'Get-OADUCAddOnConfiguration', 'Get-OADUCAuditLog', 'Get-OADUCConfiguration', 'Get-OADUCDefaultPasswordPolicy', 'Get-OADUCDelegation', 'Get-OADUCDelegationRole', 'Get-OADUCDelegationTask', 'Get-OADUCDhcpAuthorizedServer', 'Get-OADUCDhcpClass', 'Get-OADUCDhcpLease', 'Get-OADUCDhcpOption', 'Get-OADUCDhcpOptionDefinition', 'Get-OADUCDhcpPolicy', 'Get-OADUCDhcpReservation', 'Get-OADUCDhcpScope', 'Get-OADUCDhcpServer', 'Get-OADUCDirectory', 'Get-OADUCDirectoryEntry', 'Get-OADUCDnsRecord', 'Get-OADUCDnsZone', 'Get-OADUCFineGrainedPasswordPolicy', 'Get-OADUCInterfaceLanguage', 'Get-OADUCLapsPassword', 'Get-OADUCObject', 'Get-OADUCObjectPermission', 'Get-OADUCObjectProperty', 'Get-OADUCObjectSecurity', 'Get-OADUCReplicationConnection', 'Get-OADUCReplicationServer', 'Get-OADUCReplicationSite', 'Get-OADUCReplicationSiteLink', 'Get-OADUCReplicationSiteLinkBridge', 'Get-OADUCReplicationSubnet', 'Get-OADUCReplicationTransport', 'Get-OADUCResultantPasswordPolicy', 'Get-OADUCRoleAssignment', 'Grant-OADUCDelegation', 'Import-OADUCAuditLog', 'Import-OADUCDirectory', 'Initialize-OADUCAuditShare', 'Invoke-OADUCAuditRetention', 'Move-OADUCDnsZone', 'Move-OADUCObject', 'Move-OADUCReplicationServer', 'New-OADUCComputer', 'New-OADUCContact', 'New-OADUCDelegationRole', 'New-OADUCDhcpPolicy', 'New-OADUCDhcpScope', 'New-OADUCDnsZone', 'New-OADUCFineGrainedPasswordPolicy', 'New-OADUCGroup', 'New-OADUCOrganizationalUnit', 'New-OADUCPassword', 'New-OADUCReplicationConnection', 'New-OADUCReplicationSite', 'New-OADUCReplicationSiteLink', 'New-OADUCReplicationSiteLinkBridge', 'New-OADUCReplicationSubnet', 'New-OADUCUser', 'Register-OADUCAddOn', 'Register-OADUCDhcpServer', 'Register-OADUCEventSource', 'Remove-OADUCDelegationRole', 'Remove-OADUCDhcpAuthorizedServer', 'Remove-OADUCDhcpClass', 'Remove-OADUCDhcpLease', 'Remove-OADUCDhcpOption', 'Remove-OADUCDhcpOptionDefinition', 'Remove-OADUCDhcpPolicy', 'Remove-OADUCDhcpReservation', 'Remove-OADUCDhcpScope', 'Remove-OADUCDnsRecord', 'Remove-OADUCDnsZone', 'Remove-OADUCFineGrainedPasswordPolicy', 'Remove-OADUCFineGrainedPasswordPolicySubject', 'Remove-OADUCGroupMember', 'Remove-OADUCObject', 'Remove-OADUCObjectPermission', 'Remove-OADUCReplicationConnection', 'Remove-OADUCReplicationSite', 'Remove-OADUCReplicationSiteLink', 'Remove-OADUCReplicationSiteLinkBridge', 'Remove-OADUCReplicationSubnet', 'Rename-OADUCObject', 'Repair-OADUCDnsPartition', 'Revoke-OADUCDelegation', 'Save-OADUCAddOnConfiguration', 'Set-OADUCAccountPassword', 'Set-OADUCDelegationRole', 'Set-OADUCDhcpClass', 'Set-OADUCDhcpOption', 'Set-OADUCDhcpOptionDefinition', 'Set-OADUCDhcpPolicy', 'Set-OADUCDhcpReservation', 'Set-OADUCDhcpScope', 'Set-OADUCDnsRecord', 'Set-OADUCDnsZone', 'Set-OADUCFineGrainedPasswordPolicy', 'Set-OADUCLapsPasswordExpiration', 'Set-OADUCObject', 'Set-OADUCObjectOwner', 'Set-OADUCReplicationConnection', 'Set-OADUCReplicationServer', 'Set-OADUCReplicationSite', 'Set-OADUCReplicationSiteLink', 'Set-OADUCReplicationSiteLinkBridge', 'Set-OADUCReplicationSubnet', 'Set-OADUCReplicationTransport', 'Show-OADUCAuditLog', 'Show-OADUCConfiguration', 'Show-OADUCDelegation', 'Show-OADUCDhcpManager', 'Show-OADUCDirectoryEditor', 'Show-OADUCDnsManager', 'Show-OADUCPasswordSettings', 'Show-OADUCSitesAndServices', 'Show-OADUCUsersAndComputers', 'Start-OADUC', 'Sync-OADUCReplication', 'Test-OADUCUpdate', 'Unlock-OADUCAccount', 'Unregister-OADUCDhcpServer')
        @($Expected | Where-Object { $_ -notin $Exported }) | Should -BeNullOrEmpty
        @($Exported | Where-Object { $_ -match 'OADUC' -and $_ -notin $Expected }) | Should -BeNullOrEmpty
    }
}

Describe 'Commands that write' {
    It '<Command> supports -WhatIf and -Confirm' -ForEach @(
        (Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1')).FunctionsToExport | Where-Object { $_ -match 'OADUC' } |
            Where-Object { $_ -match '^(New|Set|Remove|Restore|Save|Add|Move|Reset|Enable|Disable|Unlock|Initialize)-' -or $_ -in 'Import-OADUCAuditLog', 'Invoke-OADUCAuditRetention' } |
            # New-OADUCPassword generates a text: it writes nothing.
            Where-Object { $_ -ne 'New-OADUCPassword' } | ForEach-Object { @{ Command = $_ } }
    ) {
        (Get-Command $Command).Parameters.Keys | Should -Contain 'WhatIf'
        (Get-Command $Command).Parameters.Keys | Should -Contain 'Confirm'
    }
}

Describe 'Help of the commands' {
    It '<Command> has a synopsis, an example and the help of each of its parameters' -ForEach @(
        # At discovery: the module is imported after it.
        (Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1')).FunctionsToExport | Where-Object { $_ -match 'OADUC' } | ForEach-Object { @{ Command = $_ } }
    ) {
        $Help = Get-TestHelp -Name $Command
        "$($Help.Synopsis)".Trim() | Should -Not -BeLike "$Command*" -Because 'a command without help shows its syntax as synopsis'
        @($Help.Examples.Example).Count | Should -BeGreaterThan 0
        $Common = [System.Management.Automation.Cmdlet]::CommonParameters + [System.Management.Automation.Cmdlet]::OptionalCommonParameters
        foreach ($Parameter in (Get-Command $Command).Parameters.Keys | Where-Object { $_ -notin $Common }) {
            $Text = @($Help.Parameters.Parameter | Where-Object Name -EQ $Parameter)[0].Description.Text
            "$Text".Trim() | Should -Not -BeNullOrEmpty -Because "-$Parameter of $Command is described"
        }
    }

    It '<Command> opens its page of the documentation site with Get-Help -Online' -ForEach @(
        (Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1')).FunctionsToExport | Where-Object { $_ -match 'OADUC' } | ForEach-Object { @{ Command = $_ } }
    ) {
        # Get-Help -Online opens the first link of the help.
        @((Get-TestHelp -Name $Command).relatedLinks.navigationLink)[0].uri | Should -Be "https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/$($Command.ToLowerInvariant()).md"
    }

    It 'Has the page of each command on the documentation site, as its help is, in its menu and its table' {
        $Generated = Join-Path $TestDrive 'pages'
        $Script = Join-Path $PSScriptRoot '..' 'Update-CommandReference.ps1'
        # In another session: the script imports the module again.
        $null = pwsh -NoProfile -NonInteractive -File $Script -OutputPath $Generated
        $LASTEXITCODE | Should -Be 0
        $Commands = @((Get-Module HMAD).ExportedFunctions.Keys | Where-Object { $_ -match 'OADUC' })
        foreach ($Language in 'en', 'fr') {
            $Pages = Join-Path $PSScriptRoot '..' '..' 'docs' $Language 'reference' 'commands'
            @(Get-ChildItem -LiteralPath $Pages -Filter '*.md').Count | Should -Be $Commands.Count
            $Menu = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..' '..' $(if ($Language -eq 'en') { 'zensical.toml' } else { 'zensical.fr.toml' }))
            $Table = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..' '..' 'docs' $Language 'reference' 'commands.md')
            foreach ($Command in $Commands) {
                $Page = "$($Command.ToLowerInvariant()).md"
                ((Get-Content -Raw -LiteralPath (Join-Path $Pages $Page)) -replace "`r") | Should -Be ((Get-Content -Raw -LiteralPath (Join-Path $Generated $Language $Page)) -replace "`r") -Because "the page of $Command is its help: run CI/Update-CommandReference.ps1 after a change of the help"
                $Menu | Should -BeLike "*""reference/commands/$Page""*"
                $Table.Contains("[``$Command``](commands/$Page)") | Should -BeTrue -Because "the table links $Command to its page"
            }
        }
    }
}
