# Test-HMADForm

Says whether a Forms.json can be used, form by form.

_The help of the command, as `Get-Help Test-HMADForm -Full` gives it._

## Syntax

```powershell
Test-HMADForm [-Path] <string> [-Directory <OADUCDirectory>] [<CommonParameters>]
```

## Description

Reads a Forms.json as HMAD does and gives one object by form of the file: its name, whether it is valid, and its first problem. A file that cannot be read at all gives one object, without a name.

-Directory checks the attributes added to the forms with the schema of its forest too.

The commands of the file are read, never run: Start-HMAD -FormPath tries them in the windows.

## Parameters

### -Path

The file.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `String` | Yes | 1 | None | No |

### -Directory

Directory of the domain (Get-OADUCDirectory) whose schema has the attributes.

| Type | Required | Position | Default value | Accepts pipeline input |
|---|---|---|---|---|
| `OADUCDirectory` | No | Named | None | No |

## Examples

### Example 1

```powershell
Test-HMADForm -Path ./Forms.json
```

### Example 2

```powershell
Test-HMADForm -Path ./Forms.json -Directory (Get-OADUCDirectory) | Where-Object IsValid -EQ $false
```

## Outputs

- `HMAD.FormTest`

## Related

- [Import-HMADForm](import-hmadform.md)
- [All the commands](../commands.md)
