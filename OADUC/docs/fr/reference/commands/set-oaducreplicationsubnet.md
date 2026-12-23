# Set-OADUCReplicationSubnet

Changes a subnet of the forest: its site, description, location.

_L'aide de la commande, telle que `Get-Help Set-OADUCReplicationSubnet -Full` la donne (en anglais)._

## Syntaxe

```powershell
Set-OADUCReplicationSubnet [-Identity] <Object> [-Site <string>] [-Description <string>] [-Location <string>] [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-OADUCReplicationSubnet [-Identity] <Object> -Directory <OADUCDirectory> [-Site <string>] [-Description <string>] [-Location <string>] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

What is given is written, the rest kept: the site of the subnet (an empty name: in no site), its description, its location.

The change is asked first to the add-ons, then written to the audit log (SetReplicationSubnet). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition.

## Paramètres

### -Identity

The subnet: its name, its distinguished name, or one of Get-OADUCReplicationSubnet, piped.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Oui | 1 | Aucune | Oui |

### -Site

Its site; an empty name to leave it in no site.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Description

Its description; empty to clear it.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Location

Its location; empty to clear it.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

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
Set-OADUCReplicationSubnet -Identity 10.0.9.0/24 -Site Paris
```

### Exemple 2

```powershell
Get-OADUCReplicationSubnet -Site Lyon | Set-OADUCReplicationSubnet -Location FR/Lyon
```

## Sorties

- `OADUCReplicationSubnet`

## Voir aussi

- [Get-OADUCReplicationSubnet](get-oaducreplicationsubnet.md)
- [New-OADUCReplicationSubnet](new-oaducreplicationsubnet.md)
- [Toutes les commandes](../commands.md)
