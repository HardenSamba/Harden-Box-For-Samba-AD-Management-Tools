#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# What a form changed by Forms.json writes (HMADFormWindow.ps1, HMADFormRule.ps1): the value the window shows, never
# one calculated before the last key, one the list does not have, or one that is not seen. Real windows on the sample
# directory. Skipped when the Avalonia runtime is not installed.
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
    }

    AfterAll {
        $script:HMADFormInline = $false
        Remove-HMADFormWorker
        Clear-HMADFormState
    }

    Describe 'The value a command calculates' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Is not the one of before when the list does not have it: the field is emptied, and OK refused when it is read only' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '
                { "attribute": "department", "label": "Team", "readOnly": true, "list": [ "Sales", "Workshop" ], "default": { "command": "if ($Request.sn -eq ''Paris'') { ''Sales'' } elseif ($Request.sn) { ''Logistics'' }" } },
                { "attribute": "company", "list": { "command": "if ($Request.sn -eq ''Broken'') { throw ''No list today'' }; ''Contoso'', ''Fabrikam''" }, "readOnly": true, "default": { "command": "''Contoso''" } }'
            $State = Show-TestNewObject -Directory $Directory
            $Team = $State.Form.Fields.department
            $State.Ui.newLastNameTextBox.Text = 'Paris'
            $Team.Link.ViewText.Text | Should -Be 'Sales'
            Get-HMADFormProblem -Form $State.Form | Should -BeNullOrEmpty
            $State.Ui.newLastNameTextBox.Text = 'Lyon'
            $Team.Link.ViewText.Text | Should -BeNullOrEmpty
            $Team.Link.MessageText.Text | Should -Be 'The value cannot be calculated: Team does not have the value Logistics.'
            (Get-HMADFormAttribute -Form $State.Form).Contains('department') | Should -BeFalse
            Get-HMADFormProblem -Form $State.Form | Should -Be 'The value of Team cannot be calculated: Team does not have the value Logistics.'
            # The list that cannot be read has no value either.
            $State.Ui.newLastNameTextBox.Text = 'Broken'
            (Get-HMADFormAttribute -Form $State.Form).Contains('company') | Should -BeFalse
            $State.Ui.newLastNameTextBox.Text = 'Paris'
            $Team.Link.ViewText.Text | Should -Be 'Sales'
            $Team.Link.Message.IsVisible | Should -BeFalse
            $State.Form.Fields.company.Link.ViewText.Text | Should -Be 'Contoso'
            Get-HMADFormProblem -Form $State.Form | Should -BeNullOrEmpty
        }

        It 'Is refused for the buttons the list leaves out' {
            $Directory = New-TestDirectory -Form 'NewGroup' -Fields '{ "field": "groupScope", "list": [ "DomainLocal", "Universal" ], "default": { "command": "''Global''" } }'
            $State = Show-TestNewObject -Directory $Directory -Kind 'Group'
            $State.Ui.newScopeGlobalRadio.IsChecked | Should -BeFalse
            $State.Ui.newScopeDomainLocalRadio.IsChecked | Should -BeTrue
            $State.Form.Fields.groupScope.Link.MessageText.Text | Should -BeLike '*does not have the value Global.'
        }

        It 'Is the one of a field that becomes read only, or hidden, not what was typed before' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '
                { "attribute": "l", "list": [ "Free", "Locked", "Hidden" ] },
                { "attribute": "mail", "default": { "command": "\"$($Request.sn)@contoso.com\"" }, "readOnly": { "command": "$Request.l -eq ''Locked''" } },
                { "field": "cn", "visible": { "command": "$Request.l -ne ''Hidden''" } },
                { "field": "sAMAccountName", "readOnly": { "command": "$Request.l -eq ''Locked''" } }'
            $State = Show-TestNewObject -Directory $Directory
            $Fields = $State.Form.Fields
            $State.Ui.newFirstNameTextBox.Text = 'Ann'
            $State.Ui.newLastNameTextBox.Text = 'Doe'
            $State.Ui.newLogonTextBox.Text = 'adoe'
            $Fields.mail.Control.Text = 'typed@contoso.com'
            $Fields.l.Link.Box.SelectedIndex = 2
            $Fields.mail.Link.ViewText.Text | Should -Be 'Doe@contoso.com'
            # Typed with the keyboard.
            foreach ($Name in 'newFullNameTextBox', 'newSamTextBox') { $null = $State.Ui[$Name].Focus(); $State.Ui[$Name].Text = 'Typed' }
            $Fields.cn.Typed | Should -BeTrue
            $null = $State.Ui.newLastNameTextBox.Focus()
            $State.Ui.newLastNameTextBox.Text = 'Lee'
            $State.Ui.newFullNameTextBox.Text | Should -Be 'Typed'
            $Fields.l.Link.Box.SelectedIndex = 3
            $State.Ui.newFullNameTextBox.Text | Should -Be 'Ann Lee' -Because 'the window fills it again'
            $Fields.l.Link.Box.SelectedIndex = 2
            $State.Ui.newSamTextBox.Text | Should -Be 'adoe'
        }

        It 'Does not replace a value chosen in the list of a field the window fills' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '{ "field": "sAMAccountName", "list": { "command": "\"$($Request.sn)\", \"$($Request.sn)2\"" }, "default": { "command": "\"$($Request.sn)\"; $null = $Request.givenName" } }'
            $State = Show-TestNewObject -Directory $Directory
            $State.Ui.newLastNameTextBox.Text = 'doe'
            $State.Ui.newSamTextBox.Text | Should -Be 'doe'
            $Box = $State.Form.Fields.sAMAccountName.Link.Box
            $Box.SelectedIndex = @($Box.ItemsSource).IndexOf('doe2')
            $State.Ui.newFirstNameTextBox.Text = 'Ann'
            $State.Ui.newSamTextBox.Text | Should -Be 'doe2'
            # The list does not have it any more: the command gives one again.
            $State.Ui.newLastNameTextBox.Text = 'lee'
            $State.Ui.newSamTextBox.Text | Should -Be 'lee'
            $State.Ui.newLastNameTextBox.Text = 'kim'
            $State.Ui.newSamTextBox.Text | Should -Be 'kim'
        }

        It 'Waits for the last key: what a command gives for the text of before is not written' {
            $script:HMADFormInline = $false
            try {
                $Directory = New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "info", "readOnly": true, "default": { "command": "$Name = $Request.sn; Start-Sleep -Milliseconds 300; \"for $Name\"" } }'
                $State = Show-TestNewObject -Directory $Directory
                $Rule = $State.Form.Fields.info.Rules.default
                Invoke-UiLoop -Until { -not $Rule.Reading } -TimeoutMilliseconds 60000
                $State.Ui.newLastNameTextBox.Text = 'Dup'
                # It runs for Dup when the last letters come.
                Invoke-UiLoop -Until { $script:HMADFormRun } -TimeoutMilliseconds 10000
                $script:HMADFormRun | Should -Not -BeNullOrEmpty
                $State.Ui.newLastNameTextBox.Text = 'Dupont'
                Invoke-UiLoop -Until { -not $script:HMADFormRun } -TimeoutMilliseconds 10000
                Get-HMADFormProblem -Form $State.Form | Should -BeLike '*is being calculated: wait for it.'
                $State.Form.Fields.info.Control.Text | Should -Not -Be 'for Dup'
                Invoke-UiLoop -Until { -not $Rule.Reading } -TimeoutMilliseconds 10000
                Get-HMADFormProblem -Form $State.Form | Should -BeNullOrEmpty
                $State.Form.Fields.info.Control.Text | Should -Be 'for Dupont'
            } finally { $script:HMADFormInline = $true; Remove-HMADFormWorker }
        }

        It 'Is an error when a command of HMAD or a program fails: not known, never nothing' {
            $script:HMADFormInline = $false
            try {
                $Directory = New-TestDirectory -Form 'NewUser' -Fields '
                    { "attribute": "l", "visible": { "command": "Get-HMADForm -Name NothingOfTheKind" } },
                    { "attribute": "info", "readOnly": { "command": "& ([Environment]::ProcessPath) -Version > $null; & ([Environment]::ProcessPath) -NoProfile -Command ''exit 3''" } }'
                $Fields = (Show-TestNewObject -Directory $Directory).Form.Fields
                Invoke-UiLoop -Until { -not $Fields.l.Rules.visible.Reading -and -not $Fields.info.Rules.readOnly.Reading } -TimeoutMilliseconds 60000
                $Fields.l.Rules.visible.Problem | Should -BeLike '*NothingOfTheKind*'
                $Fields.l.Visible | Should -BeTrue
                Test-HMADFormLocked -Field $Fields.l | Should -BeTrue
                $Fields.info.Rules.readOnly.Problem | Should -BeLike '*3*'
                Test-HMADFormLocked -Field $Fields.info | Should -BeTrue
                # A command of HMAD that looks at the code of a program itself is not stopped by it.
                $Worker = $script:HMADFormWorker.Runspace.SessionStateProxy
                $Worker.GetVariable('ErrorActionPreference') | Should -Be 'Stop'
                $Worker.GetVariable('PSNativeCommandUseErrorActionPreference') | Should -Not -BeTrue
            } finally { $script:HMADFormInline = $true; Remove-HMADFormWorker }
        }

        It 'Is calculated again when another object of the same name is chosen' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "manager" }, { "attribute": "info", "readOnly": true, "default": { "command": "$Request.manager" } }'
            $Fields = (Show-TestNewObject -Directory $Directory).Form.Fields
            foreach ($Unit in 'Paris', 'Lyon') {
                Set-HMADFormReference -Edit $Fields.manager.Edit -Value "CN=Jean Martin,OU=$Unit,DC=corp,DC=contoso,DC=com" -Text 'Jean Martin'
                $Fields.info.Control.Text | Should -BeLike "*OU=$Unit,*"
            }
        }
    }

    Describe 'What nobody can change, or has to choose' -Skip:$AvaloniaMissing {
        AfterEach { Close-TestWindow }

        It 'Refuses OK when the list of a choice of the window leaves it without a value' {
            $Type = @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Element -eq 'Drive' })[0]
            $Directory = New-TestDirectory -Form 'PreferenceDrive' -Fields '{ "field": "action", "list": { "command": "throw ''No server''" } }'
            $Made = New-PSGPOPreferenceForm -Type $Type -Scope User -Item $null -Directory $null
            $Form = Initialize-HMADForm -Name 'PreferenceDrive' -Directory $Directory -Ui ([hashtable]$Made.Controls)
            & $Made.GetValues | ForEach-Object { $_['action'] } | Should -Be 'U' -Because 'no choice would be read as the last one, Delete'
            Get-HMADFormProblem -Form $Form | Should -BeLike '*No server'
            Reset-HMADForm -Form $Form
        }

        It 'Keeps the choice of the window when a field without a list is hidden, and refuses it again once shown' {
            $Type = @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Element -eq 'Drive' })[0]
            $Directory = New-TestDirectory -Form 'PreferenceDrive' -Fields '{ "field": "action", "list": { "command": "if ($false) { 1 }" }, "visible": { "command": "$Request.label -ne ''Hide''" } }'
            $Made = New-PSGPOPreferenceForm -Type $Type -Scope User -Item $null -Directory $null
            $Form = Initialize-HMADForm -Name 'PreferenceDrive' -Directory $Directory -Ui ([hashtable]$Made.Controls)
            Get-HMADFormProblem -Form $Form | Should -BeLike '*is required.'
            $Made.Controls['label'].Text = 'Hide'
            Get-HMADFormValue -Field $Form.Fields.action | Should -Be 'Update'
            Get-HMADFormProblem -Form $Form | Should -BeNullOrEmpty
            $Made.Controls['label'].Text = 'Show'
            $Form.Fields.action.Link.Box.SelectedIndex | Should -Be -1
            Get-HMADFormProblem -Form $Form | Should -BeLike '*is required.'
            Reset-HMADForm -Form $Form
        }

        It 'Keeps the choice of the window when a command gives no value, and follows it once it gives one' {
            $Type = @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Element -eq 'Drive' })[0]
            $Made = New-PSGPOPreferenceForm -Type $Type -Scope User -Item $null -Directory $null
            $Directory = New-TestDirectory -Form 'PreferenceDrive' -Fields '
                { "field": "action", "default": { "command": "if ($Request.label) { $Request.label }" } },
                { "field": "letter", "list": { "command": "if ($Request.label -ne ''None'') { ''X'', ''Y'' }" } }'
            $Form = Initialize-HMADForm -Name 'PreferenceDrive' -Directory $Directory -Ui ([hashtable]$Made.Controls)
            $Action = { (& $Made.GetValues)['action'] }
            & $Action | Should -Be 'U'
            $Form.Fields.letter.Link.Box.SelectedIndex | Should -Be 0
            $Made.Controls['label'].Text = 'Create'
            & $Action | Should -Be 'C'
            $Made.Controls['label'].Text = ''
            & $Action | Should -Be 'U'
            $Made.Controls['label'].Text = 'Replace'
            & $Action | Should -Be 'R'
            # Its list gives nothing, then something again; None is no action, and Replace is not kept for it.
            $Made.Controls['label'].Text = 'None'
            & $Action | Should -Be 'U'
            Get-HMADFormProblem -Form $Form | Should -BeLike '*is required.'
            $Made.Controls['label'].Text = 'Create'
            Get-HMADFormValue -Field $Form.Fields.letter | Should -Be 'X'
            & $Action | Should -Be 'C'
            Get-HMADFormProblem -Form $Form | Should -BeNullOrEmpty
            Reset-HMADForm -Form $Form
        }

        It 'Names the choices of a window the same way in every language' {
            $Type = @(Get-PSGPOPreferenceCatalog | ForEach-Object { $_.Items } | Where-Object { $_.Element -eq 'Registry' })[0]
            $Made = New-PSGPOPreferenceForm -Type $Type -Scope User -Item $null -Directory $null
            # As in French.
            $Combo = $Made.Controls['type']
            $Combo.ItemsSource = [string[]]@('(aucun)'; @($Type.Properties | Where-Object Name -EQ 'type')[0].Choices | Select-Object -Skip 1)
            $Combo.SelectedIndex = 1
            $Form = Initialize-HMADForm -Name 'PreferenceRegistry' -Directory (New-TestDirectory -Form 'PreferenceRegistry' -Fields '{ "field": "type", "default": "(none)" }, { "field": "hive", "list": [ "HKEY_CURRENT_USER" ] }') -Ui ([hashtable]$Made.Controls)
            (Get-HMADFormChoice -Control $Form.Fields.type.Control)[0] | Should -Be '(aucun)'
            Get-HMADFormValue -Field $Form.Fields.type | Should -Be '(none)'
            Get-HMADFormValue -Field $Form.Fields.hive | Should -Be 'HKEY_CURRENT_USER'
            Get-HMADFormProblem -Form $Form | Should -BeNullOrEmpty
            Reset-HMADForm -Form $Form
            (Get-HMADForm -Name PreferenceRegistry).Fields.Where({ $_.Name -eq 'type' }).Values | Should -Contain '(none)'
            (ConvertFrom-HMADFormJson -Json '{ "version": 1, "forms": { "PreferenceRegistry": { "fields": [ { "field": "hive", "list": [ "HKLM" ] } ] } } }').Problems.PreferenceRegistry | Should -BeLike '*does not take the value*HKLM*'
        }

        It 'Takes the keyboard away from a check box that becomes read only' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '{ "field": "accountDisabled", "readOnly": { "command": "$Request.sn -eq ''Locked''" } }'
            $State = Show-TestNewObject -Directory $Directory
            $null = $State.Ui.newDisabledCheckBox.Focus()
            $State.Ui.newDisabledCheckBox.IsFocused | Should -BeTrue
            $State.Ui.newLastNameTextBox.Text = 'Locked'
            $State.Ui.newDisabledCheckBox.IsFocused | Should -BeFalse
        }

        It 'Names the field of the account, not the domain before it, and hides both' {
            $Directory = New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "sAMAccountName", "label": "Account" }, { "attribute": "userPrincipalName", "visible": false }'
            $State = Show-TestNewObject -Directory $Directory
            $State.Ui.newSamLabel.Text | Should -Be 'Account:'
            $State.Ui.newSamPrefixTextBlock.Text | Should -Be 'CORP\'
            Test-TestVisible -Control $State.Ui.newSuffixTextBlock | Should -BeFalse
            $State = Show-TestNewObject -Directory (New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "sAMAccountName", "visible": false }')
            Test-TestVisible -Control $State.Ui.newSamLabel | Should -BeFalse
            Test-TestVisible -Control $State.Ui.newSamPrefixTextBlock | Should -BeFalse
            Test-TestVisible -Control $State.Ui.newSamTextBox | Should -BeFalse
        }

        It 'Lets the fields be typed when the commands are not run' {
            $script:HMADFormCommandMode = 'Never'
            try {
                $Directory = New-TestDirectory -Form 'NewUser' -Fields '
                    { "attribute": "employeeID", "required": true, "readOnly": { "command": "$true" } },
                    { "attribute": "mail", "required": true, "readOnly": true, "default": { "command": "''x''" } }'
                $Fields = (Show-TestNewObject -Directory $Directory).Form.Fields
                foreach ($Name in 'employeeID', 'mail') { Test-HMADFormLocked -Field $Fields[$Name] | Should -BeFalse; Test-TestVisible -Control $Fields[$Name].Control | Should -BeTrue }
                # The name a hidden field would calculate.
                $Directory = New-TestDirectory -Form 'NewGroup' -Fields '{ "field": "cn", "visible": false, "default": { "command": "''Made''" } }'
                Test-TestVisible -Control (Show-TestNewObject -Directory $Directory -Kind 'Group').Form.Fields.cn.Control | Should -BeTrue
            } finally { $script:HMADFormCommandMode = 'Auto' }
        }

        It 'Takes one value for the description, as the directory does' {
            $State = Show-TestNewObject -Directory (New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "description" }, { "attribute": "otherTelephone" }')
            $State.Form.Fields.description.Kind | Should -Be 'Text'
            $State.Form.Fields.description.Control.AcceptsReturn | Should -BeFalse
            $State.Form.Fields.otherTelephone.Kind | Should -Be 'Values'
            # One that has several already keeps them.
            Get-HMADFormAttributeKind -Schema @{ Name = 'description'; IsSingleValued = $false; Syntax = '2.5.5.12' } -Count 2 | Should -Be 'Values'
        }

        It 'Takes no place in the window without a file, and names its lists for a screen reader' {
            $State = Show-TestNewObject -Directory (New-TestDirectory)
            $State.Ui.newFormPanel.Parent.IsVisible | Should -BeFalse
            $State = Show-TestNewObject -Directory (New-TestDirectory -Form 'NewUser' -Fields '{ "attribute": "l", "label": "Site", "list": [ "Paris" ] }, { "attribute": "department", "list": [ "IT" ] }')
            Test-TestVisible -Control $State.Form.Fields.l.Link.Box | Should -BeTrue
            [Avalonia.Automation.AutomationProperties]::GetName($State.Form.Fields.l.Link.Box) | Should -Be 'Site'
            [Avalonia.Automation.AutomationProperties]::GetName($State.Form.Fields.department.Link.Box) | Should -Be 'department'
        }

        It 'Changes an account that never expires when the expiration is required' {
            $Directory = New-TestDirectory -Form 'UserProperties' -Fields '{ "attribute": "accountExpires", "required": true }'
            $User = @($Directory.GetObjects($script:Paris, $false) | Where-Object { $_.ObjectClass -eq 'user' })[0]
            $Window = New-OADUCPropertiesWindow -Sheet (New-OADUCPropertySheet -Directory $Directory -DistinguishedName $User.DistinguishedName) -Directory $Directory
            $script:Shown.Add($Window)
            $Window.Tag.Form.Fields.accountExpires.Control.Text | Should -Be 'Never'
            $Window.Tag.Form.Fields.telephoneNumber.Control.Text = '+33 1 23'
            Invoke-OADUCPropertiesApply -State $Window.Tag | Should -BeTrue
        }
    }
}
