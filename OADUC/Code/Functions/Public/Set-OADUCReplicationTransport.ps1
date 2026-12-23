function Set-OADUCReplicationTransport {
    <#
    .SYNOPSIS
        Changes an inter-site transport: whether it bridges all its site links, whether it ignores
        the schedules.
    .DESCRIPTION
        What is given is written, the rest kept, in the options of the transport (IP or SMTP):
        -BridgeAllSiteLinks $false lets the site link bridges say which site links are bridged (for
        a network that is not fully routed); -IgnoreSchedules $true makes its site links replicate
        at any time, whatever their schedule.

        The change is asked first to the add-ons, then written to the audit log
        (SetReplicationTransport). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition.
    .PARAMETER Identity
        The inter-site transport (IP or SMTP): its name, its distinguished name, or one of
        Get-OADUCReplicationTransport, piped.
    .PARAMETER BridgeAllSiteLinks
        All its site links bridged, on or off.
    .PARAMETER IgnoreSchedules
        The schedules of its site links ignored, on or off.
    .PARAMETER PassThru
        Gives the object changed, read again.
    .PARAMETER Directory
        The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.
    .PARAMETER Server
        Domain controller to read the forest from and write to: its DNS name. By default, the
        domain of the computer.
    .PARAMETER Credential
        Account to write with, instead of the current identity (Kerberos).
    .PARAMETER UseSsl
        LDAPS (port 636): the certificate of the server must be trusted by the system.
    .EXAMPLE
        Set-OADUCReplicationTransport -Identity IP -BridgeAllSiteLinks $false
    .OUTPUTS
        OADUCReplicationTransport
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/set-oaducreplicationtransport.md
    .LINK
        Get-OADUCReplicationTransport
    .LINK
        New-OADUCReplicationSiteLinkBridge
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationTransport])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Identity,

        [bool]$BridgeAllSiteLinks,

        [bool]$IgnoreSchedules,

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
            $topology = $Directory.ReadReplicationTopology()
            $setting = @{}
            foreach ($key in 'BridgeAllSiteLinks', 'IgnoreSchedules') { if ($PSBoundParameters.ContainsKey($key)) { $setting[$key] = $PSBoundParameters[$key] } }
            $what = 'Change the inter-site transport'
            $plan = Get-OADUCSetReplicationTransportPlan -Transport (Resolve-OADUCReplicationItem -Topology $topology -Kind Transport -Identity $Identity) -Setting $setting
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) {
                Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan
                if ($PassThru) { Resolve-OADUCReplicationItem -Topology $Directory.GetReplicationTopology() -Kind Transport -Identity (Get-OADUCReplicationPlanResult -Plan $plan) }
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCSetReplicationTransport', 'WriteError', $null))
        }
    }
}
