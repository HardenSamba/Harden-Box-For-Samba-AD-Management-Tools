function Remove-HMADForm {
    <#
    .SYNOPSIS
        Removes the Forms.json of the domain: its forms are those of HMAD again.
    .DESCRIPTION
        Deletes SYSVOL\<domain>\HMAD\Forms.json on the domain controller of -Directory. The change is in the
        audit log (SaveForms). Export-HMADForm -Directory saves the file first.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory).
    .EXAMPLE
        Remove-HMADForm -Directory (Get-OADUCDirectory)
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/remove-hmadform.md
    .LINK
        Import-HMADForm
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory, Position = 0)] [OADUCDirectory]$Directory)

    if ($null -eq $Directory.ReadFormFile()) { Write-Verbose "The domain $($Directory.DomainName) has no Forms.json."; return }
    if (-not $PSCmdlet.ShouldProcess($Directory.GetFormPath(), 'Remove the forms of the domain')) { return }
    $Directory.WriteFormFile($null)
    Clear-HMADFormState
}
