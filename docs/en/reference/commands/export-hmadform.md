# Export-HMADForm

Writes a Forms.json to change: the forms of HMAD as they are, or those of the domain.

_The help of the command, as `Get-Help Export-HMADForm -Full` gives it._

## Syntax

```powershell
Export-HMADForm [-Path] <string> [-Name <string[]>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Directory <OADUCDirectory> [-Server <Object>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
Export-HMADForm [-Path] <string> -Server <Object> [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

Without -Directory and -Server, a file to start from: every form, or those of -Name, as HMAD makes it. Its tabs in their order, with their name in each language of the interface; each of its fields, with its tab, its label in each language, visible, not read only and not required. A field the window requires itself has no "required", and one whose label the window writes by what is chosen has no label. Such a file changes nothing: change what you want and remove the rest, what is not in the file stays as HMAD makes it.

With -Directory or -Server, the Forms.json the domain has now, as it is, on its PDC emulator or on the domain controller of -Server: the one Import-HMADForm replaces.

Test-HMADForm checks the file, Start-HMAD -FormPath tries it, Import-HMADForm gives it to the domain.

## Parameters

### -Path

The file to write.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | 1 | None | No |

### -Name

The names of the forms; * and ? make a pattern (Get-HMADForm gives them). Every form by default.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String[]` | No | Named | `*` | No |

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
Export-HMADForm -Path ./Forms.default.json
```

Every form of HMAD as it is.

### Example 2

```powershell
Export-HMADForm -Name NewUser, UserProperties -Path ./Forms.json
```

### Example 3

```powershell
Export-HMADForm -Directory (Get-OADUCDirectory) -Path ./Forms.json -Force
```

Saves the forms of the domain, before another file replaces them.

### Example 4

```powershell
Export-HMADForm -Server dc2.contoso.com -Path ./Forms-dc2.json
```

Saves the forms this domain controller has.

## Outputs

- `System.IO.FileInfo`

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
