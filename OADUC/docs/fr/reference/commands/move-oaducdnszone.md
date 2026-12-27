# Move-OADUCDnsZone

Moves a DNS zone stored in Active Directory to another partition, as the replication scope of its properties in the DNS Manager does.

_L'aide de la commande, telle que `Get-Help Move-OADUCDnsZone -Full` la donne (en anglais)._

## Syntaxe

```powershell
Move-OADUCDnsZone [-Zone] <Object> [-Partition] <string> [-Force] [-PassThru] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-WhatIf] [-Confirm] [<CommonParameters>]
Move-OADUCDnsZone [-Zone] <Object> [-Partition] <string> -Directory <OADUCDirectory> [-Force] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

A zone stored in Active Directory is in one of three partitions, which say what domain controllers have it: DomainDnsZones (-Partition Domain: every DNS server of the domain), ForestDnsZones (-Partition Forest: every one of the forest), or CN=MicrosoftDNS,CN=System of the domain (-Partition Legacy: every domain controller of the domain, as Windows 2000). The zone goes there with its records, its properties and its permissions.

With a domain controller of Windows, its DNS server moves the zone: HMAD asks it with Set-DnsServerPrimaryZone -ReplicationScope from Windows (the DnsServer module must be there), and with the same operation of its RPC from Linux (python3-samba).

With a domain controller of Samba, whose DNS server cannot do it, HMAD does it over LDAP: the zone is copied to its new partition and checked, the other domain controllers replicate the copy, then the zone is deleted from its old partition, and the domain controllers replicate that too. A step that fails before the zone is replaced is undone. A domain controller may not answer the names of the zone for a moment, about a second for a large one, while the copy takes its place. The account must be able to replicate the partitions (Domain Admins; Enterprise Admins for ForestDnsZones).

The zone of the domain and _msdcs of the forest are what the domain needs to work: they are moved only with -Force. The run is asked first to the add-ons, then written to the audit log (MoveDnsZone). -WhatIf says what would be moved; -Confirm is asked by default.

## Paramètres

### -Zone

The zone: its name, or a zone of Get-OADUCDnsZone, piped.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Oui | 1 | Aucune | Oui |

### -Partition

Where the zone goes: Domain, Forest or Legacy.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 2 | Aucune | Non |

### -Force

The zone of the domain or _msdcs of the forest moved all the same. With Samba, also a zone that a domain controller could not replicate in its new partition: that one no longer answers its names until it replicates.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -PassThru

Returns the zone as it is after.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

### -Server

Domain controller to read the domain from and write to: its DNS name. By default, the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | Aucune | Non |

### -Credential

Account to read the domain with, instead of the current identity (Kerberos).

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
Move-OADUCDnsZone -Zone apps.corp.contoso.com -Partition Forest
```

### Exemple 2

```powershell
Get-OADUCDnsZone | Where-Object Partition -eq Legacy | Move-OADUCDnsZone -Partition Domain -WhatIf
```

## Sorties

- `OADUCDnsZone, with -PassThru`

## Voir aussi

- [Convert-OADUCDnsZone](convert-oaducdnszone.md)
- [Get-OADUCDnsZone](get-oaducdnszone.md)
- [Sync-OADUCReplication](sync-oaducreplication.md)
- [Toutes les commandes](../commands.md)
