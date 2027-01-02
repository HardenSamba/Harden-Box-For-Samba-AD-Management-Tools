<#
    Forms.json applied to the properties of an object (New-OADUCPropertiesWindow), a window made from
    its pages: the attributes the domain adds are fields of a page before the window is made, the fields it
    moves are on their page, the pages in their order, and the controls of the window are given to
    Initialize-HMADForm by field.
#>

# The form of the properties of an object, from its class; '' for a class without one.
function Get-HMADFormPropertyName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCPropertySheet]$Sheet)

    $names = @{ user = 'UserProperties'; inetOrgPerson = 'UserProperties'; group = 'GroupProperties'; computer = 'ComputerProperties'; contact = 'ContactProperties'; organizationalUnit = 'OrganizationalUnitProperties' }
    if ($names.ContainsKey($Sheet.ObjectClass)) { $names[$Sheet.ObjectClass] } else { '' }
}

# The pages of $Sheet as the domain wants them: the fields Forms.json puts on another one (a new one when the object has no
# such page), the attributes it adds, with the values the object has, in the order of Forms.json, then the pages in their
# order. A page whose every field has left is not shown.
function Add-HMADFormPropertyField {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCPropertySheet]$Sheet, [AllowNull()] [OADUCDirectory]$Directory)

    $name = Get-HMADFormPropertyName -Sheet $Sheet
    if (-not $Directory -or -not $name) { return }
    $state = Get-HMADFormState -Directory $Directory
    if (-not $state.Forms.Contains($name)) { return }
    $spec = (Get-HMADFormCatalog)[$name]
    $layout = Select-HMADFormChange -Form $spec -Layout $state.Forms[$name]
    if (-not $layout) { return }
    $added = @($layout.Fields.Values | Where-Object { $_.IsAdded })
    $schema = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    # What is wrong is said by Initialize-HMADForm, in the window.
    if ($added.Count) { try { foreach ($each in @(Get-HMADActiveDirectorySchema -Directory $Directory -Name ([string[]]@($added.Name)))) { $schema[$each.Name] = $each } } catch { Write-Verbose $_.Exception.Message } }
    $left = [System.Collections.Generic.List[OADUCPropertyPage]]::new()
    foreach ($change in $layout.Fields.Values) {
        $fields = [System.Collections.Generic.List[OADUCPropertyField]]::new()
        $from = $null
        if ($change.IsAdded) {
            $known = $schema[$change.Name]
            if (-not $known -or $known.SystemOnly -or (Test-OADUCBinaryAttributeSyntax -Schema $known)) { continue }
            $values = [string[]]@(if ($Sheet.Attributes.ContainsKey($known.Name)) { $Sheet.Attributes[$known.Name] | ForEach-Object { "$_" } })
            $kind = Get-HMADFormAttributeKind -Schema $known -HasList:([bool]$change.List) -Count $values.Count
            $fields.Add([OADUCPropertyField]@{
                    Label = $known.Name; Attribute = $known.Name; Kind = $kind; Raw = $(if ($values.Count) { $values[0] } else { '' })
                    Value = $(if ($kind -eq 'Values') { $values -join [Environment]::NewLine } elseif (-not $values.Count) { '' } elseif ($kind -eq 'Reference') { [OADUCDirectory]::GetRdnValue($values[0]) } else { $values[0] })
                })
        } elseif ($change.Tab) {
            $from = @($Sheet.Pages | Where-Object { $_.Name -ne 'Attributes' -and @(Select-HMADFormPropertyField -Page $_ -Name $change.Name).Count })[0]
            # Not for this object: an option it has only when it is locked out.
            if (-not $from) { continue }
            foreach ($field in (Select-HMADFormPropertyField -Page $from -Name $change.Name)) { $fields.Add($field) }
        } else { continue }
        $wanted = if ($change.Tab) { $change.Tab } else { 'General' }
        $page = @($Sheet.Pages | Where-Object { $_.Name -eq $wanted })[0]
        if (-not $page) {
            $page = [OADUCPropertyPage]::new($wanted)
            $pages = [System.Collections.Generic.List[OADUCPropertyPage]]::new($Sheet.Pages)
            $pages.Insert((Get-HMADFormTabPlace -Form $spec -Name ([string[]]@($pages.Name))), $page)
            $Sheet.Pages = $pages.ToArray()
        }
        foreach ($field in $fields) { if ($from) { $null = $from.Fields.Remove($field) }; $page.Fields.Add($field) }
        if ($from) { $left.Add($from) }
    }
    # Once every field is where it goes: a page that one has left can receive another, and keeps its place.
    $Sheet.Pages = [OADUCPropertyPage[]]@($Sheet.Pages | Where-Object { -not $left.Contains($_) -or $_.Fields.Count -or $_.Items.Count -or $_.IsList })
    $order = Get-HMADFormTabOrder -Form $spec -Layout $layout -Name ([string[]]@($Sheet.Pages.Name))
    $Sheet.Pages = [OADUCPropertyPage[]]@(foreach ($each in $order) { $Sheet.Pages | Where-Object { $_.Name -eq $each } })
}

# The field $Name of the catalog on a page of the properties, with what only says more of the object it names (the folder
# of a manager).
function Select-HMADFormPropertyField {
    [CmdletBinding()]
    [OutputType([OADUCPropertyField])]
    param([Parameter(Mandatory)] [OADUCPropertyPage]$Page, [Parameter(Mandatory)] [string]$Name)

    for ($i = 0; $i -lt $Page.Fields.Count; $i++) {
        $known = ConvertTo-HMADFormPropertyField -Field $Page.Fields[$i] -Page $Page.Name
        if (-not $known -or $known.Name -ne $Name) { continue }
        $Page.Fields[$i]
        if ($known.Kind -eq 'Reference') { for ($i++; $i -lt $Page.Fields.Count -and -not $Page.Fields[$i].Attribute -and -not $Page.Fields[$i].IsFlag; $i++) { $Page.Fields[$i] } }
        return
    }
}

# What a field of an attribute added is: Text, Values (several, one a line) or Reference (the DN of an
# object). One value is chosen in a list for an attribute that can have several, unless the object has
# several: choosing one would remove the others.
function Get-HMADFormAttributeKind {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Schema, [switch]$HasList, [int]$Count)

    # The schema gives several values to description, the directory keeps one for a user, a group or a computer.
    $single = $Schema.IsSingleValued -or ($Schema.Name -eq 'description' -and $Count -le 1) -or ($HasList -and $Count -le 1)
    if (-not $single) { return 'Values' }
    if ($Schema.Syntax -eq '2.5.5.1') { 'Reference' } else { 'Text' }
}

# The controls of a field of the window for Initialize-HMADForm: $Edit, what the window keeps of a field
# that can be changed ($State.Edits); none for one that is only shown.
function Get-HMADFormPropertyControl {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCPropertyField]$Field, [Parameter(Mandatory)] $Control, [AllowNull()] $Label, [AllowNull()] [hashtable]$Edit)

    $kind = switch ($Field.Kind) { 'Expires' { 'Date' } { $_ -in 'Reference', 'Values' } { $_ } default { if ($Field.IsFlag) { 'Check' } else { 'Text' } } }
    $given = @{ Control = $Control; Label = $(if ($Label) { $Label } else { $Control }); Kind = $kind; Edit = $null; With = @(); IsFixed = $false; Value = $null }
    if (-not $Edit) {
        # Shown only: a command can still ask its value.
        $given.IsFixed = $true
        $given.Value = if ($Field.IsFlag) { $Field.Checked } elseif ($kind -eq 'Reference') { $Field.Raw } elseif ($kind -eq 'Values') { , [string[]]@($Field.Value -split '\r?\n' | Where-Object { $_ }) } else { $Field.Value }
        return $given
    }
    if ($Edit.Holder) { $given.With = @($Edit.Holder) }
    if ($kind -eq 'Reference') { $given.Edit = $Edit }
    $given
}

# The tabs without a field left are hidden too; shown again when one of their fields is.
function Update-HMADFormPropertyPage {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] $Tabs)

    foreach ($tab in $Tabs.Items) {
        $page = $tab.Tag
        if ($page -isnot [OADUCPropertyPage] -or -not $page.Fields.Count -or $page.IsList -or $page.Items.Count -or $page.Name -in 'Object', 'Attributes', 'LAPS', 'Security', 'Delegation') { continue }
        $shown = @(foreach ($field in $page.Fields) {
                $known = ConvertTo-HMADFormPropertyField -Field $field -Page $page.Name
                if (-not $known -or -not $Form.Fields.Contains($known.Name) -or $Form.Fields[$known.Name].Visible) { $field }
            })
        $tab.IsVisible = [bool]$shown.Count
    }
    if ($Tabs.SelectedItem -and -not $Tabs.SelectedItem.IsVisible) { $Tabs.SelectedItem = @($Tabs.Items | Where-Object { $_.IsVisible })[0] }
}
