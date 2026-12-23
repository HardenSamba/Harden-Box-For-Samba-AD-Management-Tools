function Get-ADRootDSE {
    <#
    .SYNOPSIS
        Gets the root of the directory of a domain controller, as the command of the same name of
        the ActiveDirectory module.

    .DESCRIPTION
        Gets what a domain controller says of itself (rootDSE): its naming contexts, its name, its
        functional levels, what it supports. HMAD reads the directory over LDAP: Active Directory
        Web Services are not used, and a Samba domain answers as a Windows one.

        The functional levels are texts with the names Microsoft gives them (Windows2016Domain).

    .PARAMETER Properties
        Attributes to read besides those a domain controller gives by itself, by their LDAP names,
        or *.

    .PARAMETER Server
        Domain controller to work with, by its DNS name (dc1.example.com, dc1.example.com:636), or
        the name of its domain. By default, the domain controller HMAD finds for this computer.

    .PARAMETER Credential
        Account to connect with. By default, the one of the session (Kerberos). Outside Windows its
        password goes over LDAPS, which this parameter turns on.

    .PARAMETER AuthType
        Negotiate (or 0, the default: Kerberos first), or Basic (or 1: the password of -Credential,
        over LDAPS).

    .EXAMPLE
        (Get-ADRootDSE).defaultNamingContext

        The distinguished name of the domain.

    .EXAMPLE
        Get-ADRootDSE -Server dc2.example.com | Select-Object dnsHostName, currentTime, highestCommittedUSN

        The clock and the update number of a domain controller.

    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/get-adrootdse.md

    .LINK
        Get-OADUCDirectory

    .LINK
        Get-ADDomain
    #>
    [CmdletBinding(PositionalBinding = $false)]
    [OutputType('Microsoft.ActiveDirectory.Management.ADRootDSE')]
    param(
        [Alias('Property')]
        [string[]]$Properties,

        [string]$Server,

        [System.Management.Automation.Credential()]
        [pscredential]$Credential,

        [ValidateSet('Negotiate', 'Basic', '0', '1')]
        [string]$AuthType
    )

    process {
        try {
            $directory = Get-HMADActiveDirectory -BoundParameters $PSBoundParameters
            $entry = Read-HMADActiveDirectoryRootDse -Directory $directory
            $extra = @($Properties | Where-Object { $_ -and $_ -ne '*' -and -not $entry.Has($_) })
            if ($extra.Count -and $directory -is [OADUCLdapDirectory]) {
                $more = @(Search-HMADActiveDirectoryEntry -Directory $directory -SearchBase '' -Scope Base -Attribute $extra)[0]
                foreach ($name in $more.GetNames()) { $entry.Values[$name] = $more.Values[$name] }
            }
            $several = 'namingContexts', 'supportedCapabilities', 'supportedControl', 'supportedLDAPPolicies', 'supportedLDAPVersion', 'supportedSASLMechanisms', 'supportedExtension'
            $values = @{}
            foreach ($read in $entry.GetNames()) {
                $text = $entry.GetText($read)
                $name = @(@($script:HMADRootDseAttribute) + $read | Where-Object { $_ -eq $read })[0]
                $values[$name] = switch ($name) {
                    'currentTime' { $time = ConvertFrom-OADUCGeneralizedTime -Value $text[0]; if ($time) { $time.ToLocalTime() }; break }
                    'domainFunctionality' { Get-HMADFunctionalLevelName -Level $text[0] -Of Domain; break }
                    'forestFunctionality' { Get-HMADFunctionalLevelName -Level $text[0] -Of Forest; break }
                    'domainControllerFunctionality' { Get-HMADFunctionalLevelName -Level $text[0]; break }
                    { $_ -in 'isSynchronized', 'isGlobalCatalogReady' } { $text[0] -eq 'TRUE'; break }
                    { $_ -in 'highestCommittedUSN' } { [long]$text[0]; break }
                    { $_ -in $several } { , $text; break }
                    default { if ($text.Count -gt 1) { , $text } else { $text[0] } }
                }
            }
            foreach ($name in $extra) { if (-not $values.ContainsKey($name)) { $values[$name] = $null } }
            $result = New-HMADActiveDirectoryResult -Property $values -TypeName 'ADRootDSE', 'ADEntity'
        } catch {
            Write-HMADActiveDirectoryError -Cmdlet $PSCmdlet -ErrorObject $_
            return
        }
        $result
    }
}
