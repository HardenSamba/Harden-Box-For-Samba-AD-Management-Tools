<#
    The toolbar of the console: its views, the configuration of HMAD for the domain, Refresh (F5, the
    domain read again), and another domain or domain controller in place of the one shown (the bar of
    the connection, HMADConnectionBar.ps1, which Change Domain Controller... opens too).

    Dot-sourced by Start-PSGPOManagerWindow (. Initialize-PSGPOManagerToolbarView): its state and
    functions live in the scope of the window, which stays alive while the window is open: its
    handlers find them there, with the controls of the window (a variable per control) and the
    other views.
#>

function Initialize-PSGPOManagerToolbarView {
    $managementButton.Add_Click({ Show-View 'Management' })

    # The fields the add-ons give (their hook ConsoleField): a label and a box each, before the
    # buttons. The value typed goes to the add-on (its Set) when Enter is pressed or the box is
    # left; its error is said, in red, and the box shows the value the add-on keeps.
    $addOnFields = @{ Boxes = [System.Collections.Generic.List[object]]::new() }
    function Submit-AddOnField {
        param([Parameter(Mandatory)] $Box)
        $field = $Box.Tag
        $value = "$($Box.Text)".Trim()
        try {
            if ($value -ne "$(& $field.Get)") { $null = & $field.Set $value }
            $Box.ClearValue([Avalonia.Controls.TextBox]::BorderBrushProperty)
        } catch {
            $Box.BorderBrush = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438'))
            Show-DirectoryResult -Text "$($field.Label): $($_.Exception.GetBaseException().Message)" -Problem
        }
        $Box.Text = "$(& $field.Get)"
    }
    foreach ($field in @(Get-PSGPOAddOnConsoleField)) {
        $label = [Avalonia.Controls.TextBlock]::new()
        $label.Text = $field.Label
        $label.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
        $box = [Avalonia.Controls.TextBox]::new()
        $box.Name = "addOnField$($field.Name)"
        $box.Tag = $field
        $box.Width = $field.Width
        $box.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
        if ($field.Placeholder) { $box.Watermark = $field.Placeholder }
        if ($field.ToolTip) { [Avalonia.Controls.ToolTip]::SetTip($box, $field.ToolTip) }
        try { $box.Text = "$(& $field.Get)" } catch { Write-PSGPOLogEntry -Level Warning -Source 'Add-ons' -Message "The field $($field.Name) of $($field.Edition) cannot be read: $($_.Exception.GetBaseException().Message)" }
        $box.Add_KeyDown({ param($control, $keyArgs) if ($keyArgs.Key -eq [Avalonia.Input.Key]::Enter) { Submit-AddOnField -Box $control } })
        $box.Add_LostFocus({ param($control) Submit-AddOnField -Box $control })
        $addOnFieldPanel.Children.Add($label)
        $addOnFieldPanel.Children.Add($box)
        $addOnFields.Boxes.Add($box)
    }
    $addOnFieldPanel.IsVisible = $addOnFields.Boxes.Count -gt 0
    # The configuration window (New-PSGPOConfigurationWindow), one at a time, owned by the console;
    # for the administrators of the domain only, who change the configuration every console reads.
    $configurationWindow = @{ Ui = $null }
    $configurationButton.Add_Click({
        if ($configurationWindow.Ui -and $configurationWindow.Ui.Window.IsVisible) { $configurationWindow.Ui.Window.Activate(); return }
        $configurationWindow.Ui = New-PSGPOConfigurationWindow -Directory $Directory
        # A configuration saved may change the view (View.ShowUnmanaged): the tree built again.
        $configurationWindow.Ui.Window.add_Closed({ if ($configurationWindow.Ui.State.Saved) { Update-DirectoryTree -Select $domainTreeView.SelectedItem.Tag } })
        $configurationWindow.Ui.Window.Show($window)
    })
    $browseAdmxButton.Add_Click({ Open-GpoEditor -Gpo $null })

    # Refresh (F5): the domain read again, as GPMC does; the tree keeps what is expanded and
    # selected. The changes of the other consoles and of GPMC show, and a GPO read again can be
    # saved again (its version is the one of the domain).
    # What was selected: the operation ends once this function returned.
    $refresh = @{ Item = $null; LinkSom = $null }
    function Save-DirectorySelection {
        $selected = $domainTreeView.SelectedItem
        # A Starter GPO and a deleted GPO are read again with their list: its node.
        $refresh.Item = if ($selected.Parent.Tag -in 'StarterGpos', 'DeletedGpos') { $selected.Parent.Tag } elseif ($selected) { $selected.Tag }
        $refresh.LinkSom = if ($refresh.Item -is [GPOToolsGpoLink] -and $selected.Parent.Tag -is [GPOToolsSom]) { $selected.Parent.Tag.DistinguishedName }
    }
    # The same object in the domain read; the domain when it is not there: the tree would keep the former
    # node, and the details and the menu with it.
    function Restore-DirectorySelection {
        $item = Find-PSGPODirectoryItem -Directory $Directory -Item $refresh.Item -LinkSom $refresh.LinkSom
        Update-DirectoryTree -Select $(if ($null -ne $item) { $item } elseif ($null -ne $refresh.Item) { $Directory.Domain })
    }
    function Invoke-DirectoryRefresh {
        if ($Directory -isnot [GPOToolsLdapDirectory] -or -not $refreshButton.IsEnabled) { return }
        Save-DirectorySelection
        $text = Get-PSGPOText 'Reading the domain again from {0}...' $Directory.Server
        Show-DirectoryResult -Text $text
        # Read in the background, put in place on the thread of the window: what holds the
        # directory keeps it.
        $null = Start-ConsoleOperation -Text $text -ScriptBlock { param($Directory) Read-PSGPODirectoryFromDomain -Directory $Directory } -ArgumentList $Directory -Done {
            param($Result)
            try {
                Update-PSGPODirectoryFromDomain -Directory $Directory -Read $Result[0]
            } catch {
                Show-DirectoryResult -Text (Get-PSGPOText 'The domain is not read again: {0}' $_.Exception.GetBaseException().Message) -Problem
                return
            }
            $settingsCache.Clear()
            $gpoComment.Cache.Clear()
            # The Starter GPOs: read again when their node is selected.
            $starterGpos.List = $null
            $history.Current = @{}
            $backupLists.Root = $null
            Restore-DirectorySelection
            # The domain controller and its role in the status bar.
            $statusBarList.ItemsSource = @(Get-PSGPOStatusBarItem -Platform (Get-PSGPOPlatform) -Directory $Directory) + $versionStatusItems
            Show-DirectoryResult -Text (Get-PSGPOText 'The domain is read again from {0}, at {1}.' $Directory.Server (Get-Date).ToString('T'))
            Update-HMADConnectionBar -Bar $connectionBar
        } -Failed {
            param($ErrorRecord)
            Show-DirectoryResult -Text (Get-PSGPOText 'The domain is not read again: {0}' $ErrorRecord.Exception.GetBaseException().Message) -Problem
        }
    }

    # What the console says of the domain it shows, and what it allows there: when it opens, and when
    # another domain is shown.
    function Get-DirectoryHint {
        if ($Directory.IsReadOnly) { Get-PSGPOText 'Read-only: {0}' $Directory.Source } else { Get-PSGPOText 'Right-click a domain or an OU to create a GPO' }
    }
    function Update-DirectoryState {
        # Why the domain could not be read.
        param([string]$Problem)
        $directoryBreadcrumbTextBlock.Text = if ($Problem) { Get-PSGPOText 'Domain not read' } else { Get-DirectoryHint }
        $directoryEmptyTextBlock.IsVisible = -not $Directory
        if ($Problem) {
            $directoryEmptyTextBlock.Text = (Get-PSGPOText 'The domain could not be read.') + "`n`n$Problem"
            $directoryEmptyTextBlock.Foreground = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438'))
        }
        $demoBanner.IsVisible = [bool]$Directory.IsDemonstration
        $domainTreeView.IsVisible = [bool]$Directory
        # The configuration of HMAD and the central store: the administrators of the domain write them.
        $administered = [bool]($Directory -and -not $Directory.IsReadOnly -and $Directory.IsDomainAdministrator)
        $configurationButton.IsEnabled = $administered
        [Avalonia.Controls.ToolTip]::SetTip($configurationButton, (Get-PSGPOText $(
                    if ($administered) { 'Configuration of HMAD (GroupPolicy.psd1)' }
                    elseif ($Directory) { 'Only the administrators of the domain change the configuration of HMAD' }
                    else { 'No domain: the defaults of the module apply.' })))
        [Avalonia.Controls.ToolTip]::SetShowOnDisabled($configurationButton, $true)
        $centralStoreMenuItem.IsEnabled = $administered -and $Directory -is [GPOToolsLdapDirectory]
        # The central backups of the domain: their folder, not another one.
        $historyPathTextBox.IsReadOnly = [bool]"$((Get-PSGPOConfigurationData -Directory $Directory).Backup.Path)".Trim()
        Update-AdmxMissingBanner
    }

    # Another domain, or another domain controller, in place of the one shown (the bar of the
    # connection). Read in the background, as Refresh does, with the folder of its ADMX files; nothing
    # changes here until it is read. Throws when the console is busy.
    function Start-DirectoryConnection {
        param([Parameter(Mandatory)] [hashtable]$Connection)
        $former = if ($Directory -is [GPOToolsLdapDirectory]) { $Directory.DomainName } else { '' }
        $text = Get-PSGPOText 'Reading the domain from {0}...' $(if ($Connection.Server) { $Connection.Server } else { $Connection.DomainName })
        $started = Start-ConsoleOperation -Text $text -ScriptBlock {
            param($Connection, $Former)
            $read = @{ Directory = Get-PSGPODirectory @Connection -ErrorAction Stop -WarningAction SilentlyContinue; Admx = $null }
            if ($read.Directory.DomainName -ne $Former) {
                try { $read.Admx = Get-PSGPOAdmxStartSource -DomainName $read.Directory.DomainName -Server $read.Directory.Server }
                catch { Write-PSGPOLogEntry -Level Warning -Source 'GPO console' -Message "The ADMX files of $($read.Directory.DomainName) are not looked for." -ErrorRecord $_ }
            }
            $read
        } -ArgumentList $Connection, $former -Done {
            param($Result)
            # A window opened meanwhile works on the domain shown.
            $problem = Get-HMADConnectionProblem -Bar $connectionBar
            if (-not $problem) {
                try { Switch-Directory -Read $Result[0] } catch { $problem = $_.Exception.GetBaseException().Message }
            }
            Complete-HMADConnectionChange -Bar $connectionBar -Problem $problem
        } -Failed {
            param($ErrorRecord)
            Write-PSGPOLogEntry -Level Error -Source 'GPO console' -Message 'Another domain, or another domain controller, cannot be read.' -ErrorRecord $ErrorRecord
            Complete-HMADConnectionChange -Bar $connectionBar -Problem $ErrorRecord.Exception.GetBaseException().Message
        } -Cancelled {
            Complete-HMADConnectionChange -Bar $connectionBar -Problem (Get-PSGPOText 'Cancelled: {0}' $consoleOperation.Text)
        }
        if (-not $started) { throw (Get-PSGPOText 'An operation is running: {0} Wait for its end.' $consoleOperation.Text) }
    }

    # The domain read in place of the one shown: another object, so that nothing kept for the former
    # one is used for it (its configuration, its forms), and all that was read of the former one is
    # forgotten.
    $directoryVariable = Get-Variable -Name Directory
    function Switch-Directory {
        param([Parameter(Mandatory)] $Read)
        $from = $Read.Directory
        $new = [GPOToolsLdapDirectory]::new($from.DomainName, $from.Domain.DistinguishedName, $from.Server, $from.ServerType)
        $new.ReplaceWith($from)
        Use-PSGPODomainConfiguration -Directory $new -Force
        Save-DirectorySelection
        $directoryVariable.Value = $new

        $settingsCache.Clear()
        $gpoComment.Cache.Clear()
        $healthStatus.Data = $null
        foreach ($name in 'List', 'Problem', 'SelectId', 'Result') { $starterGpos[$name] = $null }
        $history.Reports = @{}
        $history.Current = @{}
        $history.Drift = $null
        $history.Backup = $null
        # The folder of the backups: the one of its configuration, or of the account.
        $historyPathTextBox.Text = ''
        $backupLists.Root = $null
        $backupLists.Deleted = @()
        $backupLists.Templates = @()
        $editing.Gpo = $null
        $editing.Pol = @{}
        $editing.Template = $null
        $editing.Audit = $null
        $editing.Preferences = @{}
        Hide-DirectoryForm
        $gpoSearchPanel.IsVisible = $false
        $gpoSearchList.ItemsSource = @()
        $gpoSearchResultTextBlock.Text = ''
        # The accounts suggested while typing, and the SID they are written with.
        foreach ($box in $accountBoxes.Sid + $accountBoxes.Name) { $box.Tag.Directory = $new; $box.Tag.DomainSid = $null; $box.Tag.DomainSidRead = $false; $box.ItemsSource = @() }

        # The templates of its central store; those loaded stay when it has none, or when they were given.
        $admxFound = $Read.Admx -and $Read.Admx.Path -and -not $AdmxGiven
        if ($admxFound -and (@($Read.Admx.CentralStore | Where-Object { $_ }).Count -or -not [GPOToolsUtility]::Policies.Count)) { Use-CentralStoreSource -Source $Read.Admx }

        Update-DirectoryState
        Show-View $(if ($editorView.IsVisible) { 'Editor' } else { 'Management' })
        Restore-DirectorySelection
        $statusBarList.ItemsSource = @(Get-PSGPOStatusBarItem -Platform (Get-PSGPOPlatform) -Directory $Directory) + $versionStatusItems
        Show-DirectoryResult -Text (Get-PSGPOText 'The domain is read from {0}, at {1}.' $Directory.Server (Get-Date).ToString('T'))
    }

    # Why the domain shown cannot be changed now: something works on it, or is typed for it.
    function Get-DirectoryConnectionProblem {
        # Its steps write on the domain controller of the directory: all of them on the same one.
        if ($centralStore.Running) { return Get-PSGPOText 'The central store is being written: change the domain controller once it is done.' }
        if ($consoleOperation.Running) { return Get-PSGPOText 'An operation is running: {0} Wait for its end.' $consoleOperation.Text }
        if ($editorView.IsVisible -and $editing.Gpo) { return Get-PSGPOText "The GPO '{0}' is being edited: go back to Group Policy Management first." $editing.Gpo.DisplayName }
        if ($gpoCommentPanel.IsVisible -and $gpoCommentSaveButton.IsVisible -and $gpoCommentSaveButton.IsEnabled) {
            Get-PSGPOText "The comment of the GPO '{0}' is not saved: save it, or select another GPO to drop it." $gpoComment.Gpo.DisplayName
        }
    }

    # Change Domain Controller..., as GPMC: the bar of the connection, with the domain controllers of
    # the domain.
    $changeDcMenuItem.Add_Click({ Open-HMADConnectionBar -Bar $connectionBar })
    $refreshButton.Add_Click({ Invoke-DirectoryRefresh })
    (Get-HMADKeyTarget -Window $window).add_KeyDown({
        param($control, $e)
        if ($e.Key -eq [Avalonia.Input.Key]::F5 -and $managementView.IsVisible) { Invoke-DirectoryRefresh; $e.Handled = $true }
    })
}
