# Remove-HMADForm

Removes the Forms.json of the domain: its forms are those of HMAD again.

_L'aide de la commande, telle que `Get-Help Remove-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Remove-HMADForm [-Directory] <OADUCDirectory> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Deletes SYSVOL\<domain>\HMAD\Forms.json on the domain controller of -Directory. The change is in the audit log (SaveForms). Export-HMADForm -Directory saves the file first.

## Paramètres

### -Directory

Directory of the domain (Get-OADUCDirectory).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | 1 | Aucune | Non |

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
Remove-HMADForm -Directory (Get-OADUCDirectory)
```

## Voir aussi

- [Import-HMADForm](import-hmadform.md)
- [Toutes les commandes](../commands.md)
