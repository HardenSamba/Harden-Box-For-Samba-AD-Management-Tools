function Show-OADUCDirectoryEditor {
    <#
    .SYNOPSIS
        Opens the Directory Editor, the equivalent of ADSI Edit, on Windows and Linux.
    .DESCRIPTION
        Every entry of the forest over LDAP, for Windows and Samba AD forests alike: the tree of
        its naming contexts (the domain, Configuration, Schema, the application partitions such as
        DomainDnsZones), the children of an entry read when it is opened, and the list of the
        children of the entry selected (Name, Class, Distinguished Name). Properties gives the
        Attribute Editor and the Security of an entry, as the properties of an object.

        The editor opens read only: Allow changes in its header unlocks it for the session. The
        schema is never written. Refresh (F5) reads the forest again. When the computer is in no
        domain and neither -Server nor -DomainName is given, the sample domain of HMAD is shown, as
        a demonstration.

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
    .PARAMETER Path
        An entry to open on, by its distinguished name.
    .PARAMETER Language
        Language of the interface: en-US, or a language of Resources/Strings (fr-FR); by default the
        language of the session, English when the module has no translation for it.
    .EXAMPLE
        Show-OADUCDirectoryEditor
    .EXAMPLE
        # Linux, Samba AD: a Kerberos ticket first
        kinit administrator@HARDENBOX.LABO
        Show-OADUCDirectoryEditor -Server dc.hardenbox.labo -Path 'CN=Sites,CN=Configuration,DC=hardenbox,DC=labo'
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/show-oaducdirectoryeditor.md
    .LINK
        Get-OADUCDirectoryEntry
    .LINK
        Start-HMAD
    #>
    [CmdletBinding(DefaultParameterSetName = 'Domain')]
    param(
        [Parameter(ParameterSetName = 'Domain')]
        [string]$Server,

        [Parameter(ParameterSetName = 'Domain')]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'Domain')]
        [switch]$UseSsl,

        [Parameter(Mandatory, ParameterSetName = 'Directory')]
        [OADUCDirectory]$Directory,

        [string]$Path,

        [string]$Language = [cultureinfo]::CurrentUICulture.Name,

        [Parameter(ParameterSetName = 'Domain')]
        [string]$DomainName
    )

    $Language = Set-OADUCLanguage -Language $Language
    $parameters = @{}
    foreach ($name in 'Server', 'DomainName', 'Credential', 'UseSsl') { if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] } }
    $window = @{ Language = $Language; DomainParameters = $parameters }
    if ($Path) { $window.Path = $Path }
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
    Open-HMADConsole -Name 'Start-OADUCDirectoryEditorWindow' -Parameter $window
}
