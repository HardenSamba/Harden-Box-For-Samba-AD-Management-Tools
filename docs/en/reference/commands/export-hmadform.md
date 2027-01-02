# Export-HMADForm

Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.

_The help of the command, as `Get-Help Export-HMADForm -Full` gives it._

## Syntax

```powershell
Export-HMADForm [-Path] <string> -Name <string[]> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Directory <OADUCDirectory> [-Server <Object>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Server <Object> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

With -Name, a file to start from: each form with every field it has, its label in each language of the interface, visible, not read only and not required. Change what you want and remove the rest: a field that is not in the file stays as HMAD makes it.

With -Directory or -Server, the Forms.json the domain has now, as it is, on its PDC emulator or on the domain controller of -Server: the one Import-HMADForm replaces.

Test-HMADForm checks the file, Start-HMAD -FormPath tries it, Import-HMADForm gives it to the domain.

## Parameters

### -Path

The file to write.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | 1 | None | No |

### -Name

The names of the forms; * and ? make a pattern (Get-HMADForm gives them).

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | Yes | Named | None | No |

### -Directory

Directory of the domain (Get-OADUCDirectory) whose Forms.json is saved.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | Yes | Named | None | No |

### -Server

Domain controller whose Forms.json is saved: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain of -Directory.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `Object` | No | Named | None | No |

### -Force

Replaces a file that exists.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `SwitchParameter` | No | Named | None | No |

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
Export-HMADForm -Name NewUser, UserProperties -Path ./Forms.json
```

### Example 2

```powershell
Export-HMADForm -Directory (Get-OADUCDirectory) -Path ./Forms.json -Force
```

Saves the forms of the domain, before another file replaces them.

### Example 3

```powershell
Export-HMADForm -Server dc2.contoso.com -Path ./Forms-dc2.json
```

Saves the forms this domain controller has.

## Outputs

- `System.IO.FileInfo`

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
