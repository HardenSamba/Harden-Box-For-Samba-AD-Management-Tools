# Compatibility with the ActiveDirectory module

HMAD has commands with the names of Microsoft's `ActiveDirectory` module. A script written for that
module runs with HMAD when it uses the commands below, on Windows and on Linux, against a Samba domain or
a Windows one. This page says, for each of the 151 commands of the module, whether HMAD has it, which
command of HMAD does the work, and what is different.

HMAD has 78 of them. The 73 others are in [Commands that are not written](#commands-that-are-not-written),
each with the reason.

## What is true of all the commands

- They read and write over LDAP. Active Directory Web Services are not used, so that a Samba domain
  controller answers as a Windows one does.
- The parameters have the names, the aliases, the positions and the values of Microsoft's, from its
  documentation for Windows Server 2025. A test of HMAD compares them. A parameter that HMAD accepts
  but cannot apply is an error, not a silent omission.
- The objects returned have the names of the properties and of the types of Microsoft's. They are not
  instances of its .NET classes: a script that tests `-is [Microsoft.ActiveDirectory.Management.ADUser]`
  does not work, `$user['mail']` gives nothing (write `$user.mail`), and there is no `PropertyNames`.
- An account is named by its whole sAMAccountName: `PC1$` for a computer. The commands of computers and
  of service accounts take `PC1` too.
- An object that is not found is an error that `catch` gets by the name of Microsoft's,
  `[Microsoft.ActiveDirectory.Management.ADIdentityNotFoundException]`. With
  `-ErrorAction SilentlyContinue` the command returns nothing.
- `-Filter` has the language of the module: `-eq`, `-like`, `-and`, the variables of the script. It is
  translated to an LDAP filter. An empty text after `-eq` is an error, so that the empty cell of a CSV
  file does not find every account without a value: `-eq $null` finds those. An empty `-SearchBase` is an
  error, but on a global catalog.
- `-Replace`, `-Add` and `-OtherAttributes` refuse the attributes of a password (`unicodePwd`,
  `userPassword`), whose values would be in the audit log: `Set-ADAccountPassword` sets a password. When
  a parameter and `-Replace` name the same attribute, the parameter is the one written.
- There is no `AD:` drive, and no AD LDS instance.
- Outside Windows, `-Credential` and `-AuthType Basic` go over LDAPS. Without them, the Kerberos ticket
  of the session is used.
- Each change asks as Microsoft's does (`-WhatIf`, `-Confirm`), and is written to the audit log of HMAD.
  A script run with `-WhatIf`, or that sets `$WhatIfPreference` or `$ConfirmPreference`, is obeyed.
- When Microsoft's module is loaded in the same session, the commands of HMAD come first, whatever the
  order. Write `HMAD\Get-ADUser` or `ActiveDirectory\Get-ADUser` to choose.
- With `ForEach-Object -Parallel` or `Start-ThreadJob`, import HMAD in the session first, then in the
  block.

## Commands of HMAD

### Users, groups and computers

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Get-ADUser` | `Get-OADUCObject` | Never returns the computers. In a filter, `LockedOut` is read from lockoutTime, which stays until the next logon: `Search-ADAccount -LockedOut` gives the accounts locked out now. |
| `New-ADUser` | `New-OADUCUser` | When an attribute or the password is refused, nothing is left behind; Microsoft's module leaves a disabled user. An enabled user without a password is refused, unless `-PasswordNotRequired $true`. |
| `Set-ADUser` | `Set-OADUCObject` | An empty value of a parameter empties its attribute. |
| `Remove-ADUser` | `Remove-OADUCObject` | None known. |
| `Get-ADGroup` | `Get-OADUCObject` | `-ShowMemberTimeToLive` is an error: the temporary members are not read. |
| `New-ADGroup` | `New-OADUCGroup` | When an attribute is refused, the group is deleted again. |
| `Set-ADGroup` | `Set-OADUCObject` | An empty value of a parameter empties its attribute. |
| `Remove-ADGroup` | `Remove-OADUCObject` | None known. |
| `Get-ADComputer` | `Get-OADUCObject` | The LAPS password is not returned: `Get-OADUCLapsPassword` reads it and writes it to the audit log. The addresses come from the DNS of this computer. |
| `New-ADComputer` | `New-OADUCComputer` | When an attribute is refused, the account is deleted again. |
| `Set-ADComputer` | `Set-OADUCObject` | An empty value of a parameter empties its attribute. |
| `Remove-ADComputer` | `Remove-OADUCObject` | A computer that holds other objects is refused: `Remove-ADObject -Recursive` deletes them with it. |
| `Add-ADGroupMember` | `Add-OADUCGroupMember` | `-MemberTimeToLive` is an error: a temporary member is not written. When one member is not found, none is added. |
| `Remove-ADGroupMember` | `Remove-OADUCGroupMember` | When one member is not found, none is removed. |
| `Get-ADGroupMember` | `Get-OADUCObjectProperty` | A member of another domain is not returned. |
| `Get-ADPrincipalGroupMembership` | `Get-OADUCObjectProperty` | The groups of the domain only. |
| `Add-ADPrincipalGroupMembership` | `Add-OADUCGroupMember` | When one group is not found, the account is added to none. |
| `Remove-ADPrincipalGroupMembership` | `Remove-OADUCGroupMember` | When one group is not found, the account is removed from none. |
| `Get-ADAccountAuthorizationGroup` | `Get-OADUCObject` | A group of another domain, or a well-known identity that is no object of the domain, is not returned. |

### Accounts

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Enable-ADAccount` | `Enable-OADUCAccount` | None known. |
| `Disable-ADAccount` | `Disable-OADUCAccount` | None known. |
| `Unlock-ADAccount` | `Unlock-OADUCAccount` | None known. |
| `Search-ADAccount` | `Find-OADUCObject` | An account that never logged on is inactive. Without `-DateTime` nor `-TimeSpan`, 10 days ahead for `-AccountExpiring`, 15 days back for `-AccountInactive`. |
| `Set-ADAccountPassword` | `Set-OADUCAccountPassword` | Never asks for a password: without `-NewPassword`, or without `-Reset` nor `-OldPassword`, it is an error. The password goes over an encrypted connection only. |
| `Set-ADAccountControl` | `Set-OADUCObject` | None known. |
| `Set-ADAccountExpiration` | `Set-OADUCObject` | None known. |
| `Clear-ADAccountExpiration` | `Set-OADUCObject` | None known. |

### Objects and organizational units

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Get-ADObject` | `Get-OADUCDirectoryEntry` | `-IncludeDeletedObjects` finds the deleted objects; HMAD does not restore them. |
| `New-ADObject` | `New-OADUCContact`, `New-OADUCUser`, `New-OADUCGroup`… | A user, a group and a computer get the default values of `New-ADUser`, `New-ADGroup` and `New-ADComputer`. |
| `Set-ADObject` | `Set-OADUCObject` | The names, the passwords and the schema are refused. |
| `Remove-ADObject` | `Remove-OADUCObject` | `-IncludeDeletedObjects` is an error: an object already deleted is not deleted for good. |
| `Rename-ADObject` | `Rename-OADUCObject` | None known. |
| `Move-ADObject` | `Move-OADUCObject` | `-TargetServer` is an error: an object stays in its domain. |
| `Get-ADOrganizationalUnit` | `Get-OADUCDirectory` | None known. |
| `New-ADOrganizationalUnit` | `New-OADUCOrganizationalUnit` | Protected from accidental deletion by default, as with Microsoft's module. When an attribute is refused, the unit is deleted again. |
| `Set-ADOrganizationalUnit` | `Set-OADUCObject` | An empty value of a parameter empties its attribute. |
| `Remove-ADOrganizationalUnit` | `Remove-OADUCObject` | None known. |

### Domain, forest and domain controllers

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Get-ADRootDSE` | `Get-OADUCDirectory` | The functional levels are texts. |
| `Get-ADDomain` | `Get-OADUCDirectory` | `-Current` gives the domain HMAD works with, for the computer and for the user alike. `DomainMode` is a text. |
| `Get-ADForest` | `Get-OADUCReplicationSite` | Same for `-Current`. `ForestMode` is a text. `CrossForestReferences` is always empty. |
| `Get-ADDomainController` | `Get-OADUCReplicationServer` | `-Discover` chooses among the domain controllers of the directory without asking them whether they answer; `-Service ADWS` is not checked. `-Server` and `-Credential` are accepted with `-Discover` too. |
| `Move-ADDirectoryServer` | `Move-OADUCReplicationServer` | Does nothing when the server is in the site already. |
| `Get-ADDomainControllerPasswordReplicationPolicy` | `Get-OADUCObject` | A writable domain controller is an error. `-Allowed` is the default. |
| `Get-ADOptionalFeature` | `Get-OADUCObject` | None known. |
| `Get-ADTrust` | `Get-OADUCObject` | Read from the directory; the trust is not tested. |
| `Get-ADServiceAccount` | `Get-OADUCObject` | Never the password of a group managed service account. |
| `Get-ADComputerServiceAccount` | `Get-OADUCObject` | The standalone accounts, linked to the computer. The group managed ones are not linked to a computer. |

### Password policies

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Get-ADDefaultDomainPasswordPolicy` | `Get-OADUCDefaultPasswordPolicy` | Read from the head of the domain. `-Current` gives the domain HMAD works with. |
| `Set-ADDefaultDomainPasswordPolicy` | `Set-OADUCObject` | The settings are checked together first. See [below](#the-password-policy-of-the-domain) for what a group policy does with them. |
| `Get-ADFineGrainedPasswordPolicy` | `Get-OADUCFineGrainedPasswordPolicy` | An account that may not read the policies gets nothing, and no error. |
| `New-ADFineGrainedPasswordPolicy` | `New-OADUCFineGrainedPasswordPolicy` | `ReversibleEncryptionEnabled` is false when it is not given; give it in a script that must do the same with both modules. The settings are checked together first. |
| `Set-ADFineGrainedPasswordPolicy` | `Set-OADUCFineGrainedPasswordPolicy` | The settings are checked together first. |
| `Remove-ADFineGrainedPasswordPolicy` | `Remove-OADUCFineGrainedPasswordPolicy` | None known. |
| `Get-ADFineGrainedPasswordPolicySubject` | `Get-OADUCFineGrainedPasswordPolicy` | None known. |
| `Add-ADFineGrainedPasswordPolicySubject` | `Add-OADUCFineGrainedPasswordPolicySubject` | A computer is refused. HMAD warns about a group whose members do not get the policy. |
| `Remove-ADFineGrainedPasswordPolicySubject` | `Remove-OADUCFineGrainedPasswordPolicySubject` | None known. |
| `Get-ADUserResultantPasswordPolicy` | `Get-OADUCResultantPasswordPolicy` | None known. |

### Sites and replication

| Command | HMAD command behind it | Differences |
| --- | --- | --- |
| `Get-ADReplicationSite` | `Get-OADUCReplicationSite` | Without a parameter, the site of the subnet of this computer, else that of the domain controller. Outside Windows, the schedule is the one of OADUC. |
| `New-ADReplicationSite` | `New-OADUCReplicationSite` | When a step is refused, those before it are undone. |
| `Set-ADReplicationSite` | `Set-OADUCReplicationSite` | The KCC of Samba reads some of the options only. When a step is refused, those before it are undone. |
| `Remove-ADReplicationSite` | `Remove-OADUCReplicationSite` | A site that has domain controllers is refused, and so is the last one. The site is taken out of its site links and its subnets first. |
| `Get-ADReplicationSubnet` | `Get-OADUCReplicationSubnet` | None known. |
| `New-ADReplicationSubnet` | `New-OADUCReplicationSubnet` | An address that is not the one of its network is refused before it is sent. |
| `Set-ADReplicationSubnet` | `Set-OADUCReplicationSubnet` | None known. |
| `Remove-ADReplicationSubnet` | `Remove-OADUCReplicationSubnet` | None known. |
| `Get-ADReplicationSiteLink` | `Get-OADUCReplicationSiteLink` | Outside Windows, the schedule is the one of OADUC. |
| `New-ADReplicationSiteLink` | `New-OADUCReplicationSiteLink` | A link of one site is accepted; a link without a site is refused. |
| `Set-ADReplicationSiteLink` | `Set-OADUCReplicationSiteLink` | A link of one site is accepted; a link without a site is refused. |
| `Remove-ADReplicationSiteLink` | `Remove-OADUCReplicationSiteLink` | The link is taken out of its bridges first. |
| `Get-ADReplicationSiteLinkBridge` | `Get-OADUCReplicationSiteLinkBridge` | None known. |
| `New-ADReplicationSiteLinkBridge` | `New-OADUCReplicationSiteLinkBridge` | None known. |
| `Set-ADReplicationSiteLinkBridge` | `Set-OADUCReplicationSiteLinkBridge` | None known. |
| `Remove-ADReplicationSiteLinkBridge` | `Remove-OADUCReplicationSiteLinkBridge` | None known. |
| `Get-ADReplicationConnection` | `Get-OADUCReplicationConnection` | Outside Windows, the schedule is the one of OADUC. |
| `Set-ADReplicationConnection` | `Set-OADUCReplicationConnection` | A connection of the KCC becomes one made by hand. Microsoft has no command to make or to delete one: `New-OADUCReplicationConnection` and `Remove-OADUCReplicationConnection` do. |
| `Get-ADReplicationPartnerMetadata` | `Get-OADUCReplicationConnection` | Read from the attributes repsFrom and repsTo of each domain controller, with the rights of an administrator. `IntersiteTransport` is not given, and `Writable` is false on a Samba domain controller. |
| `Get-ADReplicationUpToDatenessVectorTable` | `Get-OADUCReplicationServer` | Read from the attribute replUpToDateVector, with the rights of an administrator. The former domain controllers are in it, without a partner. |
| `Sync-ADObject` | `Sync-OADUCReplication` | A domain controller of Samba replicates the whole naming context of the object, not the object alone. `-PasswordOnly` is an error there, and Linux needs python3-samba to ask it. |

## The password policy of the domain

`Set-ADDefaultDomainPasswordPolicy` writes the attributes of the head of the domain, as Microsoft's
command does. What happens next is not the same everywhere.

- On a Windows domain, a group policy sets the same values, usually Default Domain Policy. The PDC
  emulator applies it again and puts its values back. Change the group policy too; HMAD reminds you with a
  warning.
- On a Samba domain, the head is what counts, and `samba-tool domain passwordsettings` writes the same
  attributes. A group policy changes them only when the domain controllers apply group policies
  (`apply group policies = yes` in `smb.conf`).

## Commands that are not written

*Not possible* means that LDAP cannot do it. *Not written* means that nothing in HMAD does it, or that
another command does; that command is given when there is one. In these commands `<DN>` is a distinguished
name, and `…` the end of the name of your domain.

### Service accounts

| Command | What to use instead | Why |
| --- | --- | --- |
| `New-ADServiceAccount` | Outside HMAD, on Samba: `samba-tool service-account create`. | Not written: OADUC does not make the list of those who may read the password, nor the key of the forest it is derived from. |
| `Set-ADServiceAccount` | `Set-ADObject`, with what `Get-ADServiceAccount` returns | Not written: the ordinary attributes are changed by `Set-ADObject`; who may read the password is not. |
| `Remove-ADServiceAccount` | `Remove-ADObject`, with what `Get-ADServiceAccount` returns | Not written: the command beside does it. |
| `Add-ADComputerServiceAccount` | `Set-ADObject <DN> -Add @{ 'msDS-HostServiceAccount' = <DN> }` | Not written: the command beside does it, with the distinguished names of the computer and of the account. |
| `Remove-ADComputerServiceAccount` | `Set-ADObject <DN> -Remove @{ 'msDS-HostServiceAccount' = <DN> }` | Not written: the command beside does it. |
| `Install-ADServiceAccount` | None. | Not possible: it acts on the local Windows computer (its LSA), not on the directory. |
| `Uninstall-ADServiceAccount` | None. | Not possible: same reason. |
| `Test-ADServiceAccount` | None. | Not possible: it asks the local Windows computer whether it can use the account. |
| `Reset-ADServiceAccountPassword` | None. | Not possible: it is run on the Windows computer the account is installed on. |
| `Start-ADServiceAccountMigration` | None. | Not written: the migration to a delegated managed service account needs Windows Server 2025 domain controllers, and OADUC has nothing for it. |
| `Complete-ADServiceAccountMigration` | None. | Not written: the migration to a delegated managed service account needs Windows Server 2025 domain controllers, and OADUC has nothing for it. |
| `Undo-ADServiceAccountMigration` | None. | Not written: the migration to a delegated managed service account needs Windows Server 2025 domain controllers, and OADUC has nothing for it. |
| `Reset-ADServiceAccountMigration` | None. | Not written: the migration to a delegated managed service account needs Windows Server 2025 domain controllers, and OADUC has nothing for it. |

### Domain, forest and domain controllers (not written)

| Command | What to use instead | Why |
| --- | --- | --- |
| `Set-ADDomain` | `Set-ADObject <DN>` | Not written: the attributes are those of the head of the domain (`managedBy`, `msDS-AllowedDNSSuffixes`), which the command beside changes. |
| `Set-ADForest` | `Set-ADObject (Get-ADForest).PartitionsContainer -Add @{ uPNSuffixes = … }` | Not written: the UPN suffixes are changed by the command beside. |
| `Set-ADDomainMode` | Outside HMAD, on Samba: `samba-tool domain level raise`. | Not written: the level cannot always be lowered again, and OADUC does not check the domain controllers first. |
| `Set-ADForestMode` | Outside HMAD, on Samba: `samba-tool domain level raise`. | Not written: same reason. |
| `Move-ADDirectoryServerOperationMasterRole` | Outside HMAD, on Samba: `samba-tool fsmo transfer`. | Not written: OADUC shows the roles but does not move them. `Get-ADDomain` and `Get-ADForest` say who has them. |
| `Enable-ADOptionalFeature` | None. | Not written: it cannot be undone for the recycle bin, and OADUC has nothing for it. `Get-ADOptionalFeature` says what is enabled. |
| `Disable-ADOptionalFeature` | None. | Not written: same reason. |
| `Restore-ADObject` | None. | Not written: OADUC does not restore a deleted object. `Get-ADObject -IncludeDeletedObjects` finds it. |
| `Add-ADDomainControllerPasswordReplicationPolicy` | `Set-ADObject <DN> -Add @{ 'msDS-RevealOnDemandGroup' = <DN> }` | Not written: the command beside does it on the computer account of the read-only domain controller (`msDS-NeverRevealGroup` for the denied ones). |
| `Remove-ADDomainControllerPasswordReplicationPolicy` | `Set-ADObject <DN> -Remove @{ 'msDS-RevealOnDemandGroup' = <DN> }` | Not written: same reason. |
| `Get-ADDomainControllerPasswordReplicationPolicyUsage` | None. | Not written: OADUC does not read which passwords a read-only domain controller keeps. |
| `Get-ADAccountResultantPasswordReplicationPolicy` | None. | Not written: OADUC does not compute what a read-only domain controller decides for an account. |
| `Get-ADDCCloningExcludedApplicationList` | None. | Not possible: it looks at the programs and services of the local Windows domain controller. |
| `New-ADDCCloneConfigFile` | None. | Not possible: it writes a file on the local Windows domain controller, for its virtual machine to be cloned. |

### Replication

| Command | What to use instead | Why |
| --- | --- | --- |
| `Get-ADReplicationFailure` | `Get-ADReplicationPartnerMetadata` | Not written: the directory does not keep the time of the first failure over LDAP. The command beside gives the number of failures in a row and the last error. |
| `Get-ADReplicationQueueOperation` | None. | Not written: the queue is in the memory of the domain controller, and Samba does not give it over LDAP. |
| `Get-ADReplicationAttributeMetadata` | None. | Not written: OADUC does not read replPropertyMetaData. |

### Authentication policies and silos

| Command | What to use instead | Why |
| --- | --- | --- |
| `Get-ADAuthenticationPolicy` | `Get-ADObject -SearchBase 'CN=AuthN Policy Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-AuthNPolicy)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADAuthenticationPolicySilo` | `Get-ADObject -SearchBase 'CN=AuthN Policy Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-AuthNPolicySilo)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `New-ADAuthenticationPolicy` | Outside HMAD, on Samba: `samba-tool domain auth policy`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADAuthenticationPolicy` | Outside HMAD, on Samba: `samba-tool domain auth policy`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADAuthenticationPolicy` | Outside HMAD, on Samba: `samba-tool domain auth policy`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADAuthenticationPolicySilo` | Outside HMAD, on Samba: `samba-tool domain auth silo`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADAuthenticationPolicySilo` | Outside HMAD, on Samba: `samba-tool domain auth silo`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADAuthenticationPolicySilo` | Outside HMAD, on Samba: `samba-tool domain auth silo`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Grant-ADAuthenticationPolicySiloAccess` | Outside HMAD, on Samba: `samba-tool domain auth silo`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Revoke-ADAuthenticationPolicySiloAccess` | Outside HMAD, on Samba: `samba-tool domain auth silo`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADAccountAuthenticationPolicySilo` | `Set-ADUser -AuthenticationPolicy … -AuthenticationPolicySilo …` | Not written: the parameters of `Set-ADUser` and `Set-ADComputer` do it. |
| `Show-ADAuthenticationPolicyExpression` | None. | Not possible: it opens a window of Windows to edit the conditions. |

### Claims and central access

| Command | What to use instead | Why |
| --- | --- | --- |
| `Get-ADClaimType` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-ClaimType)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADClaimTransformPolicy` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-ClaimsTransformationPolicyType)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADResourceProperty` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-ResourceProperty)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADResourcePropertyList` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-ResourcePropertyList)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADResourcePropertyValueType` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msDS-ValueType)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADCentralAccessPolicy` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msAuthz-CentralAccessPolicy)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `Get-ADCentralAccessRule` | `Get-ADObject -SearchBase 'CN=Claims Configuration,CN=Services,CN=Configuration,…' -LDAPFilter '(objectClass=msAuthz-CentralAccessRule)' -Properties *` | Not written: the command beside reads the objects, with the names of their LDAP attributes. |
| `New-ADClaimType` | Outside HMAD, on Samba: `samba-tool domain claim claim-type`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADClaimType` | Outside HMAD, on Samba: `samba-tool domain claim claim-type`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADClaimType` | Outside HMAD, on Samba: `samba-tool domain claim claim-type`. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADClaimTransformPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADClaimTransformPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADClaimTransformPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADClaimTransformLink` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Clear-ADClaimTransformLink` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADResourceProperty` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADResourceProperty` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADResourceProperty` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADResourcePropertyList` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADResourcePropertyList` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADResourcePropertyList` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Add-ADResourcePropertyListMember` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADResourcePropertyListMember` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADCentralAccessPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADCentralAccessPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADCentralAccessPolicy` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Add-ADCentralAccessPolicyMember` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADCentralAccessPolicyMember` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `New-ADCentralAccessRule` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Set-ADCentralAccessRule` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
| `Remove-ADCentralAccessRule` | None. | Not written: OADUC does not know the rules of these objects (conditions, links, defaults), and a wrong one opens or closes access. |
