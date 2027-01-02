# La fenêtre HMAD

`Start-HMAD` ouvre HMAD : une seule fenêtre avec tous les outils du module, ceux des stratégies de
groupe et ceux de l'annuaire. La barre de navigation, à gauche, affiche un outil ; l'en-tête donne le
domaine, la langue et le thème, communs à tous ; la barre d'état, en bas, est celle de l'outil
affiché.

```powershell
Import-Module HMAD
Start-HMAD
Start-HMAD -View Users                          # sur les utilisateurs et ordinateurs
Start-HMAD -Server dc.hardenbox.labo -Language en-US
```

![La fenêtre HMAD, sur les stratégies de groupe](../assets/screenshots/hmad-window.fr.png)

## Les outils

| Touches | Outil | `-View` | Ce qu'il fait |
|---|---|---|---|
| Ctrl+1 | Stratégies de groupe | `Gpo` | trois pages, affichées par les boutons au-dessus de l'outil : [Gestion de stratégie de groupe](console.md), les GPO du domaine, leurs liens, paramètres, délégation et sauvegardes, comme GPMC ; [Créateur de filtres WMI](wmi-filter-creator.md) ; [Policy Analyzer](policy-analyzer.md) |
| Ctrl+2 | [Utilisateurs et ordinateurs][users] | `Users` | les utilisateurs, groupes, ordinateurs et unités d'organisation, leurs propriétés, LAPS |
| Ctrl+3 | [Mots de passe][passwords] | `Passwords` | les stratégies de mot de passe affinées (PSO), et celle que reçoit un utilisateur ou un groupe |
| Ctrl+4 | [Délégation][delegation] | `Delegation` | les rôles du domaine, et ce que chaque unité d'organisation délègue et à qui |
| Ctrl+5 | [DNS][dns] | `Dns` | les zones DNS du domaine et leurs enregistrements |
| Ctrl+6 | [DHCP][dhcp] | `Dhcp` | les serveurs DHCP, leurs étendues, réservations, options et baux |
| Ctrl+7 | [Sites et services][sites] | `Sites` | les sites de la forêt, leurs sous-réseaux, leurs liens et la réplication entre eux |
| Ctrl+8 | [Éditeur AD][editor] | `Editor` | tous les objets et attributs de l'annuaire, comme les montre Modification ADSI |
| Ctrl+9 | Journal d'audit | `Audit` | deux pages : ce qui a été modifié dans l'[annuaire][directory-audit], et dans les [stratégies de groupe](audit-log.md) |
| Ctrl+0 | [Configuration][directory-configuration] | `Configuration` | les réglages des outils de l'annuaire pour le domaine ; ceux des stratégies de groupe sont dans **Paramètres**, dans Gestion de stratégie de groupe ([configuration centrale](configuration.md)) |

![La fenêtre HMAD, sur les utilisateurs et ordinateurs](../assets/screenshots/hmad-users.fr.png)

- **Un outil s'ouvre la première fois qu'il est choisi**, et dit pendant ce temps qu'il lit le
  domaine. Il reste ensuite comme vous l'avez laissé quand un autre est affiché : la sélection, une
  recherche, ce qui est saisi et pas enregistré.
- **Un outil qui ne s'ouvre pas** dit pourquoi dans sa page, avec **Réessayer** et la ligne qui
  [choisit un autre domaine](#change-the-domain) ; les autres continuent.
- F5 relit le domaine dans **Gestion de stratégie de groupe** et dans les outils de l'annuaire, sauf
  **Journal d'audit** et **Configuration** ; Ctrl+F cherche dans **Gestion de stratégie de groupe** et
  dans **Utilisateurs et ordinateurs**.
- Fermer la fenêtre ferme tous les outils. Des modifications de l'outil **Configuration** non
  enregistrées la gardent ouverte une première fois et le disent ; un magasin central en cours
  d'écriture la garde ouverte jusqu'à la fin. Ce qui est saisi et pas enregistré dans les autres outils
  est perdu.

## Le domaine

HMAD s'ouvre sur le domaine de l'ordinateur. `-DomainName` en choisit un autre : HMAD trouve ses contrôleurs de
domaine dans le DNS, et travaille sur son émulateur PDC quand il répond. `-Server` choisit le contrôleur de domaine,
par son nom DNS ; `-Credential` et `-UseSsl`, le compte et LDAPS. Quand l'ordinateur n'est dans aucun domaine, les
outils montrent un annuaire d'exemple, dont les modifications restent en mémoire.

### Changer de domaine ou de contrôleur de domaine { #change-the-domain }

La ligne en haut de chaque outil dit sur quel domaine et sur quel contrôleur de domaine il travaille. **Modifier...**
l'ouvre :

![La barre de la connexion, ouverte](../assets/screenshots/83-change-dc.fr.png)

- **Domaine** : le nom DNS d'un domaine, le même ou un autre.
- **Contrôleur de domaine** : *Émulateur PDC (automatique)*, ou un des contrôleurs trouvés pour le domaine saisi.
  *Un autre, par son nom* prend le nom d'un contrôleur qui n'est pas dans la liste.
- **Se connecter**, ou Entrée, lit le domaine et le montre dans l'outil, qui reste ouvert. **Annuler**, ou Échap, ferme
  la barre.

À savoir :

- **Chaque outil a sa propre connexion.** Deux outils peuvent travailler sur deux domaines : chacun écrit dans le sien,
  avec la configuration et le journal d'audit de ce domaine. L'en-tête et le titre de la fenêtre disent où travaille
  l'outil affiché. Un outil ouvert pour la première fois part de la connexion de l'outil affiché avant lui.
- **L'outil garde son domaine quand l'autre ne peut pas être lu**, et la barre dit pourquoi.
- **Le changement est refusé quand quelque chose est en cours** : une fenêtre ouverte depuis l'outil, une opération qui
  tourne, une GPO en cours de modification. Des modifications de **Configuration** non enregistrées le refusent une
  première fois ; **Se connecter** de nouveau les abandonne.
- **Le compte reste le même** : celui de la session, ou celui de `-Credential`, que la barre nomme.
- F5 relit le domaine depuis le même contrôleur de domaine.
- Les outils dans leur propre fenêtre ont la même barre. Les serveurs DHCP donnés par `-DhcpServer` et un journal
  d'audit ouvert depuis un dossier (`-Path`) ne sont d'aucun domaine : pas de barre. `Show-PSOManagerAvalonia` n'en a
  pas non plus.

Quand le domaine n'a pas de magasin central et que votre compte l'administre, l'outil Stratégies de
groupe propose de le créer : voir
[le magasin central](../getting-started/installation.md#central-store-proposed).

Quand il manque un réglage des partitions DNS (`msDS-SDReferenceDomain`, que Samba n'écrit pas quand il
crée un domaine) et que votre compte peut l'écrire, un bandeau recommande la commande
`Repair-OADUCDnsPartition` : sans ce réglage, un contrôleur de domaine Windows refuse les nouveaux noms
DNS. Le bandeau concerne le domaine de l'outil affiché. La commande est facultative, et HMAD n'écrit rien de lui-même. **Copier la commande** la prend pour la
lancer dans une autre fenêtre PowerShell, **Plus tard** ferme le bandeau jusqu'au prochain démarrage, et
**Ne plus recommander** le ferme pour de bon pour ce domaine.

## Les formulaires

Les champs des formulaires peuvent être ceux du domaine : d'autres libellés, des champs obligatoires, en lecture seule ou
masqués, des attributs ajoutés, des listes et des valeurs calculées par une commande PowerShell. Un fichier de SYSVOL
le dit à chaque HMAD : voir [Formulaires du domaine](forms.md). `-FormPath` essaie d'abord un fichier de cet
ordinateur, et `-FormCommand` dit si les commandes des formulaires s'exécutent.

## Langue et thème

- **La liste des langues** (English, Français) change la langue de tous les outils. La fenêtre est
  refaite sur l'outil affiché et le domaine où il travaille, et les autres outils repartent de là : HMAD
  demande d'abord, car ce qui est saisi et n'est pas enregistré est perdu. **Au prochain démarrage** laisse la fenêtre telle quelle et
  enregistre seulement le choix. Il est gardé dans les paramètres de l'utilisateur, `Start-HMAD`
  démarre dessus la fois suivante ; `-Language` en choisit une autre.
- **Mode sombre / Mode clair** change le thème de tous les outils et des fenêtres qu'ils ouvrent. Le
  choix est aussi gardé dans les paramètres de l'utilisateur, et les fenêtres de HMAD ouvertes dans
  d'autres sessions PowerShell le suivent en une seconde.

![La fenêtre HMAD en mode sombre](../assets/screenshots/hmad-window-dark.fr.png)

## Un outil dans sa propre fenêtre

Chaque outil a toujours sa commande, qui l'ouvre seul, dans sa propre fenêtre, avec des paramètres que
`Start-HMAD` n'a pas (un dossier de fichiers ADMX, un fichier à ouvrir...) :

| Commande | Outil |
|---|---|
| `Show-GPOManagerAvalonia` | [Gestion de stratégie de groupe](console.md) |
| `Show-WmiFilterCreatorAvalonia` | [Créateur de filtres WMI](wmi-filter-creator.md) |
| `Show-PolicyAnalyzerAvalonia` | [Policy Analyzer](policy-analyzer.md) |
| `Show-PSOManagerAvalonia` | [les stratégies de mot de passe](password-policies.md), la console venue de HGPM |
| `Show-AuditLogAvalonia` | [le journal d'audit des stratégies de groupe](audit-log.md) |
| `Show-OADUCUsersAndComputers`, `Show-OADUCPasswordSettings`, `Show-OADUCDelegation`, `Show-OADUCDnsManager`, `Show-OADUCDhcpManager`, `Show-OADUCSitesAndServices`, `Show-OADUCDirectoryEditor`, `Show-OADUCAuditLog`, `Show-OADUCConfiguration` | les [outils de l'annuaire][directory] |

Une telle commande, comme `Start-HMAD`, rend la main une fois sa fenêtre fermée. Une session
PowerShell a une seule fenêtre `Start-HMAD` ; une autre session peut en ouvrir une autre.

## Start-HGPM et Start-OADUC

Les deux lanceurs à tuiles de HGPM et d'OADUC n'existent plus : `Start-HGPM` et `Start-OADUC` sont des
alias de `Start-HMAD`, avec les mêmes paramètres. `Start-HGPM` ouvre la fenêtre sur les stratégies de
groupe, `Start-OADUC` sur les utilisateurs et ordinateurs.

## À propos { #a-propos }

**À propos**, à droite de l'en-tête, dit de quel HMAD il s'agit : la version du module et le dossier
d'où il tourne, les add-ons qui ne sont pas chargés et pourquoi, la version de PowerShell et le
système. Il mène au code source de HMAD, aux deux projets dont il est issu,
[HGPM](https://github.com/JM2K69/PSGPOTools) et [OADUC](https://github.com/JM2K69/OADUC), et à
[hardenad.net](https://hardenad.net/). Les liens s'ouvrent dans le navigateur du système ;
**Fermer**, ou Échap, revient à l'outil.

[users]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/users-and-computers/
[passwords]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/password-settings/
[delegation]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/delegation/
[dns]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/dns/
[dhcp]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/dhcp/
[sites]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/sites-and-services/
[editor]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/directory-editor/
[directory-audit]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/features/audit-log/
[directory-configuration]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/reference/configuration/
[directory]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/
