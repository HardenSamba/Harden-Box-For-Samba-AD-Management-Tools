Function Get-GPInheritance {
    <#
    .SYNOPSIS
        Gets the GPO links of the domain or of an organizational unit, and what it inherits.
    .DESCRIPTION
        Same name, parameters and output as Get-GPInheritance of the GroupPolicy module of Microsoft:
        Name, ContainerType, Path, GpoInheritanceBlocked, GpoLinks (the links of the target, by link
        order) and InheritedGpoLinks (all the enabled links that apply there, its own ones too, the
        highest precedence first: their Order is this precedence). As with Microsoft's command the links
        of the sites are not in it. GpoInheritanceBlocked, and Enabled and Enforced of a link, may be
        set: the domain is changed.

        What differs: a site is accepted too, with its own links.
    .PARAMETER Target
        Distinguished name of the domain or of the organizational unit; a site by its name or its
        distinguished name.
    .PARAMETER Domain
        DNS name of the domain; the one of the computer by default.
    .PARAMETER Server
        Domain controller to read; the PDC emulator of the domain by default.
    .EXAMPLE
        Get-GPInheritance -Target 'OU=Servers,DC=contoso,DC=com'
    .EXAMPLE
        (Get-GPInheritance -Target 'OU=Servers,DC=contoso,DC=com').InheritedGpoLinks | Format-Table Order, DisplayName, Enforced, Target

        The GPOs that apply to an organizational unit, the one that wins first.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/get-gpinheritance.md
    .LINK
        Get-PSGPOInheritance
    #>
    [CmdletBinding()]
    [OutputType('HMADSom')]
    param(
        # DistinguishedName: the organizational units of Get-ADOrganizationalUnit, through the pipeline.
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Path', 'DistinguishedName')]
        [ValidateNotNullOrEmpty()]
        [string]$Target,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('DomainName')]
        [string]$Domain,

        [Alias('DC')]
        [string]$Server
    )

    begin { Use-HMADGpoCallerPreference -Cmdlet $PSCmdlet }
    process {
        $directory = Resolve-HMADGpoDirectory -Cmdlet $PSCmdlet -Domain $Domain -Server $Server
        $som = Resolve-HMADGpoTarget -Cmdlet $PSCmdlet -Directory $directory -Target $Target
        if ($som) { ConvertTo-HMADSom -Directory $directory -Som $som }
    }
}
