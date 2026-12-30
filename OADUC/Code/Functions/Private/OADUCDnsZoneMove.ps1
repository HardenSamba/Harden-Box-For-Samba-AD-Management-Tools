<#
    Where a DNS zone is stored, changed: a zone of Active Directory moved to another partition
    (DomainDnsZones, ForestDnsZones, CN=MicrosoftDNS,CN=System of the domain), or converted: taken
    out of Active Directory to a file of the DNS server, or put in it.

    With a domain controller of Windows, its DNS server does it, asked by its own management: the
    cmdlets of Microsoft from Windows (the DnsServer module: Set-DnsServerPrimaryZone,
    ConvertTo-DnsServerPrimaryZone), its RPC from Linux ([MS-DNSP], the operations
    ZoneChangeDirectoryPartition and ZoneTypeReset, OADUCServerRpc.ps1).

    The DNS server of Samba has neither. HMAD moves its zones over LDAP, in the order of [MS-DNSP]
    3.1.4.1: a copy under a temporary name in the other partition (..InProgress-<zone>), checked
    against the zone, renamed; then the zone itself renamed (..Deleted-<zone>) and deleted. Three
    steps are added, because two partitions replicate apart from each other: the changes of the
    other domain controllers are taken first, and again before the old zone is deleted, so that none
    is lost; they get the copy before the zone is deleted, so that none is ever without it (_msdcs
    is how they find each other); and their DNS servers are made to load their zones again. Until
    the zone is replaced, whatever stops the move undoes it (Undo-OADUCLdapDnsZoneMove). Samba keeps
    every primary zone in Active Directory: there is no conversion.
#>

# The attributes of the objects of a zone that the directory writes itself, not copied.
$script:OADUCDnsSystemAttribute = @(
    'objectClass', 'objectCategory', 'distinguishedName', 'name', 'cn', 'dc', 'objectGUID', 'instanceType', 'systemFlags', 'whenCreated', 'whenChanged', 'uSNCreated', 'uSNChanged',
    'nTSecurityDescriptor', 'dSCorePropagationData', 'replPropertyMetaData', 'isCriticalSystemObject', 'lastKnownParent', 'msDS-LastKnownRDN', 'structuralObjectClass', 'canonicalName'
)

# The DN of a zone in a partition, under a prefix (..InProgress-, ..Deleted-) or its own name.
function Get-OADUCDnsZoneName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Name, [Parameter(Mandatory)] [string]$PartitionName, [string]$Prefix)

    $container = if ($PartitionName -like 'CN=MicrosoftDNS,*') { $PartitionName } else { "CN=MicrosoftDNS,$PartitionName" }
    "DC=$([OADUCDirectory]::EscapeRdnValue("$Prefix$Name")),$container"
}

# What two copies of the records of a node have in common, whatever the order of their values.
function Get-OADUCDnsNodeSignature {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [hashtable]$Value)

    $records = @(foreach ($each in @($Value['dnsRecord'])) { if ($each) { [Convert]::ToBase64String([byte[]]$each) } }) | Sort-Object
    $tombstoned = if ($Value['dNSTombstoned']) { [System.Text.Encoding]::UTF8.GetString([byte[]]@($Value['dNSTombstoned'])[0]) } else { 'FALSE' }
    "$tombstoned|$(@($records) -join ',')"
}

# An object of a zone created as a copy of $Entry (Invoke-OADUCLdapBinarySearch, every attribute):
# its attributes, its owner and the permissions set on it (those it inherits come from its new
# place). The owner is kept only by an account that may set one ($State.KeepOwner, cleared once
# refused).
function New-OADUCDnsObjectCopy {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] $Entry, [Parameter(Mandatory)] [string]$DistinguishedName, [Parameter(Mandatory)] [string]$ObjectClass, [Parameter(Mandatory)] [hashtable]$State)

    while ($true) {
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($DistinguishedName, $ObjectClass)
        foreach ($name in $Entry.Values.Keys) {
            if ($name -in $script:OADUCDnsSystemAttribute -or $name -like 'msDS-*') { continue }
            $values = [object[]]@(foreach ($value in @($Entry.Values[$name])) { , [byte[]]$value })
            if ($values.Count) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new($name, $values)) }
        }
        if ($Entry.Values['nTSecurityDescriptor']) {
            $descriptor = [OADUCSecurityDescriptor]::Parse([byte[]]@($Entry.Values['nTSecurityDescriptor'])[0])
            $own = [System.Collections.Generic.List[OADUCAce]]::new()
            foreach ($ace in @($descriptor.Dacl)) { if (-not ($ace.Flags -band [OADUCAce]::Inherited)) { $own.Add($ace) } }
            $descriptor.Dacl = $own
            $descriptor.Sacl = $null
            $masks = [System.DirectoryServices.Protocols.SecurityMasks]::Dacl
            if ($State.KeepOwner) { $masks = [System.DirectoryServices.Protocols.SecurityMasks]'Owner,Group,Dacl' } else { $descriptor.Owner = ''; $descriptor.Group = '' }
            [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new('nTSecurityDescriptor', [byte[]]$descriptor.ToBytes()))
            [void]$request.Controls.Add([System.DirectoryServices.Protocols.SecurityDescriptorFlagControl]::new($masks))
        }
        try { [void]$Connection.SendRequest($request); return }
        catch {
            $base = $_.Exception.GetBaseException()
            $code = if ($base.PSObject.Properties['Response'] -and $base.Response) { "$($base.Response.ResultCode)" } else { '' }
            if ($State.KeepOwner -and $code -in 'InsufficientAccessRights', 'ConstraintViolation', 'UnwillingToPerform') { $State.KeepOwner = $false; continue }
            throw
        }
    }
}

# The highest change number of the domain controller of a connection.
function Get-OADUCLdapHighestUsn {
    [CmdletBinding()]
    [OutputType([long])]
    param([Parameter(Mandatory)] $Connection)

    [long](Get-OADUCLdapValue -Entry (Invoke-OADUCLdapSearch -Connection $Connection -SearchBase '' -Scope Base -Attribute 'highestCommittedUSN') -Name 'highestCommittedUSN')
}

# The nodes of the copy of a zone made the same as those of the zone: every one of them, or, with
# -ChangedSince, those changed since this change number. How many were written. $State.Written keeps
# what each node of the copy was given: once the DNS servers answer from the copy, a node that has
# something else was changed there by someone else, and the newer of the two changes is kept. -Back:
# the other way, only such changes are taken from the copy ($Source) to the zone ($Target).
function Update-OADUCDnsZoneCopy {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)] $Connection,
        [Parameter(Mandatory)] [string]$Source,
        [Parameter(Mandatory)] [string]$Target,
        [Parameter(Mandatory)] [hashtable]$State,
        [long]$ChangedSince = -1,
        [switch]$Back
    )

    if (-not $State.Written) { $State.Written = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
    $filter = if ($ChangedSince -ge 0) { "(&(objectClass=dnsNode)(uSNChanged>=$($ChangedSince + 1)))" } else { '(objectClass=dnsNode)' }
    $written = 0
    $there = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($ChangedSince -lt 0) {
        foreach ($entry in @(Invoke-OADUCLdapBinarySearch -Connection $Connection -SearchBase $Target -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'dnsRecord', 'dNSTombstoned')) {
            $there[$entry.DistinguishedName.Substring(0, $entry.DistinguishedName.Length - $Target.Length - 1)] = Get-OADUCDnsNodeSignature -Value $entry.Values
        }
    }
    foreach ($entry in @(Invoke-OADUCLdapBinarySearch -Connection $Connection -SearchBase $Source -Scope OneLevel -Filter $filter -Attribute '*', 'whenChanged', 'nTSecurityDescriptor' -SecurityMasks 'Owner,Group,Dacl')) {
        # The name of the node, as its DN escapes it.
        $rdn = $entry.DistinguishedName.Substring(0, $entry.DistinguishedName.Length - $Source.Length - 1)
        $copy = "$rdn,$Target"
        $wanted = Get-OADUCDnsNodeSignature -Value $entry.Values
        $given = $null
        if (-not $State.Written.TryGetValue($rdn, [ref]$given)) { $given = $null }
        # What the move wrote in the copy itself is not a change to take back.
        if ($Back -and $wanted -ceq $given) { continue }
        $current = $null
        if ($ChangedSince -lt 0) { if (-not $there.TryGetValue($rdn, [ref]$current)) { $current = $null } else { $null = $there.Remove($rdn) } }
        else {
            $found = @(Invoke-OADUCLdapSearch -Connection $Connection -SearchBase $copy -Scope Base -Attribute 'dnsRecord', 'dNSTombstoned', 'whenChanged' -BinaryAttribute 'dnsRecord', 'dNSTombstoned' -AllowMissing)[0]
            if ($found) {
                $current = Get-OADUCDnsNodeSignature -Value $found.Attributes
                # The time of the change where it was made: the replication keeps it (yyyyMMddHHmmss.0Z).
                $here = "$(if ($entry.Values['whenChanged']) { [System.Text.Encoding]::UTF8.GetString([byte[]]@($entry.Values['whenChanged'])[0]) })"
                $newer = [string]::CompareOrdinal("$(Get-OADUCLdapValue -Entry $found -Name 'whenChanged')", $here) -gt 0
                if ($newer -and $current -cne $wanted -and ($Back -or $current -cne $given)) { continue }
            }
        }
        if (-not $Back) { $State.Written[$rdn] = $wanted }
        if ($current -ceq $wanted) { continue }
        if ($null -eq $current) { New-OADUCDnsObjectCopy -Connection $Connection -Entry $entry -DistinguishedName $copy -ObjectClass 'dnsNode' -State $State }
        else {
            $request = [System.DirectoryServices.Protocols.ModifyRequest]::new($copy)
            foreach ($name in 'dnsRecord', 'dNSTombstoned') {
                $modification = [System.DirectoryServices.Protocols.DirectoryAttributeModification]@{ Name = $name; Operation = 'Replace' }
                foreach ($value in @($entry.Values[$name])) { if ($value) { [void]$modification.Add([byte[]]$value) } }
                [void]$request.Modifications.Add($modification)
            }
            [void]$Connection.SendRequest($request)
        }
        $written++
    }
    # The nodes the zone no longer has.
    foreach ($rdn in @($there.Keys)) {
        [void]$Connection.SendRequest([System.DirectoryServices.Protocols.DeleteRequest]::new("$rdn,$Target"))
        $null = $State.Written.Remove($rdn)
        $written++
    }
    $written
}

# An object deleted with all it holds.
function Remove-OADUCLdapTree {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName)

    $request = [System.DirectoryServices.Protocols.DeleteRequest]::new($DistinguishedName)
    [void]$request.Controls.Add([System.DirectoryServices.Protocols.TreeDeleteControl]::new())
    [void]$Connection.SendRequest($request, [TimeSpan]::FromMinutes(10))
}

# An object is there.
function Test-OADUCLdapEntry {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName)

    [bool]@(Invoke-OADUCLdapSearch -Connection $Connection -SearchBase $DistinguishedName -Scope Base -Attribute 'name' -AllowMissing).Count
}

# An object renamed in its container. Samba writes every object below it again: it takes longer than
# the other requests for a large zone.
function Rename-OADUCLdapZone {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName, [Parameter(Mandatory)] [string]$NewDistinguishedName)

    $parent = [OADUCDirectory]::GetParentDistinguishedName($NewDistinguishedName)
    $request = [System.DirectoryServices.Protocols.ModifyDNRequest]::new($DistinguishedName, $parent, $NewDistinguishedName.Substring(0, $NewDistinguishedName.Length - $parent.Length - 1))
    $request.DeleteOldRdn = $true
    [void]$Connection.SendRequest($request, [TimeSpan]::FromMinutes(10))
}

# Makes the DNS servers of Samba load their zones again: they do when a zone is added or changed,
# here or by the replication, not when one is renamed or arrives deleted. The zone is written with
# the same properties in another order: nothing changes for the DNS, but it is a change that
# replicates (the same values in the same order are not).
function Update-OADUCDnsZoneStamp {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName)

    $entry = @(Invoke-OADUCLdapBinarySearch -Connection $Connection -SearchBase $DistinguishedName -Scope Base -Attribute 'dNSProperty', 'adminDescription')[0]
    $values = [System.Collections.Generic.List[byte[]]]::new()
    foreach ($value in @($entry.Values['dNSProperty'])) { if ($value) { $values.Add([byte[]]$value) } }
    if ($values.Count -gt 1) {
        $values.Reverse()
        $request = [System.DirectoryServices.Protocols.ModifyRequest]::new($DistinguishedName)
        $modification = [System.DirectoryServices.Protocols.DirectoryAttributeModification]@{ Name = 'dNSProperty'; Operation = 'Replace' }
        foreach ($value in $values) { [void]$modification.Add($value) }
        [void]$request.Modifications.Add($modification)
        [void]$Connection.SendRequest($request)
        return
    }
    # A zone without properties (_msdcs of a domain made by Samba): a description set, then removed.
    if ($entry.Values['adminDescription']) { return }
    [void]$Connection.SendRequest([System.DirectoryServices.Protocols.ModifyRequest]::new($DistinguishedName, 'Add', 'adminDescription', 'HMAD'))
    [void]$Connection.SendRequest([System.DirectoryServices.Protocols.ModifyRequest]::new($DistinguishedName, 'Delete', 'adminDescription'))
}

# Takes a naming context from the domain controller of the change ($From: the DN of its NTDS
# Settings) to every other one that has it, then checks that each has the zone $Zone (its DN) with
# at least $Count nodes. Each one replicates from its partners only: those that are not partners of
# $From are asked next, once one of theirs has the change. What did not go well, by domain
# controller.
function Send-OADUCDnsPartition {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string]$Partition,
        [string]$Zone,
        [int]$Count
    )

    $problems = [ordered]@{}
    # The global catalogs of the other domains have a partial copy of a domain, without its zones.
    $agents = Read-OADUCReplicationAgent -Directory $Directory
    $servers = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController -and -not ($agents.ContainsKey("$($_.NtdsSettingsDistinguishedName)") -and $Partition -in $agents[$_.NtdsSettingsDistinguishedName].Partial) })
    $source = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $From)[0]
    $others = [OADUCReplicationServer[]]@($servers | Where-Object NtdsSettingsDistinguishedName -NE $From)
    if (-not $source -or -not $others.Count) { return $problems }
    # Every one that has the partition, from this one; those that are not its partners refuse it.
    $direct = @(Get-OADUCReplicationRequest -Directory $Directory -Destination $others -Source $source -Partition $Partition)
    if (-not $direct.Count) { return $problems }
    $plan = [System.Collections.Generic.List[OADUCReplicationRequest]]::new()
    foreach ($each in @(Get-OADUCReplicationRequest -Directory $Directory -Destination $others -Partition $Partition) + $direct) {
        if (-not @($plan | Where-Object { $_.DestinationHostName -eq $each.DestinationHostName -and $_.SourceHostName -eq $each.SourceHostName }).Count) { $plan.Add($each) }
    }
    $reached = [System.Collections.Generic.HashSet[string]]::new([string[]]@($direct[0].SourceHostName), [System.StringComparer]::OrdinalIgnoreCase)
    $left = [System.Collections.Generic.List[string]]::new([string[]]@($direct.DestinationHostName | Select-Object -Unique))
    $failed = @{}
    while ($left.Count) {
        $round = [OADUCReplicationRequest[]]@(foreach ($name in $left) { $plan | Where-Object { $_.DestinationHostName -eq $name -and $reached.Contains($_.SourceHostName) } | Select-Object -First 1 })
        if (-not $round.Count) { break }
        foreach ($each in $round) { $null = $plan.Remove($each) }
        foreach ($result in @(Invoke-OADUCLdapReplicationSync -Directory $Directory -Request $round)) {
            $name = $result.DestinationHostName
            if ($result.Status -ne 'Success') {
                $problems[$name] = $result.Message
                # Not a partner: the next one is asked. An error: another partner is tried once.
                if ($result.Status -ne 'NotReplicated') { $failed[$name] = 1 + $failed[$name]; if ($failed[$name] -ge 2) { $null = $left.Remove($name) } }
                continue
            }
            $null = $left.Remove($name)
            $problems.Remove($name)
            if ($Zone) {
                $other = $null
                try {
                    $other = New-OADUCLdapConnection -Server $name -Credential $Directory.Credential -UseSsl:$Directory.UseSsl -Port $Directory.Port
                    $nodes = @(Invoke-OADUCLdapSearch -Connection $other -SearchBase $Zone -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'name' -AllowMissing).Count
                    if ($nodes -lt $Count) { $problems[$name] = Get-OADUCText 'it has {0} of the {1} nodes of the zone.' $nodes $Count }
                } catch { $problems[$name] = $_.Exception.GetBaseException().Message }
                finally { if ($other) { $other.Dispose() } }
            }
            if (-not $problems.Contains($name)) { $null = $reached.Add($name) }
        }
    }
    foreach ($name in $left) { if (-not $problems.Contains($name)) { $problems[$name] = Get-OADUCText 'none of its replication partners has the change' } }
    $problems
}

# The other domain controllers replicate a partition a zone was renamed or deleted in, and their DNS
# servers load their zones again: they do when a change of a zone arrives, not a zone renamed or
# deleted. Another zone of the container is written after the change; without one, the zone $Zone of
# the partition $ZonePartition is, once the change is there. What did not go well, by domain
# controller.
function Send-OADUCDnsRemoval {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] $Connection,
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string]$Container,
        [Parameter(Mandatory)] [string]$Partition,
        [Parameter(Mandatory)] [string]$Zone,
        [Parameter(Mandatory)] [string]$ZonePartition
    )

    $zones = @(Invoke-OADUCLdapSearch -Connection $Connection -SearchBase $Container -Scope OneLevel -Filter '(objectClass=dnsZone)' -Attribute 'name' | Where-Object { (Get-OADUCLdapValue -Entry $_ -Name 'name') -notlike '..*' })
    $neighbour = @($zones | Sort-Object { (Get-OADUCLdapValue -Entry $_ -Name 'name') -ne 'RootDNSServers' })[0]
    if ($neighbour) { Update-OADUCDnsZoneStamp -Connection $Connection -DistinguishedName $neighbour.DistinguishedName }
    $problems = Send-OADUCDnsPartition -Directory $Directory -From $From -Partition $Partition
    if (-not $neighbour) {
        Update-OADUCDnsZoneStamp -Connection $Connection -DistinguishedName $Zone
        foreach ($each in (Send-OADUCDnsPartition -Directory $Directory -From $From -Partition $ZonePartition).GetEnumerator()) { $problems[$each.Key] = $each.Value }
    }
    $problems
}

# Takes to the domain controller of the change ($To: the DN of its NTDS Settings) what the others
# changed in a naming context: each one that writes sends its changes towards it, from partner to
# partner, the farthest first. Those whose changes did not come, and why, by domain controller.
function Receive-OADUCDnsPartition {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [string]$To, [Parameter(Mandatory)] [string]$Partition)

    $problems = [ordered]@{}
    $servers = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController -and -not $_.IsReadOnly })
    $here = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $To)[0]
    $others = [OADUCReplicationServer[]]@($servers | Where-Object NtdsSettingsDistinguishedName -NE $To)
    if (-not $here -or -not $others.Count) { return $problems }
    # Those that have the partition
    $direct = @(Get-OADUCReplicationRequest -Directory $Directory -Destination $here -Source $others -Partition $Partition)
    if (-not $direct.Count) { return $problems }
    $partners = @(Get-OADUCReplicationRequest -Directory $Directory -Destination ([OADUCReplicationServer[]]@(@($here) + $others)) -Partition $Partition | Where-Object { $_.SourceHostName -in $direct.SourceHostName })
    $found = [System.Collections.Generic.HashSet[string]]::new([string[]]@($direct[0].DestinationHostName), [System.StringComparer]::OrdinalIgnoreCase)
    $steps = [System.Collections.Generic.List[OADUCReplicationRequest[]]]::new()
    $level = @($direct[0].DestinationHostName)
    while ($level.Count) {
        $step = [OADUCReplicationRequest[]]@($partners | Where-Object { $_.DestinationHostName -in $level } | Where-Object { $found.Add($_.SourceHostName) })
        if ($step.Count) { $steps.Insert(0, $step) }
        $level = @($step | ForEach-Object { $_.SourceHostName })
    }
    # No way known from partner to partner: asked directly.
    $lost = [OADUCReplicationRequest[]]@($direct | Where-Object { -not $found.Contains($_.SourceHostName) })
    if ($lost.Count) { $steps.Add($lost) }
    foreach ($step in $steps) {
        foreach ($result in @(Invoke-OADUCLdapReplicationSync -Directory $Directory -Request $step)) {
            if ($result.Status -eq 'Success') { continue }
            $problems[$result.SourceHostName] = if ($result.DestinationHostName -eq $direct[0].DestinationHostName) { $result.Message } else { "$($result.DestinationHostName): $($result.Message)" }
            Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "$Partition is not replicated from $($result.Source) to $($result.Destination): $($result.Message)"
        }
    }
    $problems
}

# The problems of Send-OADUCDnsPartition in one line.
function Format-OADUCDnsProblem {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Collections.IDictionary]$Problem)

    @($Problem.Keys | ForEach-Object { "$_ ($("$($Problem[$_])".TrimEnd('.')))" }) -join ', '
}

# A connection to the domain controller of a move ($From: the DN of its NTDS Settings), again: the
# other domain controllers take time to replicate, and the last connection may be closed since. A
# name that several domain controllers answer may lead to one that does not have what was written.
function New-OADUCDnsMoveConnection {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: opens a connection.')]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [string]$From)

    $connection = New-OADUCDirectoryConnection -Directory $Directory
    $settings = ''
    try { $settings = Get-OADUCLdapValue -Entry (Invoke-OADUCLdapSearch -Connection $connection -SearchBase '' -Scope Base -Attribute 'dsServiceName') -Name 'dsServiceName' }
    finally { if ($settings -ne $From) { $connection.Dispose() } }
    if ($settings -ne $From) { throw (Get-OADUCText '{0} now leads to another domain controller than the one of the move: connect to a domain controller by its own name.' $Directory.Server) }
    $connection
}

# The object of this DN is the copy this move made (its GUID): not one that someone else made there.
function Test-OADUCDnsMoveCopy {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName, [AllowNull()] [object]$Guid)

    if (-not $Guid) { return $false }
    $there = @(Invoke-OADUCLdapSearch -Connection $Connection -SearchBase $DistinguishedName -Scope Base -Attribute 'objectGUID' -BinaryAttribute 'objectGUID' -AllowMissing)[0]
    [bool]($there -and [guid]::new([byte[]]$there.Attributes['objectGUID'][0]) -eq $Guid)
}

# Undoes a move that stopped before the zone was replaced: an error, or the user (Ctrl+C). What is
# to be done is read in the directory: a request whose answer never came may have been done all the
# same. The zone has its name again first. The copy, when the DNS servers may have answered from it,
# then loses the name of the zone everywhere, and the changes they took in it are written in the
# zone; only then is it deleted. What this move did not do is left as it is: another one may run.
# What could not be undone, in words, the names that are left in $Move.Left; nothing when it all
# was. $Move: Source, Deleted, Temporary, Target (their DNs), From, Container, Partition,
# ZonePartition, LiveSince (the change number when the copy took the name of the zone, or -1),
# Renamed (the zone was given its name of a deleted one, or may have been), State.
function Undo-OADUCLdapDnsZoneMove {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [hashtable]$Move)

    $problem = ''
    $isBack = $false
    $guid = $Move.State.Guid
    for ($try = 1; $try -le 3; $try++) {
        if ($try -gt 1) { Start-Sleep -Seconds 5 }
        $problem = ''
        $connection = $null
        try {
            $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $Move.From
            $isThere = Test-OADUCLdapEntry -Connection $connection -DistinguishedName $Move.Source
            if (-not $isThere -and $Move.Renamed) {
                if (-not (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $Move.Deleted)) { throw (Get-OADUCText 'the zone is no longer in its partition') }
                Rename-OADUCLdapZone -Connection $connection -DistinguishedName $Move.Deleted -NewDistinguishedName $Move.Source
                Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $Move.Source
                $isThere = $true
            }
            if ($Move.LiveSince -ge 0 -and -not $isBack) {
                # What the others wrote in the copy comes here, or is said in the technical log: the
                # zone does not wait for a domain controller that does not answer.
                try {
                    if (Test-OADUCDnsMoveCopy -Connection $connection -DistinguishedName $Move.Target -Guid $guid) { Rename-OADUCLdapZone -Connection $connection -DistinguishedName $Move.Target -NewDistinguishedName $Move.Temporary }
                    $null = Send-OADUCDnsRemoval -Directory $Directory -Connection $connection -From $Move.From -Container $Move.Container -Partition $Move.Partition -Zone $Move.Source -ZonePartition $Move.ZonePartition
                    $null = Receive-OADUCDnsPartition -Directory $Directory -To $Move.From -Partition $Move.Partition
                } catch { Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "The changes of the other domain controllers in the copy of $($Move.Source) are not all taken back." -ErrorRecord $_ }
                $isBack = $true
                $connection.Dispose()
                $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $Move.From
            }
            foreach ($copy in $Move.Temporary, $Move.Target) {
                if (-not (Test-OADUCDnsMoveCopy -Connection $connection -DistinguishedName $copy -Guid $guid)) { continue }
                if ($isThere -and $Move.LiveSince -ge 0) { $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $copy -Target $Move.Source -State $Move.State -ChangedSince $Move.LiveSince -Back }
                Remove-OADUCLdapTree -Connection $connection -DistinguishedName $copy
            }
            # A rename that was still waiting is done by now: once more, then.
            if ($Move.Renamed -and -not (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $Move.Source)) { throw (Get-OADUCText 'the zone is no longer in its partition') }
            break
        } catch {
            $problem = $_.Exception.GetBaseException().Message
            Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "The move of $($Move.Source) is not undone (attempt $try of 3)." -ErrorRecord $_
        } finally {
            if ($connection) { $connection.Dispose() }
        }
    }
    if (-not $problem -and $Move.LiveSince -lt 0) { return }
    $connection = $null
    $Move.Left = @($Move.Source, $Move.Deleted, $Move.Temporary, $Move.Target)
    try {
        $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $Move.From
        if ($problem) { $Move.Left = @($Move.Left | Where-Object { Test-OADUCLdapEntry -Connection $connection -DistinguishedName $_ }) }
        # The copy is deleted on the others too now, rather than at the next replication.
        else { $null = Send-OADUCDnsRemoval -Directory $Directory -Connection $connection -From $Move.From -Container $Move.Container -Partition $Move.Partition -Zone $Move.Source -ZonePartition $Move.ZonePartition }
    } catch { Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "What is left of the move of $($Move.Source) is not known." -ErrorRecord $_ }
    finally { if ($connection) { $connection.Dispose() } }
    if ($problem) { Get-OADUCText 'What was done could not be undone ({0}). The zone and its copy are under these names: {1}. Keep one of them: the DNS servers do not answer from a name that starts with "..".' $problem ($Move.Left -join ' ; ') }
}

# A zone of a domain of Samba moved to another partition over LDAP. $IgnoreReplicationError: also
# when a domain controller did not send its changes, or did not get the copy. What the user must
# know is left in $Directory.DnsNotes, what the audit log says of it in $Directory.DnsZoneAudit.
function Move-OADUCLdapDnsZone {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [OADUCDnsZone]$Zone,
        [Parameter(Mandatory)] [ValidateSet('Domain', 'Forest', 'Legacy')] [string]$Partition,
        [switch]$IgnoreReplicationError
    )

    $what = "The zone $($Zone.Name)"
    $notes = [System.Collections.Generic.List[string]]::new()
    $source = $Zone.DistinguishedName
    # What each node of the copy was given, its GUID, whether the account may set an owner.
    $state = @{ KeepOwner = $true }
    # How far it is: nothing written, a copy made (what stops it now undoes it), the zone replaced.
    $step = 'Checks'
    $move = $null
    $failure = $null
    $undone = ''
    $connection = New-OADUCDirectoryConnection -Directory $Directory
    try {
        $root = Invoke-OADUCLdapSearch -Connection $connection -SearchBase '' -Scope Base -Attribute 'rootDomainNamingContext', 'dsServiceName'
        $forest = Get-OADUCLdapValue -Entry $root -Name 'rootDomainNamingContext'
        if (-not $forest) { $forest = $Directory.Domain.DistinguishedName }
        $settings = Get-OADUCLdapValue -Entry $root -Name 'dsServiceName'
        $partitions = Get-OADUCDnsPartitionName -DomainDistinguishedName $Directory.Domain.DistinguishedName -ForestDistinguishedName $forest
        $target = Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $partitions[$Partition]
        $temporary = Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $partitions[$Partition] -Prefix '..InProgress-'
        $deleted = Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $partitions[$Zone.Partition] -Prefix '..Deleted-'
        # The heads of the naming contexts to replicate: that of the domain for CN=System.
        $contextOf = { param([string]$Name) if ($Name -eq 'Legacy') { $Directory.Domain.DistinguishedName } else { $partitions[$Name] } }
        $oldContext = & $contextOf $Zone.Partition
        $newContext = & $contextOf $Partition

        # The checks: the partition is on this domain controller, without a zone of this name, and
        # no other move is running.
        $container = [OADUCDirectory]::GetParentDistinguishedName($target)
        if (-not (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $container)) { throw "$($Directory.Server) does not have the container $($container): the zone cannot be moved there." }
        if (-not (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $source)) { throw "The zone $($Zone.Name) is no longer in $($partitions[$Zone.Partition])." }
        if (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $target) { throw "A zone $($Zone.Name) is there already, in $($partitions[$Partition])." }
        $odd = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $source -Scope OneLevel -Filter '(!(objectClass=dnsNode))' -Attribute 'name', 'objectClass')
        if ($odd.Count) { throw "The zone $($Zone.Name) has objects that are not records ($($odd[0].DistinguishedName)): it is not moved." }
        # What a move left, or the one that runs, to any partition: the copy under its temporary
        # name, the zone under that of a deleted one.
        $elsewhere = @(foreach ($name in 'Domain', 'Forest', 'Legacy') { if ($name -notin $Partition, $Zone.Partition) { Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $partitions[$name] -Prefix '..InProgress-' } })
        $leftovers = @(foreach ($old in @($temporary, $deleted) + $elsewhere) {
                # Another partition may not be on this domain controller.
                $left = try { @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $old -Scope Base -Attribute 'name', 'whenChanged' -AllowMissing)[0] } catch { if ($old -notin $elsewhere) { throw } }
                if (-not $left) { continue }
                $changed = ConvertFrom-OADUCGeneralizedTime -Value (Get-OADUCLdapValue -Entry $left -Name 'whenChanged')
                if ([datetime]::UtcNow - ([datetime]$changed).ToUniversalTime() -lt [TimeSpan]::FromMinutes(30)) { throw (Get-OADUCText 'The zone {0} is being moved, or its last move stopped less than 30 minutes ago: {1} is there. Do it again later. When no other move is running, you can also look at what it has and delete it (Remove-ADObject -Recursive).' $Zone.Name $old) }
                # The old copy may be there because it has changes the zone does not.
                if ($old -eq $deleted) { throw (Get-OADUCText 'An old copy of the zone {0} was left by its last move: {1}. Look at what it has, delete it (Remove-ADObject -Recursive), then move the zone again.' $Zone.Name $old) }
                if ($old -eq $temporary) { $old }
            })

        # The last changes of the others first: once the zone is replaced, they would be lost.
        $null = $Directory.ReadReplicationTopology()
        $problems = Receive-OADUCDnsPartition -Directory $Directory -To $settings -Partition $oldContext
        if ($problems.Count -and -not $IgnoreReplicationError) { throw (Get-OADUCText 'These domain controllers did not send their last changes: {0}. The zone is not moved: what was registered on them only would be lost. Repair their replication, or move it all the same with Move-OADUCDnsZone -IgnoreReplicationError.' (Format-OADUCDnsProblem -Problem $problems)) }
        if (-not (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $source)) { throw "The zone $($Zone.Name) is no longer in $($partitions[$Zone.Partition])." }
        if (Test-OADUCLdapEntry -Connection $connection -DistinguishedName $target) { throw "A zone $($Zone.Name) is there already, in $($partitions[$Partition])." }
        # What a move that was killed left: a copy never finished.
        foreach ($old in $leftovers) { Remove-OADUCLdapTree -Connection $connection -DistinguishedName $old }

        # The copy, under its temporary name, then compared with the zone until nothing differs.
        $move = @{ Source = $source; Deleted = $deleted; Temporary = $temporary; Target = $target; From = $settings; Container = $container; Partition = $newContext; ZonePartition = $oldContext; LiveSince = [long]-1; Renamed = $false; Left = @(); State = $state }
        $zoneEntry = @(Invoke-OADUCLdapBinarySearch -Connection $connection -SearchBase $source -Scope Base -Attribute '*', 'nTSecurityDescriptor' -SecurityMasks 'Owner,Group,Dacl')[0]
        $step = 'Copy'
        New-OADUCDnsObjectCopy -Connection $connection -Entry $zoneEntry -DistinguishedName $temporary -ObjectClass 'dnsZone' -State $state
        $state.Guid = [guid]::new([byte[]]@(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $temporary -Scope Base -Attribute 'objectGUID' -BinaryAttribute 'objectGUID')[0].Attributes['objectGUID'][0])
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $temporary -State $state
        for ($pass = 0; $pass -lt 5; $pass++) { if (-not (Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $temporary -State $state)) { break } }

        # The other domain controllers get it under this name, which nothing asks for: it may take
        # long, and the zone goes on alone meanwhile.
        $countNodes = { @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $args[0] -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'name').Count }
        $problems = Send-OADUCDnsPartition -Directory $Directory -From $settings -Partition $newContext -Zone $temporary -Count (& $countNodes $temporary)
        $refuse = { Get-OADUCText 'These domain controllers did not get the zone in its new partition: {0}. The zone is not moved: without it, they would no longer answer its names. Repair their replication, or move it all the same with Move-OADUCDnsZone -IgnoreReplicationError.' (Format-OADUCDnsProblem -Problem $problems) }
        if ($problems.Count -and -not $IgnoreReplicationError) { throw (& $refuse) }
        $connection.Dispose()
        $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $settings

        # What changed in the zone meanwhile, then the name of the zone for the copy, everywhere:
        # both zones are there, the same, for as long as this short change replicates.
        if (-not (Test-OADUCDnsMoveCopy -Connection $connection -DistinguishedName $temporary -Guid $state.Guid)) { throw (Get-OADUCText 'Another move of the zone {0} replaced the copy of this one: this one stops.' $Zone.Name) }
        $usn = Get-OADUCLdapHighestUsn -Connection $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $temporary -State $state
        $count = & $countNodes $temporary
        $move.LiveSince = Get-OADUCLdapHighestUsn -Connection $connection
        Rename-OADUCLdapZone -Connection $connection -DistinguishedName $temporary -NewDistinguishedName $target
        Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $target
        $problems = Send-OADUCDnsPartition -Directory $Directory -From $settings -Partition $newContext -Zone $target -Count $count
        if ($problems.Count) {
            if (-not $IgnoreReplicationError) { throw (& $refuse) }
            $notes.Add((Get-OADUCText 'These domain controllers do not have the zone in its new partition yet: {0}. Check their replication: until then they may not answer its names.' (Format-OADUCDnsProblem -Problem $problems)))
        }
        $connection.Dispose()
        $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $settings

        # What changed again, then the zone out of the way, then what changed last.
        $next = Get-OADUCLdapHighestUsn -Connection $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $target -State $state -ChangedSince $usn
        $usn = $next
        $move.Renamed = $true
        try { Rename-OADUCLdapZone -Connection $connection -DistinguishedName $source -NewDistinguishedName $deleted }
        catch {
            # Refused: not done. Without an answer, it may have been.
            $base = $_.Exception.GetBaseException()
            if ($base.PSObject.Properties['Response'] -and $base.Response) { $move.Renamed = $false }
            throw
        }
        Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $target
        $next = Get-OADUCLdapHighestUsn -Connection $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $deleted -Target $target -State $state -ChangedSince $usn
        $usn = $next
        $step = 'Replaced'
        $Directory.DnsZoneAudit = @{}
    } catch {
        $failure = $_
        Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "$what cannot be moved on $($Directory.Server)." -ErrorRecord $failure
    } finally {
        # Here and not in the catch, which Ctrl+C does not run.
        if ($step -ne 'Replaced') { $connection.Dispose() }
        if ($step -eq 'Copy') {
            $undone = Undo-OADUCLdapDnsZoneMove -Directory $Directory -Move $move
            if ($undone) { $Directory.DnsZoneAudit = @{ NotUndone = $move.Left -join ' ; ' } }
        }
        $Directory.DnsZones = $null
    }
    if ($failure) {
        $base = $failure.Exception.GetBaseException()
        $said = if ($base.PSObject.Properties['Response'] -and $base.Response) { Get-OADUCLdapChangeErrorMessage -ErrorRecord $failure -Change $what -Directory $Directory } else { $base.Message }
        throw "$said$(if ($undone) { " $undone" })"
    }

    # The zone is moved: what fails from here is said, not undone.
    try {
        $removal = @{ Directory = $Directory; Connection = $connection; From = $settings; Container = [OADUCDirectory]::GetParentDistinguishedName($source); Partition = $oldContext; Zone = $target; ZonePartition = $newContext }
        # First without its name: there is little to replicate, the others are ready at once.
        $late = Send-OADUCDnsRemoval @removal
        if ($late.Count) {
            # Once more: one that does not follow goes on changing the old zone.
            Start-Sleep -Seconds 5
            $connection.Dispose()
            $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $settings
            $removal.Connection = $connection
            $late = Send-OADUCDnsRemoval @removal
        }
        # What they changed in the zone until then (dynamic updates) is taken to the new one.
        $missing = Receive-OADUCDnsPartition -Directory $Directory -To $settings -Partition $oldContext
        $connection.Dispose()
        $connection = New-OADUCDnsMoveConnection -Directory $Directory -From $settings
        $removal.Connection = $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $deleted -Target $target -State $state -ChangedSince $usn
        # The old copy goes only when nothing more can come to it.
        $behind = [ordered]@{}
        foreach ($each in @($missing.GetEnumerator()) + @($late.GetEnumerator())) { $behind[$each.Key] = $each.Value }
        if ($behind.Count) { $notes.Add((Get-OADUCText 'The old copy of the zone is kept, as {0}: these domain controllers do not replicate, and may have changes the zone does not: {1}. Once they do, look at what it has, then delete it (Remove-ADObject -Recursive).' $deleted (Format-OADUCDnsProblem -Problem $behind))) }
        else {
            Remove-OADUCLdapTree -Connection $connection -DistinguishedName $deleted
            # It has no name the DNS servers answer: one that does not follow at once does later.
            $null = Send-OADUCDnsRemoval @removal
        }
        if ($late.Count) { $notes.Add((Get-OADUCText 'The zone is still in its old partition too on {0}, until they replicate.' (Format-OADUCDnsProblem -Problem $late))) }
    } catch {
        Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "The old copy of $($Zone.Name) is not deleted." -ErrorRecord $_
        $notes.Add((Get-OADUCText 'The zone is moved, but its old copy is not deleted: {0} ({1})' $deleted $_.Exception.GetBaseException().Message))
    } finally {
        $connection.Dispose()
    }
    if (-not $state.KeepOwner) { $notes.Add((Get-OADUCText 'Your account may not set the owner of an object: the records of the zone now belong to it. Their permissions are kept.')) }
    if ($Partition -eq 'Legacy') { $notes.Add((Get-OADUCText 'The DNS server of Samba answers the zones of this partition, but samba-tool dns and the DNS console of Windows do not show them.')) }
    $Directory.DnsNotes = $notes.ToArray()
    $target
}

# What the DNS server of a domain controller of Windows is asked from Windows: a cmdlet of the
# DnsServer module, with the account of the directory.
function Invoke-OADUCDnsServerCmdlet {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [string]$Name, [hashtable]$Parameter = @{})

    # Its commands run in PowerShell 7 on every Windows (-SkipEditionCheck): through the process of
    # Windows PowerShell that older ones offer instead, they do not take a CIM session.
    if (-not (Get-Module -Name DnsServer)) {
        try { Import-Module -Name DnsServer -SkipEditionCheck -ErrorAction Stop -WarningAction SilentlyContinue -Verbose:$false }
        catch { throw (Get-OADUCText 'The DNS server of Windows is managed from Windows by the DnsServer module of Microsoft, which is not on this computer. Install it as an administrator: {0} (Windows 10 and 11), or {1} (Windows Server).' "Add-WindowsCapability -Online -Name 'Rsat.Dns.Tools~~~~0.0.1.0'" 'Install-WindowsFeature RSAT-DNS-Server') }
    }
    $command = Get-Command -Name $Name -Module DnsServer -ErrorAction Stop
    $session = $null
    $given = @{ ErrorAction = 'Stop' } + $Parameter
    try {
        if ($Directory.Credential) { $session = New-CimSession -ComputerName $Directory.Server -Credential $Directory.Credential -ErrorAction Stop; $given.CimSession = $session } else { $given.ComputerName = $Directory.Server }
        & $command @given
    } finally {
        if ($session) { Remove-CimSession -CimSession $session }
    }
}

# An operation of the RPC of the DNS server of Windows from Linux; an error in words.
function Invoke-OADUCDnsServerRpc {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [hashtable]$Request)

    $answer = @(Invoke-OADUCServerRpc -Server $Directory.Server -Credential (Get-OADUCServerRpcCredential -Directory $Directory) -Request $Request)[0]
    if (-not $answer.Ok) {
        $failure = [System.InvalidOperationException]::new((Get-OADUCServerRpcErrorText -Code $answer.Code -Message $answer.Message))
        $failure.Data['Code'] = $answer.Code
        throw $failure
    }
    $answer.Result
}

# Waits until the directory says where a zone is, once the DNS server has written it: its DN in a
# partition ($Partition), or nowhere.
function Wait-OADUCLdapDnsZone {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [string]$Name, [string]$Partition, [int]$Seconds = 15)

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $Directory.DnsZones = $null
        $found = @($Directory.GetDnsZones() | Where-Object { $_.Name -eq $Name })
        if ($Partition) { $placed = @($found | Where-Object Partition -EQ $Partition); if ($placed.Count -and $found.Count -eq 1) { return $placed[0] } }
        elseif (-not $found.Count) { return }
        if ($clock.Elapsed.TotalSeconds -ge $Seconds) { return $(if ($Partition) { @($found | Where-Object Partition -EQ $Partition)[0] } else { $found[0] }) }
        Start-Sleep -Milliseconds 500
    }
}

# A zone at its new place, when the directory or the DNS server does not show it yet.
function New-OADUCDnsPlacedZone {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: an object in memory.')]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$DistinguishedName, [string]$Partition, [string]$ZoneFile)

    $placed = [OADUCDnsZone]@{ Name = $Zone.Name; DistinguishedName = $DistinguishedName; Partition = $(if ($ZoneFile) { 'File' } else { $Partition }); Kind = $Zone.Kind; IsDsIntegrated = -not $ZoneFile; ZoneFile = $ZoneFile; DnsServer = $(if ($ZoneFile) { $Directory.Server }) }
    foreach ($property in 'ZoneType', 'DynamicUpdate', 'AgingEnabled', 'NoRefreshInterval', 'RefreshInterval', 'ScavengingServers', 'WhenCreated') { $placed.$property = $Zone.$property }
    $placed
}

# Throws when a DNS server of Windows cannot put a zone in a partition that has no domain of
# reference (OADUCDnsDescriptor.ps1): it refuses it (9005) without a reason, and the zone of a file
# it could not convert is no longer in its file for it, nor in the directory. What cannot be read is
# left to the server.
function Assert-OADUCDnsReferenceDomain {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [ValidateSet('Domain', 'Forest', 'Legacy')] [string]$Partition)

    # The one of Windows 2000 is in the domain itself.
    if ($Partition -eq 'Legacy') { return }
    $contexts = $Directory.GetNamingContexts()
    if (-not $contexts.Configuration) { return }
    $domain = if ($Partition -eq 'Forest') { $contexts.RootDomain } else { $Directory.Domain.DistinguishedName }
    $name = (Get-OADUCDnsPartitionName -DomainDistinguishedName $Directory.Domain.DistinguishedName -ForestDistinguishedName $contexts.RootDomain)[$Partition]
    $connection = $null
    try {
        $connection = New-OADUCDirectoryConnection -Directory $Directory
        $entry = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase "CN=Partitions,$($contexts.Configuration)" -Scope OneLevel -Filter "(&(objectClass=crossRef)(nCName=$(ConvertTo-OADUCLdapFilterValue $name)))" -Attribute 'nCName', 'msDS-SDReferenceDomain')[0]
    } catch {
        Write-Verbose "The settings of $name are not read: $($_.Exception.GetBaseException().Message)"
        return
    } finally {
        if ($connection) { $connection.Dispose() }
    }
    if (-not $entry -or (Get-OADUCLdapValue -Entry $entry -Name 'msDS-SDReferenceDomain')) { return }
    $command = "Set-ADObject -Identity '$($entry.DistinguishedName -replace "'", "''")' -Replace @{ 'msDS-SDReferenceDomain' = '$($domain -replace "'", "''")' }"
    throw (Get-OADUCText 'Nothing is changed: the partition {0} has no domain of reference for its permissions, and a DNS server of Windows cannot put a zone there. Samba leaves it out when it makes a domain (dcdiag /test:CheckSDRefDom says it too). An enterprise administrator sets it once: {1}' $name $command)
}

# Why the DNS server of Windows refused a zone of the directory. One it does not know (9601) was made
# a moment ago, by HMAD or by another domain controller: it has not read the directory since.
function Get-OADUCDnsServerZoneError {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [System.Management.Automation.ErrorRecord]$ErrorRecord, [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone)

    # The RPC gives the code, the cmdlets of Microsoft write it in the identifier of the error (WIN32 9601).
    $isUnknown = $ErrorRecord.Exception.GetBaseException().Data['Code'] -eq 9601 -or "$($ErrorRecord.FullyQualifiedErrorId)" -match '\b9601\b'
    if (-not $isUnknown -or -not $Zone.IsDsIntegrated) { return $ErrorRecord }
    Get-OADUCText 'The DNS server of {0} does not have the zone {1} yet: it reads the directory again every 3 minutes by default. Nothing is changed: try again in a moment.' $Directory.Server $Zone.Name
}

# A zone of a domain of Windows moved to another partition by its DNS server. Once the server has
# accepted it, the zone is moved: what cannot be checked then is said, it is not an error.
function Move-OADUCDnsServerZone {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [Parameter(Mandatory)] [ValidateSet('Domain', 'Forest', 'Legacy')] [string]$Partition)

    $places = Get-OADUCDnsPartitionName -DomainDistinguishedName $Directory.Domain.DistinguishedName -ForestDistinguishedName $Directory.GetNamingContexts().RootDomain
    Assert-OADUCDnsReferenceDomain -Directory $Directory -Partition $Partition
    try {
        if ($IsWindows) {
            $cmdlet = switch ($Zone.ZoneType) { 'Stub' { 'Set-DnsServerStubZone' } 'Forwarder' { 'Set-DnsServerConditionalForwarderZone' } default { 'Set-DnsServerPrimaryZone' } }
            $null = Invoke-OADUCDnsServerCmdlet -Directory $Directory -Name $cmdlet -Parameter @{ Name = $Zone.Name; ReplicationScope = $Partition; Confirm = $false }
        } else {
            $domain = $Directory.DomainName
            $forest = ConvertTo-OADUCDomainName -DistinguishedName $Directory.GetNamingContexts().RootDomain
            # The names of a partition: its DNS name, or its DN; the one of Windows 2000
            # (CN=MicrosoftDNS,CN=System) has none, and is asked without a name. A name the server does
            # not know is refused (9901), and changes nothing: the next one is tried.
            $names = @(if ($Partition -eq 'Legacy') { , $null } else { $(if ($Partition -eq 'Domain') { "DomainDnsZones.$domain" } else { "ForestDnsZones.$forest" }); $places[$Partition] })
            for ($i = 0; $i -lt $names.Count; $i++) {
                try { $null = Invoke-OADUCDnsServerRpc -Directory $Directory -Request @{ operation = 'move'; zone = $Zone.Name; partition = $names[$i] }; break }
                catch {
                    if ($_.Exception.GetBaseException().Data['Code'] -ne 9901 -or $i -eq $names.Count - 1) { throw }
                }
            }
        }
    } catch { throw (Get-OADUCDnsServerZoneError -ErrorRecord $_ -Directory $Directory -Zone $Zone) }
    $Directory.DnsZoneAudit = @{}
    $moved = $null
    $isRead = $false
    try { $moved = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name -Partition $Partition; $isRead = $true }
    catch { Write-OADUCLogEntry -Level Warning -Source 'DNS' -Message "The zones of $($Directory.DomainName) cannot be read again." -ErrorRecord $_ }
    $Directory.DnsNotes = [string[]]@(
        if (-not $isRead) { Get-OADUCText 'The DNS server accepted the change, but the directory cannot be read again: check where the zone {0} is.' $Zone.Name }
        elseif (-not $moved) { Get-OADUCText 'The DNS server accepted the change, but the directory does not show the zone {0} in its new partition: look at the event log of the DNS server.' $Zone.Name }
        Get-OADUCText 'The other domain controllers follow once they have replicated both partitions: you can force the replication in Active Directory Sites and Services.'
        # KB 4050194
        Get-OADUCText 'The zone is made again on the other DNS servers: those of Windows then lose the settings of its zone transfers (the servers allowed, the secondary servers). Set them again there if a secondary server uses them.'
    )
    if ($moved) { $moved.DistinguishedName } else { Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $places[$Partition] }
}

# The DNS name of a domain from its DN.
function ConvertTo-OADUCDomainName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$DistinguishedName)

    @([regex]::Matches($DistinguishedName, '(?i)(?:^|,)\s*DC=([^,]+)') | ForEach-Object { $_.Groups[1].Value }) -join '.'
}

# The zones a DNS server of Windows keeps out of Active Directory: in its files (primary,
# secondary), or in its registry (stubs, conditional forwarders); those it makes itself left out.
function Read-OADUCDnsServerFileZone {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory)

    $zones = if ($IsWindows) {
        foreach ($zone in @(Invoke-OADUCDnsServerCmdlet -Directory $Directory -Name 'Get-DnsServerZone' -Parameter @{ WarningAction = 'SilentlyContinue' })) {
            if ($zone.IsDsIntegrated -or $zone.IsAutoCreated -or $zone.ZoneName -in 'TrustAnchors', '.') { continue }
            [OADUCDnsZone]@{
                Name = $zone.ZoneName; ZoneFile = "$($zone.ZoneFile)"; ZoneType = "$($zone.ZoneType)"
                DynamicUpdate = $(if ("$($zone.DynamicUpdate)" -in 'None', 'Secure', 'NonsecureAndSecure') { "$($zone.DynamicUpdate)" } else { 'None' })
            }
        }
    } else {
        foreach ($zone in @(Invoke-OADUCDnsServerRpc -Directory $Directory -Request @{ operation = 'list' })) {
            if ($zone['name'] -in 'TrustAnchors', '.') { continue }
            [OADUCDnsZone]@{
                # A conditional forwarder has no records: the file the RPC names for it does not exist.
                Name = "$($zone['name'])"; ZoneFile = $(if ([int]$zone['type'] -ne 4) { "$($zone['file'])" } else { '' }); AgingEnabled = [bool]$zone['aging']
                ZoneType = $(switch ([int]$zone['type']) { 1 { 'Primary' } 2 { 'Secondary' } 3 { 'Stub' } 4 { 'Forwarder' } default { 'Cache' } })
                DynamicUpdate = $(switch ([int]$zone['update']) { 1 { 'NonsecureAndSecure' } 2 { 'Secure' } default { 'None' } })
                NoRefreshInterval = [int]$zone['norefresh']; RefreshInterval = [int]$zone['refresh']
            }
        }
    }
    foreach ($zone in @($zones | Sort-Object Name)) {
        $zone.IsDsIntegrated = $false
        $zone.Partition = 'File'
        $zone.Kind = Get-OADUCDnsZoneKind -Name $zone.Name
        $zone.DnsServer = $Directory.Server
        $zone
    }
}

# A zone taken out of Active Directory to a file of the DNS server ($ZoneFile), or put in one of
# its partitions ($Partition), by the DNS server of Windows.
function Convert-OADUCDnsServerZone {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$Partition, [string]$ZoneFile)

    if ($Partition) {
        $places = Get-OADUCDnsPartitionName -DomainDistinguishedName $Directory.Domain.DistinguishedName -ForestDistinguishedName $Directory.GetNamingContexts().RootDomain
        Assert-OADUCDnsReferenceDomain -Directory $Directory -Partition $Partition
    }
    try {
        if ($IsWindows) {
            $given = @{ Name = $Zone.Name; Force = $true; Confirm = $false }
            if ($ZoneFile) { $given.ZoneFile = $ZoneFile } else { $given.ReplicationScope = $Partition }
            $null = Invoke-OADUCDnsServerCmdlet -Directory $Directory -Name 'ConvertTo-DnsServerPrimaryZone' -Parameter $given
        } else {
            $request = @{ operation = 'convert'; zone = $Zone.Name }
            if ($ZoneFile) { $request.file = $ZoneFile } else { $request.partition = $Partition }
            $null = Invoke-OADUCDnsServerRpc -Directory $Directory -Request $request
        }
    } catch { throw (Get-OADUCDnsServerZoneError -ErrorRecord $_ -Directory $Directory -Zone $Zone) }
    $Directory.DnsZoneAudit = @{}
    $notes = [System.Collections.Generic.List[string]]::new()
    # Accepted: what cannot be checked is said, it is not an error.
    $converted = $null
    $isRead = $false
    $unread = { Write-OADUCLogEntry -Level Warning -Source 'DNS' -Message "The zone $($Zone.Name) cannot be read again." -ErrorRecord $args[0] }
    if ($ZoneFile) {
        $left = $null
        $isListed = $false
        try { $left = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name; $isRead = $true } catch { & $unread $_ }
        try { $converted = @(Read-OADUCDnsServerFileZone -Directory $Directory | Where-Object Name -EQ $Zone.Name)[0]; $isListed = $true } catch { & $unread $_ }
        if (-not $isRead -or -not $isListed) { $notes.Add((Get-OADUCText 'The DNS server accepted the change, but the directory cannot be read again: check where the zone {0} is.' $Zone.Name)) }
        elseif ($left) { $notes.Add((Get-OADUCText 'The DNS server accepted the change, but the zone {0} is still in Active Directory: look at the event log of the DNS server.' $Zone.Name)) }
        elseif (-not $converted) { $notes.Add((Get-OADUCText 'The zone {0} is no longer in Active Directory, but the DNS server does not list it: look at its event log and at the file {1}.' $Zone.Name $ZoneFile)) }
        if (-not $converted) { $converted = New-OADUCDnsPlacedZone -Directory $Directory -Zone $Zone -ZoneFile $ZoneFile }
        $notes.Add((Get-OADUCText 'Only {0} has the zone now, in the file {1}: the other domain controllers no longer answer it once they have replicated.' $Directory.Server $ZoneFile))
        if ($Zone.DynamicUpdate -eq 'Secure') { $notes.Add((Get-OADUCText 'Secure dynamic updates exist only for a zone stored in Active Directory: the computers no longer register their names in this one.')) }
    } else {
        try { $converted = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name -Partition $Partition; $isRead = $true } catch { & $unread $_ }
        if (-not $converted) {
            $notes.Add($(if ($isRead) { Get-OADUCText 'The DNS server accepted the change, but the directory does not show the zone {0}: look at the event log of the DNS server.' $Zone.Name } else { Get-OADUCText 'The DNS server accepted the change, but the directory cannot be read again: check where the zone {0} is.' $Zone.Name }))
            $converted = New-OADUCDnsPlacedZone -Directory $Directory -Zone $Zone -Partition $Partition -DistinguishedName (Get-OADUCDnsZoneName -Name $Zone.Name -PartitionName $places[$Partition])
        }
        if ($converted.DynamicUpdate -ne 'Secure') { $notes.Add((Get-OADUCText 'The dynamic updates of the zone are not secure: now that it is stored in Active Directory, you can choose "Secure only" in its properties.')) }
    }
    $Directory.DnsNotes = $notes.ToArray()
    $converted
}

# A zone moved ($Partition, stored in Active Directory already) or converted, by the DNS server of
# Windows or over LDAP for Samba; the zone as it is after, read again.
function Save-OADUCLdapDnsZonePlace {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$Partition, [string]$ZoneFile, [switch]$IgnoreReplicationError)

    if ($ZoneFile -or -not $Zone.IsDsIntegrated) { return (Convert-OADUCDnsServerZone -Directory $Directory -Zone $Zone -Partition $Partition -ZoneFile $ZoneFile) }
    $name = if (Test-OADUCWindowsDnsServer -Directory $Directory) { Move-OADUCDnsServerZone -Directory $Directory -Zone $Zone -Partition $Partition }
    else { Move-OADUCLdapDnsZone -Directory $Directory -Zone $Zone -Partition $Partition -IgnoreReplicationError:$IgnoreReplicationError }
    $Directory.DnsZones = $null
    $after = $null
    try { $after = @($Directory.GetDnsZones() | Where-Object DistinguishedName -EQ $name)[0] }
    catch {
        # The zone is moved: it is not an error of the move.
        Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "The zones of $($Directory.DomainName) cannot be read again." -ErrorRecord $_
        $Directory.DnsNotes = [string[]]@(@($Directory.DnsNotes) + (Get-OADUCText 'The zone is moved, but the zones cannot be read again: {0}' $_.Exception.GetBaseException().Message))
    }
    if ($after) { $after } else { New-OADUCDnsPlacedZone -Directory $Directory -Zone $Zone -Partition $Partition -DistinguishedName $name }
}

# A zone of a directory in memory moved, or converted; its records and its permissions stay.
function Move-OADUCMemoryDnsZone {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$Partition, [string]$ZoneFile)

    $stored = [System.Collections.Generic.List[OADUCDnsZone]]::new([OADUCDnsZone[]]@($Directory.GetDnsZones()))
    $files = [System.Collections.Generic.List[OADUCDnsZone]]::new([OADUCDnsZone[]]@($Directory.DnsFileZones | Where-Object { $_ }))
    $found = @(@($stored) + @($files) | Where-Object { $_.Name -eq $Zone.Name -and $_.IsDsIntegrated -eq $Zone.IsDsIntegrated })[0]
    if (-not $found) { throw "The zone $($Zone.Name) is no longer in $($Directory.DomainName)." }
    # The objects of the permissions are made again at their new place.
    if ($found.DistinguishedName -and $Directory.DnsSecurityItems) {
        $suffix = $found.DistinguishedName.ToLowerInvariant()
        foreach ($key in @($Directory.DnsSecurityItems.Keys)) { if ($key -eq $suffix -or $key.EndsWith(",$suffix")) { $Directory.DnsSecurityItems.Remove($key) } }
    }
    $null = $stored.Remove($found)
    $null = $files.Remove($found)
    if ($ZoneFile) {
        $found.IsDsIntegrated = $false; $found.Partition = 'File'; $found.ZoneFile = $ZoneFile; $found.DistinguishedName = ''; $found.DnsServer = Get-OADUCDnsPrimaryServer -Directory $Directory
        if ($found.DynamicUpdate -eq 'Secure') { $found.DynamicUpdate = 'None' }
        $files.Add($found)
    } else {
        $partitions = Get-OADUCDnsPartitionName -DomainDistinguishedName $Directory.Domain.DistinguishedName -ForestDistinguishedName $Directory.Domain.DistinguishedName
        $found.IsDsIntegrated = $true; $found.Partition = $Partition; $found.ZoneFile = ''; $found.DnsServer = ''
        $found.DistinguishedName = Get-OADUCDnsZoneName -Name $found.Name -PartitionName $partitions[$Partition]
        $stored.Add($found)
    }
    foreach ($record in @(if ($Directory.DnsRecordData) { $Directory.DnsRecordData[$found.Name] })) {
        if ($record) { $record.NodeDistinguishedName = $(if ($found.DistinguishedName) { "DC=$([OADUCDirectory]::EscapeRdnValue($record.Name)),$($found.DistinguishedName)" } else { '' }) }
    }
    $Directory.DnsZones = [OADUCDnsZone[]]@($stored | Sort-Object @{ Expression = { @('Forward', 'Reverse', 'RootHints', 'TrustAnchors').IndexOf($_.Kind) } }, Name)
    $Directory.DnsFileZones = [OADUCDnsZone[]]@($files | Sort-Object Name)
    $found
}

# Why a zone cannot be moved ($Partition) or converted ($Partition or $ZoneFile); nothing when it can.
function Test-OADUCDnsZoneStorage {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$Partition, [string]$ZoneFile, [switch]$Convert)

    if ($Zone.Kind -notin 'Forward', 'Reverse') { return (Get-OADUCText '{0} is not a zone of the DNS console: it stays where it is.' $Zone.Name) }
    # The DNS server of Windows is asked by the name of the zone: it changes the one it has loaded.
    if ($Zone.IsDsIntegrated -and $Directory -is [OADUCLdapDirectory] -and (Test-OADUCWindowsDnsServer -Directory $Directory)) {
        $same = @($Directory.GetDnsZones() | Where-Object Name -EQ $Zone.Name)
        if ($same.Count -gt 1) { return (Get-OADUCText 'The zone {0} is there in several partitions, and the DNS server of Windows has only one of them loaded: delete the one that is not used first ({1}).' $Zone.Name ($same.DistinguishedName -join ' ; ')) }
    }
    if (-not $Convert) {
        if (-not $Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is not stored in Active Directory: convert it to put it in a partition.' $Zone.Name) }
        if ($Zone.Partition -eq $Partition) { return (Get-OADUCText 'The zone {0} is in this partition already.' $Zone.Name) }
        return
    }
    if ($Directory -is [OADUCLdapDirectory] -and -not (Test-OADUCWindowsDnsServer -Directory $Directory)) {
        return (Get-OADUCText '{0} is a domain controller of Samba, whose DNS server keeps every primary zone in Active Directory: it has no zones in files, and does not convert them. Only the DNS server of Windows does. Nothing was changed.' $Directory.Server)
    }
    # A zone in a file is that of one DNS server: another one may have its secondary zone.
    if (-not $Zone.IsDsIntegrated -and $Zone.DnsServer -and $Directory -is [OADUCLdapDirectory] -and -not (Test-OADUCSameHost -Name $Zone.DnsServer -Other $Directory.Server)) {
        return (Get-OADUCText 'The zone {0} was read on the DNS server {1}, not on {2}: convert it there (-Server {1}).' $Zone.Name $Zone.DnsServer $Directory.Server)
    }
    if ($Zone.ZoneType -ne 'Primary') { return (Get-OADUCText 'The zone {0} is not a primary zone: only a primary zone is converted.' $Zone.Name) }
    if ($ZoneFile) {
        if (-not $Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is not stored in Active Directory already.' $Zone.Name) }
        if ($ZoneFile -match '[\\/:*?"<>|]' -or $ZoneFile.Trim('. ') -eq '' -or $ZoneFile.Length -gt 255) { return (Get-OADUCText '"{0}" is not a name of a file: a name without a folder, such as {1}.dns. The DNS server keeps it in its own folder (%SystemRoot%\System32\dns).' $ZoneFile $Zone.Name) }
    } elseif ($Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is stored in Active Directory already: move it to change its partition.' $Zone.Name) }
}

# Two names of a computer are those of the same one: a short name is that of its DNS name.
function Test-OADUCSameHost {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowEmptyString()] [string]$Name, [AllowEmptyString()] [string]$Other)

    $first, $second = $Name, $Other | ForEach-Object { $_.TrimEnd('.') }
    if (-not $first.Contains('.') -or -not $second.Contains('.')) { $first, $second = $first, $second | ForEach-Object { @($_ -split '\.')[0] } }
    [string]::Equals($first, $second, [System.StringComparison]::OrdinalIgnoreCase)
}

# The zone a command converts: one of Active Directory, or, with -File, one the DNS server keeps in
# a file (a zone of Active Directory all the same when no file has it, for its own error). A name
# that two zones have is refused.
function Resolve-OADUCDnsStoredZone {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [object]$Zone, [switch]$File)

    if ($Zone -is [OADUCDnsZone]) { return $Zone }
    $name = "$Zone".Trim().TrimEnd('.')
    if ($File) {
        $found = @($Directory.ReadDnsFileZones() | Where-Object { [string]::Equals($_.Name, $name, [System.StringComparison]::OrdinalIgnoreCase) })[0]
        if ($found) { return $found }
    }
    # Two zones of this name, in two partitions: which one is to be said.
    $same = @($Directory.GetDnsZones() | Where-Object { [string]::Equals($_.Name, $name, [System.StringComparison]::OrdinalIgnoreCase) })
    if ($same.Count -gt 1) { throw (Get-OADUCText 'The zone {0} is there in several partitions: give the distinguished name of the one to change ({1}).' $name ($same.DistinguishedName -join ' ; ')) }
    Resolve-OADUCDnsZone -Directory $Directory -Zone $Zone
}
