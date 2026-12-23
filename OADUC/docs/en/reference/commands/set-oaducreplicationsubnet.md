# Set-OADUCReplicationSubnet

Changes a subnet of the forest: its site, description, location.

_The help of the command, as `Get-Help Set-OADUCReplicationSubnet -Full` gives it._

## Syntax

```powershell
Set-OADUCReplicationSubnet [-Identity] <Object> [-Site <string>] [-Description <string>] [-Location <string>] [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-OADUCReplicationSubnet [-Identity] <Object> -Directory <OADUCDirectory> [-Site <string>] [-Description <string>] [-Location <string>] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

What is given is written, the rest kept: the site of the subnet (an empty name: in no site), its description, its location.

The change is asked first to the add-ons, then written to the audit log (SetReplicationSubnet). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition.

## Parameters

### -Identity

The subnet: its name, its distinguished name, or one of Get-OADUCReplicationSubnet, piped.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | Yes | 1 | None | Yes |

### -Site

Its site; an empty name to leave it in no site.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Description

Its description; empty to clear it.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Location

Its location; empty to clear it.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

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
Set-OADUCReplicationSubnet -Identity 10.0.9.0/24 -Site Paris
```

### Example 2

```powershell
Get-OADUCReplicationSubnet -Site Lyon | Set-OADUCReplicationSubnet -Location FR/Lyon
```

## Outputs

- `OADUCReplicationSubnet`

## Related

- [Get-OADUCReplicationSubnet](get-oaducreplicationsubnet.md)
- [New-OADUCReplicationSubnet](new-oaducreplicationsubnet.md)
- [All the commands](../commands.md)
