# Get-HMADForm

Gives the forms of HMAD that Forms.json can change, and their fields.

_L'aide de la commande, telle que `Get-Help Get-HMADForm -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-HMADForm [[-Name] <string[]>] [<CommonParameters>]
Get-HMADForm [[-Name] <string[]>] -Directory <OADUCDirectory> [<CommonParameters>]
Get-HMADForm [[-Name] <string[]>] -Path <string> [<CommonParameters>]
```

## Description

One object by form: its name in Forms.json, its title, what it does (New: it makes an object; Edit: it changes one; Both; Action), the class of its object, and its fields, with their name in Forms.json, their label, their kind and the values a choice has.

-Directory or -Path says what the domain, or a file, changes: IsChanged, Problem (why the form of the file is not used) and, by field, Change.

A form of New or of Edit with a class can have other attributes of this class: Forms.json adds them by their LDAP name.

## Paramètres

### -Name

The names of the forms; * and ? make a pattern. Every form by default.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String[]` | Non | 1 | `*` | Non |

### -Directory

Directory of the domain (Get-OADUCDirectory), whose Forms.json is read in SYSVOL\<domain>\HMAD.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Oui | Nommé | Aucune | Non |

### -Path

A Forms.json of this computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Oui | Nommé | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Get-HMADForm | Format-Table Name, Title, Action, Class
```

The forms.

### Exemple 2

```powershell
(Get-HMADForm -Name NewUser).Fields
```

The fields of the form New Object - User.

### Exemple 3

```powershell
Get-HMADForm -Directory (Get-OADUCDirectory) | Where-Object IsChanged
```

The forms the domain changes.

## Sorties

- `HMAD.Form`

## Voir aussi

- [Export-HMADForm](export-hmadform.md)
- [Test-HMADForm](test-hmadform.md)
- [Toutes les commandes](../commands.md)
