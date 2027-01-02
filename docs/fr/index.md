# HMAD

**HMAD** (Harden Box for Samba AD - Management Tools) gère un domaine, **Samba AD** ou **Active
Directory**, depuis **Windows et Linux** : ses stratégies de groupe, comme GPMC, et son annuaire
(utilisateurs, groupes, ordinateurs, stratégies de mot de passe, délégation, DNS, DHCP, sites). C'est
un seul module PowerShell 7, avec une seule console, `Start-HMAD`, faite avec
[Avalonia](https://avaloniaui.net/), et une commande pour tout ce que fait la console.

Cette documentation est celle du module et des stratégies de groupe. Les outils de l'annuaire ont la
leur, à côté : [l'annuaire](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/).

!!! info "D'où vient HMAD"
    HMAD est un fork de [HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), un produit de la
    communauté [Hardenad](https://hardenad.net/), dans lequel [OADUC](https://github.com/JM2K69/OADUC)
    a été importé ; tous deux sont de JM2K69. Il remplace les deux modules : voir
    [venir de HGPM ou d'OADUC](getting-started/installation.md#venir-de-hgpm-ou-doaduc).

![La fenêtre HMAD](assets/screenshots/hmad-window.fr.png)

La page Gestion de stratégie de groupe, sur les deux domaines du [labo](getting-started/lab.md) :

=== "Samba AD (Linux)"

    ![La vue Gestion de stratégie de groupe sur un domaine Samba AD](assets/screenshots/01-console-domain.fr.png)

=== "Active Directory (Windows)"

    ![La vue Gestion de stratégie de groupe sur un domaine Active Directory](assets/screenshots/65-console-active-directory.fr.png)

## Ce qu'il fait

<div class="grid cards" markdown>

- **Une seule fenêtre**

    `Start-HMAD` : tous les outils du module dans une fenêtre, dans la même langue, le même thème et sur
    le même domaine.
    [La fenêtre HMAD](features/start-hmad.md)

- **L'annuaire**

    Les utilisateurs, groupes, ordinateurs et unités d'organisation, LAPS, la délégation par rôles, le
    DNS, le DHCP, les sites, et tous les attributs de l'annuaire.
    [L'annuaire](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/)

- **Des commandes aux noms de celles de Microsoft**

    Les noms des modules GroupPolicy (`Get-GPO`, `Set-GPRegistryValue`...) et ActiveDirectory
    (`Get-ADUser`, `New-ADUser`...), pour Samba AD et Active Directory, depuis Windows et Linux.
    [GroupPolicy](compatibility-grouppolicy.md), [ActiveDirectory](compatibility-activedirectory.md)

- **Vue Gestion de stratégie de groupe**

    Le domaine, ses OU et leurs liens de GPO, les objets de stratégie de groupe, comme GPMC les montre :
    créer, lier, supprimer et restaurer des GPO, appliquer (Enforced), désactiver et ordonner leurs liens, bloquer l'héritage, régler leur statut et leur filtrage de sécurité.
    [La console](features/console.md)

- **Éditeur de stratégies**

    Les modèles d'administration (ADMX/ADML), les paramètres de sécurité (GptTmpl.inf) et les
    préférences de stratégie de groupe d'une GPO, lus dans SYSVOL et enregistrés là.
    [L'éditeur de stratégies](features/policy-editor.md)

- **Historique et approbation**

    Des sauvegardes avec commentaires et étiquettes, la frise de chaque GPO, les différences entre
    deux versions, la restauration, l'écart avec la version approuvée, et un workflow
    d'approbation Tier 0 / Tier 1.
    [Sauvegardes et historique](features/backup-history.md)

- **Les droits du domaine**

    La console propose ce que le compte gère (ses délégations) et montre le reste en lecture, la configuration est celle du
    domaine (SYSVOL), et le workflow ne repose que sur les ACL de l'annuaire et de SYSVOL.
    [Délégation](features/delegation.md)

- **Stratégies de mot de passe (PSO)**

    Les stratégies de mot de passe affinées, comme le Centre d'administration Active Directory : les
    créer, les appliquer, et voir celle qui s'applique à un utilisateur ou à un groupe, et pourquoi.
    [Stratégies de mot de passe](features/password-policies.md)

- **Créateur de filtres WMI**

    Des filtres WMI construits à partir de requêtes prêtes à l'emploi ou d'un générateur, vérifiés
    à la saisie, testés sur l'ordinateur, exportés en `.mof` ou créés dans le domaine.
    [Créateur de filtres WMI](features/wmi-filter-creator.md)

- **Policy Analyzer**

    Les GPO, les sauvegardes et les baselines de sécurité de Microsoft comparées paramètre par
    paramètre, avec les fichiers `.PolicyRules` du Security Compliance Toolkit ; une baseline
    écrite dans une GPO.
    [Policy Analyzer](features/policy-analyzer.md)

- **Journal d'audit**

    Ce que les consoles et les commandes ont modifié dans le domaine, activé par défaut : qui,
    quand, d'où, sur quelle GPO, filtré et exporté en CSV.
    [Journal d'audit](features/audit-log.md)

</div>

## En bref

| | |
|---|---|
| **Fonctionne sous** | Windows 10/11 et Server, Linux (Debian, Ubuntu, RHEL…), avec PowerShell 7.4 ou plus |
| **Domaines** | Samba AD (4.x) et Active Directory (contrôleurs de domaine Windows Server) |
| **Annuaire** | LDAP (System.DirectoryServices.Protocols), Kerberos ; LDAPS avec un mot de passe |
| **SYSVOL** | le chemin UNC sous Windows ; `smbclient` et les bindings Python de Samba sous Linux |
| **Création et suppression de GPO** | RSAT (`New-GPO`, `Remove-GPO`) sous Windows ; `samba-tool` sous Linux |
| **Interface** | Avalonia 11, installé à la première ouverture de la fenêtre |

## Par où commencer

1. [Installer le module](getting-started/installation.md) et ce qu'il demande sur votre plateforme.
2. [Ouvrir HMAD](getting-started/first-steps.md) sur votre domaine.
3. Suivre un [workflow](workflows/index.md) : créer et lier une GPO, la sauvegarder et la
   restaurer, faire approuver les GPO des techniciens Tier 1.

Les captures de cette documentation viennent du [labo](getting-started/lab.md) : un domaine Samba
AD `hardenbox.labo` et un domaine Windows `powershell.labo`.
