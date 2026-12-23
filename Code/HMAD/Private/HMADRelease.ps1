<#
    Where HMAD is published: the releases of its repository on GitHub, and not the PowerShell
    Gallery, where the name HMAD belongs to nobody yet: a command that installs HMAD from there
    would install whatever somebody else publishes under that name. A repository of PSResourceGet
    the company runs (Test-PSGPOUpdate -Repository Internal) is read when it is given.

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

# The command that updates HMAD: its release opened in the browser, or the one of PSResourceGet
# for a repository of the company (Update-PSResource when HMAD was installed from it). The
# add-ons installed by PSResourceGet are updated with it.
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

    $names = @()
    $fromRepository = $false
    try {
        # One name not installed is an error of PSResourceGet: the others are still listed.
        $resources = @(Get-InstalledPSResource -Name (@('HMAD') + @($AddOn | ForEach-Object { $_.Name })) -ErrorAction SilentlyContinue)
        $within = { param($Resource, [string]$Path) $Resource.InstalledLocation -and $Path.StartsWith($Resource.InstalledLocation, [System.StringComparison]::OrdinalIgnoreCase) }
        $fromRepository = [bool]@($resources | Where-Object { $_.Name -eq 'HMAD' -and (& $within $_ $InstalledPath) })
        $names = @(foreach ($item in $AddOn) {
                if (@($resources | Where-Object { $_.Name -eq $item.Name -and (& $within $_ $item.ModuleBase) }).Count) { $item.Name }
            })
    } catch {
        Write-Verbose "The modules installed by PSResourceGet cannot be read: $($_.Exception.Message)"
    }
    $label = if ($Latest.PreReleaseLabel) { ' -Prerelease' }
    if ($Repository) {
        return '{0}-PSResource -Name {1}{2} -Repository {3}' -f $(if ($fromRepository) { 'Update' } else { 'Install' }), ((@('HMAD') + $names) -join ', '), $label, $Repository
    }
    @(
        if ($Latest -gt $Installed) { "Start-Process '$(Get-HMADReleaseUri -Version $Latest)'" }
        if ($names.Count) { "Update-PSResource -Name $($names -join ', ')$label" }
    ) -join '; '
}
