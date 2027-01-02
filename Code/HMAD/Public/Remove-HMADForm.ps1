function Remove-HMADForm {
    <#
    .SYNOPSIS
        Removes the Forms.json of the domain: its forms are those of HMAD again.
    .DESCRIPTION
        Deletes SYSVOL\<domain>\HMAD\Forms.json on the PDC emulator of the domain, or on the domain
        controller of -Server: the confirmation shows the path. When the domain controller does not
        answer, nothing is removed. The change is in the audit log (SaveForms).
        Export-HMADForm -Directory saves the file first.

        Samba does not replicate SYSVOL by itself, and a copy of SYSVOL that does not delete leaves the
        file on the other domain controllers: run the command on each of them (-Server).
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory), to use its account or another domain. By default,
        the domain of -Server, else the domain of the computer.
    .PARAMETER Server
        Domain controller whose SYSVOL is changed: its DNS name, or an object of Get-ADDomainController.
        By default, the PDC emulator of the domain. A read-only domain controller is refused.
    .EXAMPLE
        Remove-HMADForm
    .EXAMPLE
        Remove-HMADForm -Server dc2.contoso.com
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/remove-hmadform.md
    .LINK
        Import-HMADForm
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Position = 0)] [OADUCDirectory]$Directory,

        [ValidateNotNullOrEmpty()] [object]$Server
    )

    if (-not $Directory) { $Directory = Get-HMADCommandDirectory -Server $Server }
    $target = Get-HMADTargetDirectory -Directory $Directory -Server $Server
    if ($null -eq (Read-HMADTargetFormFile -Target $target -Directory $Directory -Consequence 'Nothing is removed.')) { Write-Verbose "There is no $($target.GetFormPath())."; return }
    if (-not $PSCmdlet.ShouldProcess($target.GetFormPath(), 'Remove the forms of the domain')) { return }
    $target.WriteFormFile($null)
    Clear-HMADFormState
    Write-HMADTargetReplication -Target $target -Directory $Directory
}
