function Test-HMADForm {
    <#
    .SYNOPSIS
        Says whether a Forms.json can be used, form by form.
    .DESCRIPTION
        Reads a Forms.json as HMAD does and gives one object by form of the file: its name, whether it is
        valid, and its first problem. A file that cannot be read at all gives one object, without a name.

        -Directory checks the attributes added to the forms with the schema of its forest too.

        The commands of the file are read, never run: Start-HMAD -FormPath tries them in the
        windows.
    .PARAMETER Path
        The file.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory) whose schema has the attributes.
    .EXAMPLE
        Test-HMADForm -Path ./Forms.json
    .EXAMPLE
        Test-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory) | Where-Object IsValid -EQ $false
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/test-hmadform.md
    .LINK
        Import-HMADForm
    #>
    [CmdletBinding()]
    [OutputType('HMAD.FormTest')]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$Path,

        [OADUCDirectory]$Directory
    )

    $file = Get-HMADFormFile -Path $Path
    Test-HMADFormByte -Bytes ([System.IO.File]::ReadAllBytes($file)) -Directory $Directory
}
