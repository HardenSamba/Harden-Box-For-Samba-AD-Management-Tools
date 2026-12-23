#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# Test-PSGPOUpdate: the version loaded compared with the releases of HMAD on GitHub, as semantic
# versions; GitHub (Get-HMADRelease) and PSResourceGet are mocked.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    Describe 'Semantic versions' {
        It 'Puts a prerelease before its release, and sorts the prereleases by their label' {
            $alpha = ConvertTo-PSGPOSemanticVersion -Version '0.1.4' -Prerelease 'alpha'
            $alpha.ToString() | Should -Be '0.1.4-alpha'
            $alpha -lt (ConvertTo-PSGPOSemanticVersion -Version '0.1.4' -Prerelease 'beta') | Should -BeTrue
            (ConvertTo-PSGPOSemanticVersion -Version '0.1.4' -Prerelease 'beta') -lt (ConvertTo-PSGPOSemanticVersion -Version '0.1.4') | Should -BeTrue
            (ConvertTo-PSGPOSemanticVersion -Version '0.1.3') -lt $alpha | Should -BeTrue
            (ConvertTo-PSGPOSemanticVersion -Version '1.2' -Prerelease '').ToString() | Should -Be '1.2.0'
        }

        It 'Compares the versions of the add-ons, four numbers then the prerelease label' {
            ConvertTo-PSGPOCoreVersion '0.4' | Should -Be ([version]'0.4.0.0')
            ConvertTo-PSGPOCoreVersion '0.4.0' | Should -Be (ConvertTo-PSGPOCoreVersion '0.4.0.0') -Because 'what a manifest requires is compared as four numbers'
            Test-PSGPONewerVersion -Version '1.0.0.1' -Than '1.0.0' | Should -BeTrue
            Test-PSGPONewerVersion -Version '1.0' -Prerelease 'beta' -Than '1.0.0' | Should -BeFalse
            Test-PSGPONewerVersion -Version '1.0.0' -Than '1.0' -ThanPrerelease 'rc' | Should -BeTrue
            Test-PSGPONewerVersion -Version '1.0.0' -Prerelease 'beta' -Than '1.0.0' -ThanPrerelease 'alpha' | Should -BeTrue
            Test-PSGPONewerVersion -Version '0.9.9' -Than '1.0.0' -ThanPrerelease 'alpha' | Should -BeFalse
        }

        It 'Reads the version of the module loaded, with its prerelease label' {
            $Manifest = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1')
            $Expected = $Manifest.ModuleVersion + $(if ($Manifest.PrivateData.PSData.Prerelease) { "-$($Manifest.PrivateData.PSData.Prerelease)" })
            (Get-PSGPOModuleVersion).Version.ToString() | Should -Be $Expected
        }
    }

    Describe 'Test-PSGPOUpdate' {
        BeforeEach {
            # The version loaded, and the releases of HMAD on GitHub.
            $script:Installed = '0.1.4-alpha'
            $script:Published = @([pscustomobject]@{ Version = [semver]'0.1.4-beta'; PublishedDate = [datetime]'2026-11-02'; ReleaseNotes = 'https://github.com/HardenSamba/x/releases/tag/v0.1.4-beta' })
            Mock Get-PSGPOModuleVersion { [pscustomobject]@{ Version = [semver]$script:Installed; Path = 'C:\Users\me\Documents\PowerShell\Modules\HMAD\0.1.4' } }
            Mock Get-HMADRelease { $script:Published }
            Mock Find-PSResource { throw 'The repositories of PSResourceGet are read with -Repository only.' }
            Mock Get-InstalledPSResource { [pscustomobject]@{ Name = 'HMAD'; InstalledLocation = 'C:\Users\me\Documents\PowerShell\Modules' } }
        }

        It 'Finds a newer prerelease among the releases, and gives the command that opens it' {
            $Result = Test-PSGPOUpdate
            $Result.PSObject.TypeNames[0] | Should -Be 'PSGPOTools.Update'
            $Result.Name | Should -Be 'HMAD'
            $Result.InstalledVersion | Should -Be '0.1.4-alpha'
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.UpdateAvailable | Should -BeTrue
            $Result.UpdateCommand | Should -Be "Start-Process 'https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases/tag/v0.1.4-beta'"
            $Result.Published | Should -Be ([datetime]'2026-11-02')
            $Result.Repository | Should -Be 'GitHub'
            Test-PSGPOUpdate -Quiet | Should -BeTrue
            Should -Invoke Find-PSResource -Times 0 -Exactly -Because 'HMAD is not on the PowerShell Gallery: its name there could be anybody''s'
        }

        It 'Says when the version loaded is the latest, or newer than the releases' {
            $script:Installed = '0.1.4-beta'
            $Result = Test-PSGPOUpdate
            $Result.UpdateAvailable | Should -BeFalse
            $Result.UpdateCommand | Should -BeNullOrEmpty
            $script:Installed = '0.2.0-alpha'
            Test-PSGPOUpdate -Quiet | Should -BeFalse
        }

        It 'Compares a stable version with the stable ones only, unless -Prerelease' {
            $script:Installed = '0.1.3'
            $script:Published += [pscustomobject]@{ Version = [semver]'0.1.3'; PublishedDate = [datetime]'2026-10-01'; ReleaseNotes = '' }
            (Test-PSGPOUpdate).LatestVersion | Should -Be '0.1.3'
            Test-PSGPOUpdate -Quiet | Should -BeFalse
            $Result = Test-PSGPOUpdate -Prerelease
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.UpdateAvailable | Should -BeTrue
        }

        It 'Reads the repository of the company it is given' {
            Mock Find-PSResource { [pscustomobject]@{ Version = [version]'0.1.4'; Prerelease = 'beta'; PublishedDate = [datetime]'2026-11-02'; ReleaseNotes = 'Notes' } }
            $Result = Test-PSGPOUpdate -Repository Internal
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.Repository | Should -Be 'Internal'
            $Result.ReleaseNotes | Should -Be 'Notes'
            $Result.UpdateCommand | Should -Be 'Update-PSResource -Name HMAD -Prerelease -Repository Internal'
            Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'HMAD' -and $Repository -eq 'Internal' -and $Prerelease }
            Mock Get-InstalledPSResource { }
            (Test-PSGPOUpdate -Repository Internal).UpdateCommand | Should -Be 'Install-PSResource -Name HMAD -Prerelease -Repository Internal'
            Mock Get-InstalledPSResource { throw 'no store' }
            (Test-PSGPOUpdate -Repository Internal).UpdateCommand | Should -Be 'Install-PSResource -Name HMAD -Prerelease -Repository Internal'
        }

        It 'Says why what is published cannot be read' {
            Mock Get-HMADRelease { throw 'No such host is known.' }
            { Test-PSGPOUpdate } | Should -Throw -ExpectedMessage 'https://github.com/*/releases cannot be read*No such host is known.'
            Mock Get-HMADRelease { }
            { Test-PSGPOUpdate } | Should -Throw -ExpectedMessage 'HMAD is not published in https://github.com/*'
            Mock Find-PSResource { }
            { Test-PSGPOUpdate -Repository Internal } | Should -Throw -ExpectedMessage 'HMAD is not published in the repository Internal.'
        }
    }

    Describe 'The releases of HMAD' {
        It 'Reads the versions of the tags, never a draft nor a tag that is not a version' {
            Mock Invoke-RestMethod {
                [pscustomobject]@{ tag_name = 'v1.0.1'; draft = $false; published_at = '2027-01-10T10:00:00Z'; html_url = 'https://github.com/x/releases/tag/v1.0.1' }
                [pscustomobject]@{ tag_name = 'v2.0.0'; draft = $true; published_at = $null; html_url = '' }
                [pscustomobject]@{ tag_name = 'nightly'; draft = $false; published_at = '2027-01-10T10:00:00Z'; html_url = '' }
                [pscustomobject]@{ tag_name = '1.0.0-preview1'; draft = $false; published_at = '2026-12-24T10:00:00Z'; html_url = '' }
            }
            $Releases = @(Get-HMADRelease)
            @($Releases | ForEach-Object { "$($_.Version)" }) | Should -Be @('1.0.1', '1.0.0-preview1')
            $Releases[0].PublishedDate | Should -BeOfType [datetime]
            @(Find-HMADPublishedVersion | ForEach-Object { "$($_.Version)" }) | Should -Be @('1.0.1')
            Should -Invoke Invoke-RestMethod -Times 2 -Exactly -ParameterFilter { $Uri -like 'https://api.github.com/repos/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases*' }
        }
    }

    Describe 'At the import of the module' {
        BeforeEach {
            $script:Cache = Join-Path $TestDrive 'UpdateCheck.json'
            Remove-Item -LiteralPath $script:Cache -ErrorAction SilentlyContinue
            $script:Skip = $env:PSGPOTOOLS_SKIP_UPDATE_CHECK
            $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = $null
            $script:Installed = '0.1.5-alpha'
            $script:Gallery = @([semver]'0.1.4-alpha', [semver]'0.1.6-alpha', [semver]'0.1.3')
            Mock Get-PSGPOUpdateCheckPath { $script:Cache }
            Mock Get-PSGPOModuleVersion { [pscustomobject]@{ Version = [semver]$script:Installed; Path = 'C:\Users\me\Documents\PowerShell\Modules\HMAD\0.1.5' } }
            Mock Get-PSGPOReleaseVersion { $script:Gallery }
            Mock Get-InstalledPSResource { [pscustomobject]@{ Name = 'HMAD'; InstalledLocation = 'C:\Users\me\Documents\PowerShell\Modules' } }
            Mock Test-PSGPOUpdateCheckSkipped { $false }
        }
        AfterEach { $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = $script:Skip }

        It 'Gives the version, and the command that installs a newer one' {
            $Message = @(Write-PSGPOImportBanner 6>&1).MessageData -join "`n"
            $Message | Should -BeLike "HMAD 0.1.5-alpha`nHMAD 0.1.6-alpha is available: Start-Process 'https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases/tag/v0.1.6-alpha', then open a new PowerShell session.*"
        }

        It 'Reads the Gallery once a day, and keeps its answer' {
            $null = Write-PSGPOImportBanner 6>&1
            $null = Write-PSGPOImportBanner 6>&1
            Should -Invoke Get-PSGPOReleaseVersion -Times 1 -Exactly
            $Kept = Get-Content -LiteralPath $script:Cache -Raw | ConvertFrom-Json
            $Kept.Latest | Should -Be '0.1.6-alpha'
            $Kept.LatestStable | Should -Be '0.1.3'
            # A day later, the Gallery is read again.
            $Kept.Checked = [datetime]::UtcNow.AddDays(-2).ToString('o')
            Set-Content -LiteralPath $script:Cache -Value ($Kept | ConvertTo-Json)
            $null = Write-PSGPOImportBanner 6>&1
            Should -Invoke Get-PSGPOReleaseVersion -Times 2 -Exactly
        }

        It 'Compares a stable version with the stable ones only' {
            $script:Installed = '0.1.3'
            @(Write-PSGPOImportBanner 6>&1).MessageData | Should -Be 'HMAD 0.1.3'
        }

        It 'Gives the version only when the Gallery cannot be read, or the check is skipped' {
            Mock Get-PSGPOReleaseVersion { throw 'No such host is known.' }
            @(Write-PSGPOImportBanner 6>&1).MessageData | Should -Be 'HMAD 0.1.5-alpha'
            Mock Get-PSGPOReleaseVersion { $script:Gallery }
            Mock Test-PSGPOUpdateCheckSkipped { $true }
            @(Write-PSGPOImportBanner 6>&1).MessageData | Should -Be 'HMAD 0.1.5-alpha'
            Should -Invoke Get-PSGPOReleaseVersion -Times 1 -Exactly -Because 'only the read that failed, none once skipped'
        }

        It 'Keeps for an hour that the Gallery cannot be read: no wait at each import without network' {
            Mock Get-PSGPOReleaseVersion { throw 'The request was canceled due to the configured HttpClient.Timeout of 3 seconds elapsing.' }
            @(Write-PSGPOImportBanner 6>&1).MessageData | Should -Be 'HMAD 0.1.5-alpha'
            @(Write-PSGPOImportBanner 6>&1).MessageData | Should -Be 'HMAD 0.1.5-alpha'
            Should -Invoke Get-PSGPOReleaseVersion -Times 1 -Exactly
            (Get-Content -LiteralPath $script:Cache -Raw | ConvertFrom-Json).Failed | Should -BeTrue
            # An hour later, the Gallery is read again.
            $Kept = Get-Content -LiteralPath $script:Cache -Raw | ConvertFrom-Json
            $Kept.Checked = [datetime]::UtcNow.AddHours(-2).ToString('o')
            Set-Content -LiteralPath $script:Cache -Value ($Kept | ConvertTo-Json)
            Mock Get-PSGPOReleaseVersion { $script:Gallery }
            @(Write-PSGPOImportBanner 6>&1).MessageData -join "`n" | Should -BeLike '*0.1.6-alpha is available*'
        }

        It 'Never fails the import' {
            Mock Get-PSGPOModuleVersion { throw 'unreadable manifest' }
            { Write-PSGPOImportBanner 6>$null } | Should -Not -Throw
        }
    }

    Describe 'The version in the status bar of the consoles' {
        BeforeEach {
            $script:Latest = [semver]'0.1.6-alpha'
            Mock Get-PSGPOModuleVersion { [pscustomobject]@{ Version = [semver]'0.1.5-alpha'; Path = 'C:\Users\me\Documents\PowerShell\Modules\HMAD\0.1.5' } }
            Mock Get-PSGPOLatestVersion { $script:Latest }
            Mock Get-InstalledPSResource { [pscustomobject]@{ Name = 'HMAD'; InstalledLocation = 'C:\Users\me\Documents\PowerShell\Modules' } }
            Mock Test-PSGPOUpdateCheckSkipped { $false }
        }

        It 'Shows a newer version with an orange dot, its command in the tooltip' {
            $Item = Get-PSGPOVersionStatusItem
            $Item | Should -BeOfType [AvaloniaStatusItem]
            $Item.Text | Should -Be 'HMAD 0.1.5-alpha: 0.1.6-alpha available'
            $Item.ToolTip | Should -BeLike '*Start-Process ''https://github.com/HardenSamba/*/releases/tag/v0.1.6-alpha''*'
            $Item.HasBadge | Should -BeTrue
            $Item.BadgeBrush | Should -Be '#CA5010'
        }

        It 'Shows the latest version with a green dot, and grey when the Gallery is not read' {
            $script:Latest = [semver]'0.1.5-alpha'
            $Item = Get-PSGPOVersionStatusItem
            $Item.Text | Should -Be 'HMAD 0.1.5-alpha'
            $Item.BadgeBrush | Should -Be '#107C10'
            $script:Latest = $null
            (Get-PSGPOVersionStatusItem).BadgeBrush | Should -Be '#8A8886'
            Mock Test-PSGPOUpdateCheckSkipped { $true }
            $script:Latest = [semver]'0.1.6-alpha'
            (Get-PSGPOVersionStatusItem).BadgeBrush | Should -Be '#8A8886'
            Should -Invoke Get-PSGPOLatestVersion -Times 2 -Exactly -Because 'the Gallery is not read when the check is off'
        }
    }

    Describe 'When the import reads the Gallery' {
        BeforeEach { $script:Skip = $env:PSGPOTOOLS_SKIP_UPDATE_CHECK }
        AfterEach { $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = $script:Skip }

        It 'Skips the check with PSGPOTOOLS_SKIP_UPDATE_CHECK=1, and in a CI' {
            $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = '1'
            Test-PSGPOUpdateCheckSkipped | Should -BeTrue
            $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = $null
            $ci = $env:CI
            try { $env:CI = 'true'; Test-PSGPOUpdateCheckSkipped | Should -BeTrue } finally { $env:CI = $ci }
            # The variable of the other part of HMAD: one module reads the releases for both.
            $before = $env:OADUC_SKIP_UPDATE_CHECK
            try { $env:OADUC_SKIP_UPDATE_CHECK = '1'; Test-PSGPOUpdateCheckSkipped | Should -BeTrue } finally { $env:OADUC_SKIP_UPDATE_CHECK = $before }
        }

        It 'Skips the check in the worker of a window, and leaves the environment of the process as it is' {
            $Saved = @{}
            foreach ($Name in 'PSGPOTOOLS_SKIP_UPDATE_CHECK', 'OADUC_SKIP_UPDATE_CHECK') { $Saved[$Name] = [Environment]::GetEnvironmentVariable($Name); [Environment]::SetEnvironmentVariable($Name, $null) }
            $Worker = New-PSGPOWindowWorker
            try {
                $null = $Worker.PowerShell.EndInvoke($Worker.Handle)
                $env:PSGPOTOOLS_SKIP_UPDATE_CHECK | Should -BeNullOrEmpty
                $env:OADUC_SKIP_UPDATE_CHECK | Should -BeNullOrEmpty
                $Worker.PowerShell.Commands.Clear()
                $null = $Worker.PowerShell.AddScript('& (Get-Module HMAD) { $env:CI = $null; Test-PSGPOUpdateCheckSkipped; Test-OADUCUpdateCheckSkipped }')
                @($Worker.PowerShell.Invoke()) | Should -Be $true, $true
                Get-Variable -Name 'HMADWorker' -Scope Global -ErrorAction Ignore | Should -BeNullOrEmpty
            } finally {
                Remove-PSGPOWindowWorker -Worker $Worker
                foreach ($Name in $Saved.Keys) { [Environment]::SetEnvironmentVariable($Name, $Saved[$Name]) }
            }
        }
    }
}
