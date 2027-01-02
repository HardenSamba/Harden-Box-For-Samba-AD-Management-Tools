function Show-OADUCSitesAndServices {
    <#
    .SYNOPSIS
        Opens the console of the sites of a forest, as Active Directory Sites and Services, on
        Windows and Linux.
    .DESCRIPTION
        The topology of the replication of the forest, read over LDAP from CN=Sites of its
        configuration partition for Windows and Samba AD forests alike: the tree (Sites, its
        Inter-Site Transports IP and SMTP, its Subnets, each site, its Servers, each server and its
        NTDS Settings) and the list of the node selected (the sites, the site links and bridges of a
        transport with their sites, cost and interval, the subnets and their site, the servers of a
        site, the connections of a domain controller with the server they replicate from and their
        schedule; a double-click on a folder, a site, a transport or a server opens it). The schedules
        are in UTC, as the directory keeps them.

        Refresh (F5) reads the forest again. When the computer is in no domain and neither -Server
        nor -DomainName is given, the sample domain of HMAD is shown, as a demonstration.

        Hosted on Avalonia UI under PowerShell 7.4+, as Start-HMAD; the call blocks until the
        window is closed.
    .PARAMETER Server
        Domain controller to read the forest from: its DNS name. By default, the domain of the
        computer.
    .PARAMETER DomainName
        Domain to open, by its DNS name: one this computer may not be in. Its domain controllers are found
        in the DNS, the PDC emulator first (see Get-OADUCDirectory).
    .PARAMETER Credential
        Account to read the forest with, instead of the current identity (Kerberos).
    .PARAMETER UseSsl
        LDAPS (port 636): the certificate of the server must be trusted by the system.
    .PARAMETER Directory
        The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.
    .PARAMETER Site
        A site to open on, by its name.
    .PARAMETER Language
        Language of the interface: en-US, or a language of Resources/Strings (fr-FR); by default the
        language of the session, English when the module has no translation for it.
    .EXAMPLE
        Show-OADUCSitesAndServices
    .EXAMPLE
        # Linux, Samba AD: a Kerberos ticket first
        kinit administrator@HARDENBOX.LABO
        Show-OADUCSitesAndServices -Server dc.hardenbox.labo -Site Default-First-Site-Name
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/show-oaducsitesandservices.md
    .LINK
        Get-OADUCReplicationSite
    .LINK
        Get-OADUCReplicationSiteLink
    .LINK
        Start-HMAD
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'The name of the console of Windows: Sites and Services')]
    param(
        [Parameter(ParameterSetName = 'Domain')]
        [string]$Server,

        [Parameter(ParameterSetName = 'Domain')]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'Domain')]
        [switch]$UseSsl,

        [Parameter(Mandatory, ParameterSetName = 'Directory')]
        [OADUCDirectory]$Directory,

        [string]$Site,

        [string]$Language = [cultureinfo]::CurrentUICulture.Name,

        [Parameter(ParameterSetName = 'Domain')]
        [string]$DomainName
    )

    $Language = Set-OADUCLanguage -Language $Language
    $parameters = @{}
    foreach ($name in 'Server', 'DomainName', 'Credential', 'UseSsl') { if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] } }
    $window = @{ Language = $Language; DomainParameters = $parameters }
    if ($Site) { $window.Site = $Site }
    if ($Directory) {
        $window.Directory = $Directory
    } elseif ($Server -or $DomainName -or (Get-OADUCPlatform).DomainName) {
        try {
            $window.Directory = Get-OADUCDirectory @parameters -ErrorAction Stop
        } catch {
            $window.DirectoryError = $_.Exception.GetBaseException().Message
        }
    } else {
        # No domain: the sample of HMAD, as a demonstration.
        $sample = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot 'OADUC' 'Samples' 'Directory.sample.json')
        $sample.IsDemonstration = $true
        $window.Directory = $sample
    }
    Open-HMADConsole -Name 'Start-OADUCSitesWindow' -Parameter $window
}
