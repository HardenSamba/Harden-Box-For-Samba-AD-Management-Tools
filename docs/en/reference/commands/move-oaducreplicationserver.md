# Move-OADUCReplicationServer

Moves a server to another site, as Active Directory Sites and Services does.

_The help of the command, as `Get-Help Move-OADUCReplicationServer -Full` gives it._

## Syntax

```powershell
Move-OADUCReplicationServer [-Identity] <Object> [-Site] <string> [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Move-OADUCReplicationServer [-Identity] <Object> [-Site] <string> -Directory <OADUCDirectory> [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

The server is moved to the Servers container of the site, with its NTDS Settings and its connections: a domain controller then serves the computers of that site, and the KCC makes its connections again. Its addresses should be in a subnet of the site, else the domain controller says that it is in another site.

The change is asked first to the add-ons, then written to the audit log (MoveReplicationServer). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition. -Confirm is asked by default.

## Parameters

### -Identity

The server: its name, its distinguished name, or one of Get-OADUCReplicationServer, piped.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | Yes | 1 | None | Yes |

### -Site

The site it is moved to.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | 2 | None | No |

### -PassThru

Gives the object changed, read again.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | Named | None | No |

### -Server

Domain controller to read the forest from and write to: its DNS name. By default, the domain of the computer.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Credential

Account to write with, instead of the current identity (Kerberos).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `PSCredential` | No | Named | None | No |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

### -WhatIf

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

### -Confirm

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

## Examples

### Example 1

```powershell
Move-OADUCReplicationServer -Identity DC02 -Site Lyon
```

## Outputs

- `OADUCReplicationServer`

## Related

- [Get-OADUCReplicationServer](get-oaducreplicationserver.md)
- [Set-OADUCReplicationServer](set-oaducreplicationserver.md)
- [All the commands](../commands.md)
