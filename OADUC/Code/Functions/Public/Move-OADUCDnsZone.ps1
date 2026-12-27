function Move-OADUCDnsZone {
    <#
    .SYNOPSIS
        Moves a DNS zone stored in Active Directory to another partition, as the replication scope
        of its properties in the DNS Manager does.
    .DESCRIPTION
        A zone stored in Active Directory is in one of three partitions, which say what domain
        controllers have it: DomainDnsZones (-Partition Domain: every DNS server of the domain),
        ForestDnsZones (-Partition Forest: every one of the forest), or CN=MicrosoftDNS,CN=System of
        the domain (-Partition Legacy: every domain controller of the domain, as Windows 2000). The
        zone goes there with its records, its properties and its permissions.

        With a domain controller of Windows, its DNS server moves the zone: HMAD asks it with
        Set-DnsServerPrimaryZone -ReplicationScope from Windows (the DnsServer module must be
        there), and with the same operation of its RPC from Linux (python3-samba).

        With a domain controller of Samba, whose DNS server cannot do it, HMAD does it over LDAP:
        the zone is copied to its new partition and checked, the other domain controllers replicate
        the copy, then the zone is deleted from its old partition, and the domain controllers
        replicate that too. A step that fails before the zone is replaced is undone. A domain
        controller may not answer the names of the zone for a moment, about a second for a large
        one, while the copy takes its place. The account must be able to replicate the partitions
        (Domain Admins; Enterprise Admins for ForestDnsZones).

        The zone of the domain and _msdcs of the forest are what the domain needs to work: they are
        moved only with -Force. The run is asked first to the add-ons, then written to the audit log
        (MoveDnsZone). -WhatIf says what would be moved; -Confirm is asked by default.
    .PARAMETER Zone
        The zone: its name, or a zone of Get-OADUCDnsZone, piped.
    .PARAMETER Partition
        Where the zone goes: Domain, Forest or Legacy.
    .PARAMETER Force
        The zone of the domain or _msdcs of the forest moved all the same. With Samba, also a zone
        that a domain controller could not replicate in its new partition: that one no longer
        answers its names until it replicates.
    .PARAMETER PassThru
        Returns the zone as it is after.
    .PARAMETER Directory
        The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.
    .PARAMETER Server
        Domain controller to read the domain from and write to: its DNS name. By default, the
        domain of the computer.
    .PARAMETER Credential
        Account to read the domain with, instead of the current identity (Kerberos).
    .PARAMETER UseSsl
        LDAPS (port 636): the certificate of the server must be trusted by the system.
    .EXAMPLE
        Move-OADUCDnsZone -Zone apps.corp.contoso.com -Partition Forest
    .EXAMPLE
        Get-OADUCDnsZone | Where-Object Partition -eq Legacy | Move-OADUCDnsZone -Partition Domain -WhatIf
    .INPUTS
        OADUCDnsZone
    .OUTPUTS
        OADUCDnsZone, with -PassThru
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/move-oaducdnszone.md
    .LINK
        Convert-OADUCDnsZone
    .LINK
        Get-OADUCDnsZone
    .LINK
        Sync-OADUCReplication
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCDnsZone])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Zone,

        [Parameter(Mandatory, Position = 1)]
        [Alias('ReplicationScope')]
        [ValidateSet('Domain', 'Forest', 'Legacy')]
        [string]$Partition,

        [switch]$Force,

        [switch]$PassThru,

        [Parameter(Mandatory, ParameterSetName = 'Directory')]
        [OADUCDirectory]$Directory,

        [Parameter(ParameterSetName = 'Domain')]
        [string]$Server,

        [Parameter(ParameterSetName = 'Domain')]
        [pscredential]$Credential,

        [Parameter(ParameterSetName = 'Domain')]
        [switch]$UseSsl
    )

    begin { $Directory = Resolve-OADUCCommandDirectory -Directory $Directory -BoundParameters $PSBoundParameters }
    process {
        try {
            $found = Resolve-OADUCDnsZone -Directory $Directory -Zone $Zone
            $why = Test-OADUCDnsZoneStorage -Directory $Directory -Zone $found -Partition $Partition
            if ($why) { throw $why }
            if (-not $Force -and (Test-OADUCDnsCriticalZone -Directory $Directory -Zone $found)) { throw (Get-OADUCText 'The zone {0} is what the domain needs to work: it is moved only with -Force.' $found.Name) }
            if ($PSCmdlet.ShouldProcess($found.Name, "Move the DNS zone from the partition $($found.Partition) to the partition $Partition")) {
                $moved = $Directory.MoveDnsZone($found, $Partition, [bool]$Force, [bool]$Force)
                foreach ($note in $Directory.DnsNotes) { Write-Warning $note }
                if ($PassThru) { $moved }
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCMoveDnsZone', 'WriteError', $Zone))
        }
    }
}
