function Export-HMADForm {
    <#
    .SYNOPSIS
        Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.
    .DESCRIPTION
        Without -Directory and -Server, a file to start from: every form, or those of -Name, as HMAD makes
        it. Its tabs in their order, with their name in each language of the interface; each of its
        fields, with its tab, its label in each language, visible, not read only and not required. A field
        the window requires itself has no "required", and one whose label the window writes by what is
        chosen has no label. Such a file changes nothing: change what you want and remove the rest, what is
        not in the file stays as HMAD makes it.

        With -Directory or -Server, the Forms.json the domain has now, as it is, on its PDC emulator or
        on the domain controller of -Server: the one Import-HMADForm replaces.

        Test-HMADForm checks the file, Start-HMAD -FormPath tries it, Import-HMADForm gives it to the
        domain.
    .PARAMETER Path
        The file to write.
    .PARAMETER Name
        The names of the forms; * and ? make a pattern (Get-HMADForm gives them). Every form by default.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory) whose Forms.json is saved.
    .PARAMETER Server
        Domain controller whose Forms.json is saved: its DNS name, or an object of
        Get-ADDomainController. By default, the PDC emulator of the domain of -Directory.
    .PARAMETER Force
        Replaces a file that exists.
    .EXAMPLE
        Export-HMADForm -Path ./Forms.default.json

        Every form of HMAD as it is.
    .EXAMPLE
        Export-HMADForm -Name NewUser, UserProperties -Path ./Forms.json
    .EXAMPLE
        Export-HMADForm -Directory (Get-OADUCDirectory) -Path ./Forms.json -Force

        Saves the forms of the domain, before another file replaces them.
    .EXAMPLE
        Export-HMADForm -Server dc2.contoso.com -Path ./Forms-dc2.json

        Saves the forms this domain controller has.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/export-hmadform.md
    .LINK
        Import-HMADForm
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Name')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$Path,

        [Parameter(ParameterSetName = 'Name')] [SupportsWildcards()] [string[]]$Name = '*',

        [Parameter(Mandatory, ParameterSetName = 'Directory')] [OADUCDirectory]$Directory,

        [Parameter(ParameterSetName = 'Directory')] [Parameter(Mandatory, ParameterSetName = 'Server')] [ValidateNotNullOrEmpty()] [object]$Server,

        [switch]$Force
    )

    $target = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
    if ((Test-Path -LiteralPath $target) -and -not $Force) { throw "The file '$target' exists: -Force replaces it." }
    if ($PSCmdlet.ParameterSetName -ne 'Name') {
        if (-not $Directory) { $Directory = Get-HMADCommandDirectory -Server $Server }
        $source = Get-HMADTargetDirectory -Directory $Directory -Server $Server
        $bytes = Read-HMADTargetFormFile -Target $source -Directory $Directory -Consequence 'Nothing is saved.'
        if ($null -eq $bytes) { throw "The domain $($Directory.DomainName) has no Forms.json ($($source.GetFormPath())): its forms are those of HMAD." }
    } else {
        $forms = @(Get-HMADForm -Name $Name -ErrorAction Stop)
        if (-not $forms.Count) { throw "HMAD has no form $($Name -join ', ')." }
        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-HMADFormJson -Form $forms))
    }
    if (-not $PSCmdlet.ShouldProcess($target, 'Write the forms')) { return }
    [System.IO.File]::WriteAllBytes($target, $bytes)
    Get-Item -LiteralPath $target
}
