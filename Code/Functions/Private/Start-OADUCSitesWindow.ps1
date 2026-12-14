<#
    Private implementation of Show-OADUCSitesAndServices: the console of the sites of a forest, as
    Active Directory Sites and Services (dssite.msc), over LDAP. The tree: the forest, Sites, its
    Inter-Site Transports (IP, SMTP), its Subnets, each site, its Servers, each server and its NTDS
    Settings; the list: what the node selected holds, its columns by the kind of the node (a
    double-click on a folder, a site, a transport, a server or its NTDS Settings opens it). Refresh
    (F5) reads the forest again.

    The functions and handlers live in the scope of this function, its state in the hashtable
    $sites (a handler that assigns a variable changes only its own copy of it). Its variables have
    names of their own ($siteUi, $siteWindow): the blocks the windows of the console call back run
    under their functions, whose variables ($ui, $state...) would hide those of the console.

    -OnShown exists for the GUI tests, as for the other windows: the scriptblock receives a
    hashtable of the named controls and of the state, runs inside the loop once the window is
    shown, and the window is then closed.
#>

function Start-OADUCSitesWindow {
    [CmdletBinding()]
    param(
        # The domain (Get-OADUCDirectory, Import-OADUCDirectory); $null when it could not be read.
        [AllowNull()] [OADUCDirectory]$Directory,

        # Why the domain could not be read.
        [string]$DirectoryError,

        # Parameters of Get-OADUCDirectory (Server, Credential, UseSsl): what Refresh reads again
        # when the domain could not be read.
        [hashtable]$DomainParameters = @{},

        # A site to open on.
        [string]$Site,

        # Language of the interface; English by default, so that the tests do not depend on the
        # language of the computer: Show-OADUCSitesAndServices gives the one of the session.
        [string]$Language = 'en-US',

        [scriptblock]$OnShown
    )

    Initialize-OADUCAvaloniaRuntime
    $null = Set-OADUCLanguage -Language $Language
    if ($Directory) { Use-OADUCDomainConfiguration -Directory $Directory }

    $xaml = Get-OADUCSitesWindowXaml
    $siteWindow = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse((ConvertTo-OADUCLocalizedXaml -Xaml $xaml))
    Set-OADUCWindowIcon -Window $siteWindow
    $siteUi = Get-OADUCAvaloniaNamedControl -Root $siteWindow -Xaml $xaml
    $siteUi.logoImage.Source = New-OADUCLogoBitmap
    $siteRed = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438'))
    $siteGreen = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#107C10'))

    # Directory: the domain; Topology: the sites of its forest (ReadError: why not); Root: the root
    # of the tree; Node: the node shown.
    $sites = @{
        Directory = $Directory; DirectoryError = $DirectoryError; DomainParameters = $DomainParameters; Topology = $null; ReadError = $null
        Root = $null; Node = $null; VersionItems = @(Get-OADUCVersionStatusItem)
    }

    # The topology of the forest read again, or why not.
    function Read-SiteTopology {
        $sites.Topology = $null
        $sites.ReadError = $null
        if (-not $sites.Directory) { $sites.ReadError = $sites.DirectoryError; return }
        try {
            $sites.Topology = $sites.Directory.ReadReplicationTopology()
        } catch {
            $sites.ReadError = $_.Exception.GetBaseException().Message
            Write-OADUCLogEntry -Level Error -Source 'Sites' -Message "The sites of the forest of $($sites.Directory.DomainName) cannot be read." -ErrorRecord $_
        }
    }

    # What the list says above it: done (green), or why not (red).
    function Show-SiteStatus {
        param([string]$Text, [switch]$Problem)
        $siteUi.errorBanner.IsVisible = [bool]$Text
        $siteUi.errorBannerTextBlock.Text = $Text
        $siteUi.errorBannerTextBlock.Foreground = if ($Problem) { $siteRed } else { $siteGreen }
    }

    # The node selected in the list: what it holds, the columns of its kind.
    function Show-SiteNode {
        param([AvaloniaTreeNode]$Node)
        $sites.Node = $Node
        Show-SiteStatus -Text ''
        if (-not $Node -or -not $sites.Topology) {
            $siteUi.siteGrid.ItemsSource = @()
            $siteUi.nodeTitleTextBlock.Text = ''
            $siteUi.nodePathTextBlock.Text = ''
            $siteUi.rowCountTextBlock.Text = ''
            $siteUi.rowEmptyTextBlock.IsVisible = $false
            return
        }
        # The columns of the kind, the widest where the longest texts are; a star column shown again
        # gets its width again.
        $headers = Get-OADUCSiteColumn -Kind $Node.Tag.Kind
        $widths = switch ($Node.Tag.Kind) {
            'Transport' { @(1.6, 1.1, 2.4, 0.6, 1) }
            'Subnets' { @(1.3, 1.4, 1.6, 2.2, 1) }
            'Servers' { @(1.1, 1.8, 1.8, 0.9, 1.4) }
            'NtdsSettings' { @(2.2, 1.1, 1.6, 1, 1.4) }
            default { @(1.6, 1.4, 1.4, 1.6, 1.6) }
        }
        for ($index = 0; $index -lt 4; $index++) {
            $column = $siteUi.siteGrid.Columns[$index + 1]
            $column.Header = $headers[$index]
            $column.IsVisible = [bool]$headers[$index]
            $column.Width = [Avalonia.Controls.DataGridLength]::new($widths[$index + 1], [Avalonia.Controls.DataGridLengthUnitType]::Star)
        }
        $siteUi.siteGrid.Columns[0].Width = [Avalonia.Controls.DataGridLength]::new($widths[0], [Avalonia.Controls.DataGridLengthUnitType]::Star)
        $rows = [AvaloniaSiteRow[]]@(Get-OADUCSiteRow -Tag $Node.Tag -Topology $sites.Topology)
        $siteUi.siteGrid.ItemsSource = $rows
        $siteUi.nodeTitleTextBlock.Text = $Node.Header
        $siteUi.nodePathTextBlock.Text = Get-OADUCSiteNodeSummary -Tag $Node.Tag -Topology $sites.Topology
        $siteUi.rowCountTextBlock.Text = Get-OADUCText '{0} item(s)' $rows.Count
        $siteUi.rowEmptyTextBlock.IsVisible = -not $rows.Count
        $siteUi.rowEmptyTextBlock.Text = switch ($Node.Tag.Kind) {
            'Transport' { Get-OADUCText 'No site link of this transport: New Site Link... in the menu.' }
            'Subnets' { Get-OADUCText 'No subnet: New Subnet... in the menu.' }
            'Servers' { Get-OADUCText 'No server in this site: its domain controllers are made by their promotion, or moved here.' }
            'NtdsSettings' { Get-OADUCText 'No connection: the domain controller replicates from no other one (it is alone, or the KCC has not made them yet).' }
            default { '' }
        }
    }

    # A node of the tree by its key (Kind|DN); $null when the tree has none.
    function Find-SiteTreeNode {
        param([string]$Key)
        if (-not $sites.Root -or -not $Key) { return $null }
        $stack = [System.Collections.Generic.Stack[AvaloniaTreeNode]]::new()
        $stack.Push($sites.Root)
        while ($stack.Count) {
            $current = $stack.Pop()
            if ($current.Tag.Key -eq $Key.ToLowerInvariant()) { return $current }
            foreach ($child in $current.Children) { $stack.Push($child) }
        }
        $null
    }

    # The nodes above a node opened in the tree, from the top: their containers opened (the nodes,
    # PowerShell classes, do not tell the tree they changed).
    function Expand-SiteTreeNode {
        param([AvaloniaTreeNode]$Node)
        $path = [System.Collections.Generic.List[AvaloniaTreeNode]]::new()
        for ($walk = $Node; $walk; $walk = $walk.Parent) { $path.Insert(0, $walk) }
        foreach ($each in $path) {
            $each.IsExpanded = $true
            $container = try { $siteUi.siteTreeView.TreeContainerFromItem($each) } catch { $null }
            if ($container) { $container.IsExpanded = $true; $container.UpdateLayout() }
        }
    }

    # A node selected in the tree by its key, its parents opened; $null when the tree has none.
    function Select-SiteNode {
        param([string]$Key)
        $node = Find-SiteTreeNode -Key $Key
        if (-not $node) { return $null }
        if ($node.Parent) { Expand-SiteTreeNode -Node $node.Parent }
        $siteUi.siteTreeView.SelectedItem = $node
        $node
    }

    # The tree built again from the topology read; the node of the same key selected again, else the
    # sites.
    function Update-SiteTree {
        param([string]$Key)
        $title = if ($sites.Directory) { $sites.Directory.DomainName } else { '' }
        $sites.Root = if ($sites.Topology) { New-OADUCSiteTree -Title $title -Topology $sites.Topology }
        # Typed: a node that went through a pipeline is wrapped (a PSObject), which the tree cannot bind.
        $siteUi.siteTreeView.ItemsSource = [AvaloniaTreeNode[]]@(if ($sites.Root) { $sites.Root })
        $siteUi.treeEmptyTextBlock.IsVisible = -not $sites.Root
        $siteUi.treeEmptyTextBlock.Text = if ($sites.ReadError) { Get-OADUCText 'The sites could not be read: {0}' $sites.ReadError } else { '' }
        if (-not $sites.Root) { Show-SiteNode -Node $null; return }
        if ($Key -and (Select-SiteNode -Key $Key)) { return }
        $null = Select-SiteNode -Key 'Sites'
    }

    # A double-click on a row: a folder, a site, a transport, a server or its NTDS Settings opened in
    # the tree.
    function Open-SiteRow {
        param([AvaloniaSiteRow]$Row)
        if (-not $Row -or -not $sites.Node) { return }
        $key = switch ($Row.Kind) {
            'Folder' {
                $child = @($sites.Node.Children | Where-Object { $_.Tag.Kind -eq $Row.Item })[0]
                if ($child) { $child.Tag.Key }
            }
            'Site' { "Site|$($Row.Item.DistinguishedName)" }
            'Transport' { "Transport|$($Row.Item.DistinguishedName)" }
            'Server' { "Server|$($Row.Item.DistinguishedName)" }
            'NtdsSettings' { "NtdsSettings|$($Row.Item.DistinguishedName)" }
        }
        if ($key) { $null = Select-SiteNode -Key $key }
    }

    # The subtitle, the banners and the status bar, for the domain shown.
    function Update-SiteHeader {
        $directory = $sites.Directory
        $siteUi.subtitleTextBlock.Text = if (-not $directory) { Get-OADUCText 'The domain could not be read: {0}' $sites.DirectoryError }
        elseif ($directory.IsDemonstration) { Get-OADUCText 'Demonstration: the sample domain {0}' $directory.DomainName }
        elseif ($directory -is [OADUCLdapDirectory]) {
            (Get-OADUCText '{0} - {1} ({2})' $directory.DomainName $directory.Server $directory.ServerType) + $(if ($directory.Account) { ' - ' + (Get-OADUCText 'Connected as {0}' $directory.Account) })
        } else { Get-OADUCText '{0} - read from a file' $directory.DomainName }
        $siteUi.demoBanner.IsVisible = [bool]($directory -and $directory.IsDemonstration)
        $siteUi.refreshButton.IsEnabled = [bool]($directory -or $sites.DomainParameters.Count -or (Get-OADUCPlatform).DomainName)
        $siteUi.statusBarList.ItemsSource = @(Get-OADUCStatusBarItem -Platform (Get-OADUCPlatform) -Directory $directory -DirectoryError $sites.DirectoryError) + @($sites.VersionItems)
    }

    # Refresh (F5): the domain read again from its domain controller, then its sites; the node shown
    # stays.
    function Invoke-SiteRefresh {
        $key = if ($sites.Node) { $sites.Node.Tag.Key }
        $directory = $sites.Directory
        if (-not $directory -or $directory -is [OADUCLdapDirectory]) {
            $read = @{}
            if ($directory) {
                $read.Server = $directory.Server
                if ($directory.Credential) { $read.Credential = $directory.Credential }
                if ($directory.UseSsl) { $read.UseSsl = $true }
                if ($directory.Port) { $read.Port = $directory.Port }
            } else {
                foreach ($name in $sites.DomainParameters.Keys) { $read[$name] = $sites.DomainParameters[$name] }
            }
            try {
                $sites.Directory = Get-OADUCDirectory @read -ErrorAction Stop -WarningAction SilentlyContinue
                $sites.DirectoryError = $null
                Use-OADUCDomainConfiguration -Directory $sites.Directory
            } catch {
                $message = $_.Exception.GetBaseException().Message
                Write-OADUCLogEntry -Level Error -Source 'Sites' -Message 'The domain cannot be read again.' -ErrorRecord $_
                if (-not $directory) { $sites.DirectoryError = $message; Read-SiteTopology; Update-SiteHeader; Update-SiteTree; return }
                Show-SiteStatus -Text (Get-OADUCText 'The domain could not be read again: {0}' $message) -Problem
                return
            }
        }
        Read-SiteTopology
        Update-SiteHeader
        Update-SiteTree -Key $key
        if (-not $sites.ReadError) {
            Show-SiteStatus -Text (Get-OADUCText 'The domain is read again from {0}, at {1}.' $(if ($sites.Directory -is [OADUCLdapDirectory]) { $sites.Directory.Server } else { $sites.Directory.Source }) (Get-Date).ToString('T'))
        }
    }

    # The items of a menu for where it is opened; $false when it has nothing to show.
    function Update-SiteMenu {
        param([string]$Prefix)
        foreach ($name in 'NewSite', 'NewSubnet', 'NewSiteLink', 'NewSiteLinkBridge', 'NewConnection', 'Move', 'Rename', 'Delete', 'Properties') { $siteUi["$Prefix$($name)MenuItem"].IsVisible = $false }
        Update-OADUCMenuSeparator -Menu $siteUi["$($Prefix)ContextMenu"]
    }

    # Theme: the one of the session, the same in every window (OADUCTheme.ps1).
    Register-OADUCThemeWindow -Window $siteWindow -ToggleText $siteUi.themeToggleText -ToggleIcon $siteUi.themeToggleIcon
    $siteUi.themeToggleButton.Add_Click({ Switch-OADUCTheme })
    $siteUi.refreshButton.Add_Click({ Invoke-SiteRefresh })
    $siteWindow.add_KeyDown({
            param($control, $e)
            if ($e.Key -eq [Avalonia.Input.Key]::F5) { Invoke-SiteRefresh; $e.Handled = $true }
        })
    $siteUi.siteTreeView.add_SelectionChanged({ Show-SiteNode -Node $siteUi.siteTreeView.SelectedItem })
    $siteUi.siteGrid.add_DoubleTapped({ Open-SiteRow -Row $siteUi.siteGrid.SelectedItem })
    foreach ($prefix in 'tree', 'row') {
        $siteUi["$($prefix)ContextMenu"].Tag = $prefix
        $siteUi["$($prefix)ContextMenu"].add_Opening({ param($menu, $e) if (-not (Update-SiteMenu -Prefix $menu.Tag)) { $e.Cancel = $true } })
    }

    Read-SiteTopology
    Update-SiteHeader
    Update-SiteTree
    if ($Site -and $sites.Topology) {
        $found = @($sites.Topology.Sites | Where-Object { [string]::Equals($_.Name, $Site, [System.StringComparison]::OrdinalIgnoreCase) })[0]
        if ($found) { $null = Select-SiteNode -Key "Site|$($found.DistinguishedName)" }
    }
    Show-OADUCWindow -Window $siteWindow

    $onShownState = @{ Error = $null }
    if ($OnShown) {
        $controls = @{
            Window = $siteWindow; Sites = $sites; Refresh = ${function:Invoke-SiteRefresh}; SelectNode = ${function:Select-SiteNode}; OpenRow = ${function:Open-SiteRow}
            ShowNode = ${function:Show-SiteNode}; UpdateMenu = ${function:Update-SiteMenu}
        }
        foreach ($controlName in $siteUi.Keys) { $controls[$controlName] = $siteUi[$controlName] }
        [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                try { & $OnShown $controls } catch { $onShownState.Error = $_ } finally { $siteWindow.Close() }
            })
    }

    Invoke-OADUCWindowLoop -Window $siteWindow -KeepOpenOnError:(-not $OnShown)

    if ($onShownState.Error) { throw $onShownState.Error }
}
