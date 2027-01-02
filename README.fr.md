<p align="center"><img src="docs/assets/logo/hgpm.png" alt="HMAD" width="128"></p>

# Harden Box for Samba AD - Management Tools (HMAD)

[![CI](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/actions/workflows/ci.yml/badge.svg)](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/actions/workflows/ci.yml)

[English](README.MD) | Français

**HMAD** gère un domaine **Samba AD** ou **Windows Active Directory** depuis **Windows ou Linux** : ses
stratégies de groupe, ses utilisateurs, groupes et ordinateurs, ses mots de passe, sa délégation, son
DNS, son DHCP et ses sites. C'est un seul module PowerShell 7 avec une seule console, écrite avec
[Avalonia](https://avaloniaui.net/).

![La fenêtre HMAD, sur les stratégies de groupe](docs/assets/screenshots/hmad-window.fr.png)

## Ce qu'il fait

**Un seul module.** `Import-Module HMAD` donne toutes les commandes :

- `*-PSGPO*` : les stratégies de groupe ;
- `*-OADUC*` : l'annuaire ;
- des commandes aux noms de celles des modules **GroupPolicy** et **ActiveDirectory** de Microsoft
  (`Get-GPO`, `New-GPO`, `Set-GPRegistryValue`, `Get-ADUser`, `New-ADUser`...), écrites pour HMAD, pour les
  scripts que vous avez. Ce que chacune prend et laisse : [GroupPolicy](docs/fr/compatibility-grouppolicy.md),
  [ActiveDirectory](docs/fr/compatibility-activedirectory.md).

Elles passent par LDAP et SMB, jamais par ADWS : elles marchent donc de la même façon sur Samba. À côté
de RSAT ou du module SambaAD, donnez le module pour choisir (`HMAD\Get-GPO`, `GroupPolicy\Get-GPO`,
`SambaAD\Get-ADUser`) : [lequel passe d'abord](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/#a-cote-de-rsat).

**Une seule console.** `Start-HMAD` ouvre une fenêtre avec un outil pour chaque partie du domaine :

| Outil | Pour quoi |
|---|---|
| Stratégies de groupe | les GPO, leurs liens et leurs paramètres (ADMX, sécurité, préférences), leurs sauvegardes et leur historique, un circuit d'approbation, les filtres WMI, Policy Analyzer |
| Utilisateurs et ordinateurs | les comptes, les groupes, les ordinateurs et les OU, comme Utilisateurs et ordinateurs Active Directory |
| Mots de passe | les stratégies de mot de passe affinées (PSO), et celle que reçoit un compte |
| Délégation | qui peut faire quoi sur les OU et les objets |
| DNS, DHCP, Sites et services | les zones et les enregistrements, les serveurs DHCP, les sites de la forêt |
| Éditeur AD | tous les attributs de tous les objets, comme ADSI Edit |
| Journal d'audit | chaque modification faite avec HMAD, par qui, d'où |
| Configuration | les réglages du domaine, les mêmes pour toutes les consoles |

Ce qu'un compte voit et modifie est ce que le domaine lui permet : HMAD n'ajoute ni service ni droit à
lui.

## Démarrage rapide

PowerShell **7.4 ou plus**, sous Windows ou Linux.

- **Debian et Ubuntu** : `sudo apt install hmad`, une fois [le dépôt APT de HMAD](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/#le-module)
  ajouté.
- **Windows**, et les autres distributions Linux : extrayez l'archive d'une
  [release](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases) dans
  [un dossier de modules](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/#le-module).

Sans internet, les archives de chaque plateforme et les paquets Debian ont le runtime Avalonia ; il faut encore
PowerShell et les bibliothèques du système ([installation hors ligne](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/offline/)).
HMAD n'est pas encore sur la PowerShell Gallery.

Ou construisez-le depuis le dépôt :

```powershell
git clone https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools.git
cd Harden-Box-For-Samba-AD-Management-Tools
pwsh -File CI/03_Build.ps1          # construit HMAD/HMAD.psm1
Import-Module ./HMAD/HMAD.psd1
```

Puis :

```powershell
Import-Module HMAD                  # pas après une construction : il est déjà importé
Start-HMAD                          # le domaine de l'ordinateur, ou -Server dc.example.com
Get-Command -Module HMAD            # les commandes
```

La première fois qu'une fenêtre s'ouvre, HMAD télécharge son runtime Avalonia depuis nuget.org, chaque
paquet vérifié avec son SHA-512 épinglé ; le paquet Debian l'a déjà, comme les archives
`HMAD-<version>-win-x64.zip`, `-linux-x64`..., pour un ordinateur sans internet. Ce que demande
chaque plateforme (RSAT sous Windows ; Kerberos, `samba-tool`, `smbclient` et le module SASL GSSAPI sous
Linux) est dans [Installation](docs/fr/getting-started/installation.md).

Quand le domaine n'a pas de magasin central des modèles d'administration (ADMX), la console propose de le
créer, avec les fichiers de Windows et des produits que vous choisissez, depuis leurs éditeurs.

**Vous venez de HGPM ou d'OADUC, ou de HMAD 1.0.0-preview4 ?** HMAD lit les mêmes configurations,
sauvegardes et journaux. Désinstallez les deux modules, qui ont des commandes de mêmes noms, et une fois
toutes les consoles à jour, déplacez la configuration du domaine dans son nouveau dossier :
[ce qui change](docs/fr/getting-started/installation.md#venir-de-hgpm-ou-doaduc).

## Documentation

- [Le module, la fenêtre et les stratégies de groupe](docs/fr/index.md) ([English](docs/en/index.md))
- [L'annuaire](OADUC/docs/fr/index.md) ([English](OADUC/docs/en/index.md))
- [Les changements de chaque version](CHANGELOG.md) (en anglais)

## Développement

Les sources sont dans `Code/` (les stratégies de groupe, et `Code/HMAD/` pour ce que HMAD ajoute) et
`OADUC/Code/` (l'annuaire) ; `CI/03_Build.ps1` les concatène dans `HMAD/HMAD.psm1`, qui n'est pas versionné.
Les tests demandent Pester 5.5+ :

```powershell
pwsh -File CI/03_Build.ps1
pwsh -File CI/Get-AdmxSource.ps1                       # une fois : les fichiers ADMX de Windows que lisent les tests
pwsh -File CI/Invoke-Tests.ps1                         # tous les tests
pwsh -File CI/Invoke-Tests.ps1 -Path OADUC/CI/tests    # ceux de l'annuaire seulement
```

La CI les lance sous Windows et Linux (les fenêtres comprises, sur Xvfb sous Linux), et ceux qui écrivent
dans un domaine contre un contrôleur Samba AD. Voir l'[architecture](docs/fr/technical/architecture.md),
[contributing.md](contributing.md) pour contribuer, et [SECURITY.md](SECURITY.md) pour signaler une
vulnérabilité (en anglais).

## Licence et crédits

[Apache License 2.0](LICENSE), avec son [NOTICE](NOTICE) : une redistribution de HMAD, ou une œuvre qui en
dérive (un fork compris), garde le NOTICE et ses crédits, et dit ce qu'elle a changé.

HMAD est un fork de deux projets de **JM2K69**, sous licence Apache 2.0 :

- [HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), les stratégies de groupe : commencé par
  **NicolasBn** comme lecteur de fichiers ADMX et ADML (licence MIT, sa notice gardée dans
  [NOTICE](NOTICE)), puis développé par JM2K69. Ses versions jusqu'à la 0.1.15-alpha ont été publiées sous
  licence MIT.
- [OADUC](https://github.com/JM2K69/OADUC), l'annuaire, importé avec son historique.

GroupPolicy et ActiveDirectory sont des modules de Microsoft : HMAD a des commandes de mêmes noms, et rien
de ces modules.
