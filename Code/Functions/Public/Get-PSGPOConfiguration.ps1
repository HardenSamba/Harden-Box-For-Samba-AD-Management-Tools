function Get-PSGPOConfiguration {
    <#
    .SYNOPSIS
        Shows the configuration of HMAD for the domain, and where it comes from.
    .DESCRIPTION
        The configuration is the Resources/Configuration.psd1 of the module (every setting with its
        default, commented), with over it the configuration of the domain: GroupPolicy.psd1 in
        SYSVOL\<domain>\HMAD on the domain controller, which holds only the settings it changes
        (while it is not there, the file of HMAD until 1.0.0-preview4,
        SYSVOL\<domain>\PSGPOTools\Configuration.psd1: Move-HMADConfiguration). It is the same for
        every console of the domain, and only the administrators of the domain can write it
        (SYSVOL: Authenticated Users read it); there is no configuration of the user. It is read
        as data, never run; one that cannot be read or holds a wrong value is reported and left
        out.

        The configuration in use is the one of the last domain read (Get-PSGPODirectory, the
        window, or a command given -Directory); -Directory or -Server reads another one. The
        Settings window of the console changes it.

        It sets what the window proposes for a new GPO (name, status, security filtering
        groups), and the labels of the approved versions and of the templates.
    .PARAMETER Directory
        Directory of the domain (Get-PSGPODirectory).
    .PARAMETER Server
        Domain controller to read the domain from, without -Directory.
    .EXAMPLE
        Get-PSGPOConfiguration -Server dc1.contoso.com
    .EXAMPLE
        # An administrator of the domain: the groups of the new GPOs in OU=GPO,OU=Groups
        $Path = (Get-PSGPOConfiguration -Server dc1.contoso.com).DomainPath
        Set-Content -Path $Path -Value "@{ NewGpo = @{ SecurityFilteringGroups = @{ Create = `$true; Container = 'OU=GPO,OU=Groups' } } }"
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/get-psgpoconfiguration.md
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [GPOToolsDirectory]$Directory,

        [string]$Server
    )

    if (-not $Directory -and $Server) { $Directory = Get-PSGPODirectory -Server $Server -ErrorAction Stop }
    if ($Directory) { Use-PSGPODomainConfiguration -Directory $Directory }
    $state = Get-PSGPOConfigurationState -Directory $Directory
    [pscustomobject]@{
        DefaultPath = Get-PSGPODefaultConfigurationPath
        Domain = if ($state.Directory) { $state.Directory.DomainName }
        DomainPath = $state.Path
        DomainFileExists = $state.Exists
        Problem = $state.Problem
        Configuration = Get-PSGPOConfigurationData -Directory $Directory
    }
}
