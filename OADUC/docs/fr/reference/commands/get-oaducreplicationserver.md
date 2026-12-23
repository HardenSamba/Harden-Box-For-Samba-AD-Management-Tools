# Get-OADUCReplicationServer

The servers of the sites of the forest: the domain controllers and their NTDS Settings.

_L'aide de la commande, telle que `Get-Help Get-OADUCReplicationServer -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCReplicationServer [[-Name] <string[]>] [-Site <string[]>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCReplicationServer [[-Name] <string[]>] -Directory <OADUCDirectory> [-Site <string[]>] [<CommonParameters>]
```

## Description

The servers of the sites of the forest read over LDAP from the CN=Servers container of each site: their DNS name, their computer object, whether they are domain controllers (their NTDS Settings), global catalogs or read-only, and the transports they are preferred bridgehead servers for. By site, then by name.

Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives the changes made since.

## Paramètres

### -Name

Only these servers, by their name (wildcards).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | 1 | Aucune | Non |

### -Site

Only the servers of these sites, by their name (wildcards).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | Nommé | Aucune | Non |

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
Get-OADUCReplicationServer | Format-Table Name, Site, DnsHostName, IsGlobalCatalog, IsReadOnly
```

## Sorties

- `OADUCReplicationServer`

## Voir aussi

- [Get-OADUCReplicationConnection](get-oaducreplicationconnection.md)
- [Get-OADUCReplicationSite](get-oaducreplicationsite.md)
- [Show-OADUCSitesAndServices](show-oaducsitesandservices.md)
- [Toutes les commandes](../commands.md)
