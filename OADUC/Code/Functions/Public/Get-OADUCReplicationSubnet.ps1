function Get-OADUCReplicationSubnet {
    <#
    .SYNOPSIS
        The subnets of the forest and their sites, as Active Directory Sites and Services shows them.
    .DESCRIPTION
        The subnets of the forest read over LDAP from CN=Subnets,CN=Sites of its configuration
        partition: the networks (10.1.0.0/16, 2001:db8::/48) whose computers belong to a site,
        their site, description and location. IPv4 first, then by address.

        Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives
        the changes made since.
    .PARAMETER Name
        Only these subnets, by their name (wildcards: 10.1.*).
    .PARAMETER Site
        Only the subnets of these sites, by their name (wildcards).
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
        Get-OADUCReplicationSubnet | Format-Table Name, Site, Location, Description
    .EXAMPLE
        Get-OADUCReplicationSubnet -Site Paris
    .OUTPUTS
        OADUCReplicationSubnet
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/get-oaducreplicationsubnet.md
    .LINK
        Get-OADUCReplicationSite
    .LINK
        Show-OADUCSitesAndServices
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSubnet])]
    param(
        [Parameter(Position = 0)]
        [string[]]$Name,

        [string[]]$Site,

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
    foreach ($subnet in $Directory.GetReplicationTopology().Subnets) {
        if ($Name -and -not @($Name | Where-Object { Test-OADUCNameMatch -Name $subnet.Name -Pattern $_ }).Count) { continue }
        if ($Site -and -not @($Site | Where-Object { Test-OADUCNameMatch -Name $subnet.Site -Pattern $_ }).Count) { continue }
        $subnet
    }
}
