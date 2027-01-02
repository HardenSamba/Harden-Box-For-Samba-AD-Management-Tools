function Move-HMADConfiguration {
    <#
    .SYNOPSIS
        Moves the configuration of the domain to the folder HMAD of SYSVOL, from those of HMAD until
        1.0.0-preview4, HGPM and OADUC.
    .DESCRIPTION
        HMAD has one folder in SYSVOL, SYSVOL\<domain>\HMAD. Until 1.0.0-preview4, its configuration
        was in two others, which are still read while the new files are not there:

        - PSGPOTools\Configuration.psd1, of the GPO console, becomes HMAD\GroupPolicy.psd1.
        - OADUC\Configuration.psd1, of the AD editor, becomes HMAD\Directory.psd1.

        Update every console of the domain first: an older one does not read the new files, it would
        have the defaults (no approval workflow, no central audit log). Then run this command once, as
        an administrator of the domain, before the next change of the configuration. An older console
        of an administrator makes an empty PSGPOTools\Configuration.psd1 again when it starts: once it
        is updated, run the command again, which deletes a former file that holds no setting.

        Each file is copied as it is, read back and compared, and only then the former one is deleted,
        with its folder when nothing else is in it. A new file that is already there with another
        content is the one in use: nothing is changed (Conflict). Compare both, then delete the former
        one, or replace the new one with it (-Force). The permissions of the former folders are not
        copied: the commands of Forms.json, in the same folder, run in the session of administrators,
        and a right given on a former folder must not apply to them.

        Samba does not replicate SYSVOL by itself, and a copy of SYSVOL that does not delete leaves the
        former files on the other domain controllers: run the command on each of them (-Server). It
        does nothing where nothing is left to move. Each file moved is in the audit log
        (SaveConfiguration).
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory). By default, the domain of -Server, else the domain
        of the computer.
    .PARAMETER Server
        Domain controller whose SYSVOL is changed: its DNS name, or an object of
        Get-ADDomainController. By default, the PDC emulator of the domain. A read-only domain
        controller is refused.
    .PARAMETER Force
        Replaces a new file that is already there with another content by the former one: what was
        changed in the new one is lost.
    .EXAMPLE
        Move-HMADConfiguration -WhatIf
    .EXAMPLE
        Move-HMADConfiguration
    .EXAMPLE
        # Each domain controller, when SYSVOL is not replicated
        Get-ADDomainController -Filter * | Where-Object { -not $_.IsReadOnly } | ForEach-Object { Move-HMADConfiguration -Server $_ -Confirm:$false }
    .OUTPUTS
        HMAD.ConfigurationMove: an object by file, with Name, Server, From, To, State and Message. State:
        Moved; AlreadyThere (the new file is there, and the former one is not needed); None (the domain has none); Conflict (both
        files are there and differ: nothing is changed); Copied (the new file is there, the former one
        could not be deleted); Skipped (-WhatIf, or not confirmed); Failed.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/move-hmadconfiguration.md
    .LINK
        Get-PSGPOConfiguration
    .LINK
        Get-OADUCConfiguration
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('HMAD.ConfigurationMove')]
    param(
        [Parameter(Position = 0)] [OADUCDirectory]$Directory,

        [ValidateNotNullOrEmpty()] [object]$Server,

        [switch]$Force
    )

    if (-not $Directory) { $Directory = Get-HMADCommandDirectory -Server $Server }
    # Of this domain: whether and where its changes are in the audit log.
    Use-OADUCDomainConfiguration -Directory $Directory
    $target = Get-HMADTargetDirectory -Directory $Directory -Server $Server
    $moved = $false
    foreach ($file in $script:HMADFormerConfiguration) {
        $plan = Get-HMADConfigurationMove -Directory $target -File $file -Force:$Force
        if ($plan.Action -and $PSCmdlet.ShouldProcess($plan.Result.From, $plan.Action)) {
            Invoke-HMADConfigurationMove -Directory $target -Plan $plan
            $moved = $true
        }
        $plan.Result
    }
    # The file in use is another one now.
    if ($moved) { Use-OADUCDomainConfiguration -Directory $Directory -Force }
}
