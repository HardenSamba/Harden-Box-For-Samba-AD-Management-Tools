# Get-OADUCReplicationSubnet

The subnets of the forest and their sites, as Active Directory Sites and Services shows them.

_L'aide de la commande, telle que `Get-Help Get-OADUCReplicationSubnet -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCReplicationSubnet [[-Name] <string[]>] [-Site <string[]>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCReplicationSubnet [[-Name] <string[]>] -Directory <OADUCDirectory> [-Site <string[]>] [<CommonParameters>]
```

## Description

The subnets of the forest read over LDAP from CN=Subnets,CN=Sites of its configuration partition: the networks (10.1.0.0/16, 2001:db8::/48) whose computers belong to a site, their site, description and location. IPv4 first, then by address.

Read once by directory: -Directory with a directory read again (Get-OADUCDirectory) gives the changes made since.

## Paramètres

### -Name

Only these subnets, by their name (wildcards: 10.1.*).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | 1 | Aucune | Non |

### -Site

Only the subnets of these sites, by their name (wildcards).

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
Get-OADUCReplicationSubnet | Format-Table Name, Site, Location, Description
```

### Exemple 2

```powershell
Get-OADUCReplicationSubnet -Site Paris
```

## Sorties

- `OADUCReplicationSubnet`

## Voir aussi

- [Get-OADUCReplicationSite](get-oaducreplicationsite.md)
- [Show-OADUCSitesAndServices](show-oaducsitesandservices.md)
- [Toutes les commandes](../commands.md)
