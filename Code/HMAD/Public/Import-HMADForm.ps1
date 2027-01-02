function Import-HMADForm {
    <#
    .SYNOPSIS
        Gives a Forms.json to the domain: every HMAD of the domain uses its forms.
    .DESCRIPTION
        Checks the file (Test-HMADForm, with the schema of the forest), then writes it in
        SYSVOL\<domain>\HMAD\Forms.json on the PDC emulator of the domain, or on the domain controller of
        -Server, instead of the one the domain had: the confirmation shows the path. Nothing is written
        when one form of the file is not valid, nor when the domain controller does not answer: HMAD does
        not write on another one by itself. The change is in the audit log (SaveForms).

        Only an administrator of the domain can write there. The commands of the file then run in the
        session of every administrator who opens a form, with their account: import only a file you
        have read, as you would a logon script.

        A console that is open uses the new forms after F5 or once it is opened again. Samba does not
        replicate SYSVOL by itself: a console connected to another domain controller uses the file when
        your replication of SYSVOL has copied it there.

        A console in 1.0.0-preview4 does not use a form that has 'tab' or 'tabs', as almost all those of
        Export-HMADForm have: update every console first.
    .PARAMETER Path
        The file.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory), to use its account or another domain. By default,
        the domain of -Server, else the domain of the computer.
    .PARAMETER Server
        Domain controller whose SYSVOL is written: its DNS name, or an object of Get-ADDomainController.
        By default, the PDC emulator of the domain. A read-only domain controller is refused.
    .EXAMPLE
        Import-HMADForm -Path ./Forms.json
    .EXAMPLE
        Import-HMADForm -Path ./Forms.json -Server dc2.contoso.com

        Writes it on this domain controller, when the PDC emulator cannot be reached for example.
    .EXAMPLE
        Import-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory -DomainName fabrikam.com -Credential (Get-Credential) -UseSsl)

        Gives it to another domain, with an account of that domain, from Windows. On Linux, SYSVOL is
        reached with Kerberos only: run kinit admin@FABRIKAM.COM first, and leave out -Credential and -UseSsl.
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

        [OADUCDirectory]$Directory,

        [ValidateNotNullOrEmpty()] [object]$Server
    )

    $file = Get-HMADFormFile -Path $Path
    $bytes = [System.IO.File]::ReadAllBytes($file)
    if (-not $Directory) { $Directory = Get-HMADCommandDirectory -Server $Server }
    $wrong = @(Test-HMADFormByte -Bytes $bytes -Directory $Directory | Where-Object { -not $_.IsValid })
    if ($wrong.Count) { throw "Nothing is written, '$file' is not valid: $(@($wrong | ForEach-Object { if ($_.Name) { "$($_.Name): $($_.Problem)" } else { $_.Problem } }) -join ' ')" }
    $target = Get-HMADTargetDirectory -Directory $Directory -Server $Server
    $null = Read-HMADTargetFormFile -Target $target -Directory $Directory -Consequence 'Nothing is written.'
    if (-not $PSCmdlet.ShouldProcess($target.GetFormPath(), 'Write the forms of the domain, whose commands run in the session of each administrator')) { return }
    $target.WriteFormFile($bytes)
    Clear-HMADFormState
    Write-HMADTargetReplication -Target $target -Directory $Directory
}
