<#
    Private implementation of Show-OADUCSitesAndServices: the console of the sites of a forest, as
    Active Directory Sites and Services (dssite.msc), over LDAP. The tree: the forest, Sites, its
    Inter-Site Transports (IP, SMTP), its Subnets, each site, its Servers, each server and its NTDS
    Settings; the list: what the node selected holds, its columns by the kind of the node (a
    double-click on a folder, a site, a transport, a server or its NTDS Settings opens it). Refresh
    (F5) reads the forest again. Replicate Now, on a connection, a domain controller, a site or the
    sites, makes the domain controllers take the changes of their partners
    (New-OADUCReplicationWindow).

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
    $siteWindow = New-HMADConsoleWindow -Xaml (ConvertTo-OADUCLocalizedXaml -Xaml $xaml)
    Set-OADUCWindowIcon -Window $siteWindow
    $siteUi = Get-OADUCAvaloniaNamedControl -Root $siteWindow -Xaml $xaml
    $siteUi.logoImage.Source = New-OADUCLogoBitmap
    $siteRed = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438'))
    $siteGreen = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#107C10'))

    # Directory: the domain; Topology: the sites of its forest (ReadError: why not); Root: the root
    # of the tree; Node: the node shown.
    $sites = @{
        Directory = $Directory; DirectoryError = $DirectoryError; DomainParameters = $DomainParameters; Topology = $null; ReadError = $null
        Root = $null; Node = $null; VersionItems = @(Get-OADUCVersionStatusItem); EditorWindow = $null; ActionWindow = $null; LastKind = $null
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
        param([OADUCAvaloniaTreeNode]$Node)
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
        }
        # The widths once the columns shown are known, the first one first: the DataGrid gives a
        # star column set last only what the others leave.
        for ($index = 0; $index -lt 5; $index++) {
            $siteUi.siteGrid.Columns[$index].Width = [Avalonia.Controls.DataGridLength]::new($widths[$index], [Avalonia.Controls.DataGridLengthUnitType]::Star)
        }
        $rows = [OADUCAvaloniaSiteRow[]]@(Get-OADUCSiteRow -Tag $Node.Tag -Topology $sites.Topology)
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
        $stack = [System.Collections.Generic.Stack[OADUCAvaloniaTreeNode]]::new()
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
        param([OADUCAvaloniaTreeNode]$Node)
        $path = [System.Collections.Generic.List[OADUCAvaloniaTreeNode]]::new()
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
        $siteUi.siteTreeView.ItemsSource = [OADUCAvaloniaTreeNode[]]@(if ($sites.Root) { $sites.Root })
        $siteUi.treeEmptyTextBlock.IsVisible = -not $sites.Root
        $siteUi.treeEmptyTextBlock.Text = if ($sites.ReadError) { Get-OADUCText 'The sites could not be read: {0}' $sites.ReadError } else { '' }
        if (-not $sites.Root) { Show-SiteNode -Node $null; return }
        if ($Key -and (Select-SiteNode -Key $Key)) { return }
        $null = Select-SiteNode -Key 'Sites'
    }

    # A double-click on a row: a folder, a site, a transport, a server or its NTDS Settings opened in
    # the tree.
    function Open-SiteRow {
        param([OADUCAvaloniaSiteRow]$Row)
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
        if ($key) { $null = Select-SiteNode -Key $key; return }
        # An object that holds nothing: its properties, as Active Directory Sites and Services.
        if ($Row.Kind -in 'SiteLink', 'SiteLinkBridge', 'Subnet', 'SiteSettings', 'Connection') { Open-SiteObjectWindow -Kind $Row.Kind -Item $Row.Item }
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
    # -Connection: another domain, or another domain controller (the bar of the connection), in place of
    # the one shown; it throws, and nothing changed, when it cannot be read.
    function Invoke-SiteRefresh {
        param([hashtable]$Connection)
        $key = if ($sites.Node) { $sites.Node.Tag.Key }
        $directory = $sites.Directory
        if ($Connection -or -not $directory -or $directory -is [OADUCLdapDirectory]) {
            $read = if ($Connection) { $Connection } else { Get-HMADConnectionParameter -Directory $directory -DomainParameters $sites.DomainParameters }
            try {
                $sites.Directory = Get-OADUCDirectory @read -ErrorAction Stop -WarningAction SilentlyContinue
                $sites.DirectoryError = $null
                Use-OADUCDomainConfiguration -Directory $sites.Directory
            } catch {
                $message = $_.Exception.GetBaseException().Message
                Write-OADUCLogEntry -Level Error -Source 'Sites' -Message 'The domain cannot be read again.' -ErrorRecord $_
                if ($Connection) { throw }
                if (-not $directory) { $sites.DirectoryError = $message; Read-SiteTopology; Update-SiteHeader; Update-SiteTree; return }
                Show-SiteStatus -Text (Get-OADUCText 'The domain could not be read again: {0}' $message) -Problem
                return
            }
            if ($Connection) {
                $sites.DomainParameters = $Connection
            }
        }
        Read-SiteTopology
        Update-SiteHeader
        Update-SiteTree -Key $key
        if (-not $sites.ReadError) {
            Show-SiteStatus -Text (Get-OADUCText 'The domain is read again from {0}, at {1}.' $(if ($sites.Directory -is [OADUCLdapDirectory]) { $sites.Directory.Server } else { $sites.Directory.Source }) (Get-Date).ToString('T'))
        }
        Update-HMADConnectionBar -Bar $connectionBar
    }

    # What a menu acts on: Place, the kind of the node where new objects go; Kind and Item, the
    # object clicked (a row of the list, else the node of the tree); Rows, the rows clicked.
    function Get-SiteMenuTarget {
        param([string]$Prefix)
        $node = if ($Prefix -eq 'tree') { $siteUi.siteTreeView.SelectedItem } else { $sites.Node }
        $rows = if ($Prefix -eq 'row') { @($siteUi.siteGrid.SelectedItems | Where-Object { $_ -is [OADUCAvaloniaSiteRow] }) } else { @() }
        $place = if ($node -is [OADUCAvaloniaTreeNode]) { $node.Tag.Kind }
        $kind = $null
        $item = $null
        if ($rows.Count -eq 1) {
            $kind = $rows[0].Kind
            $item = $rows[0].Item
            # A folder clicked: the new objects go in it.
            if ($kind -eq 'Folder') { $place = $item }
        } elseif ($Prefix -eq 'tree' -and $node -is [OADUCAvaloniaTreeNode]) {
            $kind = $node.Tag.Kind
            $item = switch ($kind) { 'Site' { $node.Tag.Site } 'Transport' { $node.Tag.Transport } { $_ -in 'Server', 'NtdsSettings' } { $node.Tag.Server } }
        }
        # The transport where new site links go; the domain controller where new connections go.
        $transport = if ($kind -eq 'Transport') { $item } elseif ($place -eq 'Transport' -and $node.Tag.Transport) { $node.Tag.Transport }
        $server = if ($kind -eq 'NtdsSettings') { $item } elseif ($place -eq 'NtdsSettings' -and $node.Tag.Server) { $node.Tag.Server }
        @{ Node = $node; Place = $place; Kind = $kind; Item = $item; Rows = $rows; Transport = $transport; Server = $server }
    }

    # What Replicate Now does where a menu is opened: its Header; Destination, the domain controllers
    # that take the changes; Source, those they are taken from (none: the partners of each one).
    # $null where there is nothing to replicate.
    function Get-SiteReplicationTarget {
        param([hashtable]$Target)
        $servers = @($sites.Topology.Servers | Where-Object IsDomainController)
        $kind = $Target.Kind
        # A click beside the rows: on what the list shows.
        if (-not $kind -and -not $Target.Rows.Count) { $kind = $Target.Place }
        switch ($kind) {
            'Connection' {
                $parent = [OADUCDirectory]::GetParentDistinguishedName($Target.Item.DistinguishedName)
                $to = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $parent)
                $from = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $Target.Item.FromServerDistinguishedName)
                if ($to.Count -and $from.Count) { return @{ Header = Get-OADUCText 'Replicate Now'; Title = Get-OADUCText '{0} replicates from {1}' $to[0].Name $from[0].Name; Destination = $to; Source = $from } }
            }
            { $_ -in 'Server', 'NtdsSettings' } {
                $item = if ($Target.Item) { $Target.Item } else { $Target.Server }
                $to = @($servers | Where-Object { $item -and $_.DistinguishedName -eq $item.DistinguishedName })
                if ($to.Count -and $servers.Count -gt 1) { return @{ Header = Get-OADUCText 'Replicate Now from All Its Partners'; Title = Get-OADUCText '{0} replicates from all its partners' $to[0].Name; Destination = $to; Source = @() } }
            }
            { $_ -in 'Site', 'Servers' } {
                $site = if ($Target.Item -is [OADUCReplicationSite]) { $Target.Item } elseif ($Target.Node -is [OADUCAvaloniaTreeNode]) { $Target.Node.Tag.Site }
                $to = @($servers | Where-Object { $site -and $_.Site -eq $site.Name })
                if ($to.Count -and $servers.Count -gt 1) { return @{ Header = Get-OADUCText 'Replicate Now All the Domain Controllers of the Site'; Title = Get-OADUCText 'The domain controllers of {0} replicate from all their partners' $site.Name; Destination = $to; Source = @() } }
            }
            { $_ -in 'Root', 'Sites' } {
                if ($servers.Count -gt 1) { return @{ Header = Get-OADUCText 'Replicate Now All the Domain Controllers'; Title = Get-OADUCText 'Every domain controller of the forest replicates from all its partners'; Destination = $servers; Source = @() } }
            }
        }
        $null
    }

    # Replicate Now: what to ask worked out from the topology, then the window that asks for it.
    function Open-SiteReplication {
        param([hashtable]$Replication)
        if (-not $Replication) { return }
        if ($sites.ActionWindow -and $sites.ActionWindow.IsVisible) { $sites.ActionWindow.Activate(); return }
        Show-SiteStatus -Text ''
        try { $request = [OADUCReplicationRequest[]]@(Get-OADUCReplicationRequest -Directory $sites.Directory -Destination $Replication.Destination -Source $Replication.Source) }
        catch {
            Write-OADUCLogEntry -Level Error -Source 'Sites' -Message 'What to replicate cannot be worked out.' -ErrorRecord $_
            Show-SiteStatus -Text $_.Exception.GetBaseException().Message -Problem
            return
        }
        if (-not $request.Count) { Show-SiteStatus -Text (Get-OADUCText 'There is nothing to replicate: no other domain controller has the same naming contexts.') -Problem; return }
        $window = New-OADUCReplicationWindow -Directory $sites.Directory -Request $request -Title $Replication.Title -OnDone {
            param($Result)
            # The configuration may have been replicated: the sites read again.
            Update-SiteAfterChange -Key $(if ($sites.Node) { $sites.Node.Tag.Key }) -Text (Get-OADUCReplicationSummary -Result $Result)
            if (@($Result | Where-Object Status -EQ 'Failed').Count -or -not @($Result | Where-Object Status -EQ 'Success').Count) { Show-SiteStatus -Text (Get-OADUCReplicationSummary -Result $Result) -Problem }
        }
        $sites.ActionWindow = $window
        $window.add_Closed({ param($closed) if ([object]::ReferenceEquals($sites.ActionWindow, $closed)) { $sites.ActionWindow = $null } })
        $window.Show($siteWindow)
    }

    # The items of a menu for where it is opened: the new objects where they go, what can be done
    # to the object clicked; $false when it has nothing to show.
    function Update-SiteMenu {
        param([string]$Prefix)
        $target = Get-SiteMenuTarget -Prefix $Prefix
        $writable = [bool]($sites.Directory -and -not $sites.Directory.IsReadOnly -and $sites.Topology)
        $one = $Prefix -eq 'tree' -or $target.Rows.Count -le 1
        $siteUi["$($Prefix)NewSiteMenuItem"].IsVisible = $writable -and $one -and $target.Place -eq 'Sites' -and $target.Kind -notin 'Subnets', 'Transports'
        $siteUi["$($Prefix)NewSubnetMenuItem"].IsVisible = $writable -and $one -and $target.Place -eq 'Subnets'
        $siteUi["$($Prefix)NewSiteLinkMenuItem"].IsVisible = $writable -and $one -and [bool]$target.Transport
        $siteUi["$($Prefix)NewSiteLinkBridgeMenuItem"].IsVisible = $writable -and $one -and [bool]$target.Transport
        $siteUi["$($Prefix)NewConnectionMenuItem"].IsVisible = $writable -and $one -and [bool]$target.Server
        # Replicate Now: a connection, a domain controller from all its partners, those of a site, all.
        $replicated = if ($one) { Get-SiteReplicationTarget -Target $target }
        $siteUi["$($Prefix)ReplicateMenuItem"].IsVisible = $writable -and [bool]$replicated
        if ($replicated) { $siteUi["$($Prefix)ReplicateMenuItem"].Header = $replicated.Header }
        $siteUi["$($Prefix)MoveMenuItem"].IsVisible = $writable -and $target.Kind -eq 'Server'
        $siteUi["$($Prefix)RenameMenuItem"].IsVisible = $writable -and $target.Kind -in 'Site', 'SiteLink', 'SiteLinkBridge', 'Connection'
        $siteUi["$($Prefix)DeleteMenuItem"].IsVisible = $writable -and $target.Kind -in 'Site', 'Subnet', 'SiteLink', 'SiteLinkBridge', 'Connection'
        $siteUi["$($Prefix)PropertiesMenuItem"].IsVisible = [bool]$sites.Topology -and $target.Kind -in 'Site', 'Subnet', 'SiteLink', 'SiteLinkBridge', 'Transport', 'SiteSettings', 'Server', 'NtdsSettings', 'Connection'
        Update-OADUCMenuSeparator -Menu $siteUi["$($Prefix)ContextMenu"]
    }

    # The topology read again after a change, the node of $Key selected again; what was done said.
    function Update-SiteAfterChange {
        param([string]$Key, [string]$Text)
        Read-SiteTopology
        Update-SiteTree -Key $Key
        Show-SiteStatus -Text $Text
    }

    # The key of the node to show after a change of an object: the node of the object when it is
    # one (renamed: its new DN), else the node shown.
    function Get-SiteNodeKey {
        param([string]$Kind, [string]$DistinguishedName)
        if ($Kind -eq 'MoveServer') { $Kind = 'Server' }
        if ($Kind -in 'Site', 'Server', 'Transport' -and $DistinguishedName) {
            $shown = if ($sites.Node) { $sites.Node.Tag.Kind }
            # The list of the parent stays when the object was changed from it.
            if ($shown -ne $Kind) { return $sites.Node.Tag.Key }
            return "$Kind|$DistinguishedName"
        }
        if ($sites.Node) { $sites.Node.Tag.Key }
    }

    # The window of an object of the sites: new, its properties, or the move of a server.
    function Open-SiteObjectWindow {
        param([string]$Kind, [object]$Item, [object]$Context)
        if (-not $sites.Directory -or -not $sites.Topology) { return }
        if ($sites.EditorWindow -and $sites.EditorWindow.IsVisible) { $sites.EditorWindow.Activate(); return }
        Show-SiteStatus -Text ''
        $window = New-OADUCSiteObjectWindow -Directory $sites.Directory -Kind $Kind -Item $Item -Context $Context -OnSaved {
            param($Saved)
            Update-SiteAfterChange -Key (Get-SiteNodeKey -Kind $sites.LastKind -DistinguishedName $Saved) -Text (Get-OADUCText 'Saved: {0}.' ([OADUCDirectory]::GetRdnValue($Saved)))
        }
        $sites.LastKind = $Kind
        $sites.EditorWindow = $window
        $window.add_Closed({ param($closed) if ([object]::ReferenceEquals($sites.EditorWindow, $closed)) { $sites.EditorWindow = $null } })
        $window.Show($siteWindow)
    }

    # Rename of a site, a site link, a bridge or a connection.
    function Show-SiteRename {
        param([string]$Kind, [object]$Item)
        Show-SiteStatus -Text ''
        $action = New-OADUCObjectActionWindow -Kind Rename -Icon 'rename' -Title (Get-OADUCText 'Rename') -Name $Item.Name -Message (Get-OADUCText 'The new name of {0}:' $Item.Name) -Directory $sites.Directory -FormName 'RenameObject' -DistinguishedName $Item.DistinguishedName -Context @{ Kind = $Kind; Item = $Item } -OnAccept {
            param($Answer, $Context)
            $topology = $sites.Directory.ReadReplicationTopology()
            $found = Resolve-OADUCReplicationItem -Topology $topology -Kind $Context.Kind -Identity $Context.Item.DistinguishedName
            $setting = @{ NewName = $Answer }
            $plan = switch ($Context.Kind) {
                'Site' { Get-OADUCSetReplicationSitePlan -Topology $topology -Site $found -Setting $setting }
                'SiteLink' { Get-OADUCSetReplicationSiteLinkPlan -Topology $topology -SiteLink $found -Setting $setting }
                'SiteLinkBridge' { Get-OADUCSetReplicationSiteLinkBridgePlan -Topology $topology -SiteLinkBridge $found -Setting $setting }
                'Connection' { Get-OADUCSetReplicationConnectionPlan -Topology $topology -Connection $found -Setting $setting }
            }
            Invoke-OADUCReplicationPlan -Directory $sites.Directory -Plan $plan
            Update-SiteAfterChange -Key (Get-SiteNodeKey -Kind $Context.Kind -DistinguishedName (Get-OADUCReplicationPlanResult -Plan $plan)) -Text (Get-OADUCText 'Renamed: {0}.' $Answer)
        }
        $sites.ActionWindow = $action
        $action.add_Closed({ param($closed) if ([object]::ReferenceEquals($sites.ActionWindow, $closed)) { $sites.ActionWindow = $null } })
        $action.Show($siteWindow)
    }

    # Delete of a site, a subnet, a site link, a bridge or a connection, once confirmed.
    function Show-SiteDelete {
        param([string]$Kind, [object]$Item)
        Show-SiteStatus -Text ''
        $name = if ($Kind -eq 'Connection' -and $Item.IsGenerated) { Get-OADUCText 'the connection from {0}' $Item.FromServer } else { $Item.Name }
        $message = switch ($Kind) {
            'Site' { Get-OADUCText 'Do you want to delete the site {0}? It is taken out of its site links, its subnets are left in no site, and its NTDS Site Settings and Servers are deleted with it.' $name }
            'SiteLink' { Get-OADUCText 'Do you want to delete the site link {0}? Its sites no longer replicate through it.' $name }
            'Connection' { Get-OADUCText 'Do you want to delete {0}? The domain controller no longer replicates by it (the KCC makes again the connections it needs).' $name }
            default { Get-OADUCText 'Do you want to delete {0}?' $name }
        }
        $action = New-OADUCObjectActionWindow -Kind Confirm -Icon 'delete' -Title (Get-OADUCText 'Active Directory Sites and Services') -Message $message -Context @{ Kind = $Kind; Item = $Item } -OnAccept {
            param($Answer, $Context)
            $topology = $sites.Directory.ReadReplicationTopology()
            $found = Resolve-OADUCReplicationItem -Topology $topology -Kind $Context.Kind -Identity $Context.Item.DistinguishedName
            $plan = switch ($Context.Kind) {
                'Site' { Get-OADUCRemoveReplicationSitePlan -Topology $topology -Site $found }
                'Subnet' { Get-OADUCRemoveReplicationSubnetPlan -Subnet $found }
                'SiteLink' { Get-OADUCRemoveReplicationSiteLinkPlan -Topology $topology -SiteLink $found }
                'SiteLinkBridge' { Get-OADUCRemoveReplicationSiteLinkBridgePlan -SiteLinkBridge $found }
                'Connection' { Get-OADUCRemoveReplicationConnectionPlan -Connection $found }
            }
            Invoke-OADUCReplicationPlan -Directory $sites.Directory -Plan $plan
            # The node of a site deleted: the sites shown.
            $key = if ($Context.Kind -eq 'Site' -and $sites.Node -and $sites.Node.Tag.Key -like "*|$($Context.Item.DistinguishedName.ToLowerInvariant())") { 'Sites' } elseif ($sites.Node) { $sites.Node.Tag.Key }
            Update-SiteAfterChange -Key $key -Text (Get-OADUCText 'Deleted: {0}.' $Context.Item.Name)
        }
        $sites.ActionWindow = $action
        $action.add_Closed({ param($closed) if ([object]::ReferenceEquals($sites.ActionWindow, $closed)) { $sites.ActionWindow = $null } })
        $action.Show($siteWindow)
    }

    # A click on an item of a menu: what it does where the menu was opened.
    function Invoke-SiteMenu {
        param([string]$Prefix, [string]$Action)
        $target = Get-SiteMenuTarget -Prefix $Prefix
        switch ($Action) {
            'NewSite' { Open-SiteObjectWindow -Kind Site }
            'NewSubnet' { Open-SiteObjectWindow -Kind Subnet }
            'NewSiteLink' { Open-SiteObjectWindow -Kind SiteLink -Context $target.Transport.Name }
            'NewSiteLinkBridge' { Open-SiteObjectWindow -Kind SiteLinkBridge -Context $target.Transport.Name }
            'NewConnection' { Open-SiteObjectWindow -Kind Connection -Context $target.Server }
            'Replicate' { Open-SiteReplication -Replication (Get-SiteReplicationTarget -Target $target) }
            'Move' { Open-SiteObjectWindow -Kind MoveServer -Item $target.Item }
            'Rename' { Show-SiteRename -Kind $target.Kind -Item $target.Item }
            'Delete' { Show-SiteDelete -Kind $target.Kind -Item $target.Item }
            'Properties' { Open-SiteObjectWindow -Kind $target.Kind -Item $target.Item }
        }
    }

    # Theme: the one of the session, the same in every window (OADUCTheme.ps1).
    Register-OADUCThemeWindow -Window $siteWindow -ToggleText $siteUi.themeToggleText -ToggleIcon $siteUi.themeToggleIcon
    $siteUi.themeToggleButton.Add_Click({ Switch-OADUCTheme })
    $siteUi.refreshButton.Add_Click({ Invoke-SiteRefresh })
    (Get-HMADKeyTarget -Window $siteWindow).add_KeyDown({
            param($control, $e)
            if ($e.Key -eq [Avalonia.Input.Key]::F5) { Invoke-SiteRefresh; $e.Handled = $true }
        })
    $siteUi.siteTreeView.add_SelectionChanged({ Show-SiteNode -Node $siteUi.siteTreeView.SelectedItem })
    $siteUi.siteGrid.add_DoubleTapped({ Open-SiteRow -Row $siteUi.siteGrid.SelectedItem })
    foreach ($prefix in 'tree', 'row') {
        $siteUi["$($prefix)ContextMenu"].Tag = $prefix
        $siteUi["$($prefix)ContextMenu"].add_Opening({ param($menu, $e) if (-not (Update-SiteMenu -Prefix $menu.Tag)) { $e.Cancel = $true } })
        foreach ($action in 'NewSite', 'NewSubnet', 'NewSiteLink', 'NewSiteLinkBridge', 'NewConnection', 'Replicate', 'Move', 'Rename', 'Delete', 'Properties') {
            $item = $siteUi["$prefix$($action)MenuItem"]
            $item.Tag = @{ Prefix = $prefix; Action = $action }
            $item.Add_Click({ param($control) Invoke-SiteMenu -Prefix $control.Tag.Prefix -Action $control.Tag.Action })
        }
    }

    Read-SiteTopology
    Update-SiteHeader
    Update-SiteTree
    if ($Site -and $sites.Topology) {
        $found = @($sites.Topology.Sites | Where-Object { [string]::Equals($_.Name, $Site, [System.StringComparison]::OrdinalIgnoreCase) })[0]
        if ($found) { $null = Select-SiteNode -Key "Site|$($found.DistinguishedName)" }
    }
    # The bar of the connection: another domain, or another domain controller, in place of this one.
    $connectionBar = Register-HMADConsoleConnection -Window $siteWindow -DomainParameters $sites.DomainParameters -Inline:([bool]$OnShown) -Contract @{
        Directory = { $sites.Directory }
        Change    = { param($Parameters) Invoke-SiteRefresh -Connection $Parameters }
    }
    Show-OADUCWindow -Window $siteWindow

    $onShownState = @{ Error = $null }
    if ($OnShown) {
        $controls = @{
            Window = $siteWindow; Sites = $sites; Refresh = ${function:Invoke-SiteRefresh}; SelectNode = ${function:Select-SiteNode}; OpenRow = ${function:Open-SiteRow}
            ShowNode = ${function:Show-SiteNode}; UpdateMenu = ${function:Update-SiteMenu}; InvokeMenu = ${function:Invoke-SiteMenu}; MenuTarget = ${function:Get-SiteMenuTarget}
        }
        foreach ($controlName in $siteUi.Keys) { $controls[$controlName] = $siteUi[$controlName] }
        [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                try { & $OnShown $controls } catch { $onShownState.Error = $_ } finally { $siteWindow.Close() }
            })
    }

    Invoke-OADUCWindowLoop -Window $siteWindow -KeepOpenOnError:(-not $OnShown)

    if ($onShownState.Error) { throw $onShownState.Error }
}
