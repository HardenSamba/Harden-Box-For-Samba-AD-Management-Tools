function Show-OADUCConfiguration {
    <#
    .SYNOPSIS
        Opens the window of the configuration of HMAD for the domain: its settings, changed and
        saved in SYSVOL, on Windows and Linux.
    .DESCRIPTION
        The configuration of the domain (Directory.psd1 in SYSVOL\<domain>\HMAD, read by every
        console of the domain) in a window, as Get-OADUCConfiguration gives it:

        - The list: each setting (Audit, Log, Password, View, Console) with its value, its default
          and where the value comes from: Set for the domain, or Default.
        - The setting selected: its description and its default; its value in a check box, a list
          of its values or a text. Add groups... chooses groups of the domain for a setting that
          holds names of groups (the groups of the tiers of the audit log, View.HideUnmanagedFor:
          the groups whose members see only what they manage).
        - Set the value keeps the value once the whole configuration is checked; Use the default
          takes the setting out of the configuration of the domain; Save writes it. Closing with
          changes not saved asks once more.

        Only the administrators of the domain write its configuration; the other accounts see it.
        The roles of the delegation are not listed (Show-OADUCDelegation defines them) and are kept
        as they are, as the settings of the add-ons. The consoles open take the configuration saved
        when they read the domain again (Refresh).

        The domain is read before the window opens (-Server, else the domain of the computer, from
        its PDC emulator); -Directory gives one already read. When the computer is in no domain and
        neither -Server nor -DomainName is given, the sample domain of HMAD is shown, as a
        demonstration: its changes stay in memory.

        Hosted on Avalonia UI under PowerShell 7.4+, as Start-HMAD; the call blocks until the
        window is closed.
    .PARAMETER Server
        Domain controller to read the domain from: its DNS name. By default, the domain of the
        computer.
    .PARAMETER DomainName
        Domain to open, by its DNS name: one this computer may not be in. Its domain controllers are found
        in the DNS, the PDC emulator first (see Get-OADUCDirectory).
    .PARAMETER Credential
        Account to read the domain with, instead of the current identity (Kerberos).
    .PARAMETER UseSsl
        LDAPS (port 636): the certificate of the server must be trusted by the system.
    .PARAMETER Directory
        The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.
    .PARAMETER Language
        Language of the interface: en-US, or a language of Resources/Strings (fr-FR); by default the
        language of the session, English when the module has no translation for it.
    .EXAMPLE
        Show-OADUCConfiguration
    .EXAMPLE
        # Linux, Samba AD: a Kerberos ticket of an administrator of the domain first
        kinit administrator@HARDENBOX.LABO
        Show-OADUCConfiguration -Server dc.hardenbox.labo
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/show-oaducconfiguration.md
    .LINK
        Get-OADUCConfiguration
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

        [string]$Language = [cultureinfo]::CurrentUICulture.Name,

        [Parameter(ParameterSetName = 'Domain')]
        [string]$DomainName
    )

    $Language = Set-OADUCLanguage -Language $Language
    $parameters = @{}
    foreach ($name in 'Server', 'DomainName', 'Credential', 'UseSsl') { if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] } }
    $window = @{ Language = $Language; DomainParameters = $parameters }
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
    Open-HMADConsole -Name 'Start-OADUCConfigurationConsole' -Parameter $window
}
