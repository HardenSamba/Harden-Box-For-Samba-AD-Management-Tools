Function New-GPStarterGPO {
    <#
    .SYNOPSIS
        Creates an empty Starter GPO.
    .DESCRIPTION
        Same name, parameters and output as New-GPStarterGPO of the GroupPolicy module of Microsoft. The
        folder of the Starter GPOs is created in SYSVOL when the domain has none. New-PSGPOStarterGpo
        -FromGpo gives a Starter GPO the Administrative Templates of a GPO, which this command cannot.

        A name another Starter GPO has already, whatever its case, is an error.
    .PARAMETER Name
        Name of the Starter GPO.
    .PARAMETER Comment
        Comment of the Starter GPO (its Description).
    .PARAMETER Domain
        DNS name of the domain; the one of the computer by default.
    .PARAMETER Server
        Domain controller to work on; the PDC emulator of the domain by default.
    .EXAMPLE
        New-GPStarterGPO -Name 'Base' -Comment 'What every GPO of the servers starts from'
    .EXAMPLE
        New-GPStarterGPO 'Kiosks' -Domain contoso.com
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/new-gpstartergpo.md
    .LINK
        New-PSGPOStarterGpo
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('HMADStarterGpo')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [Alias('DisplayName')]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [string]$Comment,

        [Alias('DomainName')]
        [string]$Domain,

        [Alias('DC')]
        [string]$Server
    )

    begin { Use-HMADGpoCallerPreference -Cmdlet $PSCmdlet }
    process {
        $directory = Resolve-HMADGpoDirectory -Cmdlet $PSCmdlet -Domain $Domain -Server $Server
        $title = $Name.Trim()
        try {
            if (@(Get-PSGPOStarterGpoData -Directory $directory | Where-Object { [string]::Equals($_.DisplayName, $title, [System.StringComparison]::OrdinalIgnoreCase) }).Count) {
                $PSCmdlet.WriteError((New-HMADGpoError -Message "A Starter GPO named '$title' already exists in the domain $($directory.DomainName)." -Id 'StarterGpoAlreadyExists' -Category ResourceExists -Target $title))
                return
            }
            if (-not $PSCmdlet.ShouldProcess("Starter GPO '$title' in $($directory.DomainName)", 'Create it')) { return }
            # The names are checked: the command of HGPM asks nothing more.
            $starter = New-PSGPOStarterGpo -Name $title -Description "$Comment" -Directory $directory -Confirm:$false
            ConvertTo-HMADStarterGpo -Directory $directory -StarterGpo $starter
        } catch {
            $PSCmdlet.WriteError((ConvertTo-HMADGpoError -ErrorRecord $_ -Id 'NewStarterGpoFailed' -Target $title))
        }
    }
}
