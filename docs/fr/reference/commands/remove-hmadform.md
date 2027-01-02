# Remove-HMADForm

Removes the Forms.json of the domain: its forms are those of HMAD again.

_L'aide de la commande, telle que `Get-Help Remove-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Remove-HMADForm [[-Directory] <OADUCDirectory>] [-Server <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Deletes SYSVOL\<domain>\HMAD\Forms.json on the PDC emulator of the domain, or on the domain controller of -Server: the confirmation shows the path. When the domain controller does not answer, nothing is removed. The change is in the audit log (SaveForms). Export-HMADForm -Directory saves the file first.

Samba does not replicate SYSVOL by itself, and a copy of SYSVOL that does not delete leaves the file on the other domain controllers: run the command on each of them (-Server).

## Paramètres

### -Directory

Directory of the domain (Get-OADUCDirectory), to use its account or another domain. By default, the domain of -Server, else the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Non | 1 | Aucune | Non |

### -Server

Domain controller whose SYSVOL is changed: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain. A read-only domain controller is refused.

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
Remove-HMADForm
```

### Exemple 2

```powershell
Remove-HMADForm -Server dc2.contoso.com
```

## Voir aussi

- [Import-HMADForm](import-hmadform.md)
- [Toutes les commandes](../commands.md)
