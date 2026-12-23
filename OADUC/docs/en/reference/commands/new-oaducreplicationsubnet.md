# New-OADUCReplicationSubnet

Creates a subnet of the forest, in a site, as Active Directory Sites and Services does.

_The help of the command, as `Get-Help New-OADUCReplicationSubnet -Full` gives it._

## Syntax

```powershell
New-OADUCReplicationSubnet [-Name] <string> [[-Site] <string>] [-Description <string>] [-Location <string>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
New-OADUCReplicationSubnet [-Name] <string> [[-Site] <string>] -Directory <OADUCDirectory> [-Description <string>] [-Location <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

The subnet is created in CN=Subnets of the configuration partition: the computers whose address is in it belong to its site (they look for the domain controllers of that site first). Its name is the address of its network and the length of its prefix, IPv4 or IPv6.

The change is asked first to the add-ons, then written to the audit log (NewReplicationSubnet). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition.

## Parameters

### -Name

The subnet: 10.1.0.0/16, 2001:db8::/48.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | 1 | None | No |

### -Site

Its site; none by default.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | 2 | None | No |

### -Description

Its description.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Location

Its location.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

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
New-OADUCReplicationSubnet -Name 10.0.3.0/24 -Site Lyon
```

## Outputs

- `OADUCReplicationSubnet`

## Related

- [Get-OADUCReplicationSubnet](get-oaducreplicationsubnet.md)
- [Set-OADUCReplicationSubnet](set-oaducreplicationsubnet.md)
- [Remove-OADUCReplicationSubnet](remove-oaducreplicationsubnet.md)
- [All the commands](../commands.md)
