<#
    What the commands on Forms.json share (Get-HMADForm, Test-HMADForm, Export-HMADForm,
    Import-HMADForm).
#>

# The full path of a file given to a command; an error when there is none.
function Get-HMADFormFile {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Path)

    $file = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($file -isnot [System.IO.FileInfo]) { throw "There is no file '$Path'." }
    $file.FullName
}

# A field as Get-HMADForm gives it: $Field of the catalog, $Change of Forms.json (alone: an attribute
# added), $Tab, the one it is on ('' in a window without tabs).
function ConvertTo-HMADFormFieldObject {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowNull()] [hashtable]$Field, [AllowNull()] [hashtable]$Change, [AllowEmptyString()] [string]$Tab)

    $object = [ordered]@{
        PSTypeName = 'HMAD.FormField'; Name = $(if ($Field) { $Field.Name } else { $Change.Name }); Label = $(if ($Field) { $Field.Label } else { $Change.Name }); Kind = $(if ($Field) { $Field.Kind } else { $Change.Kind })
        IsAttribute = $(if ($Field) { $Field.IsAttribute } else { $true }); IsAdded = -not $Field; Tab = $Tab; Values = [string[]]@(if ($Field) { $Field.Values })
    }
    if ($Change) {
        $say = { param([string]$Type, $Value) if ($Change.Rules.Contains($Type)) { $Change.Rules[$Type].Command } else { $Value } }
        $object.Change = [pscustomobject][ordered]@{
            Label = $(if ($Change.Label) { Select-HMADFormLabel -Label $Change.Label }); Visible = & $say 'visible' $Change.Visible; ReadOnly = & $say 'readOnly' $Change.ReadOnly; Required = $Change.Required
            Default = & $say 'default' $Change.Default; List = $(if ($Change.List) { if ($Change.List.Command) { $Change.List.Command } else { [string[]]@($Change.List.Items.Value) } }); Recalculate = $Change.Recalculate; Tab = $Change.Tab
        }
    }
    [pscustomobject]$object
}

# The tabs of a form as Get-HMADForm gives them, in the order of the window: $Form of the catalog, $Layout of Forms.json
# ($null without one). None for a window of one question, unless a field goes to a tab.
function ConvertTo-HMADFormTabObject {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [hashtable]$Form, [AllowNull()] [hashtable]$Layout)

    if (-not $Layout) { $Layout = @{ Fields = @{}; Tabs = @{} } }
    if (-not $Form.Tabs.Count -and -not @($Layout.Fields.Values | Where-Object { $_.Tab }).Count) { return }
    foreach ($name in (Get-HMADFormTabOrder -Form $Form -Layout $Layout)) {
        $known = @($Form.Tabs | Where-Object { $_.Name -eq $name })[0]
        $said = $Layout.Tabs[$name]
        [pscustomobject][ordered]@{
            PSTypeName = 'HMAD.FormTab'; Name = $name; Label = $(if ($said -and $said.Label) { Select-HMADFormLabel -Label $said.Label } elseif ($known) { $known.Label } else { $name })
            HasFields = -not ($known -and $known.IsReserved); IsAdded = -not $known -and ($Form.Tabs.Count -or $name -ne 'General')
        }
    }
}

# The attributes an object of $Class can have, from the schema of a domain: those of the class, of the classes
# above it and of their auxiliary ones. Nothing when it is not known (a directory in memory).
function Get-HMADFormClassAttribute {
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.HashSet[string]])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string[]]$Class)

    if ($Directory -isnot [OADUCLdapDirectory]) { return }
    $found = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $may = [string[]]@('mayContain', 'systemMayContain', 'mustContain', 'systemMustContain')
    $above = [string[]]@('subClassOf', 'auxiliaryClass', 'systemAuxiliaryClass')
    try {
        $schema = $Directory.GetNamingContexts().Schema
        $queue = [System.Collections.Generic.Queue[string]]::new([string[]]$Class)
        while ($queue.Count) {
            $name = $queue.Dequeue()
            if (-not $seen.Add($name)) { continue }
            $entry = @($Directory.SearchEntries($schema, 'OneLevel', ('(&(objectClass=classSchema)(lDAPDisplayName={0}))' -f (ConvertTo-OADUCLdapFilterValue -Value $name)), [string[]]($may + $above), [string[]]@()))[0]
            # A class that cannot be read: nothing is refused for it.
            if (-not $entry) { return }
            foreach ($attribute in $may) { foreach ($value in @($entry.GetValues($attribute))) { if ($value) { $null = $found.Add("$value") } } }
            foreach ($attribute in $above) { foreach ($value in @($entry.GetValues($attribute))) { if ($value) { $queue.Enqueue("$value") } } }
        }
    } catch { Write-Verbose "The class $Class is not read: $($_.Exception.GetBaseException().Message)"; return }
    , $found
}

# Why an attribute added to a form would not be written: the forest, or the class of the object, does not have
# it, it cannot be typed, or a value the file gives it is not one of its values. Empty when it can.
function Get-HMADFormAttributeProblem {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Change, [AllowNull()] [hashtable]$Schema, [AllowNull()] [System.Collections.Generic.HashSet[string]]$Allowed, [string]$Title)

    $name = $Change.Name
    if (-not $Schema) { return "the forest has no attribute '$name'." }
    if ($Schema.SystemOnly -or (Test-OADUCBinaryAttributeSyntax -Schema $Schema)) { return "the attribute '$name' cannot be typed." }
    if ($Allowed -and $Allowed.Count -and -not $Allowed.Contains($name)) { return "an object of this form ($Title) cannot have the attribute '$name'." }
    $values = @(if ($null -ne $Change.Default) { "$($Change.Default)" }; if ($Change.List) { $Change.List.Items | ForEach-Object { "$($_.Value)" } })
    foreach ($value in $values) {
        $problem = Test-OADUCAttributeValue -Schema $Schema -Value @($value)
        if ($problem) { return $problem }
    }
    ''
}

# One object by form of a Forms.json: Name, IsValid, Problem.
function Test-HMADFormByte {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [byte[]]$Bytes, [AllowNull()] [OADUCDirectory]$Directory)

    $say = { param([string]$Name, [string]$Problem) [pscustomobject]@{ PSTypeName = 'HMAD.FormTest'; Name = $Name; IsValid = -not $Problem; Problem = $Problem } }
    $read = try { ConvertFrom-HMADFormJson -Json (ConvertFrom-HMADFormByte -Bytes $Bytes) } catch { @{ Problem = $_.Exception.Message } }
    if ($read.Problem) { & $say '' $read.Problem; return }
    $schema = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    $added = [string[]]@($read.Forms.Values | ForEach-Object { $_.Fields.Values } | Where-Object { $_.IsAdded } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($Directory -and $added.Count) { foreach ($each in @(Get-HMADActiveDirectorySchema -Directory $Directory -Name $added)) { $schema[$each.Name] = $each } }
    foreach ($form in $read.Forms.Values) {
        $problem = ''
        $changes = @(if ($Directory) { $form.Fields.Values | Where-Object { $_.IsAdded } })
        if ($changes.Count) {
            $spec = (Get-HMADFormCatalog)[$form.Name]
            # The properties of a user are those of an inetOrgPerson too.
            $allowed = if ($spec.Class) { Get-HMADFormClassAttribute -Directory $Directory -Class @($spec.Class; if ($spec.Class -eq 'user' -and $spec.Mode -eq 'Edit') { 'inetOrgPerson' }) }
            foreach ($change in $changes) {
                $problem = Get-HMADFormAttributeProblem -Change $change -Schema $schema[$change.Name] -Allowed $allowed -Title $spec.Title
                if ($problem) { break }
            }
        }
        & $say $form.Name $problem
    }
    foreach ($name in $read.Problems.Keys) { & $say $name $read.Problems[$name] }
}

# A Forms.json that has the forms as HMAD makes them, a tab or a field a line. It changes nothing (Select-HMADFormChange):
# what the window writes or asks itself, whatever the file says, is not in it.
function ConvertTo-HMADFormJson {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [object[]]$Form)

    $catalog = Get-HMADFormCatalog
    # The text of each language the interface has.
    $french = Invoke-HMADFormLanguage -Language 'fr-FR' -Command {
        $texts = @{}
        foreach ($each in $Form) {
            $of = $catalog[$each.Name]
            foreach ($tab in $of.Tabs) { $texts["$($of.Name)|tab|$($tab.Name)"] = Get-HMADFormTabText -Name $tab.Name }
            foreach ($field in $of.Fields) { if ($field.Label) { $texts["$($of.Name)|$($field.Name)"] = Get-HMADFormSpecLabel -Label $field.Label -Form $of } }
        }
        $texts
    }
    $text = { param([string]$Value) ConvertTo-Json -InputObject $Value -Compress }
    $label = { param([string]$English, [string]$Key) if ($french[$Key] -cne $English) { "{ `"en`": $(& $text $English), `"fr`": $(& $text $french[$Key]) }" } else { & $text $English } }
    $forms = @(foreach ($each in $Form) {
            $of = $catalog[$each.Name]
            $tabs = @(foreach ($tab in $of.Tabs) { "        { `"tab`": $(& $text $tab.Name), `"label`": $(& $label $tab.Label "$($of.Name)|tab|$($tab.Name)") }" })
            $fields = @(foreach ($field in $of.Fields) {
                    $keys = [System.Collections.Generic.List[string]]::new()
                    $keys.Add("`"$(if ($field.IsAttribute) { 'attribute' } else { 'field' })`": $(& $text $field.Name)")
                    if ($field.Page) { $keys.Add("`"tab`": $(& $text $field.Page)") }
                    # The window writes some labels itself, by the type of a record: one of Forms.json would stay. Others it
                    # does not have: one of Forms.json is added.
                    if ($field.Label -and -not $field.LabelVaries -and -not $field.NoLabel) { $keys.Add("`"label`": $(& $label $field.Label "$($of.Name)|$($field.Name)")") }
                    $keys.Add('"visible": true')
                    if ($field.Kind -ne 'Password') { $keys.Add('"readOnly": false') }
                    # Not for a field the window requires itself: false would say that it does not.
                    if ($field.Kind -notin 'Check', 'Radio', 'Other' -and -not $field.Needed) { $keys.Add('"required": false') }
                    "        { $($keys -join ', ') }"
                })
            $parts = @(
                if ($tabs.Count) { '      "tabs": [' + "`n" + ($tabs -join ",`n") + "`n      ]" }
                '      "fields": [' + "`n" + ($fields -join ",`n") + "`n      ]"
            )
            "    $(& $text $of.Name): {`n" + ($parts -join ",`n") + "`n    }"
        })
    "{`n  `"`$schema`": $(& $text $script:HMADFormSchemaUri),`n  `"version`": 1,`n  `"forms`": {`n$($forms -join ",`n")`n  }`n}`n"
}
