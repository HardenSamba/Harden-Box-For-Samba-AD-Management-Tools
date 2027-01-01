function Export-HMADForm {
    <#
    .SYNOPSIS
        Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.
    .DESCRIPTION
        With -Name, a file to start from: each form with every field it has, its label in each language of
        the interface, visible, not read only and not required. Change what you want and remove the rest:
        a field that is not in the file stays as HMAD makes it.

        With -Directory, the Forms.json the domain has now, as it is.

        Test-HMADForm checks the file, Start-HMAD -FormPath tries it, Import-HMADForm gives it to the
        domain.
    .PARAMETER Path
        The file to write.
    .PARAMETER Name
        The names of the forms; * and ? make a pattern (Get-HMADForm gives them).
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory) whose Forms.json is saved.
    .PARAMETER Force
        Replaces a file that exists.
    .EXAMPLE
        Export-HMADForm -Name NewUser, UserProperties -Path ./Forms.json
    .EXAMPLE
        Export-HMADForm -Directory (Get-OADUCDirectory) -Path ./Forms.json -Force

        Saves the forms of the domain, before another file replaces them.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/export-hmadform.md
    .LINK
        Import-HMADForm
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Name')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'Name')] [SupportsWildcards()] [string[]]$Name,

        [Parameter(Mandatory, ParameterSetName = 'Directory')] [OADUCDirectory]$Directory,

        [switch]$Force
    )

    $target = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
    if ((Test-Path -LiteralPath $target) -and -not $Force) { throw "The file '$target' exists: -Force replaces it." }
    if ($Directory) {
        $bytes = $Directory.ReadFormFile()
        if ($null -eq $bytes) { throw "The domain $($Directory.DomainName) has no Forms.json: its forms are those of HMAD." }
    } else {
        $forms = @(Get-HMADForm -Name $Name -ErrorAction Stop)
        if (-not $forms.Count) { throw "HMAD has no form $($Name -join ', ')." }
        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-HMADFormJson -Form $forms))
    }
    if (-not $PSCmdlet.ShouldProcess($target, 'Write the forms')) { return }
    [System.IO.File]::WriteAllBytes($target, $bytes)
    Get-Item -LiteralPath $target
}
