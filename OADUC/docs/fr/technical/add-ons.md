# Add-ons

Un add-on est un module installé à côté de HMAD qui le complète. HMAD n'en a jamais besoin : un
add-on absent, ou qui ne peut pas être chargé, laisse les consoles telles qu'elles sont.

Cette page décrit les add-ons de la partie annuaire de HMAD. La partie stratégies de groupe a ses
propres points d'accroche, qu'un add-on enregistre avec `Register-PSGPOAddOn` ; ils sont sur
[sa page](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/technical/add-ons/).
Le même add-on peut s'enregistrer pour l'annuaire, pour les stratégies de groupe, ou pour les deux.

Un add-on fait pour le module OADUC (`OADUC.<nom>`, étiquette `OADUCAddOn`) n'est pas vu par HMAD :
donnez-lui le nom, l'étiquette et le module exigé de cette page. Ses points d'accroche restent tels
quels.

## Ce qui fait d'un module un add-on

- Son nom est `HMAD.<nom>` (`HMAD.Contoso`).
- Son manifeste le marque `HMADAddOn` (`PrivateData.PSData.Tags`).
- Il exige HMAD (`RequiredModules`) : la version qui a les points d'accroche qu'il utilise, ou une
  plus récente. La façon dont il l'exige dit comment les deux se mettent à jour (voir
  [Versions](#versions)).
- Quand il est importé, il s'enregistre avec
  [`Register-OADUCAddOn`](../reference/commands/register-oaducaddon.md), en donnant le
  **contrat** des points d'extension pour lequel il a été fait, et ses points d'accroche.

```powershell
# HMAD.Contoso.psd1
@{
    RootModule      = 'HMAD.Contoso.psm1'
    ModuleVersion   = '1.0.0'
    RequiredModules = @(@{ ModuleName = 'HMAD'; ModuleVersion = '1.0.0' })
    PrivateData     = @{ PSData = @{ Tags = @('HMADAddOn') } }
}
```

```powershell
# HMAD.Contoso.psm1 : sa version est lue dans son manifeste
Register-OADUCAddOn -Name 'HMAD.Contoso' -Contract 1 -Edition 'Contoso' -WindowLogo {
    param($Kind)
    Join-Path $PSScriptRoot "$Kind.png"
}
```

## Comment HMAD les charge

HMAD cherche les add-ons installés (`Get-Module -ListAvailable HMAD.*`, la version la plus
récente de chacun de ceux marqués `HMADAddOn`) la première fois que quelque chose en a besoin :
une fenêtre (son logo), la barre d'état, une modification du domaine, une ligne du journal
d'audit. Il le fait une fois dans chaque processus, et les importe dans la session : les outils de la
fenêtre de `Start-HMAD`, qui tournent dans un seul processus, les partagent.

| État | Pourquoi | Ce que font les consoles |
|---|---|---|
| Loaded | il s'est enregistré avec le contrat de ce HMAD | elles appellent ses points d'accroche et montrent sa version |
| Refused | fait pour un autre contrat, ou pour une autre version de HMAD que celle chargée (voir [Versions](#versions)) : jamais importé | elles s'ouvrent sans lui |
| Failed | il ne peut pas être importé (une erreur), ou ne s'est pas enregistré | elles s'ouvrent sans lui |

Un add-on laissé de côté est signalé dans le journal technique et dans **À propos** de la fenêtre de
`Start-HMAD`, avec la raison. `OADUC_NO_ADDON=1` n'en charge aucun pour l'annuaire,
`PSGPOTOOLS_NO_ADDON=1` aucun pour les stratégies de groupe (les tests posent les deux).

Le premier contrat, celui d'OADUC 0.1.0 et de HMAD 1.0.0, est le **1**. Il change quand un point
d'accroche change ou disparaît, de sorte qu'un add-on fait pour lui ne marcherait plus : un add-on
fait pour un autre contrat est refusé avec un message qui dit quel paquet installer, jamais avec une erreur dans une
console. Un point d'accroche **ajouté** garde le contrat : les add-ons faits avant lui marchent
comme avant, et celui qui l'utilise exige la version de HMAD qui l'a.

## Les points d'accroche du contrat 1

Chaque point d'accroche est un scriptblock, appelé dans un try : une erreur, ou rien de renvoyé,
laisse ce que fait HMAD tel quel (une erreur est signalée dans le journal technique).

| Point d'accroche | Appelé avec | Renvoie | Où |
|---|---|---|---|
| `WindowLogo` | `Icon` ou `Header` | le chemin d'une image | `Icon` : l'icône de chaque fenêtre (barre de titre, barre des tâches) ; `Header` : l'image de l'en-tête des fenêtres, affichée en 44 x 44. L'en-tête de la fenêtre de `Start-HMAD` prend l'image du point d'accroche du même nom de `Register-PSGPOAddOn` |
| `BeforeChange` | l'annuaire du domaine | rien ; **une erreur refuse la modification** | avant chaque modification du domaine faite par son annuaire : la configuration du domaine, et les modifications des [utilisateurs et ordinateurs](../features/users-and-computers.md) (nouveaux objets, comptes et mots de passe, renommer, déplacer, supprimer, la protection, les membres des groupes), et les stratégies de mot de passe affinées |
| `AuditEntry` | la ligne du journal d'audit, avant son écriture | rien : il ajoute à `$Entry.Details` | chaque ligne du [journal d'audit](../features/audit-log.md), et du journal du système |

`WindowLogo` est appelé une fois par sorte dans un processus. Un chemin qui n'est pas un fichier
garde le logo de HMAD. Avec plusieurs add-ons, le premier qui donne un fichier l'emporte.

### Une valeur avant chaque modification

Un add-on peut refuser une modification sans une valeur qu'il demande (`BeforeChange`), et écrire
cette valeur dans chaque ligne du journal d'audit (`AuditEntry`) : un ticket de changement, par
exemple.

```powershell
Register-OADUCAddOn -Name 'HMAD.Contoso' -Contract 1 -BeforeChange {
    param($Directory)
    if (-not $env:CONTOSO_TICKET) { throw 'Saisissez d''abord le ticket du changement.' }
} -AuditEntry {
    param($Entry)
    $Entry.Details['Ticket'] = $env:CONTOSO_TICKET
}
```

`BeforeChange` n'est appelé que pour le domaine, pas pour un annuaire en mémoire (un exemple, un
fichier lu). Contrairement aux autres points d'accroche, son erreur est le refus : rien n'est
écrit, son message est celui que le compte lit, et le journal technique dit quel add-on a refusé.
`AuditEntry` reçoit la ligne sous forme de dictionnaire (`Format`, `Time`, `Domain`, `Account`,
`Action`, `Target`, `Details`...) : il ajoute ce qu'il sait de la modification à
`$Entry.Details`, une copie, pas la table de l'appelant. Le journal du système reçoit la ligne
qu'il a complétée. Un add-on qui échoue laisse la ligne telle qu'elle était.

Une console peut faire ses opérations longues dans un worker : un runspace à lui, avec son propre
import de HMAD et des add-ons
([l'interface](user-interface.md#les-operations-longues-en-arriere-plan)). Une modification faite
là interroge les add-ons du worker. Une valeur que l'add-on garde pour le processus (une variable
d'environnement du processus) est vue des deux ; une variable de son module ne l'est pas.

### Réglages pour le domaine

Un add-on garde ses réglages pour le domaine dans la configuration du domaine, `AddOns.<nom>`
([configuration](../reference/configuration.md)) : toutes les consoles du domaine les lisent, seul
un administrateur du domaine les écrit.
[`Get-OADUCAddOnConfiguration -Name Contoso`](../reference/commands/get-oaducaddonconfiguration.md)
en donne une copie (`-Directory` : ceux de son domaine), et
[`Save-OADUCAddOnConfiguration -Directory $Directory -Name Contoso -Settings @{ ... }`](../reference/commands/save-oaducaddonconfiguration.md)
les écrit (`$null` les retire), les autres réglages tels que le domaine les a, dans le journal
d'audit comme toute configuration enregistrée. HMAD les garde tels quels : l'add-on vérifie les
siens.

```powershell
Register-OADUCAddOn -Name 'HMAD.Contoso' -Contract 1 -BeforeChange {
    param($Directory)
    $Settings = Get-OADUCAddOnConfiguration -Name Contoso -Directory $Directory
    if ($Settings.Required -and -not $env:CONTOSO_TICKET) { throw 'Saisissez d''abord le ticket du changement.' }
}
```

### La langue de l'interface

Un add-on donne ses textes dans la langue de la console :
[`Get-OADUCInterfaceLanguage`](../reference/commands/get-oaducinterfacelanguage.md) la donne
(`en-US`, `fr-FR`), et `-ListAvailable` les langues qu'a HMAD. Le message de l'erreur de
`BeforeChange` s'affiche tel que l'add-on l'écrit. Hors d'une console, les commandes restent en
anglais, comme celles de PowerShell.

```powershell
$Texts = @{ 'en-US' = 'Type the ticket of the change first.'; 'fr-FR' = "Saisissez d'abord le ticket du changement." }
$Text = $Texts[(Get-OADUCInterfaceLanguage)]
if (-not $Text) { $Text = $Texts['en-US'] }
```

Ces trois commandes et `Register-OADUCAddOn` sont l'API des add-ons, en plus de leurs points
d'accroche et des commandes de HMAD : un add-on qui a sa propre vie n'utilise qu'elles, jamais
l'intérieur du module, pour qu'une mise à jour de HMAD le laisse fonctionner.

## Versions

Un add-on n'arrête jamais les mises à jour de HMAD, qui sont lues dans ses releases sur GitHub. La
façon dont son manifeste exige HMAD dit comment les deux se mettent à jour :

| Son manifeste exige | L'add-on | Les mises à jour |
|---|---|---|
| une version minimale : `@{ ModuleName = 'HMAD'; ModuleVersion = '1.0.0' }` | est publié à part, dans un dépôt PSResourceGet (la PowerShell Gallery, ou celui de votre entreprise) | HMAD propose ses propres releases ; sa commande ouvre la release, puis met à jour les add-ons installés depuis un dépôt : `Update-PSResource -Name HMAD.Contoso` |
| une seule version : `@{ ModuleName = 'HMAD'; RequiredVersion = '1.0.0' }` | vient dans un paquet qui apporte ce HMAD, testé avec lui | HMAD se met à jour avec le paquet de l'add-on : les consoles ne proposent jamais de release |

Un add-on publié à part exige une version **minimale** : la première version de HMAD qui a les points
d'accroche qu'il utilise. Un point d'accroche ajouté garde le contrat : les versions de HMAD qui
suivent laissent l'add-on fonctionner. `MaximumVersion` est respecté aussi, pour un add-on qui connaît
la version de HMAD qu'il ne prend plus.

Un add-on qui vient dans un paquet exige **une seule** version de HMAD. Sa version est celle de
HMAD avec un quatrième nombre à lui : `HMAD.Contoso` `1.0.0.1` est fait pour HMAD `1.0.0`, et
une nouvelle version de HMAD amène un nouveau paquet de l'add-on.

Un add-on qui ne prend pas le HMAD chargé est refusé **avant** d'être importé, avec la raison dans
le journal technique et dans **À propos** de la fenêtre :

- une seule version, autre que celle chargée : installez le paquet de l'add-on fait pour elle ;
- une version minimale plus récente que celle chargée : mettez HMAD à jour ;
- une version maximale plus ancienne que celle chargée : mettez l'add-on à jour.

Importé, un tel add-on ferait charger par PowerShell le HMAD qu'il exige à côté de celui de la
session, quand les versions d'avant sont gardées à côté de la nouvelle : deux HMAD dans une même
session.

Avec des add-ons chargés, HMAD montre leurs versions à côté de la sienne
(`HMAD 1.0.0 + Contoso 1.0.0`) dans la version de la barre d'état. Son import nomme les add-ons
installés. [`Test-OADUCUpdate`](../reference/commands/test-oaducupdate.md) donne les add-ons qui
suivent un dépôt dans `AddOns`, chacun avec sa version installée et la dernière (dans `-Repository`,
sinon la PowerShell Gallery), et l'add-on dont le paquet apporte HMAD dans `Package`.
