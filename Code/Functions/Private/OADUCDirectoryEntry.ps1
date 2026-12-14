<#
    The directory read as LDAP entries (OADUCDirectoryEntry), whatever their class and partition:
    over LDAP, a search of the domain controller; in memory, the entries the directory keeps (its
    configuration partition: the sites, made from the JSON description), searched as a domain
    controller would (OADUCLdapFilter). And the naming contexts of the forest, as the rootDSE says
    them.
#>

# The time the entries made in memory say they were created.
$script:OADUCMemoryEntryTime = '20261001080000.0Z'

# An entry from its DN and its attributes (each a value or several: texts, numbers, byte arrays);
# its name and class from them.
function New-OADUCDirectoryEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'An object in memory, made.')]
    [OutputType([OADUCDirectoryEntry])]
    param(
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [System.Collections.IDictionary]$Attributes = @{}
    )

    $entry = [OADUCDirectoryEntry]::new()
    $entry.DistinguishedName = $DistinguishedName
    foreach ($name in $Attributes.Keys) {
        $values = [System.Collections.Generic.List[object]]::new()
        $value = $Attributes[$name]
        # A byte array is one value, not a list of numbers.
        if ($value -is [byte[]]) { $values.Add($value) }
        else { foreach ($each in @($value)) { if ($null -ne $each -and "$each" -ne '') { $values.Add($(if ($each -is [byte[]]) { $each } else { "$each" })) } } }
        if ($values.Count) { $entry.Attributes["$name"] = $values.ToArray() }
    }
    $entry.UpdateIdentity()
    $entry
}

# A search entry of Invoke-OADUCLdapSearch as an entry of the directory.
function ConvertTo-OADUCDirectoryEntry {
    [CmdletBinding()]
    [OutputType([OADUCDirectoryEntry])]
    param([Parameter(Mandatory)] $Entry)

    $converted = [OADUCDirectoryEntry]::new()
    $converted.DistinguishedName = $Entry.DistinguishedName
    foreach ($name in @($Entry.Attributes.Keys)) { $converted.Attributes["$name"] = [object[]]@($Entry.Attributes[$name]) }
    $converted.UpdateIdentity()
    $converted
}

# The entries of a directory in memory below $SearchBase, as a domain controller searches them:
# Base (the entry itself), OneLevel (its children), Subtree (it and all below it); those $Filter
# matches; with the attributes asked (* or none: all of them). Copies: changing them changes nothing.
function Search-OADUCMemoryEntry {
    [CmdletBinding()]
    [OutputType([OADUCDirectoryEntry])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$SearchBase,
        [ValidateSet('Base', 'OneLevel', 'Subtree')] [string]$Scope = 'Subtree',
        [string]$Filter = '(objectClass=*)',
        [AllowEmptyCollection()] [string[]]$Attribute = @()
    )

    if ($null -eq $Directory.MemoryEntries) { return }
    $parsed = [OADUCLdapFilter]::Parse($(if ($Filter) { $Filter } else { '(objectClass=*)' }))
    $all = -not @($Attribute | Where-Object { $_ -and $_ -ne '*' }).Count
    $wanted = [System.Collections.Generic.HashSet[string]]::new([string[]]@($Attribute | Where-Object { $_ }), [System.StringComparer]::OrdinalIgnoreCase)
    if (-not $Directory.MemoryEntries.ContainsKey($SearchBase)) { throw "$SearchBase is not in the directory." }
    $suffix = ",$SearchBase"
    foreach ($dn in @($Directory.MemoryEntries.Keys)) {
        $inScope = switch ($Scope) {
            'Base' { [string]::Equals($dn, $SearchBase, [System.StringComparison]::OrdinalIgnoreCase) }
            'OneLevel' { [string]::Equals([OADUCDirectory]::GetParentDistinguishedName($dn), $SearchBase, [System.StringComparison]::OrdinalIgnoreCase) }
            default { [string]::Equals($dn, $SearchBase, [System.StringComparison]::OrdinalIgnoreCase) -or $dn.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase) }
        }
        if (-not $inScope) { continue }
        $stored = $Directory.MemoryEntries[$dn]
        if (-not $parsed.Test($stored.Attributes)) { continue }
        $copy = [OADUCDirectoryEntry]::new()
        $copy.DistinguishedName = $stored.DistinguishedName
        foreach ($name in $stored.Attributes.Keys) {
            if ($all -or $wanted.Contains($name)) { $copy.Attributes[$name] = [object[]]@($stored.Attributes[$name]) }
        }
        # As a domain controller gives it: its class only when objectClass was asked for.
        $copy.UpdateIdentity()
        $copy
    }
}

# The entries of a search of the domain controller of a directory; those in $BinaryAttribute read
# as bytes. Nothing when the search base is not there and -AllowMissing.
function Search-OADUCLdapEntry {
    [CmdletBinding()]
    [OutputType([OADUCDirectoryEntry])]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$SearchBase,
        [ValidateSet('Base', 'OneLevel', 'Subtree')] [string]$Scope = 'Subtree',
        [string]$Filter = '(objectClass=*)',
        [AllowEmptyCollection()] [string[]]$Attribute = @(),
        [AllowEmptyCollection()] [string[]]$BinaryAttribute = @(),
        [switch]$AllowMissing
    )

    $names = @($Attribute | Where-Object { $_ })
    if (-not $names.Count) { $names = @('*') }
    $connection = New-OADUCDirectoryConnection -Directory $Directory
    try {
        foreach ($entry in @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $SearchBase -Scope $Scope -Filter $(if ($Filter) { $Filter } else { '(objectClass=*)' }) `
                    -Attribute $names -BinaryAttribute @($BinaryAttribute | Where-Object { $_ }) -AllowMissing:$AllowMissing)) {
            if ($entry) { ConvertTo-OADUCDirectoryEntry -Entry $entry }
        }
    } catch {
        Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "The search of $SearchBase ($Scope, $Filter) failed on $($Directory.Server)." -ErrorRecord $_
        throw
    } finally {
        $connection.Dispose()
    }
}

# An entry added to a directory in memory, as it is described (the JSON description); its
# whenCreated and objectGUID made when it has none (its GUID from its DN: the same at each import).
function Add-OADUCMemoryEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A directory in memory, made.')]
    [OutputType([OADUCDirectoryEntry])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [Parameter(Mandatory)] [System.Collections.IDictionary]$Attributes
    )

    if ($null -eq $Directory.MemoryEntries) { $Directory.MemoryEntries = [System.Collections.Generic.Dictionary[string, OADUCDirectoryEntry]]::new([System.StringComparer]::OrdinalIgnoreCase) }
    if ($Directory.MemoryEntries.ContainsKey($DistinguishedName)) { throw "$DistinguishedName is in the directory already." }
    $entry = New-OADUCDirectoryEntry -DistinguishedName $DistinguishedName -Attributes $Attributes
    if (-not $entry.Attributes.ContainsKey('name')) { $entry.Attributes['name'] = [object[]]@([OADUCDirectory]::GetRdnValue($DistinguishedName)) }
    if (-not $entry.Attributes.ContainsKey('distinguishedName')) { $entry.Attributes['distinguishedName'] = [object[]]@($DistinguishedName) }
    if (-not $entry.Attributes.ContainsKey('whenCreated')) { $entry.Attributes['whenCreated'] = [object[]]@($script:OADUCMemoryEntryTime) }
    if (-not $entry.Attributes.ContainsKey('objectGUID')) {
        $entry.Attributes['objectGUID'] = [object[]]@([guid]::new([System.Security.Cryptography.MD5]::HashData([System.Text.Encoding]::UTF8.GetBytes($DistinguishedName.ToLowerInvariant()))).ToString())
    }
    $entry.UpdateIdentity()
    $Directory.MemoryEntries[$DistinguishedName] = $entry
    $entry
}

# The naming contexts of a directory in memory: its domain is the root of its forest.
function Get-OADUCMemoryNamingContext {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory)

    $domain = $Directory.Domain.DistinguishedName
    $configuration = "CN=Configuration,$domain"
    @{
        Default = $domain; Configuration = $configuration; Schema = "CN=Schema,$configuration"; RootDomain = $domain
        All = [string[]]@($domain, $configuration, "CN=Schema,$configuration", "DC=DomainDnsZones,$domain", "DC=ForestDnsZones,$domain")
    }
}

# The naming contexts the domain controller of a directory gives in its rootDSE: Default (its
# domain), Configuration, Schema, RootDomain (the root domain of the forest), All (namingContexts:
# the application partitions too).
function Read-OADUCLdapNamingContext {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory)

    $connection = New-OADUCDirectoryConnection -Directory $Directory
    try {
        $root = Invoke-OADUCLdapSearch -Connection $connection -SearchBase '' -Scope Base -Attribute 'defaultNamingContext', 'configurationNamingContext', 'schemaNamingContext', 'rootDomainNamingContext', 'namingContexts'
    } finally {
        $connection.Dispose()
    }
    $configuration = "$(Get-OADUCLdapValue -Entry $root -Name 'configurationNamingContext')"
    if (-not $configuration) { throw "$($Directory.Server) does not give the configuration of its forest (configurationNamingContext)." }
    @{
        Default = $(if (Get-OADUCLdapValue -Entry $root -Name 'defaultNamingContext') { "$(Get-OADUCLdapValue -Entry $root -Name 'defaultNamingContext')" } else { $Directory.Domain.DistinguishedName })
        Configuration = $configuration
        Schema = "$(Get-OADUCLdapValue -Entry $root -Name 'schemaNamingContext')"
        RootDomain = $(if (Get-OADUCLdapValue -Entry $root -Name 'rootDomainNamingContext') { "$(Get-OADUCLdapValue -Entry $root -Name 'rootDomainNamingContext')" } else { $Directory.Domain.DistinguishedName })
        All = [string[]]@($root.Attributes['namingContexts'] | Where-Object { $_ })
    }
}
