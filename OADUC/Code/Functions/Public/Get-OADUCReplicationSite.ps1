function Get-OADUCReplicationSite {
    <#
    .SYNOPSIS
        The sites of the forest, as Active Directory Sites and Services shows them.
    .DESCRIPTION
        The sites of the forest read over LDAP from its configuration partition (CN=Sites), for
        Windows and Samba AD domains alike: for each one its description and location, its subnets,
        its servers, the site links it is in, and what its NTDS Site Settings say (the server that
        computes the connections between sites, the caching of the universal groups). By name.

        Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives
        the changes made since.
    .PARAMETER Name
        Only these sites, by their name (wildcards).
    .PARAMETER Directory
        The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.
    .PARAMETER Server
        Domain controller to read the forest from: its DNS name. By default, the domain of the
        computer.
    .PARAMETER Credential
        Account to read the forest with, instead of the current identity (Kerberos).
    .PARAMETER UseSsl
        LDAPS (port 636): the certificate of the server must be trusted by the system.
    .EXAMPLE
        Get-OADUCReplicationSite | Format-Table Name, Description, Subnets, Servers, SiteLinks
    .EXAMPLE
        Get-OADUCReplicationSite -Name Lyon -Server dc.hardenbox.labo
    .OUTPUTS
        OADUCReplicationSite
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/get-oaducreplicationsite.md
    .LINK
        Get-OADUCReplicationSubnet
    .LINK
        Get-OADUCReplicationSiteLink
    .LINK
        Show-OADUCSitesAndServices
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSite])]
    param(
        [Parameter(Position = 0)]
        [string[]]$Name,

        [Parameter(Mandatory, ParameterSetName = 'Directory')]
        [OADUCDirectory]$Directory,

        [Parameter(ParameterSetName = 'Domain')]
        [string]$Server,

        [Parameter(ParameterSetName = 'Domain')]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'Domain')]
        [switch]$UseSsl
    )

    $Directory = Resolve-OADUCCommandDirectory -Directory $Directory -BoundParameters $PSBoundParameters
    foreach ($site in $Directory.GetReplicationTopology().Sites) {
        if ($Name -and -not @($Name | Where-Object { Test-OADUCNameMatch -Name $site.Name -Pattern $_ }).Count) { continue }
        $site
    }
}
