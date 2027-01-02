# Tests

Les tests sont des tests [Pester](https://pester.dev) (5 ou plus ; la CI les lance avec la 6.2), lancés
sur le module construit, en deux suites : `CI/tests` pour les stratégies de groupe et ce que HMAD ajoute
(la fenêtre de `Start-HMAD`, le magasin central, le paquet d'une release), `OADUC/CI/tests` pour
l'annuaire ([ses tests](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/technical/tests/)).

```powershell
pwsh -File CI/03_Build.ps1
pwsh -File CI/Get-AdmxSource.ps1      # une fois : les fichiers ADMX de Windows que lisent les tests
$Config = New-PesterConfiguration
$Config.Run.Path = 'CI/tests'           # ou 'OADUC/CI/tests'
$Config.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $Config
```

| Fichier | Couvre |
|---|---|
| `PSGPOTools.Model.tests.ps1`, `GPOToolsUtility.tests.ps1` | ADMX, ADML, catégories, stratégies |
| `PSGPOTools.RegistryPol.tests.ps1`, `PSGPOTools.Setting.tests.ps1` | Registry.pol, l'état de chaque stratégie du jeu ADMX, rapports de paramètres |
| `PSGPOTools.AccessControl.tests.ps1` | descripteurs de sécurité, filtrage de sécurité, ACL SYSVOL |
| `PSGPOTools.Backup.tests.ps1` | sauvegardes, comparaison, restauration, notes, écart, corbeille, modèles |
| `PSGPOTools.Configuration.tests.ps1` | la configuration du domaine |
| `PSGPOTools.Hardening.tests.ps1` | ce que pourrait faire un fichier, un attribut, un outil ou un domaine hostile ([durcissement](hardening.md)) |
| `PSGPOTools.Workflow.tests.ps1` | le workflow d'approbation |
| `PSGPOTools.Delegation.tests.ps1` | les droits lus dans l'annuaire |
| `PSGPOTools.Ldap.tests.ps1` | LDAP, gPLink, samba-tool, RSAT (simulés), et face à un contrôleur de domaine |
| `PSGPOTools.PasswordPolicy.tests.ps1` | les stratégies de mot de passe affinées : les valeurs de l'annuaire, les vérifications, le PSO qui s'applique et pourquoi, les commandes |
| `PSGPOTools.Gui.tests.ps1` | les vraies fenêtres des consoles des stratégies de groupe (`-OnShown`), une erreur qu'aucun gestionnaire n'a traitée |
| `PSGPOTools.WindowCode.tests.ps1` | le code de la console GPO lu comme arbre syntaxique : chaque variable lue est affectée ou un contrôle de son XAML |
| `PSGPOTools.Health.tests.ps1` | la santé des GPO et leur réplication entre contrôleurs de domaine (trois simulés) |
| `PSGPOTools.Posture.tests.ps1` | la posture de sécurité : les droits trop larges dans l'annuaire et dans SYSVOL, le Tier 0 et ses groupes, les constats dans le journal du système |
| `PSGPOTools.Inheritance.tests.ps1` | les liens d'un domaine ou d'une OU par ordre de lien, et les GPO qui s'y appliquent par priorité (`Get-PSGPOInheritance`) |
| `PSGPOTools.AvaloniaInstall.tests.ps1` | le runtime Avalonia : ses paquets et fichiers épinglés, d'où ils viennent, les vérifications avant son chargement |
| `PSGPOTools.WellKnownSid.tests.ps1` | les comptes bien connus : leur table, les noms saisis en anglais ou en français, les suggestions pendant la frappe et la complétion des commandes |
| `HMAD.Module.tests.ps1` | un seul module : ses fonctions publiques, aucune fonction ni classe définie deux fois, sa licence et ses crédits, la section de `CHANGELOG.md` pour sa version |
| `HMAD.Gui.tests.ps1` | la vraie fenêtre de `Start-HMAD` : chaque outil dedans avec ses propres variables, laissé comme il était, un outil qui ne peut pas s'ouvrir, le thème et la langue de tous les outils, À propos |
| `HMAD.CentralStore.tests.ps1` | le magasin central : quand la console le propose, sa fenêtre, un produit en échec, le menu du domaine |
| `HMAD.Configuration.tests.ps1`, `HMAD.MoveConfiguration.tests.ps1` | les configurations du domaine dans le dossier HMAD de SYSVOL : lues là, sinon dans les anciens dossiers, un fichier illisible, `Move-HMADConfiguration` |
| `HMAD.ConfigurationState.tests.ps1` | deux domaines dans une session : chaque annuaire garde sa propre configuration, libérée avec lui, dans les workers aussi |
| `HMAD.Locator.tests.ps1` | les contrôleurs de domaine trouvés par le nom DNS du domaine, contre des serveurs DNS et TCP que les tests font sur l'ordinateur : une réponse tronquée, une mauvaise réponse, une boucle dans les noms, aucune réponse, les priorités, l'émulateur PDC en tête |
| `HMAD.Connection.tests.ps1` | `-DomainName` des consoles et des commandes : le domaine lu est celui demandé, avec le même compte |
| `HMAD.ConnectionBar.tests.ps1` | la barre de la connexion dans chaque console : un autre domaine, un autre contrôleur de domaine, depuis l'annuaire d'exemple et après une lecture en échec, ce qu'elle refuse, son worker, la mémoire ; dans la fenêtre de `Start-HMAD`, deux outils sur deux domaines |
| `HMAD.FormTarget.tests.ps1` | le contrôleur de domaine où travaillent `Import-HMADForm`, `Remove-HMADForm` et `Export-HMADForm` : l'émulateur PDC, ou celui de `-Server`, rien d'écrit quand il ne répond pas |
| `HMAD.UserFolder.tests.ps1`, `HMAD.FolderTakeOver.tests.ps1` | les dossiers de l'utilisateur : aucun test dans ceux de la personne qui les lance, les anciens dossiers repris (les deux présents, pas le droit d'écrire, plusieurs consoles à la fois, les variables) |
| `HMAD.LdapReferral.tests.ps1` | un contrôleur de domaine qui renvoie une modification vers un autre : une erreur et rien dans le journal d'audit, pour chaque sorte de modification ; aucune requête qui écrit envoyée sans `Send-HMADLdapChange` |
| `HMAD.Ldap.tests.ps1` | les commandes aux noms de celles des modules GroupPolicy et ActiveDirectory, appelées comme les appellent les scripts écrits pour ces modules, et les fichiers du dossier `HMAD` de SYSVOL, contre un contrôleur de domaine seulement |
| `HMAD.TwoControllers.tests.ps1` | le contrôleur de domaine sur lequel HMAD travaille, et celui qui reçoit les formulaires et la configuration, entre deux contrôleurs seulement (`CI/Start-SambaReplicationLab.sh`) |
| `HMAD.Release.tests.ps1` | la construction reproductible, le paquet d'une release (SHA256SUMS, signature, catalogue), les règles des workflows |
| `PSGPOTools.Public.tests.ps1` | les commandes exportées |
| `PSGPOTools.Update.tests.ps1` | les versions de HMAD et `Test-PSGPOUpdate` (les releases de GitHub simulées) |

## Face à un contrôleur de domaine

Les tests d'intégration tournent quand on leur donne un contrôleur de domaine, avec un ticket
Kerberos d'un administrateur du domaine :

```bash
kinit administrator@HARDENBOX.LABO
export PSGPOTOOLS_TEST_LDAP_SERVER=dc.hardenbox.labo   # lit le domaine
export PSGPOTOOLS_TEST_LDAP_WRITE=1                    # crée, lie, écrit et supprime aussi
pwsh -c 'Invoke-Pester CI/tests'
```

Avec `PSGPOTOOLS_TEST_LDAP_WRITE=1`, ils créent une OU et des GPO nommées `PSGPOTools test ...`, les
lient, écrivent leurs paramètres, en suppriment et en restaurent une, et suppriment tout ce qu'ils
ont créé à la fin, quoi qui ait échoué. Pour les stratégies de mot de passe (Linux, `samba-tool`),
ils créent un utilisateur, un groupe de sécurité global et un local de domaine, et des PSO nommés
`PSO test ...` : protégés contre la suppression accidentelle, renommés, appliqués directement et
par les groupes, une modification faite entre-temps refusée, le PSO trouvé par la console comparé à
`msDS-ResultantPSO` ; puis ils les suppriment. Les commandes aux noms de celles de GroupPolicy et
d'ActiveDirectory (`HMAD.Ldap.tests.ps1`) écrivent dans des unités et des GPO nommées
`HMAD Tests ...`, supprimées à la fin : à la racine du domaine, ou sous l'unité dont le nom distinctif
est dans `HMAD_TEST_OU`. Ils écrivent et suppriment aussi les fichiers du dossier `HMAD` de SYSVOL,
seulement dans un domaine qui n'en a aucun ; une configuration sans aucun réglage, comme celle que HMAD
crée, est mise de côté, puis remise. Et seulement sur l'émulateur PDC, où ces commandes écrivent sans `-Server`.

Avec aussi `PSGPOTOOLS_TEST_LAB_SCRIPTS=1` (Linux), ils lancent les scripts Linux du
[labo](../getting-started/lab.md), `New-PSGPOTierLab.ps1` et `Grant-PSGPOTierDelegation.ps1`, deux fois
chacun : les OU, groupes et comptes des tiers, le mot de passe du labo (un ticket Kerberos de
`tiers1`), la délégation des liens et de la création de GPO (le workflow activé pour le test). Ils changent le domaine pour de
bon : le job `test-samba` de la CI le définit, sur son domaine jetable seulement.

Les écritures d'une approbation (`PSGPOTools.Hardening.tests.ps1`) sont testées avec des mocks :
leur ordre (SYSVOL, les objets que contient la GPO, puis la GPO), la GPO laissée en attente quand
SYSVOL échoue, les permissions retirées et signalées. Le circuit complet, avec ses deux comptes,
tourne aussi contre le contrôleur de domaine (*Approval written to a domain controller*), après les
scripts du lab :

- `tiers1`, dans un processus à lui avec son ticket Kerberos, crée une GPO : elle attend, personne
  ne l'applique ; `tiers1` y ajoute une permission à lui (Domain Users, contrôle total) ;
- l'administrateur l'approuve : Domain Admins est propriétaire de la GPO et de son dossier SYSVOL,
  la permission ajoutée par `tiers1` et ses propres droits ont disparu (et sont signalés),
  Authenticated Users l'applique ;
- `tiers1` ne peut plus l'écrire ;
- une GPO que `tiers1` modifie après son examen n'est pas approuvée, et reste en attente.

La configuration du domaine est gardée et réécrite octet pour octet. Sur un lab à vous,
`PSGPOTOOLS_TEST_TIER1_CCACHE` donne le ticket d'un créateur (`FILE:/tmp/krb5cc_tiers1`) à la place
du mot de passe du lab.

### Ce qu'un job doit lancer

`CI/Invoke-Tests.ps1 -RequireRun` nomme les blocs (`Describe`, `Context`, jokers) pour lesquels un
lancement existe : un de leurs tests sauté avec son bloc (un runtime d'Avalonia manquant, une
variable du domaine mal nommée) ou non lancé, ou aucun de leurs tests, fait échouer le lancement. Un
test qui se saute lui-même pour une autre plateforme (`-Skip:$IsWindows`) non. Chaque lancement écrit
un tableau de ses fichiers (réussis, échoués, sautés, non lancés) dans le résumé de son job sur
GitHub (`GITHUB_STEP_SUMMARY`).

## CI

`.github/workflows/ci.yml` lance huit jobs à chaque push sur `master` et `main`, et à chaque pull
request (avec le seul droit de lire le dépôt ; les actions épinglées à un commit, Pester,
PSScriptAnalyzer et le générateur du site à une version) :

| Job | Lance |
|---|---|
| `build` | construit le module une fois (`CI/03_Build.ps1`), vérifie que son manifeste est celui du dépôt, et le donne aux autres jobs (l'artefact `module`) : ils testent celui-là, et la release le publie |
| `test` | reconstruit le module sous Windows et vérifie qu'il a les mêmes octets (la construction est reproductible), PSScriptAnalyzer sur `Code/` et `OADUC/Code/` (`PSScriptAnalyzerSettings.psd1` : aucune erreur, aucun avertissement), puis tous les tests sur `windows-latest`, un lancement par suite ; les fenêtres doivent tourner (`-RequireRun`) |
| `test-linux` | tous les tests sur `ubuntu-latest` (Avalonia sur Xvfb), un lancement par suite ; les fenêtres doivent tourner |
| `test-samba` | les tests qui écrivent dans un domaine, contre un contrôleur Samba AD provisionné sur la machine de la CI (`CI.TEST`, Ubuntu 24.04 et 26.04), avec un ticket Kerberos de son administrateur ; la lecture du domaine, les scripts du lab, l'approbation, les modifications, les stratégies de mot de passe, les tests de l'annuaire et les commandes aux noms de celles de GroupPolicy et d'ActiveDirectory, avec les fichiers du dossier `HMAD` de SYSVOL, doivent tourner |
| `test-replication` | `OADUC.Replication.tests.ps1` et `HMAD.TwoControllers.tests.ps1` entre deux contrôleurs de domaine Samba AD sur la machine de la CI (Ubuntu 26.04), chacun dans ses propres espaces de noms (réseau et montages) |
| `test-windows-dns` | `OADUC.DnsServer.tests.ps1` sur le serveur DNS de Windows installé sur la machine de la CI, qui n'est pas un contrôleur de domaine : une zone déplacée entre les partitions, ou placée dans Active Directory, n'y est pas testée |
| `test-dhcp` | les tests des serveurs DHCP de l'annuaire, contre Kea et ISC dhcpd installés sur la machine de la CI (Ubuntu 24.04) ; les deux doivent tourner |
| `test-debian` | les paquets Debian (`CI/06_Debian.ps1`) et leur dépôt APT, signé avec une clé du job (`CI/07_AptRepository.ps1`) ; puis, dans un conteneur neuf de Debian 12 et 13 et d'Ubuntu 24.04 et 26.04, `CI/Test-DebianPackage.sh` : `apt` refuse un index modifié, installe HMAD, la commande `hmad` ouvre la fenêtre, une purge ne laisse rien |

La page de chaque commande publique (`docs/<langue>/reference/commands/`, et son entrée dans le menu) est
écrite à partir de son aide par `CI/Update-CommandReference.ps1`, après `CI/03_Build.ps1` ; le premier
`.LINK` de l'aide d'une commande est sa page, que `Get-Help <commande> -Online` ouvre. Un test vérifie que
les pages sont celles de l'aide. Les commandes de l'annuaire ont les leurs dans `OADUC/docs`
(`OADUC/CI/Update-CommandReference.ps1`).

Le dépôt ne garde aucun fichier de Microsoft. Les tests lisent les fichiers ADMX de Windows dans
`sources/PolicyDefinitions`, qui n'est pas dans Git : `CI/Get-AdmxSource.ps1` les y installe avec
`Install-PSGPOAdmx -AllLanguages`, depuis le paquet de Microsoft qu'épingle le module, gardé dans
`sources/package` (la CI le met en cache). `Install-PSGPOAdmx` n'installe que le paquet qu'épingle
`HMAD/Resources/PolicyDefinitions.json` (son adresse, sa taille et son SHA-256), et de lui que les
fichiers épinglés (chaque ensemble, les `.admx` et chaque langue : son nombre de fichiers et un
SHA-256, la casse des noms mise à part). Pour un nouveau paquet de Microsoft,
`CI/Update-AdmxCatalog.ps1 -MsiPath` réécrit le catalogue ; un test le vérifie.

`.github/workflows/release.yml` fait la release de GitHub pour un tag de version
(`v1.0.0-preview1`) seulement, jamais pour un commit. Il lance les jobs de la CI sur le commit tagué, puis
ces étapes, chaque job avec les droits dont il a besoin et ceux-là seulement :

1. `CI/04_Publish.ps1` vérifie la version (le tag est la version du manifeste, `CHANGELOG.md` a sa
   section : les notes de la release) ;
2. `CI/05_Package.ps1` fait le paquet à partir du module que les tests ont exécuté (l'artefact `module`,
   jamais une construction à lui) : signé avec Authenticode, avec son catalogue `HMAD.cat`, quand les
   secrets `CODE_SIGNING_PFX` (le PFX en Base64) et `CODE_SIGNING_PASSWORD` sont donnés ; son archive,
   les [archives hors ligne](../getting-started/offline.md) avec le runtime Avalonia de chaque
   plateforme, et `SHA256SUMS` ;
3. sous Linux, `CI/06_Debian.ps1` fait les paquets Debian à partir des archives `linux-x64` et
   `linux-arm64`, et les ajoute à `SHA256SUMS` ;
4. `actions/attest` atteste chaque fichier de `SHA256SUMS` (`gh attestation verify`) ;
5. `CI/04_Publish.ps1` vérifie le paquet, et la release GitHub est créée avec les notes de la version, les
   archives, les paquets et `SHA256SUMS` : une préversion quand la version en est une ;
6. `CI/04_Publish.ps1 -ApiKey` publierait le même paquet sur la PowerShell Gallery, avec le secret
   `PSGALLERY_API_KEY` : il n'y en a pas pour l'instant, et rien n'y est publié ;
7. le workflow Documentation est lancé : le site, et le dépôt APT avec les nouveaux paquets.

Les secrets sont ceux de l'environnement `release`, que `CI/Set-GalleryApiKey.ps1` réserve aux tags
`v*` : sans cette règle, le workflow de n'importe quelle branche pourrait les lire.

Le **dépôt APT** (`<site>/apt`) est refait à chaque publication du site, par le job `apt` de
`.github/workflows/docs.yml`, à partir des releases de GitHub : les cinq dernières versions et les cinq
dernières préversions. Un paquet n'est pris qu'avec l'attestation du workflow Release pour le tag de sa
release. `CI/07_AptRepository.ps1` fait les suites `stable` (sans les préversions) et `preview`, et les
signe. La clé privée est le secret `APT_SIGNING_KEY` de l'environnement `apt`, qui ne sert que la branche
`master` ; la clé publique est `CI/debian/hardensamba-hmad.asc`, et aucune autre clé ne peut signer.
`CI/New-AptSigningKey.ps1` fait les deux, une fois. Sans la clé publique dans le dépôt, il n'y a pas de
dépôt APT ; avec elle, un site qui ne peut pas être signé n'est pas publié.

La documentation est construite et publiée sur GitHub Pages par `.github/workflows/docs.yml`, lancé à la
main ou par une release : celle-ci à la racine du site (`en/`, `fr/`), celle de l'annuaire (`OADUC/docs`) à côté
(`directory/en/`, `directory/fr/`). Une page ou une configuration cassée le fait échouer. Il fait la page
Historique des versions à partir de `CHANGELOG.md`, et met la version du module
(`ModuleVersion` et `Prerelease` de son manifeste) et le commit à partir duquel le site est construit en pied de chaque
page. Il récupère tout l'historique de git : chaque page dit ses auteurs (`git-authors`, Zensical 0.1.5) et
les dates de sa dernière modification et de sa création (`git-revision-date-localized`).
