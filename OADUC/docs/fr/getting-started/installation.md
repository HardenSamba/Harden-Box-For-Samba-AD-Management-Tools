# Installation

Les consoles et les commandes de l'annuaire font partie du module HMAD : installer HMAD les installe.
HMAD demande **PowerShell 7.4 ou plus** sur toutes les plateformes ; ce que l'annuaire demande d'autre
dépend de la plateforme, et est sur cette page.

## Le module

HMAD s'installe avec `apt` sous Debian et Ubuntu, une fois son dépôt ajouté ; et sur toutes les plateformes depuis
les [releases de son dépôt](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases) :

```bash
sudo apt install hmad                                        # Debian et Ubuntu
```

```powershell
# Windows : l'archive d'une release, extraite dans un dossier de modules de PowerShell
Expand-Archive ./HMAD-1.0.0-preview4.zip -DestinationPath "$HOME\Documents\PowerShell\Modules"
```

La page [Installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/) du site principal a les détails (le dépôt
APT, les archives), et ce que demandent les stratégies de groupe (les fichiers ADMX, `samba-tool`...). Pour un ordinateur sans
internet, voir l'[installation hors ligne](offline.md).

!!! warning "Désinstallez HGPM et OADUC"
    HMAD a les commandes des modules HGPM et OADUC, sous les mêmes noms. Avec l'un d'eux encore
    installé, PowerShell charge une commande depuis le module qu'il trouve en premier.
    Désinstallez-les :

    ```powershell
    Uninstall-PSResource -Name OADUC, HGPM -Version *
    ```

    La configuration du domaine, le journal d'audit et les paramètres de l'utilisateur sont gardés :
    HMAD les lit là où ils sont.

## RSAT n'est pas nécessaire

L'annuaire est lu et modifié en **LDAP**, SYSVOL et les partages en **SMB**, depuis Windows et Linux :
ni le module ActiveDirectory de Microsoft, ni son service web (ADWS) sur les contrôleurs de domaine,
ni aucun outil de RSAT n'est utilisé. Quand un module qui a les mêmes noms de commandes est aussi
chargé (SambaAD, ActiveDirectory), les commandes de HMAD passent en premier ; les autres restent
accessibles par leur nom qualifié (`SambaAD\Get-ADUser`).

## Le runtime Avalonia { #le-runtime-avalonia }

Les fenêtres fonctionnent sur Avalonia 11. Ses assemblies ne sont pas livrées avec le module : à
la première ouverture d'une fenêtre, HMAD télécharge les 21 paquets NuGet de
`Resources/AvaloniaPackages.json` pour le runtime de l'ordinateur (`win-x64`, `win-arm64`,
`linux-x64`, `linux-arm64`, `osx`), vérifie chacun avec son SHA-512 épinglé (l'empreinte du
catalogue nuget.org) avant d'extraire quoi que ce soit, puis chaque fichier du runtime avec son
SHA-256 épinglé, et les met en place d'un coup. HMAD vérifie de nouveau ces fichiers à chaque
chargement, et refuse une bibliothèque ajoutée à côté.

Ils vont dans le dossier du module (`Avalonia/bin/<rid>`), partagé par toutes les fenêtres de HMAD,
quand on peut y écrire, sinon dans le dossier de données de l'utilisateur.
`Avalonia/Get-AvaloniaBinaries.ps1` les installe à l'avance, ou pour un autre ordinateur. Il charge le
module : depuis le dépôt, construisez-le d'abord (`CI/03_Build.ps1`).

```powershell
./HMAD/Avalonia/Get-AvaloniaBinaries.ps1 -Rid linux-x64
```

La fenêtre de `Start-HMAD` et une console de l'annuaire ouverte seule (`Show-OADUC*`) lisent chacune
leurs variables :

| | `Start-HMAD` | `Show-OADUC*` seule |
|---|---|---|
| Interdit le téléchargement (ordinateurs hors ligne : les [archives hors ligne](offline.md) de chaque release ont le runtime) | `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD=1` | `OADUC_AVALONIA_NO_DOWNLOAD=1` |
| Prend les paquets dans un flux NuGet interne, ou un dossier de fichiers `.nupkg` ([installation hors ligne](offline.md#un-flux-nuget-interne)) | `PSGPOTOOLS_NUGET_SOURCE` | `OADUC_NUGET_SOURCE` |
| Le dossier de données de l'utilisateur, quand on ne peut pas écrire dans celui du module | `PSGPOTools/Avalonia` | `OADUC/Avalonia` |

Le dossier de données est dans `%LOCALAPPDATA%` sous Windows, `~/.local/share` sous Linux. Les
empreintes épinglées s'appliquent quelle que soit la source. Un téléchargement est essayé trois fois,
deux minutes chacune.

Les commandes qui n'ouvrent pas de fenêtre (`Get-OADUCDirectory`, `Get-OADUCAuditLog`,
`Invoke-OADUCAuditRetention`…) n'ont jamais besoin d'Avalonia.

## Windows

| Besoin | Pourquoi | Comment |
|---|---|---|
| Un compte du domaine | HMAD lit le domaine avec l'identité de la session (Kerberos) | ouvrez une session avec, ou donnez `-Credential` |

Rien d'autre : LDAP passe par la bibliothèque de Windows (une session signée et chiffrée), SYSVOL et
le partage du journal d'audit par leur chemin UNC (`\\dc\SYSVOL\domaine\OADUC`), avec l'identité de
la session.

!!! warning "Une session ouverte en SSH avec une clé"
    Une session OpenSSH ouverte avec une clé n'a pas d'identifiants réseau (ouverture S4U) : les
    connexions LDAP échouent et SYSVOL est inaccessible. Lancez HMAD dans une session
    interactive, ou en SSH avec un mot de passe.

!!! note "-Credential sous Windows"
    Sous Windows, un domaine lu avec `-Credential` est lu avec ce compte dans l'annuaire **et dans
    SYSVOL** : HMAD ouvre une connexion SMB à `\\<dc>\SYSVOL` avec lui, comme
    `net use \\<dc>\SYSVOL /user:...`. Windows n'a qu'un compte par serveur dans une session : si
    la session atteint déjà ce serveur avec un autre compte, HMAD le dit
    (`net use \\<dc>\* /delete` ferme ces connexions).

## Linux

| Besoin | Pourquoi | Debian / Ubuntu | RHEL / Fedora |
|---|---|---|---|
| Bibliothèque cliente OpenLDAP | LDAP depuis .NET | `apt install libldap2` | `dnf install openldap` |
| Module SASL GSSAPI | Kerberos sur LDAP | `apt install libsasl2-modules-gssapi-mit` | `dnf install cyrus-sasl-gssapi` |
| Client Kerberos | le ticket qu'utilise HMAD (`kinit`), et sa vérification (`klist`) | `apt install krb5-user` | `dnf install krb5-workstation` |
| `smbclient` | lire et écrire SYSVOL (la configuration du domaine), lire le journal d'audit sur un partage, archiver ses anciens mois | `apt install smbclient` | `dnf install samba-client` |
| `python3`, les bindings Python de Samba | écrire le journal d'audit sur un partage (en ajout seul), lire les propriétaires de ses fichiers, préparer le partage (`Initialize-OADUCAuditShare`) ; joindre les serveurs DHCP et DNS de Windows ; forcer la réplication (**Répliquer maintenant**), déplacer une zone DNS | `apt install python3-samba` | `dnf install python3-samba` |
| Une session graphique | les fenêtres (X11, ou Wayland avec XWayland) | | |

HMAD s'authentifie en **Kerberos** : prenez d'abord un ticket, et donnez le contrôleur de
domaine par son nom DNS (Kerberos demande le nom, pas l'adresse IP).

```bash
kinit administrator@HARDENBOX.LABO
klist
```

HMAD vérifie le ticket (`klist -s`) avant d'atteindre SYSVOL ou de modifier le domaine : un ticket
expiré l'arrête avant que rien ne soit écrit. Aucun mot de passe n'est jamais donné à `smbclient`,
ni envoyé en LDAP en clair : avec `-Credential`, utilisez `-UseSsl` (LDAPS). SYSVOL et le partage du
journal d'audit ne s'atteignent qu'en Kerberos : un domaine lu avec `-Credential` ne peut pas lire
la configuration du domaine, les valeurs par défaut s'appliquent.

## DNS et DHCP { #dns-et-dhcp }

| Outil | Ce qu'il demande |
|---|---|
| [DNS](../features/dns.md) | rien de plus pour les zones intégrées à Active Directory et leurs enregistrements : ils sont lus et écrits en LDAP |
| [Le déplacement d'une zone](../features/dns.md#stockage), sa conversion, les zones dans des fichiers | les ports TCP 135 et 49152-65535 du contrôleur de domaine (de chacun, avec Samba) ouverts ; sous Windows, le module `DnsServer` pour un contrôleur de domaine Windows ; sous Linux, `python3-samba` |
| [Répliquer maintenant](../features/sites-and-services.md#repliquer-maintenant) | les ports TCP 135 et 49152-65535 de chaque contrôleur de domaine ouverts ; sous Linux, `python3-samba` |
| [DHCP](../features/dhcp.md#les-serveurs), serveurs de Windows Server | leur RPC joignable depuis l'ordinateur (le mappeur de points de terminaison, TCP 135, puis le port qu'il donne), avec un compte des *DHCP Administrators* pour les modifier, des *DHCP Users* pour les lire ; sous Linux, `python3-samba` et un ticket Kerberos |
| DHCP, Kea | l'API REST de son agent de contrôle, avec le hook `lease_cmds` pour les baux ; le serveur déclaré dans la [configuration du domaine](../reference/configuration.md#dhcp) |
| DHCP, ISC dhcpd | ses fichiers `dhcpd.conf` et `dhcpd.leases` sur un partage que les consoles lisent, et OMAPI (TCP 7911) avec sa clé ; le serveur déclaré dans la configuration du domaine |

## Vérifier l'installation

```powershell
Import-Module HMAD
Get-Command -Module HMAD -Name *-OADUC*      # les commandes de l'annuaire
Get-OADUCDirectory -Server dc.hardenbox.labo | Select-Object DomainName, ServerType, Account, Source
```

Sous Linux, sans la bibliothèque OpenLDAP, `Get-OADUCDirectory` dit quoi installer ; sans le module
SASL GSSAPI ou sans ticket, l'erreur de la connexion le dit aussi.

## Mises à jour { #mises-a-jour }

Les mises à jour sont lues dans les [releases de HMAD sur GitHub](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases). L'import du module
donne sa version et, quand une plus récente est publiée, la commande qui met HMAD à jour ;
`PSGPOTOOLS_SKIP_UPDATE_CHECK=1` évite cette vérification. La barre d'état des consoles de l'annuaire
le dit aussi, dans la fenêtre de `Start-HMAD` ou seules ; `OADUC_SKIP_UPDATE_CHECK=1` évite celle-là.

`Test-OADUCUpdate` donne les détails. Elle compare la version chargée à la dernière release comme des
versions sémantiques : `1.0.0-preview1` passe avant `1.0.0`. Les préversions comptent quand la version
chargée en est une (ou avec `-Prerelease`).

```powershell
Test-OADUCUpdate                          # la version installée, la dernière, la commande, les add-ons
Test-OADUCUpdate -Repository Interne      # dans un dépôt PSResourceGet de votre entreprise
```

La page [Installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/installation/#mises-a-jour) du site principal dit comment
mettre à jour HMAD ; [les add-ons](../technical/add-ons.md), comment ils se mettent à jour avec lui.
Les changements de chaque version sont dans l'[historique des versions](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/changelog/).
