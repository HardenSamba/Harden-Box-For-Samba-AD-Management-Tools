#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The bar of the connection (HMADConnectionBar.ps1): in every console, another domain and another
# domain controller in place of the one shown. The domains are in memory (Fixtures): nothing is read
# from a domain controller. Skipped when the Avalonia runtime is not installed.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Rid = Get-PSGPOAvaloniaRid
    $AvaloniaMissing = -not (Get-PSGPOAvaloniaPath -Rid $Rid)
    # Lazy: the console reads its domain once something needs it. Says: the control that names the
    # domain, the text under the title without it. Takes: what it is given of its domain, a directory
    # without it.
    $Consoles = @(
        @{ Console = 'Users and Computers'; Start = 'Start-OADUCUsersWindow'; Side = 'OADUC' }
        @{ Console = 'Passwords'; Start = 'Start-OADUCPasswordPolicyWindow'; Side = 'OADUC' }
        @{ Console = 'Delegation'; Start = 'Start-OADUCDelegationConsole'; Side = 'OADUC' }
        @{ Console = 'DNS'; Start = 'Start-OADUCDnsManagerWindow'; Side = 'OADUC' }
        @{ Console = 'DHCP'; Start = 'Start-OADUCDhcpManagerWindow'; Side = 'OADUC' }
        @{ Console = 'Sites'; Start = 'Start-OADUCSitesWindow'; Side = 'OADUC' }
        @{ Console = 'Directory Editor'; Start = 'Start-OADUCDirectoryEditorWindow'; Side = 'OADUC' }
        @{ Console = 'Configuration'; Start = 'Start-OADUCConfigurationConsole'; Side = 'OADUC' }
        @{ Console = 'Audit log of the directory'; Start = 'Start-OADUCAuditLogWindow'; Side = 'OADUC' }
        @{ Console = 'Group Policy Management'; Start = 'Start-PSGPOManagerWindow'; Side = 'PSGPO' }
        @{ Console = 'PSO Manager'; Start = 'Start-PSGPOPasswordPolicyWindow'; Side = 'PSGPO'; Takes = 'Store' }
        @{ Console = 'Audit log of the GPOs'; Start = 'Start-PSGPOAuditLogWindow'; Side = 'PSGPO' }
        @{ Console = 'WMI filters'; Start = 'Start-PSGPOWmiFilterCreatorWindow'; Side = 'PSGPO'; Lazy = $true; Says = 'domainHintTextBlock' }
        @{ Console = 'Policy Analyzer'; Start = 'Start-PSGPOPolicyAnalyzerWindow'; Side = 'PSGPO'; Lazy = $true; Says = 'connectionTextBlock' }
    )

    BeforeAll {
        . (Join-Path $PSScriptRoot 'Fixtures' 'FormWindow.ps1')
        . (Join-Path $PSScriptRoot 'Fixtures' 'ConnectionDirectory.ps1')
        $script:TestPlatforms = @{ PSGPO = Get-PSGPOPlatform; OADUC = Get-OADUCPlatform }
        foreach ($Platform in $script:TestPlatforms.Values) { $Platform.DomainName = '' }
        Mock Get-PSGPOPlatform { $script:TestPlatforms.PSGPO }
        Mock Get-OADUCPlatform { $script:TestPlatforms.OADUC }
        Mock New-OADUCLdapConnection { throw 'No domain controller is asked by these tests.' }
        Mock New-PSGPOLdapConnection { throw 'No domain controller is asked by these tests.' }
        Mock Get-PSGPOAdmxStartSource { @{ Path = (Join-Path $PSScriptRoot 'NoAdmx'); UICulture = 'en-US'; CentralStore = @(); StoreProblem = $null } }
        function Get-TestConfigurationInUse { param([string]$Side) & "Get-${Side}ConfigurationData" | ForEach-Object { $_.Audit.Path } }
        function New-TestConsoleDirectory { param([string]$Side, [string]$DomainName = 'corp.contoso.com') if ($Side -eq 'PSGPO') { New-TestGpoDirectory -DomainName $DomainName } else { New-TestMemoryDirectory -DomainName $DomainName } }
        # A key as the keyboard sends it: to the control that has the focus, else to the window.
        function Send-TestKey {
            param($Window, [Avalonia.Input.Key]$Key)
            $Target = $Window.FocusManager.GetFocusedElement()
            if (-not $Target) { $Target = $Window }
            $e = [Avalonia.Input.KeyEventArgs]::new()
            $e.RoutedEvent = [Avalonia.Input.InputElement]::KeyDownEvent
            $e.Key = $Key
            $Target.RaiseEvent($e)
        }
        # What the bar runs waits for Complete-TestOperation, as a domain controller that is slow.
        function Enable-TestHold {
            $script:TestHeld = $null
            Set-TestCommand -Name 'Start-HMADConnectionOperation' -Body {
                param([hashtable]$Bar, [scriptblock]$ScriptBlock, [object[]]$ArgumentList = @(), [scriptblock]$Done, [scriptblock]$Failed)
                $Bar.Operation++
                $script:TestHeld = @{ Bar = $Bar; Number = $Bar.Operation; Done = $Done; Failed = $Failed; ScriptBlock = $ScriptBlock; ArgumentList = $ArgumentList }
            }
        }
        function Complete-TestOperation {
            param([string]$Problem)
            $Held = $script:TestHeld
            $script:TestHeld = $null
            if ($Held.Number -ne $Held.Bar.Operation) { return }
            if ($Problem) { & $Held.Failed ([System.Management.Automation.ErrorRecord]::new([System.Exception]::new($Problem), 'Test', 'NotSpecified', $null)) $Held; return }
            $Arguments = @($Held.ArgumentList)
            & $Held.Done @(& $Held.ScriptBlock @Arguments) $Held
        }
    }
    Describe 'Another domain in place of the one shown: <Console>' -ForEach $Consoles -Skip:$AvaloniaMissing {
        BeforeEach { Set-TestDirectoryCommand }
        AfterEach { Restore-TestCommand; Use-OADUCDomainConfiguration -Directory $null; Use-PSGPODomainConfiguration -Directory $null }

        It 'Is connected from the sample directory, then to another domain controller, where Refresh stays' {
            $Samples = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples'
            $Sample = if ($Takes -eq 'Store') { Import-PSGPOPasswordPolicyStore -Path (Join-Path $Samples 'PasswordPolicy.sample.json') }
            elseif ($Side -eq 'PSGPO') { Import-PSGPODirectory -Path (Join-Path $Samples 'Directory.sample.json') }
            else { Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json') }
            $Sample.IsDemonstration = $true
            $Given = @{ ($Takes ?? 'Directory') = $Sample }
            & $Start @Given -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Bar.Ui.connectionBar.IsVisible | Should -BeTrue
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'No domain: the sample directory'

                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeNullOrEmpty
                $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse -Because 'it is connected'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
                $Said = if ($Says) { $Ui[$Says] ?? $Bar.Ui[$Says] } else { $Ui.subtitleTextBlock }
                $Said.Text | Should -BeLike '*corp.fabrikam.com*'
                $Said.Text | Should -Not -BeLike '*contoso*'
                if ($Ui.demoBanner) { $Ui.demoBanner.IsVisible | Should -BeFalse }
                if (-not $Lazy) {
                    (& $Bar.Contract.Directory).DomainName | Should -Be 'corp.fabrikam.com'
                    Get-TestConfigurationInUse $Side | Should -Be '/logs/corp.fabrikam.com'
                }

                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com' -Server 'dc2.corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc2.corp.fabrikam.com'
                if ($Ui.refreshButton) {
                    Invoke-UiLoop -Until { $Ui.refreshButton.IsEnabled }
                    $script:TestAsked.Clear()
                    Invoke-Click $Ui.refreshButton
                    Invoke-UiLoop -Until { $Ui.refreshButton.IsEnabled -and $script:TestAsked.Count }
                    $script:TestAsked[0].Server | Should -Be 'dc2.corp.fabrikam.com' -Because 'Refresh stays on the domain controller chosen'
                    $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc2.corp.fabrikam.com'
                }
            }
        }

        It 'Is connected after a first reading that failed, and keeps what it has when the next one fails' {
            $script:TestProblem = 'The server is not operational.'
            $Given = @{ DomainParameters = @{ Server = 'dc9.corp.contoso.com' } }
            $Why = "$($Takes ?? 'Directory')Error"
            if ((Get-Command $Start).Parameters.ContainsKey($Why)) { $Given.$Why = $script:TestProblem }
            & $Start @Given -OnShown {
                param($Ui)
                Invoke-UiLoop -TimeoutMilliseconds 200
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Bar.Ui.connectionTextBlock.Text | Should -BeLike $(if ($Lazy) { 'dc9.corp.contoso.com' } else { 'dc9.corp.contoso.com: not connected' })
                $script:TestProblem = $null
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
                $Subtitle = $Ui.subtitleTextBlock.Text
                $Before = & $Bar.Contract.Directory

                $script:TestProblem = 'The account is locked.'
                Connect-TestConsole $Bar -DomainName 'corp.contoso.com'
                $Bar.Ui.connectionPanel.IsVisible | Should -BeTrue
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'The account is locked.'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
                $Ui.subtitleTextBlock.Text | Should -Be $Subtitle
                [object]::ReferenceEquals((& $Bar.Contract.Directory), $Before) | Should -BeTrue
                if (-not $Lazy) { Get-TestConfigurationInUse $Side | Should -Be '/logs/corp.fabrikam.com' }
                # Typed again at once.
                $script:TestProblem = $null
                $Bar.Ui.connectionConnectButton.IsEnabled | Should -BeTrue
            }
        }

        It 'Keeps in memory none of the domains shown before, after ten changes' -Skip:([bool]$Lazy) {
            $Given = @{ ($Takes ?? 'Directory') = if ($Takes -eq 'Store') { New-TestPasswordPolicyStore } else { New-TestConsoleDirectory $Side } }
            & $Start @Given -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Former = [System.Collections.Generic.List[System.WeakReference]]::new()
                foreach ($Number in 1..10) {
                    $Name = if ($Number % 2) { 'corp.fabrikam.com' } else { 'corp.contoso.com' }
                    Connect-TestConsole $Bar -DomainName $Name
                    (& $Bar.Contract.Directory).DomainName | Should -Be $Name
                    $Former.Add([System.WeakReference]::new((& $Bar.Contract.Directory)))
                }
                # PowerShell itself can hold the last ones until its next commands.
                for ($Attempt = 0; $Attempt -lt 20 -and @($Former | Select-Object -First 8 | Where-Object IsAlive).Count; $Attempt++) {
                    Invoke-UiLoop -TimeoutMilliseconds 50
                    [GC]::Collect()
                    [GC]::WaitForPendingFinalizers()
                }
                @($Former | Select-Object -First 8 | Where-Object IsAlive).Count | Should -Be 0
                $Former[9].IsAlive | Should -BeTrue -Because 'it is the one shown'
            }
        }
    }

    Describe 'What the bar refuses, and what it says' -Skip:$AvaloniaMissing {
        BeforeEach { Set-TestDirectoryCommand }
        AfterEach { Restore-TestCommand; Use-OADUCDomainConfiguration -Directory $null; Use-PSGPODomainConfiguration -Directory $null }

        It 'Changes nothing while a window opened from the console is open' {
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Opened = [Avalonia.Controls.Window]::new()
                $Opened.Title = 'Alice Martin Properties'
                $Opened.Show($Ui.Window)
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Close the windows opened from this tool first: Alice Martin Properties.'
                $script:TestAsked.Count | Should -Be 0
                $Opened.Close()

                # Opened while the domain is read: what was read is not shown.
                $script:Opened = $null
                Set-TestCommand -Name 'Read-HMADConnectionTarget' -Body {
                    param($DomainParameters)
                    $script:Opened = [Avalonia.Controls.Window]::new()
                    $script:Opened.Title = 'New Object - User'
                    $script:Opened.Show($Ui.Window)
                    @{ DomainName = 'corp.fabrikam.com'; Server = 'dc1.corp.fabrikam.com'; PdcEmulator = '' }
                }
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $script:Opened.Close()
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Close the windows opened from this tool first: New Object - User.'
                $Ui.Console.Directory.DomainName | Should -Be 'corp.contoso.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.contoso.com - dc1.corp.contoso.com (PDC emulator)'
            }
        }

        It 'Changes nothing while a value of the configuration is not saved, then drops it when asked again' {
            Start-OADUCConfigurationConsole -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                # Each setting only looked at: nothing is typed.
                foreach ($Row in @($configUi.settingsList.ItemsSource)) {
                    $configUi.settingsList.SelectedItem = $Row
                    Test-ConfigTyped | Should -BeFalse -Because $Row.Setting.Key
                }
                $Text = @($configUi.settingsList.ItemsSource | Where-Object { $_.Setting.Key -eq 'Audit.Path' })[0]
                $configUi.settingsList.SelectedItem = $Text
                $configUi.valueTextBox.Text = '/logs/typed'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike 'Your changes of the configuration are not saved*'
                $config.Directory.DomainName | Should -Be 'corp.contoso.com'

                Set-ConfigValue
                $config.Dirty | Should -BeTrue
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $config.Directory.DomainName | Should -Be 'corp.contoso.com' -Because 'the change is another one: asked again'
                Invoke-Click $Bar.Ui.connectionConnectButton
                $Bar.Connecting | Should -BeFalse -Because 'a double click is one answer'
                Start-Sleep -Milliseconds 1100
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $config.Directory.DomainName | Should -Be 'corp.fabrikam.com'
                $config.Dirty | Should -BeFalse
                $config.Values['Audit.Path'] | Should -Be '/logs/corp.fabrikam.com'
            }
        }

        It 'Asks again for a value of the configuration typed after <What>' -ForEach @(@{ What = 'Save' }, @{ What = 'Cancel' }) {
            Set-TestCommand -Name 'Save-OADUCDomainConfiguration' -Body { [CmdletBinding(SupportsShouldProcess)] param($Directory, $Values) }
            Start-OADUCConfigurationConsole -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                function Select-TestSetting { param([string]$Key) $configUi.settingsList.SelectedItem = @($configUi.settingsList.ItemsSource | Where-Object { $_.Setting.Key -eq $Key })[0] }
                Select-TestSetting 'Password.Words'
                $configUi.valueTextBox.Text = '5'
                if ($What -eq 'Save') { Set-ConfigValue }
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike 'Your changes of the configuration are not saved*'
                if ($What -eq 'Save') {
                    Save-ConfigValue
                    $config.Dirty | Should -BeFalse
                    Select-TestSetting 'Log.RetentionDays'
                } else { Invoke-Click $Bar.Ui.connectionCancelButton }
                Start-Sleep -Milliseconds 1100
                $configUi.valueTextBox.Text = '77'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $config.Directory.DomainName | Should -Be 'corp.contoso.com' -Because 'the value is another one'
                $configUi.valueTextBox.Text | Should -Be '77'
                Start-Sleep -Milliseconds 1100
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $config.Directory.DomainName | Should -Be 'corp.fabrikam.com' -Because 'it was asked for this value'
            }
        }

        It 'Changes nothing while the GPO console writes, edits a GPO, or has a comment not saved' {
            Start-PSGPOManagerWindow -Directory (New-TestGpoDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $consoleOperation.Running = $true
                $consoleOperation.Text = 'Backing up the GPOs...'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'An operation is running: Backing up the GPOs... Wait for its end.'
                $consoleOperation.Running = $false

                $Gpo = $Directory.Gpos[0]
                $editing.Gpo = $Gpo
                $editorView.IsVisible = $true
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be "The GPO '$($Gpo.DisplayName)' is being edited: go back to Group Policy Management first."
                $editing.Gpo = $null
                $editorView.IsVisible = $false

                $Gpo.CanEdit = $true
                $gpoComment.Cache[$Gpo.Id] = 'Before'
                Update-GpoComment -Gpo $Gpo
                $gpoCommentTextBox.Text = 'After'
                Invoke-UiLoop -Until { $gpoCommentSaveButton.IsEnabled }
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike "The comment of the GPO '$($Gpo.DisplayName)' is not saved*"
                $gpoCommentTextBox.Text = 'Before'
                Invoke-UiLoop -Until { -not $gpoCommentSaveButton.IsEnabled }
                $script:TestAsked.Count | Should -Be 0

                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Directory.DomainName | Should -Be 'corp.fabrikam.com'
                @($domainTreeView.ItemsSource)[0].Header | Should -Be 'corp.fabrikam.com'
                $gpoComment.Cache.Count | Should -Be 0
            }
        }

        It 'Changes nothing while the form of the Policy Analyzer that writes in the domain is open; the sets stay' {
            Start-PSGPOPolicyAnalyzerWindow -Directory (New-TestGpoDirectory) -Path $TestDrive -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $analyzerApplyPanel.IsVisible = $true
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike 'A form is open*'
                $analyzerApplyPanel.IsVisible = $false
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $analyzer.Directory | Should -BeNullOrEmpty -Because 'read when GPOs are asked for'
                (Get-AnalyzerDirectory).DomainName | Should -Be 'corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
            }
        }

        It 'Is in every console' {
            $Made = @(Get-ChildItem -Path 'function:Start-*' | Where-Object { $_.ModuleName -eq 'HMAD' -and $_.Definition -match 'New-HMADConsoleWindow' })
            $Made.Count | Should -BeGreaterThan 10
            @($Made | Where-Object Definition -NotMatch 'Register-HMADConsoleConnection').Name | Should -BeNullOrEmpty
        }

        It 'Changes nothing while a PSO is open or its deletion not confirmed, then forgets the account chosen' {
            Start-PSGPOPasswordPolicyWindow -Store (New-TestPasswordPolicyStore) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Ui.newPolicyButton
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Close the windows opened from this tool first: Create Password Settings.'
                $Ui.Editor.Ui.Window.Close()

                $Ui.policiesList.SelectedItem = @($Ui.policiesList.ItemsSource | Where-Object { -not $_.Policy.ProtectedFromAccidentalDeletion })[0]
                Invoke-Click $Ui.deletePolicyButton
                $Ui.deletePolicyPanel.IsVisible | Should -BeTrue
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike 'A form is open*'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.contoso.com - dc1.corp.contoso.com (PDC emulator)'
                $Ui.Pso.Store.DomainName | Should -Be 'corp.contoso.com'
                Invoke-Click $Ui.deletePolicyCancelButton

                $Account = [GPOToolsPasswordAccount]::new()
                $Account.Name = 'Alice Martin'
                $Account.DistinguishedName = 'CN=Alice Martin,DC=corp,DC=contoso,DC=com'
                $Ui.identitiesList.ItemsSource = @(ConvertTo-PSGPOPasswordAccountRow -Account $Account)
                $Ui.identitiesList.SelectedIndex = 0
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com' -Server 'dc2.corp.fabrikam.com'
                $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse -Because 'it is connected'
                $Ui.Pso.Store.DomainName | Should -Be 'corp.fabrikam.com'
                $Ui.Resultant.Account | Should -BeNullOrEmpty
                $Ui.identitiesList.ItemCount | Should -Be 0
                @($Ui.policiesList.ItemsSource).Count | Should -Be 7
                "$($Ui.statusBarList.ItemsSource.Text)" | Should -Match 'DC dc2\.corp\.fabrikam\.com'
            }
        }

        It 'Locks the changes of the Directory Editor again, and forgets the account chosen in Passwords' {
            Start-OADUCDirectoryEditorWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $editor.AllowChanges = $true
                Update-EditorHeader
                Connect-TestConsole (Get-HMADConnectionBar -Window $Ui.Window) -DomainName 'corp.fabrikam.com'
                $editor.AllowChanges | Should -BeFalse
            }
            Start-OADUCPasswordPolicyWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $pso.Account = [pscustomobject]@{ Name = 'Alice Martin' }
                $psoUi.identityStatusTextBlock.Text = '1 account'
                Connect-TestConsole (Get-HMADConnectionBar -Window $Ui.Window) -DomainName 'corp.fabrikam.com'
                $pso.Account | Should -BeNullOrEmpty
                $psoUi.identityStatusTextBlock.Text | Should -BeNullOrEmpty
            }
        }

        It 'Lists the domain controllers of the domain typed, and takes one by its name; Enter connects, Escape closes' {
            Start-OADUCSitesWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                Invoke-UiLoop -Until { @($Bar.Servers).Count }
                @($Bar.Ui.connectionServerComboBox.ItemsSource) | Should -Be @('PDC emulator (automatic)', 'dc1.corp.contoso.com (PDC emulator, current)', 'dc2.corp.contoso.com', 'Another one, by its name')
                # Typed: read without leaving the box.
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                Invoke-UiLoop -Until { @($Bar.Servers) -contains 'dc2.corp.fabrikam.com' }
                @($Bar.Ui.connectionServerComboBox.ItemsSource) | Should -Be @('PDC emulator (automatic)', 'dc1.corp.fabrikam.com (PDC emulator)', 'dc2.corp.fabrikam.com', 'Another one, by its name')
                Set-TestCommand -Name 'Find-HMADDomainController' -Body { }
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.nowhere.com'
                Invoke-UiLoop -Until { $Bar.Ui.connectionMessageTextBlock.Text -like 'The DNS gives no*' }
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike 'The DNS gives no domain controller of corp.nowhere.com*'

                # A name alone is one of the domain typed.
                $Bar.Ui.connectionServerPanel.IsVisible | Should -BeFalse
                $Bar.Ui.connectionServerComboBox.SelectedIndex = 1
                $Bar.Ui.connectionServerPanel.IsVisible | Should -BeTrue
                $Key = { param([Avalonia.Input.Key]$Name) $e = [Avalonia.Input.KeyEventArgs]::new(); $e.RoutedEvent = [Avalonia.Input.InputElement]::KeyDownEvent; $e.Key = $Name; $Bar.Ui.connectionServerTextBox.RaiseEvent($e) }
                & $Key 'Enter'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Type the name of the domain controller.'
                $Bar.Ui.connectionServerTextBox.Text = 'dc7'
                & $Key 'Enter'
                Invoke-UiLoop -Until { -not $Bar.Connecting }
                $sites.Directory.Server | Should -Be 'dc7.corp.nowhere.com'
                $sites.Directory.DomainName | Should -Be 'corp.nowhere.com'

                Invoke-Click $Bar.Ui.connectionChangeButton
                foreach ($Name in '10.0.0.1', 'two words') {
                    Connect-TestConsole $Bar -DomainName $Name
                    $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike "'$Name' is *"
                }
                Connect-TestConsole $Bar -DomainName ''
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Type the name of a domain.'
                & $Key 'Escape'
                $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse
                $Bar.Timer | Should -BeNullOrEmpty
            }
        }

        It 'Keeps the keys while it connects and after: Enter tries again what failed, Escape leaves what waits' {
            Enable-TestHold
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                Complete-TestOperation
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                Send-TestKey $Ui.Window Enter
                Invoke-UiLoop -TimeoutMilliseconds 100
                $Bar.Connecting | Should -BeTrue
                Send-TestKey $Ui.Window Enter
                $Bar.Connecting | Should -BeTrue -Because 'Enter still held does not cancel'
                Complete-TestOperation -Problem 'No answer.'
                Invoke-UiLoop -TimeoutMilliseconds 100
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'No answer.'
                Send-TestKey $Ui.Window Enter
                $Bar.Connecting | Should -BeTrue -Because 'Enter tries again'
                Invoke-UiLoop -TimeoutMilliseconds 100
                Send-TestKey $Ui.Window Escape
                $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse
                $Bar.Connecting | Should -BeFalse
                [object]::ReferenceEquals($Ui.Window.FocusManager.GetFocusedElement(), $Bar.Ui.connectionChangeButton) | Should -BeTrue
            }
        }

        It 'Looks for no domain controller once it is left, a domain just typed' {
            Enable-TestHold
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                Complete-TestOperation
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                Send-TestKey $Ui.Window Escape
                Invoke-UiLoop -TimeoutMilliseconds 100
                $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse
                $script:TestHeld | Should -BeNullOrEmpty -Because 'without its worker, it would stop the window'
                [object]::ReferenceEquals($Ui.Window.FocusManager.GetFocusedElement(), $Bar.Ui.connectionChangeButton) | Should -BeTrue
            }
        }

        It 'Keeps the automatic domain controller chosen while the list is read, after one given by its name' {
            Enable-TestHold
            Start-OADUCUsersWindow -DirectoryError 'No answer.' -DomainParameters @{ Server = 'dc1.corp.contoso.com'; DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                $Bar.Ui.connectionServerTextBox.Text | Should -Be 'dc1.corp.contoso.com'
                $Bar.Ui.connectionServerComboBox.SelectedIndex = 0
                Complete-TestOperation
                @($Bar.Servers).Count | Should -Be 2
                $Bar.Ui.connectionServerComboBox.SelectedIndex | Should -Be 0
                Invoke-Click $Bar.Ui.connectionConnectButton
                $Bar.Asked.Server | Should -BeNullOrEmpty
            }
        }

        It 'Forgets the name typed when <Choice> is chosen after it, also for another domain' -ForEach @(
            @{ Choice = 'the automatic domain controller'; Index = 0 }
            @{ Choice = 'one of the list'; Index = 2 }
        ) {
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                Invoke-UiLoop -Until { @($Bar.Servers).Count }
                $Bar.Ui.connectionServerComboBox.SelectedIndex = 3
                $Bar.Ui.connectionServerTextBox.Text = 'dc7'
                $Bar.Ui.connectionServerComboBox.SelectedIndex = $Index
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                Invoke-UiLoop -Until { @($Bar.Servers) -contains 'dc2.corp.fabrikam.com' }
                $Bar.Ui.connectionServerComboBox.SelectedIndex | Should -Be 0
                Invoke-Click $Bar.Ui.connectionConnectButton
                Invoke-UiLoop -Until { -not $Bar.Connecting }
                $console.Directory.Server | Should -Be 'dc1.corp.fabrikam.com'
            }
        }

        It 'Names its fields for a screen reader, and says the whole domain controller chosen' {
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -DomainParameters @{ Server = 'dc1.corp.contoso.com'; DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                Invoke-Click $Bar.Ui.connectionChangeButton
                Invoke-UiLoop -Until { @($Bar.Servers).Count }
                $Names = foreach ($Name in 'connectionDomainTextBox', 'connectionServerComboBox', 'connectionServerTextBox') {
                    [Avalonia.Automation.Peers.ControlAutomationPeer]::CreatePeerForElement($Bar.Ui[$Name]).GetName()
                }
                $Names | Should -Be @('Domain', 'Domain controller', 'Its name')
                # Its role is cut in the closed list.
                [Avalonia.Controls.ToolTip]::GetTip($Bar.Ui.connectionServerComboBox) | Should -Be 'dc1.corp.contoso.com (PDC emulator, current)'
                $Bar.Ui.connectionServerComboBox.SelectedIndex = 0
                [Avalonia.Controls.ToolTip]::GetTip($Bar.Ui.connectionServerComboBox) | Should -Be 'PDC emulator (automatic)'
            }
        }

        It 'Says in the language of the window why <Console> does not connect, and what to choose there' -ForEach @(
            @{ Console = 'DNS'; Start = 'Start-OADUCDnsManagerWindow'; Side = 'OADUC' }
            @{ Console = 'Group Policy Management'; Start = 'Start-PSGPOManagerWindow'; Side = 'PSGPO' }
        ) {
            # The real search of the locator, without any DNS server.
            Set-TestCommand -Name 'Find-HMADDomainController' -Body { }
            Set-TestCommand -Name 'Get-HMADDnsServer' -Body { }
            Set-TestCommand -Name "Get-${Side}Directory" -Body { param($DomainName, $Server) Resolve-HMADDomainServer -DomainName $DomainName }
            & $Start -Directory (New-TestConsoleDirectory $Side) -Language 'fr-FR' -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Message = $Bar.Ui.connectionMessageTextBlock
                Connect-TestConsole $Bar -DomainName 'nothing.example'
                $Message.Text | Should -Be ("Aucun contrôleur de domaine de nothing.example n'est trouvé. " +
                    'Vérifiez le nom, et que les serveurs DNS de cet ordinateur connaissent ce domaine. ' +
                    'Pour utiliser un contrôleur de domaine que vous connaissez, choisissez « Un autre, par son nom ».')
                Connect-TestConsole $Bar -DomainName '10.0.0.1'
                $Message.Text | Should -BeLike '« 10.0.0.1 » est une adresse : *'
            }
        }

        It 'Uses the account given at the start for the domain typed, and says so' {
            $Credential = [pscredential]::new('CORP\operator', [securestring]::new())
            Start-OADUCDnsManagerWindow -DirectoryError 'No answer.' -DomainParameters @{ Server = 'dc1.corp.contoso.com'; Credential = $Credential; UseSsl = $true } -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'dc1.corp.contoso.com: not connected, as CORP\operator'
                Invoke-Click $Bar.Ui.connectionChangeButton
                $Bar.Ui.connectionDomainTextBox.Text | Should -BeNullOrEmpty -Because 'the name of the domain is not known'
                $Bar.Ui.connectionServerTextBox.Text | Should -Be 'dc1.corp.contoso.com'
                $Bar.Ui.connectionAccountTextBlock.Text | Should -Be 'The account CORP\operator, given at the start, is used for this domain too.'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator), as CORP\operator'
                $script:TestAsked.Count | Should -Be 2 -Because 'the bar, then the console'
                foreach ($Asked in $script:TestAsked) {
                    $Asked.Credential.UserName | Should -Be 'CORP\operator'
                    $Asked.UseSsl | Should -BeTrue
                    $Asked.DomainName | Should -Be 'corp.fabrikam.com'
                }
            }
        }

        It 'Keeps the window alive while a domain controller does not answer, and is left with Escape' {
            # It accepts the connection, and says nothing.
            $Listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
            $Listener.Start()
            try {
                $Port = ([System.Net.IPEndPoint]$Listener.LocalEndpoint).Port
                Restore-TestCommand
                # Not read, without the name of a domain: nothing else is asked, of the DNS neither.
                Start-OADUCUsersWindow -DirectoryError 'No answer.' -DomainParameters @{ Server = 'localhost'; Port = $Port; UseSsl = $true } -OnShown {
                    param($Ui)
                    $Bar = Get-HMADConnectionBar -Window $Ui.Window
                    # As its user has it: in the worker of the bar.
                    $Bar.Inline = $false
                    Open-HMADConnectionBar -Bar $Bar
                    $Bar.Worker | Should -Not -BeNullOrEmpty
                    $Bar.Ui.connectionServerPanel.IsVisible | Should -BeTrue -Because 'it was opened by the name of this domain controller'
                    $Bar.Ui.connectionServerTextBox.Text | Should -Be 'localhost'
                    $Ticks = [System.Collections.Generic.List[double]]::new()
                    $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                    $Beat = [Avalonia.Threading.DispatcherTimer]::new()
                    $Beat.Interval = [TimeSpan]::FromMilliseconds(25)
                    $Beat.Add_Tick({ $Ticks.Add($Clock.Elapsed.TotalMilliseconds) })
                    $Beat.Start()
                    Invoke-Click $Bar.Ui.connectionConnectButton
                    $Bar.Connecting | Should -BeTrue -Because $Bar.Ui.connectionMessageTextBlock.Text
                    Invoke-UiLoop -Until { $Listener.Pending() } -TimeoutMilliseconds 60000
                    $Listener.Pending() | Should -BeTrue -Because 'the worker asked the domain controller'
                    Invoke-UiLoop -TimeoutMilliseconds 1500
                    $Beat.Stop()
                    $Bar.Connecting | Should -BeTrue -Because 'it does not answer'
                    $Last = @($Ticks | Select-Object -Last 20)
                    $Last.Count | Should -Be 20
                    ($Last[-1] - $Last[0]) | Should -BeLessThan 1500 -Because 'the window goes on'
                    $Bar.Ui.connectionConnectButton.IsEnabled | Should -BeFalse
                    $Bar.Ui.connectionCancelButton.IsEnabled | Should -BeTrue
                    Invoke-Click $Bar.Ui.connectionCancelButton
                    $Bar.Ui.connectionPanel.IsVisible | Should -BeFalse
                    $Bar.Connecting | Should -BeFalse
                    $Bar.Worker | Should -BeNullOrEmpty
                    $Bar.Ui.connectionTextBlock.Text | Should -Be 'localhost: not connected'
                }
            } finally { $Listener.Stop() }
        }

        It 'Connects while the list is still being read, in the worker of the bar' {
            Start-OADUCUsersWindow -DirectoryError 'No answer.' -DomainParameters @{ Server = 'dc1.corp.contoso.com' } -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Bar.Inline = $false
                Open-HMADConnectionBar -Bar $Bar
                # The worker has its own copy of HMAD: a slow DNS, and a domain controller, in it.
                Start-OADUCWindowOperation -Worker $Bar.Worker -ScriptBlock {
                    Set-Item -LiteralPath 'function:script:Find-HMADConnectionServer' -Value { foreach ($Number in 1..200) { Start-Sleep -Milliseconds 50 }; @{ Names = @('late'); PdcEmulator = ''; Server = '' } }
                    Set-Item -LiteralPath 'function:script:Read-HMADConnectionTarget' -Value { param($DomainParameters) @{ DomainName = $DomainParameters.DomainName; Server = "dc4.$($DomainParameters.DomainName)"; PdcEmulator = '' } }
                } -Done { $script:Ready = $true } -Failed { param($Problem) throw $Problem }
                Invoke-UiLoop -Until { $script:Ready } -TimeoutMilliseconds 60000
                $Bar.Ui.connectionServerTextBox.Text = ''
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                # Running in the worker, not only asked for: it is stopped there.
                Invoke-UiLoop -Until { $Bar.Worker.Operation -and $Bar.Worker.Operation.Started }
                Invoke-UiLoop -TimeoutMilliseconds 300
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'Looking for the domain controllers of corp.fabrikam.com...'
                $Bar.Ui.connectionServerComboBox.SelectedIndex = 0
                Invoke-Click $Bar.Ui.connectionConnectButton
                Invoke-UiLoop -Until { -not $Bar.Connecting }
                $console.Directory.Server | Should -Be 'dc4.corp.fabrikam.com' -Because 'the console reads the one the bar found'
                $Bar.Servers | Should -Not -Contain 'late'
                $Bar.Worker | Should -BeNullOrEmpty
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc4.corp.fabrikam.com'
                $Bar.Parameters.Server | Should -BeNullOrEmpty -Because 'the PDC emulator was asked for, whichever it is'
            }
        }

        It 'Gives its worker the language of a window of the GPOs, which sets the one of their texts only' {
            $null = Set-OADUCLanguage -Language 'en-US'
            Start-PSGPOManagerWindow -DirectoryError 'No answer.' -DomainParameters @{ Server = 'dc1.corp.contoso.com' } -Language 'fr-FR' -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Bar.Inline = $false
                Open-HMADConnectionBar -Bar $Bar
                $script:Ready = $false
                Start-OADUCWindowOperation -Worker $Bar.Worker -ScriptBlock {
                    Set-Item -LiteralPath 'function:script:Find-HMADConnectionServer' -Value { throw (Get-OADUCText 'The user name or the password is wrong.') }
                } -Done { $script:Ready = $true } -Failed { param($Problem) throw $Problem }
                Invoke-UiLoop -Until { $script:Ready } -TimeoutMilliseconds 60000
                $Bar.Ui.connectionDomainTextBox.Text = 'corp.fabrikam.com'
                Invoke-UiLoop -Until { $Bar.Ui.connectionMessageTextBlock.Text -like 'Les contrôleurs du domaine ne peuvent pas*' }
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeLike "*Le nom d'utilisateur ou le mot de passe est incorrect."
            }
        }

        It 'Connects nowhere when its worker gives no domain: never to the domain of the computer instead' {
            Set-TestCommand -Name 'Read-HMADConnectionTarget' -Body { }
            Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                param($Ui)
                $Bar = Get-HMADConnectionBar -Window $Ui.Window
                $Former = $console.Directory
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -Be 'The domain could not be read.'
                [object]::ReferenceEquals($console.Directory, $Former) | Should -BeTrue
                $script:TestAsked.Count | Should -Be 0 -Because 'the console read nothing'
            }
        }

        It 'Takes the ADMX files of the central store of the domain chosen, unless they were given' {
            Mock Get-PSGPOAdmxStartSource { @{ Path = "\\$Server\SYSVOL\$DomainName\Policies\PolicyDefinitions"; UICulture = 'en-US'; CentralStore = @("\\$DomainName"); StoreProblem = $null } }
            foreach ($Given in $false, $true) {
                $script:Used = [System.Collections.Generic.List[string]]::new()
                Start-PSGPOManagerWindow -Directory (New-TestGpoDirectory) -AdmxGiven:$Given -OnShown {
                    param($Ui)
                    function Use-CentralStoreSource { param($Source) $script:Used.Add($Source.Path) }
                    Connect-TestConsole $Ui.Connection -DomainName 'corp.contoso.com' -Server 'dc2.corp.contoso.com'
                    $Directory.Server | Should -Be 'dc2.corp.contoso.com'
                    $script:Used.Count | Should -Be 0 -Because 'it is the same domain'
                    Connect-TestConsole $Ui.Connection -DomainName 'corp.fabrikam.com'
                    $Directory.DomainName | Should -Be 'corp.fabrikam.com'
                }
                @($script:Used) | Should -Be @(if (-not $Given) { '\\dc1.corp.fabrikam.com\SYSVOL\corp.fabrikam.com\Policies\PolicyDefinitions' })
            }
        }

        It 'Exports a WMI filter with the domain <What>' -ForEach @(
            @{ What = 'of the bar'; Parameters = @{}; Change = $true; Expected = 'corp.fabrikam.com' }
            @{ What = 'given by its name'; Parameters = @{ DomainName = 'corp.fabrikam.com' }; Change = $false; Expected = 'corp.fabrikam.com' }
            @{ What = 'of the computer, not with the name of a domain controller'; Parameters = @{ Server = 'dc1.corp.fabrikam.com' }; Change = $false; Expected = 'corp.contoso.com' }
        ) {
            $Filter = [GPOToolsWmiFilter]::new()
            $Filter.Name = 'Laptops only'
            $Filter.Queries = @([pscustomobject]@{ Namespace = 'root\CIMv2'; Query = 'SELECT * FROM Win32_Battery' })
            $script:TestPlatforms.PSGPO.DomainName = 'corp.contoso.com'
            try {
                Start-PSGPOWmiFilterCreatorWindow -DomainParameters $Parameters -Filter $Filter -OnShown {
                    param($Ui)
                    if ($Change) { Connect-TestConsole (Get-HMADConnectionBar -Window $Ui.Window) -DomainName 'corp.fabrikam.com' }
                    $File = Join-Path $TestDrive "$([guid]::NewGuid()).mof"
                    $Ui.exportPathTextBox.Text = $File
                    Invoke-Click $Ui.exportButton
                    @(ConvertFrom-PSGPOWmiFilterMof -Bytes ([System.IO.File]::ReadAllBytes($File)))[0].Domain | Should -Be $Expected
                }
            } finally { $script:TestPlatforms.PSGPO.DomainName = '' }
        }

        It 'Is not there for what is of no domain: a folder of an audit log, the DHCP servers given' {
            foreach ($Start in 'Start-OADUCAuditLogWindow', 'Start-PSGPOAuditLogWindow') {
                & $Start -Path $TestDrive -OnShown { param($Ui) (Get-HMADConnectionBar -Window $Ui.Window).Ui.connectionBar.IsVisible | Should -BeFalse -Because $Start }
            }
        }
    }

    Describe 'What stays selected in the tree of the GPOs' -Skip:$AvaloniaMissing {
        BeforeAll {
            # corp.contoso.com has an OU, a GPO, one that waits for approval and a WMI filter that
            # corp.fabrikam.com does not have.
            function New-TestOwnDirectory {
                param([string]$DomainName = 'corp.contoso.com', [string]$Server = "dc1.$DomainName")
                $Read = New-TestGpoDirectory -DomainName $DomainName -Server $Server
                if ($DomainName -eq 'corp.contoso.com') {
                    $Filter = [GPOToolsWmiFilter]::new()
                    $Filter.Id = [guid]'11111111-2222-4333-8444-555555555555'
                    $Filter.Name = 'Laptops only'
                    $Filter.Queries = @([pscustomobject]@{ Namespace = 'root\CIMv2'; Query = 'SELECT * FROM Win32_Battery' })
                    $Read.WmiFilters.Add($Filter)
                    @($Read.Gpos | Where-Object DisplayName -EQ 'Workstations')[0].ApprovalState = 'Pending'
                } else {
                    foreach ($Gpo in @($Read.Gpos | Where-Object DisplayName -EQ 'Workstations')) { $null = $Read.Gpos.Remove($Gpo) }
                    $null = $Read.Domain.Children.Remove(@($Read.Domain.Children | Where-Object Name -EQ 'Lyon')[0])
                }
                foreach ($Gpo in $Read.Gpos) { $Gpo.CanEdit = $true }
                $Read
            }
            function Find-TestNode {
                param($Tree, [scriptblock]$Where)
                $Stack = [System.Collections.Generic.Stack[object]]::new()
                foreach ($Root in @($Tree.ItemsSource)) { $Stack.Push($Root) }
                while ($Stack.Count) { $Node = $Stack.Pop(); if (& $Where $Node) { return $Node }; foreach ($Child in $Node.Children) { $Stack.Push($Child) } }
            }
            function Update-TestConsole { Invoke-Click $refreshButton; Invoke-UiLoop -Until { $directoryResultTextBlock.Text -like '*is read again*' } }
        }
        BeforeEach {
            Set-TestDirectoryCommand
            Set-TestCommand -Name 'Get-PSGPODirectory' -Body {
                [CmdletBinding()] param([string]$Server, [string]$DomainName, [pscredential]$Credential, [switch]$UseSsl, [int]$Port)
                $Name = if ($DomainName) { $DomainName } else { $Server -replace '^[^.]+\.' }
                New-TestOwnDirectory -DomainName $Name -Server $(if ($Server) { $Server } else { "dc1.$Name" })
            }
        }
        AfterEach { Restore-TestCommand; Use-PSGPODomainConfiguration -Directory $null }

        It 'Is the domain when the other one does not have <What>' -ForEach @(
            @{ What = 'the OU'; Where = { param($Node) $Node.Tag -is [GPOToolsSom] -and $Node.Tag.Name -eq 'Lyon' } }
            @{ What = 'the GPO'; Where = { param($Node) $Node.Tag -is [GPOToolsGpo] -and $Node.Tag.DisplayName -eq 'Workstations' } }
            @{ What = 'the link'; Where = { param($Node) $Node.Tag -is [GPOToolsGpoLink] } }
            @{ What = 'the WMI filter'; Where = { param($Node) $Node.Tag -is [GPOToolsWmiFilter] } }
            @{ What = 'the GPOs waiting for approval'; Where = { param($Node) $Node.Tag -is [string] -and $Node.Tag -eq 'PendingGpos' } }
        ) {
            Start-PSGPOManagerWindow -Directory (New-TestOwnDirectory) -OnShown {
                param($Ui)
                $domainTreeView.SelectedItem = Find-TestNode $domainTreeView $Where
                $domainTreeView.SelectedItem | Should -Not -BeNullOrEmpty
                Connect-TestConsole (Get-HMADConnectionBar -Window $Ui.Window) -DomainName 'corp.fabrikam.com'
                $Directory.DomainName | Should -Be 'corp.fabrikam.com'
                [object]::ReferenceEquals($domainTreeView.SelectedItem.Tag, $Directory.Domain) | Should -BeTrue
                $directoryTitleTextBlock.Text | Should -Be 'corp.fabrikam.com'
                $editGpoButton.IsVisible | Should -BeFalse
                "$(@($directoryPropertiesList.ItemsSource | ForEach-Object { $_.Value }))" | Should -Not -Match 'contoso'
            }
        }

        It 'Is the domain after Refresh when the OU is not there anymore' {
            Start-PSGPOManagerWindow -Directory (New-TestOwnDirectory) -OnShown {
                param($Ui)
                $domainTreeView.SelectedItem = Find-TestNode $domainTreeView { param($Node) $Node.Tag -is [GPOToolsSom] -and $Node.Tag.Name -eq 'Lyon' }
                Set-TestCommand -Name 'Get-PSGPODirectory' -Body {
                    [CmdletBinding()] param($Server, $DomainName, $Credential, [switch]$UseSsl, $Port)
                    $Read = New-TestOwnDirectory
                    $null = $Read.Domain.Children.Remove(@($Read.Domain.Children | Where-Object Name -EQ 'Lyon')[0])
                    $Read
                }
                Update-TestConsole
                [object]::ReferenceEquals($domainTreeView.SelectedItem.Tag, $Directory.Domain) | Should -BeTrue
                $directoryTitleTextBlock.Text | Should -Be 'corp.contoso.com'
            }
        }

        It 'Is the same WMI filter, of the domain read, after <What>' -ForEach @(@{ What = 'Refresh' }, @{ What = 'another domain controller' }) {
            Start-PSGPOManagerWindow -Directory (New-TestOwnDirectory) -OnShown {
                param($Ui)
                $domainTreeView.SelectedItem = Find-TestNode $domainTreeView { param($Node) $Node.Tag -is [GPOToolsWmiFilter] }
                if ($What -eq 'Refresh') { Update-TestConsole }
                else { Connect-TestConsole (Get-HMADConnectionBar -Window $Ui.Window) -DomainName 'corp.contoso.com' -Server 'dc2.corp.contoso.com' }
                $domainTreeView.SelectedItem.Tag | Should -BeOfType ([GPOToolsWmiFilter])
                $Directory.WmiFilters.Contains($domainTreeView.SelectedItem.Tag) | Should -BeTrue
            }
        }

        It 'Is the list of a Starter GPO after Refresh, which reads it again' {
            Mock Get-PSGPOStarterGpoData { [pscustomobject]@{ PSTypeName = 'PSGPOTools.StarterGpo'; Id = [guid]::NewGuid(); DisplayName = 'Base'; Type = 'Custom'; Files = @{}; Problem = $null } }
            Start-PSGPOManagerWindow -Directory (New-TestOwnDirectory) -OnShown {
                param($Ui)
                $starterGpos.List = @(Get-PSGPOStarterGpoData -Directory $Directory)
                Update-DirectoryTree -Select $starterGpos.List[0]
                $domainTreeView.SelectedItem.Header | Should -Be 'Base'
                Update-TestConsole
                $domainTreeView.SelectedItem.Tag | Should -Be 'StarterGpos'
            }
        }
    }

    Describe 'The connection of each tool in the window of Start-HMAD' -Skip:$AvaloniaMissing {
        BeforeAll {
            # Shows a page as a click on the navigation bar does, and waits for its console.
            function Open-TestPage {
                param($Ui, [string]$Name)
                & $Ui.ShowPage -Name $Name
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                if ($Ui.State.Page.Error) { throw $Ui.State.Page.Error }
                # The GPO console reads in its worker, which is not for these tests.
                $Operation = Get-TestVariable $Ui.State.Page 'consoleOperation'
                if ($Operation -and $Operation.Worker) { Remove-PSGPOWindowWorker -Worker $Operation.Worker; $Operation.Worker = $null }
                Get-HMADConnectionBar -Window $Ui.Window -Page $Ui.State.Page
            }
            function Get-TestVariable { param($Page, [string]$Name) $Page.Module.SessionState.PSVariable.GetValue($Name) }
            function Select-TestLanguage { param($Ui, [string]$Name) $Ui.hmadLanguageComboBox.SelectedItem = @($Ui.hmadLanguageComboBox.Items | Where-Object Tag -EQ $Name)[0] }
            # The window maximized on a screen of 1366x768 or 1024x768, and its bar. No window is larger
            # than the screen on Windows: 1024x768 on a runner of the CI, whatever is asked for here.
            function Set-TestLowScreen {
                param($Ui, [hashtable]$Bar, [int]$Width = 1366, [switch]$Open)
                $Ui.Window.Width = $Width
                $Ui.Window.Height = 698
                $Bar.Ui.connectionPanel.IsVisible = [bool]$Open
                Invoke-UiLoop -TimeoutMilliseconds 300
            }
            function Get-TestTop { param($Control, $Window) [Avalonia.VisualExtensions]::TranslatePoint($Control, [Avalonia.Point]::new(0, 0), $Window).Y }
            function Get-TestBottom { param($Control, $Window) (Get-TestTop $Control $Window) + $Control.Bounds.Height }
            Mock Get-HMADDnsPartitionAdvice { }
            Mock Set-PSGPOUserSetting { }
        }
        BeforeEach { Set-TestDirectoryCommand }
        AfterEach { Restore-TestCommand; Use-OADUCDomainConfiguration -Directory $null; Use-PSGPODomainConfiguration -Directory $null }

        It 'Keeps two tools on two domains: each shows its own, and writes in its own, with its configuration and its audit log' {
            $script:TestLogs = Join-Path $TestDrive 'logs'
            $null = New-Item -ItemType Directory -Path $script:TestLogs
            Start-HMADWindow -View 'Editor' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $null = Open-TestPage $Ui 'Editor'
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.contoso.com - dc1.corp.contoso.com (PDC emulator)'
                $Ui.Window.Title | Should -Be 'HMAD - corp.contoso.com - dc1.corp.contoso.com (PDC emulator)'

                # Opened from a tool, on its connection; then on another domain.
                $Bar = Open-TestPage $Ui 'Sites'
                $script:TestAsked[-1].DomainName | Should -Be 'corp.contoso.com'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com' -Server 'dc2.corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeNullOrEmpty
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.fabrikam.com - dc2.corp.fabrikam.com'
                $Ui.Window.Title | Should -Be 'HMAD - corp.fabrikam.com - dc2.corp.fabrikam.com'
                Get-TestConfigurationInUse OADUC | Should -Be "$script:TestLogs/corp.fabrikam.com"

                # The first one is where it was, and its configuration is in use again.
                $null = Open-TestPage $Ui 'Editor'
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.contoso.com - dc1.corp.contoso.com (PDC emulator)'
                Get-TestConfigurationInUse OADUC | Should -Be "$script:TestLogs/corp.contoso.com"
                $Directories = @{ contoso = (Get-TestVariable $Ui.State.Pages.Editor 'editor').Directory; fabrikam = (Get-TestVariable $Ui.State.Pages.Sites 'sites').Directory }
                foreach ($Name in 'fabrikam', 'contoso', 'fabrikam') {
                    $Dn = "CN=Sites,CN=Configuration,DC=corp,DC=$Name,DC=com"
                    $Directories[$Name].DomainName | Should -Be "corp.$Name.com"
                    $Directories[$Name].ChangeEntries('SetAttributes', $Dn, 'sitesContainer', 'Sites', [hashtable[]]@(New-OADUCEntryChange -Kind Modify -DistinguishedName $Dn -Replace @{ description = "changed in $Name" }), [ordered]@{})
                }
                foreach ($Name in 'contoso', 'fabrikam') {
                    $Log = "$(Get-ChildItem -LiteralPath "$script:TestLogs/corp.$Name.com" -Recurse -File -Filter '*.jsonl' | Get-Content -Raw)"
                    $Log | Should -Match "CN=Configuration,DC=corp,DC=$Name,DC=com"
                    $Log | Should -Not -Match "DC=corp,DC=$(if ($Name -eq 'contoso') { 'fabrikam' } else { 'contoso' }),DC=com"
                }

                # A tool opened now starts on the connection of the tool shown: its domain controller too.
                $null = Open-TestPage $Ui 'Sites'
                $script:TestAsked.Clear()
                $Bar = Open-TestPage $Ui 'Delegation'
                $script:TestAsked[0].Server | Should -Be 'dc2.corp.fabrikam.com'
                $script:TestAsked[0].DomainName | Should -Be 'corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.fabrikam.com - dc2.corp.fabrikam.com'
            }
        }

        It 'Changes the domain of the GPO console without opening it again' {
            Mock Get-PSGPOAdmxStartSource { @{ Path = (Join-Path $PSScriptRoot '..' '..' 'sources' 'PolicyDefinitions'); UICulture = 'en-US'; CentralStore = @(); StoreProblem = $null } }
            Start-HMADWindow -View 'GpoManager' -OnShown {
                param($Ui)
                $Bar = Open-TestPage $Ui 'GpoManager'
                $Module = $Ui.State.Page.Module
                $Ui.hmadDomainTextBlock.Text | Should -Be 'No domain: the sample directory'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionMessageTextBlock.Text | Should -BeNullOrEmpty
                [object]::ReferenceEquals($Ui.State.Page.Module, $Module) | Should -BeTrue
                $Shown = Get-TestVariable $Ui.State.Page 'Directory'
                $Shown.DomainName | Should -Be 'corp.fabrikam.com'
                @((Get-TestVariable $Ui.State.Page 'domainTreeView').ItemsSource)[0].Header | Should -Be 'corp.fabrikam.com'
                (Get-TestVariable $Ui.State.Page 'demoBanner').IsVisible | Should -BeFalse
                (Get-TestVariable $Ui.State.Page 'refreshButton').IsVisible | Should -BeTrue
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
                Get-TestConfigurationInUse PSGPO | Should -Be '/logs/corp.fabrikam.com'
                # The accounts suggested while typing are those of the domain shown.
                foreach ($Box in (Get-TestVariable $Ui.State.Page 'accountBoxes').Name) { [object]::ReferenceEquals($Box.Tag.Directory, $Shown) | Should -BeTrue }

                # Refresh: the same object, the same domain controller.
                $Before = $script:TestAsked.Count
                Invoke-Click (Get-TestVariable $Ui.State.Page 'refreshButton')
                Invoke-UiLoop -Until { $script:TestAsked.Count -gt $Before -and -not (Get-TestVariable $Ui.State.Page 'consoleOperation').Running }
                $script:TestAsked[-1].Server | Should -Be 'dc1.corp.fabrikam.com'
                [object]::ReferenceEquals((Get-TestVariable $Ui.State.Page 'Directory'), $Shown) | Should -BeTrue
            }
        }

        It 'Shows the domain controller of no other tool in the status bar of one that has none: <Page>' -ForEach @(
            @{ Page = 'WmiFilter' }, @{ Page = 'PolicyAnalyzer' }, @{ Page = 'DirectoryAudit' }, @{ Page = 'GpoAudit' }
        ) {
            Start-HMADWindow -View 'Users' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $null = Open-TestPage $Ui 'Users'
                "$($Ui.hmadStatusList.ItemsSource.Text)" | Should -Match 'DC dc1\.corp\.contoso\.com'
                Connect-TestConsole (Open-TestPage $Ui $Page) -DomainName 'corp.fabrikam.com'
                "$($Ui.hmadStatusList.ItemsSource.Text)" | Should -Not -Match 'contoso'
                Invoke-UiLoop -TimeoutMilliseconds 100
                $Drawn = @([Avalonia.VisualTree.VisualExtensions]::GetVisualDescendants($Ui.hmadStatusList) | Where-Object { $_ -is [Avalonia.Controls.TextBlock] } | ForEach-Object { $_.Text })
                $Drawn.Count | Should -Be 4 -Because 'the computer, its addresses, its domain and the version of HMAD stay'
                $Drawn | Should -Not -Contain $null
                $null = Open-TestPage $Ui 'Users'
                "$($Ui.hmadStatusList.ItemsSource.Text)" | Should -Match 'DC dc1\.corp\.contoso\.com'
            }
        }

        It 'Opens the window again in another language on the tool shown and its connection' {
            $script:Seen = [System.Collections.Generic.List[string]]::new()
            Start-HMADWindow -View 'Sites' -DomainParameters @{ Server = 'dc1.corp.contoso.com' } -OnShown {
                param($Ui)
                $Bar = Open-TestPage $Ui $Ui.State.Page.Name
                if ($script:Seen.Count -eq 0) { Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com' -Server 'dc2.corp.fabrikam.com' }
                $script:Seen.Add("$($Ui.State.Language) $($Ui.State.Page.Name) $($Bar.Ui.connectionTextBlock.Text) $($Bar.Ui.connectionChangeButton.Content)")
                if ($script:Seen.Count -eq 1) {
                    Select-TestLanguage $Ui 'fr-FR'
                    Invoke-Click $Ui.hmadLanguageNowButton
                }
            }
            $script:Seen | Should -Be @('en-US Sites corp.fabrikam.com - dc2.corp.fabrikam.com Change...', 'fr-FR Sites corp.fabrikam.com - dc2.corp.fabrikam.com Modifier...')
        }

        It 'Advises on the DNS partitions of the domain shown only, each one read once' {
            Mock Get-HMADDnsPartitionAdvice { if ($DomainParameters.DomainName -eq 'corp.fabrikam.com') { @{ DomainName = 'corp.fabrikam.com'; Partitions = @('DomainDnsZones'); Command = 'Repair-OADUCDnsPartition -Server dc1.corp.fabrikam.com' } } }
            Start-HMADWindow -View 'Sites' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $null = Open-TestPage $Ui 'Sites'
                $Ui.hmadDnsBanner.IsVisible | Should -BeFalse
                $Bar = Open-TestPage $Ui 'Delegation'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                Invoke-UiLoop -Until { $Ui.hmadDnsBanner.IsVisible }
                $Ui.hmadDnsBanner.IsVisible | Should -BeTrue
                $Ui.hmadDnsTextBlock.Text | Should -BeLike '*corp.fabrikam.com (DomainDnsZones)*'
                $null = Open-TestPage $Ui 'Sites'
                $Ui.hmadDnsBanner.IsVisible | Should -BeFalse
                $null = Open-TestPage $Ui 'Delegation'
                $Ui.hmadDnsBanner.IsVisible | Should -BeTrue
                Invoke-Click $Ui.hmadDnsLaterButton
                $null = Open-TestPage $Ui 'Sites'
                $null = Open-TestPage $Ui 'Delegation'
                $Ui.hmadDnsBanner.IsVisible | Should -BeFalse -Because 'Later is for this domain, until HMAD is closed'
            }
            Should -Invoke Get-HMADDnsPartitionAdvice -Times 2 -Exactly
        }

        It 'Refuses for the windows a tool opened, not for those of another one' {
            Start-HMADWindow -View 'Sites' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                $Sites = Open-TestPage $Ui 'Sites'
                $Opened = [Avalonia.Controls.Window]::new()
                $Opened.Title = 'Paris Properties'
                $Opened.Show($Ui.Window)
                Connect-TestConsole $Sites -DomainName 'corp.fabrikam.com'
                $Sites.Ui.connectionMessageTextBlock.Text | Should -Be 'Close the windows opened from this tool first: Paris Properties.'
                $Bar = Open-TestPage $Ui 'Delegation'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                $Bar.Ui.connectionTextBlock.Text | Should -BeLike 'corp.fabrikam.com - *'
                $null = Open-TestPage $Ui 'Sites'
                Connect-TestConsole $Sites -DomainName 'corp.fabrikam.com'
                $Sites.Ui.connectionMessageTextBlock.Text | Should -BeLike 'Close the windows*'
                $Opened.Close()
                Connect-TestConsole $Sites -DomainName 'corp.fabrikam.com'
                $Sites.Ui.connectionTextBlock.Text | Should -BeLike 'corp.fabrikam.com - *'
            }
        }

        It 'Runs the commands of the forms of the domain it was started on, not of one chosen in the bar' {
            $script:HMADFormCommandMode = 'Always'
            try {
                Start-HMADWindow -View 'Users' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                    param($Ui)
                    $Bar = Open-TestPage $Ui 'Users'
                    Test-HMADFormCommandAllowed -Directory (& $Bar.Contract.Directory) | Should -BeTrue
                    Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                    (& $Bar.Contract.Directory).DomainName | Should -Be 'corp.fabrikam.com'
                    Test-HMADFormCommandAllowed -Directory (& $Bar.Contract.Directory) | Should -BeFalse
                    Connect-TestConsole $Bar -DomainName 'corp.contoso.com'
                    Test-HMADFormCommandAllowed -Directory (& $Bar.Contract.Directory) | Should -BeTrue
                }
            } finally { $script:HMADFormCommandMode = 'Auto'; $script:HMADFormCommandStart = $null }
        }

        It 'Keeps the domain it was started on from the tool that read it, when a tool that read none is connected first' {
            $script:HMADFormCommandMode = 'Always'
            try {
                Start-HMADWindow -View 'Users' -DomainParameters @{ Server = 'dc1.corp.contoso.com' } -OnShown {
                    param($Ui)
                    $Users = Open-TestPage $Ui 'Users'
                    $Analyzer = Open-TestPage $Ui 'PolicyAnalyzer'
                    & $Analyzer.Contract.Directory | Should -BeNullOrEmpty
                    Connect-TestConsole $Analyzer -DomainName 'corp.fabrikam.com'
                    $script:HMADFormCommandStart.DomainName | Should -Be 'corp.contoso.com'
                    Test-HMADFormCommandAllowed -Directory (& $Users.Contract.Directory) | Should -BeTrue
                }
            } finally { $script:HMADFormCommandMode = 'Auto'; $script:HMADFormCommandStart = $null }
        }

        It 'Gives the bar to a tool that did not open, which opens on the domain chosen there' {
            $script:Sites = ${function:Show-OADUCSitesAndServices}
            Mock Show-OADUCSitesAndServices { if ($Server -or $DomainName -eq 'corp.contoso.com') { throw 'No domain controller answers.' }; & $script:Sites @PesterBoundParameters }
            Mock Write-PSGPOLogEntry { }
            Start-HMADWindow -View 'Sites' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.State | Should -Be 'New'
                $Bar = Get-HMADConnectionBar -Window $Ui.Window -Page $Ui.State.Page
                $Bar.Ui.connectionBar.IsVisible | Should -BeTrue
                $Bar.Ui.connectionTextBlock.Text | Should -Be 'corp.contoso.com'
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.contoso.com'
                Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.State | Should -Be 'Open'
                $Ui.hmadDomainTextBlock.Text | Should -Be 'corp.fabrikam.com - dc1.corp.fabrikam.com (PDC emulator)'
            }
        }

        It 'Leaves its room to the Policy Analyzer on a low screen <Width> wide, the bar <State>' -ForEach @(
            @{ Width = 1366; State = 'closed' }, @{ Width = 1366; State = 'open' }, @{ Width = 1024; State = 'closed' }, @{ Width = 1024; State = 'open' }
        ) {
            $Folder = Join-Path $TestDrive 'sets'
            $null = New-Item -ItemType Directory -Path $Folder -Force
            foreach ($Number in 1..4) { Copy-Item (Join-Path $PSScriptRoot 'Fixtures' 'PolicyRules' 'gpo2policyrules.PolicyRules') (Join-Path $Folder "Set $Number.PolicyRules") }
            Start-HMADWindow -View 'PolicyAnalyzer' -Language 'fr-FR' -OnShown {
                param($Ui)
                $Bar = Open-TestPage $Ui 'PolicyAnalyzer'
                $Scope = $Ui.State.Page.Scope
                Set-TestLowScreen $Ui $Bar -Width $Width -Open:($State -eq 'open')
                $List = $Scope.Find('analyzerSetsList')
                $Scope.Find('analyzerFolderTextBox').Text = $Folder
                Invoke-Click $Scope.Find('analyzerFolderReadButton')
                $List.ItemCount | Should -Be 4
                $Scope.Find('analyzerGposList').ItemsSource = [object[]]@(1..30 | ForEach-Object { [GPOToolsGpo]@{ DisplayName = "GPO $_" } })
                Invoke-UiLoop -TimeoutMilliseconds 200
                $List.Bounds.Height | Should -BeGreaterThan 100 -Because 'two sets are seen'
                (Get-TestBottom $Scope.Find('analyzerCompareButton') $Ui.Window) | Should -BeLessOrEqual (Get-TestTop $Ui.hmadStatusList $Ui.Window)

                # The form of the GPOs: what it asks scrolls, its buttons stay.
                $Scope.Find('analyzerGposPanel').IsVisible = $true
                Invoke-UiLoop -TimeoutMilliseconds 200
                (Get-TestBottom $Scope.Find('analyzerGposConfirmButton') $Ui.Window) | Should -BeLessOrEqual (Get-TestTop $Ui.hmadStatusList $Ui.Window)
            }
        }

        It 'Leaves its room to the WMI Filter Creator on a low screen <Width> wide, the bar <State>' -ForEach @(
            @{ Width = 1366; State = 'closed' }, @{ Width = 1366; State = 'open' }, @{ Width = 1024; State = 'closed' }, @{ Width = 1024; State = 'open' }
        ) {
            Start-HMADWindow -View 'WmiFilter' -Language 'fr-FR' -OnShown {
                param($Ui)
                $Bar = Open-TestPage $Ui 'WmiFilter'
                $Scope = $Ui.State.Page.Scope
                $List = $Scope.Find('templatesList')
                # One that asks for two values.
                $List.SelectedItem = @($List.ItemsSource | Where-Object { @($_.Template.Parameters).Count -gt 1 })[0]
                Set-TestLowScreen $Ui $Bar -Width $Width -Open:($State -eq 'open')
                $List.Bounds.Height | Should -BeGreaterThan 60 -Because 'a query is seen'
                (Get-TestTop $List $Ui.Window) | Should -BeGreaterOrEqual (Get-TestBottom $Scope.Find('templateSearchTextBox') $Ui.Window)
                (Get-TestTop $Scope.Find('templateBorder') $Ui.Window) | Should -BeGreaterOrEqual (Get-TestBottom $List $Ui.Window)
                (Get-TestBottom $Scope.Find('addTemplateButton') $Ui.Window) | Should -BeLessOrEqual (Get-TestTop $Ui.hmadStatusList $Ui.Window)
            }
        }

        It 'Leaves nothing in memory of a window closed while its bar was open' {
            $script:TestClosed = [System.Collections.Generic.List[hashtable]]::new()
            foreach ($Number in 1..3) {
                Start-HMADWindow -View 'Sites' -DomainParameters @{ DomainName = 'corp.contoso.com' } -OnShown {
                    param($Ui)
                    $Bar = Open-TestPage $Ui 'Sites'
                    Connect-TestConsole $Bar -DomainName 'corp.fabrikam.com'
                    Invoke-Click $Bar.Ui.connectionChangeButton
                    $script:TestClosed.Add(@{ Window = [System.WeakReference]::new($Ui.Window); Page = [System.WeakReference]::new($Ui.State.Page.Module); Directory = [System.WeakReference]::new((& $Bar.Contract.Directory)) })
                }
            }
            # The first one: PowerShell itself can hold the last one until its next command.
            $First = $script:TestClosed[0]
            for ($Attempt = 0; $Attempt -lt 20 -and @($First.Values | Where-Object IsAlive).Count; $Attempt++) {
                [GC]::Collect()
                [GC]::WaitForPendingFinalizers()
                Start-Sleep -Milliseconds 50
            }
            foreach ($Name in 'Window', 'Page', 'Directory') { $First[$Name].IsAlive | Should -BeFalse -Because "$Name of a window closed" }
        }
    }
}
