# Remove-OADUCReplicationSite

Deletes a site of the forest, as Active Directory Sites and Services does.

_The help of the command, as `Get-Help Remove-OADUCReplicationSite -Full` gives it._

## Syntax

```powershell
Remove-OADUCReplicationSite [-Identity] <Object> [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-OADUCReplicationSite [-Identity] <Object> -Directory <OADUCDirectory> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

The site is deleted with its NTDS Site Settings and its Servers container; it is taken out of its site links first, and its subnets are left in no site. A site with domain controllers is not deleted: move them to another site first (Move-OADUCReplicationServer); nor the last site of the forest.

The change is asked first to the add-ons, then written to the audit log (RemoveReplicationSite). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition. -Confirm is asked by default.

## Parameters

### -Identity

The site: its name, its distinguished name, or one of Get-OADUCReplicationSite, piped.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | Yes | 1 | None | Yes |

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
Remove-OADUCReplicationSite -Identity Lyon -Confirm:$false
```

## Related

- [New-OADUCReplicationSite](new-oaducreplicationsite.md)
- [Move-OADUCReplicationServer](move-oaducreplicationserver.md)
- [All the commands](../commands.md)
