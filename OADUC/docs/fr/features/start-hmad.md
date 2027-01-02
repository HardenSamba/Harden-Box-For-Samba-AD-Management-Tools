# La fenêtre de Start-HMAD

`Start-HMAD` ouvre la fenêtre de HMAD : ses outils dans une barre de navigation à gauche, la langue
et le thème dans l'en-tête, pour tous les outils. Les consoles de l'annuaire sont des outils de cette
fenêtre, à côté des stratégies de groupe. Un outil reste comme on l'a laissé quand un autre est
affiché.

```powershell
Import-Module HMAD
Start-HMAD -View Users                             # la fenêtre, sur les utilisateurs et ordinateurs
Start-HMAD -View Dns -Server dc.hardenbox.labo     # Linux : d'abord un ticket Kerberos (kinit)
```

`Start-OADUC` est un alias de `Start-HMAD` : appelé sous ce nom, il ouvre la fenêtre sur les
utilisateurs et ordinateurs.

![La fenêtre de HMAD, sur les utilisateurs et ordinateurs](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/assets/screenshots/hmad-users.fr.png)

La page [La fenêtre de HMAD](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/features/start-hmad/) du site principal décrit la fenêtre : ses
outils, ses raccourcis clavier, sa langue, son thème et **À propos**.

## Les outils de l'annuaire

| Outil | `-View` | Seul dans sa fenêtre | Ce qu'il fait |
|---|---|---|---|
| [Utilisateurs et ordinateurs](users-and-computers.md) | `Users` | `Show-OADUCUsersAndComputers` | Les utilisateurs, groupes, ordinateurs et unités d'organisation du domaine, comme Utilisateurs et ordinateurs Active Directory (dsa.msc) ; LAPS est dans les propriétés d'un ordinateur |
| [Mots de passe](password-settings.md) | `Passwords` | `Show-OADUCPasswordSettings` | Les stratégies de mot de passe affinées (PSO) du domaine et celles qu'obtient un utilisateur ou un groupe, comme le Centre d'administration Active Directory |
| [Délégation](delegation.md) | `Delegation` | `Show-OADUCDelegation` | Les rôles du domaine, qui les détient et où, les tâches déléguées et leur dérive |
| [DNS](dns.md) | `Dns` | `Show-OADUCDnsManager` | Les zones DNS du domaine intégrées à Active Directory et leurs enregistrements, comme le Gestionnaire DNS |
| [DHCP](dhcp.md) | `Dhcp` | `Show-OADUCDhcpManager` | Les serveurs DHCP de Windows, Kea et ISC dhcpd : leurs étendues, baux, réservations et options, comme la console DHCP |
| [Sites et services](sites-and-services.md) | `Sites` | `Show-OADUCSitesAndServices` | Les sites de la forêt, leurs sous-réseaux, les liens de sites et la réplication des contrôleurs de domaine, comme Sites et services Active Directory |
| [Éditeur AD](directory-editor.md) | `Editor` | `Show-OADUCDirectoryEditor` | Chaque entrée de la forêt et ses attributs, dans chaque contexte de nommage, comme Modification ADSI |
| [Journal d'audit](audit-log.md), page **Annuaire** | `Audit` | `Show-OADUCAuditLog` | Ce que les consoles et les commandes ont modifié dans l'annuaire : qui, quand, d'où, sur quel objet. La page **Stratégies de groupe** montre les modifications des GPO |
| [Configuration](../reference/configuration.md#fenetre-configuration) | `Configuration` | `Show-OADUCConfiguration` | Les réglages de l'annuaire pour le domaine : le journal d'audit, les mots de passe, ce que voient les comptes qui en gèrent une partie |

`-DomainName`, `-Server`, `-Credential` et `-UseSsl` de `Start-HMAD` vont à tous les outils. Les autres paramètres
d'une console (`-Path`, `-Identity`...) sont ceux de sa commande, qui l'ouvre dans une fenêtre à elle.
Ensuite, **Modifier...**, en haut de chaque outil, choisit
[un autre domaine ou un autre contrôleur de domaine](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/features/start-hmad/#change-the-domain) pour cet
outil, dans la fenêtre de HMAD comme dans la sienne.
Quand un outil ne s'ouvre pas, sa page dit pourquoi, avec **Réessayer** ; la fenêtre écrit les détails
dans le [journal technique de la partie stratégies de groupe](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/features/audit-log/#le-journal-technique).
