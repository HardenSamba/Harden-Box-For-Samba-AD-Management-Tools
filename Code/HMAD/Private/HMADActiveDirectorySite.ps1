<#
    The sites, the subnets, the site links, the bridges and the connections of the replication for
    the commands of the ActiveDirectory module of HMAD: what their properties read beside their own
    entry (the NTDS Site Settings of a site, where the object is), and their changes.

    A change is a plan of OADUC (Get-OADUCSetReplicationSitePlan...): checked against the topology,
    written in order, undone when a part is refused, asked to the add-ons and in the audit log. What
    Microsoft's parameters change and OADUC's do not (the options of a site, an attribute given by
    its LDAP name) is added to that plan. The class tables are in HMADActiveDirectoryObject.ps1.
#>

# The attributes of the NTDS Site Settings of a site the commands read and change
$script:HMADSiteSettingAttribute = @('objectClass', 'options', 'interSiteTopologyGenerator', 'schedule', 'msDS-Preferred-GC-Site')

# A schedule as OADUC has it, from what a script gives: the one another command returned, an
# ActiveDirectorySchedule of .NET (Windows), a number, a hashtable or bytes.
function ConvertTo-HMADReplicationSchedule {
    [CmdletBinding()]
    [OutputType([OADUCReplicationSchedule])]
    param([AllowNull()] [object]$Schedule)

    if ($null -eq $Schedule) { return $null }
    # 7 days, 24 hours, 4 quarters: the array itself, or the object of .NET that has it
    if ($Schedule -is [bool[, , ]]) { $raw = $Schedule }
    else {
        $property = $Schedule.PSObject.Properties['RawSchedule']
        if (-not $property) { return (Resolve-OADUCReplicationSchedule -Schedule $Schedule) }
        $raw = $property.Value
    }
    $converted = [OADUCReplicationSchedule]::new([byte]0)
    if ($null -eq $raw) { return $converted }
    for ($day = 0; $day -lt 7; $day++) {
        for ($hour = 0; $hour -lt 24; $hour++) {
            $value = 0
            for ($quarter = 0; $quarter -lt 4; $quarter++) { if ($raw[$day, $hour, $quarter]) { $value = $value -bor (1 -shl $quarter) } }
            $converted.SetHour($day, $hour, [byte]$value)
        }
    }
    $converted
}

# The schedule a command returns, from the value of its attribute: Microsoft's type on Windows, the
# one of OADUC elsewhere (.NET has none there). $null for one that cannot be read, said in a warning.
function ConvertFrom-HMADReplicationSchedule {
    [CmdletBinding()]
    param([AllowNull()] [object]$Value, [string]$DistinguishedName)

    if ($Value -isnot [byte[]]) { return $null }
    try { $schedule = [OADUCReplicationSchedule]::FromBytes($Value) }
    catch {
        Write-Warning "The schedule of $DistinguishedName is not read: $($_.Exception.GetBaseException().Message)"
        return $null
    }
    if (-not $IsWindows) { return $schedule }
    $raw = [bool[, , ]]::new(7, 24, 4)
    for ($day = 0; $day -lt 7; $day++) {
        for ($hour = 0; $hour -lt 24; $hour++) { for ($quarter = 0; $quarter -lt 4; $quarter++) { $raw[$day, $hour, $quarter] = ($schedule.GetHour($day, $hour) -band (1 -shl $quarter)) -ne 0 } }
    }
    $converted = [System.DirectoryServices.ActiveDirectory.ActiveDirectorySchedule]::new()
    $converted.RawSchedule = $raw
    $converted
}

# A schedule as a text that two equal schedules share, to know whether one was changed.
function ConvertTo-HMADReplicationScheduleText {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object]$Schedule)

    if ($null -eq $Schedule) { return '' }
    [Convert]::ToHexString((ConvertTo-HMADReplicationSchedule -Schedule $Schedule).Hours)
}

# The value of a property that is not in the entry itself: Setting, SettingFlag (the NTDS Site
# Settings of a site, all read once for a command), Schedule, Place (from the DN of the object).
function Get-HMADReplicationValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [HMADActiveDirectoryEntry]$Entry,
        [Parameter(Mandatory)] [hashtable]$Definition,
        [Parameter(Mandatory)] [hashtable]$Plan,
        [Parameter(Mandatory)] [OADUCDirectory]$Directory
    )

    $dn = $Entry.DistinguishedName
    if ($Definition.Kind -eq 'Place') {
        if ($Definition.Name -eq 'ReplicateToDirectoryServer') { return [OADUCDirectory]::GetParentDistinguishedName([OADUCDirectory]::GetParentDistinguishedName($dn)) }
        # A connection names its transport, but within a site; a site link is in the container of its own.
        $transport = if ($Definition.Attribute -ne '-') { $Entry.GetFirst($Definition.Attribute) } else { [OADUCDirectory]::GetParentDistinguishedName($dn) }
        return $(if ($transport) { [OADUCDirectory]::GetRdnValue($transport) })
    }
    $source = $Entry
    if ($Plan.Type -eq 'ReplicationSite') {
        if ($null -eq $Plan.SiteSetting) {
            $Plan.SiteSetting = @{}
            foreach ($setting in @(Search-HMADActiveDirectoryEntry -Directory $Directory -SearchBase (Get-HMADActiveDirectorySearchBase -Directory $Directory -Type ReplicationSite) -Filter '(objectClass=nTDSSiteSettings)' -Attribute $script:HMADSiteSettingAttribute -AllowMissing)) {
                $Plan.SiteSetting[[OADUCDirectory]::GetParentDistinguishedName($setting.DistinguishedName)] = $setting
            }
        }
        $source = $Plan.SiteSetting[$dn]
    }
    switch ($Definition.Kind) {
        'SettingFlag' {
            $options = if ($source) { [long]"0$($source.GetFirst($Definition.Attribute))" } else { 0 }
            return ((($options -band $Definition.Bit) -ne 0) -xor $Definition.Invert)
        }
        'Setting' { return $(if ($source) { $source.GetFirst($Definition.Attribute) }) }
        'Schedule' {
            if (-not $source) { return $null }
            $raw = $source.GetRaw($Definition.Attribute)
            if (-not $raw.Count) { return $null }
            return (ConvertFrom-HMADReplicationSchedule -Value $raw[0] -DistinguishedName $dn)
        }
    }
}

# The naming contexts a connection replicates (mS-DS-ReplicatesNCReason, a count of reasons and a
# DN): all of them, or those the destination has a partial copy of (a global catalog).
function Get-HMADReplicationNamingContext {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)] [HMADActiveDirectoryEntry]$Entry, [Parameter(Mandatory)] [OADUCDirectory]$Directory, [switch]$Partial)

    # B:8:00000001:DC=example,DC=com
    $contexts = [string[]]@($Entry.GetText('mS-DS-ReplicatesNCReason') | ForEach-Object { $_ -replace '^B:\d+:[0-9A-Fa-f]*:' } | Sort-Object -Unique)
    if (-not $Partial -or -not $contexts.Count) { return , $contexts }
    $settings = @(Search-HMADActiveDirectoryEntry -Directory $Directory -SearchBase ([OADUCDirectory]::GetParentDistinguishedName($Entry.DistinguishedName)) -Scope Base -Attribute 'hasPartialReplicaNCs' -AllowMissing)[0]
    $partials = @(if ($settings) { $settings.GetText('hasPartialReplicaNCs') })
    , [string[]]@($contexts | Where-Object { $_ -in $partials })
}

# A comparison of a filter with a property that is not in the entry itself: the objects of the type
# are read, compared here, and the filter names those found.
function ConvertTo-HMADReplicationComparison {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [hashtable]$Node,
        [Parameter(Mandatory)] [hashtable]$Definition,
        [Parameter(Mandatory)] [string]$Type,
        [AllowNull()] [OADUCDirectory]$Directory,
        [string]$Filter
    )

    if (-not $Directory) { throw (New-HMADFilterException -Filter $Filter -Message "The property $($Definition.Name) is searched in a directory" -Position $Node.Position) }
    if ($Node.Operator -notin 'eq', 'ne', 'like', 'notlike') { throw (New-HMADFilterException -Filter $Filter -Message "$($Definition.Name) is compared by -eq, -ne or -like, not by -$($Node.Operator)" -Position $Node.Position) }
    $test = @{} + $Node
    $text = ConvertTo-HMADFilterText -Value $Node.Value
    if ($Definition.Kind -eq 'SettingFlag') { $test.Value = ConvertTo-HMADFilterBoolean -Node $Node -Filter $Filter }
    elseif ($text -and $text -notmatch '\*' -and $Definition.Name -ne 'InterSiteTransportProtocol') {
        $reference = if ($Definition.Kind -eq 'Place') { 'Server' } else { $Definition.Reference }
        $test.Value = Resolve-HMADFilterDistinguishedName -Node $Node -Text $text -Directory $Directory -Filter $Filter -Type $reference
        # A connection is of a server, a generator is the NTDS Settings of one.
        if ($Definition.Kind -eq 'Place') { $test.Value = $test.Value -replace '^CN=NTDS Settings,' }
    }
    $plan = New-HMADActiveDirectoryPlan -Directory $Directory -Type $Type -Property $Definition.Name
    $found = foreach ($entry in @(Search-HMADActiveDirectoryEntry -Directory $Directory -SearchBase (Get-HMADActiveDirectorySearchBase -Directory $Directory -Type $Type) -Filter $script:HMADActiveDirectoryClass[$Type].Filter -Attribute $plan.Attribute -AllowMissing)) {
        $value = [pscustomobject]@{ $Definition.Name = Get-HMADReplicationValue -Entry $entry -Definition $Definition -Plan $plan -Directory $Directory }
        if (Test-HMADActiveDirectoryFilter -Tree $test -InputObject $value -Filter $Filter) { "(distinguishedName=$(ConvertTo-OADUCLdapFilterValue -Value $entry.DistinguishedName))" }
    }
    # None: a filter nothing answers to.
    if (-not @($found).Count) { return '(!(objectClass=*))' }
    "(|$(-join $found))"
}

# The server object of a domain controller, wherever in the forest: by its name, its DNS name, the
# DN or the GUID of its server object, of its NTDS Settings or of its computer, or what
# Get-ADDomainController returned. $null when there is none.
function Find-HMADReplicationServer {
    [CmdletBinding()]
    [OutputType([HMADActiveDirectoryEntry])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [object]$Identity)

    $common = @{ Directory = $Directory; Attribute = @('objectClass', 'name', 'objectGUID', 'dNSHostName', 'serverReference'); AllowMissing = $true }
    $value = $Identity
    if ($Identity -isnot [string] -and $Identity -isnot [guid]) {
        foreach ($name in 'ServerObjectDN', 'DistinguishedName', 'NTDSSettingsObjectDN', 'HostName', 'Name') {
            $property = $Identity.PSObject.Properties[$name]
            if ($property -and "$($property.Value)") { $value = "$($property.Value)"; break }
        }
    }
    $text = "$value".Trim()
    if (-not $text) { return $null }
    $sites = Get-HMADActiveDirectorySearchBase -Directory $Directory -Type ReplicationSite
    if ($text -match '^[A-Za-z][\w-]*\s*=.+') {
        $text = $text -replace '^\s*CN\s*=\s*NTDS Settings\s*,\s*'
        if ($text.EndsWith(",$sites", [System.StringComparison]::OrdinalIgnoreCase)) { return @(Search-HMADActiveDirectoryEntry @common -SearchBase $text -Scope Base -Filter '(objectClass=server)')[0] }
        return @(Search-HMADActiveDirectoryEntry @common -SearchBase $sites -Filter "(&(objectClass=server)(serverReference=$(ConvertTo-OADUCLdapFilterValue -Value $text)))")[0]
    }
    $guid = [guid]::Empty
    if ($text -match '^\{?[0-9A-Fa-f]{8}-' -and [guid]::TryParse($text, [ref]$guid)) {
        $found = @(Search-HMADActiveDirectoryEntry @common -SearchBase $sites -Filter "(&(|(objectClass=server)(objectClass=nTDSDSA))(objectGUID=$(ConvertTo-HMADLdapIdentifier -Kind Guid -Value $text -Directory $Directory)))")[0]
        if ($found -and $found.GetText('objectClass') -contains 'nTDSDSA') { return (Find-HMADReplicationServer -Directory $Directory -Identity $found.DistinguishedName) }
        return $found
    }
    $name = ConvertTo-OADUCLdapFilterValue -Value ($text -replace '\$$')
    $found = @(Search-HMADActiveDirectoryEntry @common -SearchBase $sites -Filter "(&(objectClass=server)(|(name=$name)(dNSHostName=$name)))")
    if ($found.Count -gt 1) { throw (New-HMADActiveDirectoryException -Type 'ADMultipleMatchingIdentitiesException' -Message "'$text' names $($found.Count) servers: give a distinguished name ($(@($found | ForEach-Object { $_.DistinguishedName }) -join ' ; ')).") }
    $found[0]
}

# The same, an ADIdentityNotFoundException when there is none.
function Resolve-HMADReplicationServer {
    [CmdletBinding()]
    [OutputType([HMADActiveDirectoryEntry])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [object]$Identity)

    $found = Find-HMADReplicationServer -Directory $Directory -Identity $Identity
    if ($found) { return $found }
    throw (New-HMADIdentityNotFoundException -Directory $Directory -Identity $Identity -Type ReplicationSite)
}

# The site of this computer: the one of the smallest subnet that has one of its addresses; without
# one, the site of the domain controller that answers.
function Get-HMADLocalSite {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [System.Net.IPAddress[]]$Address)

    if (-not $PSBoundParameters.ContainsKey('Address')) {
        $Address = @(foreach ($interface in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
                if ($interface.OperationalStatus -ne 'Up' -or $interface.NetworkInterfaceType -eq 'Loopback') { continue }
                foreach ($unicast in $interface.GetIPProperties().UnicastAddresses) { if (-not $unicast.Address.IsIPv6LinkLocal) { $unicast.Address } }
            })
    }
    $best = $null
    foreach ($subnet in @(Search-HMADActiveDirectoryEntry -Directory $Directory -SearchBase (Get-HMADActiveDirectorySearchBase -Directory $Directory -Type ReplicationSubnet) -Filter '(&(objectClass=subnet)(siteObject=*))' -Attribute 'name', 'siteObject' -AllowMissing)) {
        $network = [System.Net.IPNetwork]::new([System.Net.IPAddress]::Any, 0)
        if (-not [System.Net.IPNetwork]::TryParse("$($subnet.GetFirst('name'))", [ref]$network)) { continue }
        if ($best -and $best.Length -ge $network.PrefixLength) { continue }
        if (@($Address | Where-Object { $_.AddressFamily -eq $network.BaseAddress.AddressFamily -and $network.Contains($_) }).Count) { $best = @{ Length = $network.PrefixLength; Site = $subnet.GetFirst('siteObject') } }
    }
    if ($best) { return $best.Site }
    # CN=<server>,CN=Servers,CN=<site>,CN=Sites
    $server = (Read-HMADActiveDirectoryRootDse -Directory $Directory).GetFirst('serverName')
    if (-not $server) { $server = @(Get-HMADActiveDirectoryController -Directory $Directory | ForEach-Object { $_.ServerObjectDN })[0] }
    if ($server) { return [OADUCDirectory]::GetParentDistinguishedName([OADUCDirectory]::GetParentDistinguishedName($server)) }
    throw (New-HMADActiveDirectoryException -Type 'ADException' -Message 'The site of this computer is not known: no subnet has its address, and the domain controller does not say its own. Give -Identity or -Filter.')
}

# The list of DNs a parameter leaves (SitesIncluded, SiteLinksIncluded): what is given (an array),
# or @{Add; Remove; Replace} applied to the ones there are.
function Resolve-HMADReplicationList {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$Name,
        [Parameter(Mandatory)] [string]$Type,
        [AllowNull()] [object]$Value,
        [string[]]$Current = @(),
        # The container of the transport: a site link of another one has the same name
        [string]$SearchBase
    )

    $resolve = { param($Item) foreach ($each in @($Item | Where-Object { $null -ne $_ -and "$_" -ne '' })) { (Resolve-HMADActiveDirectoryIdentity -Directory $Directory -Identity $each -Type $Type -Partition $SearchBase).DistinguishedName } }
    if ($Value -isnot [System.Collections.IDictionary]) { return , [string[]]@(& $resolve $Value) }
    $list = [System.Collections.Generic.List[string]]::new([string[]]@($Current | Where-Object { $_ }))
    foreach ($key in $Value.Keys) { if ($key -notin 'Add', 'Remove', 'Replace') { throw [System.ArgumentException]::new("-$Name takes @{Add=...}, @{Remove=...} or @{Replace=...}, not '$key'.", $Name) } }
    if ($Value.Contains('Replace')) { $list.Clear(); $list.AddRange([string[]]@(& $resolve $Value['Replace'])) }
    foreach ($dn in @(& $resolve $Value['Remove'])) { $null = $list.RemoveAll([Predicate[string]] { param($Each) $Each -eq $dn }) }
    foreach ($dn in @(& $resolve $Value['Add'])) { if ($dn -notin $list) { $list.Add($dn) } }
    , $list.ToArray()
}

# The properties of Microsoft's parameters shared out: Setting, what the plan of OADUC changes;
# Option, the attributes of the NTDS Site Settings of a site (their values, options computed from
# $Options); Protected; the others are added to $Change.
function Split-HMADReplicationProperty {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [string]$Type,
        [Parameter(Mandatory)] [hashtable]$Property,
        [Parameter(Mandatory)] [hashtable]$Change,
        # The object changed, for the lists it has; its transport, for the site links of a bridge
        [AllowNull()] [object]$Item,
        [string]$Transport,
        [long]$Options = 0
    )

    $split = @{ Setting = @{}; Option = [ordered]@{}; Protected = $null }
    $flags = $Options
    foreach ($name in $Property.Keys) {
        $value = $Property[$name]
        $definition = Get-HMADActiveDirectoryProperty -Name $name -Type $Type
        switch ($name) {
            'ProtectedFromAccidentalDeletion' { if ($null -ne $value) { $split.Protected = [bool]$value }; break }
            'Description' { $split.Setting.Description = "$value"; break }
            { $_ -eq 'Location' -and $Type -eq 'ReplicationSubnet' } { $split.Setting.Location = "$value"; break }
            { $_ -eq 'Site' -and $Type -eq 'ReplicationSubnet' } { $split.Setting.Site = $(if ($null -ne $value -and "$value" -ne '') { (Resolve-HMADActiveDirectoryIdentity -Directory $Directory -Identity $value -Type ReplicationSite).DistinguishedName }); break }
            'Cost' { $split.Setting.Cost = [int]$value; break }
            'ReplicationFrequencyInMinutes' { $split.Setting.ReplicationInterval = [int]$value; break }
            'SitesIncluded' { $split.Setting.Site = Resolve-HMADReplicationList -Directory $Directory -Name $name -Type ReplicationSite -Value $value -Current $(if ($Item) { $Item.SiteDistinguishedNames }); break }
            'SiteLinksIncluded' { $split.Setting.SiteLink = Resolve-HMADReplicationList -Directory $Directory -Name $name -Type ReplicationSiteLink -Value $value -Current $(if ($Item) { $Item.SiteLinkDistinguishedNames }) -SearchBase $Transport; break }
            'ReplicateFromDirectoryServer' {
                if ($null -eq $value -or "$value" -eq '') { throw [System.ArgumentException]::new('A connection replicates from a domain controller: ReplicateFromDirectoryServer cannot be empty.', $name) }
                $split.Setting.FromServer = (Resolve-HMADReplicationServer -Directory $Directory -Identity $value).DistinguishedName
                break
            }
            'ReplicationSchedule' {
                $schedule = ConvertTo-HMADReplicationSchedule -Schedule $value
                if ($Type -ne 'ReplicationSite') { $split.Setting.Schedule = $schedule; break }
                $bytes = $null
                if ($schedule) { $bytes = $schedule.ToBytes() }
                $split.Option[$definition.Attribute] = $bytes
                break
            }
            { $definition -and $definition.Kind -eq 'SettingFlag' } {
                if ($null -eq $value) { break }
                $flags = if ([bool]$value -xor $definition.Invert) { $flags -bor $definition.Bit } else { $flags -band -bnot $definition.Bit }
                break
            }
            { $definition -and $definition.Kind -eq 'Setting' } {
                $split.Option[$definition.Attribute] = $(
                    if ($null -eq $value -or "$value" -eq '') { $null }
                    elseif ($definition.Reference -eq 'Server') { "CN=NTDS Settings,$((Resolve-HMADReplicationServer -Directory $Directory -Identity $value).DistinguishedName)" }
                    else { (Resolve-HMADActiveDirectoryIdentity -Directory $Directory -Identity $value -Type $definition.Reference).DistinguishedName }
                )
                break
            }
            default { Add-HMADActiveDirectoryPropertyChange -Change $Change -Directory $Directory -Type $Type -Name $name -Value $value }
        }
    }
    if ($flags -ne $Options) { $split.Option['options'] = "$flags" }
    $split
}

# The attributes of a change as the plan of a new object takes them: name and value or values.
function Get-HMADReplicationNewAttribute {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param([Parameter(Mandatory)] [hashtable]$Change)

    $attributes = [ordered]@{}
    foreach ($name in $Change.Replace.Keys) {
        $values = [object[]]@($Change.Replace[$name])
        if ($values.Count -eq 1) { $attributes[$name] = $values[0] } elseif ($values.Count) { $attributes[$name] = $values }
    }
    $attributes
}

# What a Set-ADReplication* command changes: its target (Resolve-HMADActiveDirectoryTarget) with
# Plan (of OADUC, completed) and Protected. The error of the command, and nothing, when something is
# not found or not right.
function Resolve-HMADReplicationChange {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet]$Cmdlet,
        [Parameter(Mandatory)] [System.Collections.IDictionary]$BoundParameters,
        [AllowNull()] [object]$Identity,
        [Parameter(Mandatory)] [ValidateSet('ReplicationSite', 'ReplicationSubnet', 'ReplicationSiteLink', 'ReplicationSiteLinkBridge', 'ReplicationConnection')] [string]$Type
    )

    if ($null -ne $BoundParameters['Instance']) { $Identity = $BoundParameters['Instance'] }
    if ($null -eq $Identity) {
        Write-HMADActiveDirectoryError -Cmdlet $Cmdlet -ErrorObject ([System.ArgumentException]::new('Give -Identity or -Instance.', 'Identity'))
        return
    }
    $target = Resolve-HMADActiveDirectoryTarget -Cmdlet $Cmdlet -BoundParameters $BoundParameters -Identity $Identity -Type $Type
    if (-not $target) { return }
    try {
        $directory = $target.Directory
        $dn = $target.DistinguishedName
        $given = Get-HMADActiveDirectoryGivenChange -Directory $directory -BoundParameters $BoundParameters -Type $Type
        $topology = $directory.ReadReplicationTopology()
        $item = Resolve-OADUCReplicationItem -Topology $topology -Kind ($Type -replace '^Replication') -Identity $dn
        $settings = if ($Type -eq 'ReplicationSite') { @(Search-HMADActiveDirectoryEntry -Directory $directory -SearchBase "CN=NTDS Site Settings,$dn" -Scope Base -Attribute $script:HMADSiteSettingAttribute -AllowMissing)[0] }
        $options = if ($settings) { [long]"0$($settings.GetFirst('options'))" } else { 0 }
        $split = Split-HMADReplicationProperty -Directory $directory -Type $Type -Property $given.Property -Change $given.Change -Item $item -Options $options -Transport ([OADUCDirectory]::GetParentDistinguishedName($dn))
        $plan = switch ($Type) {
            'ReplicationSite' { Get-OADUCSetReplicationSitePlan -Topology $topology -Site $item -Setting $split.Setting }
            'ReplicationSubnet' { Get-OADUCSetReplicationSubnetPlan -Topology $topology -Subnet $item -Setting $split.Setting }
            'ReplicationSiteLink' { Get-OADUCSetReplicationSiteLinkPlan -Topology $topology -SiteLink $item -Setting $split.Setting -MinimumSite 1 }
            'ReplicationSiteLinkBridge' { Get-OADUCSetReplicationSiteLinkBridgePlan -Topology $topology -SiteLinkBridge $item -Setting $split.Setting -MinimumSiteLink 1 }
            'ReplicationConnection' { Get-OADUCSetReplicationConnectionPlan -Topology $topology -Connection $item -Setting $split.Setting }
        }
        $changes = [System.Collections.Generic.List[hashtable]]::new([hashtable[]]@($plan.Changes))
        if ($split.Option.Count) { $changes.Add((New-HMADSiteSettingChange -DistinguishedName $dn -Entry $settings -Option $split.Option)); foreach ($name in $split.Option.Keys) { $plan.Details[$name] = ConvertTo-HMADReplicationDetail -Value $split.Option[$name] } }
        $attributes = New-HMADReplicationEntryChange -Directory $directory -DistinguishedName $dn -Change $given.Change
        if ($attributes) { $changes.Add($attributes); foreach ($name in @($attributes.Replace.Keys) + @($attributes.Add.Keys) + @($attributes.Remove.Keys)) { $plan.Details[$name] = 'changed' } }
        $plan.Changes = $changes.ToArray()
        $target.Plan = $plan
        $target.Protected = $split.Protected
        $target.Instance = $BoundParameters['Instance']
    } catch {
        Write-HMADActiveDirectoryError -Cmdlet $Cmdlet -ErrorObject $_ -TargetObject $target.DistinguishedName
        return
    }
    $target
}

# A value of the NTDS Site Settings as the audit log says it.
function ConvertTo-HMADReplicationDetail {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object]$Value)

    if ($Value -is [byte[]]) { return "$([OADUCReplicationSchedule]::FromBytes($Value))" }
    "$Value"
}

# The change of the NTDS Site Settings of a site, and what undoes it; made when the site has none.
function New-HMADSiteSettingChange {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The description of a change, made.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string]$DistinguishedName, [AllowNull()] [HMADActiveDirectoryEntry]$Entry, [Parameter(Mandatory)] [System.Collections.IDictionary]$Option)

    $dn = "CN=NTDS Site Settings,$DistinguishedName"
    if (-not $Entry) {
        $attributes = [ordered]@{ objectClass = 'nTDSSiteSettings' }
        foreach ($name in $Option.Keys) { if ($null -ne $Option[$name]) { $attributes[$name] = $Option[$name] } }
        return (New-OADUCEntryChange -Kind Add -DistinguishedName $dn -Attributes $attributes -Undo (New-OADUCEntryChange -Kind Delete -DistinguishedName $dn))
    }
    New-OADUCReplaceChange -DistinguishedName $dn -Replace $Option -Before (Get-HMADReplicationBefore -Entry $Entry -Name @($Option.Keys))
}

# The values attributes have, to put them back; none: cleared.
function Get-HMADReplicationBefore {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param([Parameter(Mandatory)] [HMADActiveDirectoryEntry]$Entry, [Parameter(Mandatory)] [string[]]$Name)

    $before = [ordered]@{}
    foreach ($each in $Name) {
        $raw = $Entry.GetRaw($each)
        if ($raw.Count -eq 1) { $before[$each] = $raw[0] } elseif ($raw.Count) { $before[$each] = $raw } else { $before[$each] = $null }
    }
    $before
}

# The change of the attributes given by their LDAP names, or that OADUC's plan has no setting for
# (ManagedBy, DisplayName), and what undoes it; nothing when there is none.
function New-HMADReplicationEntryChange {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The description of a change, made.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [string]$DistinguishedName, [Parameter(Mandatory)] [hashtable]$Change)

    $names = @(@($Change.Replace.Keys) + @($Change.Add.Keys) + @($Change.Remove.Keys) | Select-Object -Unique)
    if (-not $names.Count) { return }
    foreach ($name in $names) {
        $refused = Test-OADUCAttributeChangeable -Name $name
        if ($refused) { throw (New-HMADActiveDirectoryException -Type 'ADInvalidOperationException' -Message $refused) }
    }
    $entry = @(Search-HMADActiveDirectoryEntry -Directory $Directory -SearchBase $DistinguishedName -Scope Base -Attribute $names)[0]
    New-OADUCEntryChange -Kind Modify -DistinguishedName $DistinguishedName -Replace $Change.Replace -Add $Change.Add -Remove $Change.Remove `
        -Undo (New-OADUCEntryChange -Kind Modify -DistinguishedName $DistinguishedName -Replace (Get-HMADReplicationBefore -Entry $entry -Name $names))
}

# Writes what Resolve-HMADReplicationChange found, by the plan of OADUC then the protection;
# nothing is asked here.
function Write-HMADReplicationChange {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it ask first.')]
    param([Parameter(Mandatory)] [System.Management.Automation.PSCmdlet]$Cmdlet, [Parameter(Mandatory)] [hashtable]$Target, [switch]$PassThru)

    Invoke-HMADActiveDirectoryCommand -Cmdlet $Cmdlet -Target $Target -PassThru:$PassThru -Command {
        param($Target)
        Invoke-OADUCReplicationPlan -Directory $Target.Directory -Plan $Target.Plan
        if ($null -ne $Target.Protected) { Set-OADUCObject -Identity $Target.DistinguishedName -Directory $Target.Directory -ProtectedFromAccidentalDeletion $Target.Protected -Confirm:$false -ErrorAction Stop }
    }
}

# What a New-ADReplication* command makes: a target whose object is not there yet, with Plan and
# Protected (Write-HMADReplicationChange writes it). The error of the command, and nothing, when
# something is not found or not right.
function Resolve-HMADReplicationNewObject {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet]$Cmdlet,
        [Parameter(Mandatory)] [System.Collections.IDictionary]$BoundParameters,
        [Parameter(Mandatory)] [ValidateSet('ReplicationSite', 'ReplicationSubnet', 'ReplicationSiteLink', 'ReplicationSiteLinkBridge')] [string]$Type
    )

    $name = "$($BoundParameters['Name'])"
    try {
        $directory = Get-HMADActiveDirectory -BoundParameters $BoundParameters
        $properties = @{}
        if ($null -ne $BoundParameters['Instance']) { $properties = (Get-HMADActiveDirectoryInstanceChange -Instance $BoundParameters['Instance'] -Type $Type -Template).Property }
        foreach ($key in $BoundParameters.Keys) { if ($key -notin $script:HMADActiveDirectoryCommonParameter) { $properties[$key] = $BoundParameters[$key] } }
        # Of the template: Cost and the others are parameters, the transport too.
        $transport = 'IP'
        if ($BoundParameters['InterSiteTransportProtocol']) { $transport = $(if ("$($BoundParameters['InterSiteTransportProtocol'])" -in 'SMTP', '1') { 'SMTP' } else { 'IP' }) }
        elseif ($BoundParameters['Instance'] -and $BoundParameters['Instance'].PSObject.Properties['InterSiteTransportProtocol'] -and $BoundParameters['Instance'].InterSiteTransportProtocol) { $transport = "$($BoundParameters['Instance'].InterSiteTransportProtocol)" }
        $properties.Remove('InterSiteTransportProtocol')
        $change = New-HMADActiveDirectoryChange
        Add-HMADActiveDirectoryAttributeChange -Change $change -Directory $directory -Kind Replace -Value $BoundParameters['OtherAttributes']
        $topology = $directory.ReadReplicationTopology()
        $base = Get-HMADActiveDirectorySearchBase -Directory $directory -Type $Type
        $split = Split-HMADReplicationProperty -Directory $directory -Type $Type -Property $properties -Change $change -Transport "CN=$transport,$base"
        $setting = $split.Setting
        $plan = switch ($Type) {
            'ReplicationSite' { Get-OADUCNewReplicationSitePlan -Topology $topology -Name $name -Description $setting.Description }
            'ReplicationSubnet' { Get-OADUCNewReplicationSubnetPlan -Topology $topology -Name $name -Site $setting.Site -Description $setting.Description -Location $setting.Location }
            'ReplicationSiteLink' { Get-OADUCNewReplicationSiteLinkPlan -Topology $topology -Name $name -Transport $transport -Site @($setting.Site) -Setting $setting -MinimumSite 1 }
            'ReplicationSiteLinkBridge' { Get-OADUCNewReplicationSiteLinkBridgePlan -Topology $topology -Name $name -Transport $transport -SiteLink @($setting.SiteLink) -Description $setting.Description -MinimumSiteLink 1 }
        }
        $added = Get-HMADReplicationNewAttribute -Change $change
        foreach ($key in $added.Keys) { $plan.Changes[0].Attributes[$key] = $added[$key]; $plan.Details[$key] = 'set' }
        foreach ($key in $split.Option.Keys) { if ($null -ne $split.Option[$key]) { $plan.Changes[1].Attributes[$key] = $split.Option[$key]; $plan.Details[$key] = ConvertTo-HMADReplicationDetail -Value $split.Option[$key] } }
    } catch {
        Write-HMADActiveDirectoryError -Cmdlet $Cmdlet -ErrorObject $_ -TargetObject $name
        return
    }
    @{ Directory = $directory; DistinguishedName = $plan.Target; Type = $Type; Name = $name; Class = $plan.ObjectClass; Guid = $null; Plan = $plan; Protected = $split.Protected }
}

# What Move-ADDirectoryServer moves, and where: the server object, with Site, the DN of the site.
function Resolve-HMADReplicationMove {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet]$Cmdlet,
        [Parameter(Mandatory)] [System.Collections.IDictionary]$BoundParameters,
        [Parameter(Mandatory)] [object]$Identity,
        [Parameter(Mandatory)] [object]$Site
    )

    try {
        $directory = Get-HMADActiveDirectory -BoundParameters $BoundParameters
        $target = New-HMADActiveDirectoryTarget -Directory $directory -Entry (Resolve-HMADReplicationServer -Directory $directory -Identity $Identity) -Type Object
        $target.Site = (Resolve-HMADActiveDirectoryIdentity -Directory $directory -Identity $Site -Type ReplicationSite).DistinguishedName
    } catch {
        Write-HMADActiveDirectoryError -Cmdlet $Cmdlet -ErrorObject $_ -TargetObject $Identity
        return
    }
    $target
}
