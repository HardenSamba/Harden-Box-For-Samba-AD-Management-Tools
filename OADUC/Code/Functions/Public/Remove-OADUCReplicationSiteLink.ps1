function Remove-OADUCReplicationSiteLink {
    <#
    .SYNOPSIS
        Deletes a site link.
    .DESCRIPTION
        The site link is taken out of its bridges, then deleted: its sites no longer replicate
        through it (a site in no site link no longer replicates with the others).

        The change is asked first to the add-ons, then written to the audit log
        (RemoveReplicationSiteLink). -WhatIf says what would be done. It reaches the other domain
        controllers by the replication of the configuration partition. -Confirm is asked by default.
    .PARAMETER Identity
        The site link: its name, its distinguished name, or one of Get-OADUCReplicationSiteLink,
        piped.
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
        Remove-OADUCReplicationSiteLink -Identity Paris-Lyon -Confirm:$false
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands/remove-oaducreplicationsitelink.md
    .LINK
        New-OADUCReplicationSiteLink
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Domain')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Identity,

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
            $what = 'Delete the site link, out of its bridges'
            $plan = Get-OADUCRemoveReplicationSiteLinkPlan -Topology $topology -SiteLink (Resolve-OADUCReplicationItem -Topology $topology -Kind SiteLink -Identity $Identity)
            if ($PSCmdlet.ShouldProcess($plan.ObjectName, $what)) { Invoke-OADUCReplicationPlan -Directory $Directory -Plan $plan }
        } catch {
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($_.Exception.GetBaseException().Message, $_.Exception), 'OADUCRemoveReplicationSiteLink', 'WriteError', $null))
        }
    }
}
