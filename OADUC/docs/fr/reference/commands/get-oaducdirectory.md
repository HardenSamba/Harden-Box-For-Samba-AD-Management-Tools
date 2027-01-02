# Get-OADUCDirectory

Reads the domain, its organizational units and containers from Active Directory over LDAP.

_L'aide de la commande, telle que `Get-Help Get-OADUCDirectory -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCDirectory [[-Server] <string>] [[-Credential] <pscredential>] [[-Port] <int>] [[-DomainName] <string>] [-UseSsl] [<CommonParameters>]
```

## Description

Reads the domain as Active Directory Users and Computers shows it: the domain, its organizational units, its containers (CN=Users, CN=Computers...) and its builtin domain, by name below each parent; the containers shown only in the advanced view (showInAdvancedViewOnly: CN=System and what is in it) are not read. Works with Windows and Samba domain controllers, from Windows and Linux, through System.DirectoryServices.Protocols.

The rights of the account are read with it: the classes of objects it may create in each container (allowedChildClassesEffective), and whether it is an administrator of the domain. The configuration of HMAD for the domain (Get-OADUCConfiguration: SYSVOL\<domain>\HMAD\ Directory.psd1) is read with it, and used from then on.

The domain is read from its PDC emulator (the fSMORoleOwner of the domain), where the configuration of the domain is written, unless -Server gives another domain controller (Samba does not replicate SYSVOL).

Authentication:
- Windows: the identity of the session (Kerberos), or -Credential.
- Linux: a Kerberos ticket (kinit user@REALM), which needs the SASL GSSAPI module
(Debian/Ubuntu: libsasl2-modules-gssapi-mit); or -Credential with -UseSsl.
A password is never sent over plain LDAP.

## Paramètres

### -Server

Domain controller to read from: its DNS name (Kerberos needs the name, not the IP address). By default, the PDC emulator of the domain, found by the computer itself when it is a domain controller, else by a domain controller of the domain of the computer (Windows locates one); the domain controller found when the PDC emulator cannot be reached.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 1 | Aucune | Non |

### -Credential

Account to read the directory with, instead of the current identity.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `PSCredential` | Non | 2 | Aucune | Non |

### -UseSsl

LDAPS (port 636). The certificate of the server must be trusted by the system.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Port

LDAP port, when not 389 (636 with -UseSsl).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Int32` | Non | 3 | `0` | Non |

### -DomainName

Domain to read, by its DNS name: one this computer may not be in. Its domain controllers are found in the DNS (the SRV records _ldap._tcp.dc._msdcs.<domain>): the PDC emulator when it answers, else the first one that does. With -Server, the domain is read from this domain controller. Another domain than this one is never read: it is an error. An address is refused: Kerberos and the certificates need names.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 4 | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Get-OADUCDirectory
```

### Exemple 2

```powershell
# Linux, Samba AD: Kerberos ticket first
kinit administrator@HARDENBOX.LABO
Get-OADUCDirectory -Server dc.hardenbox.labo
```

### Exemple 3

```powershell
Get-OADUCDirectory -Server dc.contoso.com -Credential (Get-Credential) -UseSsl
```

### Exemple 4

```powershell
Get-OADUCDirectory -DomainName fabrikam.com
```

Another domain, which the DNS servers of this computer know, with the account of the session.

## Sorties

- `OADUCDirectory`

## Voir aussi

- [Toutes les commandes](../commands.md)
