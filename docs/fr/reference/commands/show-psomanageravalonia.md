# Show-PSOManagerAvalonia

Cross-platform (Windows/Linux/macOS) graphical console for the fine-grained password policies (PSO).

_L'aide de la commande, telle que `Get-Help Show-PSOManagerAvalonia -Full` la donne (en anglais)._

## Syntaxe

```powershell
Show-PSOManagerAvalonia [[-Server] <string>] [[-Credential] <pscredential>] [[-View] <string>] [[-Language] <string>] [[-DomainName] <string>] [-UseSsl] [<CommonParameters>]
```

## Description

The password settings of the Active Directory Administrative Center, for Windows and Samba AD domains, from Windows or Linux. Two views:

- Password Settings: the PSOs of the Password Settings Container by order of priority, with
their settings and the users and groups each one directly applies to; New, Properties and
Delete as in the Administrative Center (precedence, minimum length, history, complexity,
reversible encryption, minimum and maximum age, lockout, protection from accidental
deletion, description, "Directly Applies To"). The password policy of the domain is shown
under the list: it applies to the accounts no PSO applies to.
- Resultant Password Settings: search a user or a group, select it, and see every PSO that
concerns it (directly, or through which groups, nested ones included) by order of
priority, the one that applies and why the others do not. For a user, the domain
controller gives the PSO it applies (msDS-ResultantPSO).

Without -Server nor -DomainName, the domain of the computer is read; when no domain is discovered, the window shows sample policies (Samples/PasswordPolicy.sample.json) under a "demonstration environment" banner, and their changes stay in memory. The changes of a domain are written over LDAP, and to the audit log of HMAD (Get-PSGPOAuditLog).

Change..., at the top of the window, shows another domain or another domain controller in place of this one. It is refused while a password settings object is open, or its deletion not confirmed.

Hosted on Avalonia UI under PowerShell 7+, as Show-GPOManagerAvalonia; the call blocks until the window is closed.

## Paramètres

### -Server

Domain controller to read the domain from: its DNS name. By default, the domain of the computer (see Get-PSGPODirectory).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 1 | Aucune | Non |

### -Credential

Account to read and change the domain with, instead of the current identity (Kerberos).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `PSCredential` | Non | 2 | Aucune | Non |

### -UseSsl

LDAPS (port 636): the certificate of the server must be trusted by the system.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -View

View shown at launch: Policies (Password Settings), or Resultant (Resultant Password Settings).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 3 | `Policies` | Non |

### -Language

Language of the interface: en-US, or a language of Resources/Strings (fr-FR); by default the language of the session, English when the module has no translation for it.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 4 | `[cultureinfo]::CurrentUICulture.Name` | Non |

### -DomainName

Domain to open, by its DNS name: one this computer may not be in. Its domain controllers are found in the DNS, the PDC emulator first (see Get-PSGPODirectory).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 5 | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Show-PSOManagerAvalonia
```

### Exemple 2

```powershell
# Linux, Samba AD: Kerberos ticket first
kinit administrator@HARDENBOX.LABO
Show-PSOManagerAvalonia -Server dc.hardenbox.labo -Language fr-FR
```

### Exemple 3

```powershell
# A domain this computer is not in
Show-PSOManagerAvalonia -DomainName corp.contoso.com -Credential (Get-Credential) -UseSsl
```

### Exemple 4

```powershell
Show-PSOManagerAvalonia -View Resultant
```

## Voir aussi

- [Get-PSGPOFineGrainedPasswordPolicy](get-psgpofinegrainedpasswordpolicy.md)
- [Get-PSGPOResultantPasswordPolicy](get-psgporesultantpasswordpolicy.md)
- [Toutes les commandes](../commands.md)
