# Set-OADUCReplicationTransport

Changes an inter-site transport: whether it bridges all its site links, whether it ignores the schedules.

_L'aide de la commande, telle que `Get-Help Set-OADUCReplicationTransport -Full` la donne (en anglais)._

## Syntaxe

```powershell
Set-OADUCReplicationTransport [-Identity] <Object> [-BridgeAllSiteLinks <bool>] [-IgnoreSchedules <bool>] [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-OADUCReplicationTransport [-Identity] <Object> -Directory <OADUCDirectory> [-BridgeAllSiteLinks <bool>] [-IgnoreSchedules <bool>] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

What is given is written, the rest kept, in the options of the transport (IP or SMTP): -BridgeAllSiteLinks $false lets the site link bridges say which site links are bridged (for a network that is not fully routed); -IgnoreSchedules $true makes its site links replicate at any time, whatever their schedule.

The change is asked first to the add-ons, then written to the audit log (SetReplicationTransport). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition.

## Paramètres

### -Identity

The inter-site transport (IP or SMTP): its name, its distinguished name, or one of Get-OADUCReplicationTransport, piped.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Oui | 1 | Aucune | Oui |

### -BridgeAllSiteLinks

All its site links bridged, on or off.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Boolean` | Non | Nommé | Aucune | Non |

### -IgnoreSchedules

The schedules of its site links ignored, on or off.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Boolean` | Non | Nommé | Aucune | Non |

### -PassThru

Gives the object changed, read again.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

### -Server

Domain controller to read the forest from and write to: its DNS name. By default, the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Credential

Account to write with, instead of the current identity (Kerberos).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `PSCredential` | Non | Nommé | Aucune | Non |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -WhatIf

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Confirm

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Set-OADUCReplicationTransport -Identity IP -BridgeAllSiteLinks $false
```

## Sorties

- `OADUCReplicationTransport`

## Voir aussi

- [Get-OADUCReplicationTransport](get-oaducreplicationtransport.md)
- [New-OADUCReplicationSiteLinkBridge](new-oaducreplicationsitelinkbridge.md)
- [Toutes les commandes](../commands.md)
