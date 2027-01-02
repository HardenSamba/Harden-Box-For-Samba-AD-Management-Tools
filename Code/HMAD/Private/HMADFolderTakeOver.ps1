<#
    What the folders of the user of HMAD until 1.0.0-preview4, HGPM and OADUC hold (PSGPOTools and OADUC,
    in each place of Get-HMADUserPlace), moved to the folder HMAD. Once by session, the first time a path
    is asked; the former folders are deleted once empty, and nothing is done without them.

    Nothing of the user is lost nor overwritten:

    - A file or a folder is renamed when the folder HMAD has none of this name. When it has one, the
      folders are merged file by file and the one of HMAD stays: a former file with the same content is
      deleted, a log or a file of the audit log gets a name of its own, any other stays where it is. A
      folder that is one thing (PolicyDefinitions, an Avalonia runtime) is never mixed with another.
    - The settings of both folders become one file: the one of HMAD wins, then the one of PSGPOTools. A
      former file with another value for a setting is kept beside it (settings.<folder>.json).
    - The names both sides used are told apart: audit-waiting.jsonl, the local files of the audit log.
    - What cannot be moved (a file another process has open, a folder the account cannot write in, a file
      that is not valid) stays where it is, is still read where it matters, and is tried again in the
      next session: a verbose message only.
    - Two processes at once: the second one waits for the first (Open-HMADFolderLock).

    What a variable replaces (PSGPOTOOLS_LOG_PATH...) is left as it is, as any path a variable names. So is
    everything for a command run with -WhatIf, and a former folder of another account for root, which has
    folders of its own (Get-HMADUserRoot). Where root made the folder HMAD of the user before that, or one of
    the former folders, nothing can be taken over: a warning names it, with the command that gives it back.

    Only .NET calls here: the commands of PowerShell follow -WhatIf and -Confirm of the command that asked.
#>

# What each variable replaces in the former folders: <folder>/<file or folder>.
$script:HMADPathVariable = [ordered]@{
    PSGPOTOOLS_SETTINGS_PATH = @('PSGPOTools/settings.json')
    PSGPOTOOLS_LOG_PATH = @('PSGPOTools/Logs')
    PSGPOTOOLS_CACHE_PATH = @('PSGPOTools/Admx', 'PSGPOTools/CentralStore')
    PSGPOTOOLS_BACKUP_PATH = @()
    OADUC_SETTINGS_PATH = @('OADUC/settings.json')
    OADUC_LOG_PATH = @('OADUC/Logs')
    OADUC_DATA_PATH = @('OADUC/Logs', 'OADUC/Audit')
}

# The former folders taken over, once in the process (its runspaces share it) for the same places and
# the same variables.
function Invoke-HMADFolderTakeOver {
    [CmdletBinding()]
    param()

    if ($WhatIfPreference) { return }
    # Each line of a log asks for a path: the variables only, until there is something to do.
    $key = @(foreach ($name in $script:HMADPlaceVariable) { [Environment]::GetEnvironmentVariable($name) }) -join '|'
    $done = [AppDomain]::CurrentDomain.GetData('HMAD.FolderTakeOver')
    # $false: a folder of root is not named yet, as the command that asked first says no warning.
    $silent = $WarningPreference -in 'SilentlyContinue', 'Ignore'
    $said = $false
    if ($done -and $done.TryGetValue($key, [ref]$said) -and ($said -or $silent)) { return }
    $closed = @()
    # The same object in every runspace.
    $gate = [string]::Intern('HMAD.FolderTakeOver')
    [System.Threading.Monitor]::Enter($gate)
    try {
        $done = [AppDomain]::CurrentDomain.GetData('HMAD.FolderTakeOver')
        if (-not $done) {
            $done = [System.Collections.Concurrent.ConcurrentDictionary[string, bool]]::new()
            [AppDomain]::CurrentDomain.SetData('HMAD.FolderTakeOver', $done)
        }
        if ($done.TryGetValue($key, [ref]$said) -and ($said -or $silent)) { return }
        # None for a service without a home folder.
        $config = try { [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath((Get-HMADUserRoot -Kind Config))) } catch { '' }
        # The settings last (Get-HMADUserPlace): what they name has its new place then.
        foreach ($place in Get-HMADUserPlace) {
            try { Move-HMADFormerPlace -Root $place -Setting:($place -eq $config) }
            catch { Write-Verbose "The former folders of $place are not taken over: $($_.Exception.GetBaseException().Message)" }
        }
        # Each folder once, whatever the variables become.
        $closed = @(Get-HMADRootFolder | Where-Object { -not $done.ContainsKey($_) })
        $done[$key] = -not ($closed.Count -and $silent)
        if ($silent) { $closed = @() }
        foreach ($folder in $closed) { $done[$folder] = $true }
    } finally {
        [System.Threading.Monitor]::Exit($gate)
    }
    if ($closed.Count) {
        $folders = @($closed | Where-Object { [System.IO.Path]::GetFileName($_) -in @('HMAD') + $script:HMADFormerFolderName })
        $former = @($folders | Where-Object { [System.IO.Path]::GetFileName($_) -ne 'HMAD' })
        # A place of the system itself: given back alone, without what the others have in it.
        $above = @($closed | Where-Object { $_ -notin $folders })
        $command = @(
            if ($above.Count) { "sudo chown '$([Environment]::UserName)' $(@($above | ForEach-Object { "'$_'" }) -join ' ')" }
            if ($folders.Count) { "sudo chown -R '$([Environment]::UserName)' $(@($folders | ForEach-Object { "'$_'" }) -join ' ')" }
        ) -join ' && '
        $effect = @(
            if ($above.Count) { "HMAD cannot make its folder in $($above -join ', ')" }
            if ($former.Count -lt $folders.Count) { 'HMAD can keep neither your settings, nor its logs, nor the audit log of your account there' }
            if ($former.Count) { "HMAD cannot take over what a former version left in $($former -join ', ') (settings, changes that wait for the audit log)" }
        ) -join '; '
        Write-Warning "$($closed -join ', ') is root's: $effect. Give it back to your account, then open a new session: $command"
    }
}

# Whether root owns a file or a folder (not on Windows).
function Test-HMADRootOwner {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$Path)

    (Get-Item -LiteralPath $Path -Force -ErrorAction Ignore).UnixStat.UserId -eq 0
}

# Whether this account can write in a folder: a file made and deleted at once.
function Test-HMADFolderWrite {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$Path)

    $file = [System.IO.Path]::Combine($Path, ".write-$([guid]::NewGuid().ToString('N'))")
    try {
        [System.IO.FileStream]::new($file, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None, 1, [System.IO.FileOptions]::DeleteOnClose).Dispose()
        $true
    } catch { $false }
}

# The folders root made in those of the user (sudo with the home folder of the user, until
# 1.0.0-preview4), where this account cannot write: the folder HMAD, the former folders still there because
# they, or a folder in them, are root's, and then their place when the folder HMAD cannot be made in it.
function Get-HMADRootFolder {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ($IsWindows -or [Environment]::IsPrivilegedProcess) { return }
    foreach ($place in Get-HMADUserPlace) {
        $folder = [System.IO.Path]::Combine($place, 'HMAD')
        if ([System.IO.Directory]::Exists($folder) -and (Test-HMADRootOwner -Path $folder)) {
            $lock = Open-HMADFolderLock -Folder $folder
            if ($lock) { $lock.Dispose() } else { $folder }
        }
        $above = -not [System.IO.Directory]::Exists($folder) -and (Test-HMADRootOwner -Path $place) -and -not (Test-HMADFolderWrite -Path $place)
        foreach ($name in $script:HMADFormerFolderName) {
            $folder = [System.IO.Path]::Combine($place, $name)
            if (-not [System.IO.Directory]::Exists($folder)) { continue }
            if ($above) { $place; $above = $false }
            foreach ($each in @($folder) + @(Get-ChildItem -LiteralPath $folder -Directory -Force -ErrorAction Ignore | ForEach-Object { $_.FullName })) {
                if ((Test-HMADRootOwner -Path $each) -and -not (Test-HMADFolderWrite -Path $each)) { $folder; break }
            }
        }
    }
}

# The former folders of one place, taken over by one process at a time.
function Move-HMADFormerPlace {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Root,
        # The place of the settings.
        [switch]$Setting
    )

    $names = @($script:HMADFormerFolderName | Where-Object { [System.IO.Directory]::Exists([System.IO.Path]::Combine($Root, $_)) })
    if (-not $names.Count) { return }
    if (-not $IsWindows -and [Environment]::IsPrivilegedProcess) {
        $names = @($names | Where-Object { (Get-Item -LiteralPath ([System.IO.Path]::Combine($Root, $_)) -Force).UnixStat.UserId -eq 0 })
        if (-not $names.Count) { Write-Verbose "The former folders of $Root are those of another account: left as they are."; return }
    }
    $new = [System.IO.Path]::Combine($Root, 'HMAD')
    $null = [System.IO.Directory]::CreateDirectory($new)
    $lock = Open-HMADFolderLock -Folder $new -TimeoutSeconds 10
    if (-not $lock) { return }
    try {
        foreach ($name in $names) {
            $former = [System.IO.Path]::Combine($Root, $name)
            # Another process may have done it while this one waited.
            if (-not [System.IO.Directory]::Exists($former)) { continue }
            try { Merge-HMADFormerFolder -Former $name -From $former -To $new -Setting:$Setting }
            catch { Write-Verbose "$former is not taken over: $($_.Exception.GetBaseException().Message)" }
        }
    } finally {
        $lock.Dispose()
    }
}

# What a former folder holds, or one of its folders ($Below, with /), moved to $To item by item; the
# folder deleted once empty.
function Merge-HMADFormerFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string]$To,
        [string]$Below = '',
        [switch]$Setting
    )

    # Two names of one folder (a link the user made): everything would be there already, and deleted.
    if (Test-HMADSameFolder -First $From -Second $To) { Write-Verbose "$From is $To."; return }
    foreach ($entry in @([System.IO.DirectoryInfo]::new($From).EnumerateFileSystemInfos())) {
        $relative = if ($Below) { "$Below/$($entry.Name)" } else { $entry.Name }
        try {
            if ($Setting -and $relative -eq 'settings.json') {
                if ((Get-HMADPathOwner -Former $Former -Relative $relative -Path $entry.FullName) -ne 'Variable') { Merge-HMADFormerSetting -Former $Former -From $entry.FullName -To ([System.IO.Path]::Combine($To, 'settings.json')) }
            } else {
                Move-HMADFormerItem -Former $Former -Entry $entry -To $To -Relative $relative
            }
        } catch {
            Write-Verbose "$($entry.FullName) stays where it is: $($_.Exception.GetBaseException().Message)"
        }
    }
    # Never the link itself, nor a folder that still holds something: the deletion is not recursive.
    if ([System.IO.DirectoryInfo]::new($From).LinkTarget) { return }
    try { [System.IO.Directory]::Delete($From, $false) } catch { Write-Verbose "$From is not deleted: $($_.Exception.GetBaseException().Message)" }
}

# A file or a folder of a former folder, moved to the folder $To.
function Move-HMADFormerItem {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [System.IO.FileSystemInfo]$Entry,
        [Parameter(Mandatory)] [string]$To,
        # Below the former folder, with /.
        [Parameter(Mandatory)] [string]$Relative
    )

    $owner = Get-HMADPathOwner -Former $Former -Relative $Relative -Path $Entry.FullName
    if ($owner -eq 'Variable') { Write-Verbose "$($Entry.FullName) is the one of a variable: left as it is."; return }
    $from = $Entry.FullName
    if ($Entry -isnot [System.IO.DirectoryInfo]) { Move-HMADFormerFile -Former $Former -From $from -To $To -Relative $Relative; return }

    $target = [System.IO.Path]::Combine($To, $Entry.Name)
    $exists = [System.IO.Path]::Exists($target)
    # A link is moved as it is: what it leads to is not HMAD's.
    if ($Entry.LinkTarget) {
        if (-not $exists) { [System.IO.Directory]::Move($from, $target) }
        return
    }
    # The files of these two get names of their own; a path of a variable inside stays.
    $byFile = $Relative -in 'Logs', 'Audit' -or $owner -eq 'Inside'
    if (-not $exists -and -not $byFile) { [System.IO.Directory]::Move($from, $target); return }
    # One thing: its files are not mixed with those of another.
    if ($Relative -match '^(PolicyDefinitions|CentralStore/[^/]+|Avalonia/[^/]+/[^/]+)$') {
        # The copy of a central store is made again from the store.
        if (-not $Relative.StartsWith('CentralStore/') -and -not (Test-HMADFolderIncluded -Folder $from -In $target)) { Write-Verbose "$from stays: $target is another one."; return }
        # Renamed first: refused as a whole on Windows while a console uses it, when some of its files
        # only would be deleted.
        $aside = "$from-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        [System.IO.Directory]::Move($from, $aside)
        [System.IO.Directory]::Delete($aside, $true)
        return
    }
    $null = [System.IO.Directory]::CreateDirectory($target)
    Merge-HMADFormerFolder -Former $Former -From $from -To $target -Below $Relative
}

# A file of a former folder, moved to the folder $To, under a name of its own when it needs one.
function Move-HMADFormerFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string]$To,
        [Parameter(Mandatory)] [string]$Relative
    )

    $name = Get-HMADTakenOverName -Former $Former -Relative $Relative
    $unique = '{0}-{1}{2}' -f [System.IO.Path]::GetFileNameWithoutExtension($name), [guid]::NewGuid().ToString('N').Substring(0, 8), [System.IO.Path]::GetExtension($name)
    # Always a name of its own: a console that writes the waiting changes now would write over it.
    if ($Relative -eq 'Logs/audit-waiting.jsonl') { $name = $unique }
    $target = [System.IO.Path]::Combine($To, $name)
    if ([System.IO.Path]::Exists($target)) {
        # A link of the user may lead to this very file.
        if ([System.IO.FileInfo]::new($target).LinkTarget) { Write-Verbose "$From stays: $target is a link."; return }
        if (Test-HMADSameFile -First $From -Second $target) { [System.IO.File]::Delete($From); return }
        # The cache of the ADMX files is made again from them.
        if ($Relative.StartsWith('Admx/')) { [System.IO.File]::Delete($From); return }
        if ($Relative -notmatch '^(Logs|Audit)/') { Write-Verbose "$From stays: $target is another one."; return }
        $target = [System.IO.Path]::Combine($To, $unique)
    }
    Move-HMADFile -From $From -To $target
}

# Moves a file, or leaves everything as it was. .NET copies it to another file system, then deletes the
# first one: a full disk or a process that is stopped would leave a part of it, and a file that cannot be
# deleted would be there twice. So it has a name no reader takes first, then its own.
function Move-HMADFile {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string]$From, [Parameter(Mandatory)] [string]$To)

    $aside = "$To.$([guid]::NewGuid().ToString('N').Substring(0, 8)).tmp"
    try {
        [System.IO.File]::Move($From, $aside, $false)
    } catch {
        # The file is still there: what this call made is a copy of it, whole or not.
        if ([System.IO.File]::Exists($From)) { [System.IO.File]::Delete($aside) }
        throw
    }
    try {
        [System.IO.File]::Move($aside, $To, $false)
    } catch {
        # Another process has just made a file of this name.
        [System.IO.File]::Move($aside, $From, $false)
        throw
    }
}

# The name a file of a former folder has in the folder HMAD, where both sides have theirs: the changes
# that wait for the audit log (hgpm-, oaduc-), and the local files of the audit log of the AD editor
# (-oaduc, as in a central log).
function Get-HMADTakenOverName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [string]$Relative
    )

    $name = $Relative.Substring($Relative.LastIndexOf('/') + 1)
    if ($Relative -eq 'Logs/audit-waiting.jsonl') { return "$(if ($Former -eq 'OADUC') { 'oaduc' } else { 'hgpm' })-$name" }
    if ($Former -eq 'OADUC' -and $Relative.StartsWith('Audit/') -and $name -notmatch '-oaduc(?:-[^\\/]*)?\.jsonl$') { return $name -replace '-(\d{4}-\d{2})((?:-[^\\/]*)?\.jsonl)$', '-$1-oaduc$2' }
    $name
}

# Who has a path of a former folder: 'Variable' (a variable replaces it, or names it or a folder above
# it), 'Inside' (a variable names something in it), or nothing.
function Get-HMADPathOwner {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [string]$Relative,
        [Parameter(Mandatory)] [string]$Path
    )

    $comparison = if ($IsLinux) { [System.StringComparison]::Ordinal } else { [System.StringComparison]::OrdinalIgnoreCase }
    $separator = [System.IO.Path]::DirectorySeparatorChar
    $inside = ''
    foreach ($variable in $script:HMADPathVariable.Keys) {
        $value = [Environment]::GetEnvironmentVariable($variable)
        if (-not $value) { continue }
        if ("$Former/$Relative" -in $script:HMADPathVariable[$variable]) { return 'Variable' }
        # Read as HMAD reads it: ~ is the home folder.
        if ($variable -like '*_SETTINGS_PATH') { $value = Resolve-HMADSettingPath -Path $value }
        try { $value = [System.IO.Path]::TrimEndingDirectorySeparator([System.IO.Path]::GetFullPath($value)) } catch { continue }
        if ("$Path$separator".StartsWith("$value$separator", $comparison)) { return 'Variable' }
        if ("$value$separator".StartsWith("$Path$separator", $comparison)) { $inside = 'Inside' }
    }
    $inside
}

# The settings of a former folder, added to those of the folder HMAD, which win.
function Merge-HMADFormerSetting {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Former,
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string]$To
    )

    # A link of the user may lead to this very file: what the folder HMAD does not have is still read.
    if ([System.IO.FileInfo]::new($To).LinkTarget) { Write-Verbose "$From stays where it is: $To is a link."; return }
    $old = Read-HMADSettingFile -Path $From
    if ($old.State -ne 'Read') { Write-Verbose "$From stays where it is: $($old.Problem)"; return }
    $new = Read-HMADSettingFile -Path $To
    if ($new.State -notin 'Read', 'Missing') { Write-Verbose "$From stays where it is, $To is not read: $($new.Problem)"; return }
    $changed = $false
    $values = @{}
    foreach ($key in $old.Values.Keys) {
        $value = $old.Values[$key]
        if ($value -is [string]) { $value = ConvertFrom-HMADFormerPath -Path $value }
        if ($value -is [string] -and $value -cne $old.Values[$key]) { $changed = $true }
        $values[$key] = $value
    }
    if ($new.State -eq 'Missing' -and -not $changed) { Move-HMADFile -From $From -To $To; return }
    $other = $false
    foreach ($key in $values.Keys) {
        if (-not $new.Values.Contains($key)) { $new.Values[$key] = $values[$key] }
        elseif ((ConvertTo-Json -InputObject $new.Values[$key] -Depth 10 -Compress) -cne (ConvertTo-Json -InputObject $values[$key] -Depth 10 -Compress)) { $other = $true }
    }
    Save-HMADSettingFile -Path $To -Values $new.Values
    if (-not $other) { [System.IO.File]::Delete($From); return }
    # A setting of the user that differs is not lost: the former file beside the one in use.
    $kept = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($To), "settings.$Former.json")
    if ([System.IO.Path]::Exists($kept)) { $kept = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($To), "settings.$Former-$([guid]::NewGuid().ToString('N').Substring(0, 8)).json") }
    Move-HMADFile -From $From -To $kept
}

# Two paths of one folder, whatever makes them so (a link, a mount): a file written in one is in the
# other.
function Test-HMADSameFolder {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$First, [Parameter(Mandatory)] [string]$Second)

    $name = ".hmad-$([guid]::NewGuid().ToString('N'))"
    $file = [System.IO.Path]::Combine($Second, $name)
    [System.IO.File]::WriteAllText($file, '')
    try { [System.IO.File]::Exists([System.IO.Path]::Combine($First, $name)) } finally { [System.IO.File]::Delete($file) }
}

# The same content. Opened as a log is, so that another process can go on writing.
function Test-HMADSameFile {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$First, [Parameter(Mandatory)] [string]$Second)

    if (-not [System.IO.File]::Exists($First) -or -not [System.IO.File]::Exists($Second)) { return $false }
    $hash = foreach ($path in $First, $Second) {
        $stream = [System.IO.FileStream]::new($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
        try { "$($stream.Length) $([System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($stream)))" } finally { $stream.Dispose() }
    }
    $hash[0] -eq $hash[1]
}

# Every file of a folder is in another one with the same content: nothing is lost without the first.
function Test-HMADFolderIncluded {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$Folder, [Parameter(Mandatory)] [string]$In)

    if (-not [System.IO.Directory]::Exists($In) -or (Test-HMADSameFolder -First $Folder -Second $In)) { return $false }
    foreach ($entry in [System.IO.DirectoryInfo]::new($Folder).EnumerateFileSystemInfos()) {
        $other = [System.IO.Path]::Combine($In, $entry.Name)
        if ($entry.LinkTarget) { return $false }
        if ($entry -is [System.IO.DirectoryInfo]) { if (-not (Test-HMADFolderIncluded -Folder $entry.FullName -In $other)) { return $false } }
        elseif (-not (Test-HMADSameFile -First $entry.FullName -Second $other)) { return $false }
    }
    $true
}

# The files of the changes that wait for the audit log, taken out of a former folder: each has a name of
# its own next to the one of the console ($Path), the oldest first. One that could not be taken out when
# the session began is tried again: it is read only once it is there, as what is read in a folder that
# cannot be changed would be written again each time. None in the folder of a variable.
function Get-HMADWaitingFile {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$Path,
        [Parameter(Mandatory)] [string]$Former
    )

    $name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    if ($name -eq 'audit-waiting') { return }
    $folder = [System.IO.Path]::GetDirectoryName($Path)
    try {
        foreach ($file in @(Get-HMADFormerPath -Kind Data -Path 'Logs/audit-waiting.jsonl' -Name $Former)) {
            $null = [System.IO.Directory]::CreateDirectory($folder)
            Move-HMADFormerFile -Former $Former -From $file -To $folder -Relative 'Logs/audit-waiting.jsonl'
        }
    } catch {
        Write-Verbose "The changes that wait in the former folder stay there: $($_.Exception.GetBaseException().Message)"
    }
    if (-not [System.IO.Directory]::Exists($folder)) { return }
    [System.IO.DirectoryInfo]::new($folder).EnumerateFiles("$name-*.jsonl") | Sort-Object LastWriteTimeUtc, Name | ForEach-Object { $_.FullName }
}
