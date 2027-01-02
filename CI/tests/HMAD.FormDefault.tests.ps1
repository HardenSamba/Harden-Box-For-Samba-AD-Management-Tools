#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# HMAD/Resources/Forms.default.json, the file the administrators start from: it is the one of the forms, and it changes nothing.
# Every form of the catalog is opened with it and without it, in English and in French, for a new object and for one that
# exists: what is shown, the values, the tabs, the size, the focus, and what OK refuses are the same. Then with the file and
# one thing changed in it: nothing else changes. Skipped when the Avalonia runtime is not installed.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Rid = Get-OADUCAvaloniaRid
    $AvaloniaMissing = -not (Get-OADUCAvaloniaPath -Rid $Rid)

    BeforeAll {
        . (Join-Path $PSScriptRoot 'Fixtures' 'FormWindow.ps1')
        $script:DefaultPath = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Resources' 'Forms.default.json'
        $script:Default = [System.IO.File]::ReadAllText($script:DefaultPath) | ConvertFrom-Json -AsHashtable
    }

    Describe 'Forms.default.json' {
        It 'Is the one of the forms: run CI/Update-DefaultForm.ps1 after a change of a form' {
            $Generated = Join-Path $TestDrive 'Forms.default.json'
            # In another session: the script imports the module again.
            $null = pwsh -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot '..' 'Update-DefaultForm.ps1') -OutputPath $Generated
            $LASTEXITCODE | Should -Be 0
            ([System.IO.File]::ReadAllText($script:DefaultPath) -replace "`r") | Should -BeExactly ([System.IO.File]::ReadAllText($Generated) -replace "`r") -Because 'the file is the one of the forms: run CI/Update-DefaultForm.ps1'
        }

        It 'Has every form, each field and each tab, with their names in both languages' {
            $Forms = @(Get-HMADForm)
            @($script:Default.forms.Keys) | Should -Be $Forms.Name
            foreach ($Form in $Forms) {
                $Written = $script:Default.forms[$Form.Name]
                @($Written.fields | ForEach-Object { if ($_.attribute) { $_.attribute } else { $_.field } }) | Should -Be $Form.Fields.Name
                @($Written.fields | ForEach-Object { "$($_.tab)" }) | Should -Be @($Form.Fields | ForEach-Object { "$($_.Tab)" })
                @($Written.tabs | Where-Object { $_ } | ForEach-Object { $_.tab }) | Should -Be @($Form.Tabs | ForEach-Object { $_.Name })
            }
            $Scope = $script:Default.forms.DhcpScope
            (@($Scope.tabs | Where-Object { $_.tab -eq 'Lease' })[0].label.fr) | Should -Be "Dur$([char]0xE9)e du bail"
            (@($Scope.fields | Where-Object { $_.field -eq 'name' })[0].label.fr) | Should -Be 'Nom'
        }

        It 'Changes no form: each is the one of HMAD in <_>' -ForEach 'en-US', 'fr-FR' {
            Invoke-HMADFormLanguage -Language $_ -Command {
                $Read = ConvertFrom-HMADFormJson -Json ([System.IO.File]::ReadAllText($script:DefaultPath))
                $Read.Problem | Should -BeNullOrEmpty
                $Read.Problems.Count | Should -Be 0
                $Read.Forms.Count | Should -Be (Get-HMADFormCatalog).Count
                foreach ($Form in $Read.Forms.Values) { Select-HMADFormChange -Form (Get-HMADFormCatalog)[$Form.Name] -Layout $Form | Should -BeNullOrEmpty -Because "$($Form.Name) is as HMAD makes it" }
            }
        }
    }

    BeforeDiscovery {
        $Cases = @(foreach ($Language in 'en-US', 'fr-FR') {
                foreach ($Name in 'NewUser', 'NewGroup', 'NewComputer', 'NewContact', 'NewOrganizationalUnit', 'ResetPassword', 'RenameObject', 'NewDirectoryEntry', 'DelegationRole', 'PasswordSettings', 'DnsRecord', 'DnsZone', 'DhcpScope',
                    'DhcpReservation', 'DhcpExclusion', 'DhcpServer', 'DhcpOption', 'DhcpPolicy', 'DhcpClass', 'DhcpDefinition', 'Site', 'Subnet', 'SiteLink', 'SiteLinkBridge', 'SiteConnection', 'GpoPasswordSettings') { @{ Form = $Name; Mode = 'New'; Language = $Language } }
                foreach ($Name in 'DelegationRole', 'PasswordSettings', 'DnsRecord', 'DnsZone', 'DhcpScope', 'DhcpReservation', 'DhcpOption', 'DhcpPolicy', 'DhcpClass', 'DhcpDefinition', 'Site', 'Subnet', 'SiteLink', 'SiteLinkBridge', 'SiteTransport',
                    'SiteSettings', 'SiteServer', 'SiteServerSettings', 'SiteConnection', 'GpoPasswordSettings', 'UserProperties', 'GroupProperties', 'ComputerProperties', 'ContactProperties', 'OrganizationalUnitProperties') { @{ Form = $Name; Mode = 'Edit'; Language = $Language } }
            })
        $Panels = @(foreach ($Language in 'en-US', 'fr-FR') {
                foreach ($Name in 'NewGpo', 'ApproveGpo', 'RenameGpo', 'CopyGpo', 'ImportGpo', 'NewStarterGpo', 'NewWmiFilter', 'ImportWmiFilter', 'ExportWmiFilter', 'GpoScript') { @{ Form = $Name; Language = $Language } }
            })
    }

    Describe 'A form with Forms.default.json' -Skip:$AvaloniaMissing {
        BeforeAll {
            Initialize-OADUCAvaloniaRuntime
            $script:Shown = [System.Collections.Generic.List[object]]::new()
            $script:HMADFormInline = $true

            # The window of a form for an object that exists.
            $script:Editor = @{
                DelegationRole = { param($Directory) $null = New-OADUCDelegationRole -Directory $Directory -Name 'Helpdesk' -Description 'First line' -Task ResetUserPasswords, UnlockUsers -Confirm:$false; New-OADUCDelegationRoleWindow -Directory $Directory -Role (Get-OADUCDelegationRole -Directory $Directory -Name 'Helpdesk') }
                PasswordSettings = { param($Directory) $Store = New-OADUCMemoryPasswordPolicyStore -Directory $Directory; New-OADUCPasswordPolicyEditorWindow -Store $Store -Policy @($Store.Policies)[0] }
                GpoPasswordSettings = {
                    param($Directory)
                    $Store = Import-PSGPOPasswordPolicyStore -Path (Join-Path $script:GpoSample 'PasswordPolicy.sample.json')
                    $Store | Add-Member -NotePropertyName Directory -NotePropertyValue $Directory
                    $Made = New-PSGPOPasswordPolicyEditorWindow -Store $Store -Policy @($Store.Policies)[0]
                    $Made.Window.Tag = @{ Ui = $Made.Controls; Form = $Made.State.Form }
                    $Made.Window
                }
                DnsRecord = { param($Directory) $Zone = @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0]; New-OADUCDnsRecordWindow -Directory $Directory -Zone $Zone -Record @($Directory.ReadDnsRecords($Zone) | Where-Object Type -EQ 'MX')[0] }
                DnsZone = { param($Directory) New-OADUCDnsZoneWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0] -OnStorage {} }
                DhcpScope = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; New-OADUCDhcpScopeWindow -DhcpServer $Server -Scope @($Server.GetScopes())[0] }
                DhcpReservation = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; $Scope = @($Server.GetScopes())[0]; New-OADUCDhcpReservationWindow -Scope $Scope -Reservation @($Server.ReadReservations($Scope))[0] }
                DhcpOption = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; $Scope = @($Server.GetScopes())[0]; $Options = @($Server.ReadOptions($Scope, '')); New-OADUCDhcpOptionWindow -DhcpServer $Server -Scope $Scope -Option $Options[0] -Current $Options }
                DhcpPolicy = {
                    param($Directory)
                    $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; $Scope = @($Server.GetScopes())[0]
                    $Policy = @($Server.ReadPolicies($Scope))[0]
                    New-OADUCDhcpPolicyWindow -DhcpServer $Server -Scope $Scope -Policy $Policy
                }
                DhcpClass = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; New-OADUCDhcpClassWindow -DhcpServer $Server -Class @($Server.ReadClasses() | Where-Object { -not $_.PSObject.Properties['IsBuiltin'] -or -not $_.IsBuiltin })[0] }
                DhcpDefinition = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; New-OADUCDhcpDefinitionWindow -DhcpServer $Server -Definition @($Server.ReadOptionDefinitions())[0] }
                Site = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Site -Item @($Directory.GetReplicationTopology().Sites)[0] }
                Subnet = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Subnet -Item @($Directory.GetReplicationTopology().Subnets)[0] }
                SiteLink = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteLink -Item @($Directory.GetReplicationTopology().SiteLinks)[0] }
                SiteLinkBridge = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteLinkBridge -Item @($Directory.GetReplicationTopology().SiteLinkBridges)[0] -Context 'IP' }
                SiteTransport = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Transport -Item @($Directory.GetReplicationTopology().Transports)[0] }
                SiteSettings = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteSettings -Item @($Directory.GetReplicationTopology().Sites)[0] }
                SiteServer = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Server -Item @($Directory.GetReplicationTopology().Servers)[0] }
                SiteServerSettings = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind NtdsSettings -Item @($Directory.GetReplicationTopology().Servers)[0] }
                SiteConnection = { param($Directory) $Topology = $Directory.GetReplicationTopology(); New-OADUCSiteObjectWindow -Directory $Directory -Kind Connection -Item @($Topology.Connections)[0] -Context @($Topology.Servers)[0] }
            }
            foreach ($Class in 'User', 'Group', 'Computer', 'Contact', 'OrganizationalUnit') {
                $script:Editor["${Class}Properties"] = {
                    param($Directory, $Form)
                    $Kind = $Form -replace 'Properties$'
                    $Object = if ($Kind -eq 'OrganizationalUnit') { $Directory.FindObject('OU=Paris,OU=Sites,DC=corp,DC=contoso,DC=com') } else { @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @($Kind), $false, 500))[0] }
                    New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $Object.DistinguishedName -Advanced) -Directory $Directory
                }
            }
            # Those the other tests have no need of.
            $script:New = $script:Maker.Clone()
            $script:New.RenameObject = { param($Directory) New-OADUCObjectActionWindow -Kind Rename -Message 'M' -Name 'N' -OnAccept {} -Directory $Directory -FormName 'RenameObject' -DistinguishedName "CN=N,$script:Paris" }
            # With the labels of the console.
            $script:New.DhcpExclusion = { param($Directory) New-OADUCDhcpFieldWindow -Title 'T' -Message 'M' -Field @{ Label = (Get-OADUCText 'Start IP address:'); Value = '' }, @{ Label = (Get-OADUCText 'End IP address:'); Value = '' } -OnAccept {} -FormName 'DhcpExclusion' -Directory $Directory }
            $script:New.DhcpServer = { param($Directory) New-OADUCDhcpFieldWindow -Title 'T' -Message 'M' -Field @{ Label = (Get-OADUCText 'DNS name of the server:'); Value = '' }, @{ Label = (Get-OADUCText 'IP address:'); Value = '' } -OnAccept {} -FormName 'DhcpServer' -Directory $Directory }
            $script:New.SiteLinkBridge = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteLinkBridge -Context 'IP' }
            $script:New.SiteConnection = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Connection -Context @($Directory.GetReplicationTopology().Servers)[0] }

            # What a window, or a panel, shows, a line for each control: its tab, its text, its value, whether it is shown and can be
            # used. -Seen: what is shown only, without the panels: the engine puts some of its own around a field.
            function Get-TestView {
                param($Root, [switch]$Seen)
                foreach ($Element in @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Root))) {
                    if ($Element -isnot [Avalonia.Controls.Control]) { continue }
                    $IsShown = Test-TestVisible $Element
                    if ($Seen -and (-not $IsShown -or ($Element -isnot [Avalonia.Controls.TextBlock] -and -not (Test-HMADFormUsable -Control $Element)))) { continue }
                    $IsUsable = $true
                    for ($Around = $Element; $Around; $Around = $Around.Parent) { if (-not $Around.IsEnabled) { $IsUsable = $false } }
                    $Values = foreach ($Property in 'Text', 'Header', 'Content', 'Value', 'IsChecked', 'IsSelected', 'IsReadOnly', 'Watermark', 'SelectedIndex') {
                        if ($Element.PSObject.Properties[$Property]) { $Value = $Element.$Property; if ($null -ne $Value -and $Value -isnot [Avalonia.Controls.Control]) { "$Property=$Value" } }
                    }
                    # The items of a list, as they are written.
                    $Items = if ($Element -is [Avalonia.Controls.ItemsControl] -and $Element -isnot [Avalonia.Controls.TabControl]) { @($Element.Items | ForEach-Object { if ($_ -is [Avalonia.Controls.ContentControl]) { "$($_.Content)" } else { "$_" } }) -join ',' }
                    "[$(Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Element))] $($Element.GetType().Name) $($Element.Name) shown=$IsShown usable=$IsUsable $($Values -join ' ') $Items"
                }
            }
            function Get-TestWindowView {
                param($Window, [switch]$Seen)
                # The focus is one for every window of the program.
                $Focus = [Avalonia.Controls.TopLevel]::GetTopLevel($Window).FocusManager.GetFocusedElement()
                if ($Focus -and -not [object]::ReferenceEquals([Avalonia.Controls.TopLevel]::GetTopLevel($Focus), $Window)) { $Focus = $null }
                "Window '$($Window.Title)' $(if (-not $Seen) { $Window.Bounds.Size }) open=$($Window.IsVisible) focus=$(if ($Focus) { "$($Focus.GetType().Name) $($Focus.Name)" })"
                Get-TestView -Root $Window -Seen:$Seen
            }
            function Assert-TestSame {
                param([string[]]$Value, [string[]]$Expected, [string]$What)
                for ($I = 0; $I -lt [Math]::Max($Value.Count, $Expected.Count); $I++) { if ($Value[$I] -cne $Expected[$I]) { throw "$What is not the one of HMAD: '$($Value[$I])', not '$($Expected[$I])'" } }
            }

            # The sample directory with a Forms.json.
            function New-TestDomain {
                param([AllowNull()] [string]$Json)
                $Directory = Import-OADUCDirectory -Path $script:SamplePath
                if ($Json) { $Directory.WriteFormFile([System.Text.Encoding]::UTF8.GetBytes($Json)) }
                Clear-HMADFormState
                $Directory
            }
            # What the default file says of one form (the whole of it takes longer to read, above). -Changed: with one thing more said of
            # one of its fields, which changes nothing that is seen: the engine is at work on this form.
            function Get-TestFile {
                param([string]$Form, [switch]$Changed)
                $Copy = [System.IO.File]::ReadAllText($script:DefaultPath) | ConvertFrom-Json -AsHashtable
                $Own = $Copy.forms[$Form]
                $Own | Should -Not -BeNullOrEmpty
                if ($Changed) {
                    $Names = @((Get-HMADFormCatalog)[$Form].Fields | Where-Object { $_.Kind -notin 'Password', 'Other' } | ForEach-Object { $_.Name })
                    @($Own.fields | Where-Object { $(if ($_.attribute) { $_.attribute } else { $_.field }) -in $Names })[0].recalculate = $false
                }
                $Copy.forms = @{ $Form = $Own }
                $Copy | ConvertTo-Json -Depth 20
            }
            function Show-TestWindow {
                param([string]$Form, [string]$Mode, [AllowNull()] [string]$Json)
                $Window = & $(if ($Mode -eq 'New') { $script:New } else { $script:Editor })[$Form] (New-TestDomain -Json $Json) $Form
                $script:Shown.Add($Window)
                $Window.Show()
                Invoke-UiLoop -TimeoutMilliseconds 60
                $Window
            }
            # OK, with what the window has when it opens, nothing for a new object: what is refused.
            function Invoke-TestOk {
                param($Window)
                $Button = @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Window) | Where-Object { $_ -is [Avalonia.Controls.Button] -and ($_.Name -match '(Ok|^ok|Save|^save)Button$') })[0]
                $Button | Should -Not -BeNullOrEmpty
                if ($Button.IsEffectivelyEnabled) { Invoke-Click $Button }
                Invoke-UiLoop -TimeoutMilliseconds 30
            }
        }

        AfterEach {
            Close-TestWindow
            $null = Set-OADUCLanguage -Language 'en-US'
            Clear-HMADFormState
        }
        AfterAll { $script:HMADFormInline = $false }

        It 'Has a test for each form' -TestCases @{ Cases = $Cases; Panels = $Panels } {
            $Catalog = Get-HMADFormCatalog
            @($Catalog.Keys | Where-Object { $_ -notin @($Cases.Form) + @($Panels.Form) -and $_ -notlike 'Preference*' }) | Should -BeNullOrEmpty
            # Both ways where the form has both.
            foreach ($Form in $Catalog.Values) {
                if ($Form.Mode -ne 'Both' -or $Form.Name -like 'Preference*' -or $Form.Name -in $Panels.Form) { continue }
                @($Cases | Where-Object { $_.Form -eq $Form.Name } | ForEach-Object { $_.Mode } | Sort-Object -Unique) | Should -Be @('Edit', 'New') -Because $Form.Name
            }
        }

        It 'Is the one of HMAD: <Form>, <Mode>, <Language>' -ForEach $Cases {
            $null = Set-OADUCLanguage -Language $Language
            $Plain = Show-TestWindow -Form $Form -Mode $Mode
            $Expected = @(Get-TestWindowView -Window $Plain)
            $Seen = @(Get-TestWindowView -Window $Plain -Seen)
            $Seen.Count | Should -BeGreaterThan 6
            $Plain.Tag.Form | Should -BeNullOrEmpty
            Invoke-TestOk -Window $Plain
            $After = @(Get-TestWindowView -Window $Plain)
            $AfterSeen = @(Get-TestWindowView -Window $Plain -Seen)
            Close-TestWindow

            $Window = Show-TestWindow -Form $Form -Mode $Mode -Json (Get-TestFile -Form $Form)
            $Window.Tag.Form | Should -BeNullOrEmpty
            Assert-TestSame -Value @(Get-TestWindowView -Window $Window) -Expected $Expected -What "$Form with the file"
            Invoke-TestOk -Window $Window
            Assert-TestSame -Value @(Get-TestWindowView -Window $Window) -Expected $After -What "$Form with the file, after OK"
            Close-TestWindow

            # The file with one thing changed: the engine has every field of it.
            $Changed = Show-TestWindow -Form $Form -Mode $Mode -Json (Get-TestFile -Form $Form -Changed)
            $Changed.Tag.Form | Should -Not -BeNullOrEmpty
            Assert-TestSame -Value @(Get-TestWindowView -Window $Changed -Seen) -Expected $Seen -What "$Form with the file, one thing changed in it"
            Invoke-TestOk -Window $Changed
            Assert-TestSame -Value @(Get-TestWindowView -Window $Changed -Seen) -Expected $AfterSeen -What "$Form with the file, one thing changed in it, after OK"
        }

        # The comparison above is worth what it sees.
        It 'Is not the one of HMAD once the file says another <What>' -ForEach @(
            @{ What = 'label'; Change = { param($Own) $Own.fields[0].label = 'Another' } }
            @{ What = 'tab of a field'; Change = { param($Own) $Own.fields[0].tab = 'Account' } }
            @{ What = 'order of the tabs'; Change = { param($Own) [array]::Reverse($Own.tabs) } }
            @{ What = 'name of a tab'; Change = { param($Own) $Own.tabs[0].label = 'Another' } }
            @{ What = 'visibility'; Change = { param($Own) $Own.fields[0].visible = $false } }
            @{ What = 'activation'; Change = { param($Own) $Own.fields[0].readOnly = $true } }
            @{ What = 'value'; Change = { param($Own) $Own.fields[0].default = 'Another' } }
            @{ What = 'required field'; Change = { param($Own) $Own.fields[0].required = $true } }
        ) {
            $Plain = Show-TestWindow -Form 'NewUser' -Mode 'New'
            $Seen = @(Get-TestWindowView -Window $Plain -Seen)
            Close-TestWindow
            $Copy = Get-TestFile -Form 'NewUser' | ConvertFrom-Json -AsHashtable
            & $Change $Copy.forms.NewUser
            $Window = Show-TestWindow -Form 'NewUser' -Mode 'New' -Json ($Copy | ConvertTo-Json -Depth 20)
            { Assert-TestSame -Value @(Get-TestWindowView -Window $Window -Seen) -Expected $Seen -What 'NewUser' } | Should -Throw '*is not the one of HMAD*'
        }

        It 'Is the one of HMAD: <Form> of Group Policy Management, <Language>' -ForEach $Panels {
            $null = Set-OADUCLanguage -Language $Language
            $Source = ConvertTo-PSGPOLocalizedXaml -Xaml (Get-PSGPOManagerWindowXaml)
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Ui = Get-OADUCAvaloniaNamedControl -Root $Window -Xaml $Source
            # The panel of the form: the fields are in it.
            $Json = Get-TestFile -Form $Form
            $Panel = Get-HMADFormTab -Control $Ui[(Get-HMADFormCatalog)[$Form].Fields[0].Control]
            $Panel = if ($Panel) { $Panel.Parent } else { Get-HMADFormTop -Control $Ui[(Get-HMADFormCatalog)[$Form].Fields[0].Control] }
            $Expected = @(Get-TestView -Root $Panel)
            # Of the panel alone: those of the console are hidden until they are opened.
            foreach ($Action in 'New', 'Edit') {
                $Made = Initialize-HMADForm -Name $Form -Directory (New-TestDomain -Json $Json) -Ui $Ui -Action $Action
                $Made | Should -BeNullOrEmpty
                Assert-TestSame -Value @(Get-TestView -Root $Panel) -Expected $Expected -What "$Form with the file"
            }
            for ($Around = $Panel; $Around; $Around = $Around.Parent) { $Around.IsVisible = $true }
            $Seen = @(Get-TestView -Root $Panel -Seen)
            $Made = Initialize-HMADForm -Name $Form -Directory (New-TestDomain -Json (Get-TestFile -Form $Form -Changed)) -Ui $Ui -Action New
            $Made | Should -Not -BeNullOrEmpty
            Assert-TestSame -Value @(Get-TestView -Root $Panel -Seen) -Expected $Seen -What "$Form with the file, one thing changed in it"
        }

        It 'Is the one of HMAD: the items of the preferences, <_>' -ForEach 'en-US', 'fr-FR' {
            $null = Set-OADUCLanguage -Language $_
            $null = Set-PSGPOLanguage -Language $_
            try {
                $Directory = New-TestDomain -Json ([System.IO.File]::ReadAllText($script:DefaultPath))
                $Seen = @{}
                foreach ($Type in @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Properties -and -not $_.IsCollection })) {
                    if ($Seen[$Type.Element]) { continue }
                    $Seen[$Type.Element] = $true
                    $Name = "Preference$($Type.Element)"
                    $Made = New-PSGPOPreferenceForm -Type $Type -Scope Machine -Item $null -Directory $null
                    $Expected = @(Get-TestView -Root $Made.Panel)
                    foreach ($Action in 'New', 'Edit') {
                        Initialize-HMADForm -Name $Name -Directory $Directory -Ui ([hashtable]$Made.Controls) -Action $Action | Should -BeNullOrEmpty -Because $Name
                        Assert-TestSame -Value @(Get-TestView -Root $Made.Panel) -Expected $Expected -What "$Name with the file"
                    }
                    $Shown = @(Get-TestView -Root $Made.Panel -Seen)
                    Initialize-HMADForm -Name $Name -Directory (New-TestDomain -Json (Get-TestFile -Form $Name -Changed)) -Ui ([hashtable]$Made.Controls) -Action New | Should -Not -BeNullOrEmpty -Because $Name
                    Assert-TestSame -Value @(Get-TestView -Root $Made.Panel -Seen) -Expected $Shown -What "$Name with the file, one thing changed in it"
                }
                $Seen.Count | Should -BeGreaterThan 30
            } finally { $null = Set-PSGPOLanguage -Language 'en-US' }
        }
    }
}
