<#
    Forms.json applied to a window or to a panel of a console (HMADForm.ps1 reads it, the catalog of
    HMADFormCatalog.ps1 says the controls of each form).

    The controls of the window stay, and hold the values: its code (what OK reads, the names filled
    from others, what a type of record asks) does not know that the form was changed. A field hidden is
    its control put in a panel that is not shown, at the same place. A list is a drop-down list
    shown instead of the control, which gets the value chosen, and gives the one the window sets. A
    field read only is the text of the control on a colour, shown instead of it (a check box stays,
    on the same colour, and does not answer). A label is written again when the window writes it. A
    field added is a control of its own.

    What a command calculates (shown or not, read only or not, the value, the list) is in
    HMADFormRule.ps1, which calls Set-HMADFormFieldVisible, Set-HMADFormComputed and Set-HMADFormItem.
    Update-HMADFormLook draws a field as its state says. The fields that go to another tab, the tabs made,
    their order and their names are in HMADFormMove.ps1.

    Initialize-HMADForm applies a form, again each time it opens when its controls stay (the panels of
    Group Policy Management). Get-HMADFormProblem says, when OK is clicked, what is required and
    missing. Get-HMADFormAttribute gives the attributes added to a new object. A form that Forms.json
    does not change, or whose every line says what HMAD does, has no state ($null): these functions then do
    nothing.

    The state of a field is found from its control by a table that does not keep the closed windows
    (ConditionalWeakTable), and the handlers are no closures: a closure would not see the
    functions of the module.
#>

# What the engine knows of a control (or of a label): Holder, Box and Message once it is in a
# holder, the field it is for now.
$script:HMADFormLink = [System.Runtime.CompilerServices.ConditionalWeakTable[object, hashtable]]::new()
# The names $Request has of its own: a field of that name is in $Request.Values only.
$script:HMADFormReservedName = @('Form', 'Action', 'Field', 'Domain', 'Server', 'Container', 'DistinguishedName', 'Language', 'Values')

function Get-HMADFormLink {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [object]$Control)

    $link = $null
    if ($script:HMADFormLink.TryGetValue($Control, [ref]$link)) { return $link }
    $link = @{ Holder = $null; Inner = $null; Box = $null; Title = $null; Message = $null; MessageText = $null; Retry = $null; View = $null; ViewText = $null; Paint = $null; Focusable = $null; Field = $null; Watched = $false; Caption = $null; Busy = $false }
    $script:HMADFormLink.Add($Control, $link)
    $link
}

# ---- The labels ----------------------------------------------------------------------------------

# The text block a panel has at a place: itself, or the one a holder of the engine holds (a label
# hidden with its field once).
function Get-HMADFormHeldText {
    [CmdletBinding()]
    param([AllowNull()] $Element)

    if ($Element -is [Avalonia.Controls.TextBlock]) { return $Element }
    if ($Element -isnot [Avalonia.Controls.StackPanel] -or -not $Element.Children.Count -or $Element.Children[0] -isnot [Avalonia.Controls.Panel] -or $Element.Children[0].Children.Count -ne 1) { return }
    $held = $Element.Children[0].Children[0]
    $link = $null
    if ($held -is [Avalonia.Controls.TextBlock] -and $script:HMADFormLink.TryGetValue($held, [ref]$link) -and [object]::ReferenceEquals($link.Holder, $Element)) { $held }
}

# The label of a control: the text before it in its panel, or on the left in its row of a grid;
# else the one of the panel it is in.
function Find-HMADFormLabel {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Control)

    $child = $Control
    $own = $null
    for ($level = 0; $level -lt 4; $level++) {
        $parent = $child.Parent
        if ($parent -isnot [Avalonia.Controls.Panel]) { return }
        if ($parent -is [Avalonia.Controls.Grid]) {
            $row = [Avalonia.Controls.Grid]::GetRow($child)
            $column = [Avalonia.Controls.Grid]::GetColumn($child)
            $before = @($parent.Children | Where-Object { [Avalonia.Controls.Grid]::GetRow($_) -eq $row -and [Avalonia.Controls.Grid]::GetColumn($_) -lt $column -and (Get-HMADFormHeldText -Element $_) } |
                    Sort-Object -Property { [Avalonia.Controls.Grid]::GetColumn($_) })
            if ($before.Count) { return Get-HMADFormHeldText -Element $before[-1] }
        } else {
            $index = $parent.Children.IndexOf($child)
            if ($index -gt 0) {
                $previous = $parent.Children[$index - 1]
                $text = Get-HMADFormHeldText -Element $previous
                if ($text) {
                    # The label the engine made for a control that had none is not one of the window.
                    if ($script:HMADFormLink.TryGetValue($Control, [ref]$own) -and [object]::ReferenceEquals($own.Title, $text)) { return }
                    return $text
                }
                # The radio buttons under one label.
                if ($child -is [Avalonia.Controls.RadioButton] -and $previous -is [Avalonia.Controls.RadioButton]) { $child = $previous; $level--; continue }
                return
            }
        }
        $child = $parent
    }
}

# The text of a label or of a check box: a text, or a text in a block.
function Get-HMADFormCaptionText {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] $Label)

    if ($null -eq $Label) { return '' }
    if ($Label -is [Avalonia.Controls.TextBlock]) { return "$($Label.Text)" }
    if ($Label.Content -is [Avalonia.Controls.TextBlock]) { return "$($Label.Content.Text)" }
    "$($Label.Content)"
}
function Set-HMADFormCaptionText {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A text of a window.')]
    param([Parameter(Mandatory)] $Label, [AllowEmptyString()] [string]$Text)

    if ($Label -is [Avalonia.Controls.TextBlock]) { $Label.Text = $Text }
    elseif ($Label.Content -is [Avalonia.Controls.TextBlock]) { $Label.Content.Text = $Text }
    else { $Label.Content = $Text }
}

# Writes the label of a field: the one of Forms.json or the one the window wrote last, with a star
# when the field is required.
function Update-HMADFormCaption {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if (-not $Field.Label) { return }
    $link = Get-HMADFormLink -Control $Field.Label
    $written = "$($link.Caption)"
    $text = $written
    if ($Field.Caption) {
        # In a check box, _ would be the mark of an access key.
        $text = if ($Field.Label -is [Avalonia.Controls.TextBlock] -or $Field.Label.Content -is [Avalonia.Controls.TextBlock]) { $Field.Caption } else { $Field.Caption.Replace('_', '__') }
        # The colon of the other labels of the window.
        if ($written -match '\s?:\s*$' -and $text -notmatch '[:?]\s*$') { $text += $Matches[0].TrimEnd() }
    }
    # A star the window writes already is kept, never twice.
    $text = ($text -replace '\s*\*\s*$', '').TrimEnd()
    if ($Field.Required -or $written -match '\*\s*$') { $text += ' *' }
    $link.Busy = $true
    try { Set-HMADFormCaptionText -Label $Field.Label -Text $text } finally { $link.Busy = $false }
    if ($Field.Link -and $Field.Link.Box) { [Avalonia.Automation.AutomationProperties]::SetName($Field.Link.Box, (Get-HMADFormFieldName -Field $Field)) }
}

# Keeps the label of a field: what the window writes in it later is replaced too.
function Register-HMADFormCaption {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if (-not $Field.Label) { return }
    $link = Get-HMADFormLink -Control $Field.Label
    if ($null -eq $link.Caption) { $link.Caption = Get-HMADFormCaptionText -Label $Field.Label }
    $link.CaptionField = $Field
    if (-not $link.CaptionWatched) {
        $link.CaptionWatched = $true
        $Field.Label.add_PropertyChanged({
                param($label, $e)
                if ($e.Property.Name -notin 'Text', 'Content') { return }
                $found = Get-HMADFormLink -Control $label
                if ($found.Busy -or -not $found.CaptionField) { return }
                $found.Caption = Get-HMADFormCaptionText -Label $label
                Update-HMADFormCaption -Field $found.CaptionField
            })
    }
    Update-HMADFormCaption -Field $Field
}

# A field as the messages name it: its label without its colon.
function Get-HMADFormFieldName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $text = if ($Field.Caption) { $Field.Caption } elseif ($Field.Label) { "$((Get-HMADFormLink -Control $Field.Label).Caption)" } else { '' }
    if (-not $text -and $Field.Label) { $text = (Get-HMADFormCaptionText -Label $Field.Label) -replace ' \*$', '' }
    $text = $text -replace '\s*\*\s*$', '' -replace '\s?:\s*$', ''
    if ($text) { $text } elseif ($Field.Spec.Label) { Get-HMADFormSpecLabel -Label $Field.Spec.Label -Form (Get-HMADFormCatalog)[$Field.Form.Name] } else { $Field.Name }
}

# A label of the catalog in the language of the interface, as the window of $Form writes it: a text of the consoles of the
# directory or of the Group Policy (the same English text can have another translation in each), with its colon or not.
function Get-HMADFormSpecLabel {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Label, [AllowNull()] [hashtable]$Form)

    # A window written in XAML has its colon in its texts; those made from a model add it.
    $keys = if ($Form -and $Form.Mode -eq 'Edit' -and $Form.Class) { $Label, "${Label}:" } else { "${Label}:", $Label }
    foreach ($key in $keys) {
        $texts = if ($Form -and $Form.Part -eq 'Directory') { (Get-OADUCText $key), (Get-PSGPOText $key) } else { (Get-PSGPOText $key), (Get-OADUCText $key) }
        foreach ($text in $texts) { if ($text -cne $key) { return $text -replace '\s?:\s*$', '' } }
    }
    $Label
}

# ---- The values ----------------------------------------------------------------------------------

# The texts an original drop-down list shows, in its order.
function Get-HMADFormChoice {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)] $Control)

    , [string[]]@(foreach ($item in $Control.Items) {
            if ($item -is [Avalonia.Controls.ContentControl]) { "$($item.Content)" } else { "$item" }
        })
}

# The names of the same items, whatever the language of the window: those of the catalog, those the
# window keeps in the Tag of a list it makes, else the texts shown (the names of the directory, a value the
# catalog does not have).
function Get-HMADFormChoiceName {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $names = Get-HMADFormChoice -Control $Field.Control
    # An array, for a list of one value too: its first letter is not its name.
    $known = [string[]]@(if ($Field.Spec.Values.Count) { $Field.Spec.Values } elseif ($Field.Control.Tag -is [string[]]) { $Field.Control.Tag })
    for ($i = 0; $i -lt [Math]::Min($known.Count, $names.Count); $i++) { $names[$i] = $known[$i] }
    , $names
}

# The value of a field as the form has it: a text, a [decimal] or nothing for a number, true or
# false, the value of a choice by its name whatever the language, the texts of an attribute of
# several values.
function Get-HMADFormValue {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if ($Field.IsFixed) { if ($Field.Kind -eq 'Values') { return , [string[]]@($Field.FixedValue) } else { return $Field.FixedValue } }
    $control = $Field.Control
    switch ($Field.Kind) {
        'Number' { return $control.Value }
        'Check' { return [bool]$control.IsChecked }
        'Password' { return }
        'Other' { return }
        'Reference' { return "$($Field.Edit.Pending)" }
        'Values' { return , [string[]]@("$($control.Text)" -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        'Radio' {
            for ($i = 0; $i -lt $Field.Buttons.Count; $i++) { if ($Field.Buttons[$i].IsChecked) { return $Field.Spec.Values[$i] } }
            return ''
        }
        'Choice' {
            $index = $control.SelectedIndex
            if ($index -lt 0) { return '' }
            return (Get-HMADFormChoiceName -Field $Field)[$index]
        }
        default { return "$($control.Text)".Trim() }
    }
}

# What a choice, buttons or a number have when nothing is said: what the window had when the form opened, or chose
# itself since (Reset-HMADFormChoice), else the first one of the list; never what it has now, which a command may have
# given for what was typed before. Nothing only where the window had nothing: a window reads no choice as another
# one, and no number as 0 (a password without a minimum length).
function Get-HMADFormOwnChoice {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if (-not $Field.Own) { return '' }
    $names = [string[]]@(
        if ($Field.Kind -eq 'Radio') { if ($Field.List) { $Field.List.Items | ForEach-Object { $_.Value } } else { $Field.Spec.Values } }
        # The list of a hidden choice is not looked at.
        elseif ($Field.List -and $Field.Loaded -and ($Field.Kind -eq 'Number' -or $Field.Visible)) { Select-HMADFormItem -Field $Field -Item $Field.Items | ForEach-Object { $_.Value } })
    # While the list has none, the one of the window stays: OK waits for one of the list.
    if (-not $names.Count -and $Field.Kind -eq 'Number') { return $Field.Own }
    $now = ''
    if (-not $names.Count -and $Field.Kind -eq 'Choice') {
        $names = Get-HMADFormChoiceName -Field $Field
        $now = Get-HMADFormValue -Field $Field
    }
    foreach ($each in $names) { if ($each -eq $Field.Own) { return $each } }
    # The window has other choices than when the form opened, and made one: no list says another.
    if ($now) { return $now }
    if ($names.Count) { $names[0] } else { '' }
}

# Gives a value to a field of the form, as if it was typed; $false when the field does not have it.
function Set-HMADFormValue {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A value of a window.')]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowNull()] $Value, [string]$Label)

    # What changes meanwhile is not what the window fills itself.
    $before = $Field.Writing
    $Field.Writing = $true
    try { Write-HMADFormControl -Field $Field -Value $Value -Label $Label } finally { $Field.Writing = $before }
}

function Write-HMADFormControl {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowNull()] $Value, [string]$Label)

    $control = $Field.Control
    switch ($Field.Kind) {
        'Number' {
            if ("$Value" -eq '') { $Value = Get-HMADFormOwnChoice -Field $Field }
            if ("$Value" -eq '') { $control.Value = $null; return $true }
            $number = [decimal]0
            if (-not [decimal]::TryParse("$Value", [System.Globalization.NumberStyles]::Number, [cultureinfo]::InvariantCulture, [ref]$number)) { return $false }
            $control.Value = $number
        }
        'Check' { $control.IsChecked = [bool]$Value }
        'Radio' {
            if ("$Value" -eq '') { $Value = Get-HMADFormOwnChoice -Field $Field }
            $index = [Array]::FindIndex([string[]]$Field.Spec.Values, [Predicate[string]] { param($each) $each -eq "$Value" })
            if ($index -lt 0) { return -not $Value }
            $Field.Buttons[$index].IsChecked = $true
            # Those of a tab not shown yet are not in the window: they do not know each other.
            foreach ($button in $Field.Buttons) { if ($button.IsChecked -and -not [object]::ReferenceEquals($button, $Field.Buttons[$index])) { $button.IsChecked = $false } }
        }
        'Choice' {
            if ("$Value" -eq '') {
                $Value = Get-HMADFormOwnChoice -Field $Field
                if (-not $Value) { $control.SelectedIndex = -1; return $true }
            }
            $names = Get-HMADFormChoiceName -Field $Field
            $index = [Array]::FindIndex([string[]]$names, [Predicate[string]] { param($each) $each -eq "$Value" })
            if ($index -lt 0) { return $false }
            $control.SelectedIndex = $index
        }
        'Reference' {
            Set-HMADFormReference -Edit $Field.Edit -Value "$Value" -Text $(if ($Label) { $Label } elseif ("$Value" -match '^[\w-]+=') { [OADUCDirectory]::GetRdnValue("$Value") } else { "$Value" })
            if ($Field.Edit.Changed) { & $Field.Edit.Changed $Field.Edit }
        }
        'Values' { $control.Text = @($Value) -join [Environment]::NewLine }
        { $_ -in 'Password', 'Other' } { return $false }
        default { $control.Text = "$Value" }
    }
    $true
}

# The object a reference names, and its name shown. Another object of the same name is a change too: the
# text of the window does not say it.
function Set-HMADFormReference {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A value of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Edit, [AllowEmptyString()] [string]$Value, [AllowEmptyString()] [string]$Text)

    $same = "$($Edit.Pending)" -cne $Value -and "$($Edit.Name.Text)" -ceq $Text
    $Edit.Pending = $Value
    $Edit.Name.Text = $Text
    if (-not $same) { return }
    $link = $null
    if ($script:HMADFormLink.TryGetValue($Edit.Name, [ref]$link) -and $link.Field) { Update-HMADFormFromControl -Field $link.Field -Property 'Text' }
}

# A field without a value.
function Test-HMADFormEmpty {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    switch ($Field.Kind) {
        'Password' { return -not $Field.Control.Text }
        { $_ -in 'Check', 'Other' } { return $false }
        'Number' { return $null -eq $Field.Control.Value }
        'Values' { return -not (Get-HMADFormValue -Field $Field).Count }
        # An account that never expires has no date.
        'Date' { return "$($Field.Control.Text)".Trim() -in '', 'Never', (Get-PSGPOText 'Never') }
        default { return -not "$(Get-HMADFormValue -Field $Field)".Trim() }
    }
}

# The field is shown and can be changed now: not one of a panel the window does not show (the
# priority of a record that is not MX), nor one it disables (the age of a policy not enforced).
function Test-HMADFormShown {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if (-not $Field.Visible) { return $false }
    # The holder is not shown when the field is hidden: seen above.
    $inner = if ($Field.Link) { $Field.Link.Inner }
    for ($element = $Field.Control; $element; $element = $element.Parent) {
        if ($element -is [Avalonia.Controls.TopLevel]) { break }
        if ($element -isnot [Avalonia.Controls.Control] -or ($inner -and [object]::ReferenceEquals($element, $inner))) { continue }
        if (-not $element.IsVisible -or -not $element.IsEnabled) { return $false }
    }
    $true
}

# What the form holds, for a command: $Request.Values, and each value by its name
# ($Request.l). Never a password. Values only: nothing of the window goes with it.
function Get-HMADFormRequest {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [hashtable]$Form, [string]$FieldName)

    $values = [ordered]@{}
    foreach ($field in $Form.Fields.Values) {
        if ($field.Kind -in 'Password', 'Other') { continue }
        $value = Get-HMADFormValue -Field $field
        $values[$field.Name] = if ($field.Kind -eq 'Values') { , [string[]]@($value) } else { $value }
    }
    $directory = $Form.Directory
    $request = [ordered]@{
        Form = $Form.Name; Action = $Form.Action; Field = $FieldName
        Domain = "$(if ($directory) { $directory.DomainName })"; Server = "$(if ($directory) { $directory.Server })"
        Container = "$($Form.Container)"; DistinguishedName = "$($Form.DistinguishedName)"; Language = "$script:PSGPOLanguage"
        Values = [pscustomobject]$values
    }
    foreach ($name in $values.Keys) { if ($name -notin $script:HMADFormReservedName) { $request[$name] = $values[$name] } }
    [pscustomobject]$request
}

# ---- The controls --------------------------------------------------------------------------------

# Puts a control in a holder at its place: the control in a panel (shown or not), the drop-down
# list, its message and its label beside it. Once for a control: the holder stays.
function Add-HMADFormHolder {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] $Control)

    $link = Get-HMADFormLink -Control $Control
    if ($link.Holder) { return $link }
    $parent = $Control.Parent
    $holder = [Avalonia.Controls.StackPanel]::new()
    $holder.Spacing = 4
    foreach ($property in [Avalonia.Controls.Grid]::RowProperty, [Avalonia.Controls.Grid]::ColumnProperty, [Avalonia.Controls.Grid]::RowSpanProperty, [Avalonia.Controls.Grid]::ColumnSpanProperty, [Avalonia.Controls.DockPanel]::DockProperty) {
        if ($Control.IsSet($property)) { $null = $holder.SetValue($property, $Control.GetValue($property)) }
    }
    $holder.Margin = $Control.Margin
    $holder.HorizontalAlignment = $Control.HorizontalAlignment
    $holder.VerticalAlignment = $Control.VerticalAlignment
    $holder.IsVisible = $Control.IsVisible
    $inner = [Avalonia.Controls.Panel]::new()
    if ($parent -is [Avalonia.Controls.Panel]) {
        $index = $parent.Children.IndexOf($Control)
        $parent.Children.RemoveAt($index)
        $parent.Children.Insert($index, $holder)
    } elseif ($parent -is [Avalonia.Controls.Decorator]) { $parent.Child = $holder }
    elseif ($parent -is [Avalonia.Controls.ContentControl]) { $parent.Content = $holder }
    else { throw "The control $($Control.Name) is in a $($parent.GetType().Name): its form is not changed." }
    $Control.Margin = [Avalonia.Thickness]::new(0)
    $inner.Children.Add($Control)
    $holder.Children.Add($inner)
    $link.Holder = $holder
    $link.Inner = $inner
    $link
}

# The drop-down list of a field, made once in its holder.
function Add-HMADFormBox {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $link = Add-HMADFormHolder -Control $Field.Control
    if ($link.Box) { return }
    $box = [Avalonia.Controls.ComboBox]::new()
    $box.HorizontalAlignment = [Avalonia.Layout.HorizontalAlignment]::Stretch
    $box.MaxDropDownHeight = 360
    $box.IsTextSearchEnabled = $true
    foreach ($name in 'Width', 'MinWidth', 'MaxWidth') { $box.$name = $Field.Control.$name }
    $box.Tag = [System.WeakReference]::new($Field.Control)
    $box.add_SelectionChanged({
            param($list)
            $control = $list.Tag.Target
            if ($control) { Update-HMADFormFromList -Link (Get-HMADFormLink -Control $control) }
        })
    $link.Holder.Children.Insert($link.Holder.Children.IndexOf($link.Inner) + 1, $box)
    $link.Box = $box
    [Avalonia.Automation.AutomationProperties]::SetName($box, (Get-HMADFormFieldName -Field $Field))
}

# What a field read only shows instead of its control: its value, that can be copied, on a colour. Once
# in its holder.
function Add-HMADFormView {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $link = Add-HMADFormHolder -Control $Field.Control
    if ($link.View) { return }
    $view = [Avalonia.Controls.Border]::new()
    $view.BorderThickness = [Avalonia.Thickness]::new(1)
    $view.CornerRadius = [Avalonia.CornerRadius]::new(3)
    $view.Padding = [Avalonia.Thickness]::new(8, 6)
    $view.MinHeight = 32
    foreach ($name in 'Width', 'MinWidth', 'MaxWidth') { $view.$name = $Field.Control.$name }
    $null = $view.Bind([Avalonia.Controls.Border]::BackgroundProperty, [Avalonia.Controls.ResourceNodeExtensions]::GetResourceObservable($view, 'ReadOnlyBrush', $null))
    $null = $view.Bind([Avalonia.Controls.Border]::BorderBrushProperty, [Avalonia.Controls.ResourceNodeExtensions]::GetResourceObservable($view, 'ReadOnlyBorderBrush', $null))
    [Avalonia.Controls.ToolTip]::SetTip($view, (Get-PSGPOText 'Read only'))
    $text = [Avalonia.Controls.SelectableTextBlock]::new()
    $text.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
    $text.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
    $view.Child = $text
    $link.Holder.Children.Insert($link.Holder.Children.IndexOf($link.Inner) + 1, $view)
    $link.View = $view
    $link.ViewText = $text
}

# A control that stays where its field is read only (a check box, a button, a control of several
# values): on the colour, and it does not answer.
function Set-HMADFormPartLocked {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A control of a window.')]
    param([Parameter(Mandatory)] $Control, [Parameter(Mandatory)] [bool]$Locked, [switch]$Disable)

    $link = Get-HMADFormLink -Control $Control
    if (-not $Locked -and -not $link.Holder) { return }
    $link = Add-HMADFormHolder -Control $Control
    if ($Disable) { $link.Inner.IsEnabled = -not $Locked }
    else {
        $link.Inner.IsHitTestVisible = -not $Locked
        if ($null -eq $link.Focusable) { $link.Focusable = $Control.Focusable }
        $Control.Focusable = $link.Focusable -and -not $Locked
        # It keeps the keyboard otherwise: the space bar would still change it.
        if ($Locked -and $Control.IsKeyboardFocusWithin) { $top = [Avalonia.Controls.TopLevel]::GetTopLevel($Control); if ($top) { $top.FocusManager.ClearFocus() } }
    }
    if ($Locked -and -not $link.Paint) {
        $link.Paint = $link.Inner.Bind([Avalonia.Controls.Panel]::BackgroundProperty, [Avalonia.Controls.ResourceNodeExtensions]::GetResourceObservable($link.Inner, 'ReadOnlyBrush', $null))
        [Avalonia.Controls.ToolTip]::SetTip($link.Holder, (Get-PSGPOText 'Read only'))
    } elseif (-not $Locked -and $link.Paint) {
        $link.Paint.Dispose()
        $link.Paint = $null
        $link.Inner.ClearValue([Avalonia.Controls.Panel]::BackgroundProperty)
        [Avalonia.Controls.ToolTip]::SetTip($link.Holder, $null)
    }
}

# The message of a field and Try again, made once in its holder.
function Add-HMADFormMessage {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $link = Add-HMADFormHolder -Control $Field.Control
    if ($link.Message) { return }
    $message = [Avalonia.Controls.StackPanel]::new()
    $message.Spacing = 4
    $message.IsVisible = $false
    $text = [Avalonia.Controls.TextBlock]::new()
    $text.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
    $text.FontSize = 12
    $text.Foreground = [Avalonia.Media.Brush]::Parse('#C42B1C')
    $message.Children.Add($text)
    $retry = [Avalonia.Controls.Button]::new()
    $retry.Content = Get-PSGPOText 'Try again'
    $retry.Tag = [System.WeakReference]::new($Field.Control)
    $retry.Add_Click({
            param($button)
            $control = $button.Tag.Target
            $field = if ($control) { (Get-HMADFormLink -Control $control).Field }
            if ($field) { foreach ($rule in @($field.Rules.Values | Where-Object { $_.Problem })) { Start-HMADFormRule -Rule $rule } }
        })
    $message.Children.Add($retry)
    $link.Holder.Children.Add($message)
    $link.Message = $message
    $link.MessageText = $text
    $link.Retry = $retry
}

# What is said under a field: why what a command gives for it is not known; nothing.
function Update-HMADFormMessage {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $texts = @(foreach ($rule in $Field.Rules.Values) {
            if (-not $rule.Problem) { continue }
            switch ($rule.Type) {
                'visible' { Get-PSGPOText 'Whether this field is shown cannot be calculated: {0}' $rule.Problem }
                'readOnly' { Get-PSGPOText 'Whether this field is read only cannot be calculated: {0}' $rule.Problem }
                'default' { Get-PSGPOText 'The value cannot be calculated: {0}' $rule.Problem }
                'list' { Get-PSGPOText 'The list cannot be read: {0}' $rule.Problem }
            }
        })
    if (-not $Field.Link.Message) { if (-not $texts.Count) { return }; Add-HMADFormMessage -Field $Field }
    $Field.Link.MessageText.Text = $texts -join [Environment]::NewLine
    $Field.Link.Message.IsVisible = [bool]$texts.Count
}

# ---- The state of a field ------------------------------------------------------------------------

# A field nobody can change now: read only, or what says it is not known.
function Test-HMADFormLocked {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    # The window shows it as a text already.
    if ($Field.IsFixed) { return $false }
    if ($Field.ReadOnly) { return $true }
    foreach ($type in 'visible', 'readOnly') { if ($Field.Rules[$type] -and -not $Field.Rules[$type].Known) { return $true } }
    [bool]($Field.Rules['visible'] -and $Field.Rules['visible'].Failed)
}

# The text of a field read only: what its control, or its list, would show.
function Get-HMADFormShownText {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $text = switch ($Field.Kind) {
        'Choice' { if ($Field.Control.SelectedIndex -ge 0) { (Get-HMADFormChoice -Control $Field.Control)[$Field.Control.SelectedIndex] } else { '' } }
        'Number' { if ($null -eq $Field.Control.Value) { '' } else { $Field.Control.Value.ToString([cultureinfo]::CurrentCulture) } }
        'Reference' { "$($Field.Edit.Name.Text)" }
        default { "$($Field.Control.Text)" }
    }
    if ($Field.List -and $Field.Items) {
        $value = "$(Get-HMADFormValue -Field $Field)"
        $item = @($Field.Items | Where-Object { $value -and $_.Value -eq $value })[0]
        if ($item -and ($Field.Kind -ne 'Choice' -or $item.Label -cne $item.Value)) { $text = "$($item.Label)" }
    }
    if (-not $text -and @($Field.Rules.Values | Where-Object { $_.Reading }).Count) { return Get-PSGPOText 'Calculating...' }
    "$text"
}

# Draws a field as its state is: shown or not, its control, its list or its text on the colour of what
# is read only.
function Update-HMADFormLook {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $link = $Field.Link
    # A field without a holder is as the window makes it.
    if (-not $link.Holder -or $Field.Form.Closed) { return }
    $locked = Test-HMADFormLocked -Field $Field
    $isText = $Field.Kind -notin 'Check', 'Radio', 'Other', 'Password'
    $hasBox = $Field.List -and $link.Box
    $focus = @($link.View, $link.Box, $link.Inner | Where-Object { $_ -and $_.IsKeyboardFocusWithin })[0]
    if ($locked -and $isText) { Add-HMADFormView -Field $Field }
    $link.Holder.IsVisible = $Field.Visible -and $Field.Control.IsVisible
    $link.Inner.IsVisible = -not $hasBox -and -not ($locked -and $isText)
    if ($hasBox) {
        # It cannot be opened while it is read, nor when the window disables its control, or only shows it (the name of
        # a record that exists).
        $reading = $Field.Rules['list'] -and $Field.Rules['list'].Reading
        $link.Box.IsVisible = -not $locked
        $link.Box.IsEnabled = $Field.Control.IsEnabled -and -not $reading -and -not ($Field.Control -is [Avalonia.Controls.TextBox] -and $Field.Control.IsReadOnly)
        $link.Box.PlaceholderText = if ($reading) { Get-PSGPOText 'Reading the list...' } elseif ($Field.Loaded -and -not @($Field.Items).Count) { Get-PSGPOText 'No value to choose' } else { '' }
    }
    if ($link.View) {
        $link.View.IsVisible = $locked -and $isText
        if ($locked) { $link.ViewText.Text = Get-HMADFormShownText -Field $Field }
    }
    if (-not $isText) { foreach ($part in @(if ($Field.Kind -eq 'Radio') { $Field.Buttons } else { $Field.Control })) { Set-HMADFormPartLocked -Control $part -Locked $locked -Disable:($Field.Kind -eq 'Other') } }
    foreach ($button in $Field.Attached) { $held = Get-HMADFormLink -Control $button; if ($locked -or $held.Holder) { (Add-HMADFormHolder -Control $button).Inner.IsEnabled = -not $locked } }
    # What had the keyboard is not shown any more (the text of a field not known yet, the box of one read only now), and
    # would still get what is typed: what takes its place has it, or the first field that can be used.
    if ($focus -and -not $focus.IsVisible -and $link.Holder.IsVisible) {
        Show-HMADFormField -Field $Field
        if ($focus.IsKeyboardFocusWithin) { Show-HMADFormStart -Control $Field.Control }
    }
}

# Shows or hides a field. Hidden, it has again the value it started with (its default, the one of the
# object, what a command calculates): nobody writes a value that is not seen.
function Set-HMADFormFieldVisible {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A field of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [Parameter(Mandatory)] [bool]$Visible)

    $was = $Field.Visible
    # Who has the keyboard: the text of a field not known yet, or a control of the field, which somebody uses.
    $onText = $Field.Link.View -and $Field.Link.View.IsKeyboardFocusWithin
    $isUsed = @(@($Field.Control, $Field.Link.Box) + @($Field.Others) | Where-Object { $_ -and $_.IsKeyboardFocusWithin }).Count
    $Field.Visible = $Visible
    foreach ($other in $Field.Others) { (Add-HMADFormHolder -Control $other).Holder.IsVisible = $Visible }
    if ($Visible) {
        foreach ($rule in @($Field.Rules.Values | Where-Object { $_.Stale })) { Start-HMADFormRule -Rule $rule }
        # Its list was not followed while it was hidden.
        if (-not $was -and $Field.Loaded -and $Field.Link.Box) {
            if ($Field.Rules['list'] -and $Field.Rules['list'].Reading) { $Field.Link.Busy = $true; try { $Field.Link.Box.SelectedIndex = -1 } finally { $Field.Link.Busy = $false } }
            else { Set-HMADFormItem -Field $Field -Item $Field.Items }
        }
        # Nor were the buttons it leaves.
        if (-not $was -and $Field.Kind -eq 'Radio' -and $Field.List -and $Field.Computed -and -not $Field.Typed) { Set-HMADFormComputedValue -Field $Field }
    } elseif ($was) { Restore-HMADFormStart -Field $Field }
    Update-HMADFormLook -Field $Field
    if ($was -ne $Visible -and $Field.Form.OnVisible) { & $Field.Form.OnVisible $Field.Form }
    if ($Visible) { return }
    # The form opened on its text: on the first field of the tab shown now.
    if ($onText) { Show-HMADFormStart -Control $Field.Control }
    # It would still get what is typed, and have a value that is not seen; nor is it typed in another field.
    elseif ($isUsed) { $top = [Avalonia.Controls.TopLevel]::GetTopLevel($Field.Control); if ($top) { $top.FocusManager.ClearFocus() } }
}

# The value Forms.json gives to a field: the one its command calculated, or its default; nothing when there is none.
function Get-HMADFormGiven {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    if ($Field.Kept) { return }
    if ($Field.Computed) { if ("$($Field.Computed.Value)") { $Field.Computed }; return }
    if ($Field.Change -and $null -ne $Field.Change.Default) { @{ Value = $Field.Change.Default; Label = '' } }
}

# The window has just chosen a value itself (the first option of another vendor class that is not set): it is not one the
# user chose, and the one of Forms.json takes its place when the window has it. It is the one of the window from now on.
function Reset-HMADFormChoice {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A value of a window.')]
    param([AllowNull()] [hashtable]$Form, [Parameter(Mandatory)] [string]$Name)

    if (-not $Form -or $Form.Closed -or -not $Form.Fields.Contains($Name)) { return }
    $field = $Form.Fields[$Name]
    $field.Typed = $false
    if ($field.Own) { $field.Own = "$(Get-HMADFormValue -Field $field)" }
    $given = Get-HMADFormGiven -Field $field
    if (-not $given) { return }
    $before = $Form.Applying
    $Form.Applying = $true
    try {
        # Where nobody can correct it, or with a list, a calculated value the field does not have is an error.
        if ($field.Computed -and ($field.List -or -not $field.Visible -or (Test-HMADFormLocked -Field $field))) { Set-HMADFormComputedValue -Field $field }
        elseif (Set-HMADFormValue -Field $field -Value $given.Value -Label "$($given.Label)") { Set-HMADFormMissing -Field $field }
    } finally { $Form.Applying = $before }
    Update-HMADFormMessage -Field $field
    Update-HMADFormLook -Field $field
}

# What the parts of a control have that its value does not say: the boxes of a list of check boxes, the text of
# the members of a group, the operator beside a condition.
function Get-HMADFormPart {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $parts = @(if ($Field.Kind -eq 'Other') { $Field.Control; [Avalonia.LogicalTree.LogicalExtensions]::GetLogicalDescendants($Field.Control) })
    $parts += @($Field.Attached | Where-Object { $_ -isnot [Avalonia.Controls.TextBox] })
    foreach ($part in $parts) {
        # A radio button is a check box here.
        if ($part -is [Avalonia.Controls.Primitives.ToggleButton]) { @{ Control = $part; Name = 'IsChecked'; Value = $part.IsChecked } }
        elseif ($part -is [Avalonia.Controls.ComboBox]) { @{ Control = $part; Name = 'SelectedIndex'; Value = $part.SelectedIndex } }
        elseif ($part -is [Avalonia.Controls.TextBox]) { @{ Control = $part; Name = 'Text'; Value = $part.Text } }
    }
}

# A field has again the value it started with, whatever was typed.
function Restore-HMADFormStart {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $Field.Typed = $false
    if ($Field.IsFixed) { return }
    foreach ($part in $Field.Start.Parts) { $part.Control.($part.Name) = $part.Value }
    if ($Field.Kind -eq 'Other') {
        # What its controls do not hold: the window puts it back (the hours of a schedule).
        if ($Field.Form.OnRestore) { & $Field.Form.OnRestore $Field }
        return
    }
    $given = Get-HMADFormGiven -Field $Field
    # The window fills it from the others: what it wrote last, then it goes on.
    if ($Field.Spec.Filled -and -not $Field.Computed -and -not $given) {
        if ($null -eq $Field.Filled) { return }
        $null = Set-HMADFormValue -Field $Field -Value $Field.Filled
        if ($Field.Form.OnFill) { & $Field.Form.OnFill $Field }
        return
    }
    if ($Field.Kind -eq 'Password') {
        foreach ($box in @($Field.Control) + @($Field.Others | Where-Object { $_ -is [Avalonia.Controls.TextBox] })) { $box.Text = '' }
        return
    }
    if ($Field.Computed) {
        # Nobody can correct it there: a value its list does not have is an error, as when it is calculated.
        Set-HMADFormComputedValue -Field $Field
        return
    }
    $start = if ($given) { $given } else { $Field.Start }
    $null = Set-HMADFormValue -Field $Field -Value $start.Value -Label "$($start.Label)"
}

# What each field has now is where it starts from: when the form opens, and once the changes of an object
# are written.
function Update-HMADFormStart {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Form)

    if (-not $Form -or $Form.Closed) { return }
    foreach ($field in $Form.Fields.Values) {
        # The default a list will give once it is read.
        $value = if ($null -ne $field.Default) { $field.Default } else { Get-HMADFormValue -Field $field }
        $field.Start = @{ Value = $(if ($field.Kind -eq 'Values') { , [string[]]@($value) } else { $value }); Label = $(if ($field.Kind -eq 'Reference' -and $field.Edit) { "$($field.Edit.Name.Text)" } else { '' }) }
        # A date can have a text that is no value (Never).
        $field.Start.Empty = $null -eq $field.Default -and (Test-HMADFormEmpty -Field $field)
        $field.Start.Parts = @(if (-not $field.IsFixed) { Get-HMADFormPart -Field $field })
        $field.Computed = $null
        $field.Typed = $false
        if ($field.Spec.Filled) { $field.Filled = Get-HMADFormValue -Field $field }
    }
}

# The items the list of a field can show: those of a choice the window does not have now are left
# out (the site links of the forest, the options of a class).
function Select-HMADFormItem {
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowEmptyCollection()] [hashtable[]]$Item = @())

    if ($Field.Kind -ne 'Choice') { return $Item }
    $texts = Get-HMADFormChoice -Control $Field.Control
    $names = Get-HMADFormChoiceName -Field $Field
    foreach ($each in $Item) {
        $index = [Array]::FindIndex([string[]]$names, [Predicate[string]] { param($name) $name -eq $each.Value })
        if ($index -lt 0 -or $index -ge $texts.Count) { continue }
        # A value of the window without a label of its own: as the window shows it.
        if ("$($each.Label)" -ceq $each.Value) { @{ Value = $names[$index]; Label = $texts[$index] } } else { @{ Value = $names[$index]; Label = $each.Label } }
    }
}

# Shows the values of a list, and the one the field has among them. In a new object, a value
# that is not in the list is forgotten; an object that exists, or what the window was opened from, keeps
# its own, shown with the others.
function Set-HMADFormItem {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A list of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowEmptyCollection()] [hashtable[]]$Item = @())

    $Field.Items = [hashtable[]]@($Item)
    $Field.Loaded = $true
    # Hidden, it has the value it started with: the list says something again once the field is shown.
    if (-not $Field.Visible) { return }
    # A value typed or chosen that the list does not have any more: the one of the command again.
    if ($Field.Typed -and $Field.Computed -and -not $Field.Kept -and "$(Get-HMADFormValue -Field $Field)" -notin @(Select-HMADFormItem -Field $Field -Item $Field.Items | ForEach-Object { $_.Value })) {
        $Field.Typed = $false
        if ("$($Field.Computed.Value)") { $Field.Default = $Field.Computed.Value }
    }
    # The value of a command that the field still has: the list must have it too, now and the next time.
    if ($null -eq $Field.Default -and $Field.Computed -and "$($Field.Computed.Value)" -and "$(Get-HMADFormValue -Field $Field)" -eq "$($Field.Computed.Value)") { $Field.Default = $Field.Computed.Value }
    # The default, once: the list that has it may be read after the form is shown.
    if ($null -ne $Field.Default -and -not $Field.Kept) {
        $default = @(Select-HMADFormItem -Field $Field -Item $Field.Items | Where-Object { $_.Value -eq "$($Field.Default)" })[0]
        $rule = $Field.Rules['default']
        $list = $Field.Rules['list']
        $change = { param($Value, $Label) $Field.Link.Busy = $true; try { $null = Set-HMADFormValue -Field $Field -Value $Value -Label $Label } finally { $Field.Link.Busy = $false }; Update-HMADFormDependent -Form $Field.Form -Name $Field.Name }
        if ($default) {
            $Field.Default = $null
            Set-HMADFormMissing -Field $Field
            if ("$(Get-HMADFormValue -Field $Field)" -cne $default.Value) { & $change $default.Value $default.Label }
        } elseif ($rule -and -not ($list -and $list.Reading)) {
            # A command gave it, and the list does not have it: the value of before is not the one of now.
            if (-not (Test-HMADFormEmpty -Field $Field)) { & $change '' '' }
            if (-not ($list -and $list.Problem)) { Set-HMADFormMissing -Field $Field -Value "$($Field.Default)" }
        }
    }
    Update-HMADFormList -Field $Field -Listed:(-not ($Field.Rules['list'] -and $Field.Rules['list'].Problem))
}

# The drop-down list as its items and the value of the control are now. Not for a hidden field: see above.
# -Listed: the list has just been read. Only then a value it does not have was chosen in the one of before; else the
# window wrote it, such as the one the directory has now, or nobody knows what the list has.
function Update-HMADFormList {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field, [switch]$Listed)

    $link = $Field.Link
    if (-not $Field.Loaded -or $link.Busy -or -not $Field.Visible) { return }
    $forgotten = $false
    # A choice of the window always has a value, and a number that had one too: empty, 0 would be written.
    $always = $Field.Kind -eq 'Choice' -or ($Field.Kind -eq 'Number' -and $Field.Own)
    $link.Busy = $true
    try {
        $items = [System.Collections.Generic.List[hashtable]]::new()
        $shown = [hashtable[]]@(Select-HMADFormItem -Field $Field -Item $Field.Items)
        # No value is a choice too, unless the field is required or always has one.
        if (-not $Field.Required -and -not $always) { $items.Add(@{ Value = ''; Label = '' }) }
        foreach ($each in $shown) { $items.Add($each) }
        $read = { param($Value) if ($Field.Kind -eq 'Number') { ConvertTo-HMADFormNumber -Text "$Value" } else { "$Value" } }
        $find = {
            param([string]$Value)
            for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Value -ceq $Value) { return $i } }
            for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Value -eq $Value) { return $i } }
            -1
        }
        $value = & $read (Get-HMADFormValue -Field $Field)
        $index = & $find $value
        if ($index -lt 0 -and $value -and -not $Field.Kept) {
            # A choice and a number: the one of the window when the list has it, else the first one.
            $at = if ($Field.Own) { [Math]::Max((& $find "$($Field.Own)"), 0) } else { 0 }
            $first = if ($always -and $items.Count) { $items[$at] }
            # What it started with is what the list gives, not what the list does not have.
            if ($first -and $value -eq (& $read $Field.Start.Value)) { $Field.Start.Value = $first.Value }
            $null = Set-HMADFormValue -Field $Field -Value $(if ($first) { $first.Value } else { '' })
            $index = if ($first) { $at } elseif ($items.Count -and -not $items[0].Value) { 0 } else { -1 }
            $forgotten = (& $read (Get-HMADFormValue -Field $Field)) -cne $value
            # Its command, or the window, gives it one again.
            $Field.Typed = $false
        } elseif ($index -lt 0 -and $value) {
            # The value of the object stays, not the one chosen in the list of before.
            if ($Listed -and $value -ne (& $read $Field.Start.Value) -and -not ($Field.Spec.Filled -and $value -eq "$($Field.Filled)")) {
                $null = Set-HMADFormValue -Field $Field -Value $Field.Start.Value -Label "$($Field.Start.Label)"
                $Field.Typed = $false
                $forgotten = $true
                $value = & $read (Get-HMADFormValue -Field $Field)
                $index = & $find $value
            }
            if ($index -lt 0 -and $value) {
                $label = if ($Field.Kind -eq 'Reference') { "$($Field.Edit.Name.Text)" } elseif ($Field.Kind -eq 'Choice') { (Get-HMADFormChoice -Control $Field.Control)[$Field.Control.SelectedIndex] } else { $value }
                $items.Insert(0, @{ Value = $value; Label = $label })
                $index = 0
            }
        }
        $link.Items = $items
        $link.Box.ItemsSource = [string[]]@($items | ForEach-Object { "$($_.Label)" })
        $link.Box.SelectedIndex = $index
    } finally { $link.Busy = $false }
    if ($forgotten) { Update-HMADFormDependent -Form $Field.Form -Name $Field.Name }
}

# A value chosen in a list: the control of the window gets it.
function Update-HMADFormFromList {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Link)

    $field = $Link.Field
    if ($Link.Busy -or -not $field -or -not $Link.Items -or $Link.Box.SelectedIndex -lt 0) { return }
    $item = $Link.Items[$Link.Box.SelectedIndex]
    # Once it is chosen, the default that waits for its list is not.
    $field.Default = $null
    Set-HMADFormMissing -Field $field
    Update-HMADFormMessage -Field $field
    $Link.Busy = $true
    try { $null = Set-HMADFormValue -Field $field -Value $item.Value -Label "$($item.Label)" } finally { $Link.Busy = $false }
    # Chosen is typed: the window, or a command, does not write over it.
    $field.Typed = [bool]$item.Value
    Update-HMADFormDependent -Form $field.Form -Name $field.Name
}

# Follows a control of the form: what is typed or what the window sets goes to its list and to those
# that depend on it; shown, hidden, enabled or disabled, its list is too.
function Register-HMADFormControl {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $targets = switch ($Field.Kind) { 'Radio' { $Field.Buttons } 'Reference' { @($Field.Control, $Field.Edit.Name) } default { $Field.Control } }
    foreach ($target in @($targets)) {
        $link = Get-HMADFormLink -Control $target
        $link.Field = $Field
        if ($link.Watched) { continue }
        $link.Watched = $true
        $target.add_PropertyChanged({
                param($control, $e)
                $name = $e.Property.Name
                if ($name -notin 'Text', 'Value', 'IsChecked', 'SelectedIndex', 'ItemsSource', 'ItemCount', 'IsVisible', 'IsEnabled') { return }
                $found = Get-HMADFormLink -Control $control
                if ($found.Field) { Update-HMADFormFromControl -Field $found.Field -Property $name }
            })
    }
}

# The property of a control that has the value of its field.
function Get-HMADFormProperty {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Kind)

    switch ($Kind) { 'Number' { 'Value' } { $_ -in 'Check', 'Radio' } { 'IsChecked' } 'Choice' { 'SelectedIndex' } default { 'Text' } }
}

function Update-HMADFormFromControl {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field, [Parameter(Mandatory)] [string]$Property)

    $link = $Field.Link
    if ($Property -in 'IsVisible', 'IsEnabled') {
        Update-HMADFormLook -Field $Field
        # The window hides the control itself: its tab can have nothing left to show.
        if ($Property -eq 'IsVisible' -and $Field.Form.OnVisible -and -not $Field.Form.Closed) { & $Field.Form.OnVisible $Field.Form }
        return
    }
    if ($link.View -and $link.View.IsVisible) { $link.ViewText.Text = Get-HMADFormShownText -Field $Field }
    if ($link.Busy) { return }
    $form = $Field.Form
    if ($Property -eq (Get-HMADFormProperty -Kind $Field.Kind) -and -not $Field.Writing) {
        $byUser = -not $form.Applying -and -not $form.Starting
        # Its menu (Cut, Paste) has the keyboard while it is open.
        $menu = $Field.Control.ContextFlyout
        if ($byUser -and (-not $Field.Spec.Filled -or $Field.Control.IsKeyboardFocusWithin -or ($menu -and $menu.IsOpen))) {
            # Typed or chosen: it stays, until it is emptied.
            $Field.Typed = -not (Test-HMADFormEmpty -Field $Field)
            if ($Field.Rules['default'] -and $Field.Rules['default'].Missing) { Set-HMADFormMissing -Field $Field; Update-HMADFormMessage -Field $Field }
        } elseif ($Field.Spec.Filled) {
            # Filled by the window from another field, not typed.
            $Field.Filled = Get-HMADFormValue -Field $Field
            $Field.Typed = $false
            # Nobody could correct it there: it has the value of Forms.json.
            $given = if (-not $Field.Visible -or $Field.ReadOnly) { Get-HMADFormGiven -Field $Field }
            if ($given) { $null = Set-HMADFormValue -Field $Field -Value $given.Value -Label "$($given.Label)" }
        }
    }
    if ($Field.List) { Update-HMADFormList -Field $Field }
    if ($Property -notin 'ItemsSource', 'ItemCount') { Update-HMADFormDependent -Form $Field.Form -Name $Field.Name }
}

# ---- The form ------------------------------------------------------------------------------------

# The label and the control of an attribute added to a form, below each other in $Panel: a text, several (one
# a line) as its schema says, an object chosen for a distinguished name.
function Add-HMADFormControl {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] $Panel, [Parameter(Mandatory)] [hashtable]$Change, [Parameter(Mandatory)] [hashtable]$Schema)

    $label = [Avalonia.Controls.TextBlock]::new()
    $label.Text = Get-PSGPOText '{0}:' $Schema.Name
    $label.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
    $Panel.Children.Add($label)
    $kind = Get-HMADFormAttributeKind -Schema $Schema -HasList:([bool]$Change.List)
    $edit = $null
    if ($kind -eq 'Reference') {
        $control = [Avalonia.Controls.Grid]::new()
        $control.ColumnDefinitions = [Avalonia.Controls.ColumnDefinitions]::new('*,Auto,Auto')
        $name = [Avalonia.Controls.TextBlock]::new()
        $name.VerticalAlignment = [Avalonia.Layout.VerticalAlignment]::Center
        $name.TextTrimming = [Avalonia.Media.TextTrimming]::CharacterEllipsis
        $control.Children.Add($name)
        $edit = @{ Pending = ''; Name = $name; Form = $Form; Label = $label }
        foreach ($action in 'Change', 'Clear') {
            $button = [Avalonia.Controls.Button]::new()
            $button.Content = Get-PSGPOText $(if ($action -eq 'Change') { 'Change...' } else { 'Clear' })
            $button.Margin = [Avalonia.Thickness]::new(8, 0, 0, 0)
            $button.Tag = $edit
            if ($action -eq 'Change') { $button.Add_Click({ param($clicked) Show-HMADFormReference -Edit $clicked.Tag }) }
            else { $button.Add_Click({ param($clicked) Set-HMADFormReference -Edit $clicked.Tag -Value '' -Text '' }) }
            [Avalonia.Controls.Grid]::SetColumn($button, $(if ($action -eq 'Change') { 1 } else { 2 }))
            $control.Children.Add($button)
        }
    } else {
        $control = [Avalonia.Controls.TextBox]::new()
        if ($kind -eq 'Values') {
            $control.AcceptsReturn = $true
            $control.MinHeight = 56
            $control.MaxHeight = 120
            $control.Watermark = Get-PSGPOText 'One value a line'
        }
    }
    $Panel.Children.Add($control)
    @{ Control = $control; Label = $label; Kind = $kind; Edit = $edit }
}

# Change... of an attribute added that names an object: the window Select, one object.
function Show-HMADFormReference {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Edit)

    $name = (Get-HMADFormCaptionText -Label $Edit.Label) -replace ' \*$', ''
    $select = New-OADUCSelectObjectWindow -Directory $Edit.Form.Directory -Type 'User', 'Group', 'Contact', 'Computer' -Title (Get-PSGPOText 'Select an object') -Message $name -Context $Edit -OnAccept {
        param($Chosen, $Context)
        $first = @($Chosen)[0]
        if (-not $first) { return }
        Set-HMADFormReference -Edit $Context -Value $first.DistinguishedName -Text $first.Name
    }
    $Edit.Form.SelectWindow = $select
    $select.Show($Edit.Form.Window)
}

# The form as HMAD makes it, before it is applied again.
function Reset-HMADForm {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A window.')]
    param([AllowNull()] [hashtable]$Form)

    if (-not $Form -or $Form.Closed) { return }
    $Form.Closed = $true
    Stop-HMADFormRule -Form $Form
    foreach ($tab in Get-HMADFormFieldTab -Form $Form) { Set-HMADFormTabVisible -Tab $tab -Visible $true -Form }
    foreach ($field in $Form.Fields.Values) {
        $link = $field.Link
        foreach ($target in @($field.Control) + @($field.Buttons) + @(if ($field.Edit) { $field.Edit.Name })) { if ($target) { (Get-HMADFormLink -Control $target).Field = $null } }
        foreach ($part in $link.Box, $link.View, $link.Message, $link.Title) { if ($part) { $part.IsVisible = $false } }
        $link.Items = $null
        if ($link.Inner) { $link.Inner.IsVisible = $true; $link.Holder.IsVisible = $field.Control.IsVisible }
        if ($field.Kind -in 'Check', 'Radio', 'Other') { foreach ($part in @(if ($field.Buttons.Count) { $field.Buttons } else { $field.Control })) { Set-HMADFormPartLocked -Control $part -Locked $false -Disable:($field.Kind -eq 'Other') } }
        foreach ($button in $field.Attached) { $held = Get-HMADFormLink -Control $button; if ($held.Inner) { $held.Inner.IsEnabled = $true } }
        foreach ($button in $field.Buttons) { $button.IsVisible = $true }
        foreach ($other in $field.Others) { $hidden = Get-HMADFormLink -Control $other; if ($hidden.Holder) { $hidden.Holder.IsVisible = $true } }
        if ($field.Label) {
            $caption = Get-HMADFormLink -Control $field.Label
            if ($caption.CaptionField) {
                $caption.CaptionField = $null
                Set-HMADFormCaptionText -Label $field.Label -Text "$($caption.Caption)"
            }
            # What the window writes from now on is its text: read again the next time.
            $caption.Caption = $null
        }
    }
    Undo-HMADFormMove -Form $Form
}

# Applies Forms.json to a form of a window. $Ui: its controls by name ($State.Ui); $Controls: those of a
# window made from a model instead (by field: Control, Label, Kind, Edit). $Panel: where the
# attributes added go. $ErrorBlock: the text where the window says its errors. Gives the state of the
# form, $null when it is as HMAD makes it. A panel that stays is put back as it was before its
# controls are filled again (Reset-HMADForm). $Keep: the fields the window has filled from what the user
# chose to open it (the lease, the Starter GPO, the type of the record): no default takes their place.
function Initialize-HMADForm {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [string]$Name,
        [AllowNull()] $Directory,
        [hashtable]$Ui = @{},
        [AllowNull()] [hashtable]$Controls,
        # Action: something is done, which makes no object and has none to read.
        [ValidateSet('New', 'Edit', 'Action')] [string]$Action = 'New',
        [AllowNull()] $Window,
        [string]$Container,
        [string]$DistinguishedName,
        [AllowNull()] $Panel,
        [AllowNull()] $ErrorBlock,
        [AllowEmptyCollection()] [string[]]$Keep = @()
    )

    $state = Get-HMADFormState -Directory $Directory
    $say = {
        param([string]$Text)
        if (-not $ErrorBlock) { return }
        # What the window says already stays (a server that is only read).
        $said = if ($ErrorBlock.IsVisible) { "$($ErrorBlock.Text)".Trim() } else { '' }
        $ErrorBlock.Text = "$said $Text".Trim()
        if (-not $ErrorBlock.IsVisible) { $ErrorBlock.IsVisible = $true }
    }
    if ($state.Problem) {
        if (-not $state.Said) { & $say (Get-PSGPOText 'The forms of the domain are not used: {0}' $state.Problem) }
        $state.Said = $state.Unread -and -not $state.Exists
        return
    }
    if ($state.Problems.Contains($Name)) { & $say (Get-PSGPOText 'The form of the domain is not used: {0}' $state.Problems[$Name]); return }
    if (-not $state.Forms.Contains($Name)) { return }
    $spec = (Get-HMADFormCatalog)[$Name]
    # What is written as HMAD has it changes nothing.
    $layout = Select-HMADFormChange -Form $spec -Layout $state.Forms[$Name]
    if (-not $layout) { return }
    $changes = $layout.Fields

    $form = @{
        Name = $spec.Name; Action = $Action; Directory = $Directory; Window = $Window; Container = $Container; DistinguishedName = $DistinguishedName; SelectWindow = $null
        Fields = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase); Closed = $false; Starting = $true
        # The rules that wait for the end of the typing; how many times each field changed since the user did.
        Timer = $null; Waiting = [System.Collections.Generic.List[hashtable]]::new(); Wave = @{}; Applying = $false; OnVisible = $null; OnFill = $null; OnRestore = $null
        # What goes to another tab (HMADFormMove.ps1): the strip, the panel of each tab that receives a field, what goes with each
        # field, what is put back when the form opens again.
        Spec = $spec; Strip = $null; Hosts = @{}; Parts = @{}; Elements = @{}; Undo = [System.Collections.Generic.List[hashtable]]::new(); Panel = $Panel; ErrorBlock = $ErrorBlock
    }
    $problems = [System.Collections.Generic.List[string]]::new()
    # The commands of the domain: not run for a domain this computer and this account are not of.
    $allowed = Test-HMADFormCommandAllowed -Directory $Directory
    if (-not $allowed -and @($changes.Values | Where-Object { $_.Rules.Count -or ($_.List -and $_.List.Command) }).Count) {
        $problems.Add($(if ($script:HMADFormCommandMode -eq 'Never') { Get-PSGPOText 'The commands of this form are not run: HMAD was started without them.' }
                elseif ($script:HMADFormCommandMode -eq 'Always' -and $script:HMADFormCommandStart.DomainName -and $script:HMADFormCommandStart.DomainName -ne "$($Directory.DomainName)") { Get-PSGPOText 'The commands of this form are not run: HMAD was started on {0}, which Always is for, not on {1}. Start-HMAD -DomainName {1} -FormCommand Always runs them.' $script:HMADFormCommandStart.DomainName $Directory.DomainName }
                elseif (-not (Test-HMADFormServerName -Directory $Directory)) { Get-PSGPOText 'The commands of this form are not run: the name of the server {0} is not in the domain {1}. Start-HMAD -DomainName {1} -FormCommand Always runs them.' $Directory.Server $Directory.DomainName }
                else { Get-PSGPOText 'The commands of this form are not run: {0} is not the domain of this computer nor of this account. Start-HMAD -DomainName {0} -FormCommand Always runs them.' $Directory.DomainName }))
    }
    $make = {
        param([hashtable]$Spec, [AllowNull()] $Change, [hashtable]$Given)
        $field = @{
            Form = $form; Name = $Spec.Name; Spec = $Spec; Kind = $(if ($Given.Kind) { $Given.Kind } else { $Spec.Kind }); Control = $Given.Control; Label = $Given.Label; Edit = $Given.Edit
            Buttons = @($Given.Buttons | Where-Object { $_ }); Others = [System.Collections.Generic.List[object]]::new(); Link = Get-HMADFormLink -Control $Given.Control
            Change = $Change; Caption = ''; Visible = $true; Required = $false; Default = $null; List = $null; Items = $null; Loaded = $false; IsAdded = $false; Schema = $null
            ReadOnly = $false; Recalculate = $null; Rules = [ordered]@{}; Start = $null; Computed = $null; Filled = $null; Typed = $false; Writing = $false; Settled = $false; Own = ''; Place = $null; Attached = @(foreach ($button in $Spec.With) { if ($Ui[$button]) { $Ui[$button] } })
            With = @($Given.With | Where-Object { $_ }); IsFixed = [bool]$Given.IsFixed; FixedValue = $Given.Value
            # It has its value: the one of the object, or of what the window was opened from.
            Kept = $Action -eq 'Edit' -or $Spec.Name -in $Keep
        }
        if ($Change) {
            $field.Caption = Select-HMADFormLabel -Label $Change.Label
            $field.Visible = $Change.Visible
            # A field the account cannot change is only named, or hidden.
            $field.Required = $Change.Required -and -not $field.IsFixed
            $field.ReadOnly = $Change.ReadOnly -and -not $field.IsFixed
            $field.Recalculate = $Change.Recalculate
            if ($Change.List -and -not $field.IsFixed -and $field.Kind -ne 'Values' -and ($allowed -or -not $Change.List.Command)) { $field.List = $Change.List }
            if (-not $field.Kept) { $field.Default = $Change.Default }
            if ($allowed) {
                foreach ($type in 'visible', 'readOnly', 'default') {
                    if (-not $Change.Rules.Contains($type) -or ($field.IsFixed -and $type -ne 'visible') -or ($type -eq 'default' -and $field.Kept)) { continue }
                    $field.Rules[$type] = New-HMADFormRule -Field $field -Type $type -Source $Change.Rules[$type]
                }
                if ($field.List -and $field.List.Command) { $field.Rules['list'] = New-HMADFormRule -Field $field -Type list -Source $field.List }
            } elseif ($Action -ne 'Edit') {
                # Nothing says it, or nothing fills it: it is typed. An object that exists has its values.
                if ($Change.Rules.Contains('readOnly') -or $Change.Rules.Contains('default')) { $field.ReadOnly = $false }
                if ($Change.Rules.Contains('default')) { $field.Visible = $true }
            }
        }
        if ($field.Kind -in 'Choice', 'Radio' -and -not $field.IsFixed) { $field.Own = "$(Get-HMADFormValue -Field $field)" }
        elseif ($field.Kind -eq 'Number' -and -not $field.IsFixed) { $field.Own = ConvertTo-HMADFormNumber -Text "$(Get-HMADFormValue -Field $field)" }
        $field
    }

    # The fields of the window: every one, as a command of a list can ask its value.
    foreach ($known in $spec.Fields) {
        $given = @{ Control = $null; Label = $null; Kind = ''; Edit = $null; Buttons = @() }
        if ($Controls) {
            if (-not $Controls.ContainsKey($known.Name)) { continue }
            foreach ($key in $Controls[$known.Name].Keys) { $given[$key] = $Controls[$known.Name][$key] }
        } else {
            $given.Control = $Ui[$known.Control]
            if (-not $given.Control) { continue }
            $given.Buttons = @(foreach ($button in $known.Buttons) { $Ui[$button] })
        }
        # A check box is its own label; the others: the one the catalog names, else the text before.
        if (-not $given.Label) {
            $given.Label = if ($known.LabelName) { $Ui[$known.LabelName] } elseif ($known.Kind -eq 'Check' -and $given.Control.Content) { $given.Control } elseif (-not $known.NoLabel) { Find-HMADFormLabel -Control $(if ($given.Buttons.Count) { $given.Buttons[0] } else { $given.Control }) }
        }
        $form.Fields[$known.Name] = & $make $known $changes[$known.Name] $given
    }

    # The fields that go to another tab, and the attributes added, as the schema of the forest says them: in the order of
    # Forms.json. A window made from a model has put them where they go already.
    $added = @($changes.Values | Where-Object { $_.IsAdded -and ($Panel -or $Controls) })
    $moved = @($changes.Values | Where-Object { $_.Tab -and -not $_.IsAdded -and -not $Controls -and $form.Fields.Contains($_.Name) })
    if ($moved.Count) {
        foreach ($field in $form.Fields.Values) { $form.Parts[$field.Name] = @(Get-HMADFormFieldPart -Field $field -Ui $Ui) }
        foreach ($change in $moved) { $form.Elements[$change.Name] = @(Get-HMADFormElement -Field $form.Fields[$change.Name]) }
    }
    $schema = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($added.Count) {
        try { foreach ($each in @(Get-HMADActiveDirectorySchema -Directory $Directory -Name ([string[]]@($added.Name)))) { $schema[$each.Name] = $each } }
        catch { $problems.Add((Get-PSGPOText 'The schema cannot be read: {0}' $_.Exception.GetBaseException().Message)) }
    }
    if ($added.Count -or $moved.Count) {
        foreach ($change in $changes.Values) {
            if ($change -in $moved) {
                try { Move-HMADFormField -Field $form.Fields[$change.Name] -Name $change.Tab } catch { $problems.Add((Get-PSGPOText 'The field {0} is not changed: {1}' $change.Name $_.Exception.GetBaseException().Message)) }
                continue
            }
            if ($change -notin $added) { continue }
            $known = $schema[$change.Name]
            if (-not $known) { if (-not $problems.Count) { $problems.Add((Get-PSGPOText 'The forest has no attribute {0}: its field is left out.' $change.Name)) }; continue }
            if ($known.SystemOnly -or (Test-OADUCBinaryAttributeSyntax -Schema $known)) { $problems.Add((Get-PSGPOText 'The attribute {0} cannot be typed: its field is left out.' $known.Name)); continue }
            $cell = $null
            if ($Controls) {
                # A window made from a model has made the control already.
                if (-not $Controls.ContainsKey($known.Name)) { continue }
                $given = @{ Control = $null; Label = $null; Kind = ''; Edit = $null; Buttons = @() }
                foreach ($key in $Controls[$known.Name].Keys) { $given[$key] = $Controls[$known.Name][$key] }
            } else {
                $place = Get-HMADFormHost -Form $form -Name $(if ($change.Tab) { $change.Tab } else { 'General' })
                $place.Last = $null
                if (-not [object]::ReferenceEquals($place.Panel, $Panel)) {
                    $cell = [Avalonia.Controls.StackPanel]::new()
                    $cell.Spacing = 4
                    $place.Panel.Children.Add($cell)
                }
                $given = Add-HMADFormControl -Form $form -Panel $(if ($cell) { $cell } else { $Panel }) -Change $change -Schema $known
            }
            $field = & $make (New-HMADFormField $known.Name '' $given.Kind '' -Attribute) $change $given
            if ($cell) { Set-HMADFormPlace -Field $field -Place $cell }
            $field.IsAdded = $true
            $field.Schema = $known
            # A yes or no: the two values of the schema, when Forms.json gives no list.
            if ($known.Syntax -eq '2.5.5.8' -and -not $field.List -and $field.Kind -eq 'Text' -and -not $field.IsFixed) {
                $field.List = @{ Items = [hashtable[]]@(@{ Value = 'TRUE'; Label = Get-PSGPOText 'Yes' }, @{ Value = 'FALSE'; Label = Get-PSGPOText 'No' }); Command = '' }
            }
            $form.Fields[$known.Name] = $field
        }
        if ($Panel) {
            $Panel.IsVisible = [bool]$Panel.Children.Count
            if ($Panel.Parent -is [Avalonia.Controls.ScrollViewer]) { $Panel.Parent.IsVisible = $Panel.IsVisible }
        }
        if ($moved.Count) {
            Hide-HMADFormRest -Form $form
            Add-HMADFormRestWatch -Form $form
        }
    }
    Set-HMADFormTabOrder -Form $form -Layout $layout

    # The structure first: what is hidden, the labels, the lists; then the values; then the commands.
    foreach ($field in $form.Fields.Values) {
        try { Initialize-HMADFormField -Field $field -Ui $Ui } catch { $problems.Add((Get-PSGPOText 'The field {0} is not changed: {1}' $field.Name $_.Exception.GetBaseException().Message)) }
    }
    foreach ($field in $form.Fields.Values) {
        # A list gives the default once it has its values, unless it is hidden: no list is read then.
        if ($null -eq $field.Default -or ($field.List -and $field.Visible -and $field.Kind -ne 'Radio')) { continue }
        if (-not (Set-HMADFormValue -Field $field -Value $field.Default)) { $problems.Add((Get-PSGPOText '{0} does not have the value {1}.' (Get-HMADFormFieldName -Field $field) $field.Default)) }
        $field.Default = $null
    }
    Update-HMADFormStart -Form $form
    foreach ($field in $form.Fields.Values) { Register-HMADFormControl -Field $field }
    foreach ($field in $form.Fields.Values) {
        if ($field.List -and -not $field.List.Command -and $field.Visible -and $field.Link.Box) { Set-HMADFormItem -Field $field -Item (Get-HMADFormFixedItem -List $field.List) }
        Update-HMADFormLook -Field $field
    }
    $form.OnVisible = { param($Form) Update-HMADFormEmptyTab -Form $Form }
    Update-HMADFormEmptyTab -Form $form
    # The properties open on the page that is asked for.
    if ($form.Strip -and -not $Controls) { Select-HMADFormFirstTab -Tabs $form.Strip }
    $form.Starting = $false
    # What is shown first, then what has a value the lists may ask.
    foreach ($type in 'visible', 'readOnly', 'default', 'list') {
        foreach ($field in @($form.Fields.Values)) { if ($field.Rules[$type]) { Start-HMADFormRule -Rule $field.Rules[$type] } }
    }
    if ($problems.Count) {
        foreach ($problem in $problems) { Write-OADUCLogEntry -Level Warning -Source 'Forms' -Message "$($form.Name): $problem" }
        & $say ($problems -join ' ')
    }
    if ($Window) { $Window.add_Closed({ param($closed) Close-HMADFormWindow -Window $closed }); (Get-HMADFormLink -Control $Window).Form = $form }
    $form
}

# The values of a list written in Forms.json, in the language of the interface.
function Get-HMADFormFixedItem {
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param([Parameter(Mandatory)] [hashtable]$List)

    foreach ($item in $List.Items) { @{ Value = $item.Value; Label = $(if ($item.Label -is [hashtable]) { Select-HMADFormLabel -Label $item.Label } else { $item.Label }) } }
}

# A field as Forms.json wants it: hidden, named, required, read only, its list.
function Initialize-HMADFormField {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Field, [hashtable]$Ui = @{})

    if (-not $Field.Change -and -not $Field.List) { return }
    if (-not $Field.Visible -or $Field.Rules['visible']) {
        # What is hidden with it: its label, its other buttons, the controls that go with it and their labels
        # (Confirm password).
        if ($Field.Label -and -not [object]::ReferenceEquals($Field.Label, $Field.Control)) { $Field.Others.Add($Field.Label) }
        foreach ($button in $Field.Buttons) { if (-not [object]::ReferenceEquals($button, $Field.Control)) { $Field.Others.Add($button) } }
        foreach ($other in $Field.With) { if (-not [object]::ReferenceEquals($other, $Field.Control)) { $Field.Others.Add($other) } }
        foreach ($other in $Field.Attached) {
            if ($other -is [Avalonia.Controls.TextBox]) { $text = Find-HMADFormLabel -Control $other; if ($text) { $Field.Others.Add($text) } }
            $Field.Others.Add($other)
        }
        $null = Add-HMADFormHolder -Control $Field.Control
        foreach ($other in $Field.Others) { (Add-HMADFormHolder -Control $other).Holder.IsVisible = $Field.Visible }
        if (-not $Field.Visible) { $Field.Link.Holder.IsVisible = $false; return }
    }
    if ($Field.Rules.Count -or $Field.ReadOnly) { $null = Add-HMADFormHolder -Control $Field.Control }
    # A label where the window has none.
    if (-not $Field.Label -and ($Field.Caption -or $Field.Required)) {
        $link = Add-HMADFormHolder -Control $Field.Control
        if (-not $link.Title) {
            $link.Title = [Avalonia.Controls.TextBlock]::new()
            $link.Title.TextWrapping = [Avalonia.Media.TextWrapping]::Wrap
            $link.Holder.Children.Insert(0, $link.Title)
        }
        $link.Title.Text = if ($Field.Spec.Label) { Get-PSGPOText '{0}:' (Get-HMADFormSpecLabel -Label $Field.Spec.Label -Form (Get-HMADFormCatalog)[$Field.Form.Name]) } else { '' }
        $link.Title.IsVisible = $true
        $Field.Label = $link.Title
    }
    if ($Field.Caption -or $Field.Required) { Register-HMADFormCaption -Field $Field }
    if (-not $Field.List) { return }
    if ($Field.Kind -eq 'Radio') {
        # The buttons themselves: those of the list, with its labels.
        $items = @(Get-HMADFormFixedItem -List $Field.List)
        for ($i = 0; $i -lt $Field.Buttons.Count; $i++) {
            $value = $Field.Spec.Values[$i]
            $item = @($items | Where-Object { $_.Value -eq $value })[0]
            # What the object has stays, shown with the others.
            $Field.Buttons[$i].IsVisible = [bool]$item -or ($Field.Kept -and $Field.Buttons[$i].IsChecked)
            if ($item -and $item.Label -cne $item.Value) { $Field.Buttons[$i].Content = $item.Label }
        }
        if ($Field.Form.Action -eq 'New' -and -not $Field.Kept -and (Get-HMADFormValue -Field $Field) -notin @($items.Value)) { $null = Set-HMADFormValue -Field $Field -Value $items[0].Value }
        return
    }
    Add-HMADFormBox -Field $Field
}

# A window closed: its rules are not calculated any more.
function Close-HMADFormWindow {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Window)

    $form = (Get-HMADFormLink -Control $Window).Form
    if (-not $form) { return }
    $form.Closed = $true
    Stop-HMADFormRule -Form $form
}

# Why OK is refused: a rule being calculated, a value nobody can type that is not known, a required field
# without a value, a value an attribute does not take; '' when the form can be used. The field it is
# about is shown, on its tab, with the focus.
function Get-HMADFormProblem {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [hashtable]$Form)

    if (-not $Form -or $Form.Closed) { return '' }
    foreach ($field in $Form.Fields.Values) {
        if (@($field.Rules.Values | Where-Object { $_.Reading }).Count) { return Get-PSGPOText '{0} is being calculated: wait for it.' (Get-HMADFormFieldName -Field $field) }
    }
    foreach ($field in $Form.Fields.Values) {
        $name = Get-HMADFormFieldName -Field $field
        $shown = Test-HMADFormShown -Field $field
        $locked = Test-HMADFormLocked -Field $field
        $value = $field.Rules['default']
        if ($value -and $value.Problem -and ($locked -or -not $field.Visible)) {
            # Calculated again: OK can be clicked again once it is.
            $problem = $value.Problem
            Start-HMADFormRule -Rule $value
            Show-HMADFormField -Field $field
            return Get-PSGPOText 'The value of {0} cannot be calculated: {1}' $name $problem
        }
        $list = $field.Rules['list']
        if ($value -and $null -ne $field.Default -and $locked -and $list -and $list.Problem) {
            # The value waits for a list that is not known.
            $problem = $list.Problem
            Start-HMADFormRule -Rule $list
            Show-HMADFormField -Field $field
            return Get-PSGPOText 'The value of {0} cannot be calculated: {1}' $name $problem
        }
        # A choice, or a number, of the window always has a value: its list left none to choose, and the one of the window
        # is not in it.
        $always = if ($field.Kind -eq 'Choice') { $field.Control.Items.Count -and -not $field.Start.Empty } else { $field.Kind -eq 'Number' -and $field.Own }
        if ($shown -and $always -and $field.List -and $field.Loaded -and $field.Link.Box -and $field.Link.Box.SelectedIndex -lt 0) {
            Show-HMADFormField -Field $field
            if ($list -and $list.Problem) { return Get-PSGPOText '{0} is required, and its list cannot be read: {1}' $name $list.Problem }
            return Get-PSGPOText '{0} is required.' $name
        }
        if (-not $shown -or -not $field.Required -or -not (Test-HMADFormEmpty -Field $field)) { continue }
        # An object that has no value there already can still be changed elsewhere; one that has a value keeps it.
        if ($Form.Action -eq 'Edit' -and ($locked -or ($field.Start -and $field.Start.Empty))) { continue }
        Show-HMADFormField -Field $field
        if ($list -and $list.Problem) { return Get-PSGPOText '{0} is required, and its list cannot be read: {1}' $name $list.Problem }
        return Get-PSGPOText '{0} is required.' $name
    }
    foreach ($field in $Form.Fields.Values) {
        if (-not $field.IsAdded -or $field.IsFixed) { continue }
        $values = Get-HMADFormAttributeValue -Field $field
        $problem = Test-OADUCAttributeValue -Schema $field.Schema -Value $values
        if ($problem) { Show-HMADFormField -Field $field; return Get-PSGPOText '{0}: {1}' (Get-HMADFormFieldName -Field $field) $problem }
    }
    ''
}

# The values of an attribute added, as texts.
function Get-HMADFormAttributeValue {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [hashtable]$Field)

    # Not by a pipeline: the values of an attribute come as one array.
    $value = Get-HMADFormValue -Field $Field
    , [string[]]@(foreach ($each in $value) { "$each".Trim() }).Where({ $_ })
}

# The attributes added to the form of a new object that have a value, by name.
function Get-HMADFormAttribute {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([AllowNull()] [hashtable]$Form)

    $values = [ordered]@{}
    if ($Form) {
        foreach ($field in $Form.Fields.Values) {
            if (-not $field.IsAdded) { continue }
            $value = Get-HMADFormAttributeValue -Field $field
            if ($value.Count) { $values[$field.Name] = $value }
        }
    }
    $values
}
