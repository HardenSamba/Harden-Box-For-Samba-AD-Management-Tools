# Get-OADUCDirectoryEntry

Searches the entries of any naming context of the forest, as ADSI Edit and ldapsearch do.

_L'aide de la commande, telle que `Get-Help Get-OADUCDirectoryEntry -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCDirectoryEntry [-SearchBase] <string> [-Scope <string>] [-Filter <string>] [-Property <string[]>] [-Server <string>] [-Credential <pscredential>] [-UseSsl] [<CommonParameters>]
Get-OADUCDirectoryEntry [-SearchBase] <string> -Directory <OADUCDirectory> [-Scope <string>] [-Filter <string>] [-Property <string[]>] [<CommonParameters>]
```

## Description

An LDAP search of the domain controller, for Windows and Samba AD forests alike, in any naming context: the domain, Configuration, Schema, an application partition (Default, Configuration and Schema name theirs). Each entry found gives its name, its distinguished name, its class and its attributes: those asked, or all of them; the values the directory keeps as bytes (objectGUID, objectSid, schedule...) as byte arrays.

In a directory in memory (Import-OADUCDirectory), the entries of its configuration and of its schema, and its containers and objects as entries of its domain.

## Paramètres

### -SearchBase

Where the search starts: a distinguished name, or Default, Configuration, Schema for the naming context of that name.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 1 | Aucune | Non |

### -Scope

Base (the entry itself: by default), OneLevel (its children), Subtree (it and all below it).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | `Base` | Non |

### -Filter

An LDAP filter (RFC 4515): (objectClass=*) by default.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | Nommé | `(objectClass=*)` | Non |

### -Property

The attributes to read; all of them by default.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | Nommé | `@('*')` | Non |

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
Get-OADUCDirectoryEntry -SearchBase Configuration -Scope OneLevel | Format-Table Name, ObjectClass
```

### Exemple 2

```powershell
(Get-OADUCDirectoryEntry -SearchBase 'CN=Directory Service,CN=Windows NT,CN=Services,CN=Configuration,DC=corp,DC=contoso,DC=com').GetValue('tombstoneLifetime')
```

### Exemple 3

```powershell
Get-OADUCDirectoryEntry -SearchBase Schema -Scope OneLevel -Filter '(lDAPDisplayName=ms-Mcs-AdmPwd*)' -Property lDAPDisplayName, schemaIDGUID
```

## Sorties

- `OADUCDirectoryEntry`

## Voir aussi

- [Show-OADUCDirectoryEditor](show-oaducdirectoryeditor.md)
- [Get-OADUCObject](get-oaducobject.md)
- [Toutes les commandes](../commands.md)
