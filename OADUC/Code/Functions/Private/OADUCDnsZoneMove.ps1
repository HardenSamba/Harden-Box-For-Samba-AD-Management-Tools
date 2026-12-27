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
    against the zone, renamed; then the zone itself renamed (..Deleted-<zone>) and deleted. Two
    steps are added, because two partitions replicate apart from each other: the other domain
    controllers get the copy before the zone is deleted, so that none is ever without it (_msdcs is
    how they find each other); and their DNS servers are made to load their zones again. Samba keeps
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
# -ChangedSince, those changed since this change number. How many were written.
function Update-OADUCDnsZoneCopy {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)] $Connection,
        [Parameter(Mandatory)] [string]$Source,
        [Parameter(Mandatory)] [string]$Target,
        [Parameter(Mandatory)] [hashtable]$State,
        [long]$ChangedSince = -1
    )

    $filter = if ($ChangedSince -ge 0) { "(&(objectClass=dnsNode)(uSNChanged>=$($ChangedSince + 1)))" } else { '(objectClass=dnsNode)' }
    $written = 0
    $there = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($ChangedSince -lt 0) {
        foreach ($entry in @(Invoke-OADUCLdapBinarySearch -Connection $Connection -SearchBase $Target -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'dnsRecord', 'dNSTombstoned')) {
            $there[$entry.DistinguishedName.Substring(0, $entry.DistinguishedName.Length - $Target.Length - 1)] = Get-OADUCDnsNodeSignature -Value $entry.Values
        }
    }
    foreach ($entry in @(Invoke-OADUCLdapBinarySearch -Connection $Connection -SearchBase $Source -Scope OneLevel -Filter $filter -Attribute '*', 'nTSecurityDescriptor' -SecurityMasks 'Owner,Group,Dacl')) {
        # The name of the node, as its DN escapes it.
        $rdn = $entry.DistinguishedName.Substring(0, $entry.DistinguishedName.Length - $Source.Length - 1)
        $copy = "$rdn,$Target"
        $wanted = Get-OADUCDnsNodeSignature -Value $entry.Values
        $current = $null
        if ($ChangedSince -lt 0) { if (-not $there.TryGetValue($rdn, [ref]$current)) { $current = $null } else { $null = $there.Remove($rdn) } }
        else {
            $found = @(Invoke-OADUCLdapSearch -Connection $Connection -SearchBase $copy -Scope Base -Attribute 'dnsRecord', 'dNSTombstoned' -BinaryAttribute 'dnsRecord', 'dNSTombstoned' -AllowMissing)[0]
            if ($found) { $current = Get-OADUCDnsNodeSignature -Value @{ dnsRecord = @($found.Attributes['dnsRecord']); dNSTombstoned = $(if ($found.Attributes['dNSTombstoned']) { @($found.Attributes['dNSTombstoned']) }) } }
        }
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

# An object renamed in its container ($Rdn: DC=<name>, escaped).
function Rename-OADUCLdapZone {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] $Connection, [Parameter(Mandatory)] [string]$DistinguishedName, [Parameter(Mandatory)] [string]$NewDistinguishedName)

    $parent = [OADUCDirectory]::GetParentDistinguishedName($NewDistinguishedName)
    $request = [System.DirectoryServices.Protocols.ModifyDNRequest]::new($DistinguishedName, $parent, $NewDistinguishedName.Substring(0, $NewDistinguishedName.Length - $parent.Length - 1))
    $request.DeleteOldRdn = $true
    [void]$Connection.SendRequest($request)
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

# Pushes a naming context from the domain controller of the change ($From: the DN of its NTDS
# Settings) to every other one that has it, then checks that each has the zone $Zone (its DN) with
# at least $Count nodes. What did not go well, by domain controller.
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
    $servers = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController })
    $source = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $From)[0]
    $others = [OADUCReplicationServer[]]@($servers | Where-Object NtdsSettingsDistinguishedName -NE $From)
    if (-not $source -or -not $others.Count) { return $problems }
    $request = [OADUCReplicationRequest[]]@(Get-OADUCReplicationRequest -Directory $Directory -Destination $others -Source $source -Partition $Partition)
    if (-not $request.Count) { return $problems }
    foreach ($result in @(Invoke-OADUCLdapReplicationSync -Directory $Directory -Request $request)) {
        if ($result.Status -ne 'Success') { $problems[$result.Destination] = $result.Message; continue }
        if (-not $Zone) { continue }
        $other = $null
        try {
            $hostName = @($request | Where-Object Destination -EQ $result.Destination)[0].DestinationHostName
            $other = New-OADUCLdapConnection -Server $hostName -Credential $Directory.Credential -UseSsl:$Directory.UseSsl -Port $Directory.Port
            $nodes = @(Invoke-OADUCLdapSearch -Connection $other -SearchBase $Zone -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'name' -AllowMissing).Count
            if ($nodes -lt $Count) { $problems[$result.Destination] = Get-OADUCText 'it has {0} of the {1} nodes of the zone.' $nodes $Count }
        } catch { $problems[$result.Destination] = $_.Exception.GetBaseException().Message }
        finally { if ($other) { $other.Dispose() } }
    }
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
# changed in a naming context. One that does not answer has its changes replicated later.
function Receive-OADUCDnsPartition {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [string]$To, [Parameter(Mandatory)] [string]$Partition)

    $servers = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController })
    $here = @($servers | Where-Object NtdsSettingsDistinguishedName -EQ $To)[0]
    $others = [OADUCReplicationServer[]]@($servers | Where-Object NtdsSettingsDistinguishedName -NE $To)
    if (-not $here -or -not $others.Count) { return }
    $request = [OADUCReplicationRequest[]]@(Get-OADUCReplicationRequest -Directory $Directory -Destination $here -Source $others -Partition $Partition)
    if (-not $request.Count) { return }
    foreach ($result in @(Invoke-OADUCLdapReplicationSync -Directory $Directory -Request $request)) {
        if ($result.Status -ne 'Success') { Write-OADUCLogEntry -Level Warning -Source 'LDAP' -Message "$Partition is not replicated from $($result.Source): $($result.Message)" }
    }
}

# The problems of Send-OADUCDnsPartition in one line.
function Format-OADUCDnsProblem {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Collections.IDictionary]$Problem)

    @($Problem.Keys | ForEach-Object { "$_ ($("$($Problem[$_])".TrimEnd('.')))" }) -join ', '
}

# A zone of a domain of Samba moved to another partition over LDAP. $Force: a zone the domain needs
# to work, or one that not every domain controller got, all the same. What the user must know is
# left in $Directory.DnsNotes.
function Move-OADUCLdapDnsZone {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [Parameter(Mandatory)] [ValidateSet('Domain', 'Forest', 'Legacy')] [string]$Partition, [switch]$Force)

    $what = "The zone $($Zone.Name)"
    $notes = [System.Collections.Generic.List[string]]::new()
    $connection = New-OADUCDirectoryConnection -Directory $Directory
    # What is to be undone when a step fails: the copy made so far; the zone under its other name.
    $copy = ''
    $renamed = ''
    $source = $Zone.DistinguishedName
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

        # The checks: the partition is on this domain controller, without a zone of this name, and
        # no other move is running.
        $container = [OADUCDirectory]::GetParentDistinguishedName($target)
        if (-not (Invoke-OADUCLdapSearch -Connection $connection -SearchBase $container -Scope Base -Attribute 'name' -AllowMissing)) { throw "$($Directory.Server) does not have the container $($container): the zone cannot be moved there." }
        $there = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $source -Scope Base -Attribute 'name', 'whenChanged' -AllowMissing)[0]
        if (-not $there) { throw "The zone $($Zone.Name) is no longer in $($partitions[$Zone.Partition])." }
        if (Invoke-OADUCLdapSearch -Connection $connection -SearchBase $target -Scope Base -Attribute 'name' -AllowMissing) { throw "A zone $($Zone.Name) is there already, in $($partitions[$Partition])." }
        $odd = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $source -Scope OneLevel -Filter '(!(objectClass=dnsNode))' -Attribute 'name', 'objectClass')
        if ($odd.Count) { throw "The zone $($Zone.Name) has objects that are not records ($($odd[0].DistinguishedName)): it is not moved." }
        foreach ($old in $temporary, $deleted) {
            $left = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $old -Scope Base -Attribute 'name', 'whenChanged' -AllowMissing)[0]
            if (-not $left) { continue }
            $changed = ConvertFrom-OADUCGeneralizedTime -Value (Get-OADUCLdapValue -Entry $left -Name 'whenChanged')
            if (-not $Force -and [datetime]::UtcNow - ([datetime]$changed).ToUniversalTime() -lt [TimeSpan]::FromMinutes(30)) { throw (Get-OADUCText 'The zone {0} is being moved, or its last move was stopped less than 30 minutes ago ({1} is there). Do it again later, or with -Force when no other move is running.' $Zone.Name $old) }
            # What a move that was stopped left: a copy never finished, or a zone replaced since.
            Remove-OADUCLdapTree -Connection $connection -DistinguishedName $old
        }

        # The copy, then checked against the zone until nothing differs.
        $state = @{ KeepOwner = $true }
        $zoneEntry = @(Invoke-OADUCLdapBinarySearch -Connection $connection -SearchBase $source -Scope Base -Attribute '*', 'nTSecurityDescriptor' -SecurityMasks 'Owner,Group,Dacl')[0]
        $copy = $temporary
        New-OADUCDnsObjectCopy -Connection $connection -Entry $zoneEntry -DistinguishedName $temporary -ObjectClass 'dnsZone' -State $state
        $usn = Get-OADUCLdapHighestUsn -Connection $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $temporary -State $state
        for ($pass = 0; $pass -lt 5; $pass++) {
            $next = Get-OADUCLdapHighestUsn -Connection $connection
            $differences = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $temporary -State $state
            $usn = $next
            if (-not $differences) { break }
        }
        $count = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $temporary -Scope OneLevel -Filter '(objectClass=dnsNode)' -Attribute 'name').Count

        # Both zones there, the same: the other domain controllers get the new one first.
        Rename-OADUCLdapZone -Connection $connection -DistinguishedName $temporary -NewDistinguishedName $target
        $copy = $target
        Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $target
        $null = $Directory.ReadReplicationTopology()
        $problems = Send-OADUCDnsPartition -Directory $Directory -From $settings -Partition (& $contextOf $Partition) -Zone $target -Count $count
        if ($problems.Count) {
            $said = Format-OADUCDnsProblem -Problem $problems
            if (-not $Force) { throw (Get-OADUCText 'These domain controllers did not get the zone in its new partition: {0}. The zone is not moved: without it, they would no longer answer its names. Repair their replication, or move it all the same (-Force).' $said) }
            $notes.Add((Get-OADUCText 'These domain controllers do not have the zone in its new partition yet: {0}. Check their replication: until then they may not answer its names.' $said))
        }

        # What changed in the zone meanwhile, then the zone out of the way, then what changed last.
        $next = Get-OADUCLdapHighestUsn -Connection $connection
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $source -Target $target -State $state -ChangedSince $usn
        $usn = $next
        Rename-OADUCLdapZone -Connection $connection -DistinguishedName $source -NewDistinguishedName $deleted
        $renamed = $deleted
        Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $target
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $deleted -Target $target -State $state -ChangedSince $usn
    } catch {
        $failure = $_
        Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "$what cannot be moved on $($Directory.Server)." -ErrorRecord $failure
        $undone = ''
        try {
            if ($renamed) { Rename-OADUCLdapZone -Connection $connection -DistinguishedName $renamed -NewDistinguishedName $source; Update-OADUCDnsZoneStamp -Connection $connection -DistinguishedName $source }
            if ($copy -and (Invoke-OADUCLdapSearch -Connection $connection -SearchBase $copy -Scope Base -Attribute 'name' -AllowMissing)) {
                Remove-OADUCLdapTree -Connection $connection -DistinguishedName $copy
                # Those that got the copy forget it too.
                if ($copy -eq $target) { $null = Send-OADUCDnsRemoval -Directory $Directory -Connection $connection -From $settings -Container $container -Partition (& $contextOf $Partition) -Zone $source -ZonePartition (& $contextOf $Zone.Partition) }
            }
        } catch {
            $undone = " " + (Get-OADUCText 'What was done could not be undone ({0}): look at {1} and {2}, keep one of them.' $_.Exception.GetBaseException().Message $source $copy)
            Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "The move of $($Zone.Name) is not undone." -ErrorRecord $_
        }
        $connection.Dispose()
        $Directory.DnsZones = $null
        $base = $failure.Exception.GetBaseException()
        if ($base.PSObject.Properties['Response'] -and $base.Response) { throw "$(Get-OADUCLdapChangeErrorMessage -ErrorRecord $failure -Change $what -Directory $Directory)$undone" }
        throw "$($base.Message)$undone"
    }

    # The zone is moved: what fails from here is said, not undone.
    $Directory.DnsZones = $null
    try {
        $removal = @{ Directory = $Directory; Connection = $connection; From = $settings; Container = [OADUCDirectory]::GetParentDistinguishedName($source); Partition = & $contextOf $Zone.Partition; Zone = $target; ZonePartition = & $contextOf $Partition }
        # First without its name: there is little to replicate, the others are ready at once.
        $late = Send-OADUCDnsRemoval @removal
        # What they changed in the zone until then (dynamic updates) is taken to the new one.
        Receive-OADUCDnsPartition -Directory $Directory -To $settings -Partition $removal.Partition
        $null = Update-OADUCDnsZoneCopy -Connection $connection -Source $deleted -Target $target -State $state -ChangedSince $usn
        Remove-OADUCLdapTree -Connection $connection -DistinguishedName $deleted
        foreach ($each in (Send-OADUCDnsRemoval @removal).GetEnumerator()) { $late[$each.Key] = $each.Value }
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

    if (-not (Get-Module -Name DnsServer)) {
        try { Import-Module -Name DnsServer -ErrorAction Stop -WarningAction SilentlyContinue -Verbose:$false }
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

    $answer = @(Invoke-OADUCServerRpc -Server $Directory.Server -Credential $Directory.Credential -Request $Request)[0]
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

# A zone of a domain of Windows moved to another partition by its DNS server.
function Move-OADUCDnsServerZone {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [Parameter(Mandatory)] [ValidateSet('Domain', 'Forest', 'Legacy')] [string]$Partition)

    if ($IsWindows) {
        $cmdlet = switch ($Zone.ZoneType) { 'Stub' { 'Set-DnsServerStubZone' } 'Forwarder' { 'Set-DnsServerConditionalForwarderZone' } default { 'Set-DnsServerPrimaryZone' } }
        $null = Invoke-OADUCDnsServerCmdlet -Directory $Directory -Name $cmdlet -Parameter @{ Name = $Zone.Name; ReplicationScope = $Partition; Confirm = $false }
    } else {
        $domain = $Directory.DomainName
        $forest = ConvertTo-OADUCDomainName -DistinguishedName $Directory.GetNamingContexts().RootDomain
        # The RPC names a partition by its DNS name. [MS-DNSP] does not say how it names the one of
        # Windows 2000, which is the domain itself: its DNS name, else its DN. A name the server
        # does not know is refused (9901), and changes nothing.
        $names = @(switch ($Partition) { 'Domain' { "DomainDnsZones.$domain" } 'Forest' { "ForestDnsZones.$forest" } default { $domain; $Directory.Domain.DistinguishedName } })
        for ($i = 0; $i -lt $names.Count; $i++) {
            try { $null = Invoke-OADUCDnsServerRpc -Directory $Directory -Request @{ operation = 'move'; zone = $Zone.Name; partition = $names[$i] }; break }
            catch {
                if ($_.Exception.GetBaseException().Data['Code'] -ne 9901 -or $i -eq $names.Count - 1) { throw }
            }
        }
    }
    $moved = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name -Partition $Partition
    if (-not $moved) { throw (Get-OADUCText 'The DNS server accepted the change, but the directory does not show the zone {0} in its new partition: look at the event log of the DNS server.' $Zone.Name) }
    $Directory.DnsNotes = [string[]]@(Get-OADUCText 'The other domain controllers follow once they have replicated both partitions: you can force the replication in Active Directory Sites and Services.')
    $moved.DistinguishedName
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
                Name = "$($zone['name'])"; ZoneFile = "$($zone['file'])"; AgingEnabled = [bool]$zone['aging']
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

    if ($IsWindows) {
        $given = @{ Name = $Zone.Name; Force = $true; Confirm = $false }
        if ($ZoneFile) { $given.ZoneFile = $ZoneFile } else { $given.ReplicationScope = $Partition }
        $null = Invoke-OADUCDnsServerCmdlet -Directory $Directory -Name 'ConvertTo-DnsServerPrimaryZone' -Parameter $given
    } else {
        $request = @{ operation = 'convert'; zone = $Zone.Name }
        if ($ZoneFile) { $request.file = $ZoneFile } else { $request.partition = $Partition }
        $null = Invoke-OADUCDnsServerRpc -Directory $Directory -Request $request
    }
    $notes = [System.Collections.Generic.List[string]]::new()
    if ($ZoneFile) {
        $left = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name
        if ($left) { throw (Get-OADUCText 'The DNS server accepted the change, but the zone {0} is still in Active Directory: look at the event log of the DNS server.' $Zone.Name) }
        $converted = @(Read-OADUCDnsServerFileZone -Directory $Directory | Where-Object Name -EQ $Zone.Name)[0]
        if (-not $converted) { throw (Get-OADUCText 'The zone {0} is no longer in Active Directory, but the DNS server does not list it: look at its event log and at the file {1}.' $Zone.Name $ZoneFile) }
        $notes.Add((Get-OADUCText 'Only {0} has the zone now, in the file {1}: the other domain controllers no longer answer it once they have replicated.' $Directory.Server $ZoneFile))
        if ($Zone.DynamicUpdate -eq 'Secure') { $notes.Add((Get-OADUCText 'Secure dynamic updates exist only for a zone stored in Active Directory: the computers no longer register their names in this one.')) }
    } else {
        $converted = Wait-OADUCLdapDnsZone -Directory $Directory -Name $Zone.Name -Partition $Partition
        if (-not $converted) { throw (Get-OADUCText 'The DNS server accepted the change, but the directory does not show the zone {0}: look at the event log of the DNS server.' $Zone.Name) }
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
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory, [Parameter(Mandatory)] [OADUCDnsZone]$Zone, [string]$Partition, [string]$ZoneFile, [switch]$Force)

    if ($ZoneFile -or -not $Zone.IsDsIntegrated) { return (Convert-OADUCDnsServerZone -Directory $Directory -Zone $Zone -Partition $Partition -ZoneFile $ZoneFile) }
    $name = if (Test-OADUCWindowsDnsServer -Directory $Directory) { Move-OADUCDnsServerZone -Directory $Directory -Zone $Zone -Partition $Partition }
    else { Move-OADUCLdapDnsZone -Directory $Directory -Zone $Zone -Partition $Partition -Force:$Force }
    $Directory.DnsZones = $null
    @($Directory.GetDnsZones() | Where-Object DistinguishedName -EQ $name)[0]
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
    if (-not $Convert) {
        if (-not $Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is not stored in Active Directory: convert it to put it in a partition.' $Zone.Name) }
        if ($Zone.Partition -eq $Partition) { return (Get-OADUCText 'The zone {0} is in this partition already.' $Zone.Name) }
        return
    }
    if ($Directory -is [OADUCLdapDirectory] -and -not (Test-OADUCWindowsDnsServer -Directory $Directory)) {
        return (Get-OADUCText '{0} is a domain controller of Samba, whose DNS server keeps every primary zone in Active Directory: it has no zones in files, and does not convert them. Only the DNS server of Windows does. Nothing was changed.' $Directory.Server)
    }
    if ($Zone.ZoneType -ne 'Primary') { return (Get-OADUCText 'The zone {0} is not a primary zone: only a primary zone is converted.' $Zone.Name) }
    if ($ZoneFile) {
        if (-not $Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is not stored in Active Directory already.' $Zone.Name) }
        if ($ZoneFile -match '[\\/:*?"<>|]' -or $ZoneFile.Trim('. ') -eq '' -or $ZoneFile.Length -gt 255) { return (Get-OADUCText '"{0}" is not a name of a file: a name without a folder, such as {1}.dns. The DNS server keeps it in its own folder (%SystemRoot%\System32\dns).' $ZoneFile $Zone.Name) }
    } elseif ($Zone.IsDsIntegrated) { return (Get-OADUCText 'The zone {0} is stored in Active Directory already: move it to change its partition.' $Zone.Name) }
}

# The zone a command converts: one of Active Directory, or, with -File, one the DNS server keeps in
# a file (a zone of Active Directory all the same when no file has it, for its own error).
function Resolve-OADUCDnsStoredZone {
    [CmdletBinding()]
    [OutputType([OADUCDnsZone])]
    param([Parameter(Mandatory)] [OADUCDirectory]$Directory, [Parameter(Mandatory)] [object]$Zone, [switch]$File)

    if ($File -and $Zone -isnot [OADUCDnsZone]) {
        $name = "$Zone".Trim().TrimEnd('.')
        $found = @($Directory.ReadDnsFileZones() | Where-Object { [string]::Equals($_.Name, $name, [System.StringComparison]::OrdinalIgnoreCase) })[0]
        if ($found) { return $found }
    }
    Resolve-OADUCDnsZone -Directory $Directory -Zone $Zone
}
