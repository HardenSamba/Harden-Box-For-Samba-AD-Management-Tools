<#
    Configuration of HMAD: Resources/Configuration.psd1 of the module (every key, with its
    default), then the configuration of the domain, which only holds the keys it changes:
    Directory.psd1 in SYSVOL\<domain>\HMAD on the domain controller the console reads the domain
    from (OADUCDirectory.ReadConfigurationFile); while it is not there, the former file is read,
    SYSVOL\<domain>\OADUC\Configuration.psd1 (Move-HMADConfiguration). One configuration for every
    console of the domain, written by its administrators: SYSVOL lets Authenticated Users read it and
    only the administrators write it, so a technician cannot give itself another one. There is no
    configuration of the user, and no local file says where the configuration is: the domain does.

    Both files are read as data (Import-PowerShellDataFile), never run. A configuration of the
    domain that cannot be read, holds a wrong value or needs a newer console (Console.
    MinimumVersion) is reported and left out: the defaults apply. A setting this console does not
    know (a newer console wrote it) is left out with a warning, the others are used, and it is kept
    when the configuration is saved again.

    Each directory read has its own (Get-OADUCConfigurationState -Directory): one session can work on
    several domains. The one in use, for the code that has no directory, is the one of the last
    directory read (Get-OADUCDirectory, or a command given -Directory); without one, the defaults.
#>

# The configuration of the module: every key, with its default.
function Get-OADUCDefaultConfigurationPath {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    Join-Path $PSScriptRoot 'OADUC' 'Resources' 'Configuration.psd1'
}

# The configuration of the domain in use: Directory, Path, Exists, Override (the keys it sets,
# checked), Unknown (the keys this console does not know, by key with dots, left out) and
# Problem (why it is not used).
$script:OADUCConfigurationState = @{ Directory = $null; Path = $null; Exists = $false; Override = @{}; Unknown = @{}; Problem = $null }

# The one of each directory read, for a session that works on several domains (two tools of HMAD, two
# directories of a script): a change made with a directory is checked with the configuration of its
# domain, and written to the audit log of its domain, whichever was read last. Freed with the
# directory.
$script:OADUCConfigurationStateTable = [System.Runtime.CompilerServices.ConditionalWeakTable[object, hashtable]]::new()

# The configuration of the domain of $Directory; without one, the one in use.
function Get-OADUCConfigurationState {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([AllowNull()] [OADUCDirectory]$Directory)

    $state = $script:OADUCConfigurationState
    if (-not $Directory -or [object]::ReferenceEquals($state.Directory, $Directory)) { return $state }
    $own = $null
    if ($script:OADUCConfigurationStateTable.TryGetValue($Directory, [ref]$own)) { return $own }
    # Never the one of another domain. The one in use without a directory is of none: the defaults.
    if ($state.Directory) { Read-OADUCDomainConfiguration -Directory $Directory } else { $state }
}

# Puts a configuration in use, or gives it to $Directory, which then does not read it: in the worker of
# a console (OADUCWindowOperation.ps1), which has the configuration of its window, and for another
# object of the same domain.
function Set-OADUCConfigurationState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$State,
        [AllowNull()] [OADUCDirectory]$Directory
    )

    if (-not $Directory) { $script:OADUCConfigurationState = $State; return }
    $own = $State.Clone()
    $own.Directory = $Directory
    $script:OADUCConfigurationStateTable.AddOrUpdate($Directory, $own)
}

# Puts the configuration of the domain of $Directory in use, from now on: read the first time for a
# directory, and again with -Force. Without a directory: the defaults of the module.
function Use-OADUCDomainConfiguration {
    [CmdletBinding()]
    param(
        [AllowNull()] [OADUCDirectory]$Directory,
        [switch]$Force
    )

    if (-not $Force -and $Directory) {
        if ([object]::ReferenceEquals($script:OADUCConfigurationState.Directory, $Directory)) { return }
        $own = $null
        if ($script:OADUCConfigurationStateTable.TryGetValue($Directory, [ref]$own)) { $script:OADUCConfigurationState = $own; return }
    }
    $script:OADUCConfigurationState = Read-OADUCDomainConfiguration -Directory $Directory
}

# Reads the configuration of the domain of $Directory, kept for it, whether it is put in use or not.
function Read-OADUCDomainConfiguration {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([AllowNull()] [OADUCDirectory]$Directory)

    $state = @{ Directory = $Directory; Path = $null; Exists = $false; Override = @{}; Unknown = @{}; Problem = $null }
    if ($Directory) {
        $state.Path = $Directory.GetConfigurationPath()
        try {
            # The file really read: the new one or the former one, also when the read fails.
            try { $bytes = $Directory.ReadConfigurationFile() } finally { $state.Path = $Directory.GetConfigurationPath() }
            if ($bytes) {
                $state.Exists = $true
                $defaults = Import-PowerShellDataFile -LiteralPath (Get-OADUCDefaultConfigurationPath)
                $split = Split-OADUCUnknownSetting -Defaults $defaults -Override (ConvertFrom-OADUCConfigurationByte -Bytes $bytes -Name (Get-OADUCConfigurationFileName -Path $state.Path))
                $state.Unknown = $split.Unknown
                if ($split.Unknown.Count) {
                    Write-Warning "The configuration of the domain $($state.Path) has settings this console does not know, left out (a newer version of HMAD wrote them): $(@($split.Unknown.Keys | Sort-Object) -join ', ')."
                }
                $override = $split.Known
                $merged = Merge-OADUCConfiguration -Base $defaults -Override $override
                $problems = @(Test-OADUCConfiguration -Configuration $merged)
                if ($problems.Count) { throw ($problems -join ' ') }
                $minimum = "$($merged.Console.MinimumVersion)".Trim()
                if ($minimum) {
                    $version = (Get-OADUCModuleVersion).Version
                    if ([version]"$($version.Major).$($version.Minor).$($version.Patch)" -lt [version]$minimum) {
                        throw "this console is HMAD $version, the domain needs $minimum at least (Console.MinimumVersion): update it ($(Get-HMADReleaseUri))."
                    }
                }
                $state.Override = $override
            }
        } catch {
            $state.Problem = $_.Exception.Message
            Write-Warning "The configuration of the domain $($state.Path) is not used: $($state.Problem)"
        }
        # The other objects of the same domain, on the same domain controller (the pages of one window,
        # each with its own), have what was just read: changed in one page, changed for all. Not what
        # this one could not read, with another account for example: they keep what they have.
        if ($Directory -is [OADUCLdapDirectory] -and -not $state.Problem) {
            foreach ($other in @($script:OADUCConfigurationStateTable)) {
                if (-not [string]::Equals($other.Key.Server, $Directory.Server, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not [string]::Equals($other.Key.DomainName, $Directory.DomainName, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                foreach ($key in 'Path', 'Exists', 'Override', 'Unknown', 'Problem') { $other.Value[$key] = $state[$key] }
            }
        }
        $script:OADUCConfigurationStateTable.AddOrUpdate($Directory, $state)
    }
    $state
}

# The name of the file of a configuration, from its path as shown (GetConfigurationPath).
function Get-OADUCConfigurationFileName {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()] [string]$Path)

    $match = [regex]::Match($Path, '[^\\/]+\.psd1')
    if ($match.Success) { $match.Value } else { 'Directory.psd1' }
}

# The keys of a configuration file, read as data from its bytes.
function ConvertFrom-OADUCConfigurationByte {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [byte[]]$Bytes,
        # The file, for the messages.
        [string]$Name = 'Directory.psd1'
    )

    $local = Join-Path ([System.IO.Path]::GetTempPath()) "OADUC-$([guid]::NewGuid()).psd1"
    try {
        [System.IO.File]::WriteAllBytes($local, $Bytes)
        Import-PowerShellDataFile -LiteralPath $local -ErrorAction Stop
    } catch {
        # Not the temporary file in the message.
        throw "it is not PowerShell data: $($_.Exception.Message.Replace($local, $Name))"
    } finally {
        # Even under -WhatIf (any command that reads the domain): a copy to read, not a change.
        Remove-Item -LiteralPath $local -Force -ErrorAction SilentlyContinue -WhatIf:$false
    }
}

# The keys of a configuration of the domain this console knows (Known, nested), and the others
# (Unknown, by key with dots): a newer console wrote them. A key whose value is not of the kind of
# its default (a value where a table is expected) is known: Merge-OADUCConfiguration refuses it.
function Split-OADUCUnknownSetting {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Defaults, [Parameter(Mandatory)] [hashtable]$Override, [string]$Path = '')

    $known = @{}
    $unknown = @{}
    foreach ($key in $Override.Keys) {
        # The settings of the add-ons: known as they are, each add-on checks its own.
        if (-not $Path -and $key -eq 'AddOns') { $known[$key] = $Override[$key]; continue }
        if (-not $Defaults.ContainsKey($key)) {
            if ($Override[$key] -is [hashtable]) {
                $flat = ConvertTo-OADUCFlatConfiguration -Data $Override[$key] -Prefix "$key."
                foreach ($name in $flat.Keys) { $unknown[$name] = $flat[$name] }
            } else {
                $unknown[$key] = $Override[$key]
            }
        } elseif ($Defaults[$key] -is [hashtable] -and $Override[$key] -is [hashtable]) {
            $inner = Split-OADUCUnknownSetting -Defaults $Defaults[$key] -Override $Override[$key] -Path "$Path$key."
            $known[$key] = $inner.Known
            foreach ($name in $inner.Unknown.Keys) { $unknown["$key.$name"] = $inner.Unknown[$name] }
        } else {
            $known[$key] = $Override[$key]
        }
    }
    @{ Known = $known; Unknown = $unknown }
}

# The values of $Override over those of $Base, key by key, nested tables included.
function Merge-OADUCConfiguration {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [hashtable]$Base,
        [Parameter(Mandatory)] [hashtable]$Override,
        [string]$Path = ''
    )

    $result = @{}
    foreach ($key in $Base.Keys) { $result[$key] = $Base[$key] }
    foreach ($key in $Override.Keys) {
        # The settings of the add-ons, as the domain has them: no default to merge them with.
        if (-not $Path -and $key -eq 'AddOns') {
            if ($Override[$key] -isnot [hashtable]) { throw 'AddOns must be a table (@{ ... }).' }
            $result[$key] = $Override[$key]
            continue
        }
        if (-not $Base.ContainsKey($key)) { throw "Unknown setting $Path$key." }
        if ($Base[$key] -is [hashtable]) {
            if ($Override[$key] -isnot [hashtable]) { throw "$Path$key must be a table (@{ ... })." }
            $result[$key] = Merge-OADUCConfiguration -Base $Base[$key] -Override $Override[$key] -Path "$Path$key."
        } else {
            $result[$key] = $Override[$key]
        }
    }
    $result
}

# Wrong values of a configuration: their messages.
function Test-OADUCConfiguration {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Configuration)

    if ($Configuration.View.ShowUnmanaged -isnot [bool]) { 'View.ShowUnmanaged must be $true or $false.' }
    if ("$($Configuration.View.HideUnmanagedFor)" -match '[";|=+*?<>]') { 'View.HideUnmanagedFor holds names of groups separated by commas.' }
    $audit = "$($Configuration.Audit.Path)".Trim()
    # A share (\\server\share, //server/share on Linux too) or a folder of the computer.
    if ($audit -and $audit -notmatch '^(\\\\|//)[^\\/]+[\\/][^\\/]+' -and -not [System.IO.Path]::IsPathRooted($audit)) { "Audit.Path must be a full path (a share: \\server\ad-audit), not '$audit'." }
    if ($Configuration.Log.Level -notin 'Error', 'Warning', 'Information', 'Verbose') { "Log.Level must be Error, Warning, Information or Verbose, not '$($Configuration.Log.Level)'." }
    if ($Configuration.Log.SystemLog -isnot [bool]) { 'Log.SystemLog must be $true or $false.' }
    foreach ($name in 'Log.RetentionDays', 'Audit.RetentionMonths') {
        $parts = $name -split '\.'
        $number = 0
        if (-not [int]::TryParse("$($Configuration[$parts[0]][$parts[1]])", [ref]$number) -or $number -lt 0) { "$name must be a number of 0 or more." }
    }
    if ($Configuration.Audit.Enabled -isnot [bool]) { 'Audit.Enabled must be $true or $false.' }
    foreach ($name in 'Tier1', 'Tier2') {
        if ("$($Configuration.Audit.Tiers[$name])" -match '[";|=+*?<>]') { "Audit.Tiers.$name holds names of groups separated by commas." }
        if ("$($Configuration.Audit.TierReaders[$name])" -match '[";|=+*?<>]') { "Audit.TierReaders.$name holds names of groups separated by commas." }
    }
    foreach ($name in 'Readers', 'Purgers') {
        if ("$($Configuration.Audit[$name])" -match '[";|=+*?<>]') { "Audit.$name holds names of groups separated by commas." }
    }
    if ($Configuration.Password.Kind -notin 'Password', 'Passphrase') { "Password.Kind must be Password or Passphrase, not '$($Configuration.Password.Kind)'." }
    foreach ($range in @(@('Length', 8, 256), @('Words', 3, 20))) {
        $number = 0
        if (-not [int]::TryParse("$($Configuration.Password[$range[0]])", [ref]$number) -or $number -lt $range[1] -or $number -gt $range[2]) { "Password.$($range[0]) must be a number from $($range[1]) to $($range[2])." }
    }
    foreach ($name in 'Symbols', 'ExcludeAmbiguous') {
        if ($Configuration.Password[$name] -isnot [bool]) { "Password.$name must be `$true or `$false." }
    }
    foreach ($problem in @(Test-OADUCDelegationRoleData -Role @($Configuration.Delegation.Roles))) { $problem }
    foreach ($problem in @(Test-OADUCDhcpServerData -Server @($Configuration.Dhcp.Servers))) { $problem }
    $minimum = "$($Configuration.Console.MinimumVersion)".Trim()
    if ($minimum -and $minimum -notmatch '^\d+\.\d+(\.\d+)?$') { "Console.MinimumVersion must be a version of HMAD (0.2.0), not '$minimum'." }
    # A table per add-on, by its name; what is in it is the add-on's.
    $addOns = $Configuration.AddOns
    if ($null -ne $addOns -and $addOns -isnot [hashtable]) { 'AddOns must be a table (@{ ... }).' }
    elseif ($addOns) {
        foreach ($name in $addOns.Keys) {
            if ($name -notmatch '^\w+$' -or $addOns[$name] -isnot [hashtable]) { "AddOns.$name must be a table (@{ ... }), named after its add-on without HMAD. (Contoso)." }
        }
    }
}

# The defaults, with the configuration of the domain of $Directory over them (the one in use without a
# directory). The code that has a directory gives it: another domain may be in use.
function Get-OADUCConfigurationData {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([AllowNull()] [OADUCDirectory]$Directory)

    Merge-OADUCConfiguration -Base (Import-PowerShellDataFile -LiteralPath (Get-OADUCDefaultConfigurationPath)) -Override (Get-OADUCConfigurationState -Directory $Directory).Override
}

# The console shows what the account does not manage, greyed (View.ShowUnmanaged), or only what it
# manages.
function Test-OADUCUnmanagedShown {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] [OADUCDirectory]$Directory)

    [bool](Get-OADUCConfigurationData -Directory $Directory).View.ShowUnmanaged
}

# Whether the configuration of the domain shows the account of $Directory only what it manages: an
# account that is not an administrator of the domain, with View.ShowUnmanaged $false, or a member
# of a group of View.HideUnmanagedFor (its groups read with the account, Directory.ManagerSids).
function Test-OADUCUnmanagedHidden {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] [OADUCDirectory]$Directory)

    if (-not $Directory -or $null -eq $Directory.ManagerSids) { return $false }
    $configuration = Get-OADUCConfigurationData -Directory $Directory
    if (-not $configuration.View.ShowUnmanaged) { return $true }
    $groups = @("$($configuration.View.HideUnmanagedFor)" -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    foreach ($group in $groups) {
        $sid = try { Resolve-OADUCPrincipalSid -Directory $Directory -Principal $group } catch { Write-Verbose "The group $group of View.HideUnmanagedFor is not found: $($_.Exception.Message)"; $null }
        if ($sid -and @($Directory.ManagerSids) -contains $sid) { return $true }
    }
    $false
}

# The values a setting can take, for the settings whose values are a list.
$script:OADUCConfigurationChoices = @{
    'Log.Level' = @('Error', 'Warning', 'Information', 'Verbose')
    'Password.Kind' = @('Password', 'Passphrase')
}

# The settings that hold names of groups, separated by commas: the window of the configuration
# chooses them in the domain.
$script:OADUCConfigurationGroupSetting = @('Audit.Purgers', 'Audit.Readers', 'Audit.TierReaders.Tier1', 'Audit.TierReaders.Tier2', 'Audit.Tiers.Tier1', 'Audit.Tiers.Tier2', 'View.HideUnmanagedFor')

# The settings one by one (Audit.Tiers.Tier1...): their default, their value
# in the configuration of the domain if it sets it, their kind (Bool, Choice, Text) and the
# comment that describes them in the configuration of the module.
function Get-OADUCConfigurationSetting {
    [CmdletBinding()]
    param(
        # The values the domain sets, by key; those of the configuration of $Directory (the one in use
        # without a directory) when not given.
        [hashtable]$Override,
        [AllowNull()] [OADUCDirectory]$Directory
    )

    $paths = @{ Default = Get-OADUCDefaultConfigurationPath }
    # Comments of the defaults: the comment lines just above each key.
    $comments = @{}
    $stack = [System.Collections.Generic.List[string]]::new()
    $pending = [System.Collections.Generic.List[string]]::new()
    foreach ($line in Get-Content -LiteralPath $paths.Default) {
        $text = $line.Trim()
        if ($text -match '^#\s?(.*)$') { $pending.Add($Matches[1]); continue }
        if ($text -match '^(\w+)\s*=\s*@\{\s*$') { $stack.Add($Matches[1]); $pending.Clear(); continue }
        if ($text -match '^(\w+)\s*=') {
            $comments[(@($stack | Select-Object -Skip 0) + $Matches[1]) -join '.'] = ($pending -join ' ').Trim()
            $pending.Clear()
            continue
        }
        if ($text -eq '}' -and $stack.Count) { $stack.RemoveAt($stack.Count - 1) }
        if (-not $text) { $pending.Clear() }
    }

    if (-not $PSBoundParameters.ContainsKey('Override')) { $Override = ConvertTo-OADUCFlatConfiguration -Data (Get-OADUCConfigurationState -Directory $Directory).Override }
    $defaults = ConvertTo-OADUCFlatConfiguration -Data (Import-PowerShellDataFile -LiteralPath $paths.Default)
    foreach ($key in @($defaults.Keys | Sort-Object)) {
        $default = $defaults[$key]
        # Not "Value = if": the output of if unrolls a list, one role would no longer be one.
        $value = $default
        if ($Override.ContainsKey($key)) { $value = $Override[$key] }
        [pscustomobject]@{
            PSTypeName = 'OADUC.ConfigurationSetting'
            Key = $key
            Default = $default
            Value = $value
            IsSet = $Override.ContainsKey($key)
            Kind = if ($default -is [bool]) { 'Bool' } elseif ($script:OADUCConfigurationChoices.ContainsKey($key)) { 'Choice' } else { 'Text' }
            Choices = $script:OADUCConfigurationChoices[$key]
            IsGroupList = $script:OADUCConfigurationGroupSetting -contains $key
            Description = $comments[$key]
        }
    }
}

# A nested configuration as keys with dots (Log.Level), and back.
function ConvertTo-OADUCFlatConfiguration {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Data, [string]$Prefix = '')

    $flat = @{}
    foreach ($key in $Data.Keys) {
        if ($Data[$key] -is [hashtable]) {
            $inner = ConvertTo-OADUCFlatConfiguration -Data $Data[$key] -Prefix "$Prefix$key."
            foreach ($name in $inner.Keys) { $flat[$name] = $inner[$name] }
        } else {
            $flat["$Prefix$key"] = $Data[$key]
        }
    }
    $flat
}

function ConvertFrom-OADUCFlatConfiguration {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable]$Flat)

    $data = @{}
    foreach ($key in $Flat.Keys) {
        $parts = $key -split '\.'
        $table = $data
        foreach ($part in $parts | Select-Object -SkipLast 1) {
            if (-not $table.ContainsKey($part)) { $table[$part] = @{} }
            $table = $table[$part]
        }
        $table[$parts[-1]] = $Flat[$key]
    }
    $data
}

# PowerShell data text of a configuration: tables, strings, booleans and numbers only.
function ConvertTo-OADUCDataText {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable]$Data, [int]$Depth = 0)

    $indent = '    ' * ($Depth + 1)
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('@{')
    foreach ($key in @($Data.Keys | Sort-Object)) {
        if ($key -notmatch '^\w+$') { throw "The setting '$key' is not a name." }
        $lines.Add("$indent$key = $(ConvertTo-OADUCDataValueText -Value $Data[$key] -Depth ($Depth + 1))")
    }
    $lines.Add(('    ' * $Depth) + '}')
    $lines -join [Environment]::NewLine
}

# A value of a configuration as PowerShell data: a table, a boolean, a number, a list of them
# (@('a', 'b'): the settings of the add-ons can hold some), else a text.
function ConvertTo-OADUCDataValueText {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object]$Value, [int]$Depth = 0)

    if ($Value -is [hashtable]) { return (ConvertTo-OADUCDataText -Data $Value -Depth $Depth) }
    if ($Value -is [bool]) { return $(if ($Value) { '$true' } else { '$false' }) }
    if ($Value -is [int] -or $Value -is [long]) { return "$Value" }
    if ($Value -is [System.Collections.IList]) {
        return '@(' + (@(foreach ($item in $Value) { ConvertTo-OADUCDataValueText -Value $item -Depth $Depth }) -join ', ') + ')'
    }
    "'" + ("$Value" -replace "'", "''") + "'"
}

# Writes the configuration of the domain of $Directory: the values it sets (by key), checked first
# with the defaults; nothing is written when one is wrong. No value: an empty configuration, every
# setting with its default. Only the administrators of the domain can write it (SYSVOL). The
# configuration is then read again.
function Save-OADUCDomainConfiguration {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [hashtable]$Values,
        # The settings of the add-ons (AddOns, a table per add-on); those of the domain are kept
        # when it is not given (the window of the configuration does not show them).
        [hashtable]$AddOns
    )

    $defaults = Import-PowerShellDataFile -LiteralPath (Get-OADUCDefaultConfigurationPath)
    $flatDefaults = ConvertTo-OADUCFlatConfiguration -Data $defaults
    foreach ($key in $Values.Keys) {
        if (-not $flatDefaults.ContainsKey($key)) { throw "Unknown setting $key." }
        if ($flatDefaults[$key] -is [bool] -and $Values[$key] -isnot [bool]) { throw "$key must be True or False." }
    }
    # What is kept as it is (the settings of the add-ons, those of a newer console) is that of this
    # domain: the module may have read another directory since.
    if (-not [object]::ReferenceEquals($script:OADUCConfigurationState.Directory, $Directory)) { Use-OADUCDomainConfiguration -Directory $Directory -Force -WarningAction SilentlyContinue }
    $state = Get-OADUCConfigurationState -Directory $Directory
    if (-not $PSBoundParameters.ContainsKey('AddOns')) { $AddOns = if ($state.Override.AddOns -is [hashtable]) { $state.Override.AddOns } else { @{} } }
    $override = ConvertFrom-OADUCFlatConfiguration -Flat $Values
    if ($AddOns.Count) { $override['AddOns'] = $AddOns }
    $problems = @(Test-OADUCConfiguration -Configuration (Merge-OADUCConfiguration -Base $defaults -Override $override))
    if ($problems.Count) { throw ($problems -join ' ') }
    # The settings of a newer console this one does not know: kept as they are, not checked.
    if ($state.Unknown.Count) {
        $all = @{}
        foreach ($key in $Values.Keys) { $all[$key] = $Values[$key] }
        foreach ($key in $state.Unknown.Keys) { $all[$key] = $state.Unknown[$key] }
        $override = ConvertFrom-OADUCFlatConfiguration -Flat $all
        if ($AddOns.Count) { $override['AddOns'] = $AddOns }
    }
    # The folder HMAD, whatever the file read: the former one stays as it is.
    $path = $Directory.GetConfigurationTarget()
    if (-not $PSCmdlet.ShouldProcess($path, 'Save the configuration of the domain')) { return }
    $by = if ($Directory.Account) { $Directory.Account } else { [Environment]::UserName }
    $text = "# Configuration of HMAD for the domain $($Directory.DomainName), for every console of the domain:`r`n" +
        "# the settings changed from the defaults of the module (Get-OADUCConfiguration shows them all).`r`n" +
        "# Written by $by with the console; read as data.`r`n" +
        (ConvertTo-OADUCDataText -Data $override) + "`r`n"
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($text)
    # Read back before it replaces the file.
    $null = ConvertFrom-OADUCConfigurationByte -Bytes $bytes
    try {
        $Directory.WriteConfigurationFile($bytes)
    } catch {
        $message = $_.Exception.GetBaseException().Message
        if ($message -match 'ACCESS_DENIED|denied') { throw "The account $($Directory.Account) cannot write the configuration of the domain $($path): only the administrators of the domain can ($message)." }
        throw "The configuration of the domain $path is not saved: $message"
    }
    Use-OADUCDomainConfiguration -Directory $Directory -Force
}

# The configuration of the domain created at the first start of the console, empty (every setting
# with its default), when the account is an administrator of the domain: from then on it is the
# file every console of the domain reads, and the window of the configuration changes. Returns whether it was
# created; a domain whose configuration cannot be read is left as it is.
function Initialize-OADUCDomainConfiguration {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory)

    Use-OADUCDomainConfiguration -Directory $Directory
    $state = Get-OADUCConfigurationState -Directory $Directory
    if ($state.Exists -or $state.Problem -or $Directory.IsReadOnly -or -not $Directory.IsDomainAdministrator) { return $false }
    # Read again just before: another console may have created it, or moved the former one, since.
    Use-OADUCDomainConfiguration -Directory $Directory -Force
    $state = Get-OADUCConfigurationState -Directory $Directory
    if ($state.Exists -or $state.Problem) { return $false }
    # On the PDC emulator only: on another one, the configuration of the domain may not be copied yet, and an
    # empty one would be read in place of a former one once it is (Samba does not replicate SYSVOL).
    if ($Directory -is [OADUCLdapDirectory] -and -not $Directory.IsPdcEmulator()) {
        Write-Verbose "No configuration in $($state.Path): an empty one is created on the PDC emulator only."
        return $false
    }
    try {
        Save-OADUCDomainConfiguration -Directory $Directory -Values @{} -Confirm:$false
    } catch {
        Write-Warning "The configuration of the domain $($state.Path) is not created: $($_.Exception.Message)"
        return $false
    }
    Write-Verbose "Configuration of the domain created: $($state.Path)"
    $true
}

# The account of $Connection is an administrator of the domain: Domain Admins or Enterprise Admins
# (by the SID of the group, whatever its name in the language of the domain controller), or
# Administrators, in its groups (tokenGroups). $false when they cannot be read.
function Test-OADUCDomainAdministrator {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)] $Connection,
        [Parameter(Mandatory)] [string]$DomainDistinguishedName,
        [string]$Account
    )

    if (-not $Account -or $Account -eq 'Anonymous') { return $false }
    try {
        $sids = Get-OADUCAccountGroupSid -Connection $Connection -DomainDistinguishedName $DomainDistinguishedName -Account $Account
    } catch {
        Write-Verbose "The groups of $Account cannot be read: $($_.Exception.Message)"
        return $false
    }
    [bool]@($sids | Where-Object { $_ -match '^S-1-5-21-\d+-\d+-\d+-(512|519)$' -or $_ -eq 'S-1-5-32-544' }).Count
}
