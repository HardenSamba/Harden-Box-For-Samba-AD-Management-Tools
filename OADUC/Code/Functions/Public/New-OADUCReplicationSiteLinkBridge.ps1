function New-OADUCReplicationSiteLinkBridge {
    <#
    .SYNOPSIS
        Creates a site link bridge between site links of a transport.
    .DESCRIPTION
        The bridge is created in its inter-site transport (IP by default) with two of its site links
        at least: the sites of its site links replicate through them, the costs added, when the
        transport does not bridge all its site links already (Set-OADUCReplicationTransport
        -BridgeAllSiteLinks $false).

        The change is asked first to the add-ons, then written to the audit log
        (NewReplicationSiteLinkBridge). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition.
    .PARAMETER Name
        The name of the bridge.
    .PARAMETER SiteLink
        Its site links, two at least, of its transport, by name.
    .PARAMETER Transport
        Its inter-site transport: IP (by default) or SMTP.
    .PARAMETER Description
        Its description.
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
        New-OADUCReplicationSiteLinkBridge -Name Paris-Lyon -SiteLink DEFAULTIPSITELINK, Datacenter-Lyon
    .OUTPUTS
        OADUCReplicationSiteLinkBridge
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/new-oaducreplicationsitelinkbridge.md
    .LINK
        Get-OADUCReplicationSiteLinkBridge
    .LINK
        Set-OADUCReplicationSiteLinkBridge
    .LINK
        Remove-OADUCReplicationSiteLinkBridge
    .LINK
        Set-OADUCReplicationTransport
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSiteLinkBridge])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,

        [Parameter(Mandatory, Position = 1)]
        [string[]]$SiteLink,

        [ValidateSet('IP', 'SMTP')]
        [string]$Transport = 'IP',

        [string]$Description,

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
            $what = 'Create the site link bridge'
            $plan = Get-OADUCNewReplicationSiteLinkBridgePlan -Topology $topology -Name $Name -Transport $Transport -SiteLink $SiteLink -Description $Description
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) {
                Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan
                Resolve-OADUCReplicationItem -Topology $Directory.GetReplicationTopology() -Kind SiteLinkBridge -Identity (Get-OADUCReplicationPlanResult -Plan $plan)
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCNewReplicationSiteLinkBridge', 'WriteError', $null))
        }
    }
}
