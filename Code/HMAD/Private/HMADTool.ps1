<#
    The tools of the window of HMAD (Start-HMAD), one per button of its navigation bar, and the
    page or pages of each one: the consoles of HGPM and OADUC, which their own commands open in a
    window of their own. Their texts are in the language of the interface. A new tool is one more
    entry here.
#>

function Get-HMADTool {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    @{
        Name  = 'Gpo'
        Title = Get-PSGPOText 'Group Policy'
        Tip   = Get-PSGPOText 'The GPOs of the domain, their links, settings, delegation and backups'
        Icon  = 'organization'
        Pages = @(
            @{ Name = 'GpoManager'; Title = Get-PSGPOText 'Group Policy Management'; Command = 'Show-GPOManagerAvalonia' }
            @{ Name = 'WmiFilter'; Title = Get-PSGPOText 'WMI Filter Creator'; Command = 'Show-WmiFilterCreatorAvalonia' }
            @{ Name = 'PolicyAnalyzer'; Title = Get-PSGPOText 'Policy Analyzer'; Command = 'Show-PolicyAnalyzerAvalonia' }
        )
    }
    @{
        Name  = 'Users'
        Title = Get-PSGPOText 'Users and computers'
        Tip   = Get-PSGPOText 'The users, groups, computers and organizational units of the domain, their properties, LAPS'
        Icon  = 'people'
        Pages = @(@{ Name = 'Users'; Command = 'Show-OADUCUsersAndComputers' })
    }
    @{
        Name  = 'Passwords'
        Title = Get-PSGPOText 'Passwords'
        Tip   = Get-PSGPOText 'The fine-grained password policies (PSO) and the ones a user or a group gets'
        Icon  = 'key'
        Pages = @(@{ Name = 'Passwords'; Command = 'Show-OADUCPasswordSettings' })
    }
    @{
        Name  = 'Delegation'
        Title = Get-PSGPOText 'Delegation'
        Tip   = Get-PSGPOText 'The roles of the domain, and what each organizational unit delegates to whom'
        Icon  = 'shield'
        Pages = @(@{ Name = 'Delegation'; Command = 'Show-OADUCDelegation' })
    }
    @{
        Name  = 'Dns'
        Title = Get-PSGPOText 'DNS'
        Tip   = Get-PSGPOText 'The DNS zones of the domain and their records'
        Icon  = 'globe'
        Pages = @(@{ Name = 'Dns'; Command = 'Show-OADUCDnsManager' })
    }
    @{
        Name  = 'Dhcp'
        Title = Get-PSGPOText 'DHCP'
        Tip   = Get-PSGPOText 'The DHCP servers of the domain, their scopes, reservations, options and leases'
        Icon  = 'server'
        Pages = @(@{ Name = 'Dhcp'; Command = 'Show-OADUCDhcpManager' })
    }
    @{
        Name  = 'Sites'
        Title = Get-PSGPOText 'Sites and services'
        Tip   = Get-PSGPOText 'The sites of the forest, their subnets, their links and the replication between them'
        Icon  = 'location'
        Pages = @(@{ Name = 'Sites'; Command = 'Show-OADUCSitesAndServices' })
    }
    @{
        Name  = 'Editor'
        Title = Get-PSGPOText 'AD Editor'
        Tip   = Get-PSGPOText 'Every object and attribute of the directory, as ADSI Edit shows them'
        Icon  = 'code'
        Pages = @(@{ Name = 'Editor'; Command = 'Show-OADUCDirectoryEditor' })
    }
    @{
        Name  = 'Audit'
        Title = Get-PSGPOText 'Audit Log'
        Tip   = Get-PSGPOText 'What the consoles and the commands changed in the domain: who, when, from where'
        Icon  = 'book'
        Pages = @(
            @{ Name = 'DirectoryAudit'; Title = Get-PSGPOText 'Directory'; Command = 'Show-OADUCAuditLog' }
            @{ Name = 'GpoAudit'; Title = Get-PSGPOText 'Group Policy'; Command = 'Show-AuditLogAvalonia' }
        )
    }
    @{
        Name  = 'Configuration'
        Title = Get-PSGPOText 'Configuration'
        Tip   = Get-PSGPOText 'The settings of HMAD for the domain, kept in its SYSVOL'
        Icon  = 'settings'
        Pages = @(@{ Name = 'Configuration'; Command = 'Show-OADUCConfiguration' })
    }
}
