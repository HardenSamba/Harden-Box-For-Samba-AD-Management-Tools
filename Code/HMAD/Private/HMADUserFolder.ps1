<#
    The folders of the user HMAD writes in: one, named HMAD, in each place the system has for them.

    - <config>/HMAD (%APPDATA% on Windows, $XDG_CONFIG_HOME or ~/.config elsewhere): settings.json,
      the settings of the user.
    - <data>/HMAD (%LOCALAPPDATA%, $XDG_DATA_HOME or ~/.local/share): Logs, Audit (the changes of the
      AD editor, without a central log), PolicyDefinitions, Avalonia, UpdateCheck.json.
    - <cache>/HMAD (%LOCALAPPDATA%, $XDG_CACHE_HOME or ~/.cache): Admx, CentralStore.

    HMAD until 1.0.0-preview4, HGPM and OADUC had two folders in each place, PSGPOTools and OADUC:
    what they hold is moved there, once by session, the first time a path is asked
    (HMADFolderTakeOver.ps1). What could not be moved is still read where it is.

    Root with the home folder of another account (sudo -E) has folders of its own: what it would make in
    those of the user, the user could not write.

    The variables that give another path (PSGPOTOOLS_SETTINGS_PATH, PSGPOTOOLS_LOG_PATH,
    PSGPOTOOLS_CACHE_PATH, PSGPOTOOLS_BACKUP_PATH, OADUC_SETTINGS_PATH, OADUC_LOG_PATH,
    OADUC_DATA_PATH) come first, in the function of each path. HMAD_USER_PATH gives a folder that
    stands for all the places of the system, the former folders included: the tests have one
    (CI/Invoke-Tests.ps1), so that they neither read nor move the folders of the person who runs them.
#>

# The folders HMAD had in each place until 1.0.0-preview4.
$script:HMADFormerFolderName = @('PSGPOTools', 'OADUC')

# What the paths depend on, in the environment.
$script:HMADPlaceVariable = @('HMAD_USER_PATH', 'HOME', 'APPDATA', 'LOCALAPPDATA', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_CACHE_HOME',
    'PSGPOTOOLS_SETTINGS_PATH', 'PSGPOTOOLS_LOG_PATH', 'PSGPOTOOLS_CACHE_PATH', 'PSGPOTOOLS_BACKUP_PATH', 'OADUC_SETTINGS_PATH', 'OADUC_LOG_PATH', 'OADUC_DATA_PATH')

# A place of the system for the files of a user. Data is the one of the logs, which reads
# XDG_DATA_HOME itself; Install, the one of what HMAD downloads, is given by .NET: another folder on
# macOS, or when XDG_DATA_HOME names a folder that does not exist. $null for the cache of an account
# without a home folder. For root, its own folders and not those of another account; the documents are
# those of the home folder.
function Get-HMADUserRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [ValidateSet('Config', 'Data', 'Install', 'Cache', 'Documents')] [string]$Kind)

    if ($env:HMAD_USER_PATH) {
        $name = switch ($Kind) { 'Config' { 'config' } 'Cache' { 'cache' } 'Documents' { 'documents' } default { 'data' } }
        return [System.IO.Path]::Combine([System.IO.Path]::GetFullPath($env:HMAD_USER_PATH), $name)
    }
    $root = switch ($Kind) {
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
    if ($Kind -eq 'Documents' -or -not (Test-HMADOtherAccountPlace -Path $root)) { return $root }
    $own = if ($IsMacOS) { '/var/root' } else { '/root' }
    switch ($Kind) {
        'Data' { "$own/.local/share" }
        'Cache' { "$own/.cache" }
        'Config' { if ($IsMacOS) { "$own/Library/Application Support" } else { "$own/.config" } }
        'Install' { if ($IsMacOS) { "$own/Library/Application Support" } else { "$own/.local/share" } }
    }
}

# Whether root would write in the folders of another account (sudo with the home folder of the user): the
# owner of the folder says it, or the one of the nearest folder above it when it is not made yet.
function Test-HMADOtherAccountPlace {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowEmptyString()] [string]$Path)

    if ($IsWindows -or -not $Path -or -not [Environment]::IsPrivilegedProcess) { return $false }
    $folder = [System.IO.Path]::GetFullPath($Path)
    while (-not [System.IO.Directory]::Exists($folder)) { $folder = [System.IO.Path]::GetDirectoryName($folder) }
    (Get-Item -LiteralPath $folder -Force).UnixStat.UserId -ne 0
}

# The places of the system, each folder once: on Windows, the data and the cache are in the same one.
function Get-HMADUserPlace {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($kind in 'Data', 'Install', 'Cache', 'Config') {
        # A service without a home folder may have a place for its data only.
        $root = try { Get-HMADUserRoot -Kind $kind } catch { $null }
        if (-not $root) { continue }
        $root = [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($root))
        if ($seen.Add($root)) { $root }
    }
}

# The folder HMAD of a place, once the former folders are taken over; it may not exist yet. $null for
# the cache of an account without a home folder.
function Get-HMADUserFolder {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [ValidateSet('Config', 'Data', 'Install', 'Cache')] [string]$Kind)

    $root = Get-HMADUserRoot -Kind $Kind
    if (-not $root) { return $null }
    Invoke-HMADFolderTakeOver
    Join-Path $root 'HMAD'
}

# A file or a folder that could not be taken out of the former folders, where it still is: read when
# the folder HMAD does not have it.
function Get-HMADFormerPath {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [ValidateSet('Config', 'Data', 'Install', 'Cache')] [string]$Kind,
        # Below the former folder, with /.
        [Parameter(Mandatory)] [string]$Path,
        [string[]]$Name = $script:HMADFormerFolderName
    )

    $root = Get-HMADUserRoot -Kind $Kind
    if (-not $root) { return }
    foreach ($one in $Name) {
        $former = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($root, $one, $Path))
        if ([System.IO.Path]::Exists($former)) { $former }
    }
}

# A path as it is now: one in a former folder that is no longer there, and that the folder HMAD has,
# is the one of the folder HMAD. Anything else as it is.
function ConvertFrom-HMADFormerPath {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string]$Path)

    if (-not $Path -or -not [System.IO.Path]::IsPathRooted($Path)) { return $Path }
    $comparison = if ($IsLinux) { [System.StringComparison]::Ordinal } else { [System.StringComparison]::OrdinalIgnoreCase }
    try { $full = [System.IO.Path]::GetFullPath($Path) } catch { return $Path }
    foreach ($root in Get-HMADUserPlace) {
        foreach ($name in $script:HMADFormerFolderName) {
            $former = [System.IO.Path]::Combine($root, $name)
            if (-not "$full$([System.IO.Path]::DirectorySeparatorChar)".StartsWith("$former$([System.IO.Path]::DirectorySeparatorChar)", $comparison)) { continue }
            if ([System.IO.Path]::Exists($full)) { return $Path }
            $new = [System.IO.Path]::Combine($root, 'HMAD', $full.Substring($former.Length).TrimStart([char[]]'\/'))
            return $(if ([System.IO.Path]::Exists($new)) { $new } else { $Path })
        }
    }
    $Path
}

# The lock of a folder HMAD, for what two processes must not do at once (the former folders taken
# over, the settings written): a stream to dispose, $null when it cannot be had, or not in time. The
# file stays: deleted, a third process could have another lock.
function Open-HMADFolderLock {
    [CmdletBinding()]
    [OutputType([System.IO.FileStream])]
    param(
        [Parameter(Mandatory)] [string]$Folder,
        [double]$TimeoutSeconds = 2
    )

    $file = [System.IO.Path]::Combine($Folder, '.lock')
    $until = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ($true) {
        try {
            return [System.IO.FileStream]::new($file, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        } catch {
            $base = $_.Exception.GetBaseException()
            # In use: ERROR_SHARING_VIOLATION, ERROR_LOCK_VIOLATION; EWOULDBLOCK of Linux and of macOS.
            $used = $base -is [System.IO.IOException] -and ($base.HResult -band 0xFFFF) -in $(if ($IsWindows) { 32, 33 } else { 11, 35 })
            if (-not $used -or [datetime]::UtcNow -ge $until) {
                Write-Verbose "No lock on ${Folder}: $($base.Message)"
                return $null
            }
        }
        [System.Threading.Thread]::Sleep(40)
    }
}
