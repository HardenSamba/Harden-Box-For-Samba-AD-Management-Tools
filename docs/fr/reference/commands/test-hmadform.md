# Test-HMADForm

Says whether a Forms.json can be used, form by form.

_L'aide de la commande, telle que `Get-Help Test-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Test-HMADForm [-Path] <string> [-Directory <OADUCDirectory>] [<CommonParameters>]
```

## Description

Reads a Forms.json as HMAD does and gives one object by form of the file: its name, whether it is valid, and its first problem. A file that cannot be read at all gives one object, without a name.

-Directory checks the attributes added to the forms with the schema of its forest too.

The commands of the file are read, never run: Start-HMAD -FormPath tries them in the windows.

## Paramètres

### -Path

The file.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | 1 | Aucune | Non |

### -Directory

Directory of the domain (Get-OADUCDirectory) whose schema has the attributes.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Non | Nommé | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Test-HMADForm -Path ./Forms.json
```

### Exemple 2

```powershell
Test-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory) | Where-Object IsValid -EQ $false
```

## Sorties

- `HMAD.FormTest`

## Voir aussi

- [Import-HMADForm](import-hmadform.md)
- [Toutes les commandes](../commands.md)
