#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The fields Forms.json puts on another tab, the tabs it makes, their order and their names (HMADFormMove.ps1, and
# HMADFormProperty.ps1 for the properties of an object): in every form of the catalog, and the panels of Group Policy
# Management put back as they were. Skipped when the Avalonia runtime is not installed.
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
        # The sample directory has no schema.
        Mock Get-HMADActiveDirectorySchema {
            foreach ($Each in $Name) {
                if ($Each -eq 'noSuchAttribute') { continue }
                @{ Name = $Each; IsSingleValued = $Each -notin 'otherTelephone', 'description'; Syntax = $(switch ($Each) { 'manager' { '2.5.5.1' } 'msTSAllowLogon' { '2.5.5.8' } default { '2.5.5.12' } }); SystemOnly = $false }
            }
        }

        # What is in an element, its place and its look, in the order of the window, a line each. A holder of the engine is
        # what it holds: it stays once it is made.
        function Get-TestTree {
            param($Element, [int]$Level = 0)
            $Inner = if ($Element -is [Avalonia.Controls.StackPanel] -and $Element.Children.Count -and $Element.Children[0] -is [Avalonia.Controls.Panel] -and $Element.Children[0].Children.Count -eq 1) { $Element.Children[0].Children[0] }
            $Link = $null
            if ($Inner -and $script:HMADFormLink.TryGetValue($Inner, [ref]$Link) -and [object]::ReferenceEquals($Link.Holder, $Element)) {
                if ($Element.IsVisible -ne $Inner.IsVisible) { "$(' ' * $Level)HOLDER $($Element.IsVisible)" }
                Get-TestTree -Element $Inner -Level $Level
                return
            }
            $Id = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($Element)
            $Columns = if ($Element -is [Avalonia.Controls.Grid]) { "$($Element.ColumnDefinitions)" }
            "$(' ' * $Level)$($Element.GetType().Name) $($Element.Name) #$Id $($Element.IsVisible) $($Element.IsEnabled) $([Avalonia.Controls.Grid]::GetRow($Element)) $([Avalonia.Controls.Grid]::GetColumn($Element)) $($Element.MinHeight) $Columns $(if ($Element -is [Avalonia.Controls.TabItem]) { $Element.Header })"
            $Children = if ($Element -is [Avalonia.Controls.TabControl]) { $Element.Items } elseif ($Element -is [Avalonia.Controls.Window]) { $Element.Content } else { Get-HMADFormContent -Element $Element }
            foreach ($Child in @($Children)) { if ($Child -is [Avalonia.Controls.Control]) { Get-TestTree -Element $Child -Level ($Level + 1) } }
        }

        # What a field is shown with: its label, and what goes with it.
        function Get-TestCompany {
            param($Field, [hashtable]$Ui)
            @($Field.Control) + @($Field.Label | Where-Object { $_ }) + @($Field.Buttons) + @(foreach ($Name in @($Field.Spec.With) + @($Field.Spec.Beside)) { if ($Ui[$Name]) { $Ui[$Name] } })
        }

        # Each field of a form moved alone to a tab of its own, then every one: what goes with it, what stays, the values, and
        # the form put back.
        function Assert-TestMove {
            param([string]$Name, $Directory, [hashtable]$Ui, $Root, [string]$Action, [switch]$Every)
            $Spec = (Get-HMADFormCatalog)[$Name]
            # What the form is before: each label as the engine finds it. Nobody sees a field required.
            Set-TestDirectoryForm -Directory $Directory -Form $Name -Fields "{ `"field`": `"$(@($Spec.Fields | Where-Object { $_.Kind -notin 'Password', 'Other' })[0].Name)`", `"recalculate`": false }"
            $Form = Initialize-HMADForm -Name $Name -Directory $Directory -Ui $Ui -Action $Action
            $Form | Should -Not -BeNullOrEmpty
            $Before = @{}
            foreach ($Field in $Form.Fields.Values) { $Before[$Field.Name] = @{ Label = $Field.Label; Value = "$(Get-HMADFormValue -Field $Field)"; Tab = Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Field.Control) } }
            $Names = @($Form.Fields.Keys)
            Reset-HMADForm -Form $Form
            $Tree = (Get-TestTree -Element $Root) -join "`n"
            $Cases = @(if (-not $Every) { foreach ($Each in $Names) { , @($Each) } }; , [string[]]@($Names[($Names.Count - 1)..0]))
            foreach ($Case in $Cases) {
                $What = "$Name with $($Case -join ', ') on another tab"
                Set-TestDirectoryForm -Directory $Directory -Form $Name -Fields (@($Case | ForEach-Object { "{ `"field`": `"$_`", `"tab`": `"Elsewhere`" }" }) -join ', ')
                $ErrorBlock = [Avalonia.Controls.TextBlock]::new()
                $ErrorBlock.IsVisible = $false
                $Form = Initialize-HMADForm -Name $Name -Directory $Directory -Ui $Ui -Action $Action -ErrorBlock $ErrorBlock
                $ErrorBlock.Text | Should -BeNullOrEmpty -Because $What
                $Strip = (Get-HMADFormTab -Control $Form.Fields[$Case[0]].Control).Parent
                foreach ($Field in $Form.Fields.Values) {
                    $Tab = if ($Field.Name -in $Case) { 'Elsewhere' } elseif ($Before[$Field.Name].Tab) { $Before[$Field.Name].Tab } else { 'General' }
                    foreach ($Part in (Get-TestCompany -Field $Field -Ui $Ui)) {
                        $On = Get-HMADFormTab -Control $Part
                        if ($Field.Name -notin $Case -and -not [object]::ReferenceEquals($Part, $Field.Control) -and -not [object]::ReferenceEquals($Part, $Field.Label)) { continue }
                        (Get-HMADFormTabName -Tab $On) | Should -Be $Tab -Because "$What ($($Field.Name): $($Part.GetType().Name) $($Part.Name))"
                        [object]::ReferenceEquals($On.Parent, $Strip) | Should -BeTrue -Because $What
                    }
                    # Its label is still the one it has, for who looks.
                    $Label = $Before[$Field.Name].Label
                    if ($Label) { [object]::ReferenceEquals($Field.Label, $Label) | Should -BeTrue -Because "$What ($($Field.Name) has its label)" }
                    if ($Label -and -not $Field.Spec.LabelName -and $Field.Kind -ne 'Check') {
                        $Found = Find-HMADFormLabel -Control $(if ($Field.Buttons.Count) { $Field.Buttons[0] } else { $Field.Control })
                        [object]::ReferenceEquals($Found, $Label) | Should -BeTrue -Because "$What ($($Field.Name) is beside its label)"
                    }
                    "$(Get-HMADFormValue -Field $Field)" | Should -Be $Before[$Field.Name].Value -Because "$What ($($Field.Name) has its value)"
                }
                # In the order of Forms.json.
                $Panel = $Form.Hosts['Elsewhere'].Panel
                $Order = @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Panel) | Where-Object { $_ -is [Avalonia.Controls.Control] })
                $Order.Count | Should -BeGreaterThan 0 -Because $What
                $At = @($Case | ForEach-Object { [Array]::IndexOf($Order, $Form.Fields[$_].Control) })
                ($At -join ' ') | Should -Be (@($At | Sort-Object) -join ' ') -Because "$What, in this order"
                Reset-HMADForm -Form $Form
                $After = (Get-TestTree -Element $Root) -join "`n"
                if ($After -cne $Tree) {
                    $Lines = $Tree -split "`n"
                    $Others = $After -split "`n"
                    $First = @(0..([Math]::Max($Lines.Count, $Others.Count)) | Where-Object { $Lines[$_] -cne $Others[$_] })[0]
                    throw "$What is not put back: line $First is '$($Others[$First])', not '$($Lines[$First])'"
                }
            }
        }
    }

    BeforeAll {
        # The window of a form, shown and laid out; its state.
        function Show-TestForm {
            param([string]$Form, [string]$Fields, [string]$Tabs, [scriptblock]$Make = $script:Maker[$Form])
            $Directory = New-TestDirectory -Form $Form -Fields $Fields -Tabs $Tabs
            $Window = & $Make $Directory
            $script:Shown.Add($Window)
            $Window.Show()
            Invoke-UiLoop -TimeoutMilliseconds 50
            if (-not $script:HMADFormInline) { Wait-TestRule -Form $Window.Tag.Form }
            $Window.Tag
        }
        # The commands are done.
        function Wait-TestRule {
            param($Form)
            Invoke-UiLoop -Until { -not @($Form.Fields.Values | ForEach-Object { $_.Rules.Values } | Where-Object { $_.Reading }).Count } -TimeoutMilliseconds 60000
        }
        # The strip of a form; the names of its tabs that are shown, in their order.
        function Get-TestStrip {
            param($State)
            @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($State.Window) | Where-Object { $_ -is [Avalonia.Controls.TabControl] -and $_.Classes.Contains('form') })[0]
        }
        function Get-TestTab { param($State) @((Get-TestStrip $State).Items | Where-Object IsVisible | ForEach-Object { Get-HMADFormTabName -Tab $_ }) }
        function Get-TestField { param($State, [string]$Tab) @($State.Form.Fields.Values | Where-Object { (Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $_.Control)) -eq $Tab -and (Test-TestVisible $_.Control) } | ForEach-Object { $_.Name }) }
        function Select-TestTab {
            param($State, [string]$Name)
            $Strip = Get-TestStrip $State
            $Strip.SelectedItem = @($Strip.Items | Where-Object { (Get-HMADFormTabName -Tab $_) -eq $Name })[0]
            Invoke-UiLoop -TimeoutMilliseconds 50
        }
    }

    AfterAll {
        $script:HMADFormInline = $false
        Remove-HMADFormWorker
        Clear-HMADFormState
    }

    BeforeDiscovery {
        # The windows of a XAML of their own, and the panels of Group Policy Management; the others are made by code, below.
        $Xaml = @{
            ResetPassword = 'Get-OADUCResetPasswordWindowXaml'; RenameObject = 'Get-OADUCObjectActionWindowXaml'; NewDirectoryEntry = 'Get-OADUCDirectoryEntryWindowXaml'
            DelegationRole = 'Get-OADUCDelegationRoleWindowXaml'; PasswordSettings = 'Get-OADUCPasswordPolicyEditorXaml'; GpoPasswordSettings = 'Get-PSGPOPasswordPolicyEditorXaml'
            DnsRecord = 'Get-OADUCDnsRecordWindowXaml'; DnsZone = 'Get-OADUCDnsZoneWindowXaml'
            DhcpScope = 'Get-OADUCDhcpScopeWindowXaml'; DhcpReservation = 'Get-OADUCDhcpReservationWindowXaml'; DhcpExclusion = 'Get-OADUCDhcpFieldWindowXaml'; DhcpServer = 'Get-OADUCDhcpFieldWindowXaml'
            DhcpOption = 'Get-OADUCDhcpOptionWindowXaml'; DhcpClass = 'Get-OADUCDhcpClassWindowXaml'; DhcpDefinition = 'Get-OADUCDhcpDefinitionWindowXaml'
        }
        foreach ($Name in 'NewUser', 'NewGroup', 'NewComputer', 'NewContact', 'NewOrganizationalUnit') { $Xaml[$Name] = 'Get-OADUCNewObjectWindowXaml' }
        foreach ($Name in 'NewGpo', 'ApproveGpo', 'RenameGpo', 'CopyGpo', 'ImportGpo', 'NewStarterGpo', 'NewWmiFilter', 'ImportWmiFilter', 'ExportWmiFilter', 'GpoScript') { $Xaml[$Name] = 'Get-PSGPOManagerWindowXaml' }
        $XamlForms = @($Xaml.Keys | Sort-Object | ForEach-Object { @{ Form = $_; Xaml = $Xaml[$_] } })
        $SiteForms = @{ Site = 'Site'; Subnet = 'Subnet'; SiteLink = 'SiteLink'; SiteLinkBridge = 'SiteLinkBridge'; SiteTransport = 'Transport'; SiteSettings = 'SiteSettings'; SiteServer = 'Server'; SiteServerSettings = 'NtdsSettings'; SiteConnection = 'Connection' }
        $SiteForms = @($SiteForms.Keys | Sort-Object | ForEach-Object { @{ Form = $_; Kind = $SiteForms[$_] } })
    }

    Describe 'Each field of each form on another tab, and the form put back' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Has a test for each form' -TestCases @{ XamlForms = $XamlForms; SiteForms = $SiteForms } {
            $Tested = @($XamlForms.Form) + @($SiteForms.Form) + 'DhcpPolicy' + @((Get-HMADFormCatalog).Keys | Where-Object { $_ -like 'Preference*' -or $_ -like '*Properties' })
            @((Get-HMADFormCatalog).Keys | Where-Object { $_ -notin $Tested }) | Should -BeNullOrEmpty
        }

        It 'Moves the fields of <Form>' -ForEach $XamlForms {
            $Source = & $Xaml
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Ui = Get-OADUCAvaloniaNamedControl -Root $Window -Xaml $Source
            Assert-TestMove -Name $Form -Directory (New-TestDirectory) -Ui $Ui -Root $Window -Action $(if ((Get-HMADFormCatalog)[$Form].Mode -eq 'Edit') { 'Edit' } else { 'New' })
        }

        It 'Moves the fields of the window of <Form>' -ForEach $SiteForms {
            $Directory = New-TestDirectory
            $Topology = $Directory.GetReplicationTopology()
            $Server = @($Topology.Servers)[0]
            $Item = switch ($Kind) { 'Transport' { @($Topology.Transports)[0] } 'SiteSettings' { @($Topology.Sites)[0] } { $_ -in 'Server', 'NtdsSettings' } { $Server } 'Connection' { @($Topology.Connections)[0] } default { $null } }
            $Context = switch ($Kind) { { $_ -in 'SiteLink', 'SiteLinkBridge' } { 'IP' } 'Connection' { $Server } default { $null } }
            $Window = New-OADUCSiteObjectWindow -Directory $Directory -Kind $Kind -Item $Item -Context $Context
            $script:Shown.Add($Window)
            Assert-TestMove -Name $Form -Directory $Directory -Ui $Window.Tag.Controls -Root $Window -Action $(if ($Item) { 'Edit' } else { 'New' })
        }

        It 'Moves the fields of DhcpPolicy' {
            $Directory = New-TestDirectory
            $Window = New-OADUCDhcpPolicyWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0]
            $script:Shown.Add($Window)
            Assert-TestMove -Name 'DhcpPolicy' -Directory $Directory -Ui $Window.Tag.Ui -Root $Window -Action New
        }

        It 'Moves the fields of the items of the preferences' {
            $Directory = New-TestDirectory
            $Seen = @{}
            foreach ($Type in @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Properties -and -not $_.IsCollection })) {
                if ($Seen[$Type.Element]) { continue }
                $Seen[$Type.Element] = $true
                $Made = New-PSGPOPreferenceForm -Type $Type -Scope Machine -Item $null -Directory $null
                Assert-TestMove -Name "Preference$($Type.Element)" -Directory $Directory -Ui ([hashtable]$Made.Controls) -Root $Made.Panel -Action New
            }
            $Seen.Count | Should -BeGreaterThan 30
        }
    }
    Describe 'The fields and the tabs of a window' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow; $script:HMADFormInline = $true }

        It 'Moves fields, adds attributes on any tab, orders and names the tabs, and writes the user' {
            $State = Show-TestForm -Form 'NewUser' -Tabs '{ "tab": "Contact" }, { "tab": "General", "label": { "en": "Names_1", "fr": "Noms" } }' -Fields '
                { "field": "givenName", "tab": "contact" }, { "field": "sn", "tab": "Contact", "label": "Family name" }, { "attribute": "mail", "label": "E-mail", "tab": "Contact", "required": true },
                { "attribute": "l", "label": "Site", "tab": "Account" }, { "attribute": "department" }, { "field": "password", "tab": "General" }'
            $State.Ui.newErrorTextBlock.Text | Should -BeNullOrEmpty
            Get-TestTab $State | Should -Be @('Contact', 'General', 'Account')
            $Strip = Get-TestStrip $State
            # _ is not the mark of an access key.
            $Strip.Items[1].Header | Should -Be 'Names__1'
            $Strip.SelectedIndex | Should -Be 0
            $State.Ui.newFirstNameTextBox.IsKeyboardFocusWithin | Should -BeTrue -Because 'the window begins with this field, on the first tab'
            Get-TestField $State 'Contact' | Should -Be @('givenName', 'sn', 'mail')
            Get-TestField $State 'Account' | Should -Be @('mustChangePassword', 'passwordNeverExpires', 'accountDisabled', 'l')
            Get-TestField $State 'General' | Should -Contain 'password'
            Get-TestField $State 'General' | Should -Contain 'department'
            # The first and the last name beside each other, as they were; the grid they were in leaves no gap.
            $Of = { param($Box) [Avalonia.VisualExtensions]::TranslatePoint($Box, [Avalonia.Point]::new(0, 0), $State.Window) }
            (& $Of $State.Ui.newFirstNameTextBox).Y | Should -Be (& $Of $State.Ui.newLastNameTextBox).Y
            (& $Of $State.Ui.newFirstNameTextBox).X | Should -BeLessThan (& $Of $State.Ui.newLastNameTextBox).X
            (Get-HMADFormCaptionText -Label $State.Form.Fields.sn.Label) | Should -Be 'Family name:'
            # What the window says of the tab Account is not true any more.
            $State.Ui.newAccountTextBlock.IsVisible | Should -BeFalse
            # Its size is the same on each tab, the buttons stay.
            $Size = "$($State.Window.Bounds.Size)"
            foreach ($Name in 'General', 'Account', 'Contact') {
                Select-TestTab $State $Name
                "$($State.Window.Bounds.Size)" | Should -Be $Size -Because "the tab $Name does not change the size of the window"
            }
            # What is required is asked on its tab.
            $State.Ui.newFirstNameTextBox.Text = 'Zoe'; $State.Ui.newLastNameTextBox.Text = 'Park'
            $State.Ui.newFullNameTextBox.Text | Should -Be 'Zoe Park' -Because 'the window still fills it'
            $State.Ui.newLogonTextBox.Text = 'zpark'
            Select-TestTab $State 'Account'
            Invoke-Click $State.Ui.newOkButton
            $State.Ui.newErrorTextBlock.Text | Should -Be 'E-mail is required.'
            Get-HMADFormTabName -Tab $Strip.SelectedItem | Should -Be 'Contact'
            $State.Form.Fields.mail.Control.IsKeyboardFocusWithin | Should -BeTrue
            $State.Form.Fields.mail.Control.Text = 'zoe@contoso.com'; $State.Form.Fields.l.Control.Text = 'Paris'; $State.Form.Fields.department.Control.Text = 'IT'
            Invoke-Click $State.Ui.newOkButton
            $State.Ui.newErrorTextBlock.Text | Should -Be 'E-mail is required.' -Because 'nothing else is refused'
            $State.Window.IsVisible | Should -BeFalse
            $Values = $State.Directory.ReadAttributes("CN=Zoe Park,$script:Paris")
            @($Values['givenName'], $Values['mail'], $Values['l'], $Values['department']) | Should -Be @('Zoe', 'zoe@contoso.com', 'Paris', 'IT')
        }

        It 'Writes the names of the tabs in the language of the window' {
            try {
                $null = Set-OADUCLanguage -Language 'fr-FR'
                $State = Show-TestForm -Form 'NewUser' -Tabs '{ "tab": "Contact", "label": { "en": "Contact", "fr": "Joindre" } }, { "tab": "Account", "label": "Logon" }' -Fields '{ "field": "sn", "tab": "Contact" }, { "attribute": "l", "tab": "Lease" }'
                @((Get-TestStrip $State).Items | ForEach-Object { $_.Header }) | Should -Be @('Joindre', 'Logon', "G$([char]0xE9)n$([char]0xE9)ral", "Dur$([char]0xE9)e du bail")
            } finally { $null = Set-OADUCLanguage -Language 'en-US' }
        }

        It 'Puts a field on a tab the window does not use for this object, without what this tab has' {
            $State = Show-TestForm -Form 'NewGroup' -Fields '{ "field": "groupType", "tab": "Account" }, { "attribute": "description", "tab": "Account" }'
            Get-TestTab $State | Should -Be @('General', 'Account')
            Get-TestField $State 'Account' | Should -Be @('groupType', 'description')
            Test-TestVisible $State.Ui.newPasswordTextBox | Should -BeFalse
            Test-TestVisible $State.Ui.newMustChangeCheckBox | Should -BeFalse
            Select-TestTab $State 'Account'
            $State.Ui.newTypeDistributionRadio.IsChecked = $true
            $State.Ui.newTypeSecurityRadio.IsChecked | Should -BeFalse
            $State.Ui.newScopeGlobalRadio.IsChecked | Should -BeTrue -Because 'it is another choice'
        }

        It 'Checks one button only of a choice on a tab not shown yet' {
            $State = Show-TestForm -Form 'NewGroup' -Fields '{ "field": "groupType", "tab": "Account", "default": "Distribution" }'
            $State.Ui.newTypeDistributionRadio.IsChecked | Should -BeTrue
            $State.Ui.newTypeSecurityRadio.IsChecked | Should -BeFalse
        }

        It 'Names a tab without showing it where the window does not use it' {
            Get-TestTab (Show-TestForm -Form 'NewGroup' -Tabs '{ "tab": "General", "label": "Group" }') | Should -Be 'General'
            $Zone = Show-TestForm -Form 'DnsZone' -Tabs '{ "tab": "Security", "label": "Permissions" }, { "tab": "Name Servers" }'
            Get-TestTab $Zone | Should -Be 'General'
            Get-HMADFormTabName -Tab (Get-TestStrip $Zone).SelectedItem | Should -Be 'General'
        }

        It 'Orders the tabs that have no field too, and opens on the first one' {
            $State = Show-TestForm -Form 'DelegationRole' -Tabs '{ "tab": "Permissions", "label": "Rights" }, { "tab": "General" }' -Fields ''
            Get-TestTab $State | Should -Be @('Permissions', 'General', 'Tasks')
            (Get-TestStrip $State).SelectedIndex | Should -Be 0
            (Get-TestStrip $State).Items[0].Header | Should -Be 'Rights'
        }

        It 'Reads the permissions when their tab is shown, not when the tabs are ordered' {
            $Before = [System.Collections.Generic.List[string]]::new()
            $State = Show-TestForm -Form 'DnsZone' -Tabs '{ "tab": "Name Servers" }, { "tab": "Security" }, { "tab": "General" }' -Make {
                param($Directory)
                $Window = New-OADUCDnsZoneWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0] -OnStorage {}
                $Tabs = $Window.Tag.Ui.zoneTabs
                $Before.Add("$(Get-HMADFormTabName -Tab $Tabs.SelectedItem)")
                $Window
            }
            $Before | Should -Be 'Name Servers'
            Get-TestTab $State | Should -Be @('Name Servers', 'Security', 'General', 'Start of Authority (SOA)')
            (Get-TestStrip $State).SelectedIndex | Should -Be 0
        }

        It 'Hides a field with the panel the window hides where it was, and its tab with it, commands <Mode>' -ForEach @(@{ Mode = 'run here'; Inline = $true }, @{ Mode = 'run by the worker'; Inline = $false }) {
            $script:HMADFormInline = $Inline
            $State = Show-TestForm -Form 'DnsRecord' -Fields '{ "field": "preference", "tab": "Mail", "required": true }, { "field": "timeToLive", "tab": "Cache", "visible": { "command": "$Request.type -ne ''CNAME''" } }, { "field": "priority", "tab": "Mail" }'
            $Ui = $State.Ui
            $Type = { param($Name) $Ui.recordTypeComboBox.SelectedIndex = (Get-HMADFormChoiceName -Field $State.Form.Fields.type).IndexOf($Name); Invoke-UiLoop -TimeoutMilliseconds 30; Wait-TestRule -Form $State.Form }
            & $Type 'A'
            Get-TestTab $State | Should -Be @('General', 'Cache')
            # Not asked while nobody sees it.
            Test-HMADFormShown -Field $State.Form.Fields.preference | Should -BeFalse
            & $Type 'MX'
            Get-TestTab $State | Should -Be @('General', 'Mail', 'Cache')
            Get-TestField $State 'Mail' | Should -Be 'preference'
            Test-HMADFormShown -Field $State.Form.Fields.preference | Should -BeTrue
            & $Type 'SRV'
            Get-TestField $State 'Mail' | Should -Be 'priority'
            & $Type 'CNAME'
            Get-TestTab $State | Should -Be 'General'
            & $Type 'MX'
            Get-TestTab $State | Should -Be @('General', 'Mail', 'Cache')
        }

        It 'Selects another tab when the one shown has nothing left to show' {
            $State = Show-TestForm -Form 'DnsRecord' -Fields '{ "field": "preference", "tab": "Mail" }'
            $State.Ui.recordTypeComboBox.SelectedIndex = (Get-HMADFormChoiceName -Field $State.Form.Fields.type).IndexOf('MX')
            Select-TestTab $State 'Mail'
            $State.Ui.recordTypeComboBox.SelectedIndex = (Get-HMADFormChoiceName -Field $State.Form.Fields.type).IndexOf('A')
            Get-HMADFormTabName -Tab (Get-TestStrip $State).SelectedItem | Should -Be 'General'
        }

        It 'Disables a field with the panel the window disables where it was' {
            $State = Show-TestForm -Form 'PasswordSettings' -Fields '{ "field": "lockoutThreshold", "tab": "Password Settings", "required": true }, { "field": "lockoutDuration", "tab": "Notes" }'
            $Ui = $State.Ui
            $Threshold = $State.Form.Fields.lockoutThreshold
            $Ui.editorThresholdUpDown.IsEffectivelyEnabled | Should -BeFalse
            Test-HMADFormShown -Field $Threshold | Should -BeFalse
            $Ui.editorEnforceLockoutCheckBox.IsChecked = $true
            $Ui.editorThresholdUpDown.IsEffectivelyEnabled | Should -BeTrue
            Test-HMADFormShown -Field $Threshold | Should -BeTrue
            # Both choices of the duration, and what is said above them.
            foreach ($Name in 'editorLockForDurationRadio', 'editorLockUntilUnlockRadio', 'editorLockoutTextBlock') { Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Ui[$Name]) | Should -Be 'Notes' }
            $Ui.editorLockUntilUnlockRadio.IsChecked = $true
            $Ui.editorLockForDurationRadio.IsChecked | Should -BeFalse
        }

        It 'Hides the tab its fields have left, and the border that held them' {
            $State = Show-TestForm -Form 'DhcpScope' -Fields '{ "field": "exclusions", "tab": "General" }, { "field": "leaseDays", "tab": "Time" }, { "field": "leaseHours", "tab": "Time" }, { "field": "leaseMinutes", "tab": "Time" }'
            Get-TestTab $State | Should -Be @('General', 'Time')
            $Zone = Show-TestForm -Form 'DnsZone' -Fields '{ "field": "aging", "tab": "Aging" }, { "field": "noRefreshInterval", "tab": "Aging" }, { "field": "refreshInterval", "tab": "Aging" }' -Make {
                param($Directory) New-OADUCDnsZoneWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Name -EQ 'corp.contoso.com')[0] -OnStorage {}
            }
            Get-TestTab $Zone | Should -Be @('General', 'Start of Authority (SOA)', 'Aging', 'Name Servers', 'Security')
            Test-TestVisible $Zone.Ui.zoneAgingBorder | Should -BeFalse
            Get-TestField $Zone 'Aging' | Should -Be @('aging', 'noRefreshInterval', 'refreshInterval')
        }

        It 'Hides the tab of a control the window hides itself: <Form>, <Field>' -ForEach @(
            @{ Form = 'DnsRecord'; Field = 'createPointer' }, @{ Form = 'DhcpScope'; Field = 'active' }
        ) {
            if ($Form -eq 'DhcpScope') { Mock Get-OADUCDhcpServerBehavior { 'Kea' } }
            $State = Show-TestForm -Form $Form -Fields "{ `"field`": `"$Field`", `"tab`": `"Options`" }"
            if ($Form -eq 'DnsRecord') {
                $Type = { param($Name) $State.Ui.recordTypeComboBox.SelectedIndex = (Get-HMADFormChoiceName -Field $State.Form.Fields.type).IndexOf($Name); Invoke-UiLoop -TimeoutMilliseconds 30 }
                & $Type 'A'
                Get-TestTab $State | Should -Be @('General', 'Options')
                Select-TestTab $State 'Options'
                & $Type 'MX'
                Get-HMADFormTabName -Tab (Get-TestStrip $State).SelectedItem | Should -Be 'General'
            }
            Get-TestTab $State | Should -Not -Contain 'Options'
            if ($Form -eq 'DnsRecord') { & $Type 'AAAA'; Get-TestTab $State | Should -Be @('General', 'Options') }
        }

        It 'Keeps the tab of a control the window hides to say something instead: <What>' -ForEach @(
            @{ What = 'moved'; Fields = '{ "field": "createGroups", "tab": "Groups" }' }
            @{ What = 'left alone on its tab'; Fields = '{ "field": "creatorRights", "tab": "Rights" }, { "field": "applyTo", "tab": "Rights" }, { "field": "denyTo", "tab": "Rights" }' }
        ) {
            $Source = Get-PSGPOManagerWindowXaml
            $Window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Source)
            $Ui = Get-OADUCAvaloniaNamedControl -Root $Window -Xaml $Source
            $Ui.approveGpoGroupsCheckBox.IsVisible = $false
            $Ui.approveGpoGroupsTextBlock.Text = 'Its groups exist: APPLY_Baseline.'
            $null = Initialize-HMADForm -Name 'ApproveGpo' -Directory (New-TestDirectory -Form 'ApproveGpo' -Fields $Fields) -Ui $Ui -Action Action
            (Get-HMADFormTab -Control $Ui.approveGpoGroupsTextBlock).IsVisible | Should -BeTrue
        }

        It 'Moves the buttons of a password with it: <Form>' -ForEach @(
            @{ Form = 'ResetPassword'; Buttons = 'resetGenerateButton', 'resetCopyButton', 'resetShowCheckBox' }, @{ Form = 'NewUser'; Buttons = 'newGenerateButton', 'newCopyButton', 'newShowCheckBox' }
        ) {
            $State = Show-TestForm -Form $Form -Fields '{ "field": "password", "tab": "Password" }'
            foreach ($Name in $Buttons) { Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $State.Ui[$Name]) | Should -Be 'Password' -Because $Name }
        }

        It 'Keeps the keyboard in the form once the command of <What> has answered' -ForEach @(
            @{ What = 'the only field of the first tab, hidden'; Form = 'NewContact'; Tabs = '{ "tab": "Work" }'; Fields = '{ "attribute": "department", "tab": "Work", "visible": { "command": "$Request.sn -eq ''Park''" } }'; Box = 'newContactFirstTextBox' }
            @{ What = 'the first field, hidden'; Form = 'NewUser'; Tabs = ''; Fields = '{ "field": "givenName", "visible": { "command": "$false" } }'; Box = 'newLastNameTextBox' }
            @{ What = 'the first field, shown'; Form = 'NewUser'; Tabs = ''; Fields = '{ "field": "givenName", "visible": { "command": "$true" } }'; Box = 'newFirstNameTextBox' }
            @{ What = 'the first field, not read only'; Form = 'NewUser'; Tabs = ''; Fields = '{ "field": "givenName", "readOnly": { "command": "$false" } }'; Box = 'newFirstNameTextBox' }
            @{ What = 'the first field, before its list is read'; Form = 'NewUser'; Tabs = ''; Fields = '{ "field": "givenName", "readOnly": { "command": "$false" }, "list": { "command": "Start-Sleep -Milliseconds 300; ''Ana'', ''Zoe''" } }'; Box = 'newLastNameTextBox' }
            @{ What = 'the first field of a window without tabs, not read only'; Form = 'DhcpExclusion'; Tabs = ''; Fields = '{ "field": "startAddress", "default": "10.0.0.10", "readOnly": { "command": "$false" } }'; Box = 'fieldFirstTextBox' }
            @{ What = 'the first field of a window without tabs, hidden'; Form = 'DhcpExclusion'; Tabs = ''; Fields = '{ "field": "startAddress", "default": "10.0.0.10", "visible": { "command": "$false" } }'; Box = 'fieldSecondTextBox' }
        ) {
            $script:HMADFormInline = $false
            $State = Show-TestForm -Form $Form -Tabs $Tabs -Fields $Fields
            Invoke-UiLoop -TimeoutMilliseconds 100
            $State.Ui[$Box].IsKeyboardFocusWithin | Should -BeTrue
        }

        It 'Does not leave the keyboard to a field a command <What>' -ForEach @(
            @{ What = 'hides'; Key = 'visible'; Test = '-ne' }, @{ What = 'makes read only'; Key = 'readOnly'; Test = '-eq' }
        ) {
            $script:HMADFormInline = $false
            $State = Show-TestForm -Form 'NewUser' -Fields "{ `"field`": `"sn`", `"$Key`": { `"command`": `"`$Request.givenName $Test 'Zoe'`" } }"
            $State.Ui.newLastNameTextBox.Focus() | Should -BeTrue
            $State.Ui.newFirstNameTextBox.Text = 'Zoe'
            Wait-TestRule -Form $State.Form
            $State.Ui.newLastNameTextBox.IsKeyboardFocusWithin | Should -BeFalse
            # Nor to another one, where the end of what is typed would go: nothing has it, or the text that is only read.
            $Focused = $State.Window.FocusManager.GetFocusedElement()
            if ($Key -eq 'readOnly') { [object]::ReferenceEquals($Focused, $State.Form.Fields.sn.Link.ViewText) | Should -BeTrue } else { $Focused | Should -BeNullOrEmpty }
        }

        It 'Gives the keyboard to the field once Try again has its answer: <What>' -ForEach @(
            @{ What = 'visible'; Rule = '"visible": { "command": "if ($env:HMADTestDown) { throw ''No server'' }; $true" }'; Box = 'newLastNameTextBox' }
            @{ What = 'hidden'; Rule = '"visible": { "command": "if ($env:HMADTestDown) { throw ''No server'' }; $false" }'; Box = 'newFirstNameTextBox' }
            @{ What = 'not read only'; Rule = '"readOnly": { "command": "if ($env:HMADTestDown) { throw ''No server'' }; $false" }'; Box = 'newLastNameTextBox' }
        ) {
            $env:HMADTestDown = '1'
            $script:HMADFormInline = $false
            try {
                $State = Show-TestForm -Form 'NewUser' -Fields "{ `"field`": `"sn`", $Rule }"
                $Retry = $State.Form.Fields.sn.Link.Retry
                $Retry.Focus() | Should -BeTrue
                Invoke-Click $Retry
                Wait-TestRule -Form $State.Form
                $Retry.IsKeyboardFocusWithin | Should -BeTrue -Because 'it failed again, and can be asked again'
                $env:HMADTestDown = ''
                Invoke-Click $Retry
                Wait-TestRule -Form $State.Form
                $State.Ui[$Box].IsKeyboardFocusWithin | Should -BeTrue
            } finally { Remove-Item -Path Env:HMADTestDown -ErrorAction Ignore }
        }

        It 'Gives tabs to a window of one question once a field goes to one' {
            $State = Show-TestForm -Form 'ResetPassword' -Fields '{ "field": "unlockAccount", "tab": "Options" }, { "field": "mustChangePassword", "tab": "Options", "label": "Change it" }'
            Get-TestTab $State | Should -Be @('General', 'Options')
            # In the order of Forms.json.
            (Get-TestField $State 'Options').Count | Should -Be 2
            $Point = { param($Control) [Avalonia.VisualExtensions]::TranslatePoint($Control, [Avalonia.Point]::new(0, 0), $State.Window).Y }
            Select-TestTab $State 'Options'
            (& $Point $State.Form.Fields.unlockAccount.Control) | Should -BeLessThan (& $Point $State.Form.Fields.mustChangePassword.Control)
            # The buttons and the error stay below the tabs.
            Get-HMADFormTab -Control $State.Ui.resetOkButton | Should -BeNullOrEmpty
            Get-HMADFormTab -Control $State.Ui.resetErrorTextBlock | Should -BeNullOrEmpty
            $State.Ui.resetPasswordTextBox.Text = 'one'; $State.Ui.resetConfirmTextBox.Text = 'two'
            Invoke-Click $State.Ui.resetOkButton
            $State.Window.IsVisible | Should -BeTrue
            # No tab without one: an order alone is none.
            $Plain = Show-TestForm -Form 'DhcpExclusion' -Tabs '{ "tab": "General", "label": "Range" }' -Fields '{ "field": "startAddress", "label": "From" }'
            $Plain.Form | Should -Not -BeNullOrEmpty
            Get-TestStrip $Plain | Should -BeNullOrEmpty
        }

        It 'Says a tab the form does not have, and leaves the form as HMAD makes it' {
            $State = Show-TestForm -Form 'NewUser' -Tabs '{ "tab": "Work" }' -Fields '{ "field": "sn", "label": "L" }'
            $State.Form | Should -BeNullOrEmpty
            $State.Ui.newErrorTextBlock.Text | Should -BeLike "*NewUser has no tab 'Work': it has General, Account.*"
            Get-TestTab $State | Should -Be @('General', 'Account')
        }

        It 'Says an attribute the forest does not have, and makes no tab for it' {
            $State = Show-TestForm -Form 'NewUser' -Tabs '{ "tab": "Work" }' -Fields '{ "attribute": "noSuchAttribute", "tab": "Work" }, { "attribute": "l", "tab": "Site" }'
            $State.Ui.newErrorTextBlock.Text | Should -BeLike '*noSuchAttribute*'
            Get-TestTab $State | Should -Be @('General', 'Account', 'Site')
        }
    }

    Describe 'The pages of the properties of an object' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        BeforeAll {
            $script:UserWindow = {
                param($Directory)
                $User = @($Directory.GetObjects($script:Paris, $false) | Where-Object { $_.ObjectClass -eq 'user' })[0]
                New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $User.DistinguishedName -Advanced) -Directory $Directory
            }
        }

        It 'Moves fields between the pages, makes a page, orders and names them, and writes what is changed' {
            $State = Show-TestForm -Form 'UserProperties' -Make $script:UserWindow -Tabs '{ "tab": "Account" }, { "tab": "Work", "label": { "en": "Work", "fr": "Travail" } }, { "tab": "Security", "label": "Permissions" }' -Fields '
                { "attribute": "telephoneNumber", "tab": "Work", "required": true }, { "attribute": "employeeID", "tab": "Work" }, { "attribute": "manager", "tab": "Work" }, { "attribute": "mail", "tab": "Telephones" },
                { "field": "passwordNeverExpires", "tab": "Work" }, { "attribute": "employeeType", "tab": "Account" }'
            $State.Ui.propertiesErrorTextBlock.Text | Should -BeNullOrEmpty
            (Get-TestTab $State)[0..3] | Should -Be @('Account', 'Work', 'Security', 'General')
            (Get-TestStrip $State).SelectedIndex | Should -Be 0
            (Get-TestStrip $State).Items[2].Header | Should -Be 'Permissions'
            Get-TestField $State 'Work' | Sort-Object | Should -Be @('employeeID', 'manager', 'passwordNeverExpires', 'telephoneNumber')
            Get-TestField $State 'Telephones' | Should -Contain 'mail'
            Get-TestField $State 'General' | Should -Not -Contain 'telephoneNumber'
            $Fields = $State.Form.Fields
            $Fields.telephoneNumber.Control.Text = '+33 1 00 00 00 00'; $Fields.employeeID.Control.Text = '7'; $Fields.mail.Control.Text = 'a@contoso.com'; $Fields.passwordNeverExpires.Control.IsChecked = $true
            Invoke-OADUCPropertiesApply -State $State | Should -BeTrue
            $Values = $State.Directory.ReadAttributes($State.DistinguishedName)
            @($Values['telephoneNumber'], $Values['employeeID'], $Values['mail']) | Should -Be @('+33 1 00 00 00 00', '7', 'a@contoso.com')
            ([long]"$($Values['userAccountControl'][0])" -band 0x10000) | Should -Be 0x10000
            # Read again where they are, nothing is left to apply, also once the file says something else.
            $State.Ui.propertiesApplyButton.IsEnabled | Should -BeFalse
            Set-TestDirectoryForm -Directory $State.Directory -Form 'UserProperties' -Fields '{ "attribute": "telephoneNumber", "tab": "Elsewhere" }, { "attribute": "mail", "label": "x" }'
            $State.Directory.SetAttributes($State.Directory.FindObject($State.DistinguishedName), @{ telephoneNumber = '5'; mail = 'b@contoso.com' }, @{}, @{})
            Update-OADUCPropertiesValue -State $State
            $Fields.telephoneNumber.Control.Text | Should -Be '5'
            $Fields.mail.Control.Text | Should -Be 'b@contoso.com'
            # What is required is asked on its page.
            Select-TestTab $State 'General'
            $Fields.telephoneNumber.Control.Text = ''
            Invoke-OADUCPropertiesApply -State $State | Should -BeFalse
            Get-HMADFormTabName -Tab (Get-TestStrip $State).SelectedItem | Should -Be 'Work'
        }

        It 'Does not show a page whose every field has left, and keeps the one that lists the direct reports' {
            $Names = @((Get-HMADFormCatalog).UserProperties.Fields | Where-Object { $_.Page -in 'Address', 'Organization' } | ForEach-Object { "{ `"field`": `"$($_.Name)`", `"tab`": `"General`" }" }) -join ', '
            $State = Show-TestForm -Form 'UserProperties' -Fields $Names -Make {
                param($Directory)
                $Users = @($Directory.GetObjects($script:Paris, $false) | Where-Object { $_.ObjectClass -eq 'user' })
                $Sheet = New-OADUCPropertySheet -Directory $Directory -DistinguishedName $Users[0].DistinguishedName
                # As the directory gives them for the manager of somebody.
                $Sheet.GetPage('Organization').Items.Add([OADUCPropertyItem]@{ Name = $Users[1].Name; Folder = 'Users'; DistinguishedName = $Users[1].DistinguishedName })
                New-OADUCPropertiesWindow -Sheet $Sheet -Directory $Directory
            }
            Get-TestTab $State | Should -Not -Contain 'Address'
            Get-TestTab $State | Should -Contain 'Organization'
            $Page = @((Get-TestStrip $State).Items | Where-Object { $_.Tag.Name -eq 'Organization' })[0].Content.Content
            $Page.Children[0].Text | Should -Be 'Direct reports'
        }

        It 'Keeps the place of a page that a field leaves and another one joins, whatever their order in the file' {
            $Make = {
                param($Directory)
                $Computer = @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @('Computer'), $false, 500))[0]
                New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $Computer.DistinguishedName) -Directory $Directory
            }
            $Fields = '{ "attribute": "location", "tab": "General" }', '{ "attribute": "description", "tab": "Location" }'
            foreach ($Each in ($Fields -join ', '), ($Fields[1, 0] -join ', ')) {
                $Names = Get-TestTab (Show-TestForm -Form 'ComputerProperties' -Fields $Each -Make $Make)
                $Names[0..4] | Should -Be @('General', 'Operating System', 'Member Of', 'Location', 'Managed By') -Because $Each
            }
        }

        It 'Moves the folder of a manager with its name' {
            $State = Show-TestForm -Form 'GroupProperties' -Fields '{ "attribute": "managedBy", "tab": "General" }' -Make {
                param($Directory)
                $Group = @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @('Group'), $false, 500))[0]
                New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $Group.DistinguishedName) -Directory $Directory
            }
            Get-TestTab $State | Should -Not -Contain 'Managed By'
            $State.Sheet.GetPage('General').Fields[-1].Label | Should -Be 'Folder'
        }
    }

    Describe 'The panels of Group Policy Management, which stay' -Skip:$AvaloniaMissing {
        It 'Moves the fields again each time a panel opens, and puts them back once Forms.json does not' {
            $Directory = Import-PSGPODirectory -Path (Join-Path $script:GpoSample 'Directory.sample.json')
            $Write = { param([string]$Json) $Directory.FormBytes = [System.Text.Encoding]::UTF8.GetBytes("{ `"version`": 1, `"forms`": { $Json } }"); Clear-HMADFormState }
            & $Write '"NewGpo": { "tabs": [ { "tab": "State" }, { "tab": "Security Filtering", "label": "Who" } ], "fields": [ { "field": "status", "tab": "State" }, { "field": "name", "label": "GPO", "tab": "State" } ] },
                "RenameGpo": { "fields": [ { "field": "name", "tab": "Name", "label": "Its new name" } ] }'
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                $Menu = { param($Control) $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.MenuItem]::ClickEvent)); Invoke-UiLoop -TimeoutMilliseconds 50 }
                $Tabs = { param($Strip) @($Strip.Items | Where-Object IsVisible | ForEach-Object { "$($_.Header)" }) }
                $Ui.domainTreeView.SelectedItem = @($Ui.domainTreeView.ItemsSource)[0].Children[0]
                $First = $Ui.newGpoGeneralTab.Content
                foreach ($Time in 1, 2, 3) {
                    & $Menu $Ui.newGpoMenuItem
                    $Ui.newGpoErrorTextBlock.Text | Should -BeNullOrEmpty
                    & $Tabs $Ui.newGpoTabs | Should -Be @('State', 'Who', 'General')
                    $Ui.newGpoTabs.SelectedIndex | Should -Be 0
                    Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Ui.newGpoNameTextBox) | Should -Be 'State'
                    $Ui.newGpoNameTextBox.IsKeyboardFocusWithin | Should -BeTrue
                    Get-HMADFormCaptionText -Label (Get-HMADFormLink -Control $Ui.newGpoNameTextBox).Field.Label | Should -Match '^GPO:'
                    $Ui.newGpoTabs.SelectedIndex = 1
                }
                # A name taken: refused on its tab.
                $Ui.newGpoNameTextBox.Text = 'Default Domain Policy'
                Invoke-Click $Ui.newGpoCreateButton
                Get-HMADFormTabName -Tab $Ui.newGpoTabs.SelectedItem | Should -Be 'State'
                Invoke-Click $Ui.newGpoCancelButton

                # A panel of one question: tabs when Forms.json gives one.
                $Ui.domainTreeView.SelectedItem = @(@($Ui.domainTreeView.ItemsSource)[0].Children | Where-Object Header -Like 'Group Policy Objects*')[0].Children[0]
                foreach ($Time in 1, 2) {
                    & $Menu $Ui.renameMenuItem
                    $Tab = Get-HMADFormTab -Control $Ui.renameTextBox
                    Get-HMADFormTabName -Tab $Tab | Should -Be 'Name'
                    Test-TestVisible $Ui.renameTextBox | Should -BeTrue
                    $Ui.renameTextBox.IsKeyboardFocusWithin | Should -BeTrue
                    & $Tabs $Tab.Parent | Should -Be 'Name' -Because 'nothing is left on General'
                }

                # A tab that has nothing left but what the window shows by what is chosen: hidden with it.
                & $Write '"NewGpo": { "fields": [ { "field": "createGroups", "tab": "General" } ] }'
                foreach ($Time in 1, 2) {
                    & $Menu $Ui.newGpoMenuItem
                    & $Tabs $Ui.newGpoTabs | Should -Be 'General'
                    $Ui.newGpoGroupsCheckBox.IsChecked = $true
                    & $Tabs $Ui.newGpoTabs | Should -Be @('General', 'Security Filtering')
                    Test-TestVisible $Ui.newGpoGroupsContainerComboBox | Should -BeTrue
                    $Ui.newGpoTabs.SelectedIndex = 1
                    $Ui.newGpoGroupsCheckBox.IsChecked = $false
                    & $Tabs $Ui.newGpoTabs | Should -Be 'General'
                    $Ui.newGpoTabs.SelectedIndex | Should -Be 0
                }

                # Another file: as HMAD makes them.
                & $Write '"NewGpo": { "fields": [ { "field": "name", "label": "N" } ] }'
                & $Menu $Ui.newGpoMenuItem
                & $Tabs $Ui.newGpoTabs | Should -Be @('General', 'Security Filtering')
                [object]::ReferenceEquals($Ui.newGpoGeneralTab.Content, $First) | Should -BeTrue
                Get-HMADFormTabName -Tab (Get-HMADFormTab -Control $Ui.newGpoStatusComboBox) | Should -Be 'General'
                $Ui.newGpoNameTextBox.IsKeyboardFocusWithin | Should -BeTrue
                & $Menu $Ui.renameMenuItem
                Get-HMADFormTab -Control $Ui.renameTextBox | Should -BeNullOrEmpty
                Invoke-Click $Ui.renameCancelButton
            }
        }
    }
}
