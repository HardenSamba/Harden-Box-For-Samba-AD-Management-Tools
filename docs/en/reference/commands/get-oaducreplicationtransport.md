# Get-OADUCReplicationTransport

The inter-site transports of the forest: IP and SMTP.

_The help of the command, as `Get-Help Get-OADUCReplicationTransport -Full` gives it._

## Syntax

```powershell
Get-OADUCReplicationTransport [[-Name] <string[]>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCReplicationTransport [[-Name] <string[]>] -Directory <OADUCDirectory> [<CommonParameters>]
```

## Description

The inter-site transports of the forest read over LDAP from CN=Inter-Site Transports, CN=Sites of its configuration partition: IP (RPC over IP) and SMTP, whether their site links are all bridged (Bridge all site links) and whether the schedules of the site links are ignored.

Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives the changes made since.

## Parameters

### -Name

Only these transports, by their name: IP, SMTP (wildcards).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | 1 | None | No |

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
Get-OADUCReplicationTransport | Format-Table Name, BridgeAllSiteLinks, IgnoreSchedules
```

## Outputs

- `OADUCReplicationTransport`

## Related

- [Get-OADUCReplicationSiteLink](get-oaducreplicationsitelink.md)
- [Get-OADUCReplicationSiteLinkBridge](get-oaducreplicationsitelinkbridge.md)
- [All the commands](../commands.md)
