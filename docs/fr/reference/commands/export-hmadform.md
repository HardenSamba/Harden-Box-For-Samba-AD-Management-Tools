# Export-HMADForm

Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.

_L'aide de la commande, telle que `Get-Help Export-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Export-HMADForm [-Path] <string> -Name <string[]> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Directory <OADUCDirectory> [-Server <Object>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Server <Object> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

With -Name, a file to start from: each form with every field it has, its label in each language of the interface, visible, not read only and not required. Change what you want and remove the rest: a field that is not in the file stays as HMAD makes it.

With -Directory or -Server, the Forms.json the domain has now, as it is, on its PDC emulator or on the domain controller of -Server: the one Import-HMADForm replaces.

Test-HMADForm checks the file, Start-HMAD -FormPath tries it, Import-HMADForm gives it to the domain.

## Paramètres

### -Path

The file to write.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 1 | Aucune | Non |

### -Name

The names of the forms; * and ? make a pattern (Get-HMADForm gives them).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Oui | Nommé | Aucune | Non |

### -Directory

Directory of the domain (Get-OADUCDirectory) whose Forms.json is saved.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

### -Server

Domain controller whose Forms.json is saved: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain of -Directory.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Non | Nommé | Aucune | Non |

### -Force

Replaces a file that exists.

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
Export-HMADForm -Name NewUser, UserProperties -Path ./Forms.json
```

### Exemple 2

```powershell
Export-HMADForm -Directory (Get-OADUCDirectory) -Path ./Forms.json -Force
```

Saves the forms of the domain, before another file replaces them.

### Exemple 3

```powershell
Export-HMADForm -Server dc2.contoso.com -Path ./Forms-dc2.json
```

Saves the forms this domain controller has.

## Sorties

- `System.IO.FileInfo`

## Voir aussi

- [Import-HMADForm](import-hmadform.md)
- [Toutes les commandes](../commands.md)
