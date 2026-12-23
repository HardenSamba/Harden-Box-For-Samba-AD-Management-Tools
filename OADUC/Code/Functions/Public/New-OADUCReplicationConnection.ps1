function New-OADUCReplicationConnection {
    <#
    .SYNOPSIS
        Creates a connection by hand: a domain controller replicates from another one.
    .DESCRIPTION
        The connection is created in the NTDS Settings of the domain controller that replicates,
        from the NTDS Settings of the other one; by the transport IP when they are in different
        sites. The KCC leaves it as it is (made by hand). Enabled, replicating once per hour by
        default (UTC), named as the server it replicates from.

        The change is asked first to the add-ons, then written to the audit log
        (NewReplicationConnection). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition.
    .PARAMETER ReplicatingServer
        The domain controller that replicates.
    .PARAMETER FromServer
        The domain controller it replicates from.
    .PARAMETER Name
        The name of the connection; that of -FromServer by default.
    .PARAMETER Enabled
        Enabled (by default), or not.
    .PARAMETER Schedule
        When it replicates, in UTC: an OADUCReplicationSchedule (from Get-OADUCReplicationSiteLink,
        changed with SetHour), a number of 0 to 15 for every hour (the quarters that replicate), or
        a hashtable as the sample describes them: @{ default = 15; hours = @(@{ days = 1..5; from =
        7; to = 17; value = 0 }) }. Once per hour by default.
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
        New-OADUCReplicationConnection -ReplicatingServer DC02 -FromServer DC01 -Schedule 15
    .OUTPUTS
        OADUCReplicationConnection
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/new-oaducreplicationconnection.md
    .LINK
        Get-OADUCReplicationConnection
    .LINK
        Set-OADUCReplicationConnection
    .LINK
        Remove-OADUCReplicationConnection
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationConnection])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [Alias('DomainController')]
        [string]$ReplicatingServer,

        [Parameter(Mandatory, Position = 1)]
        [string]$FromServer,

        [string]$Name,

        [bool]$Enabled = $true,

        [object]$Schedule,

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
            $what = "Create the connection from $FromServer"
            $plan = Get-OADUCNewReplicationConnectionPlan -Topology $topology -Server $ReplicatingServer -FromServer $FromServer -Name $Name -Setting @{ Enabled = $Enabled; Schedule = $Schedule; Description = $Description }
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) {
                Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan
                Resolve-OADUCReplicationItem -Topology $Directory.GetReplicationTopology() -Kind Connection -Identity (Get-OADUCReplicationPlanResult -Plan $plan)
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCNewReplicationConnection', 'WriteError', $null))
        }
    }
}
