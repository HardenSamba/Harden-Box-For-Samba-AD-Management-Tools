# Remove-HMADForm

Removes the Forms.json of the domain: its forms are those of HMAD again.

_The help of the command, as `Get-Help Remove-HMADForm -Full` gives it._

## Syntax

```powershell
Remove-HMADForm [-Directory] <OADUCDirectory> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Deletes SYSVOL\<domain>\HMAD\Forms.json on the domain controller of -Directory. The change is in the audit log (SaveForms). Export-HMADForm -Directory saves the file first.

## Parameters

### -Directory

Directory of the domain (Get-OADUCDirectory).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | 1 | None | No |

### -WhatIf

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

### -Confirm

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

## Examples

### Example 1

```powershell
Remove-HMADForm -Directory (Get-OADUCDirectory)
```

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
