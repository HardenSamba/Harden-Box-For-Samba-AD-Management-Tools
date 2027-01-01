# Get-HMADForm

Gives the forms of HMAD that Forms.json can change, and their fields.

_The help of the command, as `Get-Help Get-HMADForm -Full` gives it._

## Syntax

```powershell
Get-HMADForm [[-Name] <string[]>] [<CommonParameters>]
Get-HMADForm [[-Name] <string[]>] -Directory <OADUCDirectory> [<CommonParameters>]
Get-HMADForm [[-Name] <string[]>] -Path <string> [<CommonParameters>]
```

## Description

One object by form: its name in Forms.json, its title, what it does (New: it makes an object; Edit: it changes one; Both; Action), the class of its object, and its fields, with their name in Forms.json, their label, their kind and the values a choice has.

-Directory or -Path says what the domain, or a file, changes: IsChanged, Problem (why the form of the file is not used) and, by field, Change.

A form of New or of Edit with a class can have other attributes of this class: Forms.json adds them by their LDAP name.

## Parameters

### -Name

The names of the forms; * and ? make a pattern. Every form by default.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | 1 | `*` | No |

### -Directory

Directory of the domain (Get-OADUCDirectory), whose Forms.json is read in SYSVOL\<domain>\HMAD.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | Named | None | No |

### -Path

A Forms.json of this computer.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | Named | None | No |

## Examples

### Example 1

```powershell
Get-HMADForm | Format-Table Name, Title, Action, Class
```

The forms.

### Example 2

```powershell
(Get-HMADForm -Name NewUser).Fields
```

The fields of the form New Object - User.

### Example 3

```powershell
Get-HMADForm -Directory (Get-OADUCDirectory) | Where-Object IsChanged
```

The forms the domain changes.

## Outputs

- `HMAD.Form`

## Related

- [Export-HMADForm](export-hmadform.md)
- [Test-HMADForm](test-hmadform.md)
- [All the commands](../commands.md)
