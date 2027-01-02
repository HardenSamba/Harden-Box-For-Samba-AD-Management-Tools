#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# GUI tests of the one window of HMAD (Start-HMAD), on the sample directories: each test opens the
# real window (-OnShown of Start-HMADWindow), drives it, then the window closes. Skipped when the
# Avalonia runtime is not installed.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Rid = Get-PSGPOAvaloniaRid
    $AvaloniaMissing = -not (Get-PSGPOAvaloniaPath -Rid $Rid)

    BeforeAll {
        # Runs the Avalonia loop until $Until is true or the timeout.
        function Invoke-UiLoop {
            param([scriptblock]$Until = { $false }, [int]$TimeoutMilliseconds = 30000)
            $Frame = [Avalonia.Threading.DispatcherFrame]::new()
            $Timer = [Avalonia.Threading.DispatcherTimer]::new()
            $Timer.Interval = [TimeSpan]::FromMilliseconds(20)
            $Deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
            $Timer.Add_Tick({
                    if ((& $Until) -or [DateTime]::UtcNow -gt $Deadline) {
                        $Timer.Stop()
                        $Frame.Continue = $false
                    }
                }.GetNewClosure())
            $Timer.Start()
            Restore-HMADDispatcherTimer
            [Avalonia.Threading.Dispatcher]::UIThread.PushFrame($Frame)
        }

        function Invoke-Click {
            param($Control)
            $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.Button]::ClickEvent))
        }

        function Send-Key {
            param($Control, [Avalonia.Input.Key]$Key, [Avalonia.Input.KeyModifiers]$Modifiers = 'None')
            $KeyEvent = [Avalonia.Input.KeyEventArgs]::new()
            $KeyEvent.RoutedEvent = [Avalonia.Input.InputElement]::KeyDownEvent
            $KeyEvent.Key = $Key
            $KeyEvent.KeyModifiers = $Modifiers
            $KeyEvent.Source = $Control
            $Control.RaiseEvent($KeyEvent)
        }

        # Shows a page as a click on the navigation bar does, and waits for its console.
        function Open-Page {
            param($Ui, [string]$Name)
            & $Ui.ShowPage -Name $Name
            Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
            $Ui.State.Page
        }

        # A language chosen in the header, and the item shown.
        function Select-Language {
            param($Ui, [string]$Name)
            $Ui.hmadLanguageComboBox.SelectedItem = @($Ui.hmadLanguageComboBox.Items | Where-Object Tag -EQ $Name)[0]
        }

        # A variable of the console of a page, as its handlers find it.
        function Get-PageVariable {
            param($Page, [string]$Name)
            $Page.Module.SessionState.PSVariable.GetValue($Name)
        }

        # A window that opened, on a screen that can be smaller than it asks.
        function Assert-TestWindowInScreen {
            param($Window)
            Invoke-UiLoop -TimeoutMilliseconds 200
            $Screen = $Window.Screens.ScreenFromWindow($Window)
            $Area = $Screen.WorkingArea
            $Window.ClientSize.Width * $Screen.Scaling | Should -BeLessOrEqual $Area.Width
            $Window.ClientSize.Height * $Screen.Scaling | Should -BeLessThan $Area.Height -Because 'its title bar has its room'
            $Window.Position.Y | Should -BeGreaterOrEqual $Area.Y -Because 'its title bar is seen'
        }

        # No domain: the consoles open on the samples, nothing is read from a real one.
        $script:TestPlatform = Get-PSGPOPlatform
        $script:TestPlatform.DomainName = ''
        $script:TestDirectoryPlatform = Get-OADUCPlatform
        $script:TestDirectoryPlatform.DomainName = ''
        Mock Get-PSGPOPlatform { $script:TestPlatform }
        Mock Get-OADUCPlatform { $script:TestDirectoryPlatform }
        # The pages do not see a mock of Get-OADUCDirectory (they have their own copy of the functions of
        # the module), but it finds this one.
        Mock New-OADUCLdapConnection { throw 'No domain is read by these tests.' }
        Mock Get-PSGPOAdmxStartSource { @{ Path = (Join-Path $PSScriptRoot 'NoAdmx'); UICulture = 'en-US'; CentralStore = @(); StoreProblem = $null } }
    }

    Describe 'Window of Start-HMAD' -Skip:$AvaloniaMissing {
        It 'Has a tool for each console of HGPM and OADUC' {
            $Pages = @(Get-HMADTool | ForEach-Object { $_.Pages })
            foreach ($Command in (Get-Module HMAD).ExportedFunctions.Values | Where-Object Name -Like 'Show-*') {
                if ($Command.Name -eq 'Show-PSOManagerAvalonia') { continue } # the password policies: the console of OADUC
                $Pages.Command | Should -Contain $Command.Name
            }
            foreach ($Page in $Pages) { Get-Command -Name $Page.Command -Module HMAD -ErrorAction Ignore | Should -Not -BeNullOrEmpty -Because $Page.Command }
            @($Pages.Name | Sort-Object -Unique).Count | Should -Be $Pages.Count
        }

        It 'Opens every tool in the window, without another window, each with its own variables' {
            Start-HMADWindow -OnShown {
                param($Ui)
                $Names = @(Get-HMADTool | ForEach-Object { $_.Pages.Name })
                foreach ($Name in $Names) {
                    $Page = Open-Page $Ui $Name
                    if ($Page.Error) { throw $Page.Error }
                    $Page.Name | Should -Be $Name
                    $Page.State | Should -Be 'Open' -Because $Name
                    @($Ui.State.Pages.Values | Where-Object { $_.Container.IsVisible }).Name | Should -Be $Name -Because 'the page shown is alone'
                    # What the window has once for all.
                    foreach ($Hidden in 'logoImage', 'themeToggleButton', 'statusBar') {
                        $Control = $Page.Scope.Find($Hidden)
                        if ($Control) { $Control.IsVisible | Should -BeFalse -Because "$Hidden of $Name" }
                    }
                }
                @($Ui.State.Pages.Values.Module | Select-Object -Unique).Count | Should -Be $Names.Count
                # The same name in two consoles: two variables.
                [object]::ReferenceEquals((Get-PageVariable $Ui.State.Pages.GpoManager 'subtitleTextBlock'), (Get-PageVariable $Ui.State.Pages.Users 'subtitleTextBlock')) | Should -BeFalse
                Get-Variable -Name 'subtitleTextBlock' -ErrorAction Ignore | Should -BeNullOrEmpty -Because 'nothing of a console is in the window'
            }
            $script:HMADHost | Should -BeNullOrEmpty
        }

        It 'Runs the timers of a window opened by a block that waited for the input: <_>' -ForEach 'Invoke-PSGPOWindowLoop', 'Invoke-OADUCWindowLoop' {
            Initialize-PSGPOAvaloniaRuntime
            $Loop = $_
            $Dispatcher = [Avalonia.Threading.Dispatcher]::UIThread
            $Flags = [System.Reflection.BindingFlags]'Instance, NonPublic'
            $Seen = @{ Opened = $false; Ticks = 0 }
            $Window = [Avalonia.Controls.Window]::new()
            # Due before any timer the window starts: nothing in the loop changes the timer due first. Not
            # $Timer: its block would find the one of Invoke-UiLoop.
            $Ticking = [Avalonia.Threading.DispatcherTimer]::new()
            $Ticking.Interval = [TimeSpan]::FromMilliseconds(100)
            $Ticking.Add_Tick({ $Seen.Ticks++; if ($Seen.Ticks -eq 3) { $Ticking.Stop(); $Window.Close() } })
            # Another thread wakes the loop after 5 s: with its timers lost, it would never end.
            $Rescue = [Avalonia.Threading.DispatcherTimer]::new()
            $Rescue.Interval = [TimeSpan]::FromMilliseconds(1)
            $Late = [System.Threading.CancellationTokenSource]::new()
            $null = $Late.Token.Register([System.Action][System.Delegate]::CreateDelegate([System.Action], $Rescue, 'Start'))
            try {
                $Window.Show()
                Invoke-UiLoop -TimeoutMilliseconds 500
                # Above the input: run at once, whatever waits (on Windows, the message of Post itself).
                $Dispatcher.Post([System.Action] { $Seen.Opened = $true; if ($Window.IsVisible) { & $Loop -Window $Window } }, [Avalonia.Threading.DispatcherPriority]::Normal)
                $Ticking.Start()
                $Late.CancelAfter(5000)
                $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                # What Avalonia does for the blocks that waited for the input.
                $Dispatcher.GetType().GetField('_dueTimeForBackgroundProcessing', $Flags).SetValue($Dispatcher, [long]0)
                $Dispatcher.GetType().GetMethod('OnOSTimer', $Flags).Invoke($Dispatcher, $null)
                $Seen.Opened | Should -BeTrue
                $Seen.Ticks | Should -Be 3
                $Clock.ElapsedMilliseconds | Should -BeLessThan 4000 -Because 'the timers wake the loop up, not the mouse'
            } finally {
                $Ticking.Stop()
                $Late.Dispose()
                $Rescue.Stop()
                if ($Window.IsVisible) { $Window.Close() }
            }
        }

        It 'Keeps a tool as it was left, and gives the keys to the tool shown only' {
            Start-HMADWindow -View 'Users' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Users = $Ui.State.Page
                (Get-PageVariable $Users 'searchTextBox').Text = 'Paris'
                $Delegation = Open-Page $Ui 'Delegation'
                $Ui.hmadToolList.SelectedItem.Tag | Should -Be 'Delegation'

                # F5 with nothing of the page focused: the delegation reads its domain again, not the users.
                $Before = (Get-PageVariable $Users 'console').Directory
                $null = $Ui.hmadToolList.Focus()
                Send-Key $Ui.hmadToolList 'F5'
                [object]::ReferenceEquals((Get-PageVariable $Users 'console').Directory, $Before) | Should -BeTrue

                # The navigation bar brings the users back, with the search typed.
                $Ui.hmadToolList.SelectedItem = @($Ui.hmadToolList.Items | Where-Object Tag -EQ 'Users')[0]
                [object]::ReferenceEquals($Ui.State.Page, $Users) | Should -BeTrue
                (Get-PageVariable $Users 'searchTextBox').Text | Should -Be 'Paris'
                $Users.Container.IsVisible | Should -BeTrue
                $Delegation.Container.IsVisible | Should -BeFalse

                # Ctrl+5: the fifth tool.
                Send-Key $Ui.Window 'D5' 'Control'
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.Name | Should -Be 'Dns'
            }
        }

        It 'Shows the pages of a tool that has several, and the last one seen when it is chosen again' {
            Start-HMADWindow -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.hmadPageBar.IsVisible | Should -BeTrue
                @($Ui.hmadPagePanel.Children).Tag | Should -Be @('GpoManager', 'WmiFilter', 'PolicyAnalyzer')
                Invoke-Click @($Ui.hmadPagePanel.Children)[1]
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.Name | Should -Be 'WmiFilter'
                @($Ui.hmadPagePanel.Children | Where-Object { $_.Classes.Contains('active') }).Tag | Should -Be 'WmiFilter'
                $null = Open-Page $Ui 'Sites'
                $Ui.hmadPageBar.IsVisible | Should -BeFalse
                $null = Open-Page $Ui 'Gpo'
                $Ui.State.Page.Name | Should -Be 'WmiFilter'
            }
        }

        It 'Has the status bar of the tool shown' {
            Start-HMADWindow -View 'Users' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $List = Get-PageVariable $Ui.State.Page 'statusBarList'
                @($Ui.hmadStatusList.ItemsSource).Text | Should -Be @($List.ItemsSource).Text
                @($Ui.hmadStatusList.ItemsSource).Text | Should -Contain "HMAD $(Get-PSGPOEditionVersion)"
                $List.ItemsSource = @(@($List.ItemsSource)[0])
                @($Ui.hmadStatusList.ItemsSource).Count | Should -Be 1 -Because 'it follows the console'
            }
        }

        It 'Says why a tool did not open, and tries again' {
            $script:TestOpenings = 0
            $script:TestDnsManager = ${function:Show-OADUCDnsManager}
            Mock Show-OADUCDnsManager { $script:TestOpenings++; if ($script:TestOpenings -eq 1) { throw 'The server is not operational.' }; & $script:TestDnsManager }
            Start-HMADWindow -View 'Dns' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Panel = $Ui.State.Page.Container.Child
                @($Panel.Children)[1].Text | Should -Be 'The server is not operational.'
                $Ui.hmadToolList.IsEnabled | Should -BeTrue -Because 'the other tools go on'
                Invoke-Click @($Panel.Children)[2]
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.State | Should -Be 'Open'
            }
        }

        It 'Says what a tool that opens nothing said, in the language of the window' {
            Mock Show-GPOManagerAvalonia {
                Write-Warning 'The domain could not be read: the ticket has expired.'
                Write-Warning 'No ADMX file loaded: the console is not opened. Choose a PolicyDefinitions folder, give -PolicyDefinitions, or install the ADMX files of Windows with Install-PSGPOAdmx (from the package of Microsoft).'
            }
            Start-HMADWindow -View 'Gpo' -Language 'fr-FR' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Text = @($Ui.State.Page.Container.Child.Children)[1].Text
                $Text | Should -BeLike 'The domain could not be read: the ticket has expired.*Aucun fichier ADMX charg* : la console n''est pas ouverte*'
            }
        }

        It 'Changes the theme of the window, of its tools and of the windows they open, and keeps it' {
            try {
                Start-HMADWindow -View 'Users' -OnShown {
                    param($Ui)
                    Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                    $Before = $Ui.Window.RequestedThemeVariant
                    Invoke-Click $Ui.hmadThemeButton
                    $Ui.Window.RequestedThemeVariant | Should -Not -Be $Before
                    (Get-PSGPOUserSetting).Theme | Should -Be "$($Ui.Window.RequestedThemeVariant)"
                    foreach ($Register in 'Register-PSGPOThemeWindow', 'Register-OADUCThemeWindow') {
                        $Other = [Avalonia.Controls.Window]::new()
                        & $Register -Window $Other
                        $Other.RequestedThemeVariant | Should -Be $Ui.Window.RequestedThemeVariant
                        $Other.Close()
                    }
                }
            } finally {
                $script:PSGPOThemeDark = $null
                Set-PSGPOUserSetting -Values @{ Theme = $null } -Confirm:$false
            }
        }

        It 'Follows the theme chosen in another process' {
            try {
                Set-PSGPOUserSetting -Values @{ Theme = 'Light' } -Confirm:$false
                $script:PSGPOThemeDark = $null
                Start-HMADWindow -View 'Users' -OnShown {
                    param($Ui)
                    "$($Ui.Window.RequestedThemeVariant)" | Should -Be 'Light'
                    Start-Sleep -Milliseconds 50
                    $Settings = Get-PSGPOUserSetting
                    $Settings.Theme = 'Dark'
                    $Settings | ConvertTo-Json | Set-Content -LiteralPath (Get-PSGPOUserSettingPath) -Encoding utf8
                    Invoke-UiLoop -Until { "$($Ui.Window.RequestedThemeVariant)" -eq 'Dark' } -TimeoutMilliseconds 5000
                    "$($Ui.Window.RequestedThemeVariant)" | Should -Be 'Dark'
                }
            } finally {
                $script:PSGPOThemeDark = $null
                Set-PSGPOUserSetting -Values @{ Theme = $null } -Confirm:$false
            }
        }

        It 'Changes the language of every tool: the window again, on the same tool, and kept for the next time' {
            $script:TestSeen = [System.Collections.Generic.List[hashtable]]::new()
            try {
                Start-HMADWindow -View 'Passwords' -OnShown {
                    param($Ui)
                    Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                    $script:TestSeen.Add(@{ Page = $Ui.State.Page.Name; Language = $Ui.State.Language; Tool = @(Get-HMADTool)[2].Title; Tab = (Get-OADUCText 'Password Settings') })
                    if ($script:TestSeen.Count -gt 1) { return }
                    Select-Language $Ui 'fr-FR'
                    # The tool open is closed: asked first.
                    $Ui.hmadLanguagePanel.IsVisible | Should -BeTrue
                    $Ui.Window.IsVisible | Should -BeTrue
                    Invoke-Click $Ui.hmadLanguageNowButton
                    $Ui.Window.IsVisible | Should -BeFalse
                }
                $script:TestSeen.Count | Should -Be 2
                $script:TestSeen[1].Page | Should -Be 'Passwords'
                $script:TestSeen[0].Tool | Should -Be 'Passwords'
                $script:TestSeen[1].Tool | Should -Be 'Mots de passe'
                $script:TestSeen[1].Tab | Should -Not -Be $script:TestSeen[0].Tab -Because 'the consoles of the directory change too'
                (Get-PSGPOUserSetting).Language | Should -Be 'fr-FR'
            } finally {
                Set-PSGPOUserSetting -Values @{ Language = $null } -Confirm:$false
                $null = Set-OADUCLanguage -Language 'en-US'
            }
        }

        It 'Keeps what is typed in the tools when the change of language waits for the next start, or is cancelled' {
            try {
                Start-HMADWindow -View 'WmiFilter' -Language 'en-US' -OnShown {
                    param($Ui)
                    Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                    $Name = (Get-PageVariable $Ui.State.Page 'ui').filterNameTextBox
                    $Name.Text = 'Not saved'
                    Select-Language $Ui 'fr-FR'
                    Send-Key $Ui.Window 'D5' 'Control'
                    $Ui.State.Page.Name | Should -Be 'WmiFilter' -Because 'the question comes first'
                    Send-Key $Ui.Window 'Escape'
                    $Ui.hmadLanguagePanel.IsVisible | Should -BeFalse
                    $Ui.hmadLanguageComboBox.SelectedItem.Tag | Should -Be 'en-US'
                    (Get-PSGPOUserSetting).Language | Should -BeNullOrEmpty
                    Select-Language $Ui 'fr-FR'
                    Invoke-Click $Ui.hmadLanguageLaterButton
                    $Ui.Window.IsVisible | Should -BeTrue
                    $Ui.hmadLanguageComboBox.SelectedItem.Tag | Should -Be 'en-US' -Because 'it is the language shown'
                    (Get-PSGPOUserSetting).Language | Should -Be 'fr-FR'
                    $Name.Text | Should -Be 'Not saved'
                }
            } finally {
                Set-PSGPOUserSetting -Values @{ Language = $null } -Confirm:$false
            }
        }

        It 'Opens each tool once when two shortcuts come one after the other' {
            Start-HMADWindow -View 'Audit' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                Send-Key $Ui.Window 'D5' 'Control'
                Send-Key $Ui.Window 'D7' 'Control'
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.Name | Should -Be 'Dns' -Because 'one tool opens at a time'
                $Ui.State.Page.State | Should -Be 'Open'
                $Ui.State.Pages.ContainsKey('Sites') | Should -BeFalse
                Send-Key $Ui.Window 'D7' 'Control'
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Ui.State.Page.Name | Should -Be 'Sites'
                @($Ui.State.Pages.Values | Where-Object State -NE 'Open') | Should -BeNullOrEmpty
            }
        }

        It 'Stays open, on its tool, while an operation writes; the language stays too' {
            Start-HMADWindow -View 'GpoManager' -Language 'en-US' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Operation = Get-PageVariable $Ui.State.Page 'consoleOperation'
                $Operation.Worker | Should -Not -BeNullOrEmpty -Because 'the console works in the background here'
                $null = Open-Page $Ui 'Audit'
                $Operation.Running = $true
                $Operation.NoCancel = $true
                $Operation.Text = 'Backing up 29 GPO(s)...'
                Select-Language $Ui 'fr-FR'
                Invoke-Click $Ui.hmadLanguageNowButton
                $Ui.Window.IsVisible | Should -BeTrue
                $Ui.hmadLanguageComboBox.SelectedItem.Tag | Should -Be 'en-US'
                (Get-PSGPOUserSetting).Language | Should -BeNullOrEmpty -Because 'the change was refused'
                Invoke-UiLoop -Until { $Ui.State.Page.Name -eq 'GpoManager' } -TimeoutMilliseconds 5000
                $Ui.State.Page.Name | Should -Be 'GpoManager' -Because 'it says there why the window stays'
                (Get-PageVariable $Ui.State.Page 'operationTextBlock').Text | Should -BeLike 'Backing up 29 GPO(s)...*stays open*'
                # An operation that only reads does not hold it.
                $Operation.NoCancel = $false
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeFalse
            }
        }

        It 'Stays open on the configuration when its changes are not saved' {
            Start-HMADWindow -View 'Configuration' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                (Get-PageVariable $Ui.State.Page 'config').Dirty = $true
                $null = Open-Page $Ui 'Audit'
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeTrue
                Invoke-UiLoop -Until { $Ui.State.Page.Name -eq 'Configuration' } -TimeoutMilliseconds 5000
                $Ui.State.Page.Name | Should -Be 'Configuration' -Because 'it says there why the window stays'
            }
        }

        It 'Asks about the changes of the configuration after the operation that kept the window open' {
            Start-HMADWindow -View 'Configuration' -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                $Config = Get-PageVariable $Ui.State.Page 'config'
                $Config.Dirty = $true
                $null = Open-Page $Ui 'GpoManager'
                $Operation = Get-PageVariable $Ui.State.Page 'consoleOperation'
                $Operation.Running = $true
                $Operation.NoCancel = $true
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeTrue
                Invoke-UiLoop -Until { -not $Config.CloseAsked } -TimeoutMilliseconds 5000
                $Ui.State.Page.Name | Should -Be 'GpoManager'
                $Operation.Running = $false
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeTrue -Because 'the changes were not asked about yet'
                Invoke-UiLoop -Until { $Ui.State.Page.Name -eq 'Configuration' } -TimeoutMilliseconds 5000
                $Ui.State.Page.Name | Should -Be 'Configuration'
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeFalse
            }
        }

        It 'Says in About the version, where it is installed and where it comes from; Escape closes it' {
            Start-HMADWindow -View 'Audit' -OnShown {
                param($Ui)
                Invoke-Click $Ui.hmadAboutButton
                $Ui.hmadAboutPanel.IsVisible | Should -BeTrue
                $Ui.hmadVersionTextBlock.Text | Should -BeLike "*$(Get-PSGPOEditionVersion)*"
                $Ui.hmadPathTextBlock.Text | Should -BeLike "*$((Get-PSGPOModuleVersion).Path)*"
                $Ui.hmadSourceLink.NavigateUri | Should -Be ([uri]'https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools')
                Send-Key $Ui.Window 'Escape'
                $Ui.hmadAboutPanel.IsVisible | Should -BeFalse
            }
        }

        It 'Recommends the repair of the DNS partitions in a banner, that Later closes for every language' {
            $script:Shown = [System.Collections.Generic.List[string]]::new()
            Mock Get-HMADDnsPartitionAdvice { @{ DomainName = 'hardenbox.labo'; Partitions = @('DomainDnsZones', 'ForestDnsZones'); Command = "Repair-OADUCDnsPartition -Server $($DomainParameters.Server)" } }
            Mock Set-PSGPOUserSetting { }
            # The console of the audit log asks for this domain too: refused (BeforeAll), it opens all the same.
            Start-HMADWindow -View 'Audit' -DomainParameters @{ Server = 'dc.hardenbox.labo' } -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.hmadDnsBanner.IsVisible } -TimeoutMilliseconds $(if ($script:Shown.Count -lt 2) { 30000 } else { 1500 })
                $script:Shown.Add("$($Ui.State.Language) $($Ui.hmadDnsBanner.IsVisible)")
                if ($script:Shown.Count -eq 1) {
                    $Ui.hmadDnsTextBlock.Text | Should -BeLike '*hardenbox.labo (DomainDnsZones, ForestDnsZones)*msDS-SDReferenceDomain*'
                    $Ui.hmadDnsCommandTextBlock.Text | Should -Be 'Repair-OADUCDnsPartition -Server dc.hardenbox.labo'
                    # Still there in the window made again in another language, without another reading.
                    Select-Language $Ui 'fr-FR'
                    Invoke-Click $Ui.hmadLanguageNowButton
                } elseif ($script:Shown.Count -eq 2) {
                    $Ui.hmadDnsTextBlock.Text | Should -BeLike 'Les partitions DNS de hardenbox.labo*'
                    Invoke-Click $Ui.hmadDnsLaterButton
                    $Ui.hmadDnsBanner.IsVisible | Should -BeFalse
                    Select-Language $Ui 'en-US'
                    Invoke-Click $Ui.hmadLanguageNowButton
                }
            }
            $script:Shown | Should -Be @('en-US True', 'fr-FR True', 'en-US False')
            Should -Invoke Get-HMADDnsPartitionAdvice -Times 1 -Exactly
            Should -Invoke Set-PSGPOUserSetting -Times 0 -Exactly -ParameterFilter { $Values.ContainsKey('DnsPartitionDeclined') }
        }

        It 'Never recommends the repair of the DNS partitions again when asked, nor when they cannot be read' {
            Mock Get-HMADDnsPartitionAdvice { @{ DomainName = 'hardenbox.labo'; Partitions = @('DomainDnsZones'); Command = 'Repair-OADUCDnsPartition' } }
            Mock Set-PSGPOUserSetting { }
            Start-HMADWindow -View 'Audit' -DomainParameters @{ Server = 'dc.hardenbox.labo' } -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $Ui.hmadDnsBanner.IsVisible }
                Invoke-Click $Ui.hmadDnsNeverButton
                $Ui.hmadDnsBanner.IsVisible | Should -BeFalse
            }
            Should -Invoke Set-PSGPOUserSetting -Times 1 -Exactly -ParameterFilter { $Values.DnsPartitionDeclined -contains 'hardenbox.labo' }

            $script:Asked = 0
            Mock Get-HMADDnsPartitionAdvice { $script:Asked++; throw 'No domain controller answers.' }
            Mock Write-PSGPOLogEntry { }
            Start-HMADWindow -View 'Audit' -DomainParameters @{ Server = 'dc.hardenbox.labo' } -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $script:Asked }
                Invoke-UiLoop -TimeoutMilliseconds 200
                $Ui.hmadDnsBanner.IsVisible | Should -BeFalse
                $Ui.State.Page.State | Should -Be 'Open'
            }
            Should -Invoke Write-PSGPOLogEntry -Times 1 -Exactly -ParameterFilter { $Source -eq 'DNS' -and $Message -like '*No domain controller answers.*' }

            # The sample directory: there is no domain to read.
            Start-HMADWindow -View 'Audit' -OnShown { param($Ui) Invoke-UiLoop -Until { $Ui.State.DnsCheck } }
            $script:Asked | Should -Be 1
        }

        It 'Leaves nothing in memory of a window that is closed: neither its tool nor the worker of it' {
            $script:TestClosed = [System.Collections.Generic.List[hashtable]]::new()
            foreach ($Number in 1..3) {
                Start-HMADWindow -View 'GpoManager' -OnShown {
                    param($Ui)
                    Invoke-UiLoop -Until { $Ui.State.Page.State -ne 'Opening' }
                    $Ui.State.Page.State | Should -Be 'Open'
                    $Worker = (Get-PageVariable $Ui.State.Page 'consoleOperation').Worker
                    # HMAD imported in the worker: it is that copy of the module which could stay. The
                    # import calls the window now and then, as in the timer of an operation.
                    Invoke-UiLoop -Until { Start-Sleep -Milliseconds 0; $Worker.Handle.IsCompleted }
                    $Worker.Handle.IsCompleted | Should -BeTrue
                    $script:TestClosed.Add(@{
                            Window = [System.WeakReference]::new($Ui.Window)
                            Page   = [System.WeakReference]::new($Ui.State.Page.Module)
                            Worker = [System.WeakReference]::new($Worker.Runspace)
                        })
                }
            }
            $script:PSGPOThemeWindows.Count | Should -Be 0 -Because 'the theme is for the windows open'
            (Get-Module HMAD).NestedModules | Should -BeNullOrEmpty -Because 'the module of a page goes with its window'

            # The first one: PowerShell itself can hold the last one until its next command.
            $First = $script:TestClosed[0]
            for ($Attempt = 0; $Attempt -lt 20 -and @($First.Values | Where-Object IsAlive).Count; $Attempt++) {
                [GC]::Collect()
                [GC]::WaitForPendingFinalizers()
                Start-Sleep -Milliseconds 50
            }
            foreach ($Name in 'Window', 'Page', 'Worker') { $First[$Name].IsAlive | Should -BeFalse -Because "$Name of a window closed" }
        }

        It 'Is not larger than the working area of its screen when it opens' {
            $script:TestXaml = (Get-HMADWindowXaml) -replace "Width='1500' Height='880'", "Width='9000' Height='8000'" -replace "MinWidth='1000' MinHeight='600'", "MinWidth='7000' MinHeight='6000'"
            $script:TestXaml | Should -Match '9000[\s\S]*7000'
            Mock Get-HMADWindowXaml { $script:TestXaml }
            Start-HMADWindow -OnShown {
                param($Ui)
                Assert-TestWindowInScreen $Ui.Window
            }
        }

        It 'Is opened by Start-HMAD, Start-HGPM and Start-OADUC, on the tool asked for' {
            Mock Start-HMADWindow { }
            Start-HMAD -Language 'fr-FR'
            Should -Invoke Start-HMADWindow -Times 1 -Exactly -ParameterFilter { $View -eq 'Gpo' -and $Language -eq 'fr-FR' -and -not $DomainParameters.Count }
            Start-HGPM
            Should -Invoke Start-HMADWindow -Times 2 -Exactly -ParameterFilter { $View -eq 'Gpo' }
            Start-OADUC
            HMAD\Start-OADUC
            Should -Invoke Start-HMADWindow -Times 2 -Exactly -ParameterFilter { $View -eq 'Users' }
            Start-OADUC -View Dns -Server 'dc1.contoso.com' -UseSsl
            Should -Invoke Start-HMADWindow -Times 1 -Exactly -ParameterFilter { $View -eq 'Dns' -and $DomainParameters.Server -eq 'dc1.contoso.com' -and $DomainParameters.UseSsl }
            # The language was their first argument.
            Start-HGPM it-IT
            Should -Invoke Start-HMADWindow -Times 1 -Exactly -ParameterFilter { $View -eq 'Gpo' -and $Language -eq 'it-IT' }
            Start-OADUC it-IT
            Should -Invoke Start-HMADWindow -Times 1 -Exactly -ParameterFilter { $View -eq 'Users' -and $Language -eq 'it-IT' }
            { Start-HMAD it-IT } | Should -Throw "*no tool 'it-IT'*Gpo, Users*"
            { Start-OADUC Nowhere } | Should -Throw "*no tool 'Nowhere'*"
            foreach ($Name in @(Get-HMADTool).Name) { { Start-HMAD -View $Name } | Should -Not -Throw }
            (Get-Command Start-HGPM).ResolvedCommand.Name | Should -Be 'Start-HMAD'
            (Get-Command Start-OADUC).ResolvedCommand.Name | Should -Be 'Start-HMAD'
        }
    }

    Describe 'Window of a console opened alone: <_>' -ForEach 'Show-PSGPOWindow', 'Show-OADUCWindow' -Skip:$AvaloniaMissing {
        BeforeEach {
            Initialize-PSGPOAvaloniaRuntime
            $Window = [Avalonia.Controls.Window]::new()
            $Window.WindowStartupLocation = 'CenterScreen'
        }
        AfterEach { $Window.Close() }

        It 'Is not larger than the working area of its screen when it opens' {
            $Window.Width = 9000
            $Window.Height = 8000
            $Window.MinWidth = 7000
            $Window.MinHeight = 6000
            & $_ -Window $Window
            Assert-TestWindowInScreen $Window
        }

        It 'Keeps its size when it has the room' {
            $Window.Width = 640
            $Window.Height = 480
            $Window.MinWidth = 320
            & $_ -Window $Window
            Invoke-UiLoop -TimeoutMilliseconds 200
            "$($Window.ClientSize) $($Window.MinWidth) $($Window.MinHeight)" | Should -Be '640, 480 320 0'
        }
    }
}
