#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# Test-OADUCUpdate: the version loaded compared with the releases of HMAD on GitHub, as semantic
# versions; GitHub (Get-HMADRelease) and PSResourceGet are mocked.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    Describe 'Semantic versions' {
        It 'Puts a prerelease before its release, and sorts the prereleases by their label' {
            $alpha = ConvertTo-OADUCSemanticVersion -Version '0.1.4' -Prerelease 'alpha'
            $alpha.ToString() | Should -Be '0.1.4-alpha'
            $alpha -lt (ConvertTo-OADUCSemanticVersion -Version '0.1.4' -Prerelease 'beta') | Should -BeTrue
            (ConvertTo-OADUCSemanticVersion -Version '0.1.4' -Prerelease 'beta') -lt (ConvertTo-OADUCSemanticVersion -Version '0.1.4') | Should -BeTrue
            (ConvertTo-OADUCSemanticVersion -Version '0.1.3') -lt $alpha | Should -BeTrue
            (ConvertTo-OADUCSemanticVersion -Version '1.2' -Prerelease '').ToString() | Should -Be '1.2.0'
        }

        It 'Compares the versions of the add-ons, four numbers then the prerelease label' {
            ConvertTo-OADUCCoreVersion '0.4' | Should -Be ([version]'0.4.0.0')
            ConvertTo-OADUCCoreVersion '0.4.0' | Should -Be (ConvertTo-OADUCCoreVersion '0.4.0.0') -Because 'what a manifest requires is compared as four numbers'
            Test-OADUCNewerVersion -Version '1.0.0.1' -Than '1.0.0' | Should -BeTrue
            Test-OADUCNewerVersion -Version '1.0' -Prerelease 'beta' -Than '1.0.0' | Should -BeFalse
            Test-OADUCNewerVersion -Version '1.0.0' -Than '1.0' -ThanPrerelease 'rc' | Should -BeTrue
            Test-OADUCNewerVersion -Version '1.0.0' -Prerelease 'beta' -Than '1.0.0' -ThanPrerelease 'alpha' | Should -BeTrue
            Test-OADUCNewerVersion -Version '0.9.9' -Than '1.0.0' -ThanPrerelease 'alpha' | Should -BeFalse
        }

        It 'Reads the version of the module loaded, with its prerelease label' {
            $Manifest = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1')
            $Expected = $Manifest.ModuleVersion + $(if ($Manifest.PrivateData.PSData.Prerelease) { "-$($Manifest.PrivateData.PSData.Prerelease)" })
            (Get-OADUCModuleVersion).Version.ToString() | Should -Be $Expected
        }
    }

    Describe 'Test-OADUCUpdate' {
        BeforeEach {
            # The version loaded, and the releases of HMAD on GitHub.
            $script:Installed = '0.1.4-alpha'
            $script:Published = @([pscustomobject]@{ Version = [semver]'0.1.4-beta'; PublishedDate = [datetime]'2026-11-02'; ReleaseNotes = 'https://github.com/HardenSamba/x/releases/tag/v0.1.4-beta' })
            Mock Get-OADUCModuleVersion { [pscustomobject]@{ Version = [semver]$script:Installed; Path = 'C:\Users\me\Documents\PowerShell\Modules\HMAD\0.1.4' } }
            Mock Get-HMADRelease { $script:Published }
            Mock Find-PSResource { throw 'The repositories of PSResourceGet are read with -Repository only.' }
            Mock Get-InstalledPSResource { [pscustomobject]@{ Name = 'HMAD'; InstalledLocation = 'C:\Users\me\Documents\PowerShell\Modules' } }
        }

        It 'Finds a newer prerelease among the releases, and gives the command that opens it' {
            $Result = Test-OADUCUpdate
            $Result.PSObject.TypeNames[0] | Should -Be 'OADUC.Update'
            $Result.Name | Should -Be 'HMAD'
            $Result.InstalledVersion | Should -Be '0.1.4-alpha'
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.UpdateAvailable | Should -BeTrue
            $Result.UpdateCommand | Should -Be "Start-Process 'https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases/tag/v0.1.4-beta'"
            $Result.Published | Should -Be ([datetime]'2026-11-02')
            $Result.Repository | Should -Be 'GitHub'
            Test-OADUCUpdate -Quiet | Should -BeTrue
            Should -Invoke Find-PSResource -Times 0 -Exactly -Because 'HMAD is not on the PowerShell Gallery: its name there could be anybody''s'
        }

        It 'Says when the version loaded is the latest, or newer than the releases' {
            $script:Installed = '0.1.4-beta'
            $Result = Test-OADUCUpdate
            $Result.UpdateAvailable | Should -BeFalse
            $Result.UpdateCommand | Should -BeNullOrEmpty
            $script:Installed = '0.2.0-alpha'
            Test-OADUCUpdate -Quiet | Should -BeFalse
        }

        It 'Compares a stable version with the stable ones only, unless -Prerelease' {
            $script:Installed = '0.1.3'
            $script:Published += [pscustomobject]@{ Version = [semver]'0.1.3'; PublishedDate = [datetime]'2026-10-01'; ReleaseNotes = '' }
            (Test-OADUCUpdate).LatestVersion | Should -Be '0.1.3'
            Test-OADUCUpdate -Quiet | Should -BeFalse
            $Result = Test-OADUCUpdate -Prerelease
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.UpdateAvailable | Should -BeTrue
        }

        It 'Reads the repository of the company it is given' {
            Mock Find-PSResource { [pscustomobject]@{ Version = [version]'0.1.4'; Prerelease = 'beta'; PublishedDate = [datetime]'2026-11-02'; ReleaseNotes = 'Notes' } }
            $Result = Test-OADUCUpdate -Repository Internal
            $Result.LatestVersion | Should -Be '0.1.4-beta'
            $Result.Repository | Should -Be 'Internal'
            $Result.ReleaseNotes | Should -Be 'Notes'
            $Result.UpdateCommand | Should -Be 'Update-PSResource -Name HMAD -Prerelease -Repository Internal'
            Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Name -eq 'HMAD' -and $Repository -eq 'Internal' -and $Prerelease }
            Mock Get-InstalledPSResource { }
            (Test-OADUCUpdate -Repository Internal).UpdateCommand | Should -Be 'Install-PSResource -Name HMAD -Prerelease -Repository Internal'
            Mock Get-InstalledPSResource { throw 'no store' }
            (Test-OADUCUpdate -Repository Internal).UpdateCommand | Should -Be 'Install-PSResource -Name HMAD -Prerelease -Repository Internal'
        }

        It 'Says why what is published cannot be read' {
            Mock Get-HMADRelease { throw 'No such host is known.' }
            { Test-OADUCUpdate } | Should -Throw -ExpectedMessage 'https://github.com/*/releases cannot be read*No such host is known.'
            Mock Get-HMADRelease { }
            { Test-OADUCUpdate } | Should -Throw -ExpectedMessage 'HMAD is not published in https://github.com/*'
            Mock Find-PSResource { }
            { Test-OADUCUpdate -Repository Internal } | Should -Throw -ExpectedMessage 'HMAD is not published in the repository Internal.'
        }
    }

    Describe 'When the import reads the Gallery' {
        BeforeEach { $script:Skip = $env:OADUC_SKIP_UPDATE_CHECK }
        AfterEach { $env:OADUC_SKIP_UPDATE_CHECK = $script:Skip }

        It 'Skips the check with OADUC_SKIP_UPDATE_CHECK=1, and in a CI' {
            $env:OADUC_SKIP_UPDATE_CHECK = '1'
            Test-OADUCUpdateCheckSkipped | Should -BeTrue
            $env:OADUC_SKIP_UPDATE_CHECK = $null
            $ci = $env:CI
            try { $env:CI = 'true'; Test-OADUCUpdateCheckSkipped | Should -BeTrue } finally { $env:CI = $ci }
            # The variable of the other part of HMAD: one module reads the releases for both.
            $before = $env:PSGPOTOOLS_SKIP_UPDATE_CHECK
            try { $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = '1'; Test-OADUCUpdateCheckSkipped | Should -BeTrue } finally { $env:PSGPOTOOLS_SKIP_UPDATE_CHECK = $before }
        }

        It 'Skips the check in the worker of a window, and leaves the environment of the process as it is' {
            $Saved = @{}
            foreach ($Name in 'PSGPOTOOLS_SKIP_UPDATE_CHECK', 'OADUC_SKIP_UPDATE_CHECK') { $Saved[$Name] = [Environment]::GetEnvironmentVariable($Name); [Environment]::SetEnvironmentVariable($Name, $null) }
            $Worker = New-OADUCWindowWorker
            try {
                $null = $Worker.PowerShell.EndInvoke($Worker.Handle)
                $env:PSGPOTOOLS_SKIP_UPDATE_CHECK | Should -BeNullOrEmpty
                $env:OADUC_SKIP_UPDATE_CHECK | Should -BeNullOrEmpty
                $Worker.PowerShell.Commands.Clear()
                $null = $Worker.PowerShell.AddScript('& (Get-Module HMAD) { $env:CI = $null; Test-PSGPOUpdateCheckSkipped; Test-OADUCUpdateCheckSkipped }')
                @($Worker.PowerShell.Invoke()) | Should -Be $true, $true
                Get-Variable -Name 'HMADWorker' -Scope Global -ErrorAction Ignore | Should -BeNullOrEmpty
            } finally {
                Remove-OADUCWindowWorker -Worker $Worker
                foreach ($Name in $Saved.Keys) { [Environment]::SetEnvironmentVariable($Name, $Saved[$Name]) }
            }
        }
    }
}
