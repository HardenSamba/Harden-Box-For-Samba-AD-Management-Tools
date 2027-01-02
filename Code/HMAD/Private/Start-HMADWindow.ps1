<#
    Private implementation of Start-HMAD: the one window of HMAD. A navigation bar gives its tools
    (Get-HMADTool); each one opens in the window the first time it is chosen, with the console its
    own command opens (Open-HMADConsole), and stays as it was left when another one is chosen: the
    selection, a search, what is typed and not saved. The header has the language and the theme, for
    every tool; the status bar is the one of the tool shown.

    Each tool has its own connection, changed in its page (HMADConnectionBar.ps1); one opened later
    starts on the connection of the tool shown then. The header, the title, the configuration in use
    and the advice on the DNS partitions are those of the domain of the tool shown.

    A tool that cannot open says why in its page, with Retry; the others go on. Another language
    makes the window again, on the same tool and its connection: the texts of a console are those of
    when it opened.

    -OnShown exists for the GUI tests, as for the other windows: the scriptblock receives a
    hashtable of the named controls, of the state and of the functions, runs inside the loop once
    the window is shown, and the window is then closed.
#>

function Start-HMADWindow {
    [CmdletBinding()]
    param(
        # The tool shown first (Get-HMADTool: its name, or the name of one of its pages).
        [string]$View = 'Gpo',

        # Server, DomainName, Credential, UseSsl: given to the consoles.
        [hashtable]$DomainParameters = @{},

        # Language of the interface; English by default, so that the tests do not depend on the
        # language of the computer: Start-HMAD gives the one of the user.
        [string]$Language = 'en-US',

        [scriptblock]$OnShown
    )

    if ($script:HMADHost) { throw 'The window of HMAD is already open in this session.' }
    Initialize-PSGPOAvaloniaRuntime
    # The controls of the consoles of the directory: the same runtime, marked as started for them.
    Initialize-OADUCAvaloniaRuntime
    $script:HMADDnsPartitionAdvice.Clear()
    $script:HMADDnsPartitionLater.Clear()

    $next = @{ View = $View; Language = $Language; DomainParameters = $DomainParameters }
    while ($next) {
        $next = Show-HMADWindow -View $next.View -Language $next.Language -DomainParameters $next.DomainParameters -OnShown $OnShown
    }
}

# The window, until it is closed. Returns what to show next: $null, or the tool, its connection and
# the language when the language is changed.
function Show-HMADWindow {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([string]$View, [string]$Language, [hashtable]$DomainParameters, [scriptblock]$OnShown)

    # The languages of the two parts; the one of the consoles of the directory sets both.
    $Language = Set-OADUCLanguage -Language $Language

    $hmadXaml = Get-HMADWindowXaml
    $hmadWindow = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse((ConvertTo-PSGPOLocalizedXaml -Xaml $hmadXaml))
    Set-PSGPOWindowIcon -Window $hmadWindow
    $hmadUi = Get-PSGPOAvaloniaNamedControl -Root $hmadWindow -Xaml $hmadXaml
    $hmadUi.hmadLogoImage.Source = New-PSGPOLogoBitmap
    $hmadUi.hmadAboutLogoImage.Source = $hmadUi.hmadLogoImage.Source

    # Pages: the pages opened, by name; Page: the one shown; Next: what to show once closed.
    $hmad = @{
        Tools = @(Get-HMADTool); Pages = @{}; Page = $null; LastPage = @{}; Next = $null; Navigating = $false; KeySent = $false; Opening = $null
        Language = $Language; StatusItems = @(); DnsCheck = $null; DnsChecked = @{}; DnsReading = $null; DnsWorker = $null; DnsCopy = $null
    }
    $script:HMADHost = @{
        Window = $hmadWindow; Building = $null; State = $hmad; Inline = [bool]$OnShown
        Windows = [System.Runtime.CompilerServices.ConditionalWeakTable[object, object]]::new()
        ConnectionChanged = { param($Page) if ([object]::ReferenceEquals($hmad.Page, $Page)) { Update-HMADHeader } }
    }

    # The theme of HMAD, the same in every window (PSGPOTheme.ps1).
    Register-PSGPOThemeWindow -Window $hmadWindow -ToggleText $hmadUi.hmadThemeText -ToggleIcon $hmadUi.hmadThemeIcon
    $hmadUi.hmadThemeButton.Add_Click({ Switch-PSGPOTheme })

    $hmadPlatform = Get-PSGPOPlatform

    # The domain and the domain controller of the tool shown, in the header and in the title. Before
    # it is open, and when it did not open, the one it was to read.
    function Update-HMADHeader {
        $bar = if ($hmad.Page) { Get-HMADConnectionBar -Window $hmadWindow -Page $hmad.Page }
        $state = if ($bar -and $bar.Contract) { Get-HMADConnectionState -Bar $bar }
        if (-not $state) {
            $name = Get-HMADConnectionName -DomainParameters $(if ($hmad.Page) { $hmad.Page.DomainParameters } else { $DomainParameters })
            $state = @{ Kind = $(if ($name) { 'Name' } else { 'Sample' }); DomainName = $name }
        }
        $hmadUi.hmadDomainTextBlock.Text = Format-HMADConnection -State $state
        [Avalonia.Controls.ToolTip]::SetTip($hmadUi.hmadDomainTextBlock, $hmadUi.hmadDomainTextBlock.Text)
        $hmadWindow.Title = "HMAD - $($hmadUi.hmadDomainTextBlock.Text)"
        if ($hmad.Page -and $hmad.Page.State -eq 'Open') {
            # The code that has no directory uses the configuration of the domain shown.
            Use-HMADShownConfiguration
            Start-HMADDnsPartitionCheck -State $state
        } else { $hmadUi.hmadDnsBanner.IsVisible = $false }
    }
    # The parameters a tool is connected with, for another one to open on the same domain.
    function Get-HMADPageConnection {
        param([hashtable]$Entry)
        $bar = Get-HMADConnectionBar -Window $hmadWindow -Page $Entry
        if ($bar -and $bar.Contract) { $bar.Parameters.Clone() } else { $Entry.DomainParameters }
    }

    # The navigation bar: an icon and a title per tool.
    foreach ($tool in $hmad.Tools) {
        $icon = [Avalonia.Controls.PathIcon]::new()
        $icon.Data = [Avalonia.Media.Geometry]::Parse((Get-PSGPOIconData -Name $tool.Icon))
        $title = [Avalonia.Controls.TextBlock]::new()
        $title.Text = $tool.Title
        $title.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
        $line = [Avalonia.Controls.StackPanel]::new()
        $line.Orientation = [Avalonia.Layout.Orientation]::Horizontal
        $line.Spacing = 12
        $line.Children.Add($icon)
        $line.Children.Add($title)
        $item = [Avalonia.Controls.ListBoxItem]::new()
        $item.Content = $line
        $item.Tag = $tool.Name
        $item.Padding = [Avalonia.Thickness]::new(16, 10)
        [Avalonia.Controls.ToolTip]::SetTip($item, $tool.Tip)
        [Avalonia.Automation.AutomationProperties]::SetName($item, $tool.Title)
        $null = $hmadUi.hmadToolList.Items.Add($item)
    }

    # The status bar of the page shown; that of the window when it has none (the version of HMAD), and
    # not the one of another tool, which may be on another domain.
    function Update-HMADStatus {
        $list = if ($hmad.Page -and $hmad.Page.Scope) { $hmad.Page.Scope.Find('statusBarList') }
        $hmadUi.hmadStatusList.ItemsSource = @(if ($list -and @($list.ItemsSource).Count) { $list.ItemsSource } else { $hmad.StatusItems })
    }

    # The tool of a page and the page, from the name of a tool (the page seen last) or of a page.
    function Find-HMADPage {
        param([string]$Name)
        foreach ($tool in $hmad.Tools) {
            foreach ($page in $tool.Pages) { if ($page.Name -eq $Name -and $tool.Name -ne $Name) { return @{ Tool = $tool; Page = $page } } }
            if ($tool.Name -eq $Name) {
                $last = $hmad.LastPage[$tool.Name]
                $page = @($tool.Pages | Where-Object { $_.Name -eq $last })[0]
                return @{ Tool = $tool; Page = $(if ($page) { $page } else { $tool.Pages[0] }) }
            }
        }
        throw "No tool '$Name' in HMAD."
    }

    # Shows a tool or one of its pages; its console opens in it the first time.
    function Show-HMADPage {
        param([Parameter(Mandatory)] [string]$Name)
        # One console opens at a time.
        if ($script:HMADHost.Building -or $hmad.Opening) { return }
        $found = Find-HMADPage -Name $Name
        $entry = $hmad.Pages[$found.Page.Name]
        # The windows opened by the tool shown until now are its own.
        Register-HMADPageWindow
        $connection = if ($hmad.Page) { Get-HMADPageConnection -Entry $hmad.Page } else { $DomainParameters }
        if (-not $entry) {
            $container = [Avalonia.Controls.Border]::new()
            # It gets the keys of its console when nothing in it has them.
            $container.Focusable = $true
            $container.FocusAdorner = $null
            $entry = @{ Name = $found.Page.Name; Tool = $found.Tool; Page = $found.Page; Container = $container; Scope = $null; Module = $null; State = 'New'; Error = $null; DomainParameters = $connection }
            $hmad.Pages[$entry.Name] = $entry
            $hmadUi.hmadPageHost.Children.Add($container)
        }
        if ($entry.State -eq 'New') { $entry.DomainParameters = $connection }
        $hmad.Page = $entry
        $hmad.LastPage[$found.Tool.Name] = $entry.Name
        foreach ($other in $hmad.Pages.Values) { $other.Container.IsVisible = [object]::ReferenceEquals($other, $entry) }

        # The navigation bar and the pages of the tool.
        $hmad.Navigating = $true
        try { $hmadUi.hmadToolList.SelectedItem = @($hmadUi.hmadToolList.Items | Where-Object Tag -EQ $found.Tool.Name)[0] } finally { $hmad.Navigating = $false }
        $hmadUi.hmadPagePanel.Children.Clear()
        $hmadUi.hmadPageBar.IsVisible = $found.Tool.Pages.Count -gt 1
        if ($found.Tool.Pages.Count -gt 1) {
            foreach ($page in $found.Tool.Pages) {
                $button = [Avalonia.Controls.Button]::new()
                $button.Content = $page.Title
                $button.Tag = $page.Name
                if ($page.Name -eq $entry.Name) { $button.Classes.Add('active') }
                $button.Add_Click({ param($control) Show-HMADPage -Name $control.Tag })
                $hmadUi.hmadPagePanel.Children.Add($button)
            }
        }
        if ($entry.State -eq 'New') { Open-HMADPageConsole -Entry $entry } else { $null = $entry.Container.Focus() }
        Update-HMADHeader
        Update-HMADStatus
    }

    # A text in the page of a tool: what it is doing, or why it did not open.
    function Set-HMADPageText {
        param([hashtable]$Entry, [string]$Text, [string]$Detail, [switch]$Retry)
        $panel = [Avalonia.Controls.StackPanel]::new()
        $panel.Spacing = 12
        $panel.MaxWidth = 720
        $panel.Margin = [Avalonia.Thickness]::new(24)
        $panel.HorizontalAlignment = [Avalonia.Layout.HorizontalAlignment]::Center
        $panel.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
        $title = [Avalonia.Controls.TextBlock]::new()
        $title.Text = $Text
        $title.FontSize = 16
        $title.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
        $title.TextAlignment = [Avalonia.Media.TextAlignment]::Center
        $panel.Children.Add($title)
        if ($Detail) {
            $block = [Avalonia.Controls.SelectableTextBlock]::new()
            $block.Text = $Detail
            $block.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
            $block.Foreground = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438'))
            $panel.Children.Add($block)
        }
        if ($Retry) {
            $button = [Avalonia.Controls.Button]::new()
            $button.Content = Get-PSGPOText 'Retry'
            $button.HorizontalAlignment = [Avalonia.Layout.HorizontalAlignment]::Center
            $button.Tag = $Entry
            $button.Add_Click({ param($control) Open-HMADPageConsole -Entry $control.Tag })
            $panel.Children.Add($button)
            # Or on another domain, when the one it has is why: the bar its console would have.
            $line = New-HMADConnectionBar -Window $hmadWindow -Page $Entry
            $panel.Children.Add($line)
            $panel.Tag = $line.Tag
        }
        $Entry.Container.Child = $panel
        if (-not $Retry) { return }
        $null = Register-HMADConsoleConnection -Window $hmadWindow -Page $Entry -DomainParameters $Entry.DomainParameters -Contract @{
            Directory = { }
            Change    = { param($Parameters, $Bar) $Bar.Page.DomainParameters = $Bar.Asked; Open-HMADPageConsole -Entry $Bar.Page }
            Busy      = { if ($hmad.Opening -or -not [object]::ReferenceEquals($hmad.Page, $Bar.Page)) { Get-PSGPOText 'Another tool is open now: come back to this one first.' } }
            Lazy      = $true
        }
    }

    # Opens the console of a page. Posted, so that the page says what it waits for meanwhile.
    function Open-HMADPageConsole {
        param([Parameter(Mandatory)] [hashtable]$Entry)
        $Entry.State = 'Opening'
        Stop-HMADConnectionBar -Bar (Get-HMADConnectionBar -Window $hmadWindow -Page $Entry)
        Set-HMADPageText -Entry $Entry -Text (Get-PSGPOText 'Reading the domain...')
        $hmadUi.hmadToolList.IsEnabled = $false
        $hmadUi.hmadPageBar.IsEnabled = $false
        $hmad.Opening = $Entry
        [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                $opening = $hmad.Opening
                $script:HMADHost.Building = $opening
                try {
                    $command = Get-Command -Name $opening.Page.Command
                    $parameters = @{ Language = $hmad.Language }
                    foreach ($name in $opening.DomainParameters.Keys) { if ($command.Parameters.ContainsKey($name)) { $parameters[$name] = $opening.DomainParameters[$name] } }
                    # What the command says at the console is not for the terminal of the window: it is
                    # for its page when it opens nothing (no ADMX file, a domain that cannot be read).
                    $warnings = @()
                    $null = & $command @parameters -WarningAction SilentlyContinue -WarningVariable warnings
                    if (-not $opening.Scope) {
                        $why = @($warnings | ForEach-Object { Get-PSGPOText "$_" })
                        throw $(if ($why.Count) { $why -join "`n" } else { Get-PSGPOText '{0} opened nothing.' $opening.Page.Command })
                    }
                    $opening.State = 'Open'
                    $list = $opening.Scope.Find('statusBarList')
                    if ($list) {
                        $list.Tag = $opening.Name
                        $list.add_PropertyChanged({
                                param($control, $e)
                                if ($e.Property -eq [Avalonia.Controls.ItemsControl]::ItemsSourceProperty -and $hmad.Page -and $hmad.Page.Name -eq $control.Tag) { Update-HMADStatus }
                            })
                    }
                } catch {
                    $opening.State = 'New'
                    $opening.Scope = $null
                    $opening.Error = $_
                    $opening.Container.Styles.Clear()
                    Write-PSGPOLogEntry -Level Error -Source 'HMAD' -Message "$($opening.Page.Command) did not open." -ErrorRecord $_
                    Set-HMADPageText -Entry $opening -Text (Get-PSGPOText 'This tool did not open.') -Detail $_.Exception.GetBaseException().Message -Retry
                } finally {
                    $script:HMADHost.Building = $null
                    $hmad.Opening = $null
                    $hmadUi.hmadToolList.IsEnabled = $true
                    $hmadUi.hmadPageBar.IsEnabled = $true
                }
                Update-HMADHeader
                Update-HMADStatus
                $null = $opening.Container.Focus()
            }, [Avalonia.Threading.DispatcherPriority]::Background)
    }

    # The DNS partitions without a domain of reference (HMADDnsPartition.ps1) of the domain of the tool
    # shown: read once for each domain, in the background, and nothing is said when they cannot be.
    # None with the sample directory, nor with a description read from a file.
    function Start-HMADDnsPartitionCheck {
        param([Parameter(Mandatory)] [hashtable]$State)
        $hmad.DnsCheck = if ($State.Kind -in 'Domain', 'Name', 'Failed') { $State.DomainName } else { 'None' }
        Show-HMADDnsPartitionAdvice
        # The window made again in another language: what it said before.
        if ($hmad.DnsCheck -eq 'None' -or $hmad.DnsChecked.ContainsKey($hmad.DnsCheck) -or $script:HMADDnsPartitionAdvice.ContainsKey($hmad.DnsCheck)) { return }
        # One reading at a time: the domain shown then, once it is done.
        if ($hmad.DnsReading) { return }
        $hmad.DnsReading = $hmad.DnsCheck
        $hmad.DnsChecked[$hmad.DnsCheck] = $true
        if (-not $OnShown) { $hmad.DnsWorker = New-PSGPOWindowWorker }
        Start-PSGPOWindowOperation -Worker $hmad.DnsWorker -Language $hmad.Language -ArgumentList (Get-HMADPageConnection -Entry $hmad.Page) -ScriptBlock {
            param([hashtable]$DomainParameters)
            Get-HMADDnsPartitionAdvice -DomainParameters $DomainParameters
        } -Done {
            param($Result)
            $advice = @($Result)[0]
            # A domain asked by the name of a domain controller: known by its own name too.
            foreach ($name in @($hmad.DnsReading, $advice.DomainName | Where-Object { $_ })) { $script:HMADDnsPartitionAdvice[$name] = $advice }
            Stop-HMADDnsPartitionCheck
            Update-HMADHeader
        } -Failed {
            param($Problem)
            $asked = $hmad.DnsReading
            Stop-HMADDnsPartitionCheck
            Write-PSGPOLogEntry -Level Warning -Source 'DNS' -Message "The DNS partitions of $asked were not checked: $($Problem.Exception.GetBaseException().Message)"
            Update-HMADHeader
        }
    }
    function Stop-HMADDnsPartitionCheck {
        $hmad.DnsReading = $null
        if (-not $hmad.DnsWorker) { return }
        # Not Remove-PSGPOWindowWorker: it waits for a domain controller that does not answer.
        Remove-OADUCWindowWorker -Worker $hmad.DnsWorker
        $hmad.DnsWorker = $null
    }
    function Show-HMADDnsPartitionAdvice {
        $advice = $script:HMADDnsPartitionAdvice[$hmad.DnsCheck]
        $hmadUi.hmadDnsBanner.IsVisible = $advice -and -not $script:HMADDnsPartitionLater.Contains($advice.DomainName)
        if (-not $hmadUi.hmadDnsBanner.IsVisible) { return }
        $hmadUi.hmadDnsTextBlock.Text = Get-PSGPOText 'The DNS partitions of {0} ({1}) have no domain of reference for their permissions (msDS-SDReferenceDomain): Samba leaves it out when it makes a domain. A domain controller of Windows then refuses new DNS names there. An enterprise administrator runs this command once, in another PowerShell window:' $advice.DomainName ($advice.Partitions -join ', ')
        if ($hmadUi.hmadDnsCommandTextBlock.Text -eq $advice.Command) { return }
        $hmadUi.hmadDnsCommandTextBlock.Text = $advice.Command
        $hmadUi.hmadDnsCopyButton.Content = Get-PSGPOText 'Copy the command'
    }
    function Hide-HMADDnsPartitionAdvice {
        [void]$script:HMADDnsPartitionLater.Add($script:HMADDnsPartitionAdvice[$hmad.DnsCheck].DomainName)
        $hmadUi.hmadDnsBanner.IsVisible = $false
    }
    $hmadUi.hmadDnsCopyButton.Add_Click({
            # A desktop without a clipboard: the command can still be selected in the banner.
            try { $hmad.DnsCopy = $hmadWindow.Clipboard.SetTextAsync($hmadUi.hmadDnsCommandTextBlock.Text); $hmadUi.hmadDnsCopyButton.Content = Get-PSGPOText 'Copied' }
            catch { Write-PSGPOLogEntry -Level Warning -Source 'HMAD' -Message "The command was not copied: $($_.Exception.GetBaseException().Message)" }
        })
    $hmadUi.hmadDnsLaterButton.Add_Click({ Hide-HMADDnsPartitionAdvice })
    $hmadUi.hmadDnsNeverButton.Add_Click({
            Set-HMADDnsPartitionDeclined -DomainName $script:HMADDnsPartitionAdvice[$hmad.DnsCheck].DomainName -Confirm:$false
            Hide-HMADDnsPartitionAdvice
        })

    $hmadUi.hmadToolList.add_SelectionChanged({
            if ($hmad.Navigating) { return }
            $item = $hmadUi.hmadToolList.SelectedItem
            if ($item) { Show-HMADPage -Name $item.Tag }
        })

    # The keys: Escape closes About, or the question about the language; Ctrl+1 to Ctrl+0 show a tool; F5 or Ctrl+F while nothing of the
    # page has the focus go to it.
    $hmadWindow.add_KeyDown({
            param($control, $e)
            if ($e.Handled -or $hmad.KeySent) { return }
            if ($hmadUi.hmadLanguagePanel.IsVisible) {
                if ($e.Key -eq [Avalonia.Input.Key]::Escape) { Restore-HMADLanguage; $e.Handled = $true }
                return
            }
            if ($e.Key -eq [Avalonia.Input.Key]::Escape -and $hmadUi.hmadAboutPanel.IsVisible) { $hmadUi.hmadAboutPanel.IsVisible = $false; $e.Handled = $true; return }
            if ($e.KeyModifiers -eq [Avalonia.Input.KeyModifiers]::Control -and "$($e.Key)" -match '^(D|NumPad)(\d)$') {
                $index = ([int]$Matches[2] + 9) % 10
                if ($index -lt $hmad.Tools.Count) { Show-HMADPage -Name $hmad.Tools[$index].Name; $e.Handled = $true }
                return
            }
            if (-not $hmad.Page -or $hmad.Page.State -ne 'Open' -or $e.Key -notin [Avalonia.Input.Key]::F5, [Avalonia.Input.Key]::F) { return }
            for ($source = $e.Source; $source; $source = $source.Parent) { if ([object]::ReferenceEquals($source, $hmad.Page.Container)) { return } }
            $copy = [Avalonia.Input.KeyEventArgs]::new()
            $copy.RoutedEvent = [Avalonia.Input.InputElement]::KeyDownEvent
            $copy.Key = $e.Key
            $copy.KeyModifiers = $e.KeyModifiers
            $hmad.KeySent = $true
            try { $hmad.Page.Container.RaiseEvent($copy) } finally { $hmad.KeySent = $false }
            $e.Handled = $copy.Handled
        })

    # The language: an item for each one of the module, in its own language, kept for the next time.
    foreach ($name in Get-PSGPOLanguage) {
        $neutral = ([cultureinfo]::GetCultureInfo($name)).Parent
        $item = [Avalonia.Controls.ComboBoxItem]::new()
        $item.Content = $neutral.TextInfo.ToTitleCase($neutral.NativeName)
        $item.Tag = $name
        $null = $hmadUi.hmadLanguageComboBox.Items.Add($item)
        if ($name -eq $hmad.Language) { $hmadUi.hmadLanguageComboBox.SelectedItem = $item }
    }
    $hmadUi.hmadLanguageComboBox.add_SelectionChanged({
            $chosen = "$($hmadUi.hmadLanguageComboBox.SelectedItem.Tag)"
            if (-not $chosen -or $chosen -eq $hmad.Language) { return }
            if ($script:HMADHost.Building -or $hmad.Opening) { Restore-HMADLanguage; return }
            # The tools open are closed: what is typed in them and not saved goes with them.
            if (@($hmad.Pages.Values | Where-Object State -EQ 'Open').Count) {
                $hmadUi.hmadLanguagePanel.IsVisible = $true
                $null = $hmadUi.hmadLanguageCancelButton.Focus()
            } else {
                Switch-HMADLanguage
            }
        })
    $hmadUi.hmadLanguageNowButton.Add_Click({ $hmadUi.hmadLanguagePanel.IsVisible = $false; Switch-HMADLanguage })
    $hmadUi.hmadLanguageLaterButton.Add_Click({
            Save-HMADLanguage -Name "$($hmadUi.hmadLanguageComboBox.SelectedItem.Tag)"
            Restore-HMADLanguage
        })
    $hmadUi.hmadLanguageCancelButton.Add_Click({ Restore-HMADLanguage })
    function Save-HMADLanguage {
        param([string]$Name)
        try { Set-PSGPOUserSetting -Values @{ Language = $Name } -Confirm:$false } catch { Write-Verbose "Language not saved: $($_.Exception.Message)" }
    }
    # The window again, in the language chosen, on the tool shown and its connection.
    function Switch-HMADLanguage {
        $chosen = "$($hmadUi.hmadLanguageComboBox.SelectedItem.Tag)"
        $hmad.Next = @{
            Language = $chosen
            View = $(if ($hmad.Page) { $hmad.Page.Name } else { $hmad.Tools[0].Name })
            DomainParameters = $(if ($hmad.Page) { Get-HMADPageConnection -Entry $hmad.Page } else { $DomainParameters })
        }
        $hmadWindow.Close()
        # A tool that waits (the central store being written, changes not saved) keeps it open.
        if ($hmadWindow.IsVisible) { Restore-HMADLanguage; return }
        Save-HMADLanguage -Name $chosen
    }
    function Restore-HMADLanguage {
        $hmadUi.hmadLanguagePanel.IsVisible = $false
        $hmad.Next = $null
        $hmadUi.hmadLanguageComboBox.SelectedItem = @($hmadUi.hmadLanguageComboBox.Items | Where-Object Tag -EQ $hmad.Language)[0]
    }

    # About: the version, where it is installed, the add-ons left out, PowerShell and the system.
    $hmadModule = Get-PSGPOModuleVersion
    $hmadUi.hmadVersionTextBlock.Text = Get-PSGPOText 'Version {0}' (Get-PSGPOEditionVersion)
    $hmadUi.hmadPathTextBlock.Text = Get-PSGPOText 'Installed in {0}' $hmadModule.Path
    # Those of the GPOs and those of the directory: an add-on refused by both is said once.
    $hmadLeft = @(@(Get-PSGPOAddOnState) + @(Get-OADUCAddOnState) | Where-Object State -NE 'Loaded' | Sort-Object -Property Name, Version, Reason -Unique)
    $hmadUi.hmadAddOnTextBlock.Text = @($hmadLeft | ForEach-Object { Get-PSGPOText 'The add-on {0} {1} is not loaded: {2}' $_.Name $_.Version $_.Reason }) -join "`n"
    $hmadUi.hmadAddOnTextBlock.IsVisible = $hmadLeft.Count -gt 0
    $hmadUi.hmadRuntimeTextBlock.Text = Get-PSGPOText 'PowerShell {0} on {1}' $PSVersionTable.PSVersion ([System.Runtime.InteropServices.RuntimeInformation]::OSDescription)
    $hmadUi.hmadSourceLink.NavigateUri = [uri]"https://github.com/$script:HMADRepository"
    $hmadUi.hmadAboutButton.Add_Click({ $hmadUi.hmadAboutPanel.IsVisible = $true; $null = $hmadUi.hmadAboutCloseButton.Focus() })
    $hmadUi.hmadAboutCloseButton.Add_Click({ $hmadUi.hmadAboutPanel.IsVisible = $false })

    # A tool that keeps the window open (it writes, or its changes are not saved): it is the one
    # shown, with why.
    $hmadWindow.add_Closing({
            [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                    if (-not $hmadWindow.IsVisible) { return }
                    Restore-HMADLanguage
                    $writing = @($hmad.Pages.Values | Where-Object {
                            $operation = if ($_.Module) { $_.Module.SessionState.PSVariable.GetValue('consoleOperation') }
                            $operation -and $operation.Running -and $operation.NoCancel
                        })[0]
                    if ($writing) {
                        Show-HMADPage -Name $writing.Name
                        # The configuration asked in its own page, which is not shown: it asks again.
                        $settings = if ($hmad.Pages.ContainsKey('Configuration') -and $hmad.Pages['Configuration'].Module) { $hmad.Pages['Configuration'].Module.SessionState.PSVariable.GetValue('config') }
                        if ($settings) { $settings.CloseAsked = $false }
                    }
                    elseif ($hmad.Pages.ContainsKey('Configuration')) { Show-HMADPage -Name 'Configuration' }
                }, [Avalonia.Threading.DispatcherPriority]::Background)
        })

    # The version of HMAD first: the consoles add the domain once they are open.
    # Without Select-Object: a binding of Avalonia does not see the properties of the PSObject it gives.
    $hmad.StatusItems = @(Get-PSGPOStatusBarItem -Platform $hmadPlatform)[0..2] + @(Get-PSGPOVersionStatusItem)

    try {
        Show-PSGPOWindow -Window $hmadWindow
        Show-HMADPage -Name $View

        $onShownState = @{ Error = $null }
        if ($OnShown) {
            $controls = @{ Window = $hmadWindow; State = $hmad; Host = $script:HMADHost; ShowPage = ${function:Show-HMADPage} }
            foreach ($controlName in $hmadUi.Keys) { $controls[$controlName] = $hmadUi[$controlName] }
            [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                    try { & $OnShown $controls } catch { $onShownState.Error = $_ } finally { if ($hmadWindow.IsVisible) { $hmadWindow.Close() } }
                }, [Avalonia.Threading.DispatcherPriority]::Background)
        }
        Invoke-PSGPOWindowLoop -Window $hmadWindow -KeepOpenOnError:(-not $OnShown)
        if ($onShownState.Error) { throw $onShownState.Error }
    } finally {
        foreach ($entry in $hmad.Pages.Values) { Stop-HMADConnectionBar -Bar (Get-HMADConnectionBar -Window $hmadWindow -Page $entry) }
        $script:HMADHost = $null
        Stop-HMADDnsPartitionCheck
    }
    $hmad.Next
}
