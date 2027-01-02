<#
    The fields Forms.json puts on another tab, the tabs it makes, their order and their names
    (Initialize-HMADForm, HMADFormWindow.ps1). In the properties of an object, a window made from a model,
    the fields change their page before the window is made (HMADFormProperty.ps1): only the names are
    here.

    A field goes with its label and what the catalog says goes with it (With, Beside); a panel of the window that
    holds nothing else goes whole. They are added to the tab after the fields it has, in the order of Forms.json.
    The code of the window does not know it: it finds its controls by their name, where they are. But a
    panel it hides or disables (the intervals of a zone that is not scavenged, the settings of a lockout that is not
    enforced) no longer holds the field that has left: the new place of the field follows this panel (Followers).

    Everything that is changed is noted in $Form.Undo, and put back in the other order by Undo-HMADFormMove:
    the panels of Group Policy Management stay, and are used again.
#>

# What is in the window for a control: its holder, once the engine has made one, else itself.
function Get-HMADFormHeld {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Control)

    $link = $null
    if ($script:HMADFormLink.TryGetValue($Control, [ref]$link) -and $link.Holder) { $link.Holder } else { $Control }
}

# A control that the user uses: not a text, a picture, nor a panel.
function Test-HMADFormUsable {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] $Control)

    $Control -is [Avalonia.Controls.Primitives.TemplatedControl] -and $Control -isnot [Avalonia.Controls.ScrollViewer] -and $Control -isnot [Avalonia.Controls.IconElement]
}

# What a panel, a border or a control with a content holds.
function Get-HMADFormContent {
    [CmdletBinding()]
    param([AllowNull()] $Element)

    if ($Element -is [Avalonia.Controls.Panel]) { $Element.Children }
    elseif ($Element -is [Avalonia.Controls.Decorator]) { $Element.Child }
    elseif ($Element -is [Avalonia.Controls.ContentControl] -and $Element.Content -is [Avalonia.Controls.Control]) { $Element.Content }
}

# ---- What is changed, and put back ---------------------------------------------------------------

# Takes an element from where it is, without putting it elsewhere; its place: the panel, and its index there.
function Remove-HMADFormElement {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A control of a window.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] $Element)

    $parent = $Element.Parent
    $place = @{ Parent = $parent; Index = -1 }
    if ($parent -is [Avalonia.Controls.Panel]) { $place.Index = $parent.Children.IndexOf($Element); $parent.Children.RemoveAt($place.Index) }
    elseif ($parent -is [Avalonia.Controls.Decorator]) { $parent.Child = $null }
    elseif ($parent -is [Avalonia.Controls.ContentControl]) { $parent.Content = $null }
    elseif ($parent) { throw "The control $($Element.Name) is in a $($parent.GetType().Name): it does not move." }
    $place
}

# Puts an element at the place another function took it from.
function Restore-HMADFormElement {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Element, [AllowNull()] $Parent, [int]$Index)

    if ($Parent -is [Avalonia.Controls.Panel]) { $Parent.Children.Insert($Index, $Element) }
    elseif ($Parent -is [Avalonia.Controls.Decorator]) { $Parent.Child = $Element }
    elseif ($Parent) { $Parent.Content = $Element }
}

# Moves an element to the end of a panel.
function Move-HMADFormElement {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A control of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] $Element, [Parameter(Mandatory)] $Panel)

    $place = Remove-HMADFormElement -Element $Element
    $Form.Undo.Add(@{ Type = 'Element'; Element = $Element; Parent = $place.Parent; Index = $place.Index })
    $Panel.Children.Add($Element)
}

# Changes a property of a control.
function Set-HMADFormPart {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A control of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] $Target, [Parameter(Mandatory)] [string]$Name, [AllowNull()] $Value)

    $Form.Undo.Add(@{ Type = 'Value'; Target = $Target; Name = $Name; Value = $Target.$Name })
    $Target.$Name = $Value
}

# The form as its window makes it: what was changed, put back from the last one.
function Undo-HMADFormMove {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form)

    for ($i = $Form.Undo.Count - 1; $i -ge 0; $i--) {
        $each = $Form.Undo[$i]
        switch ($each.Type) {
            'Element' {
                # A holder made since has its place.
                $element = Get-HMADFormHeld -Control $each.Element
                $null = Remove-HMADFormElement -Element $element
                Restore-HMADFormElement -Element $element -Parent $each.Parent -Index $each.Index
            }
            'Hidden' {
                # A panel of the window: without its holder, which would take a place where the window hides the panel.
                $link = Get-HMADFormLink -Control $each.Element
                $null = Remove-HMADFormElement -Element $each.Element
                $each.Element.Margin = $link.Holder.Margin
                $place = Remove-HMADFormElement -Element $link.Holder
                Restore-HMADFormElement -Element $each.Element -Parent $place.Parent -Index $place.Index
                $link.Holder = $null
                $link.Inner = $null
            }
            'Value' { $each.Target.($each.Name) = $each.Value }
            'Row' { foreach ($element in $each.Element, (Get-HMADFormHeld -Control $each.Element)) { [Avalonia.Controls.Grid]::SetRow($element, $each.Value) } }
            'Child' { $null = $each.Panel.Children.Remove($each.Element) }
            'Content' { $each.Target.Content = $null }
            'Tab' { $null = $each.Tabs.Items.Remove($each.Tab) }
            'Order' { Set-HMADFormTabItem -Tabs $each.Tabs -Item $each.Items }
            'Follower' { foreach ($panel in $each.Panels) { $null = (Get-HMADFormLink -Control $panel).Followers.Remove($each.Follower) } }
            'Rest' { (Get-HMADFormLink -Control $each.Panel).Rest = $null }
            'Received' { $link = Get-HMADFormLink -Control $each.Tab; $link.Received = $false; Set-HMADFormTabVisible -Tab $each.Tab -Visible (-not $link.Unused) }
        }
    }
    $Form.Undo.Clear()
}

# ---- A field follows the panel it has left -------------------------------------------------------

# $Follower is shown, and can be used, as long as $Panels are (the panels of the window the field was in), and as the
# window uses $Tab, the tab it was on; not while each of its fields is hidden (Set-HMADFormPlace).
function Add-HMADFormFollower {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] $Follower, [AllowEmptyCollection()] [object[]]$Panels = @(), [AllowNull()] $Tab)

    $link = Get-HMADFormLink -Control $Follower
    $link.Form = $Form
    $link.Follows = $Panels
    $link.FollowsTab = $Tab
    $all = @($Panels) + @($Tab | Where-Object { $_ })
    foreach ($panel in $all) {
        $of = Get-HMADFormLink -Control $panel
        if (-not $of.Followers) { $of.Followers = [System.Collections.Generic.List[object]]::new() }
        $of.Followers.Add($Follower)
        # A tab says it itself (Set-HMADFormTabVisible): one is hidden when it is empty too.
        if ($panel -isnot [Avalonia.Controls.TabItem]) { Watch-HMADFormPanel -Panel $panel }
    }
    $Form.Undo.Add(@{ Type = 'Follower'; Follower = $Follower; Panels = $all })
    Set-HMADFormFollower -Follower $Follower
}

# What follows a panel is told when the window shows, hides, enables or disables it.
function Watch-HMADFormPanel {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Panel)

    $link = Get-HMADFormLink -Control $Panel
    if ($link.FollowWatched) { return }
    $link.FollowWatched = $true
    $Panel.add_PropertyChanged({
            param($control, $e)
            if ($e.Property.Name -in 'IsVisible', 'IsEnabled') { Update-HMADFormFollower -Control $control }
        })
}

# The panels of the fields that stay, where others have left: a tab can have nothing else to show than what the window shows
# by what is chosen (the container of the groups of a new GPO), and is hidden with it (Update-HMADFormEmptyTab).
function Add-HMADFormRestWatch {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form)

    foreach ($field in $Form.Fields.Values) {
        if ($field.Place) { continue }
        foreach ($panel in @(Get-HMADFormAround -Control $field.Control)) {
            $link = Get-HMADFormLink -Control $panel
            if ([object]::ReferenceEquals($link.Rest, $Form)) { continue }
            $link.Rest = $Form
            $Form.Undo.Add(@{ Type = 'Rest'; Panel = $panel })
            Watch-HMADFormPanel -Panel $panel
        }
    }
}

# What is around a control on its tab, or in its window when it is on none.
function Get-HMADFormAround {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Control)

    $tab = Get-HMADFormTab -Control $Control
    if (-not $tab) { return }
    for ($around = (Get-HMADFormHeld -Control $Control).Parent; $around -and -not [object]::ReferenceEquals($around, $tab); $around = $around.Parent) { $around }
}

# The followers of a panel, or of a tab, once it is shown, hidden, enabled or disabled.
function Update-HMADFormFollower {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The controls of a window.')]
    param([Parameter(Mandatory)] $Control)

    $link = Get-HMADFormLink -Control $Control
    $forms = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    if ($link.Rest) { $null = $forms.Add($link.Rest) }
    foreach ($follower in @(if ($link.Followers) { $link.Followers.ToArray() })) {
        $before = $follower.IsVisible
        Set-HMADFormFollower -Follower $follower
        if ($before -ne $follower.IsVisible) { $null = $forms.Add((Get-HMADFormLink -Control $follower).Form) }
    }
    foreach ($form in $forms) { if (-not $form.Closed -and $form.OnVisible) { & $form.OnVisible $form } }
}

function Set-HMADFormFollower {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A control of a window.')]
    param([Parameter(Mandatory)] $Follower)

    $link = Get-HMADFormLink -Control $Follower
    $panels = @($link.Follows | Where-Object { $_ })
    $Follower.IsVisible = -not @($panels | Where-Object { -not $_.IsVisible }).Count -and -not ($link.FollowsTab -and (Get-HMADFormLink -Control $link.FollowsTab).Unused) -and
        -not ($link.Places -and -not @($link.Places | Where-Object { $_.Visible }).Count)
    $Follower.IsEnabled = -not @($panels | Where-Object { -not $_.IsEnabled }).Count
}

# ---- The tabs ------------------------------------------------------------------------------------

# The tabs of a strip in another order. The one shown stays there, the others are put around it: no other one is shown
# meanwhile (the permissions are read when theirs is).
function Set-HMADFormTabItem {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The tabs of a window.')]
    param([Parameter(Mandatory)] $Tabs, [Parameter(Mandatory)] [object[]]$Item)

    $selected = $Tabs.SelectedItem
    foreach ($tab in @($Tabs.Items)) { if (-not [object]::ReferenceEquals($tab, $selected)) { $null = $Tabs.Items.Remove($tab) } }
    for ($i = 0; $i -lt $Item.Count; $i++) { if (-not [object]::ReferenceEquals($Item[$i], $selected)) { $Tabs.Items.Insert($i, $Item[$i]) } }
}

# The strip of a form: the one its fields are on. A window of one question has none: with -Make, what it asks is put on
# the first tab, General, between what it says above and its error.
function Get-HMADFormStrip {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form, [switch]$Make)

    if ($Form.Strip) { return $Form.Strip }
    foreach ($field in $Form.Fields.Values) {
        $tab = Get-HMADFormTab -Control $field.Control
        if ($tab) { $Form.Strip = $tab.Parent; return $tab.Parent }
    }
    if (-not $Make) { return }
    $top = Get-HMADFormTop -Control @($Form.Fields.Values)[0].Control
    $held = @(foreach ($parts in $Form.Parts.Values) { foreach ($part in $parts) {
                for ($element = $part; $element -and -not [object]::ReferenceEquals($element.Parent, $top); $element = $element.Parent) { }
                if ($element) { $top.Children.IndexOf($element) }
            } })
    $range = $held | Measure-Object -Minimum -Maximum
    $first = [int]$range.Minimum
    $last = if ($Form.ErrorBlock -and [object]::ReferenceEquals($Form.ErrorBlock.Parent, $top)) { [Math]::Max([int]$range.Maximum, $top.Children.IndexOf($Form.ErrorBlock) - 1) } else { [int]$range.Maximum }
    $page = [Avalonia.Controls.StackPanel]::new()
    if ($top -is [Avalonia.Controls.StackPanel]) { $page.Spacing = $top.Spacing }
    $page.Margin = [Avalonia.Thickness]::new(0, 8, 0, 0)
    foreach ($child in @($top.Children)[$first..$last]) { Move-HMADFormElement -Form $Form -Element $child -Panel $page }
    $strip = [Avalonia.Controls.TabControl]::new()
    $strip.Classes.Add('form')
    $null = $strip.Items.Add((New-HMADFormTab -Name 'General' -Content $page))
    $top.Children.Insert($first, $strip)
    $Form.Undo.Add(@{ Type = 'Child'; Panel = $top; Element = $strip })
    Initialize-HMADFormTab -Tabs $strip -SameHeight
    $Form.Strip = $strip
    $strip
}

# A panel for the fields a tab receives. They scroll when they are many, and the window does not grow out of the screen:
# above $Height, in a window as high as its content, or under what the tab has (-Below). Where something around scrolls
# already, they do with it.
function New-HMADFormHost {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes a control in memory.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] $Within, [double]$Spacing = 8, [double]$Height = 400, [switch]$Below)

    $panel = [Avalonia.Controls.StackPanel]::new()
    $panel.Spacing = $Spacing
    $window = $null
    for ($element = $Within; $element; $element = $element.Parent) {
        if ($element -is [Avalonia.Controls.ScrollViewer]) { return @{ Panel = $panel; Content = $panel } }
        if ($element -is [Avalonia.Controls.Window]) { $window = $element }
    }
    $scroll = [Avalonia.Controls.ScrollViewer]::new()
    $scroll.Content = $panel
    if ($Below -or -not $window -or $window.SizeToContent -ne [Avalonia.Controls.SizeToContent]::Manual) { $scroll.MaxHeight = $Height }
    @{ Panel = $panel; Content = $scroll }
}

# The panel of the tab $Name for the fields that go there, made once: in a tab of its own when the window has none of this
# name.
function Get-HMADFormHost {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] [string]$Name)

    if ($Form.Hosts.ContainsKey($Name)) { return $Form.Hosts[$Name] }
    $strip = Get-HMADFormStrip -Form $Form -Make
    $tab = @($strip.Items | Where-Object { (Get-HMADFormTabName -Tab $_) -eq $Name })[0]
    # Last: what came last, see Move-HMADFormField.
    $made = @{ Panel = $null; Last = $null }
    if (-not $tab) {
        $new = New-HMADFormHost -Within $strip
        $new.Content.Margin = [Avalonia.Thickness]::new(0, 8, 0, 0)
        $tab = New-HMADFormTab -Name $Name -Content $new.Content
        $strip.Items.Insert((Get-HMADFormTabPlace -Form $Form.Spec -Name @($strip.Items | ForEach-Object { Get-HMADFormTabName -Tab $_ })), $tab)
        $Form.Undo.Add(@{ Type = 'Tab'; Tabs = $strip; Tab = $tab })
        $made.Panel = $new.Panel
    } elseif ($Form.Panel -and [object]::ReferenceEquals((Get-HMADFormTab -Control $Form.Panel), $tab)) {
        # The panel of New Object for the attributes the domain adds.
        $made.Panel = $Form.Panel
    } else {
        # Below what the tab has. Where the window does not use this tab (the account of a group), what it has stays hidden.
        $around = if ($tab.Content -is [Avalonia.Controls.ScrollViewer]) { $tab.Content } else { $tab }
        $content = $around.Content
        $outer = [Avalonia.Controls.StackPanel]::new()
        $outer.Spacing = if ($content -is [Avalonia.Controls.StackPanel]) { $content.Spacing } else { 8 }
        $outer.Margin = $content.Margin
        $own = [Avalonia.Controls.Panel]::new()
        Move-HMADFormElement -Form $Form -Element $content -Panel $own
        Set-HMADFormPart -Form $Form -Target $content -Name 'Margin' -Value ([Avalonia.Thickness]::new(0))
        # Its height was the one of the tabs.
        Set-HMADFormPart -Form $Form -Target $content -Name 'MinHeight' -Value 0
        $outer.Children.Add($own)
        $new = New-HMADFormHost -Within $around -Spacing $outer.Spacing -Height 320 -Below
        $outer.Children.Add($new.Content)
        $around.Content = $outer
        $Form.Undo.Add(@{ Type = 'Content'; Target = $around })
        Add-HMADFormFollower -Form $Form -Follower $own -Tab $tab
        $link = Get-HMADFormLink -Control $tab
        $link.Received = $true
        $Form.Undo.Add(@{ Type = 'Received'; Tab = $tab })
        Set-HMADFormTabVisible -Tab $tab -Visible (-not $link.Unused)
        $made.Panel = $new.Panel
    }
    $Form.Hosts[$Name] = $made
    $made
}

# ---- The fields ----------------------------------------------------------------------------------

# What goes with each field of the form to another tab: its control, its label, its buttons, what the catalog names, and the
# label of a second box. Found before anything moves.
function Get-HMADFormFieldPart {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field, [hashtable]$Ui = @{})

    $seen = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($part in @($Field.Control) + @($Field.Label) + @($Field.Buttons) + @($Field.Attached) + @(foreach ($name in $Field.Spec.Beside) { $Ui[$name] })) {
        if (-not $part) { continue }
        # A label the engine made is in the holder of the control.
        if ([object]::ReferenceEquals($part, $Field.Link.Title)) { continue }
        $held = Get-HMADFormHeld -Control $part
        if (-not $seen.Add($held)) { continue }
        $held
        if ($part -is [Avalonia.Controls.TextBox] -and -not [object]::ReferenceEquals($part, $Field.Control)) {
            $label = Find-HMADFormLabel -Control $part
            if ($label -and $seen.Add((Get-HMADFormHeld -Control $label))) { Get-HMADFormHeld -Control $label }
        }
    }
}

# An element that holds parts of this field only ($Own), with texts beside them or not: it goes whole.
function Test-HMADFormAlone {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Element, [Parameter(Mandatory)] $Own, [Parameter(Mandatory)] $Others)

    if ($Own.Contains($Element)) { return $true }
    if ($Others.Contains($Element) -or (Test-HMADFormUsable -Control $Element)) { return $false }
    foreach ($child in @(Get-HMADFormContent -Element $Element)) { if (-not (Test-HMADFormAlone -Element $child -Own $Own -Others $Others)) { return $false } }
    $true
}

# The elements of the window a field goes with, in their order: its parts, or the panels that hold nothing else. Found
# before anything moves: a panel of several fields stays, and is not the one of the last field that is left there.
function Get-HMADFormElement {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $form = $Field.Form
    $equal = [System.Collections.Generic.ReferenceEqualityComparer]::Instance
    $own = [System.Collections.Generic.HashSet[object]]::new([object[]]@($form.Parts[$Field.Name]), $equal)
    $others = [System.Collections.Generic.HashSet[object]]::new([object[]]@(foreach ($key in $form.Parts.Keys) { if ($key -ne $Field.Name) { $form.Parts[$key] } }; if ($form.ErrorBlock) { $form.ErrorBlock }), $equal)
    # The panel of the tab itself stays, or the one of the whole question in a window without tabs.
    $from = Get-HMADFormTab -Control $Field.Control
    $root = if (-not $from) { Get-HMADFormTop -Control $Field.Control } elseif ($from.Content -is [Avalonia.Controls.ScrollViewer]) { $from.Content.Content } else { $from.Content }
    $elements = [System.Collections.Generic.HashSet[object]]::new($equal)
    foreach ($part in $form.Parts[$Field.Name]) {
        if (-not [object]::ReferenceEquals((Get-HMADFormTab -Control $part), $from)) { continue }
        $element = $part
        while (($element.Parent -is [Avalonia.Controls.Panel] -or $element.Parent -is [Avalonia.Controls.Decorator]) -and -not [object]::ReferenceEquals($element.Parent, $root) -and (Test-HMADFormAlone -Element $element.Parent -Own $own -Others $others)) { $element = $element.Parent }
        $null = $elements.Add($element)
    }
    # Not what is in another one.
    foreach ($element in [Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($root)) {
        if (-not $elements.Contains($element)) { continue }
        for ($around = $element.Parent; $around -and -not $elements.Contains($around); $around = $around.Parent) { }
        if (-not $around) { $element }
    }
}

# The panel of a whole question, in a window without tabs.
function Get-HMADFormTop {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Control)

    $top = Get-HMADFormHeld -Control $Control
    while ($top.Parent -is [Avalonia.Controls.Panel]) { $top = $top.Parent }
    $top
}

# A grid of the same columns as another one, without a row.
function New-HMADFormRowGrid {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes a control in memory.')]
    param([Parameter(Mandatory)] $Grid)

    $new = [Avalonia.Controls.Grid]::new()
    foreach ($column in $Grid.ColumnDefinitions) {
        $copy = [Avalonia.Controls.ColumnDefinition]::new($column.Width)
        $copy.MinWidth = $column.MinWidth
        $copy.MaxWidth = $column.MaxWidth
        $new.ColumnDefinitions.Add($copy)
    }
    $new
}

# Moves elements of one row to the end of a grid of the same columns, in a row of their own (-Same: in its last row).
function Move-HMADFormRow {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The controls of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] [object[]]$Element, [Parameter(Mandatory)] $Grid, [switch]$Same)

    if (-not $Same) { $Grid.RowDefinitions.Add([Avalonia.Controls.RowDefinition]::new([Avalonia.Controls.GridLength]::Auto)) }
    foreach ($each in $Element) {
        $Form.Undo.Add(@{ Type = 'Row'; Element = $each; Value = [Avalonia.Controls.Grid]::GetRow($each) })
        [Avalonia.Controls.Grid]::SetRow($each, $Grid.RowDefinitions.Count - 1)
        Move-HMADFormElement -Form $Form -Element $each -Panel $Grid
    }
}

# Moves a field of the window to the tab $Name, after the fields it has.
function Move-HMADFormField {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A field of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [Parameter(Mandatory)] [string]$Name)

    $form = $Field.Form
    $target = Get-HMADFormHost -Form $form -Name $Name
    $from = Get-HMADFormTab -Control $Field.Control
    $elements = $form.Elements[$Field.Name]
    $grid = $elements[0].Parent
    $row = [Avalonia.Controls.Grid]::GetRow($elements[0])
    $inRow = $grid -is [Avalonia.Controls.Grid] -and $grid.ColumnDefinitions.Count -gt 1 -and -not @($elements | Where-Object { -not [object]::ReferenceEquals($_.Parent, $grid) -or [Avalonia.Controls.Grid]::GetRow($_) -ne $row }).Count
    $column = [Avalonia.Controls.Grid]::GetColumn($elements[0])
    # The panels the window can hide or disable around the field, those that go with it too: not the cell of a row, two
    # fields of a row can be in one place.
    $panels = [System.Collections.Generic.List[object]]::new()
    foreach ($around in @(Get-HMADFormAround -Control $Field.Control)) {
        if ($around -in $elements -and $inRow) { $panels.Clear() } else { $panels.Add($around) }
    }
    $last = $target.Last
    $beside = $inRow -and $last -and [object]::ReferenceEquals($last.Source, $grid)
    if ($beside -and $elements.Count -eq 1 -and $last.Cell -and $last.Row -eq $row -and $last.Column -lt $column) {
        # Beside the one that was on its left (the first name and the last name).
        if (-not $last.Grid) {
            $last.Grid = New-HMADFormRowGrid -Grid $grid
            Move-HMADFormRow -Form $form -Element $last.Cell -Grid $last.Grid
            $last.Wrapper.Children.Add($last.Grid)
        }
        Move-HMADFormRow -Form $form -Element $elements -Grid $last.Grid -Same
        $last.Column = $column
        Set-HMADFormPlace -Field $Field -Place $last.Wrapper
        return
    }
    if ($beside -and $elements.Count -gt 1 -and $last.Grid -and -not $last.Cell) {
        # Below the one before, its label under the other (the conditions of a policy).
        Move-HMADFormRow -Form $form -Element $elements -Grid $last.Grid
        Set-HMADFormPlace -Field $Field -Place $last.Wrapper
        return
    }
    $wrapper = [Avalonia.Controls.StackPanel]::new()
    $wrapper.Spacing = if ($grid -is [Avalonia.Controls.StackPanel] -and $grid.Orientation -eq [Avalonia.Layout.Orientation]::Vertical) { $grid.Spacing } else { 4 }
    $target.Last = @{ Wrapper = $wrapper; Source = $(if ($inRow) { $grid }); Row = $row; Column = $column; Cell = $(if ($inRow -and $elements.Count -eq 1) { $elements[0] }); Grid = $null }
    if ($inRow -and $elements.Count -gt 1) {
        $target.Last.Grid = New-HMADFormRowGrid -Grid $grid
        Move-HMADFormRow -Form $form -Element $elements -Grid $target.Last.Grid
        $wrapper.Children.Add($target.Last.Grid)
    } else { foreach ($each in $elements) { Move-HMADFormElement -Form $form -Element $each -Panel $wrapper } }
    $target.Panel.Children.Add($wrapper)
    $form.Undo.Add(@{ Type = 'Child'; Panel = $target.Panel; Element = $wrapper })
    Add-HMADFormFollower -Form $form -Follower $wrapper -Panels $panels.ToArray() -Tab $from
    Set-HMADFormPlace -Field $Field -Place $wrapper
}

# Where a field is on its new tab, which takes no place while it is hidden.
function Set-HMADFormPlace {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A field of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [Parameter(Mandatory)] $Place)

    $Field.Place = $Place
    $link = Get-HMADFormLink -Control $Place
    if (-not $link.Places) { $link.Places = [System.Collections.Generic.List[hashtable]]::new() }
    $link.Places.Add($Field)
}

# What the fields leave behind them: a panel of the window without a control (a border, a title) is hidden, the column of a
# grid without one takes no place.
function Hide-HMADFormRest {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form)

    $left = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($field in $Form.Fields.Values) { if ($field.Place) { foreach ($panel in (Get-HMADFormLink -Control $field.Place).Follows) { if ($panel) { $null = $left.Add($panel) } } } }
    # The panel of the tab stays: the tab is hidden when it has nothing to show.
    $empty = @($left | Where-Object { $_.Parent -is [Avalonia.Controls.Panel] -and -not (Test-HMADFormContent -Element $_) })
    foreach ($panel in $left) {
        if ($panel -in $empty) {
            # What is around it is hidden with it.
            if ($panel.Parent -in $empty) { continue }
            # By a holder: its own state is the one the window gives it, which the field follows.
            (Add-HMADFormHolder -Control $panel).Holder.IsVisible = $false
            $Form.Undo.Add(@{ Type = 'Hidden'; Element = $panel })
        } elseif ($panel -is [Avalonia.Controls.Grid] -and $panel.ColumnDefinitions.Count -gt 1) {
            $used = @($panel.Children | ForEach-Object { [Avalonia.Controls.Grid]::GetColumn($_) })
            $free = @(0..($panel.ColumnDefinitions.Count - 1) | Where-Object { $_ -notin $used })
            # Those of the fields, then the space beside each.
            foreach ($column in @($free | Where-Object { -not $panel.ColumnDefinitions[$_].Width.IsAbsolute -or $panel.ColumnDefinitions[$_].Width.Value -gt 20 })) {
                foreach ($each in @($column; @(($column + 1), ($column - 1) | Where-Object { $_ -in $free -and $panel.ColumnDefinitions[$_].Width.IsAbsolute -and $panel.ColumnDefinitions[$_].Width.Value -gt 0 }) | Select-Object -First 1)) {
                    Set-HMADFormPart -Form $Form -Target $panel.ColumnDefinitions[$each] -Name 'Width' -Value ([Avalonia.Controls.GridLength]::new(0))
                }
            }
        }
    }
}

# An element holds a control that the user uses, shown or not.
function Test-HMADFormContent {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Element)

    foreach ($child in @(Get-HMADFormContent -Element $Element)) { if ((Test-HMADFormUsable -Control $child) -or (Test-HMADFormContent -Element $child)) { return $true } }
    $false
}

# The tabs in the order of Forms.json, with the names it gives them; the form opens on the first one.
function Set-HMADFormTabOrder {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The tabs of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] [hashtable]$Layout)

    $strip = Get-HMADFormStrip -Form $Form
    if (-not $strip) { return }
    foreach ($wanted in $Layout.Tabs.Values) {
        if (-not $wanted.Label) { continue }
        # _ would be the mark of an access key.
        foreach ($tab in $strip.Items) { if ((Get-HMADFormTabName -Tab $tab) -eq $wanted.Name) { Set-HMADFormPart -Form $Form -Target $tab -Name 'Header' -Value (Select-HMADFormLabel -Label $wanted.Label).Replace('_', '__') } }
    }
    # The pages of the properties are in their order already.
    if (@($strip.Items | Where-Object { $_.Tag -is [OADUCPropertyPage] }).Count) { return }
    $before = @($strip.Items)
    $names = [string[]]@($before | ForEach-Object { Get-HMADFormTabName -Tab $_ })
    $order = Get-HMADFormTabOrder -Form $Form.Spec -Layout $Layout -Name $names
    # Not one whose every field is left out.
    $items = @(foreach ($name in $order) { $index = [Array]::IndexOf($names, $name); if ($index -ge 0) { $before[$index] } })
    if (@(0..($items.Count - 1) | Where-Object { -not [object]::ReferenceEquals($items[$_], $before[$_]) }).Count) {
        $Form.Undo.Add(@{ Type = 'Order'; Tabs = $strip; Items = $before })
        Set-HMADFormTabItem -Tabs $strip -Item $items
    }
}
