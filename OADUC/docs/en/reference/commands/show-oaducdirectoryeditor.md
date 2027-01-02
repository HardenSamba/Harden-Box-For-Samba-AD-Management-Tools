# Show-OADUCDirectoryEditor

Opens the Directory Editor, the equivalent of ADSI Edit, on Windows and Linux.

_The help of the command, as `Get-Help Show-OADUCDirectoryEditor -Full` gives it._

## Syntax

```powershell
Show-OADUCDirectoryEditor [-Server <string>] [-Credential <pscredential>] [-UseSsl] [-Path <string>] [-Language <string>] [-DomainName <string>] [<CommonParameters>]
Show-OADUCDirectoryEditor -Directory <OADUCDirectory> [-Path <string>] [-Language <string>] [<CommonParameters>]
```

## Description

Every entry of the forest over LDAP, for Windows and Samba AD forests alike: the tree of its naming contexts (the domain, Configuration, Schema, the application partitions such as DomainDnsZones), the children of an entry read when it is opened, and the list of the children of the entry selected (Name, Class, Distinguished Name). Properties gives the Attribute Editor and the Security of an entry, as the properties of an object.

The editor opens read only: Allow changes in its header unlocks it for the session. The schema is never written. Refresh (F5) reads the forest again. When the computer is in no domain and neither -Server nor -DomainName is given, the sample domain of HMAD is shown, as a demonstration.

Hosted on Avalonia UI under PowerShell 7.4+, as Start-HMAD; the call blocks until the window is closed.

## Parameters

### -Server

Domain controller to read the forest from: its DNS name. By default, the domain of the computer.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Credential

Account to read the forest with, instead of the current identity (Kerberos).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `PSCredential` | No | Named | None | No |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

### -Directory

The domain (Get-OADUCDirectory, Import-OADUCDirectory), already read.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | Named | None | No |

### -Path

An entry to open on, by its distinguished name.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

### -Language

Language of the interface: en-US, or a language of Resources/Strings (fr-FR); by default the language of the session, English when the module has no translation for it.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | `[cultureinfo]::CurrentUICulture.Name` | No |

### -DomainName

Domain to open, by its DNS name: one this computer may not be in. Its domain controllers are found in the DNS, the PDC emulator first (see Get-OADUCDirectory).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | No | Named | None | No |

## Examples

### Example 1

```powershell
Show-OADUCDirectoryEditor
```

### Example 2

```powershell
# Linux, Samba AD: a Kerberos ticket first
kinit administrator@HARDENBOX.LABO
Show-OADUCDirectoryEditor -Server dc.hardenbox.labo -Path 'CN=Sites,CN=Configuration,DC=hardenbox,DC=labo'
```

## Related

- [Get-OADUCDirectoryEntry](get-oaducdirectoryentry.md)
- [All the commands](../commands.md)
