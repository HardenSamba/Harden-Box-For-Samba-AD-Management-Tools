Function Remove-GPLink {
    <#
    .SYNOPSIS
        Deletes a link of a GPO; the GPO itself is kept.
    .DESCRIPTION
        Same name, parameters and output (the GPO) as Remove-GPLink of the GroupPolicy module of
        Microsoft.

        What differs: the command asks for a confirmation unless -Confirm:$false is given, and the links
        of the sites are read, not deleted, by HMAD.
    .PARAMETER Guid
        GUID of the GPO, with or without braces.
    .PARAMETER Name
        Exact display name of the GPO, whatever its case.
    .PARAMETER Target
        Distinguished name of the domain or of the organizational unit the GPO is linked to.
    .PARAMETER Domain
        DNS name of the domain of the GPO; the one of the computer by default.
    .PARAMETER Server
        Domain controller to work on; the PDC emulator of the domain by default.
    .EXAMPLE
        Remove-GPLink -Name 'Servers - Baseline' -Target 'OU=Servers,DC=contoso,DC=com' -Confirm:$false
    .EXAMPLE
        (Get-GPInheritance -Target 'OU=Old,DC=contoso,DC=com').GpoLinks | Remove-GPLink -WhatIf

        Says which links of an organizational unit would be deleted.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/remove-gplink.md
    .LINK
        Remove-PSGPOLink
    #>
    [CmdletBinding(DefaultParameterSetName = 'LinkbyGUID', SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('HMADGpo')]
    param(
        [Parameter(ParameterSetName = 'LinkbyGUID', Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Id', 'GPOID')]
        [guid]$Guid,

        # Not Mandatory: with two mandatory sets, PowerShell refuses a name given by the pipeline.
        [Parameter(ParameterSetName = 'LinkbyName', Position = 0, ValueFromPipeline)]
        [Alias('DisplayName')]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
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
        $gpo = Resolve-HMADGpo -Cmdlet $PSCmdlet -Directory $directory -Guid $PSBoundParameters['Guid'] -Name $Name
        if (-not $gpo) { return }
        $som = Resolve-HMADGpoTarget -Cmdlet $PSCmdlet -Directory $directory -Target $Target -ForChange
        if (-not $som) { return }
        $link = Resolve-HMADGpoLink -Cmdlet $PSCmdlet -Som $som -Gpo $gpo
        if (-not $link) { return }
        if (-not $PSCmdlet.ShouldProcess("GPO '$($gpo.DisplayName)' of $($directory.DomainName)", "Delete its link to $($som.DistinguishedName)")) { return }
        try {
            $directory.RemoveLink($som, $link)
        } catch {
            $PSCmdlet.WriteError((ConvertTo-HMADGpoError -ErrorRecord $_ -Id 'RemoveGpoLinkFailed' -Target $gpo.DisplayName))
            return
        }
        ConvertTo-HMADGpo -Directory $directory -Gpo $gpo
    }
}
