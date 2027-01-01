# Import-HMADForm

Gives a Forms.json to the domain: every HMAD of the domain uses its forms.

_L'aide de la commande, telle que `Get-Help Import-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Import-HMADForm [-Path] <string> -Directory <OADUCDirectory> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Checks the file (Test-HMADForm, with the schema of the forest), then writes it in SYSVOL\<domain>\HMAD\Forms.json on the domain controller of -Directory, instead of the one the domain had. Nothing is written when one form of the file is not valid. The change is in the audit log (SaveForms).

Only an administrator of the domain can write there. The commands of the file then run in the session of every administrator who opens a form, with their account: import only a file you have read, as you would a logon script.

A console that is open uses the new forms after F5 or once it is opened again. Samba does not replicate SYSVOL by itself: the other domain controllers have the file when your replication of SYSVOL has copied it.

## Paramètres

### -Path

The file.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 1 | Aucune | Non |

### -Directory

Directory of the domain (Get-OADUCDirectory).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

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
Import-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory)
```

## Voir aussi

- [Export-HMADForm](export-hmadform.md)
- [Remove-HMADForm](remove-hmadform.md)
- [Toutes les commandes](../commands.md)
