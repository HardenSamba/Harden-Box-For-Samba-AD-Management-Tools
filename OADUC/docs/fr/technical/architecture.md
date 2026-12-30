# Architecture

HMAD réunit deux modules : HGPM (les stratégies de groupe, `*-PSGPO*`) et OADUC (l'annuaire,
`*-OADUC*`). Les sources de chacun restent à leurs chemins, pour que ce que publient leurs projets
puisse encore être fusionné. Cette page décrit l'annuaire ; la
[page du site principal](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/technical/architecture/)
décrit les stratégies de groupe et la fenêtre de `Start-HMAD`.

## Le dépôt

```text
OADUC/                  l'annuaire (issu d'OADUC)
  Code/
    Classes/            classes PowerShell : le modèle (l'annuaire d'un domaine et ses conteneurs),
                        la plateforme, descripteurs de sécurité, SID connus, les lignes des fenêtres
    Functions/Private/  l'implémentation : LDAP, SYSVOL, configuration, journaux, journal d'audit,
                        add-ons, mises à jour, langues, le runtime Avalonia et les fenêtres…
    Functions/Public/   les commandes *-OADUC*
  CI/tests/             ses tests Pester (et leurs fixtures)
  docs/                 cette documentation (en, fr, assets)
Code/                   les stratégies de groupe (issues de HGPM), dans les mêmes dossiers
  HMAD/                 ce qu'ajoute HMAD : Start-HMAD et sa fenêtre, qui héberge les consoles des deux
CI/
  03_Build.ps1          construit le module depuis Code/, OADUC/Code/ et Code/HMAD/
  03_postContent.ps1    la fin du module : ce que dit son import
  Invoke-Tests.ps1      construit le module et lance les tests des deux parties
  tests/                les tests des stratégies de groupe, et ceux de HMAD (HMAD.*.tests.ps1)
HMAD/
  HMAD.psd1             le manifest (FunctionsToExport écrit par le build)
  HMAD.psm1             construit : les classes, puis les fonctions privées et publiques (jamais modifié à la main)
  Avalonia/             Get-AvaloniaBinaries.ps1, et bin/ (le runtime, non versionné)
  Resources/, Samples/  ceux des stratégies de groupe
  OADUC/Resources/      Configuration.psd1, AvaloniaPackages.json, Strings/ (fr-FR.psd1), Icons/, oaduc.png
  OADUC/Samples/        Directory.sample.json (un annuaire en mémoire)
```

Dans les pages de cette documentation, `Resources/` et `Samples/` sont ceux de `HMAD/OADUC/`.

`CI/03_Build.ps1` concatène les classes des trois sources, leurs fonctions privées, leurs fonctions
publiques, puis `CI/03_postContent.ps1` dans `HMAD.psm1`, et écrit les fonctions publiques dans le
manifest. Il s'arrête quand deux sources définissent la même fonction ou la même classe. La
construction est reproductible : pas de date, les fichiers dans l'ordre de leurs noms (ordinal),
des fins de ligne LF, de l'UTF-8 sans BOM, pour que les mêmes sources donnent les mêmes octets sur
tout ordinateur ([installation hors ligne](../getting-started/offline.md)). Le module s'appelle
toujours `HMAD`, quel que soit le nom du dossier du dépôt.

## Les couches

```mermaid
flowchart TB
    subgraph UI[Fenêtres - Avalonia]
        host[Start-HMAD<br/>une fenêtre, une page par console]
        window[Show-OADUCUsersAndComputers<br/>et les autres consoles<br/>XAML lu à l'exécution]
    end
    subgraph Commands[Commandes publiques]
        cmds[Get-OADUCDirectory, Get-OADUCConfiguration,<br/>Get-OADUCAuditLog, Save-OADUCAddOnConfiguration<br/>et les autres commandes OADUC]
    end
    subgraph Model[Modèle - classes]
        dir[OADUCDirectory<br/>en mémoire]
        ldapdir[OADUCLdapDirectory<br/>un domaine]
    end
    subgraph Domain[Le domaine]
        ldap[LDAP<br/>System.DirectoryServices.Protocols]
        sysvol[SYSVOL<br/>UNC / smbclient]
    end
    audit[Journal d'audit<br/>un dossier, ou un partage :<br/>UNC / smbclient / bindings Python]
    host --> window
    window --> dir
    cmds --> dir
    ldapdir -. hérite .-> dir
    ldapdir --> ldap
    ldapdir --> sysvol
    window --> audit
    cmds --> audit
```

### Le chargement du module

`Import-Module HMAD` définit les classes et les fonctions des deux parties, puis exécute la fin du
module (`CI/03_postContent.ps1`) : `Write-PSGPOImportBanner` affiche la version de HMAD chargée, les
add-ons installés, et la commande qui met HMAD à jour quand les releases sur GitHub ont une version
plus récente (pas dans une CI, ni dans une session non interactive, ni avec
`PSGPOTOOLS_SKIP_UPDATE_CHECK=1`). Il ne fait jamais échouer l'import.

Le reste attend sa première utilisation :

- la plateforme (`Get-OADUCPlatform`), détectée une fois et gardée dans le module ;
- les add-ons, chargés la première fois que quelque chose en a besoin ([add-ons](add-ons.md)) ;
- Avalonia, chargé par la première fenêtre : le module se charge avant lui, ses fonctions prennent
  donc les objets Avalonia sans type ;
- la configuration du domaine, lue avec l'annuaire (`Get-OADUCDirectory`).

### Le modèle

`OADUCDirectory` est un domaine en mémoire : le domaine et ses conteneurs (`OADUCContainer`, de
type `Domain`, `OrganizationalUnit`, `Container` ou `Builtin`), comme les montre Utilisateurs et
ordinateurs Active Directory. Ses méthodes trouvent et listent les conteneurs (`FindContainer`,
`GetContainers`), les ajoutent (`AddContainer`, `AddOrganizationalUnit`), les trient par nom
(`SortContainers`), et lisent et écrivent la configuration du domaine (`ReadConfigurationFile`,
`WriteConfigurationFile`). Les objets d'un conteneur sont lus quand ils sont demandés
(`GetObjects`, `FindObjects`, `ReadAttributes`), et modifiés comme Utilisateurs et ordinateurs
Active Directory les modifie : `NewObject`, `NewOrganizationalUnit`, `SetAccountEnabled`,
`UnlockAccount`, `ResetPassword`, `RenameObject`, `MoveObject`, `RemoveObject`,
`SetDeletionProtection`, `AddGroupMember`, `RemoveGroupMember`.

Une modification passe d'abord par une méthode cachée `AssertWritable` : refusée quand l'annuaire
est en lecture seule (`IsReadOnly`), puis demandée aux add-ons (`BeforeChange`). Une méthode cachée
`Load*` / `Save*` fait ensuite le travail.

- En mémoire (`Import-OADUCDirectory`, l'exemple `Samples/Directory.sample.json`, les tests), ces
  méthodes gardent la configuration en mémoire, et aucun add-on n'est consulté : l'annuaire n'est
  pas le domaine.
- `OADUCLdapDirectory` (`Get-OADUCDirectory`) les redéfinit : la configuration est un fichier du
  SYSVOL du contrôleur de domaine depuis lequel l'annuaire a été lu ([SYSVOL](sysvol.md)), un
  add-on peut refuser une modification (`Invoke-OADUCAddOnBeforeChange`), et la modification part
  dans le journal d'audit.

Les commandes sont donc le même code pour un domaine et pour les tests, et une modification
refusée laisse le domaine tel qu'il était. En mémoire, une modification fait ce que ferait un
contrôleur de domaine : un SID après le dernier, pas deux fois le même nom dans un conteneur, les
groupes d'un objet déplacé ou supprimé qui le suivent.

`OADUCLdapDirectory` garde aussi d'où il vient : le contrôleur de domaine (`Server`), son service
d'annuaire (`ServerType` : `Samba AD` ou `Active Directory`), la version de Samba
(`ServerVersion`), l'émulateur PDC (`PdcEmulator`), le compte (`Account`, `AccountSid`), s'il
administre le domaine (`IsDomainAdministrator`) et son tier dans le journal d'audit (`AuditTier`)
([LDAP](ldap.md)).

### La plateforme

`Get-OADUCPlatform` détecte une fois ce qu'est l'ordinateur (`OADUCPlatform`) : Windows, Linux ou
macOS, membre d'un domaine ou contrôleur de domaine (CIM `Win32_ComputerSystem` sous Windows ;
`smb.conf` de Samba, `krb5.conf` ailleurs), son domaine et son royaume, ses adresses,
`samba-tool`, la bibliothèque LDAP. Chaque opération prend ensuite le chemin de sa plateforme :

| Opération | Windows | Linux |
|---|---|---|
| Lire l'annuaire | LDAP, l'identité de la session (Negotiate) | LDAP, Kerberos (SASL GSSAPI) |
| Lire et écrire SYSVOL (la configuration du domaine) | chemin UNC | `smbclient` avec Kerberos |
| Lire le journal d'audit sur un partage | chemin UNC | `smbclient` avec Kerberos |
| Ajouter une ligne au journal d'audit sur un partage | chemin UNC, en ajout seulement | bindings Python de Samba (`libsmb`) |
| Droits du partage du journal d'audit | contrôle d'accès .NET | bindings Python de Samba (`libsmb`) |
| Journal du système | journal des événements Windows | syslog / journald (`logger`) |

### Les fenêtres

Les fenêtres sont en [Avalonia 11](https://avaloniaui.net/), hébergé par PowerShell 7
([interface utilisateur](user-interface.md)) :

- **Le runtime** : `Initialize-OADUCAvaloniaRuntime` le charge une fois par processus, pour le
  runtime de l'ordinateur (`win-x64`, `win-arm64`, `linux-x64`, `linux-arm64`, `osx`). Il est dans
  `Avalonia/bin/<rid>` du module, sinon dans le dossier de données de l'utilisateur ; la première
  fenêtre l'installe depuis nuget.org (ou `OADUC_NUGET_SOURCE`), chaque paquet vérifié contre le
  SHA-512 épinglé dans `Resources/AvaloniaPackages.json`. Chaque fichier du runtime est vérifié
  contre son SHA-256 épinglé à chaque chargement, sans autre bibliothèque dans son dossier.
  `OADUC_AVALONIA_NO_DOWNLOAD=1` interdit le téléchargement. `Start-HMAD` charge le même runtime avec
  la fonction des stratégies de groupe, qui lit les variables `PSGPOTOOLS_*`
  ([installation](../getting-started/installation.md#le-runtime-avalonia)).
- **Le XAML** de chaque fenêtre est une chaîne (`Get-OADUCUsersWindowXaml`,
  `Get-OADUCAuditLogWindowXaml`...), traduite, puis lue à l'exécution
  (`AvaloniaRuntimeXamlLoader.Parse`) : aucun assembly compilé dans le module.
- **La boucle** : chaque fenêtre fait tourner sa propre boucle de dispatcher
  (`Invoke-OADUCWindowLoop`, `Dispatcher.UIThread.MainLoop`) jusqu'à sa fermeture : l'appel bloque.
  Une console dans la fenêtre de `Start-HMAD` tourne dans la boucle de cette fenêtre.

### La fenêtre de Start-HMAD

`Start-HMAD` montre les consoles de l'annuaire et celles des stratégies de groupe dans une seule
fenêtre et un seul processus, chacune avec le code qu'elle a dans une fenêtre à elle :

- Un outil s'ouvre la première fois qu'il est choisi, avec la commande qui l'ouvre seul
  (`Show-OADUC*`). Il reste ensuite tel qu'on l'a laissé quand un autre est affiché.
- Chaque console tourne dans un module dynamique à elle : les gestionnaires de l'une ne trouvent
  jamais les variables d'une autre.
- Une console qui ne s'ouvre pas dit pourquoi dans sa page, avec **Réessayer**, et le journal
  technique l'a ; les autres continuent.

[L'interface](user-interface.md#les-consoles-dans-la-fenetre-de-start-hmad) dit comment une console
est écrite pour tourner dans les deux.

## Principes

- **Aucun mot de passe n'est jamais donné à un outil** : Kerberos pour `smbclient` et les bindings
  Python de Samba (jamais d'invite : pas d'entrée standard, `--use-kerberos=required`), jamais de
  mot de passe en LDAP en clair hors de Windows.
- **Une commande du système n'attend jamais l'utilisateur** : son entrée standard est fermée tout
  de suite, elle est arrêtée après un délai, et le journal technique l'a
  (`Invoke-OADUCNativeCommand`).
- **Les droits sont ceux du domaine** : la console lit ce que le compte peut créer et s'il
  administre le domaine, et laisse le domaine refuser le reste ; seuls les administrateurs du
  domaine écrivent sa configuration (SYSVOL).
- **Une modification passe par une seule porte** : refusée pour un annuaire en lecture seule, ou
  par un add-on, avant que rien ne soit écrit ; une fois faite, elle part dans le journal d'audit.
- **Aucun fichier n'est écrit à moitié** : un fichier de SYSVOL est écrit à côté, puis renommé
  par-dessus l'ancien.
- **Lus comme des données** : les fichiers de configuration sont lus avec
  `Import-PowerShellDataFile`, jamais exécutés.
- **Ce que la console ne connaît pas est conservé** : un paramètre écrit par une console plus
  récente est écarté avec un avertissement, et conservé quand la configuration est de nouveau
  enregistrée ; les ACE qu'elle ne modifie pas sont conservées octet par octet.
