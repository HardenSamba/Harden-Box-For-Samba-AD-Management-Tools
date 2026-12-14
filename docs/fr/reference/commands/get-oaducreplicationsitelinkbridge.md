# Get-OADUCReplicationSiteLinkBridge

The site link bridges of the forest, as Active Directory Sites and Services shows them.

_L'aide de la commande, telle que `Get-Help Get-OADUCReplicationSiteLinkBridge -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCReplicationSiteLinkBridge [[-Name] <string[]>] [-Transport <string>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCReplicationSiteLinkBridge [[-Name] <string[]>] -Directory <OADUCDirectory> [-Transport <string>] [<CommonParameters>]
```

## Description

The site link bridges of the forest read over LDAP from the inter-site transports of its configuration partition: the site links of a transport whose costs add up. They matter when the transport does not bridge all its site links (Get-OADUCReplicationTransport).

Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives the changes made since.

## Paramètres

### -Name

Only these bridges, by their name (wildcards).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | 1 | Aucune | Non |

### -Transport

Only the bridges of this transport: IP or SMTP.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

### -Server

Domain controller to read the forest from: its DNS name. By default, the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Credential

Account to read the forest with, instead of the current identity (Kerberos).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `PSCredential` | Non | Nommé | Aucune | Non |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Get-OADUCReplicationSiteLinkBridge | Format-Table Name, Transport, SiteLinks
```

## Sorties

- `OADUCReplicationSiteLinkBridge`

## Voir aussi

- [Get-OADUCReplicationSiteLink](get-oaducreplicationsitelink.md)
- [Get-OADUCReplicationTransport](get-oaducreplicationtransport.md)
- [Toutes les commandes](../commands.md)
