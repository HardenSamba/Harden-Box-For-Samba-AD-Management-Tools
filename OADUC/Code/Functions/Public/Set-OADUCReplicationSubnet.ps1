function Set-OADUCReplicationSubnet {
    <#
    .SYNOPSIS
        Changes a subnet of the forest: its site, description, location.
    .DESCRIPTION
        What is given is written, the rest kept: the site of the subnet (an empty name: in no site),
        its description, its location.

        The change is asked first to the add-ons, then written to the audit log
        (SetReplicationSubnet). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition.
    .PARAMETER Identity
        The subnet: its name, its distinguished name, or one of Get-OADUCReplicationSubnet, piped.
    .PARAMETER Site
        Its site; an empty name to leave it in no site.
    .PARAMETER Description
        Its description; empty to clear it.
    .PARAMETER Location
        Its location; empty to clear it.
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
        Set-OADUCReplicationSubnet -Identity 10.0.9.0/24 -Site Paris
    .EXAMPLE
        Get-OADUCReplicationSubnet -Site Lyon | Set-OADUCReplicationSubnet -Location FR/Lyon
    .OUTPUTS
        OADUCReplicationSubnet
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/set-oaducreplicationsubnet.md
    .LINK
        Get-OADUCReplicationSubnet
    .LINK
        New-OADUCReplicationSubnet
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationSubnet])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Identity,

        [AllowEmptyString()]
        [string]$Site,

        [string]$Description,

        [string]$Location,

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
            foreach ($key in 'Site', 'Description', 'Location') { if ($PSBoundParameters.ContainsKey($key)) { $setting[$key] = $PSBoundParameters[$key] } }
            $what = 'Change the subnet'
            $plan = Get-OADUCSetReplicationSubnetPlan -Topology $topology -Subnet (Resolve-OADUCReplicationItem -Topology $topology -Kind Subnet -Identity $Identity) -Setting $setting
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) {
                Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan
                if ($PassThru) { Resolve-OADUCReplicationItem -Topology $Directory.GetReplicationTopology() -Kind Subnet -Identity (Get-OADUCReplicationPlanResult -Plan $plan) }
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCSetReplicationSubnet', 'WriteError', $null))
        }
    }
}
