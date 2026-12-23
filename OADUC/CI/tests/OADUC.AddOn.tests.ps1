#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The add-ons of HMAD (OADUCAddOn.ps1, Register-OADUCAddOn): modules HMAD.<name> tagged
# HMADAddOn, found and loaded once in a process, refused for another contract, left out when they
# fail; their hooks (the image of the windows, a check before each change, the lines of the audit
# log), each called in a try, and their version beside that of HMAD. The add-ons of the tests are
# modules written in TestDrive, first in PSModulePath.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeAll {
        $script:Core = "$((Get-OADUCModuleVersion).Version)"
        $script:Logo = Join-Path (Get-Module HMAD).ModuleBase 'Resources' 'oaduc.png'
        $script:SamplePath = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json'
        # An add-on: a module HMAD.<Name> in $Root, its manifest tagged HMADAddOn (or not), its code.
        # It requires the HMAD loaded, and it only (its package brings it), or as -Requires says.
        function New-TestAddOn {
            param([string]$Root, [string]$Name, [string]$Version, [string]$Code, [switch]$Untagged, [string]$Requires)
            $folder = Join-Path $Root $Name $Version
            $null = New-Item -ItemType Directory -Path $folder -Force
            $tags = if ($Untagged) { "'Other'" } else { "'HMADAddOn'" }
            if (-not $Requires) { $Requires = "@{ ModuleName = 'HMAD'; RequiredVersion = '$((Import-PowerShellDataFile (Join-Path (Get-Module HMAD).ModuleBase 'HMAD.psd1')).ModuleVersion)' }" }
            Set-Content -LiteralPath (Join-Path $folder "$Name.psd1") -Value @"
@{
    RootModule = '$Name.psm1'
    ModuleVersion = '$Version'
    GUID = '$([guid]::NewGuid())'
    RequiredModules = @($Requires)
    FunctionsToExport = '*'
    PrivateData = @{ PSData = @{ Tags = @($tags) } }
}
"@
            Set-Content -LiteralPath (Join-Path $folder "$Name.psm1") -Value $Code
            $folder
        }

        $script:Modules = Join-Path $TestDrive 'Modules'
        # Its version from its manifest: the module being imported has none yet.
        $script:AddOnFolder = New-TestAddOn -Root $script:Modules -Name 'HMAD.TestHooks' -Version '1.2.3.4' -Code @'
function Get-TestHooksValue { 'hooks' }
Register-OADUCAddOn -Name 'HMAD.TestHooks' -Contract 1 -Edition 'Test Edition' -WindowLogo {
    param($Kind)
    Join-Path $PSScriptRoot "$Kind.png"
}
'@
        $null = New-TestAddOn -Root $script:Modules -Name 'HMAD.TestOld' -Version '0.1.0' -Code @'
function Get-TestOldValue { 'old' }
Register-OADUCAddOn -Name 'HMAD.TestOld' -Contract 99 -Edition 'Old'
'@
        $null = New-TestAddOn -Root $script:Modules -Name 'HMAD.TestBroken' -Version '1.0.0' -Code @'
function Get-TestBrokenValue { 'broken' }
throw 'The broken add-on of the tests.'
'@
        $null = New-TestAddOn -Root $script:Modules -Name 'HMAD.TestSilent' -Version '1.0.0' -Code 'function Get-TestSilentValue { ''silent'' }'
        $null = New-TestAddOn -Root $script:Modules -Name 'HMAD.TestUntagged' -Version '1.0.0' -Untagged -Code 'function Get-TestUntaggedValue { ''untagged'' }'

        $script:PathBefore = $env:PSModulePath
        $script:NoAddOnBefore = $env:OADUC_NO_ADDON
        # The add-ons of this process, as at the import of the module.
        function Reset-TestAddOn {
            Get-Module 'HMAD.Test*' | Remove-Module -Force
            $script:OADUCAddOn = @{ Searched = $false; Found = @(); Loaded = $false; Items = [System.Collections.Generic.List[object]]::new(); Logo = @{} }
        }
    }
    AfterAll {
        $env:PSModulePath = $script:PathBefore
        $env:OADUC_NO_ADDON = $script:NoAddOnBefore
        Reset-TestAddOn
    }

    Describe 'Add-ons found and loaded' {
        BeforeEach {
            Reset-TestAddOn
            $env:PSModulePath = $script:Modules + [System.IO.Path]::PathSeparator + $script:PathBefore
            $env:OADUC_NO_ADDON = $null
        }

        It 'Finds the modules HMAD.* tagged HMADAddOn, the newest of each, and none with OADUC_NO_ADDON=1' {
            @(Find-OADUCAddOn | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @('HMAD.TestBroken', 'HMAD.TestHooks', 'HMAD.TestOld', 'HMAD.TestSilent')
            Reset-TestAddOn
            $env:OADUC_NO_ADDON = '1'
            @(Find-OADUCAddOn) | Should -BeNullOrEmpty
            @(Get-OADUCAddOnState) | Should -BeNullOrEmpty
        }

        It 'Leaves out with OADUC_NO_ADDON=1 an add-on the other part of HMAD loads, not one the user registers' {
            $Both = Join-Path $TestDrive 'Both'
            $null = New-TestAddOn -Root $Both -Name 'HMAD.TestBoth' -Version '1.0.0' -Code @'
Register-PSGPOAddOn -Name 'HMAD.TestBoth' -Contract 1
Register-OADUCAddOn -Name 'HMAD.TestBoth' -Contract 1
'@
            $Other = $script:PSGPOAddOn
            $OtherBefore = $env:PSGPOTOOLS_NO_ADDON
            try {
                $script:PSGPOAddOn = @{ Searched = $false; Found = @(); Loaded = $false; Items = [System.Collections.Generic.List[object]]::new(); Logo = @{} }
                $env:PSModulePath = $Both + [System.IO.Path]::PathSeparator + $script:PathBefore
                $env:PSGPOTOOLS_NO_ADDON = $null
                $env:OADUC_NO_ADDON = '1'
                @(Get-PSGPOLoadedAddOn).Name | Should -Be @('HMAD.TestBoth')
                @(Get-OADUCLoadedAddOn) | Should -BeNullOrEmpty
                @(Get-OADUCAddOnState).Reason | Should -BeLike 'OADUC_NO_ADDON=1*'
                Get-OADUCEditionVersion | Should -Not -BeLike '*TestBoth*'
                $null = Register-OADUCAddOn -Name 'HMAD.TestUser' -Version '1.0' -Contract 1
                @(Get-OADUCLoadedAddOn).Name | Should -Be @('HMAD.TestUser')
            } finally {
                $script:PSGPOAddOn = $Other
                $env:PSGPOTOOLS_NO_ADDON = $OtherBefore
            }
        }

        It 'Loads an add-on once, its version from its manifest; refuses another contract, says why one fails' {
            $AddOns = @(Get-OADUCAddOnState)
            $Hooks = $AddOns | Where-Object Name -EQ 'HMAD.TestHooks'
            $Hooks.State | Should -Be 'Loaded'
            $Hooks.Edition | Should -Be 'Test Edition'
            $Hooks.Version | Should -Be ([version]'1.2.3.4') -Because 'read in its manifest, as the module being imported has no version yet'
            $Hooks.Contract | Should -Be 1
            $Hooks.Path | Should -Be $script:AddOnFolder
            Get-TestHooksValue | Should -Be 'hooks' -Because 'the add-on is imported in the session'
            $Old = $AddOns | Where-Object Name -EQ 'HMAD.TestOld'
            $Old.State | Should -Be 'Refused'
            $Old.Version | Should -Be ([version]'0.1.0')
            $Old.Reason | Should -BeLike "*built for the contract 99*HMAD $script:Core gives the contract 1*"
            ($AddOns | Where-Object Name -EQ 'HMAD.TestBroken').State | Should -Be 'Failed'
            ($AddOns | Where-Object Name -EQ 'HMAD.TestBroken').Reason | Should -BeLike '*broken add-on of the tests*'
            ($AddOns | Where-Object Name -EQ 'HMAD.TestSilent').Reason | Should -BeLike '*did not register itself*'
            @($AddOns | Where-Object Name -EQ 'HMAD.TestUntagged') | Should -BeNullOrEmpty
            # Once: the second call imports nothing.
            Mock Import-Module { }
            $null = Get-OADUCAddOnState
            Should -Invoke Import-Module -Times 0 -Exactly
            @(Get-OADUCLoadedAddOn).Name | Should -Be @('HMAD.TestHooks')
        }

        It 'Shows the version of HMAD with those of the add-ons loaded, never the Gallery' {
            Get-OADUCEditionVersion | Should -Be "$script:Core + Test Edition 1.2.3.4"
            Mock Get-OADUCLatestVersion { [semver]'99.0.0' }
            $Item = Get-OADUCVersionStatusItem
            $Item.Text | Should -Be "HMAD $script:Core + Test Edition 1.2.3.4"
            $Item.ToolTip | Should -BeLike '*updated with the package of Test Edition*'
            Should -Invoke Get-OADUCLatestVersion -Times 0 -Exactly
        }

        It 'Gives no update of the Gallery when the package of an add-on brings HMAD' {
            Mock Get-HMADRelease { [pscustomobject]@{ Version = [semver]'99.0.0'; PublishedDate = [datetime]'2026-11-14'; ReleaseNotes = '' } }
            $Result = Test-OADUCUpdate
            $Result.LatestVersion | Should -Be '99.0.0'
            $Result.UpdateAvailable | Should -BeFalse -Because 'HMAD is updated with the package of the add-on'
            $Result.UpdateCommand | Should -BeNullOrEmpty
            $Result.Package | Should -BeLike '*HMAD.TestHooks*'
            $Result.AddOns | Should -BeNullOrEmpty -Because 'no add-on follows the Gallery'
            Test-OADUCUpdate -Quiet | Should -BeFalse
        }

        It 'Leaves alone an add-on that registers itself for the GPOs only' {
            $Folder = Join-Path $TestDrive 'GpoOnly'
            $null = New-TestAddOn -Root $Folder -Name 'HMAD.TestGpoOnly' -Version '1.0.0' -Code "Register-PSGPOAddOn -Name 'HMAD.TestGpoOnly' -Contract 1 -Edition 'GPO only'"
            $env:PSModulePath = $Folder + [System.IO.Path]::PathSeparator + $script:PathBefore
            $GpoBefore = $env:PSGPOTOOLS_NO_ADDON
            try {
                $env:PSGPOTOOLS_NO_ADDON = $null
                @(Get-OADUCAddOnState) | Should -BeNullOrEmpty
                ($script:PSGPOAddOn.Items | Where-Object Name -EQ 'HMAD.TestGpoOnly').State | Should -Be 'Loaded'
            } finally { $env:PSGPOTOOLS_NO_ADDON = $GpoBefore }
        }

        It 'Refuses Register-OADUCAddOn for another contract, or another name than HMAD.<name>' {
            { Register-OADUCAddOn -Name 'HMAD.Direct' -Version '1.0' -Contract 2 } | Should -Throw '*built for the contract 2 of the add-on points*'
            ($script:OADUCAddOn.Items | Where-Object Name -EQ 'HMAD.Direct').State | Should -Be 'Refused'
            { Register-OADUCAddOn -Name 'Other.Module' -Version '1.0' -Contract 1 } | Should -Throw
        }
    }

    # How an add-on requires HMAD says how both are updated: a minimum version follows the Gallery,
    # with HMAD; an add-on that does not take the HMAD loaded is never imported.
    Describe 'Add-ons and the updates of HMAD' {
        BeforeAll {
            $script:GalleryModules = Join-Path $TestDrive 'GalleryModules'
            $null = New-TestAddOn -Root $script:GalleryModules -Name 'HMAD.TestFollows' -Version '1.0.0' -Requires "@{ ModuleName = 'HMAD'; ModuleVersion = '0.1.0' }" -Code @'
function Get-TestFollowsValue { 'follows' }
Register-OADUCAddOn -Name 'HMAD.TestFollows' -Contract 1 -Edition 'Follows'
'@
            $null = New-TestAddOn -Root $script:GalleryModules -Name 'HMAD.TestPinned' -Version '0.0.1.1' -Requires "@{ ModuleName = 'HMAD'; RequiredVersion = '0.0.1' }" -Code 'function Get-TestPinnedValue { ''pinned'' }'
            $null = New-TestAddOn -Root $script:GalleryModules -Name 'HMAD.TestAhead' -Version '1.0.0' -Requires "@{ ModuleName = 'HMAD'; ModuleVersion = '99.0.0' }" -Code 'function Get-TestAheadValue { ''ahead'' }'
            $null = New-TestAddOn -Root $script:GalleryModules -Name 'HMAD.TestBehind' -Version '1.0.0' -Requires "@{ ModuleName = 'HMAD'; ModuleVersion = '0.0.1'; MaximumVersion = '0.0.*' }" -Code 'function Get-TestBehindValue { ''behind'' }'
            $script:CoreBase = (Get-Module HMAD).ModuleBase
            $script:CoreLabel = (Get-OADUCModuleVersion).Version.PreReleaseLabel
        }
        BeforeEach {
            Reset-TestAddOn
            $env:PSModulePath = $script:GalleryModules + [System.IO.Path]::PathSeparator + $script:PathBefore
            $env:OADUC_NO_ADDON = $null
            # HMAD and the add-on that follows the Gallery, both installed from it.
            Mock Get-InstalledPSResource {
                [pscustomobject]@{ Name = 'HMAD'; InstalledLocation = (Split-Path -Path $script:CoreBase -Parent) }
                [pscustomobject]@{ Name = 'HMAD.TestFollows'; InstalledLocation = $script:GalleryModules }
            }
            Mock Test-OADUCUpdateCheckSkipped { $false }
        }

        It 'Refuses before its import an add-on that does not take the HMAD loaded: PowerShell would load another HMAD for it' {
            $AddOns = @(Get-OADUCAddOnState)
            ($AddOns | Where-Object Name -EQ 'HMAD.TestFollows').State | Should -Be 'Loaded'
            $Pinned = $AddOns | Where-Object Name -EQ 'HMAD.TestPinned'
            $Pinned.State | Should -Be 'Refused'
            $Pinned.Reason | Should -BeLike "HMAD.TestPinned 0.0.1.1 is made for HMAD 0.0.1 only (RequiredVersion), HMAD $script:Core is loaded: install the package of HMAD.TestPinned made for HMAD $script:Core.*"
            $Ahead = $AddOns | Where-Object Name -EQ 'HMAD.TestAhead'
            $Ahead.State | Should -Be 'Refused'
            $Ahead.Reason | Should -BeLike "*needs HMAD 99.0.0 or later (ModuleVersion), HMAD $script:Core is loaded: update HMAD."
            $Behind = $AddOns | Where-Object Name -EQ 'HMAD.TestBehind'
            $Behind.State | Should -Be 'Refused'
            $Behind.Reason | Should -BeLike '*takes HMAD 0.0.`* at most (MaximumVersion)*update HMAD.TestBehind.'
            @(Get-Module -Name 'HMAD.TestPinned', 'HMAD.TestAhead', 'HMAD.TestBehind') | Should -BeNullOrEmpty -Because 'they are never imported'
            @(Get-Module -Name 'HMAD').Count | Should -Be 1 -Because 'no second HMAD is loaded'
        }

        It 'Offers the update of the Gallery with an add-on that follows it, and updates the add-on with HMAD' {
            Mock Get-OADUCLatestVersion { [semver]'99.0.0' }
            $Item = Get-OADUCVersionStatusItem
            $Item.Text | Should -Be ('HMAD {0}: 99.0.0 available' -f $script:Core)
            $Item.ToolTip | Should -BeLike '*/releases/tag/v99.0.0''; Update-PSResource -Name HMAD.TestFollows,*'
            $Item.BadgeBrush | Should -Be '#CA5010'
            Mock Get-OADUCLatestVersion { (Get-OADUCModuleVersion).Version }
            $Item = Get-OADUCVersionStatusItem
            $Item.Text | Should -Be "HMAD $script:Core + Follows 1.0.0" -Because 'the version shows the add-ons loaded'
            $Item.BadgeBrush | Should -Be '#107C10'
        }

        It 'Tells the updates of the add-ons that follow the Gallery, and the command that updates them with HMAD' {
            Mock Get-HMADRelease { [pscustomobject]@{ Version = (Get-OADUCModuleVersion).Version; PublishedDate = [datetime]'2026-11-14'; ReleaseNotes = '' } }
            Mock Find-PSResource {
                switch ($Name) {
                    'HMAD.TestFollows' { [pscustomobject]@{ Version = [version]'1.0.0'; Prerelease = $null }; [pscustomobject]@{ Version = [version]'1.1.0'; Prerelease = $null } }
                    default { throw "No match was found for package '$Name'." }
                }
            }
            $Result = Test-OADUCUpdate
            @($Result.AddOns.Name | Sort-Object) | Should -Be 'HMAD.TestAhead', 'HMAD.TestBehind', 'HMAD.TestFollows' -Because 'the add-on pinned to another HMAD does not follow the Gallery'
            $Follows = $Result.AddOns | Where-Object Name -EQ 'HMAD.TestFollows'
            $Follows.InstalledVersion | Should -Be '1.0.0'
            $Follows.LatestVersion | Should -Be '1.1.0'
            $Follows.UpdateAvailable | Should -BeTrue
            ($Result.AddOns | Where-Object Name -EQ 'HMAD.TestAhead').LatestVersion | Should -BeNullOrEmpty -Because 'it is not published'
            ($Result.AddOns | Where-Object Name -EQ 'HMAD.TestAhead').UpdateAvailable | Should -BeFalse
            $Result.LatestVersion | Should -Be $Result.InstalledVersion
            $Result.UpdateAvailable | Should -BeTrue -Because 'HMAD is the latest, its add-on is not'
            $Result.UpdateCommand | Should -Be ('Update-PSResource -Name HMAD.TestFollows' + $(if ($script:CoreLabel) { ' -Prerelease' }))
            $Result.Package | Should -BeNullOrEmpty
            Test-OADUCUpdate -Quiet | Should -BeTrue
        }
    }

    Describe 'Hooks' {
        BeforeEach {
            Reset-TestAddOn
            $env:PSModulePath = $script:Modules + [System.IO.Path]::PathSeparator + $script:PathBefore
            $env:OADUC_NO_ADDON = $null
        }

        It 'Lets an add-on refuse a change before it is made, and complete the line of the audit log' {
            $Before = $env:OADUC_TEST_TICKET
            try {
                $env:OADUC_TEST_TICKET = $null
                Add-OADUCAddOnItem -Name 'OADUC.Gate' -Version '1.0' -Contract 1 -State Loaded -BeforeChange {
                    param($Directory)
                    if (-not $env:OADUC_TEST_TICKET) { throw "Type the ticket of the change of $($Directory.DomainName) first." }
                } -AuditEntry {
                    param($Entry)
                    $Entry.Details['Ticket'] = $env:OADUC_TEST_TICKET
                }
                Add-OADUCAddOnItem -Name 'OADUC.Broken' -Version '1.0' -Contract 1 -State Loaded -AuditEntry { throw 'no audit here' }
                $script:OADUCAddOn.Loaded = $true
                # A directory in memory (a sample, a file read) is not the domain: no add-on asked.
                $Directory = Import-OADUCDirectory -Path $script:SamplePath
                $Directory.IsReadOnly = $false
                $Directory.WriteConfigurationFile([byte[]](64, 123, 125))
                [System.Text.Encoding]::ASCII.GetString($Directory.ReadConfigurationFile()) | Should -Be '@{}'
                # The domain: each change asks the add-ons first.
                $Domain = [OADUCLdapDirectory]::new('corp.contoso.com', 'DC=corp,DC=contoso,DC=com', 'dc1.corp.contoso.com', 'Samba AD')
                { $Domain.AssertWritable() } | Should -Throw '*Type the ticket of the change of corp.contoso.com first.*'
                $env:OADUC_TEST_TICKET = 'CHG0001'
                { $Domain.AssertWritable() } | Should -Not -Throw
                $Details = @{ From = 'alice' }
                Write-OADUCAuditEntry -Directory $Directory -Action 'SetUser' -Target 'CN=alice.martin,OU=Users,DC=corp,DC=contoso,DC=com' -ObjectClass 'user' -ObjectName 'alice.martin' -Details $Details
                $Line = @(Get-OADUCAuditLog -Path (Get-OADUCAuditPath) -Action 'SetUser' | Where-Object ObjectName -EQ 'alice.martin')[0]
                $Line.Details.Ticket | Should -Be 'CHG0001' -Because 'the add-on completes the line, the one that fails leaves it'
                $Line.Details.From | Should -Be 'alice'
                $Details.ContainsKey('Ticket') | Should -BeFalse -Because 'the table of the caller is not changed'
            } finally { $env:OADUC_TEST_TICKET = $Before }
        }

        It 'Gives an add-on the language of the interface, and the languages HMAD has' {
            $Before = $script:OADUCLanguage
            try {
                $null = Set-OADUCLanguage -Language 'en-US'
                Get-OADUCInterfaceLanguage | Should -Be 'en-US'
                $null = Set-OADUCLanguage -Language 'fr-CA'
                Get-OADUCInterfaceLanguage | Should -Be 'fr-FR' -Because 'the translation of the same language'
                @(Get-OADUCInterfaceLanguage -ListAvailable) | Should -Contain 'en-US'
                @(Get-OADUCInterfaceLanguage -ListAvailable) | Should -Contain 'fr-FR'
            } finally { $null = Set-OADUCLanguage -Language $(if ($Before) { $Before } else { 'en-US' }) }
        }
    }
}
