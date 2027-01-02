<#
    The bar of the connection, above every console that reads a domain, in its own window or in the
    window of Start-HMAD: the domain, its domain controller and, when it is not the one of the
    session, the account. Change... opens it: the name of a domain, its domain controllers (the PDC
    emulator, as when none is chosen, or another one, listed or typed), Connect.

    One bar for all: New-HMADConsoleWindow puts it around the content of the console, hidden until
    the console says how it changes its domain (Register-HMADConsoleConnection). What is slow (the
    DNS, a domain controller that does not answer, the list, the first reading of the domain) runs in
    a worker of the bar, made when it opens and removed when it closes: the window goes on.

    The domain is changed in place: what the console shows of the domain is read again, what does not
    depend on it stays. The console refuses while the domain shown is being changed or written from
    it: a window it opened, an operation that runs, a change typed and not saved. A connection that
    fails leaves everything as it was.

    The contract of a console, a hashtable:
        Directory  a block: the directory it has now, $null when it has none
        Change     a block, given the parameters of Get-OADUCDirectory or Get-PSGPODirectory (Server,
                   DomainName, Credential, UseSsl, Port): reads the domain, then shows it; it throws,
                   and has changed nothing, when it cannot. The bar is its second argument.
        Busy       a block: why the domain cannot be changed now, or nothing
        Lazy       $true for a console that reads its domain once something needs it: the domain is
                   shown by its name until then
        Note       what one should know to choose a domain controller, under the fields
        Async      $true when Change reads in the background of the console: it is given what was
                   asked as it is, and the console calls Complete-HMADConnectionChange once done

    The blocks of the contract run under the functions of this file and, in a window of its own, find
    the variables of the console by their names through them: the variables here have names no console
    has ($bar...).
#>

# The controls of the bar. The brushes are those of the window or of the page it is in.
function Get-HMADConnectionBarXaml {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    @"
<Border xmlns='https://github.com/avaloniaui'
        xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
        Name='connectionBar' IsVisible='False' Focusable='True' KeyboardNavigation.IsTabStop='False' Padding='16,5' BorderThickness='0,0,0,1'
        Background='{DynamicResource SecondaryBackgroundBrush}' BorderBrush='{DynamicResource BorderBrush}'>
    <StackPanel Spacing='8'>
        <Grid ColumnDefinitions='Auto,*,Auto'>
            <PathIcon Width='14' Height='14' Margin='0,0,8,0' VerticalAlignment='Center' Data='$(Get-PSGPOIconData -Name 'server')'
                      Foreground='{DynamicResource SecondaryTextBrush}'/>
            <TextBlock Grid.Column='1' Name='connectionTextBlock' FontSize='13' VerticalAlignment='Center' TextTrimming='CharacterEllipsis'
                       Foreground='{DynamicResource TextBrush}'/>
            <Button Grid.Column='2' Name='connectionChangeButton' Content='Change...' FontSize='13' Padding='12,3' Margin='12,0,0,0'
                    VerticalAlignment='Center' ToolTip.Tip='Another domain, or another domain controller'/>
        </Grid>
        <StackPanel Name='connectionPanel' IsVisible='False' Spacing='2' Margin='0,0,0,6'>
            <WrapPanel Orientation='Horizontal'>
                <StackPanel Spacing='3' Margin='0,0,10,6' Width='230'>
                    <TextBlock Name='connectionDomainLabel' Text='Domain' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    <TextBox Name='connectionDomainTextBox' Watermark='corp.contoso.com'/>
                </StackPanel>
                <StackPanel Spacing='3' Margin='0,0,10,6' Width='280'>
                    <TextBlock Name='connectionServerListLabel' Text='Domain controller' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    <ComboBox Name='connectionServerComboBox' HorizontalAlignment='Stretch' MaxDropDownHeight='320'/>
                </StackPanel>
                <StackPanel Name='connectionServerPanel' IsVisible='False' Spacing='3' Margin='0,0,10,6' Width='230'>
                    <TextBlock Name='connectionServerLabel' Text='Its name' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    <TextBox Name='connectionServerTextBox' Watermark='dc1.corp.contoso.com'/>
                </StackPanel>
                <StackPanel Orientation='Horizontal' Spacing='8' Margin='0,0,0,6' VerticalAlignment='Bottom'>
                    <Button Name='connectionConnectButton' Content='Connect' Classes='active'/>
                    <Button Name='connectionCancelButton' Content='Cancel'/>
                </StackPanel>
            </WrapPanel>
            <TextBlock Name='connectionNoteTextBlock' IsVisible='False' FontSize='12' TextWrapping='Wrap' Foreground='{DynamicResource SecondaryTextBrush}'/>
            <TextBlock Name='connectionAccountTextBlock' IsVisible='False' FontSize='12' TextWrapping='Wrap' Foreground='{DynamicResource SecondaryTextBrush}'/>
            <SelectableTextBlock Name='connectionMessageTextBlock' IsVisible='False' FontSize='13' TextWrapping='Wrap' MaxHeight='120'/>
        </StackPanel>
    </StackPanel>
</Border>
"@
}

# The content of a console under its bar; the bar alone without a content. The state of the bar goes
# with its controls (Tag), and with the panel returned (Get-HMADConnectionBar).
function New-HMADConnectionBar {
    [CmdletBinding()]
    param(
        # The content of the window of the console.
        $Content,
        # The window the console is in, and its page in the window of Start-HMAD.
        [Parameter(Mandatory)] $Window,
        [hashtable]$Page
    )

    $xaml = Get-HMADConnectionBarXaml
    $root = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse((ConvertTo-PSGPOLocalizedXaml -Xaml $xaml))
    $controls = Get-PSGPOAvaloniaNamedControl -Root $root -Xaml $xaml
    # Parameters: of the console now, for a tool opened from it; Target: the domain the bar read last;
    # Servers: the names of the list; ListName: the domain they are of; Operation: the number of the
    # last one asked, those before it are not waited for; Waiting: the next one.
    $bar = @{
        Window = $Window; Page = $Page; Ui = $controls; Contract = $null; Parameters = @{}; Asked = $null; Target = $null; Inline = $false
        Worker = $null; Operation = 0; Waiting = $null; Connecting = $false; Filling = $false; Servers = @(); ListName = $null; Timer = $null
    }
    foreach ($control in $controls.Values) { $control.Tag = $bar }
    # What a screen reader says of the fields.
    $labels = @{ connectionDomainTextBox = 'connectionDomainLabel'; connectionServerComboBox = 'connectionServerListLabel'; connectionServerTextBox = 'connectionServerLabel' }
    foreach ($name in $labels.Keys) { [Avalonia.Automation.AutomationProperties]::SetName($controls[$name], $controls[$labels[$name]].Text) }

    $controls.connectionChangeButton.Add_Click({
            param($control)
            if ($control.Tag.Ui.connectionPanel.IsVisible) { Close-HMADConnectionBar -Bar $control.Tag } else { Open-HMADConnectionBar -Bar $control.Tag }
        })
    $controls.connectionConnectButton.Add_Click({ param($control) Connect-HMADConnectionBar -Bar $control.Tag })
    $controls.connectionCancelButton.Add_Click({ param($control) Close-HMADConnectionBar -Bar $control.Tag })
    # The property, not TextChanged: it is raised at once, whoever sets the text.
    $controls.connectionDomainTextBox.add_PropertyChanged({
            param($control, $e)
            if ($e.Property -eq [Avalonia.Controls.TextBox]::TextProperty -and -not $control.Tag.Filling -and $control.Tag.Timer) { $control.Tag.Timer.Stop(); $control.Tag.Timer.Start() }
        })
    $controls.connectionDomainTextBox.add_LostFocus({ param($control) Read-HMADConnectionServerList -Bar $control.Tag })
    $controls.connectionServerComboBox.add_SelectionChanged({
            param($control)
            $another = $control.SelectedIndex -gt $control.Tag.Servers.Count
            $control.Tag.Ui.connectionServerPanel.IsVisible = $another
            # The role of a domain controller is cut in the closed list.
            [Avalonia.Controls.ToolTip]::SetTip($control, $control.SelectedItem)
            # A name given up for another choice: the list read next would choose it again.
            if (-not $another -and -not $control.Tag.Filling) { $control.Tag.Ui.connectionServerTextBox.Text = '' }
            if ($another -and -not $control.Tag.Filling) { $null = $control.Tag.Ui.connectionServerTextBox.Focus() }
        })
    # Enter connects, Escape closes; those of the list opened are its own.
    $root.add_KeyDown({
            param($control, $e)
            if ($e.Handled -or -not $control.Tag.Ui.connectionPanel.IsVisible) { return }
            if ($e.Key -eq [Avalonia.Input.Key]::Enter) { $e.Handled = $true; Connect-HMADConnectionBar -Bar $control.Tag }
            elseif ($e.Key -eq [Avalonia.Input.Key]::Escape) { $e.Handled = $true; Close-HMADConnectionBar -Bar $control.Tag }
        })

    $panel = [Avalonia.Controls.Grid]::new()
    $panel.Tag = $bar
    foreach ($height in [Avalonia.Controls.GridLength]::Auto, [Avalonia.Controls.GridLength]::new(1, [Avalonia.Controls.GridUnitType]::Star)) {
        $panel.RowDefinitions.Add([Avalonia.Controls.RowDefinition]::new($height))
    }
    $panel.Children.Add($root)
    if ($Content) {
        [Avalonia.Controls.Grid]::SetRow($Content, 1)
        $panel.Children.Add($Content)
    }
    $panel
}

# The bar of a console: of the page being built, of a page (its container), or of a window of its own.
function Get-HMADConnectionBar {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] $Window, [hashtable]$Page)

    if (-not $Page -and (Test-HMADConsoleBuilding) -and (Test-HMADHostWindow -Window $Window)) { $Page = $script:HMADHost.Building }
    $panel = if ($Page) { $Page.Container.Child } else { $Window.Content }
    if ($panel -is [Avalonia.Controls.Panel] -and $panel.Tag -is [hashtable] -and $panel.Tag.ContainsKey('Contract')) { $panel.Tag }
}

# Called by a console once its window is made: the bar is shown, and uses this contract (see the top
# of this file). Returns the bar, for Update-HMADConnectionBar when the console read its domain again.
function Register-HMADConsoleConnection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] $Window,
        # A page of the window of Start-HMAD; the one being built without it.
        [hashtable]$Page,
        [Parameter(Mandatory)] [hashtable]$Contract,
        # Server, DomainName, Credential, UseSsl: how the console was opened.
        [AllowNull()] [hashtable]$DomainParameters,
        # On the thread of the window (the GUI tests, whose mocks are in its runspace).
        [switch]$Inline
    )

    $bar = Get-HMADConnectionBar -Window $Window -Page $Page
    if (-not $bar) { return }
    $bar.Contract = $Contract
    $bar.Parameters = if ($DomainParameters) { $DomainParameters.Clone() } else { @{} }
    $bar.Inline = $Inline -or ($bar.Page -and $script:HMADHost.Inline)
    $bar.Ui.connectionBar.IsVisible = $true
    # A page is closed with the window of Start-HMAD, which closes its bars.
    if (-not $bar.Page) { $Window.add_Closed({ param($control) Stop-HMADConnectionBar -Bar (Get-HMADConnectionBar -Window $control) }) }
    Update-HMADConnectionBar -Bar $bar
    $bar
}

# What a console is connected to, as its bar and the window of Start-HMAD say it:
# Kind  Domain: read, or found by the bar; Name: a domain not read, known by its name only;
#       Failed: it could not be read; Sample: the directory of HMAD; Description: one read from a
#       file; None: nothing
function Get-HMADConnectionState {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    $barDirectory = & $Bar.Contract.Directory
    $barState = @{ Kind = 'None'; DomainName = ''; Server = ''; PdcEmulator = ''; Account = '' }
    if ($barDirectory -is [OADUCLdapDirectory] -or $barDirectory -is [GPOToolsLdapDirectory]) {
        $barState.Kind = 'Domain'
        foreach ($name in 'DomainName', 'Server', 'PdcEmulator') { $barState[$name] = "$($barDirectory.$name)" }
        if ($barDirectory.Credential) { $barState.Account = $barDirectory.Credential.UserName }
        return $barState
    }
    if ($barDirectory) {
        $barState.Kind = if ($barDirectory.IsDemonstration) { 'Sample' } else { 'Description' }
        $barState.DomainName = "$($barDirectory.DomainName)"
        return $barState
    }
    if ($Bar.Parameters.Credential) { $barState.Account = $Bar.Parameters.Credential.UserName }
    if ($Bar.Target) {
        $barState.Kind = 'Domain'
        foreach ($name in 'DomainName', 'Server', 'PdcEmulator') { $barState[$name] = "$($Bar.Target[$name])" }
        return $barState
    }
    $barState.DomainName = Get-HMADConnectionName -DomainParameters $Bar.Parameters
    if ($barState.DomainName) { $barState.Kind = if ($Bar.Contract.Lazy) { 'Name' } else { 'Failed' } }
    $barState
}

# The line of the bar: the domain and the domain controller of the console now.
function Update-HMADConnectionBar {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar)

    # While a connection is made, its end does it (Complete-HMADConnectionChange).
    if (-not $Bar -or -not $Bar.Contract -or $Bar.Connecting) { return }
    $barState = Get-HMADConnectionState -Bar $Bar
    $text = Format-HMADConnection -State $barState
    if ($barState.Account) { $text += ', ' + (Get-PSGPOText 'as {0}' $barState.Account) }
    $Bar.Ui.connectionTextBlock.Text = $text
    [Avalonia.Controls.ToolTip]::SetTip($Bar.Ui.connectionTextBlock, $text)
    # The header of the window of Start-HMAD, when this tool is the one shown.
    if ($Bar.Page -and $script:HMADHost -and $script:HMADHost.ConnectionChanged) { & $script:HMADHost.ConnectionChanged $Bar.Page }
}

# The text of a connection (Get-HMADConnectionState).
function Format-HMADConnection {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$State)

    switch ($State.Kind) {
        'Domain' {
            $text = '{0} - {1}' -f $State.DomainName, $State.Server
            if ($State.PdcEmulator -and [string]::Equals($State.PdcEmulator, $State.Server, [System.StringComparison]::OrdinalIgnoreCase)) { $text += ' ({0})' -f (Get-PSGPOText 'PDC emulator') }
            $text
        }
        'Name' { $State.DomainName }
        'Failed' { Get-PSGPOText '{0}: not connected' $State.DomainName }
        'Sample' { Get-PSGPOText 'No domain: the sample directory' }
        'Description' { Get-PSGPOText '{0}: a description read from a file' $State.DomainName }
        default { Get-PSGPOText 'Not connected to a domain' }
    }
}

# A message under the fields of the bar, in red for a problem.
function Set-HMADConnectionMessage {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar, [string]$Text, [switch]$Problem)

    $block = $Bar.Ui.connectionMessageTextBlock
    if ($Problem) { $block.Foreground = [Avalonia.Media.SolidColorBrush]::new([Avalonia.Media.Color]::Parse('#D13438')) }
    else { $block.ClearValue([Avalonia.Controls.TextBlock]::ForegroundProperty) }
    $block.Text = $Text
    $block.IsVisible = [bool]$Text
}

# The fields of the bar, on the domain shown.
function Open-HMADConnectionBar {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar)

    if (-not $Bar -or -not $Bar.Contract) { return }
    if ($Bar.Ui.connectionPanel.IsVisible) { $null = $Bar.Ui.connectionDomainTextBox.Focus(); return }
    $barState = Get-HMADConnectionState -Bar $Bar
    # Opened by the name of a domain controller and not read: the name of its domain is not known.
    $name = if ($barState.Kind -eq 'Domain') { $barState.DomainName } elseif ($barState.Kind -notin 'Sample', 'Description' -and ($Bar.Parameters.DomainName -or -not $Bar.Parameters.Server)) { $barState.DomainName } else { '' }
    $Bar.Filling = $true
    try {
        $Bar.Ui.connectionDomainTextBox.Text = $name
        $Bar.Ui.connectionServerTextBox.Text = if ($barState.Kind -ne 'Domain') { "$($Bar.Parameters.Server)" } else { '' }
        $Bar.Ui.connectionServerPanel.IsVisible = $false
    } finally { $Bar.Filling = $false }
    $account = if ($barState.Account) { $barState.Account } elseif ($Bar.Parameters.Credential) { $Bar.Parameters.Credential.UserName }
    $Bar.Ui.connectionAccountTextBlock.IsVisible = [bool]$account
    $Bar.Ui.connectionAccountTextBlock.Text = if ($account) { Get-PSGPOText 'The account {0}, given at the start, is used for this domain too.' $account } else { '' }
    $Bar.Ui.connectionNoteTextBlock.Text = "$($Bar.Contract.Note)"
    $Bar.Ui.connectionNoteTextBlock.IsVisible = [bool]$Bar.Contract.Note
    Set-HMADConnectionMessage -Bar $Bar
    $Bar.Ui.connectionPanel.IsVisible = $true
    if (-not $Bar.Inline) { $Bar.Worker = New-OADUCWindowWorker }
    # The list of a domain typed: once the typing stopped.
    $Bar.Timer = [Avalonia.Threading.DispatcherTimer]::new()
    $Bar.Timer.Interval = [TimeSpan]::FromMilliseconds(700)
    $Bar.Timer.Tag = $Bar
    $Bar.Timer.Add_Tick({ param($control) $control.Stop(); Read-HMADConnectionServerList -Bar $control.Tag })
    $Bar.ListName = $null
    Read-HMADConnectionServerList -Bar $Bar
    $null = $Bar.Ui.connectionDomainTextBox.Focus()
    $Bar.Ui.connectionDomainTextBox.SelectAll()
}

# What the bar runs is stopped, and its worker goes.
function Stop-HMADConnectionBar {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar)

    if (-not $Bar) { return }
    $Bar.Operation++
    $Bar.Waiting = $null
    if ($Bar.Timer) { $Bar.Timer.Stop(); $Bar.Timer.Tag = $null; $Bar.Timer = $null }
    if ($Bar.Worker) { Remove-OADUCWindowWorker -Worker $Bar.Worker; $Bar.Worker = $null }
}

# The bar back to its line. A connection being tried is left, unless the console reads it already
# (Async): it is cancelled there.
function Close-HMADConnectionBar {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar)

    if (-not $Bar -or ($Bar.Connecting -and $Bar.Contract.Async)) { return }
    Stop-HMADConnectionBar -Bar $Bar
    $Bar.Connecting = $false
    Set-HMADConnectionEnabled -Bar $Bar
    Set-HMADConnectionMessage -Bar $Bar
    # Hidden first: the field of the domain, left while it is shown, looks for its domain controllers.
    $barFocused = $Bar.Ui.connectionBar.IsKeyboardFocusWithin
    $Bar.Ui.connectionPanel.IsVisible = $false
    if ($barFocused) { $null = $Bar.Ui.connectionChangeButton.Focus() }
}

# The fields, while a connection is tried and after.
function Set-HMADConnectionEnabled {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    # A control that is disabled loses the focus, and the bar its keys: the bar itself has it meanwhile.
    # Not Cancel, which Enter still held would press.
    if ($Bar.Connecting -and $Bar.Ui.connectionBar.IsKeyboardFocusWithin) { $null = $Bar.Ui.connectionBar.Focus() }
    foreach ($name in 'connectionDomainTextBox', 'connectionServerComboBox', 'connectionServerTextBox', 'connectionConnectButton') { $Bar.Ui[$name].IsEnabled = -not $Bar.Connecting }
    $Bar.Ui.connectionCancelButton.IsEnabled = -not ($Bar.Connecting -and $Bar.Contract.Async)
    $Bar.Ui.connectionChangeButton.IsEnabled = $Bar.Ui.connectionCancelButton.IsEnabled
}

# The domain controllers of the list: the PDC emulator, whichever it is, first; then each one, those
# known marked; then one typed.
function Set-HMADConnectionServerList {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar, [AllowEmptyCollection()] [string[]]$Name = @(), [string]$PdcEmulator, [string]$Current)

    $Bar.Servers = @($Name)
    $items = @(Get-PSGPOText 'PDC emulator (automatic)') + @(foreach ($each in $Name) {
            $roles = @()
            if ($each -eq $PdcEmulator) { $roles += Get-PSGPOText 'PDC emulator' }
            if ($each -eq $Current) { $roles += Get-PSGPOText 'current' }
            if ($roles.Count) { '{0} ({1})' -f $each, ($roles -join ', ') } else { $each }
        }) + @(Get-PSGPOText 'Another one, by its name')
    $Bar.Filling = $true
    try {
        $typed = "$($Bar.Ui.connectionServerTextBox.Text)".Trim()
        $another = $Bar.Ui.connectionServerPanel.IsVisible
        $Bar.Ui.connectionServerComboBox.ItemsSource = $items
        # The one typed meanwhile stays, or the box to type it in; else the one the console was opened
        # with, or the automatic one.
        $chosen = if ($typed) { $typed } elseif (-not $another -and $Bar.Parameters.Server) { $Current }
        $index = 0
        for ($i = 0; $chosen -and $i -lt $Name.Count; $i++) { if ($Name[$i] -eq $chosen) { $index = $i + 1 } }
        $Bar.Ui.connectionServerComboBox.SelectedIndex = if (-not $index -and ($typed -or $another)) { $items.Count - 1 } else { $index }
    } finally { $Bar.Filling = $false }
}

# The domain controllers of the domain typed, read in the background: those of the domain shown, as
# it gives them, else as the DNS does. Nothing is said of a name that is not one yet: Connect does.
function Read-HMADConnectionServerList {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    if ($Bar.Timer) { $Bar.Timer.Stop() }
    $typed = "$($Bar.Ui.connectionDomainTextBox.Text)".Trim()
    if (-not $Bar.Ui.connectionPanel.IsVisible -or $Bar.Connecting -or $typed -eq $Bar.ListName) { return }
    # The domain controller the console was opened with is not one of another domain.
    if ($null -ne $Bar.ListName -and $Bar.Ui.connectionServerTextBox.Text -eq $Bar.Parameters.Server) { $Bar.Ui.connectionServerTextBox.Text = '' }
    $Bar.ListName = $typed
    Set-HMADConnectionServerList -Bar $Bar
    Set-HMADConnectionMessage -Bar $Bar
    if (-not $typed) { return }
    try { $typed = Resolve-HMADDnsName -Name $typed } catch { return }

    $barState = Get-HMADConnectionState -Bar $Bar
    $connected = @{}
    if ($barState.Kind -eq 'Domain' -and $barState.DomainName -eq $typed) { foreach ($name in 'DomainName', 'Server', 'PdcEmulator') { $connected[$name] = $barState[$name] } }
    $read = Get-HMADConnectionParameter -Directory (& $Bar.Contract.Directory) -DomainParameters $Bar.Parameters -DomainName $typed
    Set-HMADConnectionMessage -Bar $Bar -Text (Get-PSGPOText 'Looking for the domain controllers of {0}...' $typed)
    Start-HMADConnectionOperation -Bar $Bar -ScriptBlock {
        param([hashtable]$DomainParameters, [hashtable]$Connected)
        Find-HMADConnectionServer -DomainParameters $DomainParameters -Connected $Connected
    } -ArgumentList $read, $connected -Done {
        param($Result, $Context)
        $found = @($Result)[0]
        Set-HMADConnectionServerList -Bar $Context.Bar -Name @($found.Names) -PdcEmulator $found.PdcEmulator -Current $found.Server
        Set-HMADConnectionMessage -Bar $Context.Bar -Text $(if (-not @($found.Names).Count) { Get-PSGPOText 'The DNS gives no domain controller of {0}: check the name, or type the name of one of its domain controllers.' $Context.Bar.ListName })
    } -Failed {
        param($Problem, $Context)
        Set-HMADConnectionMessage -Bar $Context.Bar -Text (Get-PSGPOText 'The domain controllers of the domain cannot be read: {0}' $Problem.Exception.GetBaseException().Message)
    }
}

# Runs a block in the worker of the bar, in place of the one it runs: what that one gives is no
# longer waited for.
function Start-HMADConnectionOperation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Bar,
        [Parameter(Mandatory)] [scriptblock]$ScriptBlock,
        [object[]]$ArgumentList = @(),
        [Parameter(Mandatory)] [scriptblock]$Done,
        [Parameter(Mandatory)] [scriptblock]$Failed
    )

    $Bar.Operation++
    $context = @{ Bar = $Bar; Number = $Bar.Operation; Done = $Done; Failed = $Failed; ScriptBlock = $ScriptBlock; ArgumentList = $ArgumentList }
    $Bar.Waiting = $context
    # It stops between two commands, then the one that waits starts.
    if ($Bar.Worker -and $Bar.Worker.Operation) { Stop-OADUCWindowOperation -Worker $Bar.Worker; return }
    Start-HMADWaitingOperation -Bar $Bar
}

function Start-HMADWaitingOperation {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    $context = $Bar.Waiting
    if (-not $context) { return }
    $Bar.Waiting = $null
    # The language of the window: a console of the GPOs alone has set its own only.
    Start-OADUCWindowOperation -Worker $Bar.Worker -Language $script:PSGPOLanguage -Context $context `
        -ScriptBlock $context.ScriptBlock -ArgumentList $context.ArgumentList -Done {
        param($Result, $Context)
        if ($Context.Number -eq $Context.Bar.Operation) { & $Context.Done $Result $Context } else { Start-HMADWaitingOperation -Bar $Context.Bar }
    } -Failed {
        param($Problem, $Context)
        if ($Context.Number -eq $Context.Bar.Operation) { & $Context.Failed $Problem $Context } else { Start-HMADWaitingOperation -Bar $Context.Bar }
    } -Cancelled {
        param($Context)
        Start-HMADWaitingOperation -Bar $Context.Bar
    }
}

# The names of the domain controllers of a domain, the PDC emulator first when it is known; plain
# values: it runs in the worker of the bar.
function Find-HMADConnectionServer {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # Of Get-OADUCDirectory: DomainName, Credential, UseSsl, Port.
        [Parameter(Mandatory)] [hashtable]$DomainParameters,
        # DomainName, Server, PdcEmulator, when the console is connected to this domain.
        [hashtable]$Connected
    )

    if ($Connected -and $Connected.Server) {
        $directory = [OADUCLdapDirectory]::new($Connected.DomainName, (@($Connected.DomainName.Split('.') | ForEach-Object { "DC=$_" }) -join ','), $Connected.Server, '')
        $directory.PdcEmulator = $Connected.PdcEmulator
        foreach ($name in 'Credential', 'UseSsl', 'Port') { if ($DomainParameters[$name]) { $directory.$name = $DomainParameters[$name] } }
        return @{ Names = [string[]]@(Get-OADUCDomainController -Directory $directory); PdcEmulator = $Connected.PdcEmulator; Server = $Connected.Server }
    }
    $find = @{ DomainName = $DomainParameters.DomainName }
    foreach ($name in 'UseSsl', 'Port') { if ($DomainParameters[$name]) { $find[$name] = $DomainParameters[$name] } }
    $found = @(Find-HMADDomainController @find)
    # As Resolve-HMADDomainServer: a password is not sent to a name the DNS gives out of the domain typed.
    if ($DomainParameters.Credential) { $found = @($found | Where-Object { $_.Name -like "*.$($find.DomainName)" }) }
    @{ Names = [string[]]@($found | ForEach-Object { $_.Name }); PdcEmulator = "$(@($found | Where-Object IsPdcEmulator | ForEach-Object { $_.Name })[0])"; Server = '' }
}

# The domain a connection gives, read whole with the account of the console, so that what would fail
# fails here, in the worker of the bar, while the window goes on; plain values.
function Read-HMADConnectionTarget {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$DomainParameters)

    $directory = Get-OADUCDirectory @DomainParameters -ErrorAction Stop -WarningAction SilentlyContinue
    @{ DomainName = $directory.DomainName; Server = $directory.Server; PdcEmulator = "$($directory.PdcEmulator)" }
}

# Why the console cannot change its domain now, or nothing: a window opened from it works on the
# domain it has, and so does what it runs.
function Get-HMADConnectionProblem {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    $barWindows = @(Get-HMADConsoleWindow -Bar $Bar)
    if ($barWindows.Count) { return Get-PSGPOText 'Close the windows opened from this tool first: {0}.' (@($barWindows | ForEach-Object { $_.Title } | Sort-Object -Unique) -join ', ') }
    if ($Bar.Contract.Busy) { "$(& $Bar.Contract.Busy)" }
}

# The windows a console opened. Those of every page are owned by the window of Start-HMAD: each one
# belongs to the page that was shown when it opened (Register-HMADPageWindow).
function Get-HMADConsoleWindow {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    $owned = @($Bar.Window.OwnedWindows | Where-Object IsVisible)
    if (-not $Bar.Page -or -not $owned.Count) { return $owned }
    Register-HMADPageWindow
    $owner = $null
    $owned | Where-Object { -not $script:HMADHost.Windows.TryGetValue($_, [ref]$owner) -or [object]::ReferenceEquals($owner, $Bar.Page) }
}

# The windows owned by the window of Start-HMAD that are not known yet: of the page shown. Called
# before another page is shown.
function Register-HMADPageWindow {
    [CmdletBinding()]
    param()

    $page = $script:HMADHost.State.Page
    if (-not $page) { return }
    $owner = $null
    foreach ($each in @($script:HMADHost.Window.OwnedWindows)) {
        if (-not $script:HMADHost.Windows.TryGetValue($each, [ref]$owner)) { $script:HMADHost.Windows.Add($each, $page) }
    }
}

# Connect: the names typed are checked, the domain is read in the worker, then by the console.
function Connect-HMADConnectionBar {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    if ($Bar.Connecting) { return }
    if ($Bar.Timer) { $Bar.Timer.Stop() }
    $barName = "$($Bar.Ui.connectionDomainTextBox.Text)".Trim()
    $barServer = ''
    $barIndex = $Bar.Ui.connectionServerComboBox.SelectedIndex
    # The list of another domain, not read again yet, is not used.
    $barListed = $barName -eq $Bar.ListName
    try {
        if ($barName) { $barName = Resolve-HMADDnsName -Name $barName }
        if ($Bar.Ui.connectionServerPanel.IsVisible) {
            $barServer = "$($Bar.Ui.connectionServerTextBox.Text)".Trim()
            if (-not $barServer) { throw (Get-PSGPOText 'Type the name of the domain controller.') }
            # A short name is one of the domain typed: Kerberos and the certificates need the whole one.
            if ($barName -and $barServer -notmatch '[.:]') { $barServer = "$barServer.$barName" }
            $barServer = Resolve-HMADDnsName -Name $barServer -Kind 'domain controller'
        } elseif ($barListed -and $barIndex -gt 0 -and $barIndex -le $Bar.Servers.Count) {
            $barServer = $Bar.Servers[$barIndex - 1]
        }
        if (-not $barName -and -not $barServer) { throw (Get-PSGPOText 'Type the name of a domain.') }
        $barProblem = Get-HMADConnectionProblem -Bar $Bar
        if ($barProblem) { throw $barProblem }
    } catch {
        Set-HMADConnectionMessage -Bar $Bar -Text $_.Exception.GetBaseException().Message -Problem
        return
    }

    Save-HMADFormCommandStart -Bar $Bar
    $Bar.Asked = Get-HMADConnectionParameter -Directory (& $Bar.Contract.Directory) -DomainParameters $Bar.Parameters -Server $barServer -DomainName $barName
    $Bar.Connecting = $true
    Set-HMADConnectionEnabled -Bar $Bar
    Set-HMADConnectionMessage -Bar $Bar -Text (Get-PSGPOText 'Connecting to {0}...' $(if ($barServer) { $barServer } else { $barName }))
    if ($Bar.Contract.Async) {
        # The list is not needed anymore.
        $Bar.Operation++
        $Bar.Waiting = $null
        try { $null = & $Bar.Contract.Change $Bar.Asked.Clone() $Bar } catch { Complete-HMADConnectionChange -Bar $Bar -Problem $_.Exception.GetBaseException().Message }
        return
    }
    Start-HMADConnectionOperation -Bar $Bar -ScriptBlock {
        param([hashtable]$DomainParameters)
        Read-HMADConnectionTarget -DomainParameters $DomainParameters
    } -ArgumentList $Bar.Asked.Clone() -Done {
        param($Result, $Context)
        $barChanged = $Context.Bar
        $barTarget = @($Result)[0]
        # It had the time to open a window, or to start something.
        $barProblem = Get-HMADConnectionProblem -Bar $barChanged
        # Without a name, the console would read the domain of the computer, which nobody asked for.
        if (-not $barProblem -and -not ($barTarget.DomainName -and $barTarget.Server)) { $barProblem = Get-PSGPOText 'The domain could not be read.' }
        if (-not $barProblem) {
            # This domain controller and no other: nothing is looked for again on the thread of the window.
            $barParameters = $barChanged.Asked.Clone()
            $barParameters.Server = $barTarget.Server
            $barParameters.DomainName = $barTarget.DomainName
            try { $null = & $barChanged.Contract.Change $barParameters $barChanged } catch { $barProblem = $_.Exception.GetBaseException().Message }
        }
        if (-not $barProblem) { $barChanged.Target = $barTarget }
        Complete-HMADConnectionChange -Bar $barChanged -Problem $barProblem
    } -Failed {
        param($Problem, $Context)
        Complete-HMADConnectionChange -Bar $Context.Bar -Problem $Problem.Exception.GetBaseException().Message
    }
}

# The end of a connection: the bar closes on the new domain, or says why the console keeps the one it
# had. Called by a console that reads in its own background (Async) too.
function Complete-HMADConnectionChange {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar, [string]$Problem)

    if (-not $Bar -or -not $Bar.Connecting) { return }
    $Bar.Connecting = $false
    # The reading put the configuration of the domain read in use: back to the one of what is shown.
    Use-HMADShownConfiguration -Bar $Bar
    if ($Problem) {
        Set-HMADConnectionEnabled -Bar $Bar
        # -Server is for the commands: the bar has a choice for it.
        Set-HMADConnectionMessage -Bar $Bar -Text $Problem.Replace((Get-HMADServerAdvice), (Get-HMADServerAdvice -InBar)) -Problem
        if ($Bar.Ui.connectionBar.IsKeyboardFocusWithin) {
            $barBox = if ($Bar.Ui.connectionServerPanel.IsVisible) { 'connectionServerTextBox' } else { 'connectionDomainTextBox' }
            $null = $Bar.Ui[$barBox].Focus()
        }
        Update-HMADConnectionBar -Bar $Bar
        return
    }
    $Bar.Parameters = $Bar.Asked
    Close-HMADConnectionBar -Bar $Bar
    Update-HMADConnectionBar -Bar $Bar
}

# The configuration of the domain shown in use, for the code that has no directory: of the page shown
# in the window of Start-HMAD, of the console in a window of its own.
function Use-HMADShownConfiguration {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Bar)

    if ($script:HMADHost) { $Bar = if ($script:HMADHost.State.Page) { Get-HMADConnectionBar -Window $script:HMADHost.Window -Page $script:HMADHost.State.Page } }
    if ($Bar -and $Bar.Contract) { Use-HMADDirectoryConfiguration -Directory (& $Bar.Contract.Directory) }
}
