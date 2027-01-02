<#
    The tabs of the forms: a window, or a panel of a console, shows its fields on tabs as the consoles
    of Microsoft do. A tab is known by its English name, whatever the language of the window: the
    catalog of the forms says the one of each field (Page, HMADFormCatalog.ps1).

    The strip of a form is a TabControl of the class form: a console has tabs of its own around its
    panels, which are not those of a form. The name of a tab is in its Tag, its header is translated.
#>

# The strip of a form, its tabs written in the XAML of the window (the class form, the name of each tab
# in its Tag): their look. With -SameHeight, every tab is as high as the highest one (-Limit: up to that
# height): a window as high as its content does not jump from one tab to another, and its buttons stay
# where they are.
function Initialize-HMADFormTab {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Tabs, [switch]$SameHeight, [double]$Limit = [double]::PositiveInfinity)

    foreach ($tab in $Tabs.Items) { Set-HMADFormTabLook -Tab $tab }
    if (-not $SameHeight) { return }
    (Get-HMADFormLink -Control $Tabs).HeightLimit = $Limit
    Request-HMADFormTabHeight -Tabs $Tabs
}

# The height of the tabs, once the strip is laid out: it has no width before, a window not shown yet
# neither. Nothing for a strip made without -SameHeight.
function Request-HMADFormTabHeight {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Tabs)

    $link = Get-HMADFormLink -Control $Tabs
    if (-not $link.HeightLimit -or $link.Measure) { return }
    # Until it is done only: a console lays itself out all the time.
    $link.Measure = [EventHandler] { param($control) Update-HMADFormTabHeight -Tabs $control }
    $Tabs.add_LayoutUpdated($link.Measure)
}

# A tab of a form, by its English name.
function New-HMADFormTab {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes a control in memory.')]
    param([Parameter(Mandatory)] [string]$Name, [AllowNull()] $Content)

    $tab = [Avalonia.Controls.TabItem]::new()
    $tab.Tag = $Name
    # _ would be the mark of an access key.
    $tab.Header = (Get-HMADFormTabText -Name $Name).Replace('_', '__')
    $tab.Content = $Content
    Set-HMADFormTabLook -Tab $tab
    $tab
}

# The name of a tab in the language of the interface.
function Get-HMADFormTabText {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Name)

    # As Active Directory Users and Computers names it.
    if ($Name -eq 'Attributes') { $Name = 'Attribute Editor' }
    # The texts of both parts of HMAD: a form of either can have a tab of this name. Those of the directory in
    # the language shown only: the console of the GPOs sets its own, and leaves the one of a console before it.
    $text = Get-PSGPOText $Name
    if ($text -ceq $Name -and $script:OADUCLanguage -eq $script:PSGPOLanguage) { $text = Get-OADUCText $Name }
    $text
}

# The size of a text of the window: a tab of Fluent is written large.
function Set-HMADFormTabLook {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The look of a control.')]
    param([Parameter(Mandatory)] $Tab)

    $Tab.FontSize = 14
    $Tab.MinHeight = 34
    $Tab.Padding = [Avalonia.Thickness]::new(12, 6, 12, 6)
}

# The English name of a tab: its Tag, or the page of the properties it has there.
function Get-HMADFormTabName {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] $Tab)

    if (-not $Tab) { return '' }
    if ($Tab.Tag -is [OADUCPropertyPage]) { return $Tab.Tag.Name }
    "$($Tab.Tag)"
}

# The tab of the form a control is on; nothing when the form has none (a window of one question).
function Get-HMADFormTab {
    [CmdletBinding()]
    param([AllowNull()] $Control)

    for ($element = $Control; $element; $element = $element.Parent) {
        if ($element -is [Avalonia.Controls.TabItem] -and $element.Parent -is [Avalonia.Controls.TabControl] -and $element.Parent.Classes.Contains('form')) { return $element }
    }
}

# Shows or hides a tab: one that has nothing to show for this object is hidden. -Form: said by Forms.json, which
# hides its fields, not by the window; it is shown when neither hides it. One the window does not use is shown for the
# fields Forms.json puts there (Received). The one selected is always one that is shown.
function Set-HMADFormTabVisible {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A tab of a window.')]
    param([Parameter(Mandatory)] $Tab, [Parameter(Mandatory)] [bool]$Visible, [switch]$Form)

    $link = Get-HMADFormLink -Control $Tab
    $link[$(if ($Form) { 'Emptied' } else { 'Unused' })] = -not $Visible
    $Tab.IsVisible = -not $link.Emptied -and (-not $link.Unused -or $link.Received)
    $tabs = $Tab.Parent
    if ($tabs -is [Avalonia.Controls.TabControl] -and -not ($tabs.SelectedItem -and $tabs.SelectedItem.IsVisible)) { Select-HMADFormFirstTab -Tabs $tabs }
    # The fields of this tab that are on another one.
    if (-not $Form) { Update-HMADFormFollower -Control $Tab }
}

# The tabs of a form that hold its fields, or held them: those of the properties of an object are not among them
# (Update-HMADFormPropertyPage).
function Get-HMADFormFieldTab {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form)

    $pages = @((Get-HMADFormCatalog)[$Form.Name].Fields.Page | Where-Object { $_ })
    # A window of one question: Forms.json has made its tabs, all it had is on the first one.
    if (-not $pages.Count) { $pages = @('General') }
    $strips = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    $tabs = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($field in $Form.Fields.Values) {
        $tab = Get-HMADFormTab -Control $field.Control
        if ($tab -and $tab.Tag -isnot [OADUCPropertyPage]) { $null = $tabs.Add($tab); $null = $strips.Add($tab.Parent) }
    }
    foreach ($strip in $strips) { foreach ($tab in $strip.Items) { if ((Get-HMADFormTabName -Tab $tab) -in $pages) { $null = $tabs.Add($tab) } } }
    $tabs
}

# The tabs Forms.json leaves without a field to show are hidden too; shown again when one of their fields is. One
# that has something else (a button, a list) stays. Once fields have moved, one is not shown while the panel it has left is
# not, nor one that stays while the window hides the panel it is in.
function Update-HMADFormEmptyTab {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The tabs of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form)

    foreach ($place in @($Form.Fields.Values | ForEach-Object { $_.Place } | Where-Object { $_ })) { Set-HMADFormFollower -Follower $place }
    foreach ($tab in Get-HMADFormFieldTab -Form $Form) {
        $shown = @($Form.Fields.Values | Where-Object {
                $_.Visible -and (Test-HMADFormSeen -Field $_) -and [object]::ReferenceEquals((Get-HMADFormTab -Control $_.Control), $tab) -and
                $(if ($_.Place) { $_.Place.IsVisible } else { -not $Form.Elements.Count -or -not @(Get-HMADFormAround -Control $_.Control | Where-Object { -not $_.IsVisible }).Count })
            }).Count -or (Test-HMADFormTabUsed -Tab $tab)
        Set-HMADFormTabVisible -Tab $tab -Visible ([bool]$shown) -Form
    }
}

# The window shows the control of a field, or a text that goes with it (the groups of a GPO that exist already): it can
# hide the control itself, not a panel around it.
function Test-HMADFormSeen {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    # Nothing has moved: the tab is as the window makes it.
    if ($Field.Control.IsVisible -or -not $Field.Form.Parts.Count) { return $true }
    foreach ($part in $Field.Form.Parts[$Field.Name]) {
        if ($part -is [Avalonia.Controls.TextBlock] -and $part.Text -and $part.IsVisible -and -not [object]::ReferenceEquals($part, $Field.Label)) { return $true }
    }
    $false
}

# A tab has a control that is shown, other than a text.
function Test-HMADFormTabUsed {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Tab)

    if ($Tab.Content -isnot [Avalonia.Controls.Control]) { return $false }
    foreach ($control in @($Tab.Content) + @([Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Tab.Content))) {
        if ($control -isnot [Avalonia.Controls.Primitives.TemplatedControl] -or $control -is [Avalonia.Controls.ScrollViewer] -or $control -is [Avalonia.Controls.IconElement]) { continue }
        for ($element = $control; $element -and $element.IsVisible -and -not [object]::ReferenceEquals($element, $Tab); $element = $element.Parent) { }
        if ([object]::ReferenceEquals($element, $Tab)) { return $true }
    }
    $false
}

# The first tab shown: where a form opens, a panel of a console each time it does. Its tabs are measured
# again: they do not always show the same fields.
function Select-HMADFormFirstTab {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Tabs)

    $first = @($Tabs.Items | Where-Object { $_.IsVisible })[0]
    if ($first) { $Tabs.SelectedItem = $first }
    Request-HMADFormTabHeight -Tabs $Tabs
}

# Every tab as high as the highest one, once each time the form opens. Each is laid out in turn: the
# content of a tab never selected has no size. Nothing of it is seen, all is done in one go.
function Update-HMADFormTabHeight {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The size of the controls of a window.')]
    param([Parameter(Mandatory)] $Tabs)

    $link = Get-HMADFormLink -Control $Tabs
    if (-not $link.Measure -or $Tabs.Bounds.Width -le 0 -or -not $Tabs.IsEffectivelyVisible) { return }
    $Tabs.remove_LayoutUpdated($link.Measure)
    $link.Measure = $null
    $shown = @($Tabs.Items | Where-Object { $_.Content -is [Avalonia.Controls.Control] })
    foreach ($tab in $shown) { $tab.Content.MinHeight = 0 }
    $shown = @($shown | Where-Object { $_.IsVisible })
    # One tab alone follows its content.
    if ($shown.Count -lt 2) { return }
    $selected = $Tabs.SelectedItem
    [double]$height = 0
    foreach ($tab in $shown) {
        # The permissions are read when their tab is shown, in a window made wider for them.
        if ((Get-HMADFormTabName -Tab $tab) -eq 'Security') { continue }
        $Tabs.SelectedItem = $tab
        $Tabs.UpdateLayout()
        $height = [Math]::Max($height, $tab.Content.DesiredSize.Height - $tab.Content.Margin.Top - $tab.Content.Margin.Bottom)
    }
    $height = [Math]::Min($height, $link.HeightLimit)
    foreach ($tab in $shown) { $tab.Content.MinHeight = $height }
    $Tabs.SelectedItem = $selected
    $Tabs.UpdateLayout()
}

# Shows a control: the tabs it is on selected, those around a panel too, and the focus given to it. Used
# when a window refuses OK because of a field, which can be on a tab that is not the one shown.
function Show-HMADFormControl {
    [CmdletBinding()]
    param([AllowNull()] $Control)

    if ($Control -isnot [Avalonia.Controls.Control]) { return }
    $around = [System.Collections.Generic.List[object]]::new()
    for ($element = $Control; $element; $element = $element.Parent) {
        if ($element -is [Avalonia.Controls.TabItem] -and $element.Parent -is [Avalonia.Controls.TabControl]) { $around.Insert(0, $element) }
    }
    foreach ($tab in $around) {
        # A tab hidden has nothing to show for this object.
        if (-not $tab.IsVisible) { return }
        if (-not [object]::ReferenceEquals($tab.Parent.SelectedItem, $tab)) { $tab.Parent.SelectedItem = $tab }
    }
    # A control of a tab not laid out yet is not in the window: its tab is.
    $window = [Avalonia.Controls.TopLevel]::GetTopLevel($(if ($around.Count) { $around[0] } else { $Control }))
    if (-not $window -or -not $window.IsVisible) { return }
    # The controls of a tab just selected are in the window once it is laid out.
    $window.UpdateLayout()
    [Avalonia.Controls.ControlExtensions]::BringIntoView($Control)
    if ($Control.Focus()) { return }
    # A control made of others (a number, a name with its buttons): the first one that takes the focus.
    foreach ($part in [Avalonia.VisualTree.VisualExtensions]::GetVisualDescendants($Control)) {
        if ($part -is [Avalonia.Input.InputElement] -and $part.Focusable -and $part.IsEffectivelyVisible -and $part.IsEffectivelyEnabled -and $part.Focus()) { return }
    }
}

# Where a form opens: on $Control, the one its window begins with. When Forms.json has put it on another tab than the
# one shown, or hides it: on the first one of this tab, or of a window without tabs, that can be used.
function Show-HMADFormStart {
    [CmdletBinding()]
    param([AllowNull()] $Control)

    if ($Control -isnot [Avalonia.Controls.Control]) { return }
    $tab = Get-HMADFormTab -Control $Control
    $shown = if ($tab) { $tab.Parent.SelectedItem }
    # By what is around it: a control of a panel just shown is not in the window before it is laid out, its tab neither.
    for ($window = $Control; $window -and $window -isnot [Avalonia.Controls.TopLevel]; $window = $window.Parent) { }
    if (-not $window -or -not $window.IsVisible) { return }
    $window.UpdateLayout()
    if ((-not $shown -or [object]::ReferenceEquals($shown, $tab)) -and $Control.IsEffectivelyVisible) { Show-HMADFormControl -Control $Control; return }
    $within = if ($shown) { $shown.Content } else { Get-HMADFormTop -Control $Control }
    if ($within -isnot [Avalonia.Controls.Control]) { return }
    foreach ($part in [Avalonia.VisualTree.VisualExtensions]::GetVisualDescendants($within)) {
        if ($part -is [Avalonia.Input.InputElement] -and $part.Focusable -and $part.IsEffectivelyVisible -and $part.IsEffectivelyEnabled -and $part.Focus()) { return }
    }
}

# Shows a field of a form: its list or the text of a field read only when they are shown instead of its
# control. Nothing for a field that is hidden.
function Show-HMADFormField {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if (-not $Field.Visible) { return }
    $link = $Field.Link
    Show-HMADFormControl -Control $(if ($link.Box -and $link.Box.IsVisible) { $link.Box } elseif ($link.Inner -and -not $link.Inner.IsVisible) { $link.Holder } else { $Field.Control })
}

# The control of a window of password settings its first problem is about (Test-OADUCPasswordPolicy,
# Test-PSGPOPasswordPolicy); nothing without one. -Prefix: what the names of its controls begin with.
function Get-HMADPasswordSettingControl {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Ui, [Parameter(Mandatory)] $Policy, [string]$Prefix = '')

    $name = if ([string]::IsNullOrWhiteSpace($Policy.Name) -or $Policy.Name.Length -gt 64) { 'NameTextBox' }
    elseif ($Policy.Precedence -lt 1) { 'PrecedenceUpDown' }
    elseif ($Policy.MaxPasswordAge -ne [TimeSpan]::Zero -and $Policy.MinPasswordAge -ge $Policy.MaxPasswordAge) { 'MinAgeUpDown' }
    elseif ($Policy.LockoutDuration -ne [TimeSpan]::Zero -and $Policy.LockoutObservationWindow -gt $Policy.LockoutDuration) {
        # The durations kept without a lockout: entered once it is enforced.
        if ($Policy.LockoutThreshold -gt 0) { 'ObservationUpDown' } else { 'EnforceLockoutCheckBox' }
    }
    if ($name) { $Ui["$Prefix$name"] }
}
