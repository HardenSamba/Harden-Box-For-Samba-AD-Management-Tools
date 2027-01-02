# Get-OADUCConfiguration

Shows the configuration of HMAD for the domain, and where it comes from.

_L'aide de la commande, telle que `Get-Help Get-OADUCConfiguration -Full` la donne (en anglais)._

## Syntaxe

```powershell
Get-OADUCConfiguration [[-Directory] <OADUCDirectory>] [[-Server] <string>] [<CommonParameters>]
```

## Description

The configuration is the Resources/Configuration.psd1 of the module (every setting with its default, commented), with over it the configuration of the domain: Directory.psd1 in SYSVOL\<domain>\HMAD on the domain controller, which holds only the settings it changes (while it is not there, the file of HMAD until 1.0.0-preview4, SYSVOL\<domain>\OADUC\Configuration.psd1: Move-HMADConfiguration). It is the same for every console of the domain, and only the administrators of the domain can write it (SYSVOL: Authenticated Users read it); there is no configuration of the user. It is read as data, never run; one that cannot be read or holds a wrong value is reported and left out.

The configuration in use is the one of the last domain read (Get-OADUCDirectory, the window, or a command given -Directory); -Directory or -Server reads another one.

It sets the central audit log (Audit), the technical log (Log), the version of HMAD the consoles need (Console), what the consoles show (View), and the settings of the add-ons (AddOns).

## Paramètres

### -Directory

Directory of the domain (Get-OADUCDirectory).

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `OADUCDirectory` | Non | 1 | Aucune | Non |

### -Server

Domain controller to read the domain from, without -Directory.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 2 | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Get-OADUCConfiguration -Server dc1.contoso.com
```

### Exemple 2

```powershell
# An administrator of the domain: the central audit log on a share
$Path = (Get-OADUCConfiguration -Server dc1.contoso.com).DomainPath
Set-Content -Path $Path -Value "@{ Audit = @{ Path = '\\files\ad-audit' } }"
```

## Sorties

- `System.Management.Automation.PSObject`

## Voir aussi

- [Toutes les commandes](../commands.md)
