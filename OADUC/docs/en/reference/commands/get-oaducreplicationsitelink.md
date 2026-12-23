# Get-OADUCReplicationSiteLink

The site links of the forest, as Active Directory Sites and Services shows them.

_The help of the command, as `Get-Help Get-OADUCReplicationSiteLink -Full` gives it._

## Syntax

```powershell
Get-OADUCReplicationSiteLink [[-Name] <string[]>] [-Site <string[]>] [-Transport <string>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCReplicationSiteLink [[-Name] <string[]>] -Directory <OADUCDirectory> [-Site <string[]>] [-Transport <string>] [<CommonParameters>]
```

## Description

The site links of the forest read over LDAP from the inter-site transports of its configuration partition: the sites each one joins, its cost, how often it replicates (minutes), when (its schedule, in UTC; none: always) and whether the change notification is on. By transport, then by name.

Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives the changes made since.

## Parameters

### -Name

Only these site links, by their name (wildcards).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | 1 | None | No |

### -Site

Only the site links of these sites, by their name (wildcards).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | Named | None | No |

### -Transport

Only the site links of this transport: IP or SMTP.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | Named | None | No |

### -Server

Domain controller to read the forest from: its DNS name. By default, the domain of the computer.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Credential

Account to read the forest with, instead of the current identity (Kerberos).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `PSCredential` | No | Named | None | No |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

## Examples

### Example 1

```powershell
Get-OADUCReplicationSiteLink | Format-Table Name, Sites, Cost, ReplicationInterval, Schedule
```

### Example 2

```powershell
Get-OADUCReplicationSiteLink -Site Lyon
```

## Outputs

- `OADUCReplicationSiteLink`

## Related

- [Get-OADUCReplicationSite](get-oaducreplicationsite.md)
- [Get-OADUCReplicationSiteLinkBridge](get-oaducreplicationsitelinkbridge.md)
- [Show-OADUCSitesAndServices](show-oaducsitesandservices.md)
- [All the commands](../commands.md)
