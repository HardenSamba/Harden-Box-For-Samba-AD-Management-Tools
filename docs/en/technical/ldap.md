# The directory (LDAP)

The console reads and writes the directory with **System.DirectoryServices.Protocols**: wldap32
on Windows, the OpenLDAP library (`libldap`) on Linux, against Windows and Samba domain
controllers alike.

## Connection

| | |
|---|---|
| Windows | Negotiate (Kerberos) with the identity of the session, or `-Credential` |
| Linux | SASL GSSAPI with the Kerberos ticket of the session (`kinit`): signing and sealing come from the SASL layer |
| `-Credential` | LDAPS only (`-UseSsl`): a password is never sent over plain LDAP |
| Server | its DNS name: Kerberos needs the service `ldap/<dc>` |

`Get-PSGPOLdapErrorMessage` turns the LDAP errors into what to do: no ticket (`kinit`), the SASL
GSSAPI module missing, an IP address given instead of a name, a server unreachable.

A change is sent by `Send-HMADLdapChange`, never by `SendRequest`: a domain controller that does not
write it itself (a read-only one) answers with a referral to another one, which .NET returns without
an error. HMAD does not follow it: the change is an error that names the other domain controller, and
nothing goes to the audit log.

## A domain by its name { #a-domain-by-its-name }

`-DomainName` (`Start-HMAD`, the commands of the tools, `Get-PSGPODirectory` and `Get-OADUCDirectory`) finds the
domain controller without any program of the system, the same way on Windows and Linux
(`Code/HMAD/Private/HMADLocator.ps1`):

1. The records `_ldap._tcp.dc._msdcs.<domain>` and `_ldap._tcp.pdc._msdcs.<domain>` are asked to every DNS server of the
   computer (the network interfaces on Windows, `/etc/resolv.conf` elsewhere), over UDP, over TCP when the answer is
   truncated. An answer that is not for the question, or that is malformed, is left out.
2. Without these records, the address of the domain name is used, and the domain controller there gives its name
   (`dnsHostName` of its rootDSE).
3. The system gives the addresses of the names, in 12 seconds at most: Linux waits 5 seconds for a DNS server that does
   not answer before it asks the next one. Every address is then tried on the port of LDAP, at once, for 2.5 seconds: the
   PDC emulator when it answers, else the first one that does, by priority then weight. Once one answers, those before it
   have 2.5 seconds more, even when their address is not known yet.
4. Once read, the domain must be the one asked for, else it is an error: nothing is done on another domain. With
   `-Credential`, only a domain controller whose name is in the domain gets the password.

Once connected, the `fSMORoleOwner` of the domain says which is the PDC emulator, and the domain is read from it, as
without a parameter. An address is refused: Kerberos and the certificates need names.

## Several domains in one session { #several-domains }

Each directory read keeps the configuration of its own domain, freed with it: two tools on two domains, or a script that
reads both, write each change to the audit log of its domain, and check it with the workflow of its domain. The objects
of one domain read from the same domain controller share what was read last. One that cannot read the configuration (SYSVOL
with a password, on Linux) says so and has the defaults: the others keep what they have.

## What is read

`Get-PSGPODirectory` reads, in a few paged searches:

| Object | Attributes |
|---|---|
| rootDSE | `defaultNamingContext`, `dnsHostName`, `vendorName` (Samba sets it, to `Samba Team (https://www.samba.org)`: the console then says `Samba AD`) |
| the domain | `gPLink`, `gPOptions`, `wellKnownObjects` (the users container), `allowedAttributesEffective` |
| the OUs | `name`, `gPLink`, `gPOptions`, `allowedAttributesEffective` |
| `CN=Policies` | `allowedChildClassesEffective` (can the account create GPOs) |
| the GPOs | `displayName`, `versionNumber`, `flags`, `gPCFileSysPath`, `whenChanged`, `gPC*ExtensionNames`, `allowedAttributesEffective`, `nTSecurityDescriptor` (DACL: security filtering; owner: approval state) |

The account connected comes from the "Who am I?" extended operation (RFC 4532,
`1.3.6.1.4.1.4203.1.11.3`); its groups, for the approval workflow, from `tokenGroups` (nested groups
included).

## gPLink

A `gPLink` is a list of `[LDAP://<GPO DN>;<options>]`, the **last one being link order 1**;
option bit 0 disables the link, bit 1 enforces it. A link whose GPO is missing is kept and shown.
The console adds a link first in the value (the lowest precedence), and removes one keeping the
others as they are. The write is one modify request with **delete of the old value and add of the
new one**: the server refuses it when the value changed meanwhile, and the console reads the
links the domain has.

## Security descriptors

`nTSecurityDescriptor` is read and written with the **SD flags control**
(`1.2.840.113556.1.4.801`): only the parts needed (DACL; owner and DACL for an approval), so that
the SACL, which needs a privilege, is never asked for. The descriptor is parsed and written by the
console itself ([security descriptors](security-descriptors.md)).

## Groups

The security filtering groups are created over LDAP (`group`, `groupType` of the configuration:
Global `-2147483646`, DomainLocal `-2147483644`, Universal `-2147483640`), with their description.

## GPOs

The creation and the deletion of a GPO go through the tools of the platform (`New-GPO` /
`Remove-GPO`, `samba-tool gpo create / del`), which create or delete its container **and** its SYSVOL
folder with their permissions, as GPMC does. Then the console reads the GPO as the directory has
it, or checks that it is gone (a search of a missing object returns nothing with `-AllowMissing`).

## Fine-grained password policies

The PSOs of [the PSO console](../features/password-policies.md) are `msDS-PasswordSettings` objects of
`CN=Password Settings Container,CN=System,<domain>`, read in one search with their
`allowedAttributesEffective` (the account may change them) and their DACL (protection from
accidental deletion); the password policy of the domain is read from the domain object
(`minPwdLength`, `pwdProperties`, `maxPwdAge`...). Windows and Samba AD (4.9 and later) have the
same schema.

- **Durations** are negative numbers of 100-nanosecond intervals; `-9223372036854775808` means
  never (a password that does not expire, a lockout until an administrator unlocks the account), as
  the Administrative Center writes it.
- **A change** removes the value read and adds the new one in one modify request: the domain refuses
  it when another console changed the value meanwhile. A new name is a modify DN request.
- **Protection from accidental deletion**: an explicit ACE denies Everyone *Delete* and *Delete
  subtree* on the PSO, and another *Delete all child objects* on the container (without it, who may
  delete the children of the container would still delete it).
- **The PSO that applies** to a user is `msDS-ResultantPSO`, computed by the domain controller. The
  console also orders every PSO that concerns the account, through its groups (`memberOf`, nested,
  and the primary group): Windows passes a PSO on through global security groups only ("account
  groups" of [MS-DRSR] 4.1.8.1.3), Samba AD through every security group but the built-in ones
  (`get_group_sids`, `ACCOUNT_GROUPS`).
