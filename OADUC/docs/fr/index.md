# HMAD - Annuaire

Ce site documente la partie annuaire de **HMAD** (Harden Box for Samba AD - Management Tools) : les
utilisateurs, les groupes et les ordinateurs d'un domaine, ses mots de passe, sa délégation, son DNS,
son DHCP et ses sites, dans l'esprit des consoles de Windows, en PowerShell 7 avec une interface
[Avalonia](https://avaloniaui.net/). Elle fonctionne sous **Windows et Linux**, et travaille aussi
bien avec les domaines **Samba AD** qu'avec ceux d'**Active Directory**.

!!! info "Un seul module"
    HMAD est un seul module PowerShell : l'annuaire (les commandes `*-OADUC*`, ce site) et les
    stratégies de groupe (les commandes `*-PSGPO*`). Son [site principal](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/) a l'installation,
    la fenêtre de `Start-HMAD` et les stratégies de groupe.

![La fenêtre de HMAD, sur les utilisateurs et ordinateurs](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/assets/screenshots/hmad-users.fr.png)

## D'où elle vient

La partie annuaire de HMAD est [OADUC](https://github.com/JM2K69/OADUC) 0.1.0 (Open Active Directory
Users and Computers), de JM2K69, importé avec son historique. OADUC est lui-même dérivé de
[HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), du même auteur, qui est la partie
stratégies de groupe de HMAD : ses fondations ont été copiées de HGPM, renommées, et adaptées aux
objets de l'annuaire. Le fichier `NOTICE` du module dit lesquelles. Tous sont sous licence
Apache 2.0.

Les commandes gardent le préfixe `OADUC`, comme les noms qu'un domaine a déjà : la source `OADUC` du
journal d'événements, les fichiers du journal d'audit. HMAD lit la configuration d'un domaine géré avec
OADUC, dans le dossier `OADUC` de SYSVOL, jusqu'à ce que `Move-HMADConfiguration` la déplace dans le dossier
`HMAD` ([mise à jour](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/#update-from-older)). L'annuaire et les stratégies de groupe écrivent chacun
un journal d'audit ; les deux peuvent être sur le même partage ([à côté du journal d'audit des stratégies de
groupe](features/audit-log.md#a-cote-de-hgpm)).

## Ce qu'il apporte

<div class="grid cards" markdown>

- **Utilisateurs et ordinateurs**

    La console du domaine, comme Utilisateurs et ordinateurs Active Directory : l'arborescence, les
    objets, la recherche, les propriétés ; Nouveau, les comptes et leurs mots de passe (générés
    aussi longs que leur PSO le demande), Déplacer, Supprimer, Renommer, les membres des groupes,
    dans les menus d'un clic droit.
    [Utilisateurs et ordinateurs](features/users-and-computers.md)

- **Paramètres de mot de passe**

    Les stratégies de mot de passe affinées (PSO) du domaine, comme le Centre d'administration
    Active Directory les gère : créées, modifiées, appliquées et supprimées, et celle qu'obtient un
    utilisateur ou un groupe, et pourquoi, sur Windows comme sur Samba AD.
    [Paramètres de mot de passe](features/password-settings.md)

- **Délégation**

    Les autorisations d'un objet, la délégation de contrôle, les rôles du domaine, et qui détient
    quoi sur ses conteneurs et ses zones DNS.
    [Délégation](features/delegation.md)

- **DNS et DHCP**

    Les zones DNS du domaine et leurs enregistrements, en LDAP ; les serveurs DHCP de Windows, Kea et
    ISC dhcpd.
    [DNS](features/dns.md), [DHCP](features/dhcp.md)

- **Sites et services, Éditeur AD**

    La topologie de la réplication de la forêt, et chaque entrée de l'annuaire avec ses attributs.
    [Sites et services](features/sites-and-services.md), [Éditeur AD](features/directory-editor.md)

- **Une seule fenêtre**

    `Start-HMAD` : chaque console est un outil de la même fenêtre, dans la langue et le thème choisis
    pour tous.
    [La fenêtre de Start-HMAD](features/start-hmad.md)

- **Journal d'audit**

    Ce que les consoles et les commandes ont modifié dans le domaine, activé par défaut : qui,
    quand, d'où, sur quel objet. Central sur un partage, un dossier par tier, chaque ligne
    chaînée à la précédente et vérifiée à la lecture ; filtré et exporté en CSV.
    [Journal d'audit](features/audit-log.md)

- **L'annuaire d'un domaine**

    `Get-OADUCDirectory` lit le domaine, ses unités d'organisation et ses conteneurs comme
    Utilisateurs et ordinateurs Active Directory les montre, avec les droits du compte, en LDAP,
    depuis Windows et Linux.
    [Premiers pas](getting-started/first-steps.md#lire-le-domaine)

- **La configuration du domaine**

    Une configuration pour toutes les consoles du domaine, dans son SYSVOL
    (`SYSVOL\<domaine>\HMAD\Directory.psd1`) : seuls ses administrateurs l'écrivent, et elle
    est lue comme des données, jamais exécutée ; modifiée dans une fenêtre, les groupes du tiers 1
    qui ne voient que ce qu'ils gèrent parmi ses paramètres.
    [Configuration](reference/configuration.md#fenetre-configuration)

- **Journaux**

    Le journal technique de chaque ordinateur, pour trouver la cause d'une erreur, et le journal du
    système (le journal d'événements de Windows, syslog/journald), pour un SIEM.
    [Le journal du système](features/audit-log.md#journal-du-systeme)

- **Add-ons et mises à jour**

    Des modules à côté de HMAD qui le complètent (étiquette `HMADAddOn`, contrat 1 : le logo des
    fenêtres, une vérification avant chaque modification, ce qu'ils savent d'une modification dans
    le journal d'audit), et les versions plus récentes de HMAD sur GitHub signalées à l'import.
    [Add-ons](technical/add-ons.md)

</div>

## En bref

| | |
|---|---|
| **Fonctionne sous** | Windows 10/11 et Server, Linux (Debian, Ubuntu, RHEL…), avec PowerShell 7.4 ou plus |
| **Domaines** | Samba AD et Active Directory (contrôleurs de domaine Windows Server) |
| **Annuaire** | LDAP (System.DirectoryServices.Protocols), Kerberos ; LDAPS avec un mot de passe |
| **SYSVOL** | le chemin UNC sous Windows ; `smbclient` sous Linux |
| **Journal d'audit sur un partage** | le chemin UNC sous Windows ; `smbclient` et les bindings Python de Samba sous Linux |
| **Interface** | Avalonia 11, installé à la première ouverture d'une fenêtre ; en anglais et en français |

## Les lots d'OADUC { #lots }

OADUC a été construit par lots, tous dans sa version 0.1.0, celle que HMAD a importée :

| Lot | Contenu |
|---|---|
| 0 | Les fondations : la plateforme, LDAP, SYSVOL, la configuration du domaine, les journaux, les langues, le journal d'audit, les add-ons, les mises à jour, le lanceur |
| 1 | La console des utilisateurs et des ordinateurs, comme Utilisateurs et ordinateurs Active Directory (dsa.msc) : l'arborescence des unités d'organisation et des conteneurs, les objets, la recherche, leurs propriétés et leurs actions |
| 2 | LAPS : les mots de passe de Windows LAPS (chiffrés aussi) et de l'ancien LAPS, dans les propriétés d'un ordinateur |
| 3 | La délégation par rôles (RBAC) : la page Sécurité et son éditeur, la délégation de contrôle, ce qu'un compte gère, les rôles du domaine et la console Délégation et rôles |
| 4 | Le DNS, en LDAP : le Gestionnaire DNS, ses zones et enregistrements lus et écrits, leurs autorisations, la délégation du DNS |
| 5 | Le DHCP : la console DHCP, les étendues, baux, réservations et options de Windows Server (MS-DHCPM), Kea (REST) et ISC dhcpd (OMAPI), l'autorisation des serveurs |
| 6 | Sites et services, comme dssite.msc : les sites, sous-réseaux, liens de sites et leurs plannings, ponts, serveurs et connexions ; l'Éditeur de l'annuaire, l'équivalent d'ADSI Edit : chaque contexte de nommage, ses entrées et leurs attributs |

Chaque console est un outil de la fenêtre de `Start-HMAD`, et une commande.

## Par où commencer

1. [Installer le module](getting-started/installation.md) et ce qu'il demande sur votre plateforme.
2. [Ouvrir la fenêtre](getting-started/first-steps.md) et lire votre domaine.
3. Mettre le [journal d'audit](features/audit-log.md) sur un partage, pour toutes les consoles du
   domaine.
