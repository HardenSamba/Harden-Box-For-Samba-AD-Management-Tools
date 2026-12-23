function Get-OADUCReplicationSiteLinkBridge {
    <#
    .SYNOPSIS
        The site link bridges of the forest, as Active Directory Sites and Services shows them.
    .DESCRIPTION
        The site link bridges of the forest read over LDAP from the inter-site transports of its
        configuration partition: the site links of a transport whose costs add up. They matter when
        the transport does not bridge all its site links (Get-OADUCReplicationTransport).

        Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives
        the changes made since.
    .PARAMETER Name
        Only these bridges, by their name (wildcards).
    .PARAMETER Transport
        Only the bridges of this transport: IP or SMTP.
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
        Get-OADUCReplicationSiteLinkBridge | Format-Table Name, Transport, SiteLinks
    .OUTPUTS
        OADUCReplicationSiteLinkBridge
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/get-oaducreplicationsitelinkbridge.md
    .LINK
        Get-OADUCReplicationSiteLink
    .LINK
        Get-OADUCReplicationTransport
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSiteLinkBridge])]
    param(
        [Parameter(Position = 0)]
        [string[]]$Name,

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
    foreach ($bridge in $Directory.GetReplicationTopology().SiteLinkBridges) {
        if ($Name -and -not @($Name | Where-Object { Test-OADUCNameMatch -Name $bridge.Name -Pattern $_ }).Count) { continue }
        if ($Transport -and $bridge.Transport -ne $Transport) { continue }
        $bridge
    }
}
