<#
    Where HMAD is published: the releases of its repository on GitHub say its versions, whatever it was
    installed from. The command that updates it is the one of what installed it: apt for the Debian
    package, PSResourceGet or PowerShellGet for the PowerShell Gallery, the page of the release for an
    archive. A repository of PSResourceGet the company runs (Test-PSGPOUpdate -Repository Internal) is
    read when it is given.

    Test-PSGPOUpdate, Test-OADUCUpdate, the status bar of the consoles and the import of the
    module all read it here.
#>

$script:HMADRepository = 'HardenSamba/Harden-Box-For-Samba-AD-Management-Tools'

# The page of a release of HMAD, or the one of the releases.
function Get-HMADReleaseUri {
    [CmdletBinding()]
    [OutputType([string])]
    param([semver]$Version)

    "https://github.com/$script:HMADRepository/releases$(if ($Version) { "/tag/v$Version" })"
}

# The releases of HMAD on GitHub (never its drafts): the version of their tag (v1.0.0-preview1),
# their date and their page.
function Get-HMADRelease {
    [CmdletBinding()]
    param([int]$TimeoutSeconds = 8)

    $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/$script:HMADRepository/releases?per_page=50" -TimeoutSec $TimeoutSeconds -ErrorAction Stop
    foreach ($release in @($releases)) {
        if ($release.draft) { continue }
        $version = $null
        if (-not [semver]::TryParse("$($release.tag_name)".TrimStart('v'), [ref]$version)) { continue }
        [pscustomobject]@{ Version = $version; PublishedDate = $release.published_at -as [datetime]; ReleaseNotes = "$($release.html_url)" }
    }
}

# What is published of HMAD: its releases on GitHub, or the packages of a repository of
# PSResourceGet. The prereleases with -Prerelease only.
function Find-HMADPublishedVersion {
    [CmdletBinding()]
    param([string]$Repository, [switch]$Prerelease)

    if ($Repository) {
        foreach ($resource in @(Find-PSResource -Name 'HMAD' -Repository $Repository -Prerelease:$Prerelease -ErrorAction Stop)) {
            [pscustomobject]@{
                Version = ConvertTo-PSGPOSemanticVersion -Version $resource.Version -Prerelease $resource.Prerelease
                PublishedDate = $resource.PublishedDate
                ReleaseNotes = "$($resource.ReleaseNotes)"
            }
        }
        return
    }
    @(Get-HMADRelease) | Where-Object { $Prerelease -or -not $_.Version.PreReleaseLabel }
}

# Whether a folder is the module of the Debian package (CI/debian), given as such or by the link of the
# package in the folder of the modules of every user.
function Test-HMADDebianPackage {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$Path)

    $target = try { [System.IO.Directory]::ResolveLinkTarget($Path, $true).FullName } catch { Write-Verbose "$Path is not a link: $($_.Exception.Message)" }
    if (-not $target) { $target = $Path }
    $target.StartsWith('/usr/lib/hmad/', [System.StringComparison]::Ordinal)
}

# Whether apt has a source that offers the package of HMAD: a package installed from the file of a release
# has none, and apt then answers that HMAD is up to date; the suite stable never has a preview.
function Test-HMADAptSource {
    [CmdletBinding()]
    [OutputType([bool])]
    param([switch]$Prerelease, [string]$Path = '/etc/apt')

    $files = @(Join-Path $Path 'sources.list') + @(Get-ChildItem -LiteralPath (Join-Path $Path 'sources.list.d') -File -ErrorAction Ignore | Where-Object Extension -In '.list', '.sources' | ForEach-Object { $_.FullName })
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        try {
            $lines = @([System.IO.File]::ReadAllLines($file) | Where-Object { $_ -notmatch '^\s*#' })
        } catch {
            # The file the documentation makes is taken for a source of HMAD; another one is not its.
            Write-Verbose "$file cannot be read: $($_.Exception.Message)"
            if ([System.IO.Path]::GetFileNameWithoutExtension($file) -eq 'hmad') { return $true }
            continue
        }
        # A source is a paragraph in a .sources file, a line in the others.
        foreach ($source in $(if ($file.EndsWith('.sources')) { ($lines -join "`n") -split '\n\s*\n' } else { $lines })) {
            if ($source -notmatch 'hardensamba-hmad\.gpg|/Harden-Box-For-Samba-AD-Management-Tools/apt') { continue }
            $suites = if ($file.EndsWith('.sources')) {
                if ($source -match '(?im)^Enabled:\s*(no|false|off|0)\s*$') { continue }
                [regex]::Match($source, '(?im)^Suites:(.*)$').Groups[1].Value
            } else {
                [regex]::Match($source, '^\s*deb\s+(?:\[[^\]]*\]\s*)?\S+\s+(\S+)').Groups[1].Value
            }
            $suites = @(-split $suites)
            if ($suites -contains 'preview' -or (-not $Prerelease -and $suites -contains 'stable')) { return $true }
        }
    }
    $false
}

# Whether Install-Module (PowerShellGet) installed this module from the PowerShell Gallery: the file it
# writes in the folder names that folder, where PSResourceGet names the one above. PSResourceGet
# does not find a prerelease installed this way.
function Test-HMADGalleryModule {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [string]$Path)

    $file = Join-Path $Path 'PSGetModuleInfo.xml'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $false }
    try {
        $information = Import-Clixml -LiteralPath $file
        $information.Repository -eq 'PSGallery' -and "$($information.InstalledLocation)".TrimEnd('\', '/') -eq $Path.TrimEnd('\', '/')
    } catch {
        Write-Verbose "$file cannot be read: $($_.Exception.Message)"
        $false
    }
}

# The command that updates HMAD: the one of what installed it (apt; Update-PSResource or Update-Module
# from the PowerShell Gallery), else its release opened in the browser; the one of PSResourceGet for a
# repository of the company (Update-PSResource when HMAD was installed from it). The add-ons
# installed by PSResourceGet are updated with it. PSResourceGet reads and updates the modules of the
# user, or those of all the users when it is told to (-Scope AllUsers), never both.
function Get-HMADUpdateCommand {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$InstalledPath,
        [Parameter(Mandatory)] [semver]$Installed,
        [Parameter(Mandatory)] [semver]$Latest,
        [string]$Repository,
        # The add-ons that follow a repository (Get-PSGPOGalleryAddOn): their Name and ModuleBase.
        [object[]]$AddOn = @()
    )

    $found = @()
    try {
        $wanted = @('HMAD') + @($AddOn | ForEach-Object { $_.Name })
        $found = @(foreach ($scope in 'CurrentUser', 'AllUsers') {
                # One name not installed is an error of PSResourceGet: the others are still listed.
                Get-InstalledPSResource -Name $wanted -Scope $scope -ErrorAction SilentlyContinue |
                    ForEach-Object { [pscustomobject]@{ Name = $_.Name; Location = "$($_.InstalledLocation)"; Repository = $_.Repository; Scope = $scope } }
            })
    } catch {
        Write-Verbose "The modules installed by PSResourceGet cannot be read: $($_.Exception.Message)"
    }
    $find = { param([string]$Name, [string]$Path) $found | Where-Object { $_.Name -eq $Name -and $_.Location -and $Path.StartsWith($_.Location, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1 }
    $resource = & $find 'HMAD' $InstalledPath
    $addOns = @(foreach ($item in $AddOn) { & $find $item.Name $item.ModuleBase })
    $options = "$(if ($Latest.PreReleaseLabel) { ' -Prerelease' })$(if ($Repository) { " -Repository $Repository" })"

    $first = if ($Repository) {
        if (-not $resource) { $resource = [pscustomobject]@{ Name = 'HMAD'; Scope = 'CurrentUser'; Missing = $true } }
        $addOns = @($resource) + $addOns
    } elseif ($Latest -gt $Installed) {
        if ((Test-HMADDebianPackage -Path $InstalledPath) -and (Test-HMADAptSource -Prerelease:([bool]$Latest.PreReleaseLabel))) { 'sudo apt update && sudo apt install hmad' }
        elseif ($resource.Repository -eq 'PSGallery') { $addOns = @($resource) + $addOns }
        elseif (-not $resource -and (Test-HMADGalleryModule -Path $InstalledPath)) { "Update-Module -Name HMAD$(if ($Latest.PreReleaseLabel) { ' -AllowPrerelease' })" }
        else { "Start-Process '$(Get-HMADReleaseUri -Version $Latest)'" }
    }
    # One command for each scope, the one of HMAD first.
    $others = foreach ($scope in @($addOns.Scope | Select-Object -Unique)) {
        $group = @($addOns | Where-Object Scope -EQ $scope)
        $verb = if ($group[0].PSObject.Properties['Missing']) { 'Install' } else { 'Update' }
        "$verb-PSResource -Name $($group.Name -join ', ')$options$(if ($scope -eq 'AllUsers') { ' -Scope AllUsers' })"
    }
    @(@($first) + @($others) | Where-Object { $_ }) -join '; '
}
