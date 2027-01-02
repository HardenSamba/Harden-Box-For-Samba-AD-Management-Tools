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
    # domain, the text under the title without it.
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
    }
    Describe 'Another domain in place of the one shown: <Console>' -ForEach $Consoles -Skip:$AvaloniaMissing {
        BeforeEach { Set-TestDirectoryCommand }
        AfterEach { Restore-TestCommand; Use-OADUCDomainConfiguration -Directory $null; Use-PSGPODomainConfiguration -Directory $null }

        It 'Is connected from the sample directory, then to another domain controller, where Refresh stays' {
            $Sample = if ($Side -eq 'PSGPO') { Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json') } else { Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json') }
            $Sample.IsDemonstration = $true
            & $Start -Directory $Sample -OnShown {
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
            if ((Get-Command $Start).Parameters.ContainsKey('DirectoryError')) { $Given.DirectoryError = $script:TestProblem }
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
            $Given = @{ Directory = New-TestConsoleDirectory $Side }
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
                Start-OADUCUsersWindow -Directory (New-TestMemoryDirectory) -OnShown {
                    param($Ui)
                    $Bar = Get-HMADConnectionBar -Window $Ui.Window
                    # As its user has it: in the worker of the bar.
                    $Bar.Inline = $false
                    $console.Directory.Port = $Port
                    $console.Directory.UseSsl = $true
                    Open-HMADConnectionBar -Bar $Bar
                    $Bar.Worker | Should -Not -BeNullOrEmpty
                    $Bar.Ui.connectionDomainTextBox.Text = ''
                    $Bar.Ui.connectionServerComboBox.SelectedIndex = @($Bar.Ui.connectionServerComboBox.ItemsSource).Count - 1
                    $Bar.Ui.connectionServerTextBox.Text = 'localhost'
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
                    $console.Directory.DomainName | Should -Be 'corp.contoso.com'
                }
            } finally { $Listener.Stop() }
        }
    }
}
