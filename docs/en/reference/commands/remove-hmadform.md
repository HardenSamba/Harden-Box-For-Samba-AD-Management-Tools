# Remove-HMADForm

Removes the Forms.json of the domain: its forms are those of HMAD again.

_The help of the command, as `Get-Help Remove-HMADForm -Full` gives it._

## Syntax

```powershell
Remove-HMADForm [[-Directory] <OADUCDirectory>] [-Server <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Deletes SYSVOL\<domain>\HMAD\Forms.json on the PDC emulator of the domain, or on the domain controller of -Server: the confirmation shows the path. When the domain controller does not answer, nothing is removed. The change is in the audit log (SaveForms). Export-HMADForm -Directory saves the file first.

Samba does not replicate SYSVOL by itself, and a copy of SYSVOL that does not delete leaves the file on the other domain controllers: run the command on each of them (-Server).

## Parameters

### -Directory

Directory of the domain (Get-OADUCDirectory), to use its account or another domain. By default, the domain of -Server, else the domain of the computer.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | No | 1 | None | No |

### -Server

Domain controller whose SYSVOL is changed: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain. A read-only domain controller is refused.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | No | Named | None | No |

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
Remove-HMADForm
```

### Example 2

```powershell
Remove-HMADForm -Server dc2.contoso.com
```

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
