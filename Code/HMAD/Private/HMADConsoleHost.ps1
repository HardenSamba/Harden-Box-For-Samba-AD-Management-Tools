<#
    What lets the consoles of HGPM and OADUC live in one window (Start-HMAD), and in windows of their
    own as before (Show-GPOManagerAvalonia, Show-OADUCUsersAndComputers...), with the same code.

    A console is a function (Start-*Window) whose variables and inner functions are found by its
    handlers in the scope running when they run: its own, as it stays in its loop until the window
    is closed. Two consoles in the loop of one window would take the variables of each other. So
    each console of the window runs in a dynamic module of its own: the functions Start-* and
    Initialize-*, which are the consoles, are made again in it and dot-sourced, so that their
    variables are those of that module and stay; every other function is the one of HMAD, with the
    state of HMAD (the language, the theme, the caches, the add-ons).

    $script:HMADHost, while the window of Start-HMAD is open:
        Window             the window
        Building           the page being built (New-HMADPage), $null else
        State              the state of the window: its pages, the one shown
        Windows            the page that opened each window owned by it (Register-HMADPageWindow)
        ConnectionChanged  a block: a page is connected to another domain (Update-HMADConnectionBar)
        Inline             for the GUI tests: nothing of the bars runs in a worker
    A page: Tool, Container (the control its console is in), Scope (its name scope), Module.
#>

$script:HMADHost = $null

# The commands of a console: Start-GpoWindow @window, in a window of its own, or in the page of the
# window of Start-HMAD being built.
function Open-HMADConsole {
    [CmdletBinding()]
    param(
        # The function of the console (Start-*Window, Start-*Console).
        [Parameter(Mandatory)] [string]$Name,

        [hashtable]$Parameter = @{}
    )

    if (-not (Test-HMADConsoleBuilding)) { & $Name @Parameter; return }

    $page = $script:HMADHost.Building
    $functions = @{}
    foreach ($function in Get-ChildItem -Path 'function:') {
        if ($function.ModuleName -eq $MyInvocation.MyCommand.ModuleName) { $functions[$function.Name] = $function.ScriptBlock }
    }
    # Not New-Module: a module it makes here is a nested module of HMAD until the end of the session,
    # which would keep each window closed in memory, with its pages.
    $page.Module = [psmoduleinfo]::new($true)
    foreach ($key in @($functions.Keys)) {
        # The code of a console: its variables are those of the module of the page.
        if ($key -match '^(Start|Initialize)-(PSGPO|OADUC)\w*(Window|Console|View)$') { $functions[$key] = $page.Module.NewBoundScriptBlock($functions[$key]) }
    }
    # The variables of the module HMAD these functions read ($script:): the same ones.
    foreach ($variable in 'PSGPOLanguage', 'PSGPOScriptKind', 'OADUCDnsWritableType', 'OADUCDnsTypeText', 'OADUCIconBrush', 'OADUCDelegationTask') {
        $shared = Get-Variable -Name $variable -Scope Script -ErrorAction Ignore
        if ($shared) { $page.Module.SessionState.PSVariable.Set($shared) }
    }
    . $page.Module {
        param([hashtable]$Functions)
        foreach ($key in $Functions.Keys) { Set-Item -LiteralPath "function:script:$key" -Value $Functions[$key] }
    } $functions
    . $page.Module { param([string]$Name, [hashtable]$Parameter) . $Name @Parameter } $Name $Parameter
}

# Whether a page of the window of Start-HMAD is being built: the console started now goes in it.
function Test-HMADConsoleBuilding {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    [bool]($script:HMADHost -and $script:HMADHost.Building)
}

# Whether a window is the one of Start-HMAD.
function Test-HMADHostWindow {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] $Window)

    [bool]($script:HMADHost -and [object]::ReferenceEquals($Window, $script:HMADHost.Window))
}

# The window of a console from its XAML: a window of its own; for a page of Start-HMAD, the window
# of Start-HMAD, the content of the XAML in the container of the page with its resources and styles.
# The bar of its connection is above the content, hidden until the console uses it
# (HMADConnectionBar.ps1).
function New-HMADConsoleWindow {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string]$Xaml)

    $window = [Avalonia.Markup.Xaml.AvaloniaRuntimeXamlLoader]::Parse($Xaml)
    $content = $window.Content
    $window.Content = $null
    if (-not (Test-HMADConsoleBuilding)) {
        $window.Content = New-HMADConnectionBar -Content $content -Window $window
        return $window
    }

    $page = $script:HMADHost.Building
    $page.Scope = [Avalonia.Controls.NameScope]::GetNameScope($window)
    $styles = @($window.Styles)
    $window.Styles.Clear()
    $resources = $window.Resources
    $window.Resources = [Avalonia.Controls.ResourceDictionary]::new()
    $page.Container.Resources = $resources
    foreach ($style in $styles) { $page.Container.Styles.Add($style) }
    $page.Container.Child = New-HMADConnectionBar -Content $content -Window $script:HMADHost.Window -Page $page
    # Never shown: only the reader of its XAML.
    $window.Close()

    # What the window of Start-HMAD has already: its logo, its theme, its status bar.
    foreach ($name in 'logoImage', 'themeToggleButton', 'statusBar') {
        $control = $page.Scope.Find($name)
        if ($control) { $control.IsVisible = $false }
    }
    $script:HMADHost.Window
}

# A main window before it is shown: as large as the working area of its screen at most, under its title
# bar. It opens in the middle of the screen: a larger one would have its title bar above the screen.
function Limit-HMADWindowSize {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Window)

    $screen = $Window.Screens.ScreenFromWindow($Window) ?? $Window.Screens.Primary
    if (-not $screen) { return }
    $width = $screen.WorkingArea.Width / $screen.Scaling
    $height = $screen.WorkingArea.Height / $screen.Scaling - 40
    $Window.MinWidth = [Math]::Min($Window.MinWidth, $width)
    $Window.MinHeight = [Math]::Min($Window.MinHeight, $height)
    $Window.Width = [Math]::Min($Window.Width, $width)
    $Window.Height = [Math]::Min($Window.Height, $height)
}

# Where the names of a window are: its own scope, or the one of the page being built.
function Get-HMADNameScope {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Root)

    if ((Test-HMADConsoleBuilding) -and (Test-HMADHostWindow -Window $Root)) { return $script:HMADHost.Building.Scope }
    [Avalonia.Controls.NameScope]::GetNameScope($Root)
}

# What gets the keys of a console (F5, Ctrl+F): its window, or the container of its page, so that the
# keys of a page are not those of another one.
function Get-HMADKeyTarget {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Window)

    if ((Test-HMADConsoleBuilding) -and (Test-HMADHostWindow -Window $Window)) { return $script:HMADHost.Building.Container }
    $Window
}
