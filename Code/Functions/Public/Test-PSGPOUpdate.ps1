function Test-PSGPOUpdate {
    <#
    .SYNOPSIS
        Tells whether a newer version of HMAD, or of its add-ons, is published.
    .DESCRIPTION
        Compares the version of HMAD loaded in the session with the latest release of its repository
        on GitHub, as semantic versions: a prerelease comes before its release (1.0.0-preview1
        before 1.0.0), and the prereleases sort by their label (alpha, beta, rc). -Repository gives
        a repository of PSResourceGet your company runs instead.

        The prereleases count when the version loaded is one, or with -Prerelease; a stable version
        is otherwise only compared with the stable ones. The result gives the command that updates
        HMAD: Update-PSResource or Update-Module when it was installed from the PowerShell Gallery,
        apt when it was from its APT repository, else its release opened in the browser; with
        -Repository, Update-PSResource when HMAD was installed from it and Install-PSResource
        otherwise.

        The add-ons installed that follow a repository (their manifest requires a minimum version
        of HMAD, ModuleVersion) are compared too, in AddOns, with the one of -Repository, else the
        PowerShell Gallery. An add-on whose package brings HMAD (its manifest requires one version
        of HMAD only, RequiredVersion) is named in Package: HMAD is updated with that package, so
        UpdateAvailable is false and no command is given.

        Nothing is installed: the command only reads what is published.
    .PARAMETER Prerelease
        Takes the prereleases into account, even when the version loaded is stable.
    .PARAMETER Quiet
        Returns $true when a newer version of HMAD or of an add-on is published, $false otherwise,
        instead of the details.
    .PARAMETER Repository
        Repository of PSResourceGet to look in (Get-PSResourceRepository), instead of the releases
        of HMAD on GitHub.
    .EXAMPLE
        Test-PSGPOUpdate
    .EXAMPLE
        (Test-PSGPOUpdate).AddOns
    .EXAMPLE
        if (Test-PSGPOUpdate -Repository Internal -Quiet) { Update-PSResource -Name HMAD -Repository Internal }
    .OUTPUTS
        PSGPOTools.Update
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/test-psgpoupdate.md
    #>
    [CmdletBinding()]
    [OutputType('PSGPOTools.Update', [bool])]
    param(
        [switch]$Prerelease,
        [switch]$Quiet,
        [string]$Repository
    )

    $installed = Get-PSGPOModuleVersion
    $withPrerelease = $Prerelease -or [bool]$installed.Version.PreReleaseLabel
    $source = if ($Repository) { "the repository $Repository" } else { Get-HMADReleaseUri }
    try {
        $published = @(Find-HMADPublishedVersion -Repository $Repository -Prerelease:$withPrerelease)
    } catch {
        throw "$source cannot be read, the version of HMAD there is unknown: $($_.Exception.GetBaseException().Message)"
    }
    $latest = $published | Sort-Object Version -Descending | Select-Object -First 1
    if (-not $latest) { throw "HMAD is not published in $source." }

    # The add-ons that follow a repository, each with its latest version there: none when it is not
    # published there.
    $addOnRepository = if ($Repository) { $Repository } else { 'PSGallery' }
    $addOns = @(foreach ($module in @(Get-PSGPOGalleryAddOn)) {
            $label = "$($module.PrivateData.PSData.Prerelease)"
            $newest = $null
            try {
                $newest = @(Find-PSResource -Name $module.Name -Repository $addOnRepository -Prerelease:$withPrerelease -ErrorAction Stop) |
                    Sort-Object -Property { ConvertTo-PSGPOCoreVersion "$($_.Version)" }, { ConvertTo-PSGPOSemanticVersion -Version '0.0.0' -Prerelease $_.Prerelease } -Descending |
                    Select-Object -First 1
            } catch {
                Write-Verbose "$($module.Name) is not found in the repository ${addOnRepository}: $($_.Exception.GetBaseException().Message)"
            }
            [pscustomobject]@{
                Name = $module.Name
                InstalledVersion = "$($module.Version)$(if ($label) { "-$label" })"
                LatestVersion = if ($newest) { "$($newest.Version)$(if ($newest.Prerelease) { "-$($newest.Prerelease)" })" }
                UpdateAvailable = [bool]($newest -and (Test-PSGPONewerVersion -Version $newest.Version -Prerelease $newest.Prerelease -Than $module.Version -ThanPrerelease $label))
            }
        })
    $package = @(Get-PSGPOPackageAddOn | ForEach-Object { $_.Name })

    $available = -not $package.Count -and ($latest.Version -gt $installed.Version -or [bool]@($addOns | Where-Object UpdateAvailable).Count)
    if ($Quiet) { return $available }

    [pscustomobject]@{
        PSTypeName = 'PSGPOTools.Update'
        Name = 'HMAD'
        InstalledVersion = $installed.Version.ToString()
        LatestVersion = $latest.Version.ToString()
        UpdateAvailable = $available
        Published = $latest.PublishedDate
        Repository = $(if ($Repository) { $Repository } else { 'GitHub' })
        ReleaseNotes = $latest.ReleaseNotes
        UpdateCommand = if ($available) { Get-PSGPOUpdateCommand -InstalledPath $installed.Path -Latest $latest.Version -Repository $Repository }
        AddOns = $addOns
        Package = $package -join ', '
    }
}
