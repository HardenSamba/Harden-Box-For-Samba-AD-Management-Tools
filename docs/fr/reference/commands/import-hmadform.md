# Import-HMADForm

Gives a Forms.json to the domain: every HMAD of the domain uses its forms.

_L'aide de la commande, telle que `Get-Help Import-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Import-HMADForm [-Path] <string> [-Directory <OADUCDirectory>] [-Server <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Checks the file (Test-HMADForm, with the schema of the forest), then writes it in SYSVOL\<domain>\HMAD\Forms.json on the PDC emulator of the domain, or on the domain controller of -Server, instead of the one the domain had: the confirmation shows the path. Nothing is written when one form of the file is not valid, nor when the domain controller does not answer: HMAD does not write on another one by itself. The change is in the audit log (SaveForms).

Only an administrator of the domain can write there. The commands of the file then run in the session of every administrator who opens a form, with their account: import only a file you have read, as you would a logon script.

A console that is open uses the new forms after F5 or once it is opened again. Samba does not replicate SYSVOL by itself: a console connected to another domain controller uses the file when your replication of SYSVOL has copied it there.

A console in 1.0.0-preview4 does not use a form that has 'tab' or 'tabs', as almost all those of Export-HMADForm have: update every console first.

## Paramètres

### -Path

The file.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 1 | Aucune | Non |

### -Directory

Directory of the domain (Get-OADUCDirectory), to use its account or another domain. By default, the domain of -Server, else the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Non | Nommé | Aucune | Non |

### -Server

Domain controller whose SYSVOL is written: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain. A read-only domain controller is refused.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Non | Nommé | Aucune | Non |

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
Import-HMADForm -Path ./Forms.json
```

### Exemple 2

```powershell
Import-HMADForm -Path ./Forms.json -Server dc2.contoso.com
```

Writes it on this domain controller, when the PDC emulator cannot be reached for example.

### Exemple 3

```powershell
Import-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory -DomainName fabrikam.com -Credential (Get-Credential) -UseSsl)
```

Gives it to another domain, with an account of that domain, from Windows. On Linux, SYSVOL is reached with Kerberos only: run kinit admin@FABRIKAM.COM first, and leave out -Credential and -UseSsl.

## Voir aussi

- [Export-HMADForm](export-hmadform.md)
- [Remove-HMADForm](remove-hmadform.md)
- [Toutes les commandes](../commands.md)
