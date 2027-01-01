<#
    The places of the system for the files of a user. HMAD_USER_PATH gives a folder that stands for
    all of them: the tests have one (CI/Invoke-Tests.ps1), so that they neither read nor move the
    folders of the person who runs them. Every path of HMAD in the folders of the user starts here.
#>

# A place of the system for the files of a user. Data is the one of the logs, which reads
# XDG_DATA_HOME itself; Install, the one of what HMAD downloads, is given by .NET: another folder on
# macOS, or when XDG_DATA_HOME names a folder that does not exist. $null for the cache of an account
# without a home folder.
function Get-HMADUserRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [ValidateSet('Config', 'Data', 'Install', 'Cache', 'Documents')] [string]$Kind)

    if ($env:HMAD_USER_PATH) {
        $name = switch ($Kind) { 'Config' { 'config' } 'Cache' { 'cache' } 'Documents' { 'documents' } default { 'data' } }
        return [System.IO.Path]::Combine([System.IO.Path]::GetFullPath($env:HMAD_USER_PATH), $name)
    }
    switch ($Kind) {
        'Config' {
            $root = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
            if ($root) { $root } else { Join-Path $HOME '.config' }
        }
        'Data' {
            $root = if ($IsWindows) { [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData) } elseif ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { Join-Path $HOME '.local' 'share' }
            if ($root) { $root } else { $HOME }
        }
        'Install' {
            $root = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
            if ($root) { $root } else { Join-Path $HOME '.local' 'share' }
        }
        'Cache' {
            if ($IsWindows) { [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData) }
            elseif ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME }
            elseif ($HOME) { Join-Path $HOME '.cache' }
        }
        'Documents' {
            # No Documents folder on a Linux account without one: its home.
            $root = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
            if ($root) { $root } else { $HOME }
        }
    }
}
