# Set-OADUCReplicationSiteLink

Changes a site link: its sites, cost, interval, schedule, change notification, name.

_The help of the command, as `Get-Help Set-OADUCReplicationSiteLink -Full` gives it._

## Syntax

```powershell
Set-OADUCReplicationSiteLink [-Identity] <Object> [-NewName <string>] [-Site <string[]>] [-Cost <int>] [-ReplicationInterval <int>] [-ChangeNotification <bool>] [-Schedule <Object>] [-Description <string>] [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-OADUCReplicationSiteLink [-Identity] <Object> -Directory <OADUCDirectory> [-NewName <string>] [-Site <string[]>] [-Cost <int>] [-ReplicationInterval <int>] [-ChangeNotification <bool>] [-Schedule <Object>] [-Description <string>] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

What is given is written, the rest kept: the sites of the site link (two at least), its cost, its interval of replication, its schedule (UTC; $null: always), the notification of the changes, its description, its name (its bridges follow it).

The change is asked first to the add-ons, then written to the audit log (SetReplicationSiteLink). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition.

## Parameters

### -Identity

The site link: its name, its distinguished name, or one of Get-OADUCReplicationSiteLink, piped.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | Yes | 1 | None | Yes |

### -NewName

Its new name.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Site

Its sites, two at least: those it has replaced.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | Named | None | No |

### -Cost

Its cost, 1 to 32767.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Int32` | No | Named | `0` | No |

### -ReplicationInterval

How often its sites replicate, in minutes: 15 to 10080, by 15.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Int32` | No | Named | `0` | No |

### -ChangeNotification

The changes notified at once, on or off.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Boolean` | No | Named | None | No |

### -Schedule

When it replicates, in UTC: an OADUCReplicationSchedule (from Get-OADUCReplicationSiteLink, changed with SetHour), a number of 0 to 15 for every hour (the quarters that replicate), or a hashtable as the sample describes them: @{ default = 15; hours = @(@{ days = 1..5; from = 7; to = 17; value = 0 }) }. $null: always.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | No | Named | None | No |

### -Description

Its description; empty to clear it.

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
Set-OADUCReplicationSiteLink -Identity DEFAULTIPSITELINK -Cost 50 -ReplicationInterval 15 -ChangeNotification $true
```

### Example 2

```powershell
$schedule = (Get-OADUCReplicationSiteLink -Name Datacenter-Lyon).Schedule
$schedule.SetHour(0, 3, 0)   # Sunday 3:00 UTC: no replication
Set-OADUCReplicationSiteLink -Identity Datacenter-Lyon -Schedule $schedule
```

## Outputs

- `OADUCReplicationSiteLink`

## Related

- [Get-OADUCReplicationSiteLink](get-oaducreplicationsitelink.md)
- [New-OADUCReplicationSiteLink](new-oaducreplicationsitelink.md)
- [All the commands](../commands.md)
