# Premiers pas

## Ouvrir HMAD

```powershell
# Linux : d'abord un ticket Kerberos
kinit administrator@HARDENBOX.LABO

Import-Module HMAD
Start-HMAD
```

[La fenêtre HMAD](../features/start-hmad.md) a tous les outils du module, dans la barre de navigation à
gauche : les stratégies de groupe, les utilisateurs et ordinateurs, les mots de passe, la délégation, le
DNS, le DHCP, les sites, l'éditeur AD, le journal d'audit et la configuration. Un outil s'ouvre sur le
domaine de l'ordinateur la première fois qu'il est choisi, et reste comme vous l'avez laissé quand vous
passez à un autre. La langue et le thème, dans l'en-tête, sont ceux de tous les outils.

![La fenêtre HMAD](../assets/screenshots/hmad-window.fr.png)

Cette page continue avec les stratégies de groupe ; les outils de l'annuaire ont
[leurs propres premiers pas](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/fr/getting-started/first-steps/).

## Choisir le domaine

Sans paramètre, HMAD trouve le domaine tout seul : le domaine de l'ordinateur (Windows,
ou `smb.conf` / `krb5.conf` sous Linux), ou l'ordinateur lui-même quand c'est un contrôleur de
domaine. Donnez-lui le contrôleur de domaine quand il ne peut pas :

```powershell
Start-HMAD -Server dc.hardenbox.labo
```

Pour un domaine dont l'ordinateur n'est pas membre, son nom suffit quand les serveurs DNS de
l'ordinateur le connaissent :

```powershell
Start-HMAD -DomainName corp.contoso.com -Credential (Get-Credential) -UseSsl
```

HMAD trouve ses contrôleurs de domaine dans le DNS (les enregistrements `_ldap._tcp.dc._msdcs`) et le lit
sur l'émulateur PDC, ou sur un autre quand il ne répond pas. Chaque commande d'un outil et
`Get-PSGPODirectory` prennent aussi `-DomainName`.

Une fois HMAD ouvert, **Modifier...** en haut de chaque outil choisit [un autre domaine ou un autre
contrôleur de domaine](../features/start-hmad.md#change-the-domain).

Quand le domaine ne peut pas être lu (pas de ticket, serveur injoignable…), la fenêtre s'ouvre
quand même et dit pourquoi ; **Modifier...** la connecte ailleurs. Quand aucun domaine n'est trouvé, elle montre un annuaire d'exemple
sous un bandeau **environnement de démonstration**, pour découvrir la console hors ligne.

Chaque outil est aussi une commande, qui l'ouvre dans sa propre fenêtre et prend les paramètres que
`Start-HMAD` n'a pas. Pour les stratégies de groupe :

```powershell
Show-GPOManagerAvalonia -Server dc.hardenbox.labo
```

## Les modèles d'administration

L'éditeur de stratégies a besoin des fichiers ADMX et ADML. Quand le domaine n'a pas de magasin central
et que votre compte l'administre, une fenêtre
[propose de le créer](installation.md#central-store-proposed), avec les fichiers de Windows et des
produits que vous choisissez. Sinon, la première fois, une fenêtre demande le dossier `PolicyDefinitions` (le dossier local sous
Windows, une copie ou le magasin central de SYSVOL sous Linux) et la langue de ses ADML, détectée
d'après le nom de ses dossiers de langue ; le choix est mémorisé, et redemandé après un chargement
qui a échoué. Ensuite, la console s'ouvre aussitôt et les lit la première fois qu'elle en a besoin
(l'éditeur, les onglets **Paramètres** et **Historique**, un rapport), sous un bandeau : quelques
secondes une fois, puis une seconde environ depuis [le cache](installation.md#admx-cache) des fichiers déjà lus. Un modèle sans
ADML dans la langue prend celui d'en-US, comme l'éditeur de stratégie de groupe, et un fichier
illisible est laissé de côté : le bandeau le nomme.

![La console lit les modèles d'administration la première fois qu'elle en a besoin](../assets/screenshots/82-admx-loading.fr.png)

Vous pouvez aussi les charger à l'avance :

```powershell
Initialize-PSGPOAdmx -Path \\hardenbox.labo\SYSVOL\hardenbox.labo\Policies\PolicyDefinitions -UICulture en-US
Show-GPOManagerAvalonia
```

Sous Linux, le magasin central se lit par le partage SYSVOL monté
(`/mnt/sysvol/hardenbox.labo/Policies/PolicyDefinitions`), que la console trouve d'elle-même : voir
[le magasin central sous Linux](installation.md#central-store-linux). Dès que le magasin central du
domaine est là, la console le lit, comme GPMC : **Modèles d'administration** est alors bleu dans
l'arborescence, et son info-bulle donne le dossier d'où viennent les fichiers ADMX.

## Se repérer dans la fenêtre

![Les détails d'une GPO](../assets/screenshots/02-gpo-details.fr.png)

- **À gauche** : le domaine, ses OU avec leurs liens de GPO (par ordre de lien),
  **Objets de stratégie de groupe**, et **GPO supprimés** (la corbeille, tirée des sauvegardes).
- **À droite** : les détails de la sélection, et pour une GPO ses onglets **Paramètres** et
  **Historique**.
- **Clic droit** : ce que vous pouvez faire à cet endroit, comme dans GPMC (créer et lier, lier une
  GPO existante, modifier, supprimer un lien, supprimer, restaurer, approuver…). Seul ce que votre
  compte a le droit de faire est proposé.
- **En haut** : Actualiser, le navigateur ADMX, la fenêtre **Paramètres** (configuration du domaine).
- **En bas** : cet ordinateur, son domaine, et le contrôleur de domaine avec son service
  d'annuaire.

## Les stratégies de mot de passe

**Mots de passe**, dans la barre de navigation, gère les stratégies de mot de passe affinées (PSO) du
domaine, comme le Centre d'administration Active Directory : les créer, les appliquer, et voir celle que
reçoit un utilisateur ou un groupe, et pourquoi.

Voir [stratégies de mot de passe](../features/password-policies.md).

## En ligne de commande

Tout ce que fait la fenêtre est aussi une commande, pour les scripts et les tâches planifiées :

```powershell
$Directory = Get-PSGPODirectory -Server dc.hardenbox.labo
Backup-PSGPO -Directory $Directory -Path /srv/gpo-backups
Get-PSGPODrift -Directory $Directory -Path /srv/gpo-backups | Where-Object State -EQ Drifted
```

Voir [les commandes](../reference/commands.md).
