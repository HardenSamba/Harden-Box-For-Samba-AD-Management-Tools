#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The tabs of the forms: the one each field of the catalog says it is on (Page) is the one it is on in its
# window; a tab without anything to show is hidden; a window opens on its first tab, and does not change its
# size from one to another; a field a window refuses OK for is shown, on its tab, with the focus. Real windows
# on the sample directories. Skipped when the Avalonia runtime is not installed.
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
        if (Get-OADUCAvaloniaPath -Rid (Get-OADUCAvaloniaRid)) { Initialize-OADUCAvaloniaRuntime }
        $script:Shown = [System.Collections.Generic.List[object]]::new()
        $script:HMADFormInline = $true

        # The window of a form, shown and laid out.
        function Show-TestForm {
            param([string]$Form, $Directory = (New-TestDirectory))
            $Window = & $script:Maker[$Form] $Directory
            $script:Shown.Add($Window)
            $Window.Show()
            Invoke-UiLoop -TimeoutMilliseconds 50
            $Window
        }
        function Get-TestUi { param($Window) if ($Window.Tag.Controls) { $Window.Tag.Controls } else { $Window.Tag.Ui } }
        # The strip of the form of a window: a window has one, and none when it asks one question.
        function Get-TestStrip {
            param($Window)
            @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Window) | Where-Object { $_ -is [Avalonia.Controls.TabControl] -and $_.Classes.Contains('form') })
        }
        # The focus is on the control, or in it.
        function Test-TestFocus {
            param($Control)
            [bool]$Control.IsKeyboardFocusWithin
        }
        # Each field of a form is on the tab its catalog says.
        function Assert-TestPage {
            param([string]$Form, [System.Collections.IDictionary]$Ui)
            $Wrong = foreach ($Field in (Get-HMADFormCatalog)[$Form].Fields) {
                $Control = $Ui[$Field.Control]
                # A window of a model makes the fields it has for this object only.
                if (-not $Control) { continue }
                $Page = Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Control)
                if ($Page -cne $Field.Page) { "$Form.$($Field.Name): '$Page', not '$($Field.Page)'" }
                foreach ($Name in $Field.With) {
                    $Beside = Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Ui[$Name])
                    if ($Ui[$Name] -and $Beside -cne $Field.Page) { "$Form.$($Field.Name) and ${Name}: '$Beside'" }
                }
            }
            $Wrong | Should -BeNullOrEmpty
        }
    }

    AfterAll {
        $script:HMADFormInline = $false
        Remove-HMADFormWorker
        Clear-HMADFormState
    }

    Describe 'The tab of each field of the catalog' -Skip:$AvaloniaMissing {
        BeforeDiscovery {
            $Question = 'ResetPassword', 'RenameObject', 'DhcpExclusion', 'DhcpServer', 'ApproveGpo', 'RenameGpo', 'CopyGpo', 'ImportGpo', 'ImportWmiFilter', 'ExportWmiFilter'
            $Xaml = @{
                ResetPassword = 'Get-OADUCResetPasswordWindowXaml'; RenameObject = 'Get-OADUCObjectActionWindowXaml'; NewDirectoryEntry = 'Get-OADUCDirectoryEntryWindowXaml'
                DelegationRole = 'Get-OADUCDelegationRoleWindowXaml'; PasswordSettings = 'Get-OADUCPasswordPolicyEditorXaml'; GpoPasswordSettings = 'Get-PSGPOPasswordPolicyEditorXaml'
                DnsRecord = 'Get-OADUCDnsRecordWindowXaml'; DnsZone = 'Get-OADUCDnsZoneWindowXaml'
                DhcpScope = 'Get-OADUCDhcpScopeWindowXaml'; DhcpReservation = 'Get-OADUCDhcpReservationWindowXaml'; DhcpExclusion = 'Get-OADUCDhcpFieldWindowXaml'; DhcpServer = 'Get-OADUCDhcpFieldWindowXaml'
                DhcpOption = 'Get-OADUCDhcpOptionWindowXaml'; DhcpClass = 'Get-OADUCDhcpClassWindowXaml'; DhcpDefinition = 'Get-OADUCDhcpDefinitionWindowXaml'
            }
            foreach ($Name in 'NewUser', 'NewGroup', 'NewComputer', 'NewContact', 'NewOrganizationalUnit') { $Xaml[$Name] = 'Get-OADUCNewObjectWindowXaml' }
            foreach ($Name in 'NewGpo', 'ApproveGpo', 'RenameGpo', 'CopyGpo', 'ImportGpo', 'NewStarterGpo', 'NewWmiFilter', 'ImportWmiFilter', 'ExportWmiFilter', 'GpoScript') { $Xaml[$Name] = 'Get-PSGPOManagerWindowXaml' }
            $XamlForms = @($Xaml.Keys | Sort-Object | ForEach-Object { @{ Form = $_; Xaml = $Xaml[$_]; Single = $_ -in $Question } })
            $SiteForms = @{ Site = 'Site'; Subnet = 'Subnet'; SiteLink = 'SiteLink'; SiteLinkBridge = 'SiteLinkBridge'; SiteTransport = 'Transport'; SiteSettings = 'SiteSettings'; SiteServer = 'Server'; SiteServerSettings = 'NtdsSettings'; SiteConnection = 'Connection' }
            $SiteForms = @($SiteForms.Keys | Sort-Object | ForEach-Object { @{ Form = $_; Kind = $SiteForms[$_] } })
        }
        AfterEach { Close-TestWindow }

        It 'Has a test for each form' -TestCases @{ XamlForms = $XamlForms; SiteForms = $SiteForms } {
            $Tested = @($XamlForms.Form) + @($SiteForms.Form) + 'DhcpPolicy' + @((Get-HMADFormCatalog).Keys | Where-Object { $_ -like 'Preference*' -or $_ -like '*Properties' })
            @((Get-HMADFormCatalog).Keys | Where-Object { $_ -notin $Tested }) | Should -BeNullOrEmpty
        }

        It 'Is the one <Form> has it on' -ForEach $XamlForms {
            $Source = & $Xaml
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Ui = Get-OADUCAvaloniaNamedControl -Root $Window -Xaml $Source
            $Fields = (Get-HMADFormCatalog)[$Form].Fields
            @($Fields | Where-Object { -not $Ui[$_.Control] }) | Should -BeNullOrEmpty
            @($Fields | Where-Object { [bool]$_.Page -eq $Single }) | Should -BeNullOrEmpty -Because 'a window of one question has no tab, the others have one'
            Assert-TestPage -Form $Form -Ui $Ui
        }

        It 'Is the one the window of <Form> has it on' -ForEach $SiteForms {
            $Directory = New-TestDirectory
            $Topology = $Directory.GetReplicationTopology()
            $Server = @($Topology.Servers)[0]
            $Item = switch ($Kind) { 'Transport' { @($Topology.Transports)[0] } 'SiteSettings' { @($Topology.Sites)[0] } { $_ -in 'Server', 'NtdsSettings' } { $Server } 'Connection' { @($Topology.Connections)[0] } default { $null } }
            $Context = switch ($Kind) { { $_ -in 'SiteLink', 'SiteLinkBridge' } { 'IP' } 'Connection' { $Server } default { $null } }
            $Window = New-OADUCSiteObjectWindow -Directory $Directory -Kind $Kind -Item $Item -Context $Context
            $script:Shown.Add($Window)
            @($Window.Tag.Controls.Keys).Count | Should -BeGreaterThan 0
            Assert-TestPage -Form $Form -Ui $Window.Tag.Controls
        }

        It 'Is the one the window of DhcpPolicy has it on' {
            $Window = & $script:Maker.DhcpPolicy (New-TestDirectory)
            $script:Shown.Add($Window)
            Assert-TestPage -Form 'DhcpPolicy' -Ui $Window.Tag.Ui
        }

        It 'Is the one the form of each item of the preferences has it on, its tabs with a text in French' {
            $Types = @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Properties -and -not $_.IsCollection })
            $French = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Resources' 'Strings' 'fr-FR.psd1') -SkipLimitCheck
            $Names = @{}
            foreach ($Type in $Types) {
                $Made = New-PSGPOPreferenceForm -Type $Type -Scope Machine -Item $null -Directory $null
                Assert-TestPage -Form "Preference$($Type.Element)" -Ui ([hashtable]$Made.Controls)
                $Pages = @($Made.Panel.Items | ForEach-Object { Get-HMADFormTabName -Tab $_ })
                $Pages[0] | Should -Be 'General'
                $Pages[-1] | Should -Be 'Common' -Because 'the dialogs of GPMC end with it'
                foreach ($Tab in $Made.Panel.Items) { $Tab.Content.Children.Count | Should -BeGreaterThan 0 -Because "the tab $($Tab.Tag) of $($Type.Element) has something" }
                $Names["$($Type.Element)"] = $Pages
            }
            $Names.NTService | Should -Be @('General', 'Recovery', 'Common')
            $Names.PortPrinter | Should -Be @('General', 'Port Settings', 'Common')
            $Names.RegionalOptions | Should -Be @('General', 'Numbers', 'Currency', 'Time', 'Date', 'Common')
            $Names.VPN | Should -Be @('General', 'Options', 'Security', 'Networking', 'Common')
            $Names.Registry | Should -Be @('General', 'Common')
            @($Names.Values | ForEach-Object { $_ } | Sort-Object -Unique | Where-Object { -not $French.Contains($_) }) | Should -BeNullOrEmpty
        }

        It 'Is the one the properties of a <_> have it on' -ForEach @('User', 'Group', 'Computer', 'Contact', 'OrganizationalUnit') {
            $Name = "${_}Properties"
            $Directory = New-TestDirectory -Form $Name -Fields '{ "field": "description", "label": "L" }'
            $Object = if ($_ -eq 'OrganizationalUnit') { $Directory.FindObject('OU=Paris,OU=Sites,DC=corp,DC=contoso,DC=com') } else { @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @($_), $false, 500))[0] }
            $Window = New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $Object.DistinguishedName) -Directory $Directory
            $script:Shown.Add($Window)
            $Fields = @($Window.Tag.Form.Fields.Values)
            $Fields.Count | Should -BeGreaterThan 3
            @($Fields | Where-Object { (Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $_.Control)) -cne $_.Spec.Page } | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
        }
    }

    Describe 'The tabs of a window' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Opens <Form> on <Tabs>, its first one, each as high' -ForEach @(
            @{ Form = 'NewUser'; Tabs = 'General', 'Account'; Hidden = @() }
            @{ Form = 'NewGroup'; Tabs = , 'General'; Hidden = , 'Account' }
            @{ Form = 'NewDirectoryEntry'; Tabs = , 'General'; Hidden = @() }
            @{ Form = 'DelegationRole'; Tabs = 'General', 'Tasks', 'Permissions'; Hidden = @() }
            @{ Form = 'PasswordSettings'; Tabs = 'Password Settings', 'Password age', 'Account lockout', 'Directly Applies To'; Hidden = @() }
            @{ Form = 'GpoPasswordSettings'; Tabs = 'Password Settings', 'Password age', 'Account lockout', 'Directly Applies To'; Hidden = @() }
            @{ Form = 'DnsRecord'; Tabs = , 'General'; Hidden = , 'Security' }
            @{ Form = 'DnsZone'; Tabs = , 'General'; Hidden = 'Start of Authority (SOA)', 'Name Servers', 'Security' }
            @{ Form = 'DhcpScope'; Tabs = 'General', 'Exclusions', 'Lease'; Hidden = @() }
            @{ Form = 'DhcpReservation'; Tabs = , 'General'; Hidden = @() }
            @{ Form = 'DhcpOption'; Tabs = 'General', 'Advanced'; Hidden = @() }
            @{ Form = 'DhcpPolicy'; Tabs = 'General', 'Conditions', 'IP Address Range', 'Lease'; Hidden = @() }
            @{ Form = 'DhcpClass'; Tabs = , 'General'; Hidden = @() }
            @{ Form = 'DhcpDefinition'; Tabs = , 'General'; Hidden = @() }
            @{ Form = 'Site'; Tabs = , 'General'; Hidden = , 'Security' }
        ) {
            $Window = Show-TestForm -Form $Form
            $Strips = @(Get-TestStrip -Window $Window)
            $Strips.Count | Should -Be 1
            $Items = @($Strips[0].Items)
            @($Items | Where-Object IsVisible | ForEach-Object { Get-HMADFormTabName -Tab $_ }) | Should -Be $Tabs
            @($Items | Where-Object { -not $_.IsVisible } | ForEach-Object { Get-HMADFormTabName -Tab $_ }) | Should -Be $Hidden
            $Strips[0].SelectedIndex | Should -Be 0
            $Focus = [Avalonia.Controls.TopLevel]::GetTopLevel($Window).FocusManager.GetFocusedElement()
            if ($Focus) { [object]::ReferenceEquals((Get-HMADFormTab -Control $Focus), $Items[0]) | Should -BeTrue -Because 'the focus is on the first tab' }
            $Size = $Window.Bounds.Size
            foreach ($Tab in @($Items | Where-Object IsVisible)) {
                $Strips[0].SelectedItem = $Tab
                Invoke-UiLoop -TimeoutMilliseconds 50
                "$($Window.Bounds.Size)" | Should -Be "$Size" -Because "the tab $($Tab.Tag) does not change the size of the window"
                # What it shows is in it, nothing below its edge.
                $Tab.Content.Bounds.Height | Should -BeLessOrEqual $Strips[0].Bounds.Height
            }
        }

        It 'Has no tab in a window of one question' -ForEach @('ResetPassword', 'DhcpExclusion') {
            @(Get-TestStrip -Window (Show-TestForm -Form $_)).Count | Should -Be 0
        }

        It 'Shows every tab of the properties of a zone' {
            $Directory = New-TestDirectory
            $Window = New-OADUCDnsZoneWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0] -OnStorage {}
            $script:Shown.Add($Window)
            @((Get-TestStrip -Window $Window)[0].Items | Where-Object IsVisible | ForEach-Object { $_.Tag }) | Should -Be @('General', 'Start of Authority (SOA)', 'Name Servers', 'Security')
            $Window.Tag.Ui.zoneNameServersTextBlock.Text | Should -Match '^dc01\.corp\.contoso\.com'
        }

        It 'Hides the ranges of a policy of the server' {
            $Window = New-OADUCDhcpPolicyWindow -DhcpServer @(Get-OADUCDhcpServer -Directory (New-TestDirectory))[0]
            $script:Shown.Add($Window)
            $Window.Tag.Ui.policyRangeTab.IsVisible | Should -BeFalse
        }

        It 'Hides a tab when Forms.json hides its every field, and shows it again with one of them' {
            $Directory = New-TestDirectory -Form 'DhcpScope' -Fields '{ "field": "exclusions", "visible": false }, { "field": "leaseDays", "visible": { "command": "$Request.name -ne ''Short''" } }, { "field": "leaseHours", "visible": { "command": "$Request.name -ne ''Short''" } }, { "field": "leaseMinutes", "visible": { "command": "$Request.name -ne ''Short''" } }'
            $Window = Show-TestForm -Form 'DhcpScope' -Directory $Directory
            $Ui = $Window.Tag.Ui
            $Window.Tag.Form | Should -Not -BeNullOrEmpty -Because $Ui.scopeErrorTextBlock.Text
            $Ui.scopeExclusionTab.IsVisible | Should -BeFalse
            $Ui.scopeLeaseTab.IsVisible | Should -BeTrue
            $Ui.scopeTabs.SelectedItem = $Ui.scopeLeaseTab
            $Ui.scopeNameTextBox.Text = 'Short'
            $Ui.scopeLeaseTab.IsVisible | Should -BeFalse
            $Ui.scopeGeneralTab.IsSelected | Should -BeTrue -Because 'the tab it was on is hidden'
            $Ui.scopeNameTextBox.Text = 'Long'
            $Ui.scopeLeaseTab.IsVisible | Should -BeTrue
        }

        It 'Keeps hidden a tab the window hides, whatever Forms.json says of its fields' {
            $Directory = New-TestDirectory -Form 'DhcpPolicy' -Fields '{ "field": "range", "label": "Addresses" }'
            $Window = New-OADUCDhcpPolicyWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0]
            $script:Shown.Add($Window)
            $Window.Tag.Ui.policyRangeTab.IsVisible | Should -BeFalse
        }

        It 'Keeps a tab that has something else than the fields hidden' {
            $Names = @((Get-HMADFormCatalog).DnsZone.Fields | Where-Object Page -EQ 'General' | ForEach-Object { "{ `"field`": `"$($_.Name)`", `"visible`": false }" }) -join ', '
            $Directory = New-TestDirectory -Form 'DnsZone' -Fields $Names
            $Window = New-OADUCDnsZoneWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0] -OnStorage {}
            $script:Shown.Add($Window)
            $Window.Tag.Ui.zoneChangeTypeButton.IsVisible | Should -BeTrue
            $Window.Tag.Ui.zoneGeneralTab.IsVisible | Should -BeTrue
        }

        It 'Shows the tabs of a panel that stays again, once its form is as HMAD makes it' {
            $Source = Get-PSGPOManagerWindowXaml
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Ui = Get-OADUCAvaloniaNamedControl -Root $Window -Xaml $Source
            $Names = @((Get-HMADFormCatalog).NewGpo.Fields | Where-Object Page -EQ 'Security Filtering' | ForEach-Object { "{ `"field`": `"$($_.Name)`", `"visible`": false }" }) -join ', '
            $Form = Initialize-HMADForm -Name 'NewGpo' -Directory (New-TestDirectory -Form 'NewGpo' -Fields $Names) -Ui $Ui -ErrorBlock $Ui.newGpoErrorTextBlock
            $Form | Should -Not -BeNullOrEmpty -Because $Ui.newGpoErrorTextBlock.Text
            $Ui.newGpoFilteringTab.IsVisible | Should -BeFalse
            Reset-HMADForm -Form $Form
            $Ui.newGpoFilteringTab.IsVisible | Should -BeTrue
        }

        It 'Selects another tab when the one shown is hidden' {
            $Window = Show-TestForm -Form 'DhcpScope'
            $Ui = $Window.Tag.Ui
            $Ui.scopeTabs.SelectedItem = $Ui.scopeLeaseTab
            Set-HMADFormTabVisible -Tab $Ui.scopeLeaseTab -Visible $false
            [object]::ReferenceEquals($Ui.scopeTabs.SelectedItem, $Ui.scopeGeneralTab) | Should -BeTrue
            $Ui.scopeLeaseTab.IsVisible | Should -BeFalse
        }

        It 'Writes the names of the tabs in the language of the window, and knows them in English' {
            try {
                $null = Set-OADUCLanguage -Language 'fr-FR'
                $Window = Show-TestForm -Form 'DhcpScope'
                $Window.Tag.Ui.scopeLeaseTab.Header | Should -Be "Dur$([char]0xE9)e du bail"
                Get-HMADFormTabName -Tab $Window.Tag.Ui.scopeLeaseTab | Should -Be 'Lease'
                (New-HMADFormTab -Name 'Lease' -Content $null).Header | Should -Be "Dur$([char]0xE9)e du bail"
                # The console of the GPOs in English, after one of the directory in French.
                $null = Set-PSGPOLanguage -Language 'en-US'
                foreach ($Name in 'General', 'Lease') { (New-HMADFormTab -Name $Name -Content $null).Header | Should -Be $Name }
            } finally { $null = Set-OADUCLanguage -Language 'en-US' }
        }
    }

    Describe 'The texts of the windows in French, longer than in English' -Skip:$AvaloniaMissing {
        BeforeAll {
            # The width a text takes, as a control writes it.
            function Get-TestTextWidth {
                param([string]$Text, $As)
                $Block = [Avalonia.Controls.TextBlock]::new()
                $Block.Text = $Text
                $Block.FontFamily = $As.FontFamily
                $Block.FontSize = $As.FontSize
                $Block.Measure([Avalonia.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
                $Block.DesiredSize.Width
            }
        }

        BeforeEach {
            $null = Set-OADUCLanguage -Language 'fr-FR'
            $null = Set-PSGPOLanguage -Language 'fr-FR'
        }

        AfterEach {
            Close-TestWindow
            $null = Set-OADUCLanguage -Language 'en-US'
            $null = Set-PSGPOLanguage -Language 'en-US'
        }

        It 'Shows the whole text of the buttons of Group Policy Management' {
            $Source = ConvertTo-PSGPOLocalizedXaml -Xaml (Get-PSGPOManagerWindowXaml)
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Buttons = @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Window) | Where-Object { $_ -is [Avalonia.Controls.Button] -and -not [double]::IsNaN($_.Width) })
            $Buttons.Count | Should -BeGreaterThan 20
            # Out of their panels, which are not shown: as wide as what they hold.
            $Row = [Avalonia.Controls.StackPanel]::new()
            $Row.HorizontalAlignment = [Avalonia.Layout.HorizontalAlignment]::Left
            $Shown = [Avalonia.Controls.Window]::new()
            $Shown.Content = $Row
            $script:Shown.Add($Shown)
            $Shown.Show()
            $Cut = foreach ($Button in $Buttons) {
                $Width = $Button.Width
                $null = $Button.Parent.Children.Remove($Button)
                $Button.Width = [double]::NaN
                $Row.Children.Add($Button)
                $Row.UpdateLayout()
                # Some pixels over the padding of the button are still seen.
                if ($Button.Bounds.Width -gt $Width + 4) { "$($Button.Name): $($Button.Bounds.Width), not $Width" }
                $Row.Children.Clear()
            }
            $Cut | Should -BeNullOrEmpty
        }

        It 'Shows the whole text of each choice of a zone: <_>' -ForEach 'New', 'Edit' {
            $Directory = New-TestDirectory
            $Zone = if ($_ -eq 'Edit') { @{ Zone = @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0]; OnStorage = {} } } else { @{} }
            $Window = New-OADUCDnsZoneWindow -Directory $Directory @Zone
            $script:Shown.Add($Window)
            $Window.Show()
            Invoke-UiLoop -TimeoutMilliseconds 50
            $Cut = foreach ($Box in $Window.Tag.Ui.zoneUpdateComboBox, $Window.Tag.Ui.zonePartitionComboBox) {
                if (-not $Box.IsEffectivelyVisible) { continue }
                # What the box writes its choice in: without its padding and its arrow.
                $Width = @([Avalonia.VisualTree.VisualExtensions]::GetVisualDescendants($Box) | Where-Object Name -EQ 'ContentPresenter')[0].Bounds.Width
                $Width | Should -BeGreaterThan 100
                foreach ($Text in (Get-HMADFormChoice -Control $Box)) { if ((Get-TestTextWidth -Text $Text -As $Box) -gt $Width) { "$($Box.Name): $Text" } }
            }
            $Cut | Should -BeNullOrEmpty
        }
    }

    Describe 'Show-HMADFormControl' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Selects the tab of a control and gives it the focus' {
            $Window = Show-TestForm -Form 'DhcpScope'
            $Ui = $Window.Tag.Ui
            Show-HMADFormControl -Control $Ui.scopeExclusionTextBox
            $Ui.scopeExclusionTab.IsSelected | Should -BeTrue
            Test-TestFocus $Ui.scopeExclusionTextBox | Should -BeTrue
            # A number: the box it is typed in.
            Show-HMADFormControl -Control $Ui.scopeHoursUpDown
            $Ui.scopeLeaseTab.IsSelected | Should -BeTrue
            Test-TestFocus $Ui.scopeHoursUpDown | Should -BeTrue
        }

        It 'Selects the tabs around the tab too' {
            $Box = [Avalonia.Controls.TextBox]::new()
            $Inner = [Avalonia.Controls.TabControl]::new()
            $Inner.Classes.Add('form')
            [void]$Inner.Items.Add((New-HMADFormTab -Name 'General' -Content ([Avalonia.Controls.TextBox]::new())))
            [void]$Inner.Items.Add((New-HMADFormTab -Name 'Lease' -Content $Box))
            $Outer = [Avalonia.Controls.TabControl]::new()
            foreach ($Content in [Avalonia.Controls.TextBlock]::new(), $Inner) { $Item = [Avalonia.Controls.TabItem]::new(); $Item.Content = $Content; [void]$Outer.Items.Add($Item) }
            $Window = [Avalonia.Controls.Window]::new()
            $Window.Content = $Outer
            $script:Shown.Add($Window)
            $Window.Show()
            Show-HMADFormControl -Control $Box
            @($Outer.SelectedIndex, $Inner.SelectedIndex) | Should -Be @(1, 1)
            $Box.IsFocused | Should -BeTrue
            # The tab of the form, not the one of the console around it.
            Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Box) | Should -Be 'Lease'
            Get-HMADFormTab -Control $Inner | Should -BeNullOrEmpty
        }

        It 'Leaves the window as it is for a control of a hidden tab, or for none' {
            $Window = Show-TestForm -Form 'DnsZone'
            $Ui = $Window.Tag.Ui
            Show-HMADFormControl -Control $Ui.zonePrimaryTextBox
            Show-HMADFormControl -Control $null
            $Ui.zoneGeneralTab.IsSelected | Should -BeTrue
        }

        It 'Shows the field Forms.json requires, on its tab' {
            $Directory = New-TestDirectory -Form 'DhcpScope' -Fields '{ "field": "exclusions", "required": true }'
            $Window = Show-TestForm -Form 'DhcpScope' -Directory $Directory
            $Ui = $Window.Tag.Ui
            $Ui.scopeNameTextBox.Text = 'Floor 1'; $Ui.scopeStartTextBox.Text = '10.9.0.10'; $Ui.scopeEndTextBox.Text = '10.9.0.20'
            Invoke-Click $Ui.scopeOkButton
            $Window.IsVisible | Should -BeTrue
            $Ui.scopeErrorTextBlock.Text | Should -Not -BeNullOrEmpty
            $Ui.scopeExclusionTab.IsSelected | Should -BeTrue
            Test-TestFocus $Ui.scopeExclusionTextBox | Should -BeTrue
        }

        It 'Shows the list of a field that has one, not its box' {
            $Directory = New-TestDirectory -Form 'NewGroup' -Fields '{ "field": "cn", "required": true, "list": [ "GG-One", "GG-Two" ] }'
            $Window = Show-TestForm -Form 'NewGroup' -Directory $Directory
            $Window.Tag.Ui.newGroupSamTextBox.Focus()
            Invoke-Click $Window.Tag.Ui.newOkButton
            $Window.IsVisible | Should -BeTrue
            Test-TestFocus $Window.Tag.Form.Fields['cn'].Link.Box | Should -BeTrue
        }
    }

    Describe 'A window that refuses OK shows the field' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It '<What>' -ForEach @(
            @{ What = 'A scope without a name, from another tab'; Form = 'DhcpScope'; Button = 'scopeOkButton'; Tab = 'scopeGeneralTab'; Control = 'scopeNameTextBox'; From = 'scopeLeaseTab'; Set = {} }
            @{ What = 'A scope without addresses'; Form = 'DhcpScope'; Button = 'scopeOkButton'; Tab = 'scopeGeneralTab'; Control = 'scopeStartTextBox'; From = 'scopeLeaseTab'; Set = { param($Ui) $Ui.scopeNameTextBox.Text = 'S' } }
            @{ What = 'A scope with an exclusion out of it'; Form = 'DhcpScope'; Button = 'scopeOkButton'; Tab = 'scopeExclusionTab'; Control = 'scopeExclusionTextBox'; From = 'scopeGeneralTab'; Set = { param($Ui) $Ui.scopeNameTextBox.Text = 'S'; $Ui.scopeStartTextBox.Text = '10.9.0.10'; $Ui.scopeEndTextBox.Text = '10.9.0.20'; $Ui.scopeExclusionTextBox.Text = '10.9.0.50' } }
            @{ What = 'A scope without a lease duration'; Form = 'DhcpScope'; Button = 'scopeOkButton'; Tab = 'scopeLeaseTab'; Control = 'scopeDaysUpDown'; From = 'scopeGeneralTab'; Set = { param($Ui) $Ui.scopeNameTextBox.Text = 'S'; $Ui.scopeStartTextBox.Text = '10.9.0.10'; $Ui.scopeEndTextBox.Text = '10.9.0.20'; $Ui.scopeDaysUpDown.Value = 0 } }
            @{ What = 'An option without a value'; Form = 'DhcpOption'; Button = 'optionOkButton'; Tab = 'optionGeneralTab'; Control = 'optionValueTextBox'; From = 'optionAdvancedTab'; Set = {} }
            @{ What = 'A policy without a condition'; Form = 'DhcpPolicy'; Button = 'policyOkButton'; Tab = 'policyConditionTab'; Control = 'policyVendorClassTextBox'; From = 'policyGeneralTab'; Set = { param($Ui) $Ui.policyNameTextBox.Text = 'P' } }
            @{ What = 'A policy with a wrong MAC address'; Form = 'DhcpPolicy'; Button = 'policyOkButton'; Tab = 'policyConditionTab'; Control = 'policyMacAddressTextBox'; From = 'policyGeneralTab'; Set = { param($Ui) $Ui.policyNameTextBox.Text = 'P'; $Ui.policyMacAddressTextBox.Text = 'zz' } }
            @{ What = 'A policy with a range out of its scope'; Form = 'DhcpPolicy'; Button = 'policyOkButton'; Tab = 'policyRangeTab'; Control = 'policyRangeTextBox'; From = 'policyGeneralTab'; Set = { param($Ui) $Ui.policyNameTextBox.Text = 'P'; $Ui.policyMacAddressTextBox.Text = '00-15-5d*'; $Ui.policyRangeTextBox.Text = '10.250.0.1 - 10.250.0.9' } }
            @{ What = 'A policy with a lease of nothing'; Form = 'DhcpPolicy'; Button = 'policyOkButton'; Tab = 'policyLeaseTab'; Control = 'policyDaysUpDown'; From = 'policyGeneralTab'; Set = { param($Ui) $Ui.policyNameTextBox.Text = 'P'; $Ui.policyLeaseCheckBox.IsChecked = $true; $Ui.policyDaysUpDown.Value = 0 } }
            @{ What = 'A reservation with a wrong address'; Form = 'DhcpReservation'; Button = 'reservationOkButton'; Tab = 'reservationGeneralTab'; Control = 'reservationAddressTextBox'; From = 'reservationGeneralTab'; Set = {} }
            @{ What = 'A reservation without a MAC address'; Form = 'DhcpReservation'; Button = 'reservationOkButton'; Tab = 'reservationGeneralTab'; Control = 'reservationClientTextBox'; From = 'reservationGeneralTab'; Set = { param($Ui) $Ui.reservationAddressTextBox.Text = '10.0.1.77' } }
            @{ What = 'A class that says nothing of its clients'; Form = 'DhcpClass'; Button = 'classOkButton'; Tab = 'classGeneralTab'; Control = 'classDataTextBox'; From = 'classGeneralTab'; Set = {} }
            @{ What = 'A definition without a name'; Form = 'DhcpDefinition'; Button = 'definitionOkButton'; Tab = 'definitionGeneralTab'; Control = 'definitionNameTextBox'; From = 'definitionGeneralTab'; Set = { param($Ui) $null = $Ui.definitionDescriptionTextBox.Focus() } }
            @{ What = 'A record without data'; Form = 'DnsRecord'; Button = 'recordOkButton'; Tab = 'recordGeneralTab'; Control = 'recordDataTextBox'; From = 'recordGeneralTab'; Set = {} }
            @{ What = 'A zone without a name'; Form = 'DnsZone'; Button = 'zoneOkButton'; Tab = 'zoneGeneralTab'; Control = 'zoneNameTextBox'; From = 'zoneGeneralTab'; Set = { param($Ui) $null = $Ui.zoneUpdateComboBox.Focus() } }
            @{ What = 'A role without a name'; Form = 'DelegationRole'; Button = 'roleOkButton'; Tab = 'roleGeneralTab'; Control = 'roleNameTextBox'; From = 'rolePermissionTab'; Set = {} }
            @{ What = 'A role that gives nothing'; Form = 'DelegationRole'; Button = 'roleOkButton'; Tab = 'roleTaskTab'; Control = 'roleTaskPanel'; From = 'roleGeneralTab'; Set = { param($Ui) $Ui.roleNameTextBox.Text = 'R' } }
            @{ What = 'A user whose passwords are not the same'; Form = 'NewUser'; Button = 'newOkButton'; Tab = 'newAccountTab'; Control = 'newConfirmTextBox'; From = 'newGeneralTab'; Set = { param($Ui) $Ui.newFirstNameTextBox.Text = 'Zoe'; $Ui.newLastNameTextBox.Text = 'Test'; $Ui.newPasswordTextBox.Text = 'Secret.One.1'; $Ui.newConfirmTextBox.Text = 'Secret.Two.2' } }
            @{ What = 'A user without a name, from the other tab'; Form = 'NewUser'; Button = 'newOkButton'; Tab = 'newGeneralTab'; Control = 'newFullNameTextBox'; From = 'newAccountTab'; Set = {} }
            @{ What = 'A user whose password the domain refuses'; Form = 'NewUser'; Button = 'newOkButton'; Tab = 'newAccountTab'; Control = 'newPasswordTextBox'; From = 'newGeneralTab'; Set = { param($Ui) $Ui.newFullNameTextBox.Text = 'Zoe Test'; $Ui.newLogonTextBox.Text = 'zoe.test'; $Ui.newSamTextBox.Text = 'zoe.test'; $Ui.newPasswordTextBox.Text = 'a'; $Ui.newConfirmTextBox.Text = 'a' } }
            @{ What = 'Password settings with a minimum age above the maximum'; Form = 'PasswordSettings'; Button = 'editorOkButton'; Tab = 'editorAgeTab'; Control = 'editorMinAgeUpDown'; From = 'editorSettingsTab'; Set = { param($Ui) $Ui.editorNameTextBox.Text = 'PSO'; $Ui.editorPrecedenceUpDown.Value = 77; $Ui.editorEnforceMinAgeCheckBox.IsChecked = $true; $Ui.editorMinAgeUpDown.Value = 90; $Ui.editorEnforceMaxAgeCheckBox.IsChecked = $true; $Ui.editorMaxAgeUpDown.Value = 30 } }
            @{ What = 'Password settings whose count is reset after the lockout'; Form = 'GpoPasswordSettings'; Button = 'okButton'; Tab = 'lockoutTab'; Control = 'observationUpDown'; From = 'settingsTab'; Set = { param($Ui) $Ui.nameTextBox.Text = 'PSO'; $Ui.precedenceUpDown.Value = 77; $Ui.enforceLockoutCheckBox.IsChecked = $true; $Ui.lockForDurationRadio.IsChecked = $true; $Ui.durationUpDown.Value = 5; $Ui.observationUpDown.Value = 60 } }
            @{ What = 'Password settings without a name, from another tab'; Form = 'GpoPasswordSettings'; Button = 'okButton'; Tab = 'settingsTab'; Control = 'nameTextBox'; From = 'appliesToTab'; Set = {} }
        ) {
            $Window = Show-TestForm -Form $Form
            $Ui = Get-TestUi -Window $Window
            if (-not $Ui[$Tab]) { foreach ($Item in (Get-TestStrip -Window $Window)[0].Items) { $Ui[$Item.Name] = $Item } }
            & $Set $Ui
            $Ui[$From].IsSelected = $true
            Invoke-UiLoop -TimeoutMilliseconds 30
            Invoke-Click $Ui[$Button]
            $Window.IsVisible | Should -BeTrue -Because 'it is refused'
            $Ui[$Tab].IsSelected | Should -BeTrue -Because 'the tab of the field is shown'
            Test-TestFocus $Ui[$Control] | Should -BeTrue -Because "$Control has the focus"
        }

        It 'The expiration date of an account, from another page of its properties' {
            $Directory = New-TestDirectory
            $User = @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @('User'), $false, 500) | Where-Object Name -EQ 'Alice Martin')[0]
            $Window = New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $User.DistinguishedName) -Directory $Directory
            $script:Shown.Add($Window)
            $Window.Show()
            Invoke-UiLoop -TimeoutMilliseconds 50
            $State = $Window.Tag
            $Account = @($State.Ui.propertyTabs.Items | Where-Object { (Get-HMADFormTabName -Tab $_) -eq 'Account' })[0]
            $Date = @($State.Edits | Where-Object { $_.Kind -eq 'Expires' })[0].Control
            $Date | Should -Not -BeNullOrEmpty
            $Date.Text = 'not a date'
            $State.Ui.propertyTabs.SelectedIndex | Should -Be 0
            $null = Invoke-OADUCPropertiesApply -State $State
            $Account.IsSelected | Should -BeTrue
            Test-TestFocus $Date | Should -BeTrue
        }
    }

    Describe 'The forms of Group Policy Management' -Skip:$AvaloniaMissing {
        BeforeAll {
            function Invoke-TestMenu { param($Control) $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.MenuItem]::ClickEvent)) }
            function Find-TestNode {
                param($Roots, [scriptblock]$Where)
                $Stack = [System.Collections.Generic.Stack[object]]::new()
                foreach ($Root in $Roots) { $Stack.Push($Root) }
                while ($Stack.Count) { $Node = $Stack.Pop(); if (& $Where $Node) { return $Node }; foreach ($Child in $Node.Children) { $Stack.Push($Child) } }
            }
        }

        It 'Opens on the first tab each time, as high on each, and shows the field that is refused' {
            $Directory = Import-PSGPODirectory -Path (Join-Path $script:GpoSample 'Directory.sample.json')
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                $Ui.domainTreeView.SelectedItem = @($Ui.domainTreeView.ItemsSource)[0].Children[0]
                foreach ($Time in 1, 2) {
                    Invoke-TestMenu $Ui.newGpoMenuItem
                    Invoke-UiLoop -TimeoutMilliseconds 50
                    $Ui.newGpoGeneralTab.IsSelected | Should -BeTrue
                    Test-TestFocus $Ui.newGpoNameTextBox | Should -BeTrue
                    $Height = $Ui.newGpoPanel.Bounds.Height
                    $Ui.newGpoTabs.SelectedItem = $Ui.newGpoFilteringTab
                    Invoke-UiLoop -TimeoutMilliseconds 50
                    $Ui.newGpoPanel.Bounds.Height | Should -Be $Height
                    $Ui.directoryTabs.SelectedIndex | Should -Be 0 -Because 'the tabs of the console around are not those of the form'
                }
                # A name taken: refused, its tab shown.
                $Ui.newGpoNameTextBox.Text = 'Default Domain Policy'
                Invoke-Click $Ui.newGpoCreateButton
                $Ui.newGpoErrorTextBlock.Text | Should -Not -BeNullOrEmpty
                $Ui.newGpoGeneralTab.IsSelected | Should -BeTrue
                Test-TestFocus $Ui.newGpoNameTextBox | Should -BeTrue
                Invoke-Click $Ui.newGpoCancelButton

                # A filter without a query: the other tab.
                Invoke-TestMenu $Ui.newWmiFilterMenuItem
                Invoke-UiLoop -TimeoutMilliseconds 50
                Test-TestFocus $Ui.newWmiFilterNameTextBox | Should -BeTrue
                $Ui.newWmiFilterNameTextBox.Text = 'Servers only'
                Invoke-Click $Ui.newWmiFilterCreateButton
                $Ui.newWmiFilterErrorTextBlock.Text | Should -Be 'A WMI filter has at least one query.'
                $Ui.newWmiFilterQueryTab.IsSelected | Should -BeTrue
                Test-TestFocus $Ui.newWmiFilterQueryTextBox | Should -BeTrue
                Invoke-Click $Ui.newWmiFilterCancelButton

                # An item of the preferences, saved from its tab Common without its key.
                $Ui.domainTreeView.SelectedItem = Find-TestNode $Ui.domainTreeView.ItemsSource { param($Node) $Node.Header -eq 'C - Servers - Security Baseline' }
                Invoke-TestMenu $Ui.editGpoMenuItem
                $Ui.treeView.SelectedItem = Find-TestNode $Ui.treeView.ItemsSource { param($Node) $Node.Tag -is [GPOToolsPreferenceNode] -and $Node.Tag.Scope -eq 'Machine' -and $Node.Tag.Extension.Id -eq 'Registry' }
                Invoke-Click $Ui.preferencesNewButton
                $Tabs = $Ui.preferencesFormHost.Content
                $Tabs.SelectedIndex | Should -Be 0
                $Tabs.SelectedIndex = 1
                Invoke-UiLoop -TimeoutMilliseconds 50
                Invoke-Click $Ui.preferencesSaveButton
                $Ui.preferencesFormErrorTextBlock.Text | Should -Be 'Key path is required.'
                $Tabs.SelectedIndex | Should -Be 0
                $Key = @($Tabs.Items[0].Content.Children | Where-Object { $_ -is [Avalonia.Controls.AutoCompleteBox] })[0]
                Test-TestFocus $Key | Should -BeTrue
            }
        }
    }
}
