function Get-HMADForm {
    <#
    .SYNOPSIS
        Gives the forms of HMAD that Forms.json can change, and their fields.
    .DESCRIPTION
        One object by form: its name in Forms.json, its title, what it does (New: it makes an object;
        Edit: it changes one; Both; Action), the class of its object, and its fields, with their name in
        Forms.json, their label, their kind and the values a choice has.

        -Directory or -Path says what the domain, or a file, changes: IsChanged, Problem (why the form
        of the file is not used) and, by field, Change.

        A form of New or of Edit with a class can have other attributes of this class: Forms.json adds them
        by their LDAP name.
    .PARAMETER Name
        The names of the forms; * and ? make a pattern. Every form by default.
    .PARAMETER Directory
        Directory of the domain (Get-OADUCDirectory), whose Forms.json is read in
        SYSVOL\<domain>\HMAD.
    .PARAMETER Path
        A Forms.json of this computer.
    .EXAMPLE
        Get-HMADForm | Format-Table Name, Title, Action, Class

        The forms.
    .EXAMPLE
        (Get-HMADForm -Name NewUser).Fields

        The fields of the form New Object - User.
    .EXAMPLE
        Get-HMADForm -Directory (Get-OADUCDirectory) | Where-Object IsChanged

        The forms the domain changes.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/get-hmadform.md
    .LINK
        Export-HMADForm
    .LINK
        Test-HMADForm
    #>
    [CmdletBinding(DefaultParameterSetName = 'Catalog')]
    [OutputType('HMAD.Form')]
    param(
        [Parameter(Position = 0)] [SupportsWildcards()] [string[]]$Name = '*',

        [Parameter(Mandatory, ParameterSetName = 'Directory')] [OADUCDirectory]$Directory,

        [Parameter(Mandatory, ParameterSetName = 'Path')] [string]$Path
    )

    $state = switch ($PSCmdlet.ParameterSetName) {
        'Directory' { Read-HMADFormState -Directory $Directory }
        'Path' { Read-HMADFormState -Path (Get-HMADFormFile -Path $Path) }
    }
    if ($state -and $state.Problem) { Write-Error "$($state.Path) is not used: $($state.Problem)" }
    $catalog = Get-HMADFormCatalog
    foreach ($pattern in $Name) {
        if (-not [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($pattern) -and -not $catalog.Contains($pattern)) { Write-Error "HMAD has no form '$pattern'." }
    }
    foreach ($form in $catalog.Values) {
        if (-not @($Name | Where-Object { $form.Name -like $_ }).Count) { continue }
        $changes = if ($state -and $state.Forms.Contains($form.Name)) { $state.Forms[$form.Name].Fields }
        $fields = @(foreach ($field in $form.Fields) { ConvertTo-HMADFormFieldObject -Field $field -Change $(if ($changes) { $changes[$field.Name] }) })
        if ($changes) { $fields += @(foreach ($change in $changes.Values) { if ($change.IsAdded) { ConvertTo-HMADFormFieldObject -Change $change } }) }
        $object = [ordered]@{ PSTypeName = 'HMAD.Form'; Name = $form.Name; Title = $form.Title; Action = $form.Mode; Class = $form.Class; Fields = $fields }
        if ($state) {
            $object.IsChanged = [bool]$changes
            $object.Problem = if ($state.Problem) { $state.Problem } else { "$($state.Problems[$form.Name])" }
        }
        [pscustomobject]$object
    }
}
