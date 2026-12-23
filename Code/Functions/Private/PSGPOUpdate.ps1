<#
    Versions of HMAD, as semantic versions (0.1.4-alpha): the one loaded, and those published
    (Test-PSGPOUpdate, HMADRelease.ps1). A prerelease comes before its release (0.1.4-alpha < 0.1.4), and the
    prereleases sort by their label (alpha < beta < rc).
#>

# A semantic version from the version and the prerelease label of a manifest or of the Gallery.
function ConvertTo-PSGPOSemanticVersion {
    [CmdletBinding()]
    [OutputType([semver])]
    param(
        [Parameter(Mandatory)] [version]$Version,
        [AllowNull()] [AllowEmptyString()] [string]$Prerelease
    )

    $label = "$Prerelease".Trim().TrimStart('-')
    [semver]::new($Version.Major, [Math]::Max($Version.Minor, 0), [Math]::Max($Version.Build, 0), $(if ($label) { $label } else { $null }))
}

# The version of the module loaded, and the folder it is loaded from.
function Get-PSGPOModuleVersion {
    [CmdletBinding()]
    param()

    # The manifest itself: while the module is imported, its PSModuleInfo has no version yet (0.0).
    $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'HMAD.psd1')
    [pscustomobject]@{
        Version = ConvertTo-PSGPOSemanticVersion -Version $manifest.ModuleVersion -Prerelease $manifest.PrivateData.PSData.Prerelease
        Path = $PSScriptRoot
    }
}

# The command that updates HMAD and the add-ons that follow a repository (Get-PSGPOGalleryAddOn).
function Get-PSGPOUpdateCommand {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$InstalledPath,
        [Parameter(Mandatory)] [semver]$Latest,
        [string]$Repository
    )

    $addOns = @(try { Get-PSGPOGalleryAddOn } catch { Write-Verbose "The add-ons cannot be read: $($_.Exception.Message)" })
    Get-HMADUpdateCommand -InstalledPath $InstalledPath -Installed (Get-PSGPOModuleVersion).Version -Latest $Latest -Repository $Repository -AddOn $addOns
}

# Whether a version is newer than another: its numbers first (four, the missing ones 0), then its
# prerelease label (a release comes after its prereleases). For the add-ons, whose version can
# have four numbers.
function Test-PSGPONewerVersion {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)] [version]$Version,
        [AllowNull()] [AllowEmptyString()] [string]$Prerelease,
        [Parameter(Mandatory)] [version]$Than,
        [AllowNull()] [AllowEmptyString()] [string]$ThanPrerelease
    )

    $numbers = ConvertTo-PSGPOCoreVersion "$Version"
    $thanNumbers = ConvertTo-PSGPOCoreVersion "$Than"
    if ($numbers -ne $thanNumbers) { return $numbers -gt $thanNumbers }
    (ConvertTo-PSGPOSemanticVersion -Version '0.0.0' -Prerelease $Prerelease) -gt (ConvertTo-PSGPOSemanticVersion -Version '0.0.0' -Prerelease $ThanPrerelease)
}

# Where the import of the module keeps what it last read of the releases of HMAD:
# <local data>/HMAD/UpdateCheck.json.
function Get-PSGPOUpdateCheckPath {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $data = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if (-not $data) { $data = Join-Path $HOME '.local' 'share' }
    Join-Path $data 'HMAD' 'UpdateCheck.json'
}

# The versions of HMAD released (a few seconds at most: the import does not wait for a slow network).
function Get-PSGPOReleaseVersion {
    [CmdletBinding()]
    [OutputType([semver])]
    param([int]$TimeoutSeconds = 8)

    Get-HMADRelease -TimeoutSeconds $TimeoutSeconds | ForEach-Object { $_.Version }
}

# The latest release for this version of HMAD (the prereleases count for a
# prerelease), read at most once a day: the answer is kept in UpdateCheck.json. $null when
# GitHub cannot be read; that is kept for an hour, so that a computer without network does not
# wait for it at each import and each console.
function Get-PSGPOLatestVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [semver]$Installed,
        [TimeSpan]$MaxAge = [TimeSpan]::FromDays(1),
        [TimeSpan]$FailedMaxAge = [TimeSpan]::FromHours(1)
    )

    $path = Get-PSGPOUpdateCheckPath
    $cache = $null
    try { $cache = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { $cache = $null }
    # ConvertFrom-Json gives the date of the check as a DateTime (its time zone kept), else a text.
    $checked = [datetime]::MinValue
    $known = if ($cache.Checked -is [datetime]) { $checked = $cache.Checked; $true }
        else { [datetime]::TryParse("$($cache.Checked)", [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$checked) }
    $fresh = $cache -and $known -and [datetime]::UtcNow - $checked.ToUniversalTime() -lt $(if ($cache.Failed) { $FailedMaxAge } else { $MaxAge })
    if (-not $fresh) {
        $failed = $false
        try {
            $versions = @(Get-PSGPOReleaseVersion)
        } catch {
            Write-Verbose "The releases of HMAD cannot be read: $($_.Exception.GetBaseException().Message)"
            $failed = $true
            $versions = @()
        }
        $cache = [pscustomobject]@{
            Checked = [datetime]::UtcNow.ToString('o')
            Failed = $failed
            Latest = "$($versions | Sort-Object -Descending | Select-Object -First 1)"
            LatestStable = "$($versions | Where-Object { -not $_.PreReleaseLabel } | Sort-Object -Descending | Select-Object -First 1)"
        }
        try {
            $null = New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force -ErrorAction Stop
            Set-Content -LiteralPath $path -Value ($cache | ConvertTo-Json) -Encoding utf8 -ErrorAction Stop
        } catch {
            Write-Verbose "The releases of HMAD are not kept: $($_.Exception.Message)"
        }
    }
    if ($cache.Failed) { return $null }
    $latest = if ($Installed.PreReleaseLabel) { $cache.Latest } else { $cache.LatestStable }
    if ($latest) { [semver]$latest }
}

# The import does not read the releases: in a CI, in a non-interactive session, or with
# PSGPOTOOLS_SKIP_UPDATE_CHECK=1.
function Test-PSGPOUpdateCheckSkipped {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    # The variable of OADUC too: one module reads the releases for both.
    if ('1' -in $env:PSGPOTOOLS_SKIP_UPDATE_CHECK, $env:OADUC_SKIP_UPDATE_CHECK) { return $true }
    # The worker of a window: its runspace says so, since a variable of the environment is of the whole process.
    if (Get-Variable -Name 'HMADWorker' -Scope Global -ValueOnly -ErrorAction Ignore) { return $true }
    foreach ($name in 'CI', 'GITHUB_ACTIONS', 'TF_BUILD') { if ([Environment]::GetEnvironmentVariable($name)) { return $true } }
    if (-not [Environment]::UserInteractive) { return $true }
    [bool](@([Environment]::GetCommandLineArgs()) | Where-Object { $_ -match '^-(?i:noni|noninteractive)$' })
}

# What the import of the module says: its version, and the command that installs a newer one.
# Never fails the import.
function Write-PSGPOImportBanner {
    [CmdletBinding()]
    param()

    try {
        $installed = Get-PSGPOModuleVersion
        $message = "HMAD $($installed.Version)"
        $addOns = @(Find-PSGPOAddOn)
        foreach ($addOn in $addOns) { $message += " + $($addOn.Name -replace '^HMAD\.', '') $($addOn.Version)" }
        # An add-on whose package brings this HMAD: HMAD is updated with the package.
        if (-not @(Get-PSGPOPackageAddOn).Count -and -not (Test-PSGPOUpdateCheckSkipped)) {
            $latest = Get-PSGPOLatestVersion -Installed $installed.Version
            if ($latest -and $latest -gt $installed.Version) {
                $message += "`nHMAD $latest is available: $(Get-PSGPOUpdateCommand -InstalledPath $installed.Path -Latest $latest), then open a new PowerShell session. (Test-PSGPOUpdate for the details; PSGPOTOOLS_SKIP_UPDATE_CHECK=1 skips this check.)"
            }
        }
        Write-Information -MessageData $message -InformationAction Continue
    } catch {
        Write-Verbose "The version of HMAD is not shown: $($_.Exception.Message)"
    }
}
