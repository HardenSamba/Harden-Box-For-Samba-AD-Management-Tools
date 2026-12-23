function Get-OADUCReplicationSiteLink {
    <#
    .SYNOPSIS
        The site links of the forest, as Active Directory Sites and Services shows them.
    .DESCRIPTION
        The site links of the forest read over LDAP from the inter-site transports of its
        configuration partition: the sites each one joins, its cost, how often it replicates
        (minutes), when (its schedule, in UTC; none: always) and whether the change notification is
        on. By transport, then by name.

        Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives
        the changes made since.
    .PARAMETER Name
        Only these site links, by their name (wildcards).
    .PARAMETER Site
        Only the site links of these sites, by their name (wildcards).
    .PARAMETER Transport
        Only the site links of this transport: IP or SMTP.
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
        Get-OADUCReplicationSiteLink | Format-Table Name, Sites, Cost, ReplicationInterval, Schedule
    .EXAMPLE
        Get-OADUCReplicationSiteLink -Site Lyon
    .OUTPUTS
        OADUCReplicationSiteLink
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/get-oaducreplicationsitelink.md
    .LINK
        Get-OADUCReplicationSite
    .LINK
        Get-OADUCReplicationSiteLinkBridge
    .LINK
        Show-OADUCSitesAndServices
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSiteLink])]
    param(
        [Parameter(Position = 0)]
        [string[]]$Name,

        [string[]]$Site,

        [ValidateSet('IP', 'SMTP')]
        [string]$Transport,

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
    foreach ($link in $Directory.GetReplicationTopology().SiteLinks) {
        if ($Name -and -not @($Name | Where-Object { Test-OADUCNameMatch -Name $link.Name -Pattern $_ }).Count) { continue }
        if ($Transport -and $link.Transport -ne $Transport) { continue }
        if ($Site -and -not @($Site | Where-Object { $pattern = $_; @($link.Sites | Where-Object { Test-OADUCNameMatch -Name $_ -Pattern $pattern }).Count }).Count) { continue }
        $link
    }
}
