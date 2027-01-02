# Move-HMADConfiguration

Moves the configuration of the domain to the folder HMAD of SYSVOL, from those of HMAD until 1.0.0-preview4, HGPM and OADUC.

_L'aide de la commande, telle que `Get-Help Move-HMADConfiguration -Full` la donne (en anglais)._

## Syntaxe

```powershell
Move-HMADConfiguration [[-Directory] <OADUCDirectory>] [-Server <Object>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Description

HMAD has one folder in SYSVOL, SYSVOL\<domain>\HMAD. Until 1.0.0-preview4, its configuration was in two others, which are still read while the new files are not there:

- PSGPOTools\Configuration.psd1, of the GPO console, becomes HMAD\GroupPolicy.psd1.
- OADUC\Configuration.psd1, of the AD editor, becomes HMAD\Directory.psd1.

Update every console of the domain first: an older one does not read the new files, it would have the defaults (no approval workflow, no central audit log). Then run this command once, as an administrator of the domain, before the next change of the configuration. An older console of an administrator makes an empty PSGPOTools\Configuration.psd1 again when it starts: once it is updated, run the command again, which deletes a former file that holds no setting.

Each file is copied as it is, read back and compared, and only then the former one is deleted, with its folder when nothing else is in it. A new file that is already there with another content is the one in use: nothing is changed (Conflict). Compare both, then delete the former one, or replace the new one with it (-Force). The permissions of the former folders are not copied: the commands of Forms.json, in the same folder, run in the session of administrators, and a right given on a former folder must not apply to them.

Samba does not replicate SYSVOL by itself, and a copy of SYSVOL that does not delete leaves the former files on the other domain controllers: run the command on each of them (-Server). It does nothing where nothing is left to move. Each file moved is in the audit log (SaveConfiguration).

## Paramètres

### -Directory

Directory of the domain (Get-OADUCDirectory). By default, the domain of -Server, else the domain of the computer.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Non | 1 | Aucune | Non |

### -Server

Domain controller whose SYSVOL is changed: its DNS name, or an object of Get-ADDomainController. By default, the PDC emulator of the domain. A read-only domain controller is refused.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `Object` | Non | Nommé | Aucune | Non |

### -Force

Replaces a new file that is already there with another content by the former one: what was changed in the new one is lost.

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
Move-HMADConfiguration -WhatIf
```

### Exemple 2

```powershell
Move-HMADConfiguration
```

### Exemple 3

```powershell
# Each domain controller, when SYSVOL is not replicated
Get-ADDomainController -Filter * | Where-Object { -not $_.IsReadOnly } | ForEach-Object { Move-HMADConfiguration -Server $_ -Confirm:$false }
```

## Sorties

- `HMAD.ConfigurationMove: an object by file, with Name, Server, From, To, State and Message. State:
Moved; AlreadyThere (the new file is there, and the former one is not needed); None (the domain has none); Conflict (both
files are there and differ: nothing is changed); Copied (the new file is there, the former one
could not be deleted); Skipped (-WhatIf, or not confirmed); Failed.`

## Voir aussi

- [Get-PSGPOConfiguration](get-psgpoconfiguration.md)
- [Toutes les commandes](../commands.md)
