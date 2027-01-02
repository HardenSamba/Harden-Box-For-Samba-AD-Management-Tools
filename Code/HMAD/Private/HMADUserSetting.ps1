<#
    The file of the settings of the user, <config>/HMAD/settings.json: one for the GPO console
    (Get-PSGPOUserSetting) and the AD editor (Get-OADUCUserSetting), each with its own names. A change of
    one keeps the settings of the other: the file is read again just before it is written, one process at
    a time, then replaced at once.
#>

# The file a variable names, as PowerShell reads a path: ~ is the home folder, a relative path is below
# the current folder (the one of the file system when the current location is not in it). .NET reads
# neither so.
function Resolve-HMADSettingPath {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Path)

    try {
        $location = $PSCmdlet.SessionState.Path
        if ($Path -match '^~(?:[\\/]+(.*))?$') { [System.IO.Path]::Combine((Get-PSProvider -PSProvider FileSystem).Home, "$($Matches[1])") }
        elseif ($Path -match '^[^\\/:]+(?:[\\/]|$)') { [System.IO.Path]::GetFullPath($Path, $location.CurrentFileSystemLocation.ProviderPath) }
        else { $location.GetUnresolvedProviderPathFromPSPath($Path) }
    } catch { $Path }
}

# A file of settings: State (Read, Missing, Invalid, Unreadable), Values and Problem. One that cannot
# be read is not a missing one: it is not written over.
function Read-HMADSettingFile {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string]$Path)

    $result = @{ State = 'Missing'; Values = @{}; Problem = '' }
    try {
        $text = [System.IO.File]::ReadAllText($Path)
    } catch {
        $base = $_.Exception.GetBaseException()
        if ($base -isnot [System.IO.FileNotFoundException] -and $base -isnot [System.IO.DirectoryNotFoundException]) {
            $result.State = 'Unreadable'
            $result.Problem = $base.Message
        }
        return $result
    }
    $result.State = 'Read'
    if (-not $text.Trim()) { return $result }
    try {
        $read = ConvertFrom-Json -InputObject $text -AsHashtable -ErrorAction Stop
        if ($read -isnot [hashtable]) { throw 'it is not a table of settings.' }
        $result.Values = $read
    } catch {
        $result.State = 'Invalid'
        $result.Problem = $_.Exception.Message
    }
    $result
}

# The settings of a file (none when it cannot be used), then those the file does not have of a former
# one that could not be taken over. A path in a former folder is given where it is now.
function Get-HMADSetting {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [string]$Path,
        [AllowNull()] [AllowEmptyCollection()] [string[]]$FormerPath
    )

    $settings = @{}
    foreach ($file in @($Path) + @($FormerPath | Where-Object { $_ })) {
        $read = Read-HMADSettingFile -Path $file
        if ($read.Problem) { Write-Verbose "Settings $file ignored: $($read.Problem)" }
        foreach ($name in $read.Values.Keys) {
            if ($settings.ContainsKey($name)) { continue }
            $value = $read.Values[$name]
            $settings[$name] = if ($value -is [string]) { ConvertFrom-HMADFormerPath -Path $value } else { $value }
        }
    }
    $settings
}

# Changes settings of a file, the others kept. Only said when it cannot be done: the settings are the
# comfort of the user, no window stops for them.
function Set-HMADSetting {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Path,
        [Parameter(Mandatory)] [hashtable]$Values,
        # The file of the folder HMAD, which several consoles write.
        [switch]$Shared
    )

    $lock = $null
    try {
        $folder = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Path))
        $null = [System.IO.Directory]::CreateDirectory($folder)
        if ($Shared) { $lock = Open-HMADFolderLock -Folder $folder }
        $read = Read-HMADSettingFile -Path $Path
        if ($read.State -eq 'Unreadable') { throw $read.Problem }
        foreach ($name in $Values.Keys) { $read.Values[$name] = $Values[$name] }
        Save-HMADSettingFile -Path $Path -Values $read.Values
    } catch {
        Write-Verbose "Settings not saved in ${Path}: $($_.Exception.GetBaseException().Message)"
    } finally {
        if ($lock) { $lock.Dispose() }
    }
}

# Writes a file of settings aside, then over the former one: a console that reads it meanwhile has the
# former settings or the new ones, never half of them. A link stays one: the file it leads to is
# written (settings kept in a repository of the user).
function Save-HMADSettingFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Path,
        [Parameter(Mandatory)] [hashtable]$Values
    )

    $target = [System.IO.Path]::GetFullPath($Path)
    if ([System.IO.FileInfo]::new($target).LinkTarget) { $target = [System.IO.File]::ResolveLinkTarget($target, $true).FullName }
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $Values -Depth 10) + [Environment]::NewLine)
    $aside = "$target.$([guid]::NewGuid().ToString('N').Substring(0, 8)).tmp"
    try {
        [System.IO.File]::WriteAllBytes($aside, $bytes)
        if (-not $IsWindows -and [System.IO.File]::Exists($target)) { [System.IO.File]::SetUnixFileMode($aside, [System.IO.File]::GetUnixFileMode($target)) }
        foreach ($try in 1..5) {
            try { [System.IO.File]::Move($aside, $target, $true); break } catch {
                # Windows replaces no file that is open: another console is reading it.
                if (-not $IsWindows -or $try -eq 5) { throw }
                [System.Threading.Thread]::Sleep(40)
            }
        }
    } catch {
        try { [System.IO.File]::Delete($aside) } catch { Write-Verbose "$aside is not deleted: $($_.Exception.Message)" }
        throw
    }
}
