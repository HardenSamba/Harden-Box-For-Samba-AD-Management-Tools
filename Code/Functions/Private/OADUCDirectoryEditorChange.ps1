<#
    The changes the Directory Editor makes, as ADSI Edit makes them, and their guards: the schema
    is never written; an entry the system protects (systemFlags, isCriticalSystemObject) and the
    head of a naming context are neither deleted nor moved; a new entry is of a class its parent
    may hold, with the attributes its class must have. Over LDAP every change is a change of
    entries (Directory.ChangeEntries); in memory, the containers and objects of the domain are
    changed as the console of the users and computers changes them.
#>

# The flags of systemFlags ([MS-ADTS] 2.2.10) the guards read.
$script:OADUCSystemFlag = @{
    DisallowDelete = 0x80000000L; ConfigAllowRename = 0x40000000L; ConfigAllowMove = 0x20000000L; ConfigAllowLimitedMove = 0x10000000L
    DomainDisallowRename = 0x08000000L; DomainDisallowMove = 0x04000000L
}

# The attributes a new entry gets from the directory itself, never asked.
$script:OADUCSystemSetAttribute = @(
    'objectClass', 'objectCategory', 'instanceType', 'nTSecurityDescriptor', 'objectSid', 'sAMAccountType', 'whenCreated', 'whenChanged', 'uSNCreated',
    'uSNChanged', 'objectGUID', 'name', 'distinguishedName'
)

# The classes a new entry may be of in a directory in memory: no schema to ask.
$script:OADUCMemoryChildClass = @('container', 'organizationalUnit', 'group', 'user', 'contact', 'computer', 'site', 'subnet', 'siteLink', 'server')

# Whether a DN is in the schema: never written.
function Test-OADUCSchemaEntry {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [AllowEmptyString()] [string]$DistinguishedName)

    if (-not $DistinguishedName) { return $false }
    $schema = $Directory.GetNamingContexts().Schema
    [bool]($schema -and ([string]::Equals($DistinguishedName, $schema, [System.StringComparison]::OrdinalIgnoreCase) -or $DistinguishedName.EndsWith(",$schema", [System.StringComparison]::OrdinalIgnoreCase)))
}

# The naming context a DN is in: the longest one it ends with; '' when none.
function Get-OADUCNamingContextOf {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$DistinguishedName)

    foreach ($head in @($Directory.GetNamingContexts().All | Sort-Object Length -Descending)) {
        if ([string]::Equals($DistinguishedName, $head, [System.StringComparison]::OrdinalIgnoreCase) -or $DistinguishedName.EndsWith(",$head", [System.StringComparison]::OrdinalIgnoreCase)) { return $head }
    }
    ''
}

# What can be done to an entry: Delete, Rename, Move, and why not (Reason). The schema, the heads
# of the naming contexts, the entries the system protects.
function Get-OADUCDirectoryEntryGuard {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$DistinguishedName)

    $guard = @{ Delete = $true; Rename = $true; Move = $true; Reason = '' }
    if (Test-OADUCSchemaEntry -Directory $Directory -DistinguishedName $DistinguishedName) {
        $guard.Delete = $guard.Rename = $guard.Move = $false
        $guard.Reason = 'The schema is read only here.'
        return $guard
    }
    $contexts = $Directory.GetNamingContexts()
    if (@($contexts.All | Where-Object { [string]::Equals($_, $DistinguishedName, [System.StringComparison]::OrdinalIgnoreCase) }).Count) {
        $guard.Delete = $guard.Rename = $guard.Move = $false
        $guard.Reason = 'The head of a naming context is neither deleted, renamed nor moved.'
        return $guard
    }
    $entry = @($Directory.SearchEntries($DistinguishedName, 'Base', '(objectClass=*)', [string[]]@('systemFlags', 'isCriticalSystemObject'), [string[]]@()))[0]
    $flags = [long]0
    if ($entry -and "$($entry.GetValue('systemFlags'))" -match '^-?\d+$') { $flags = [long]"$($entry.GetValue('systemFlags'))" -band 0xFFFFFFFFL }
    if ($entry -and "$($entry.GetValue('isCriticalSystemObject'))" -eq 'TRUE') {
        $guard.Delete = $guard.Rename = $guard.Move = $false
        $guard.Reason = 'The system needs this entry (isCriticalSystemObject): it is neither deleted, renamed nor moved.'
        return $guard
    }
    $system = ($flags -band $script:OADUCSystemFlag.DisallowDelete) -ne 0
    if ($system) { $guard.Delete = $false }
    if ($DistinguishedName.EndsWith(",$($contexts.Configuration)", [System.StringComparison]::OrdinalIgnoreCase)) {
        # In the configuration, an entry of the system is renamed or moved only when its flags say so.
        if ($system -and -not ($flags -band $script:OADUCSystemFlag.ConfigAllowRename)) { $guard.Rename = $false }
        if ($system -and -not ($flags -band ($script:OADUCSystemFlag.ConfigAllowMove -bor $script:OADUCSystemFlag.ConfigAllowLimitedMove))) { $guard.Move = $false }
    } else {
        if ($flags -band $script:OADUCSystemFlag.DomainDisallowRename) { $guard.Rename = $false }
        if ($flags -band $script:OADUCSystemFlag.DomainDisallowMove) { $guard.Move = $false }
    }
    if (-not ($guard.Delete -and $guard.Rename -and $guard.Move)) { $guard.Reason = 'The system protects this entry (systemFlags).' }
    $guard
}

# The number of the entries below an entry: those a tree delete deletes with it.
function Get-OADUCDirectoryEntryChildCount {
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$DistinguishedName)

    [Math]::Max(0, @($Directory.SearchEntries($DistinguishedName, 'Subtree', '(objectClass=*)', [string[]]@('objectClass'), [string[]]@())).Count - 1)
}

# The classes a new entry below $Parent may be of: those the domain controller says the account
# may create there (allowedChildClassesEffective); in memory, the classes of the consoles.
function Get-OADUCDirectoryEntryChildClass {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$Parent)

    if (Test-OADUCSchemaEntry -Directory $Directory -DistinguishedName $Parent) { return }
    if ($Directory -isnot [OADUCLdapDirectory]) { return [string[]]@($script:OADUCMemoryChildClass | Sort-Object) }
    $entry = @($Directory.SearchEntries($Parent, 'Base', '(objectClass=*)', [string[]]@('allowedChildClassesEffective'), [string[]]@()))[0]
    if ($entry) { [string[]]@($entry.GetValues('allowedChildClassesEffective') | ForEach-Object { "$_" } | Sort-Object) }
}

# What a new entry of a class must have: the attribute of its RDN (cn, ou...) and the attributes
# its class and those it derives from must contain, the directory setting the others. Read from the
# schema of the domain controller; in memory, cn (ou for an organizational unit).
function Get-OADUCDirectoryEntryMandatory {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$ObjectClass)

    if ($Directory -isnot [OADUCLdapDirectory]) {
        return @{ RdnAttribute = $(if ($ObjectClass -eq 'organizationalUnit') { 'ou' } else { 'cn' }); Attributes = [string[]]@() }
    }
    $schema = $Directory.GetNamingContexts().Schema
    $must = [System.Collections.Generic.List[string]]::new()
    $rdn = ''
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $queue = [System.Collections.Generic.Queue[string]]::new()
    $queue.Enqueue($ObjectClass)
    while ($queue.Count) {
        $name = $queue.Dequeue()
        if (-not $seen.Add($name) -or $name -eq 'top') { continue }
        $filter = '(&(objectClass=classSchema)(lDAPDisplayName={0}))' -f (ConvertTo-OADUCLdapFilterValue -Value $name)
        $class = @($Directory.SearchEntries($schema, 'OneLevel', $filter, [string[]]@('mustContain', 'systemMustContain', 'subClassOf', 'auxiliaryClass', 'systemAuxiliaryClass', 'rDNAttID'), [string[]]@()))[0]
        if (-not $class) {
            if ($name -eq $ObjectClass) { throw "The class $ObjectClass is not in the schema." }
            continue
        }
        if (-not $rdn -and $class.GetValue('rDNAttID')) { $rdn = "$($class.GetValue('rDNAttID'))" }
        foreach ($attribute in @($class.GetValues('mustContain')) + @($class.GetValues('systemMustContain'))) { if ($attribute -and -not $must.Contains("$attribute")) { $must.Add("$attribute") } }
        foreach ($next in @($class.GetValues('subClassOf')) + @($class.GetValues('auxiliaryClass')) + @($class.GetValues('systemAuxiliaryClass'))) { if ($next) { $queue.Enqueue("$next") } }
    }
    if (-not $rdn) { $rdn = 'cn' }
    @{ RdnAttribute = $rdn; Attributes = [string[]]@($must | Where-Object { $_ -notin $script:OADUCSystemSetAttribute -and $_ -ne $rdn } | Sort-Object) }
}

# Whether the change of an entry of a directory in memory is one of its domain: its containers and
# objects, changed as the console of the users and computers changes them.
function Test-OADUCMemoryDomainEntry {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$DistinguishedName)

    $Directory -isnot [OADUCLdapDirectory] -and -not ($null -ne $Directory.MemoryEntries -and $Directory.MemoryEntries.ContainsKey($DistinguishedName))
}

# A new entry below $Parent: its class, the value of its RDN, the attributes it must have; written
# by the directory (the add-ons, the audit log: NewDirectoryObject). Its DN.
function New-OADUCDirectoryEditorEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the console asks first.')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$Parent,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$ObjectClass,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$Name,
        [hashtable]$Attributes = @{}
    )

    if (Test-OADUCSchemaEntry -Directory $Directory -DistinguishedName $Parent) { throw 'The schema is read only here.' }
    if (-not $ObjectClass) { throw 'The class of the new entry is required.' }
    $Name = $Name.Trim()
    if (-not $Name) { throw 'The name of the new entry is required.' }
    if ($Name.Length -gt 64) { throw "The name '$Name' has more than 64 characters." }
    if (Test-OADUCMemoryDomainEntry -Directory $Directory -DistinguishedName $Parent) { throw 'In memory, the objects of the domain are made from the console of the users and computers.' }
    $mandatory = Get-OADUCDirectoryEntryMandatory -Directory $Directory -ObjectClass $ObjectClass
    $values = [ordered]@{ objectClass = $ObjectClass }
    foreach ($attribute in $mandatory.Attributes) {
        $value = "$($Attributes[$attribute])".Trim()
        if (-not $value) { throw "The class $ObjectClass must have $attribute." }
        $values[$attribute] = $value
    }
    foreach ($attribute in $Attributes.Keys) { if (-not $values.Contains($attribute) -and "$($Attributes[$attribute])".Trim()) { $values[$attribute] = "$($Attributes[$attribute])".Trim() } }
    # CN=, OU=... as the directory writes the names it knows (the schema says cn, ou).
    $prefix = if ($mandatory.RdnAttribute -in 'cn', 'ou', 'dc', 'o', 'l', 'c') { $mandatory.RdnAttribute.ToUpperInvariant() } else { $mandatory.RdnAttribute }
    $dn = '{0}={1},{2}' -f $prefix, [OADUCDirectory]::EscapeRdnValue($Name), $Parent
    $Directory.ChangeEntries('NewDirectoryObject', $dn, $ObjectClass, $Name, [hashtable[]]@(New-OADUCEntryChange -Kind Add -DistinguishedName $dn -Attributes $values), ([ordered]@{ Class = $ObjectClass; Parent = $Parent }))
    $dn
}

# An entry renamed: the attribute of its RDN kept, its value changed. Its new DN.
function Rename-OADUCDirectoryEditorEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the console asks first.')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$NewName
    )

    $guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $DistinguishedName
    if (-not $guard.Rename) { throw $guard.Reason }
    $NewName = $NewName.Trim()
    if (-not $NewName) { throw 'The new name is required.' }
    if ($NewName.Length -gt 64) { throw "The name '$NewName' has more than 64 characters." }
    if (Test-OADUCMemoryDomainEntry -Directory $Directory -DistinguishedName $DistinguishedName) {
        return $Directory.RenameObject($Directory.FindObject($DistinguishedName), $NewName).DistinguishedName
    }
    $prefix = (Get-OADUCRelativeDistinguishedName -DistinguishedName $DistinguishedName).Split('=')[0]
    $new = '{0}={1},{2}' -f $prefix, [OADUCDirectory]::EscapeRdnValue($NewName), [OADUCDirectory]::GetParentDistinguishedName($DistinguishedName)
    if ([string]::Equals($new, $DistinguishedName, [System.StringComparison]::Ordinal)) { return $DistinguishedName }
    $name = [OADUCDirectory]::GetRdnValue($DistinguishedName)
    $Directory.ChangeEntries('RenameObject', $DistinguishedName, '', $name, [hashtable[]]@(New-OADUCEntryChange -Kind Move -DistinguishedName $DistinguishedName -NewDistinguishedName $new), ([ordered]@{ From = $DistinguishedName; To = $new }))
    $new
}

# An entry moved below another one of its naming context, not below itself. Its new DN.
function Move-OADUCDirectoryEditorEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the console asks first.')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$Target
    )

    $guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $DistinguishedName
    if (-not $guard.Move) { throw $guard.Reason }
    $Target = $Target.Trim()
    if (-not $Target) { throw 'The distinguished name of the container is required.' }
    if (Test-OADUCSchemaEntry -Directory $Directory -DistinguishedName $Target) { throw 'The schema is read only here.' }
    if ([string]::Equals($Target, $DistinguishedName, [System.StringComparison]::OrdinalIgnoreCase) -or $Target.EndsWith(",$DistinguishedName", [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "$([OADUCDirectory]::GetRdnValue($DistinguishedName)) cannot be moved to itself, nor below itself."
    }
    if ((Get-OADUCNamingContextOf -Directory $Directory -DistinguishedName $Target) -ne (Get-OADUCNamingContextOf -Directory $Directory -DistinguishedName $DistinguishedName)) {
        throw 'An entry is moved within its naming context only.'
    }
    if (Test-OADUCMemoryDomainEntry -Directory $Directory -DistinguishedName $DistinguishedName) {
        return $Directory.MoveObject($Directory.FindObject($DistinguishedName), $Target).DistinguishedName
    }
    if (-not @($Directory.SearchEntries($Target, 'Base', '(objectClass=*)', [string[]]@('objectClass'), [string[]]@())).Count) { throw "$Target is not in the directory." }
    $new = '{0},{1}' -f (Get-OADUCRelativeDistinguishedName -DistinguishedName $DistinguishedName), $Target
    if ([string]::Equals($new, $DistinguishedName, [System.StringComparison]::OrdinalIgnoreCase)) { return $DistinguishedName }
    $name = [OADUCDirectory]::GetRdnValue($DistinguishedName)
    $Directory.ChangeEntries('MoveObject', $DistinguishedName, '', $name, [hashtable[]]@(New-OADUCEntryChange -Kind Move -DistinguishedName $DistinguishedName -NewDistinguishedName $new), ([ordered]@{ From = $DistinguishedName; To = $new }))
    $new
}

# An entry deleted, with the entries below it when there are (a tree delete).
function Remove-OADUCDirectoryEditorEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the console asks first.')]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$DistinguishedName
    )

    $guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $DistinguishedName
    if (-not $guard.Delete) { throw $guard.Reason }
    $below = Get-OADUCDirectoryEntryChildCount -Directory $Directory -DistinguishedName $DistinguishedName
    if (Test-OADUCMemoryDomainEntry -Directory $Directory -DistinguishedName $DistinguishedName) {
        $Directory.RemoveObject($Directory.FindObject($DistinguishedName), $below -gt 0)
        return
    }
    $name = [OADUCDirectory]::GetRdnValue($DistinguishedName)
    $Directory.ChangeEntries('RemoveObject', $DistinguishedName, '', $name, [hashtable[]]@(New-OADUCEntryChange -Kind Delete -DistinguishedName $DistinguishedName -Recursive ($below -gt 0)), ([ordered]@{ Recursive = $below -gt 0; Below = $below }))
}
