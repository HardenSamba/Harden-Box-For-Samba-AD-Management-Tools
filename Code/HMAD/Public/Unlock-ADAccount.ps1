function Unlock-ADAccount {
    <#
    .SYNOPSIS
        Unlocks an account, as the command of the same name of the ActiveDirectory module.

    .DESCRIPTION
        Unlocks an account the wrong passwords locked out. The change is written to the audit log of
        HMAD.

    .PARAMETER Identity
        The account: a distinguished name, a GUID, a SID or an account name (sAMAccountName; that of
        a computer ends with $), or an object another command returned.

    .PARAMETER PassThru
        Returns the object. By default the command returns nothing.

    .PARAMETER Partition
        Distinguished name of the naming context where -Identity is looked for when it is not a
        distinguished name. By default, the domain.

    .PARAMETER Server
        Domain controller to work with, by its DNS name (dc1.example.com, dc1.example.com:636), or
        the name of its domain. By default, the domain controller HMAD finds for this computer.

    .PARAMETER Credential
        Account to connect with. By default, the one of the session (Kerberos). Outside Windows its
        password goes over LDAPS, which this parameter turns on.

    .PARAMETER AuthType
        Negotiate (or 0, the default: Kerberos first), or Basic (or 1: the password of -Credential,
        over LDAPS).

    .EXAMPLE
        Unlock-ADAccount -Identity jdoe

        Unlocks a user.

    .EXAMPLE
        Search-ADAccount -LockedOut | Unlock-ADAccount

        Unlocks every account locked out.

    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/unlock-adaccount.md

    .LINK
        Unlock-OADUCAccount

    .LINK
        Search-ADAccount
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Microsoft.ActiveDirectory.Management.ADAccount')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [object]$Identity,

        [switch]$PassThru,

        [string]$Partition,

        [string]$Server,

        [System.Management.Automation.Credential()]
        [pscredential]$Credential,

        [ValidateSet('Negotiate', 'Basic', '0', '1')]
        [string]$AuthType
    )

    process {
        Use-HMADActiveDirectoryCallerPreference -Cmdlet $PSCmdlet
        $target = Resolve-HMADActiveDirectoryTarget -Cmdlet $PSCmdlet -BoundParameters $PSBoundParameters -Identity $Identity -Type Account
        if ($target -and $PSCmdlet.ShouldProcess($target.DistinguishedName, 'Unlock')) { Invoke-HMADActiveDirectoryCommand -Cmdlet $PSCmdlet -Target $target -Command {
                param($Locked)
                # OADUC unlocks the users: a computer by its attribute.
                if ($Locked.Entry.GetText('objectClass') -contains 'computer') { Set-OADUCObject -Identity $Locked.DistinguishedName -Replace @{ lockoutTime = '0' } -Directory $Locked.Directory -Confirm:$false -ErrorAction Stop }
                else { Unlock-OADUCAccount -Identity $Locked.DistinguishedName -Directory $Locked.Directory -Confirm:$false -ErrorAction Stop }
            } -PassThru:$PassThru }
    }
}
