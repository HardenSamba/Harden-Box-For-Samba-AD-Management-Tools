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
# added).
function ConvertTo-HMADFormFieldObject {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowNull()] [hashtable]$Field, [AllowNull()] [hashtable]$Change)

    $object = [ordered]@{
        PSTypeName = 'HMAD.FormField'; Name = $(if ($Field) { $Field.Name } else { $Change.Name }); Label = $(if ($Field) { $Field.Label } else { $Change.Name }); Kind = $(if ($Field) { $Field.Kind } else { $Change.Kind })
        IsAttribute = $(if ($Field) { $Field.IsAttribute } else { $true }); IsAdded = -not $Field; Values = [string[]]@(if ($Field) { $Field.Values })
    }
    if ($Change) {
        $say = { param([string]$Type, $Value) if ($Change.Rules.Contains($Type)) { $Change.Rules[$Type].Command } else { $Value } }
        $object.Change = [pscustomobject][ordered]@{
            Label = $(if ($Change.Label) { Select-HMADFormLabel -Label $Change.Label }); Visible = & $say 'visible' $Change.Visible; ReadOnly = & $say 'readOnly' $Change.ReadOnly; Required = $Change.Required
            Default = & $say 'default' $Change.Default; List = $(if ($Change.List) { if ($Change.List.Command) { $Change.List.Command } else { [string[]]@($Change.List.Items.Value) } }); Recalculate = $Change.Recalculate; Page = $Change.Page
        }
    }
    [pscustomobject]$object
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
        if ($Directory) {
            foreach ($change in $form.Fields.Values) {
                if (-not $change.IsAdded -or $problem) { continue }
                $known = $schema[$change.Name]
                $problem = if (-not $known) { "the forest has no attribute '$($change.Name)'." } elseif ($known.SystemOnly -or (Test-OADUCBinaryAttributeSyntax -Schema $known)) { "the attribute '$($change.Name)' cannot be typed." } else { '' }
            }
        }
        & $say $form.Name $problem
    }
    foreach ($name in $read.Problems.Keys) { & $say $name $read.Problems[$name] }
}

# A Forms.json that has the forms as HMAD makes them.
function ConvertTo-HMADFormJson {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [object[]]$Form)

    $before = @($script:PSGPOLanguage, $script:PSGPOTexts, $script:OADUCLanguage, $script:OADUCTexts)
    $null = Set-OADUCLanguage -Language 'fr-FR'
    $forms = [ordered]@{}
    try {
        foreach ($each in $Form) {
            $forms[$each.Name] = [ordered]@{
                fields = @(foreach ($field in $each.Fields) {
                        $entry = [ordered]@{}
                        $entry[$(if ($field.IsAttribute) { 'attribute' } else { 'field' })] = $field.Name
                        # The window writes some labels itself, by the type of a record: one of Forms.json would stay.
                        $of = @((Get-HMADFormCatalog)[$each.Name].Fields | Where-Object { $_.Name -eq $field.Name })[0]
                        if ($field.Label -and -not $of.LabelVaries) {
                            $label = [ordered]@{ en = $field.Label }
                            $label.fr = Get-HMADFormSpecLabel -Label $field.Label
                            $entry.label = if ($label.fr -cne $label.en) { $label } else { $label.en }
                        }
                        $entry.visible = $true
                        if ($field.Kind -ne 'Password') { $entry.readOnly = $false }
                        if ($field.Kind -notin 'Check', 'Radio', 'Other') { $entry.required = $false }
                        $entry
                    })
            }
        }
    } finally { $script:PSGPOLanguage, $script:PSGPOTexts, $script:OADUCLanguage, $script:OADUCTexts = $before }
    [ordered]@{ '$schema' = $script:HMADFormSchemaUri; version = 1; forms = $forms } | ConvertTo-Json -Depth 8
}
