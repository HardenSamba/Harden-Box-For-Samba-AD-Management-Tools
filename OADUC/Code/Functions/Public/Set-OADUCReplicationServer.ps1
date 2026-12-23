function Set-OADUCReplicationServer {
    <#
    .SYNOPSIS
        Changes a server of a site: its description, whether it is a global catalog, the transports
        it is a preferred bridgehead server for.
    .DESCRIPTION
        What is given is written, the rest kept: the description of the server, the global catalog
        (the option of its NTDS Settings: the domain controller then holds a partial copy of every
        domain of the forest, or gives it up), the inter-site transports it is a preferred
        bridgehead server for (none: the KCC chooses).

        The change is asked first to the add-ons, then written to the audit log
        (SetReplicationServer). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition. -Confirm is asked by default:
        a domain controller that becomes a global catalog replicates every domain of the forest.
    .PARAMETER Identity
        The server: its name, its distinguished name, or one of Get-OADUCReplicationServer, piped.
    .PARAMETER Description
        Its description; empty to clear it.
    .PARAMETER GlobalCatalog
        A global catalog, or no longer.
    .PARAMETER BridgeheadTransport
        The transports it is a preferred bridgehead server for: IP, SMTP; none (@()) to let the KCC
        choose.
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
        Set-OADUCReplicationServer -Identity DC02 -GlobalCatalog $true
    .EXAMPLE
        Set-OADUCReplicationServer -Identity DC01 -BridgeheadTransport IP
    .OUTPUTS
        OADUCReplicationServer
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/set-oaducreplicationserver.md
    .LINK
        Get-OADUCReplicationServer
    .LINK
        Move-OADUCReplicationServer
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Domain')]
    [OutputType([OADUCReplicationServer])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Identity,

        [string]$Description,

        [bool]$GlobalCatalog,

        [AllowEmptyCollection()]
        [string[]]$BridgeheadTransport,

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
            foreach ($key in 'Description', 'GlobalCatalog', 'BridgeheadTransport') { if ($PSBoundParameters.ContainsKey($key)) { $setting[$key] = $PSBoundParameters[$key] } }
            $what = 'Change the server'
            $plan = Get-OADUCSetReplicationServerPlan -Topology $topology -Server (Resolve-OADUCReplicationItem -Topology $topology -Kind Server -Identity $Identity) -Setting $setting
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) {
                Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan
                if ($PassThru) { Resolve-OADUCReplicationItem -Topology $Directory.GetReplicationTopology() -Kind Server -Identity (Get-OADUCReplicationPlanResult -Plan $plan) }
            }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCSetReplicationServer', 'WriteError', $null))
        }
    }
}
