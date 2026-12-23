# Remove-OADUCReplicationSite

Deletes a site of the forest, as Active Directory Sites and Services does.

_L'aide de la commande, telle que `Get-Help Remove-OADUCReplicationSite -Full` la donne (en anglais)._

## Syntaxe

```powershell
Remove-OADUCReplicationSite [-Identity] <Object> [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Remove-OADUCReplicationSite [-Identity] <Object> -Directory <OADUCDirectory> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

The site is deleted with its NTDS Site Settings and its Servers container; it is taken out of its site links first, and its subnets are left in no site. A site with domain controllers is not deleted: move them to another site first (Move-OADUCReplicationServer); nor the last site of the forest.

The change is asked first to the add-ons, then written to the audit log (RemoveReplicationSite). -WhatIf says what would be done. It reaches the other domain controllers by the replication of the configuration partition. -Confirm is asked by default.

## Paramètres

### -Identity

The site: its name, its distinguished name, or one of Get-OADUCReplicationSite, piped.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Oui | 1 | Aucune | Oui |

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
Remove-OADUCReplicationSite -Identity Lyon -Confirm:$false
```

## Voir aussi

- [New-OADUCReplicationSite](new-oaducreplicationsite.md)
- [Move-OADUCReplicationServer](move-oaducreplicationserver.md)
- [Toutes les commandes](../commands.md)
