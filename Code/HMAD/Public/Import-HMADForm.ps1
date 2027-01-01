function Import-HMADForm {
    <#
    .SYNOPSIS
        Gives a Forms.json to the domain: every HMAD of the domain uses its forms.
    .DESCRIPTION
        Checks the file (Test-HMADForm, with the schema of the forest), then writes it in
        SYSVOL\<domain>\HMAD\Forms.json on the domain controller of -Directory, instead of the one the
        domain had. Nothing is written when one form of the file is not valid. The change is in the
        audit log (SaveForms).

        Only an administrator of the domain can write there. The commands of the file then run in the
        session of every administrator who opens a form, with their account: import only a file you
        have read, as you would a logon script.

        A console that is open uses the new forms after F5 or once it is opened again. Samba does not
        replicate SYSVOL by itself: the other domain controllers have the file when your replication
        of SYSVOL has copied it.
    .PARAMETER Path
        The file.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory).
    .EXAMPLE
        Import-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory)
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/import-hmadform.md
    .LINK
        Export-HMADForm
    .LINK
        Remove-HMADForm
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$Path,

        [Parameter(Mandatory)] [OADUCDirectory]$Directory
    )

    $file = Get-HMADFormFile -Path $Path
    $bytes = [System.IO.File]::ReadAllBytes($file)
    $wrong = @(Test-HMADFormByte -Bytes $bytes -Directory $Directory | Where-Object { -not $_.IsValid })
    if ($wrong.Count) { throw "Nothing is written, '$file' is not valid: $(@($wrong | ForEach-Object { if ($_.Name) { "$($_.Name): $($_.Problem)" } else { $_.Problem } }) -join ' ')" }
    if (-not $PSCmdlet.ShouldProcess($Directory.GetFormPath(), 'Write the forms of the domain, whose commands run in the session of each administrator')) { return }
    $Directory.WriteFormFile($bytes)
    Clear-HMADFormState
}
