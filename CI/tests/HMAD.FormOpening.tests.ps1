#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# What Forms.json gives a form before its window is shown: a default, a list. Each window opens with it, and is then
# as if the value had been chosen in it: what depends on a field follows it. What the user chose to open the window
# (a lease, a Starter GPO, the type of a record) stays. Real windows on the sample directories. Skipped when the
# Avalonia runtime is not installed.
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
        $script:GpoSample = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples'

        # The window of each form, as its console makes it. Its controls, its form and its window.
        $script:Maker = @{
            NewUser = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind User -Container $script:Paris }
            NewGroup = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Group -Container $script:Paris }
            NewComputer = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Computer -Container $script:Paris }
            NewContact = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Contact -Container $script:Paris }
            NewOrganizationalUnit = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind OrganizationalUnit -Container $script:Paris }
            ResetPassword = { param($Directory) New-OADUCResetPasswordWindow -Directory $Directory -Account @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @('User'), $false, 500) | Where-Object { $_ -is [OADUCUser] })[0] }
            NewDirectoryEntry = { param($Directory) New-OADUCDirectoryEntryWindow -Directory $Directory -Parent $script:Paris -OnCreated {} }
            DelegationRole = { param($Directory) New-OADUCDelegationRoleWindow -Directory $Directory }
            PasswordSettings = { param($Directory) New-OADUCPasswordPolicyEditorWindow -Store (New-OADUCMemoryPasswordPolicyStore -Directory $Directory) }
            DnsRecord = { param($Directory) New-OADUCDnsRecordWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Kind -EQ 'Forward')[0] }
            DnsZone = { param($Directory) New-OADUCDnsZoneWindow -Directory $Directory }
            DhcpScope = { param($Directory) New-OADUCDhcpScopeWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
            DhcpReservation = { param($Directory) New-OADUCDhcpReservationWindow -Scope @(@(Get-OADUCDhcpServer -Directory $Directory)[0].GetScopes())[0] }
            DhcpExclusion = { param($Directory) New-OADUCDhcpFieldWindow -Title 'T' -Message 'M' -Field @{ Label = 'First:'; Value = '' }, @{ Label = 'Second:'; Value = '' } -OnAccept {} -FormName 'DhcpExclusion' -Directory $Directory }
            DhcpOption = { param($Directory) New-OADUCDhcpOptionWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
            DhcpPolicy = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; New-OADUCDhcpPolicyWindow -DhcpServer $Server -Scope @($Server.GetScopes())[0] }
            DhcpClass = { param($Directory) New-OADUCDhcpClassWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
            DhcpDefinition = { param($Directory) New-OADUCDhcpDefinitionWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
            Site = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Site }
            Subnet = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Subnet }
            SiteLink = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteLink -Context 'IP' }
            GpoPasswordSettings = {
                param($Directory)
                $Store = Import-PSGPOPasswordPolicyStore -Path (Join-Path $script:GpoSample 'PasswordPolicy.sample.json')
                # As the one of a domain, read by LDAP.
                $Store | Add-Member -NotePropertyName Directory -NotePropertyValue $Directory
                $Made = New-PSGPOPasswordPolicyEditorWindow -Store $Store
                $Made.Window.Tag = @{ Ui = $Made.Controls; Form = $Made.State.Form }
                $Made.Window
            }
        }

        # A window made as its console does, shown; what it throws stops the test.
        function New-TestWindow {
            param($Directory, [string]$Form, [object[]]$Field)
            $Fields = @($Field | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 5 }) -join ', '
            $Directory.WriteFormFile([System.Text.Encoding]::UTF8.GetBytes("{ `"version`": 1, `"forms`": { `"$Form`": { `"fields`": [ $Fields ] } } }"))
            Clear-HMADFormState
            $Window = & $script:Maker[$Form] $Directory
            $script:Shown.Add($Window)
            $Window.Show()
            Invoke-UiLoop -TimeoutMilliseconds 1
            $Window
        }

        # What the window shows of each of its controls. The passwords made at random are left out.
        function Get-TestLook {
            param($Window)
            $Look = [ordered]@{}
            $Ui = if ($Window.Tag.Controls) { $Window.Tag.Controls } else { $Window.Tag.Ui }
            foreach ($Name in $Ui.Keys) {
                $Control = $Ui[$Name]
                if ($Control -isnot [Avalonia.Controls.Control] -or $Control -is [Avalonia.Controls.Window] -or $Name -like '*Password*TextBox' -or $Name -like '*Confirm*TextBox') { continue }
                $Value = if ($Control -is [Avalonia.Controls.NumericUpDown]) { $Control.Value }
                elseif ($Control -is [Avalonia.Controls.Primitives.ToggleButton]) { $Control.IsChecked }
                elseif ($Control -is [Avalonia.Controls.ComboBox]) { "$($Control.SelectedIndex) $($Control.SelectedItem)" }
                elseif ($Control -is [Avalonia.Controls.TextBox] -or $Control -is [Avalonia.Controls.TextBlock]) { $Control.Text }
                $Look[$Name] = "$($Control.IsVisible) $($Control.IsEnabled) [$Value]"
            }
            $Look
        }

        # Other values than the one the field has: those a default can give.
        function Get-TestValue {
            param($Field)
            $Now = Get-HMADFormValue -Field $Field
            switch ($Field.Kind) {
                'Check' { -not $Now }
                'Radio' { $Field.Spec.Values | Where-Object { $_ -ne $Now } }
                'Choice' { $Names = Get-HMADFormChoiceName -Field $Field; $Names | Where-Object { $_ -ne $Now } | Select-Object -First 8 }
                'Number' { if ("$Now" -eq '3') { 4 } else { 3 } }
                'Text' { '10.9.8.7' }
            }
        }
    }

    AfterAll {
        $script:HMADFormInline = $false
        Remove-HMADFormWorker
        Clear-HMADFormState
    }

    Describe 'A window with a default of Forms.json' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        BeforeDiscovery {
            $Opened = 'NewUser', 'NewGroup', 'NewComputer', 'NewContact', 'NewOrganizationalUnit', 'ResetPassword', 'NewDirectoryEntry', 'DelegationRole', 'PasswordSettings', 'GpoPasswordSettings',
            'DnsRecord', 'DnsZone', 'DhcpScope', 'DhcpReservation', 'DhcpExclusion', 'DhcpOption', 'DhcpPolicy', 'DhcpClass', 'DhcpDefinition', 'Site', 'Subnet', 'SiteLink'
        }

        It 'Opens <_> with each default, as if it was chosen there' -ForEach $Opened {
            $Form = $_
            # Nothing is created: one directory for all.
            $Directory = New-TestDirectory
            $First = New-TestWindow -Directory $Directory -Form $Form -Field @{ field = (Get-HMADFormCatalog)[$Form].Fields[0].Name; label = 'L' }
            # The texts and the numbers together; the boxes and the choices, which show and hide the others, one at a time.
            $Typed = [ordered]@{}
            $Cases = @(foreach ($Field in $First.Tag.Form.Fields.Values) {
                    if ($Field.Kind -in 'Text', 'Number') { $Typed[$Field.Name] = Get-TestValue -Field $Field; continue }
                    foreach ($Value in @(Get-TestValue -Field $Field)) { @{ Kind = $Field.Kind; Values = [ordered]@{ $Field.Name = $Value } } }
                })
            if ($Typed.Count) { $Cases += @{ Kind = 'Text'; Values = $Typed } }
            $Cases.Count | Should -BeGreaterThan 0
            Close-TestWindow
            foreach ($Case in $Cases) {
                $What = "$Form with $(@($Case.Values.Keys | ForEach-Object { "$_ = $($Case.Values[$_])" }) -join ', ')"
                $Chosen = New-TestWindow -Directory $Directory -Form $Form -Field @($Case.Values.Keys | ForEach-Object { @{ field = $_; label = 'L' } })
                foreach ($Name in $Case.Values.Keys) { Set-HMADFormValue -Field $Chosen.Tag.Form.Fields[$Name] -Value $Case.Values[$Name] | Should -BeTrue -Because $What }
                $Expected = Get-TestLook -Window $Chosen
                # With a list too, for a choice.
                foreach ($List in @($false; if ($Case.Kind -eq 'Choice') { $true })) {
                    $Fields = @(foreach ($Name in $Case.Values.Keys) { $Field = @{ field = $Name; label = 'L'; default = $Case.Values[$Name] }; if ($List) { $Field.list = @($Case.Values[$Name]) }; $Field })
                    $Window = try { New-TestWindow -Directory $Directory -Form $Form -Field $Fields } catch { throw "$What does not open: $($_.Exception.Message)" }
                    $Look = Get-TestLook -Window $Window
                    foreach ($Name in $Case.Values.Keys) { Get-HMADFormValue -Field $Window.Tag.Form.Fields[$Name] | Should -Be $Case.Values[$Name] -Because $What }
                    @(foreach ($Name in $Expected.Keys) { if ($Look[$Name] -cne $Expected[$Name]) { "$Name is $($Look[$Name]), not $($Expected[$Name])" } }) -join '; ' | Should -BeNullOrEmpty -Because $What
                }
                Close-TestWindow
            }
        }
    }

    Describe 'What the user chose to open a window' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Keeps the type of New Host and New Alias, which the window does not ask' {
            $Directory = New-TestDirectory -Form 'DnsRecord' -Fields '{ "field": "type", "default": "TXT", "list": [ "TXT", "MX" ] }, { "field": "timeToLive", "default": 300 }'
            $Zone = @($Directory.GetDnsZones() | Where-Object Kind -EQ 'Forward')[0]
            foreach ($Type in 'A', 'CNAME') {
                $Window = New-OADUCDnsRecordWindow -Directory $Directory -Zone $Zone -Type $Type
                $script:Shown.Add($Window)
                $Window.Tag.Type | Should -Be $Type
                $Window.Tag.Ui.recordTypeComboBox.SelectedIndex | Should -Be $script:OADUCDnsWritableType.IndexOf($Type)
                $Window.Tag.Ui.recordTtlUpDown.Value | Should -Be 300
            }
            # Other New Records asks it: the default is chosen, in the list of the domain.
            $Window = New-OADUCDnsRecordWindow -Directory $Directory -Zone $Zone
            $script:Shown.Add($Window)
            $Window.Tag.Type | Should -Be 'TXT'
        }

        It 'Keeps a reverse lookup zone' {
            $Directory = New-TestDirectory -Form 'DnsZone' -Fields '{ "field": "direction", "default": "Forward" }'
            $Window = New-OADUCDnsZoneWindow -Directory $Directory -Reverse
            $script:Shown.Add($Window)
            $Window.Tag.Ui.zoneReverseRadio.IsChecked | Should -BeTrue
            $Window.Tag.Ui.zoneForwardRadio.IsChecked | Should -BeFalse
        }

        It 'Keeps the name and the addresses of a lease, and gives the name it does not have' {
            $Directory = New-TestDirectory -Form 'DhcpReservation' -Fields '
                { "field": "name", "default": { "command": "''PC-'' + $Request.macAddress" } }, { "field": "address", "default": "10.9.8.7", "list": [ "10.9.8.7", "10.9.8.8" ] },
                { "field": "macAddress", "default": "00-00-00-00-00-00" }, { "field": "description", "default": "Made from a lease" }'
            $Scope = @(@(Get-OADUCDhcpServer -Directory $Directory)[0].GetScopes())[0]
            $Lease = [OADUCDhcpLease]@{ IPAddress = '192.168.250.42'; HostName = 'pc42.corp.contoso.com'; ClientId = '00-15-5d-01-02-03' }
            $Window = New-OADUCDhcpReservationWindow -Scope $Scope -Lease $Lease
            $script:Shown.Add($Window)
            $Ui = $Window.Tag.Ui
            $Ui.reservationNameTextBox.Text | Should -Be 'pc42'
            $Ui.reservationAddressTextBox.Text | Should -Be '192.168.250.42'
            Get-TestList $Window.Tag.Form.Fields.address | Should -Contain '192.168.250.42' -Because 'it is shown with the values of the list'
            $Window.Tag.Form.Fields.address.Link.Box.SelectedItem | Should -Be '192.168.250.42'
            $Ui.reservationClientTextBox.Text | Should -Be '00-15-5d-01-02-03'
            $Ui.reservationDescriptionTextBox.Text | Should -Be 'Made from a lease'
            $Lease.HostName = ''
            $Window = New-OADUCDhcpReservationWindow -Scope $Scope -Lease $Lease
            $script:Shown.Add($Window)
            $Window.Tag.Ui.reservationNameTextBox.Text | Should -Be 'PC-00-15-5d-01-02-03'
            # Without a lease, the defaults.
            $Window = New-OADUCDhcpReservationWindow -Scope $Scope
            $script:Shown.Add($Window)
            $Window.Tag.Ui.reservationAddressTextBox.Text | Should -Be '10.9.8.7'
            $Window.Tag.Ui.reservationClientTextBox.Text | Should -Be '00-00-00-00-00-00'
        }
    }

    # The forms of the window of Group Policy Management: a panel of one window, which stays.
    Describe 'The forms of Group Policy Management with Forms.json' -Skip:$AvaloniaMissing {
        BeforeAll {
            function Get-DomainNode {
                param($Ui, [string[]]$Path)
                $Node = @($Ui.domainTreeView.ItemsSource)[0]
                foreach ($Header in $Path) {
                    $Node = $Node.Children | Where-Object Header -Like $Header | Select-Object -First 1
                    if (-not $Node) { throw "No node '$Header' in the domain tree: $($Ui.domainTreeView.ItemsSource.Children.Header -join ', ')." }
                }
                $Node
            }
            function Invoke-MenuClick { param($Control) $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.MenuItem]::ClickEvent)) }
            function Set-TestForm {
                param($Directory, [string]$Json)
                $Directory.FormBytes = [System.Text.Encoding]::UTF8.GetBytes("{ `"version`": 1, `"forms`": { $Json } }")
                Clear-HMADFormState
            }
            function New-TestWorkflow {
                param([switch]$Approver)
                [pscustomobject]@{
                    Enabled = $true; Problem = $null; IsApprover = [bool]$Approver; IsCreator = -not $Approver
                    Approvers = @('Domain Admins'); ApproverSids = @('S-1-5-21-1-2-3-512'); Creators = @('GPO-Tier1-Admins'); CreatorSids = @('S-1-5-21-1-2-3-1123')
                    AccountCreatorSids = @(); ApprovedOwner = 'Domain Admins'; ApprovedOwnerSid = 'S-1-5-21-1-2-3-512'; CreatorRights = 'EditSettings'
                }
            }
        }
        BeforeEach {
            $script:SettingsBefore = $env:PSGPOTOOLS_SETTINGS_PATH
            $env:PSGPOTOOLS_SETTINGS_PATH = Join-Path $TestDrive "settings-$([guid]::NewGuid()).json"
            $script:Backups = Join-Path $TestDrive "backups-$([guid]::NewGuid())"
            Set-PSGPOUserSetting -Values @{ BackupPath = $script:Backups }
            $Directory = Import-PSGPODirectory -Path (Join-Path $script:GpoSample 'Directory.sample.json')
        }
        AfterEach { $env:PSGPOTOOLS_SETTINGS_PATH = $script:SettingsBefore }

        It 'Gives a new GPO its defaults, keeps the Starter GPO it is made from, and makes no group for a creator' {
            Set-TestForm $Directory '"NewGpo": { "fields": [ { "field": "name", "label": "GPO", "default": "C - Forms" }, { "field": "status", "default": "UserOnly" }, { "field": "template", "default": "Empty GPO" }, { "field": "createGroups", "default": true } ] },
                "CopyGpo": { "fields": [ { "field": "permissions", "default": "Preserve" } ] }'
            $null = New-PSGPOStarterGpo -Directory $Directory -Name 'Baseline' -Confirm:$false
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Starter GPOs*'
                Invoke-UiLoop -Until { -not $Ui.operationBanner.IsVisible }
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Sites', 'Lyon', 'Users'
                Invoke-MenuClick $Ui.createLinkedGpoMenuItem
                $Ui.newGpoErrorTextBlock.Text | Should -BeNullOrEmpty
                $Ui.newGpoNameTextBox.Text | Should -Be 'C - Forms'
                $Ui.newGpoStatusComboBox.SelectedItem.Tag | Should -Not -Be '0'
                $Ui.newGpoGroupsCheckBox.IsChecked | Should -BeTrue
                $Ui.newGpoGroupsPanel.IsVisible | Should -BeTrue -Because 'the box that opens it is checked'
                $Ui.newGpoGroupsTextBlock.Text | Should -BeLike '*C - Forms*' -Because 'the groups have the name of the default'

                # From a Starter GPO: that one, whatever the default.
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Starter GPOs*', 'Baseline*'
                Invoke-MenuClick $Ui.newGpoFromStarterMenuItem
                $Ui.newGpoTemplateComboBox.SelectedItem | Should -Be 'Starter GPO: Baseline'

                # A creator: no group is made, which the approval does; nor are the permissions of another GPO kept.
                $Ui.Directory.Account = 'CORP\tech1'
                $Ui.Directory.Workflow = New-TestWorkflow
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Sites', 'Lyon', 'Users'
                Invoke-MenuClick $Ui.createLinkedGpoMenuItem
                $Ui.newGpoGroupsCheckBox.IsVisible | Should -BeFalse
                $Ui.newGpoGroupsPanel.IsVisible | Should -BeFalse
                Invoke-Click $Ui.newGpoCreateButton
                $Ui.Directory.FindGpo('C - Forms').ApprovalState | Should -Be 'Pending'
                $Ui.directoryResultTextBlock.Text | Should -Not -BeLike '*groups*'
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Group Policy Objects', 'U - Lyon - Printers'
                Invoke-MenuClick $Ui.gpoCopyMenuItem
                $Ui.gpoCopyPermissionComboBox.SelectedIndex | Should -Be 0
            }
        }

        It 'Approves a GPO for its own groups, not for the default of the form' {
            Set-TestForm $Directory '"ApproveGpo": { "fields": [ { "field": "applyTo", "default": "Domain Computers" }, { "field": "denyTo", "default": "Domain Guests" }, { "field": "creatorRights", "default": "ReadOnly" } ] }'
            $Gpo = $Directory.FindGpo('C - Servers - Security Baseline')
            $Gpo.ApprovalState = 'Pending'
            $Directory.Workflow = New-TestWorkflow -Approver
            $Directory.Account = 'CORP\admin'
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Group Policy Objects', 'C - Servers - Security Baseline*'
                Mock Find-PSGPOFilteringGroup { [pscustomobject]@{ Apply = $null; Deny = $null; Problem = $null } }
                Invoke-MenuClick $Ui.approveGpoMenuItem
                $Ui.approveGpoApplyToTextBox.Text | Should -Be 'Domain Computers'
                $Ui.approveGpoDenyToTextBox.Text | Should -Be 'Domain Guests'
                $Ui.approveGpoRightsComboBox.SelectedItem.Tag | Should -Be 'ReadOnly'
                Mock Find-PSGPOFilteringGroup { [pscustomobject]@{ Apply = [pscustomobject]@{ Name = 'APPLY_Baseline' }; Deny = $null; Problem = $null } }
                Invoke-MenuClick $Ui.approveGpoMenuItem
                $Ui.approveGpoApplyToTextBox.Text | Should -Be 'APPLY_Baseline'
                # A group of its name somebody else made: nothing is proposed.
                Mock Find-PSGPOFilteringGroup { [pscustomobject]@{ Apply = $null; Deny = $null; Problem = 'Not made by HMAD.' } }
                Invoke-MenuClick $Ui.approveGpoMenuItem
                $Ui.approveGpoApplyToTextBox.Text | Should -BeNullOrEmpty
                $Ui.approveGpoDenyToTextBox.Text | Should -BeNullOrEmpty
                $Ui.approveGpoErrorTextBlock.Text | Should -Be 'Not made by HMAD.'
            }
        }

        It 'Reads the backups of the folder the form gives, a default or a command' {
            $Fixture = (Resolve-Path (Join-Path $PSScriptRoot 'Fixtures' 'GpmcBackup')).Path
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                foreach ($Default in ($Fixture | ConvertTo-Json), (@{ command = "'$Fixture'" } | ConvertTo-Json -Compress)) {
                    Set-TestForm $Ui.Directory "`"ImportGpo`": { `"fields`": [ { `"field`": `"folder`", `"default`": $Default } ] }"
                    $Ui.importGpoPathTextBox.Text = ''
                    $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Group Policy Objects'
                    $Ui.domainTreeView.SelectedItem = Get-DomainNode $Ui 'Group Policy Objects', 'U - Lyon - Printers'
                    Invoke-MenuClick $Ui.importGpoMenuItem
                    $Ui.importGpoPathTextBox.Text | Should -Be $Fixture
                    $Ui.importGpoErrorTextBlock.Text | Should -BeNullOrEmpty
                    @($Ui.importGpoSourceComboBox.ItemsSource).Count | Should -Be 4 -Because 'they are the backups of this folder'
                    $Ui.importGpoConfirmButton.IsEnabled | Should -BeTrue
                }
            }
        }
    }
}
