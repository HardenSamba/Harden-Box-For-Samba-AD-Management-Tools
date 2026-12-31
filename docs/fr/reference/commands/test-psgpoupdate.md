# Test-PSGPOUpdate

Tells whether a newer version of HMAD, or of its add-ons, is published.

_L'aide de la commande, telle que `Get-Help Test-PSGPOUpdate -Full` la donne (en anglais)._

## Syntaxe

```powershell
Test-PSGPOUpdate [[-Repository] <string>] [-Prerelease] [-Quiet] [<CommonParameters>]
```

## Description

Compares the version of HMAD loaded in the session with the latest release of its repository on GitHub, as semantic versions: a prerelease comes before its release (1.0.0-preview1 before 1.0.0), and the prereleases sort by their label (alpha, beta, rc). -Repository gives a repository of PSResourceGet your company runs instead.

The prereleases count when the version loaded is one, or with -Prerelease; a stable version is otherwise only compared with the stable ones. The result gives the command that updates HMAD: Update-PSResource or Update-Module when it was installed from the PowerShell Gallery, apt when it was from its APT repository, else its release opened in the browser; with -Repository, Update-PSResource when HMAD was installed from it and Install-PSResource otherwise.

The add-ons installed that follow a repository (their manifest requires a minimum version of HMAD, ModuleVersion) are compared too, in AddOns, with the one of -Repository, else the PowerShell Gallery. An add-on whose package brings HMAD (its manifest requires one version of HMAD only, RequiredVersion) is named in Package: HMAD is updated with that package, so UpdateAvailable is false and no command is given.

Nothing is installed: the command only reads what is published.

## Paramètres

### -Prerelease

Takes the prereleases into account, even when the version loaded is stable.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Quiet

Returns $true when a newer version of HMAD or of an add-on is published, $false otherwise, instead of the details.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `SwitchParameter` | Non | Nommé | Aucune | Non |

### -Repository

Repository of PSResourceGet to look in (Get-PSResourceRepository), instead of the releases of HMAD on GitHub.

| Type | Obligatoire | Position | Valeur par défaut | Accepte le pipeline |
|---|---|---|---|---|
| `String` | Non | 1 | Aucune | Non |

## Exemples

### Exemple 1

```powershell
Test-PSGPOUpdate
```

### Exemple 2

```powershell
(Test-PSGPOUpdate).AddOns
```

### Exemple 3

```powershell
if (Test-PSGPOUpdate -Repository Internal -Quiet) { Update-PSResource -Name HMAD -Repository Internal }
```

## Sorties

- `PSGPOTools.Update`

## Voir aussi

- [Toutes les commandes](../commands.md)
