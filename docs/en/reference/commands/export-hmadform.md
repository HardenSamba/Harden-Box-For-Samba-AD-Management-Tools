# Export-HMADForm

Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.

_The help of the command, as `Get-Help Export-HMADForm -Full` gives it._

## Syntax

```powershell
Export-HMADForm [-Path] <string> -Name <string[]> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Directory <OADUCDirectory> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

With -Name, a file to start from: each form with every field it has, its label in each language of the interface, visible, not read only and not required. Change what you want and remove the rest: a field that is not in the file stays as HMAD makes it.

With -Directory, the Forms.json the domain has now, as it is.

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

## Outputs

- `System.IO.FileInfo`

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
