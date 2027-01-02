# Installation

HMAD est un module PowerShell. Il demande **PowerShell 7.4 ou plus** sur toutes les
plateformes ; le reste dépend de ce que vous en faites, et où.

## Le module

HMAD s'installe avec `apt` sous Debian et Ubuntu, et sur toutes les plateformes depuis les
[releases de son dépôt](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases)
sur GitHub. Le module est le même : celui que les tests de la release ont exécuté. Il n'est pas encore sur la
PowerShell Gallery : un module nommé HMAD n'y serait pas celui-ci.

=== "Debian et Ubuntu"

    HMAD a son dépôt APT, pour Debian 12 et 13 (amd64, arm64) et Ubuntu 24.04 et 26.04 (amd64).
    PowerShell vient du dépôt de Microsoft : si PowerShell est déjà installé, sautez les premières
    commandes.

    ```bash
    # PowerShell : le dépôt de Microsoft
    sudo apt update && sudo apt install ca-certificates curl
    . /etc/os-release
    folder=$(mktemp -d)
    curl -fsSLo "$folder/microsoft.deb" "https://packages.microsoft.com/config/$ID/$VERSION_ID/packages-microsoft-prod.deb" \
      && sudo dpkg -i "$folder/microsoft.deb"
    ```

    ```bash
    # HMAD : la clé de son dépôt
    sudo apt install curl gpg
    sudo curl -fsSLo /usr/share/keyrings/hardensamba-hmad.gpg https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/apt/hardensamba-hmad.gpg
    sudo chmod 0644 /usr/share/keyrings/hardensamba-hmad.gpg
    gpg --show-keys /usr/share/keyrings/hardensamba-hmad.gpg
    ```

    La clé doit avoir cette empreinte : `CEED2BE99F688E42D5A2D07A10FE3996F442F348`.

    ```bash
    # HMAD : son dépôt, son paquet
    echo "deb [signed-by=/usr/share/keyrings/hardensamba-hmad.gpg] https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/apt preview main" \
      | sudo tee /etc/apt/sources.list.d/hmad.list
    sudo apt update
    sudo apt install hmad
    ```

    ```bash
    kinit administrator@HARDENBOX.LABO
    hmad                                # ou HMAD, dans le menu des applications
    ```

    - Le paquet installe ce que HMAD demande sous Linux ([plus bas](#linux)) et contient le runtime
      Avalonia : rien n'est téléchargé à la première fenêtre.
    - `hmad` prend les paramètres de `Start-HMAD` (`hmad -Server dc.example.com -View Users`). Chaque
      utilisateur a aussi le module dans PowerShell : `Import-Module HMAD`.
    - La suite `preview` a les cinq dernières versions et les cinq dernières préversions, à partir de
      1.0.0-preview2 (les paquets d'avant restent dans les releases) ; la suite `stable` laisse de côté les
      préversions, et reste vide jusqu'à la première version qui n'en est pas une.
    - Supprimez avant une copie extraite à la main (`~/.local/share/powershell/Modules/HMAD`,
      `/usr/local/share/powershell/Modules/HMAD`) : c'est elle que PowerShell chargerait.

    Pour l'enlever : `sudo apt purge hmad`. Sans le dépôt APT, une release a le paquet :
    [installation hors ligne](offline.md).

=== "Release"

    Téléchargez `HMAD-<version>.zip` depuis la page de la release (ou l'archive de votre plateforme,
    `HMAD-<version>-win-x64.zip`..., qui a aussi le runtime Avalonia :
    [installation hors ligne](offline.md), qui dit aussi comment vérifier ce que vous avez téléchargé).
    Elle contient le dossier `HMAD` : extrayez-le dans un dossier de modules de PowerShell.

    ```powershell
    # Windows ; pour tous les utilisateurs, en administrateur : $env:ProgramFiles\PowerShell\Modules
    Unblock-File ./HMAD-1.0.0-preview5.zip
    Expand-Archive ./HMAD-1.0.0-preview5.zip -DestinationPath "$HOME\Documents\PowerShell\Modules"
    ```

    ```powershell
    # Linux ; pour tous les utilisateurs, en root : /usr/local/share/powershell/Modules
    Expand-Archive ./HMAD-1.0.0-preview5.zip -DestinationPath ~/.local/share/powershell/Modules
    ```

    ```powershell
    Import-Module HMAD
    Start-HMAD
    ```

=== "Depuis le dépôt"

    ```powershell
    git clone https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools.git
    cd Harden-Box-For-Samba-AD-Management-Tools
    pwsh -File CI/03_Build.ps1          # construit HMAD/HMAD.psm1 depuis Code/ et OADUC/Code/
    Import-Module ./HMAD/HMAD.psd1
    Start-HMAD
    ```

Une entreprise qui a son dépôt PSResourceGet peut y publier le dossier `HMAD` d'une release
(`Publish-PSResource -Path ./HMAD -Repository <son nom>`), et installer HMAD de là
(`Install-PSResource -Name HMAD -Prerelease -Repository <son nom>` : HMAD n'a que des préversions pour l'instant).

### Venir de HGPM ou d'OADUC

HMAD remplace les deux modules, et continue avec ce qu'ils ont : il lit leurs configurations du domaine
dans SYSVOL, reprend les paramètres et les journaux de l'utilisateur, et garde les journaux d'audit, les
sauvegardes, les sources d'événements `HGPM` et `OADUC`, les variables `PSGPOTOOLS_*` et `OADUC_*` et les
noms des commandes `*-PSGPO*` et `*-OADUC*`. Ses propres fichiers sont dans des dossiers nommés `HMAD` :
la [mise à jour](#update-from-older) dit ce qui est déplacé, et quand.

1. **Désinstallez HGPM et OADUC.** Les trois modules ont des commandes de mêmes noms : PowerShell les
   chargerait depuis le premier module qu'il trouve. Les add-ons qui les demandent d'abord.

    ```powershell
    Uninstall-PSResource -Name HGPM -Version '*'
    Uninstall-PSResource -Name OADUC -Version '*'
    Get-Module -ListAvailable HGPM, OADUC          # rien
    ```

2. **Modifiez les scripts et les tâches planifiées** qui les importent : `Import-Module HMAD`.
3. **Renommez les add-ons.** Un add-on est désormais un module `HMAD.<nom>`, avec l'étiquette
   `HMADAddOn`, qui demande HMAD : un add-on nommé `HGPM.<nom>` ou `OADUC.<nom>` n'est pas chargé
   ([add-ons](../technical/add-ons.md)).

`Start-HGPM` et `Start-OADUC` ouvrent [la fenêtre HMAD](../features/start-hmad.md). Pendant le
changement, une console de HGPM et une de HMAD peuvent travailler sur le même domaine : elles lisent la
même configuration tant que personne ne la modifie avec HMAD, ni ne la déplace.

### Mettre à jour depuis 1.0.0-preview4 ou avant, depuis HGPM ou OADUC { #update-from-older }

Jusqu'à 1.0.0-preview4, HMAD gardait ses fichiers dans les dossiers de HGPM (`PSGPOTools`) et d'OADUC
(`OADUC`). Ils sont maintenant dans des dossiers nommés `HMAD`.

**La configuration du domaine**, dans SYSVOL :

| Jusqu'à 1.0.0-preview4 | Maintenant |
|---|---|
| `SYSVOL\<domaine>\PSGPOTools\Configuration.psd1` | `SYSVOL\<domaine>\HMAD\GroupPolicy.psd1` |
| `SYSVOL\<domaine>\OADUC\Configuration.psd1` | `SYSVOL\<domaine>\HMAD\Directory.psd1` |

HMAD lit un ancien fichier tant que le nouveau n'est pas là, et n'écrit que le nouveau. Une console plus
ancienne ne lit pas les nouveaux fichiers. Sans les anciens, elle a les valeurs par défaut : pas de
circuit d'approbation, pas de journal d'audit central. Donc, dans cet ordre :

1. **Mettez d'abord à jour toutes les consoles** : chaque ordinateur, chaque tâche planifiée. D'ici là,
   ne modifiez pas la configuration du domaine avec HMAD, et n'importez pas de `Forms.json` avec des
   [onglets](../features/forms.md#tabs).
2. **Déplacez les fichiers**, en administrateur du domaine :

    ```powershell
    Move-HMADConfiguration -WhatIf
    Move-HMADConfiguration
    ```

    La commande travaille sur l'émulateur PDC. Elle ne supprime un ancien fichier qu'après avoir relu le
    nouveau, et ne remplace rien : quand les deux sont là et diffèrent, elle répond `Conflict`, et le
    nouveau reste utilisé.
3. **Les autres contrôleurs de domaine** : Samba ne réplique pas SYSVOL par lui-même. Quand votre copie de
   SYSVOL ne supprime pas les fichiers, lancez la commande sur chacun d'eux (`-Server dc2.contoso.com`).
4. **Ce qui nomme les anciens dossiers hors de HMAD** : un script de copie, une règle de supervision. Les
   permissions données sur les anciens dossiers ne sont pas reportées sur le dossier `HMAD` : il contient
   aussi [les formulaires](../features/forms.md#security), dont les commandes s'exécutent dans la session
   des administrateurs.

La console d'un administrateur restée dans une ancienne version recrée un fichier
`PSGPOTools\Configuration.psd1` vide quand elle démarre. Mettez-la à jour, puis lancez encore une fois
`Move-HMADConfiguration` : elle supprime un ancien fichier qui ne contient aucun réglage. Pour revenir à
une version plus ancienne, recopiez les deux fichiers à leurs anciennes places.

**Les fichiers de l'utilisateur** :

| | Windows | Linux |
|---|---|---|
| Les paramètres (`settings.json`, un seul fichier pour tout HMAD) | `%APPDATA%\HMAD` | `~/.config/HMAD` |
| `Logs`, `Audit`, `PolicyDefinitions`, `Avalonia` | `%LOCALAPPDATA%\HMAD` | `~/.local/share/HMAD` |
| Le cache : `Admx`, `CentralStore` | `%LOCALAPPDATA%\HMAD` | `~/.cache/HMAD` |

Il n'y a rien à faire : la première session reprend ce que contiennent les dossiers `PSGPOTools` et
`OADUC`, puis les supprime une fois vides. Rien n'est remplacé : quand les deux dossiers ont un fichier,
celui de `HMAD` reste, et un journal ou un fichier d'audit différent est gardé sous un autre nom. Un
fichier qui ne peut pas être déplacé (une autre console l'a ouvert, pas le droit d'écrire) reste où il est,
est toujours lu quand HMAD en a besoin, et la session suivante essaie de nouveau.

Sous Linux et macOS, root a ses propres dossiers, dans son dossier personnel, même dans une session qui garde
le vôtre (`sudo -E`) : seules ses sauvegardes vont dans vos documents. Quand une telle session a créé un
dossier `HMAD`, `PSGPOTools` ou `OADUC` dans votre dossier personnel avant cette version, HMAD ne peut ni y
écrire ni le reprendre : un avertissement le nomme et donne la commande qui vous le rend (`sudo chown -R`).
Lancez-la, puis ouvrez une nouvelle session : les changements du journal d'audit qui y attendaient sont
écrits avec le changement suivant.

**Ce qui ne change pas** : le dossier des sauvegardes (`PSGPOTools Backups` reste utilisé quand il est là ;
un nouveau s'appelle `HMAD Backups`), les partages centraux, les noms des fichiers de journaux
(`hgpm-*.log`, `oaduc-*.log`), les sources d'événements `HGPM` et `OADUC` et leurs numéros d'événements. Ce
qu'une variable donne (`PSGPOTOOLS_LOG_PATH`, `OADUC_DATA_PATH`...) reste où il est.

Une fois tous les ordinateurs à jour, `Console.MinimumVersion` dans la
[configuration du domaine](../reference/configuration.md#console) dit à une console qui lit cette
configuration quelle version il lui faut. Il ne compare que `1.0.0` : toutes les préversions de 1.0.0 sont pour
lui la même version. Vérifiez donc la version de chaque ordinateur (`Get-Module HMAD -ListAvailable`) avant de
lancer `Move-HMADConfiguration`.

### À côté de RSAT ou de SambaAD { #a-cote-de-rsat }

HMAD a aussi des commandes aux noms de celles des modules GroupPolicy et ActiveDirectory de Microsoft
([GroupPolicy](../compatibility-grouppolicy.md), [ActiveDirectory](../compatibility-activedirectory.md)).
Elles passent par LDAP et SMB, jamais par ADWS ; sous Windows, créer et supprimer une GPO utilisent les
outils de RSAT, comme la console ([Windows](#windows)).

Quand ActiveDirectory ou SambaAD est chargé dans la même session, les commandes de HMAD passent d'abord,
quel que soit l'ordre. GroupPolicy fait exception : PowerShell 7 le charge par Windows PowerShell, et
c'est le dernier module importé qui passe d'abord. Un script qui ne doit pas en dépendre donne le module de
la commande :

```powershell
Get-GPO -All                              # HMAD
HMAD\Get-GPO -All                         # HMAD, quoi qui soit chargé
GroupPolicy\Get-GPO -All                  # RSAT
SambaAD\Get-ADUser -Identity administrator
```

## Le runtime Avalonia

La fenêtre fonctionne sur Avalonia 11. Ses assemblies ne sont pas livrées avec le module : à la
première ouverture d'une fenêtre, la console télécharge les 21 paquets NuGet de
`Resources/AvaloniaPackages.json` pour le runtime de l'ordinateur (`win-x64`, `win-arm64`,
`linux-x64`, `linux-arm64`, `osx`), vérifie chacun avec son SHA-512 épinglé (l'empreinte du
catalogue nuget.org) avant d'extraire quoi que ce soit, puis chaque fichier du runtime avec son
SHA-256 épinglé, et les met en place d'un coup. La console vérifie de nouveau ces fichiers à chaque
chargement, et refuse une bibliothèque ajoutée à côté.

- Ils vont dans le dossier du module quand on peut y écrire, sinon dans le dossier de données de
  l'utilisateur.
- `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD=1` interdit le téléchargement (ordinateurs hors ligne : les
  [archives hors ligne](offline.md) de chaque release ont le runtime).
- `PSGPOTOOLS_NUGET_SOURCE` les prend dans un flux NuGet interne, ou un dossier de fichiers
  `.nupkg`, au lieu de nuget.org ; les empreintes épinglées s'appliquent de même
  ([installation hors ligne](offline.md#un-flux-nuget-interne)). Un téléchargement est essayé
  trois fois, deux minutes chacune.
- `Avalonia/Get-AvaloniaBinaries.ps1` les installe à l'avance, ou pour un autre ordinateur. Il
  charge le module : depuis le dépôt, construisez-le d'abord (`CI/03_Build.ps1`).

```powershell
./HMAD/Avalonia/Get-AvaloniaBinaries.ps1 -Rid linux-x64
```

Les commandes qui n'ouvrent pas de fenêtre (sauvegardes, écart, approbation…) n'ont jamais besoin
d'Avalonia.

## Les fichiers ADMX

Le module n'embarque pas de fichiers ADMX : la console lit ceux du magasin central du domaine
(`\\domaine\SYSVOL\domaine\Policies\PolicyDefinitions`), de Windows (`%windir%\PolicyDefinitions`)
ou du SYSVOL d'un contrôleur de domaine Samba, sinon demande un dossier. Quand le domaine n'a pas de
magasin central, elle [propose de le créer](#central-store-proposed) à un administrateur du domaine.
Comme GPMC, elle prend le magasin central du domaine qu'elle montre dès qu'il a des fichiers ADMX (sous
Linux, par le partage SYSVOL monté, sinon copié par SMB :
[le magasin central sous Linux](#central-store-linux)) ; un dossier choisi dans sa fenêtre est lu quand
il n'y a pas de magasin central. **Modèles d'administration**, dans l'arborescence de l'éditeur, dit d'où ils viennent : son dossier est bleu quand ils viennent du
magasin central, et son info-bulle et ses détails donnent le dossier. `Initialize-PSGPOAdmx` sans
`-Path` prend aussi le magasin central. Les fichiers d'un dossier
sont analysés une fois, puis lus dans un cache de l'utilisateur tant qu'ils gardent leurs noms,
tailles et dates (`%LOCALAPPDATA%\HMAD\Admx` sous Windows ; `$XDG_CACHE_HOME/HMAD/Admx`,
sinon `~/.cache/HMAD/Admx` ailleurs ; `-NoCache` les analyse). Là où il n'y en a pas (un
ordinateur Linux, un domaine sans magasin central), `Install-PSGPOAdmx` installe ceux de Windows
depuis le paquet de Microsoft, *Administrative Templates (.admx) for Windows 11* (un `.msi` de
download.microsoft.com : 236 fichiers `.admx`, leurs fichiers `.adml` en 22 langues). HMAD ne les
livre ni ne les redistribue : ce sont les fichiers de Microsoft, selon ses conditions. La commande
extrait le paquet sans l'installer (`msiexec /a` sous Windows ; sous Linux et macOS `msiextract`,
du paquet `msitools` : `sudo apt install msitools`, `sudo dnf install msitools`,
`brew install msitools`). Le module épingle le paquet (sa taille et son SHA-256) et chaque ensemble
de ses fichiers (les `.admx`, chaque langue) : un paquet ou des fichiers qui diffèrent sont refusés
avant que rien ne soit écrit.

```powershell
Install-PSGPOAdmx                                    # en-US et la langue de la session, à côté du module
Install-PSGPOAdmx -UICulture en-US, fr-FR            # les langues choisies
Install-PSGPOAdmx -AllLanguages -Path ~/PolicyDefinitions
Install-PSGPOAdmx -CentralStore -Server dc.hardenbox.labo -UICulture en-US, fr-FR   # le magasin central du domaine
Install-PSGPOAdmx -MsiPath './Administrative Templates (.admx) for Windows 11 Sep 2026 Update.msi'   # sans internet
```

Sans `-Path`, les fichiers vont à côté du module quand on peut y écrire, sinon dans le dossier de
données de l'utilisateur (`HMAD/PolicyDefinitions`) : la console les y trouve. Avec
`-CentralStore`, ils vont dans `SYSVOL\<domaine>\Policies\PolicyDefinitions` du contrôleur de
domaine (un compte qui peut écrire SYSVOL : un administrateur du domaine), comme pour GPMC : toutes
les consoles du domaine les lisent alors. Les fichiers ADMX déjà présents sont gardés, ceux de même
nom remplacés ; s'il y en a déjà, ajoutez `-Force`. Un ordinateur sans internet : téléchargez le
paquet sur un autre (la page de Microsoft est dans l'erreur d'un téléchargement qui échoue) et
donnez-le avec `-MsiPath` ; il est vérifié comme un téléchargement.

### Le magasin central proposé par la console { #central-store-proposed }

Quand Gestion de stratégie de groupe s'ouvre sur un domaine qui n'a pas de magasin central, et que votre
compte administre le domaine, une fenêtre propose de le créer, même quand un dossier de fichiers ADMX a
déjà été choisi sur cet ordinateur : HMAD et GPMC modifient alors les GPO avec les mêmes modèles, sur
tous les ordinateurs du domaine.

![La fenêtre qui propose le magasin central](../assets/screenshots/hmad-central-store.fr.png){ width="640" }

- **Fichiers ADMX à télécharger** : ceux de Windows, toujours, et ceux des produits que vous cochez
  (Office, Firefox, Adobe, Edge, Chrome, Google Update), avec la taille de chaque paquet. Ils viennent
  de leurs éditeurs, et sont vérifiés avec le SHA-256 que HMAD en connaît
  ([autres produits](#product-admx)).
- **Langues** : l'anglais, toujours ; celles de l'interface et de la session sont cochées au départ.
- **Créer le magasin central** télécharge les fichiers et les écrit dans SYSVOL, une ligne par produit.
  La console reste utilisable pendant ce temps, et lit le magasin dès qu'il est prêt. Un nouveau
  magasin est écrit à côté, puis prend son nom une fois complet : une copie en échec ne laisse pas un
  morceau de magasin. Un produit en échec dit pourquoi, et **Réessayer** fait ce qui reste. **Annuler**
  arrête un téléchargement ; les fichiers en cours d'écriture dans SYSVOL sont terminés d'abord, et
  HMAD reste ouvert jusque-là.
- **Utiliser les fichiers ADMX d'un dossier...** prend plutôt un dossier `PolicyDefinitions`, pour cet
  ordinateur seulement.
- **Plus tard** ferme la fenêtre : elle revient à la session PowerShell suivante, sauf si
  **Ne plus le proposer pour ce domaine** est coché. La console prend le dossier choisi la dernière
  fois, sinon sous Windows, comme GPMC, celui de l'ordinateur (`%windir%\PolicyDefinitions`). Sans
  aucun fichier ADMX, elle s'ouvre quand même : les paramètres que les modèles décrivent s'affichent
  comme des valeurs de Registre et ne peuvent pas être modifiés, et un bandeau le dit, avec un bouton
  vers le magasin ou vers un dossier.

**Magasin central (ADMX)...**, dans le menu du domaine (clic droit), ouvre la même fenêtre à tout
moment : elle crée le magasin, ou y ajoute les fichiers d'autres produits et d'autres langues. Les
fichiers de même nom sont remplacés, les autres gardés. Les commandes font de même, depuis un script ou
sans internet : `Install-PSGPOAdmx -CentralStore`, ci-dessus, et
`Install-PSGPOProductAdmx -CentralStore`, ci-dessous. Sous Linux, les paquets demandent `msitools`
(Windows) et `cabextract` (Office, Edge), et l'écriture `smbclient` ([Linux](#linux)).

### Les fichiers ADMX d'autres produits { #product-admx }

Les stratégies des autres produits que Windows viennent avec leurs propres fichiers ADMX, qu'un
administrateur ajoute au magasin central pour GPMC : la console les y lit aussi, dans le même
dossier que ceux de Windows. `Install-PSGPOProductAdmx` installe ceux de sept produits depuis leurs
éditeurs, comme `Install-PSGPOAdmx` ceux de Windows, dans un dossier ou le magasin central :

| Produit (`-Name`) | Éditeur | Paquet | Fichiers ADMX |
|---|---|---|---|
| `Office` : Microsoft 365 Apps, Office LTSC, Office 2016 à 2024 | Microsoft | `admintemplates_x64_<version>_en-us.exe` | `office16.admx`, `word16.admx`, `excel16.admx`, `outlk16.admx`... (12 fichiers, 12 langues) |
| `Firefox` | Mozilla | `policy_templates_v<version>.zip` (GitHub) | `firefox.admx`, `mozilla.admx` |
| `AdobeAcrobat`, `AdobeReader` | Adobe | `AcrobatADMTemplate.zip`, `ReaderADMTemplate.zip` | `AcrobatDC.admx`, `AcrobatReaderDC.admx` (en-US seulement) |
| `Edge` | Microsoft | `MicrosoftEdgePolicyTemplates.cab` | `msedge.admx`, `msedgeupdate.admx`, `msedgewebview2.admx` |
| `Chrome`, `GoogleUpdate` | Google | `policy_templates.zip`, `googleupdateadmx.zip` | `chrome.admx`, `GoogleUpdate.admx`, et `google.admx` qu'ils partagent |

```powershell
Get-PSGPOProductAdmx | Format-Table Name, Publisher, Version, Languages   # les produits et la version épinglée
Install-PSGPOProductAdmx -Name Office, Firefox -CentralStore -Server dc.hardenbox.labo -UICulture en-US, fr-FR
Install-PSGPOProductAdmx -Name Edge, Chrome, GoogleUpdate     # à côté de ceux de Windows (Install-PSGPOAdmx)
Install-PSGPOProductAdmx -Name Office -PackagePath ./admintemplates_x64_5568_1000_en-us.exe   # sans internet
Install-PSGPOProductAdmx -SourcePath ~/Downloads/Zoom/PolicyDefinitions -CentralStore -Server dc.hardenbox.labo
```

Comme pour Windows, le module épingle le paquet de chaque produit (`HMAD/Resources/AdmxProducts.json` :
son adresse, sa taille et son SHA-256) et le SHA-256 de chacun de ses fichiers `.admx` et `.adml` :
un paquet ou un fichier qui diffère est refusé avant que rien ne soit écrit. Les paquets sont ceux
de leurs éditeurs, sous leurs conditions ; HMAD ne les livre ni ne les redistribue. Rien d'un paquet
n'est exécuté : une archive zip est lue, un cabinet extrait (`expand` sous Windows, `cabextract` ou
7-Zip sous Linux et macOS : `sudo apt install cabextract`), et le programme d'Office est lu pour le
cabinet qu'il contient. Les fichiers sont retrouvés dans le paquet par leur contenu, où qu'il les
range : le paquet d'Office met les fichiers `.adml` de ses 12 langues côte à côte (`word16.adml`,
`word16.adml0`...), chacun épinglé à sa place dans le dossier de sa langue.

- Les langues : `-UICulture`, `-AllLanguages`, par défaut en-US et la langue de la session. Une
  langue qu'un produit n'a pas est laissée avec un avertissement : GPMC et HMAD montrent ses
  stratégies en en-US.
- Les fichiers `.admx` d'un produit déjà présents ne sont remplacés qu'avec `-Force` ;
  `google.admx`, que Chrome et Google Update partagent, n'arrête pas le second.
- Un fichier qui déclare l'espace de noms d'un fichier d'un autre nom déjà présent est refusé : GPMC
  refuse un magasin où deux fichiers déclarent un même espace de noms. Un produit dont les fichiers
  utilisent ceux de Windows (`windows.admx`) est installé avec un avertissement quand ils n'y sont pas.
- `-CentralStore` inscrit l'installation dans le journal d'audit (`InstallAdmx`, avec le produit, sa
  version et le SHA-256 de son paquet).

Une version d'un produit plus récente que celle épinglée, ou un autre produit (Zoom, 7-Zip,
FSLogix...) : extrayez ses fichiers et donnez leur dossier avec `-SourcePath`. Le dossier (ses
fichiers `.admx`, et un dossier par langue avec les fichiers `.adml`) est vérifié comme GPMC le lit :
chaque fichier `.admx` a son fichier `.adml` dans chaque langue installée, avec les chaînes et les
présentations qu'il nomme. Les dossiers des langues prennent le nom de leur culture (`fr-FR`, pas
`fr-fr`) : le SYSVOL d'un contrôleur de domaine Samba les distingue, une copie faite sur son disque
laisserait un dossier de langue que la console ne lit pas. Pour les mainteneurs,
`CI/Update-AdmxProductCatalog.ps1` épingle un nouveau paquet d'un produit.

### Le magasin central sous Linux { #central-store-linux }

Sous Windows, la console et `Initialize-PSGPOAdmx` lisent le magasin central du domaine par son
partage, `\\<domaine>\SYSVOL\<domaine>\Policies\PolicyDefinitions`, comme GPMC. Linux n'a pas de
chemin vers un partage. HMAD lit le magasin central, dans cet ordre :

- par le partage SYSVOL **monté** (mount.cifs), qu'il trouve de lui-même dans `/proc/mounts` et
  `/etc/fstab`, le SYSVOL du contrôleur de domaine lu en premier ;
- dans le SYSVOL d'un contrôleur de domaine Samba, sur son disque
  (`/var/lib/samba/sysvol/<domaine>/Policies/PolicyDefinitions`), que Samba réserve à root et à
  `BUILTIN\Administrators` ;
- sinon **par SMB**, comme il lit les GPO : `smbclient` et le ticket Kerberos de la session copient
  le magasin dans le cache de l'utilisateur
  (`$XDG_CACHE_HOME/HMAD/CentralStore/<domaine>/Policies/PolicyDefinitions`, sinon
  `~/.cache/HMAD/CentralStore/...`). Chaque démarrage de la console liste le magasin et ne
  recopie que les fichiers modifiés, en supprimant ceux qui ont disparu ; un magasin vidé emporte
  sa copie.

Rien à monter, pas de root : un magasin central créé depuis Linux est lu aussitôt par toutes les
consoles, sous Windows comme sous Linux. Quand il ne peut pas être lu par SMB (pas de ticket, pas de
`smbclient`, les droits du compte), la fenêtre ADMX dit pourquoi et quoi faire, l'avertissement de
la console aussi ; la console lit entre-temps la dernière copie faite, s'il y en a une.
`Initialize-PSGPOAdmx` sans `-Path` prend le montage, le disque, ou la dernière copie faite par la
console.

**1. Créer le magasin central**, depuis Linux, avec le ticket Kerberos d'un compte qui écrit dans
SYSVOL (un administrateur du domaine). Les fichiers passent par SMB (`smbclient`) ; le paquet de
Windows demande `msitools`, ceux d'Office et d'Edge `cabextract` :

```bash
sudo apt install smbclient msitools cabextract        # Debian et Ubuntu
kinit administrator@HARDENBOX.LABO
```

```powershell
$domain = Get-PSGPODirectory -Server dc.hardenbox.labo
Install-PSGPOAdmx -CentralStore -Directory $domain -UICulture en-US, fr-FR                     # Windows
Install-PSGPOProductAdmx -Name Office, Firefox, Edge -CentralStore -Directory $domain -UICulture en-US, fr-FR
```

```bash
smbclient //dc.hardenbox.labo/sysvol --use-kerberos=required -c 'ls hardenbox.labo\Policies\PolicyDefinitions\*.admx'
```

Écrivez les fichiers par SMB, comme ces commandes, pas par une copie sur le disque du contrôleur de
domaine : là, un dossier de langue `fr-fr` à côté de `fr-FR` serait un autre dossier, que les
consoles ne lisent pas.

**2. Facultatif : monter le partage SYSVOL sur chaque console Linux**, pour lire le magasin sur
place plutôt qu'une copie, en root, avec le script des
[sauvegardes centrales](../features/backup-history.md) : Kerberos, multi-utilisateur (chaque compte
atteint le partage avec son propre ticket, le serveur vérifie ses droits), `--fstab` pour qu'il se
monte de lui-même à chaque démarrage. Il demande `cifs-utils` et `keyutils` :

```bash
sudo ./New-PSGPOShareMount.sh //dc.hardenbox.labo/sysvol --fstab          # /mnt/sysvol
ls /mnt/sysvol/hardenbox.labo/Policies/PolicyDefinitions
```

[Télécharger linux/New-PSGPOShareMount.sh](../assets/scripts/linux/New-PSGPOShareMount.sh){ download }

**3. Rien à choisir** : la console trouve le magasin (dans le montage, sinon sa copie par SMB),
avant tout dossier choisi auparavant, et le relit à chaque démarrage, depuis [le cache](#admx-cache)
tant que ses fichiers ne changent pas ; ses **Modèles d'administration** sont bleus, le dossier du
magasin dans leur info-bulle. `Initialize-PSGPOAdmx` sans `-Path` le prend aussi :

```powershell
Initialize-PSGPOAdmx -UICulture fr-FR            # /mnt/sysvol/hardenbox.labo/Policies/PolicyDefinitions
```

Sur le labo Samba, le magasin de Windows et de sept produits (258 fichiers `.admx`, 11 699
stratégies) est analysé en 7 secondes environ par le montage, puis lu en 4 secondes environ depuis
le cache. Par SMB, sur un contrôleur de domaine HardenBox, la première copie d'un magasin de 708
fichiers (Windows en en-US et fr-FR) prend 3 secondes environ, chaque démarrage suivant une demi-seconde.

![Les modèles d'administration lus depuis le magasin central, monté sous Linux : un dossier bleu, le magasin dans ses détails](../assets/screenshots/95-central-store.fr.png){ width="560" }

### Le cache des fichiers ADMX { #admx-cache }

Analyser un dossier `PolicyDefinitions` prend quelques secondes, et chaque session PowerShell le
referait : ce qu'un chargement lit est gardé dans un cache de
l'utilisateur, un fichier par dossier et par langue (`%LOCALAPPDATA%\HMAD\Admx` sous
Windows ; `$XDG_CACHE_HOME/HMAD/Admx`, sinon `~/.cache/HMAD/Admx` ailleurs).

- **Quand il est écrit** : la première fois qu'un dossier est chargé dans une langue, par ce qui le
  charge : la console des GPO la première fois qu'elle a besoin des stratégies (l'éditeur, les
  onglets **Paramètres** et **Historique**, un rapport ; jamais pour les liaisons, la délégation ou
  l'approbation), ou avant de s'ouvrir avec `-PolicyDefinitions` ; l'éditeur seul (`-NoDirectory`)
  et Policy Analyzer à leur démarrage ; **Charger** dans la fenêtre des ADMX ;
  `Initialize-PSGPOAdmx`. Il est écrit à côté, puis renommé : une console qui s'ouvre pendant ce
  temps lit l'ancien fichier ou le nouveau, jamais la moitié d'un.
- **Quand il est lu** : tant que les fichiers `.admx`, et les fichiers `.adml` de la langue et
  d'en-US, gardent leurs noms, tailles et dates, avec la même version de HMAD. Un fichier ajouté,
  modifié ou supprimé (un nouveau modèle dans le magasin central), ou une mise à jour de HMAD, et le
  chargement suivant analyse de nouveau les fichiers et réécrit le cache : quelques secondes encore
  une fois.
- **Quand il n'est pas écrit** : avec `-NoCache`, après une erreur, ou quand un fichier a été
  écarté pour une raison qui peut passer (le réseau, les droits) : le chargement suivant analyse de
  nouveau les fichiers plutôt que de garder un chargement auquel il en manque. Un cache qui ne peut
  pas être écrit ne fait que ralentir le chargement suivant.
- **Le vider** : supprimez son dossier, rien d'autre n'est perdu ; le chargement suivant le réécrit.

```powershell
Remove-Item -Recurse -Force "$env:LOCALAPPDATA\HMAD\Admx"   # Windows
Remove-Item -Recurse -Force ~/.cache/HMAD/Admx              # Linux, sans XDG_CACHE_HOME
```

## Windows

| Besoin | Pourquoi | Comment |
|---|---|---|
| Un compte du domaine | la console lit le domaine avec l'identité de la session (Kerberos) | ouvrez une session avec, ou `-Credential` avec `-UseSsl` |
| Outils RSAT de gestion des stratégies de groupe | créer et supprimer des GPO (`New-GPO`, `Remove-GPO`) | `Add-WindowsCapability -Online -Name 'Rsat.GroupPolicy.Management.Tools~~~~0.0.1.0'` (Windows 10/11), `Install-WindowsFeature GPMC` (Server) |
| Outils RSAT Active Directory | facultatif : seuls les scripts de test s'en servent | `Add-WindowsCapability -Online -Name 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0'` |

Le module GroupPolicy est un module Windows PowerShell : PowerShell 7 le masque à
`Get-Module -ListAvailable` et le charge par sa compatibilité Windows PowerShell. La console le
trouve avec `-SkipEditionCheck`.

SYSVOL est lu et écrit par son chemin UNC (`\\dc\SYSVOL\domaine\Policies\{GUID}`), avec
l'identité de la session.

!!! warning "Une session ouverte en SSH avec une clé"
    Une session OpenSSH ouverte avec une clé n'a pas d'identifiants réseau (ouverture S4U) : les
    connexions LDAP échouent et SYSVOL est inaccessible. Lancez la console dans une session
    interactive, ou en SSH avec un mot de passe.

## Linux

Le [paquet Debian](#le-module) installe tout cela, sauf `cifs-utils` et `keyutils`.

| Besoin | Pourquoi | Debian / Ubuntu | RHEL / Fedora |
|---|---|---|---|
| Bibliothèque cliente OpenLDAP | LDAP depuis .NET | `apt install libldap2` | `dnf install openldap` |
| Module SASL GSSAPI | Kerberos sur LDAP | `apt install libsasl2-modules-gssapi-mit` | `dnf install cyrus-sasl-gssapi` |
| Client Kerberos | le ticket qu'utilise la console | `apt install krb5-user` | `dnf install krb5-workstation` |
| `smbclient` | lire et écrire SYSVOL | `apt install smbclient` | `dnf install samba-client` |
| `samba-tool`, bindings Python de Samba | créer et supprimer des GPO, droits SYSVOL | `apt install python3-samba samba-common-bin` | `dnf install samba-tools python3-samba` |
| `msitools`, `cabextract` | installer les fichiers ADMX : de Windows (`Install-PSGPOAdmx`), d'Office et d'Edge (`Install-PSGPOProductAdmx`) | `apt install msitools cabextract` | `dnf install msitools cabextract` |
| `cifs-utils`, `keyutils` | facultatif : lire le magasin central sur place, le partage SYSVOL monté ; sans lui, `smbclient` le copie ([le magasin central sous Linux](#central-store-linux)) | `apt install cifs-utils keyutils` | `dnf install cifs-utils keyutils` |
| Une session graphique | la fenêtre (X11, ou Wayland avec XWayland) | | |

La console s'authentifie en **Kerberos** : prenez d'abord un ticket, et donnez le contrôleur de
domaine par son nom DNS (Kerberos demande le nom, pas l'adresse IP).

```bash
kinit administrator@HARDENBOX.LABO
klist
```

Aucun mot de passe n'est jamais donné à `samba-tool` ni à `smbclient`, ni envoyé en LDAP en
clair : avec `-Credential`, utilisez `-UseSsl` (LDAPS), et les modifications demandent tout de
même un ticket Kerberos.

!!! note "-Credential sous Windows"
    Sous Windows, un domaine lu avec `-Credential` (et `-UseSsl`) est modifié avec ce compte dans
    l'annuaire **et dans SYSVOL** : la console ouvre une connexion SMB à `\\<dc>\SYSVOL` avec
    lui, comme `net use \\<dc>\SYSVOL /user:...`. Windows n'a qu'un compte par serveur dans une
    session : si la session atteint déjà ce serveur avec un autre compte, la console le dit
    (`net use \\<dc>\* /delete` ferme ces connexions). Créer et supprimer une GPO passent par RSAT,
    qui ne connaît que l'identité de la session : ils sont refusés avec `-Credential`.

## Vérifier l'installation

```powershell
Import-Module HMAD
Get-Command -Module HMAD        # les commandes publiques
Get-PSGPODirectory -Server dc.hardenbox.labo | Select-Object DomainName, Account, Source
```

La barre d'état de la fenêtre dit aussi ce que la console a trouvé : cet ordinateur, son domaine,
le contrôleur de domaine et son service d'annuaire.

## Mises à jour

L'import du module donne sa version, et dit comment obtenir une version plus récente quand il y en a une
dans les releases de GitHub :

```text
PS> Import-Module HMAD
HMAD 1.0.0-preview4
HMAD 1.0.0-preview5 is available: sudo apt update && sudo apt install hmad, then open a new PowerShell session. (Test-PSGPOUpdate for the details; PSGPOTOOLS_SKIP_UPDATE_CHECK=1 skips this check.)
```

La commande est celle de ce qui a installé HMAD :

| HMAD vient de | La commande |
|---|---|
| du dépôt APT | `sudo apt update && sudo apt install hmad` |
| du fichier d'une release (une archive, un paquet Debian), ou du dépôt git | la page de la release, ouverte dans le navigateur |
| du dépôt de votre entreprise | la page de la release ; `Test-PSGPOUpdate -Repository <son nom>` donne la commande de PSResourceGet pour ce dépôt |

L'import lit les releases de HMAD (`api.github.com`) au plus une fois par jour (`UpdateCheck.json` dans
le dossier de données local de l'utilisateur, `HMAD`), et attend 8 secondes au plus : sans réseau, il ne
donne que la version, et ne réessaie pas avant une heure. Il ne les lit pas dans une CI, dans une
session lancée avec `-NonInteractive`, ni avec `PSGPOTOOLS_SKIP_UPDATE_CHECK=1`. Rien ne s'installe tout
seul.

`Test-PSGPOUpdate` dit si une version plus récente de HMAD est publiée, et donne cette commande. Elle compare la version chargée à la dernière release comme des versions sémantiques :
`1.0.0-alpha` passe avant `1.0.0-beta`, elle-même avant `1.0.0`. Les préversions comptent quand la version
chargée en est une (ou avec `-Prerelease`). `Test-OADUCUpdate` donne la même réponse.

```powershell
Test-PSGPOUpdate
# Name             : HMAD
# InstalledVersion : 1.0.0-preview4
# LatestVersion    : 1.0.0-preview5
# UpdateAvailable  : True
# Repository       : GitHub
# UpdateCommand    : sudo apt update && sudo apt install hmad

if (Test-PSGPOUpdate -Repository Internal -Quiet) { Update-PSResource -Name HMAD -Repository Internal }
```

`-Repository` lit le dépôt PSResourceGet de votre entreprise, au lieu de GitHub.

Les [add-ons](../technical/add-ons.md#versions) sont comparés aussi, dans `AddOns`, et ceux installés avec
PSResourceGet sont dans la commande. Avec un add-on dont le paquet apporte HMAD, HMAD se met à jour avec
ce paquet : ni l'import ni les consoles ne proposent de release, et `Test-PSGPOUpdate` nomme l'add-on
dans `Package`.

### Mettre à jour HMAD

1. **Fermez** les fenêtres de HMAD et les sessions PowerShell qui l'ont importé : une session garde le
   module qu'elle a importé.
2. **Installez** la nouvelle version, comme le module a été installé :

    === "Debian et Ubuntu"

        ```bash
        sudo apt update && sudo apt install hmad
        ```

        Sans le dépôt APT, installez le paquet de la nouvelle release par-dessus l'ancien :
        [installation hors ligne](offline.md#linstaller).

    === "Release"

        Supprimez le dossier du module, puis extrayez l'archive de la nouvelle version comme la première
        fois :

        ```powershell
        Remove-Item -Recurse -Force "$HOME\Documents\PowerShell\Modules\HMAD"      # Linux : ~/.local/share/powershell/Modules/HMAD
        ```

    === "Depuis le dépôt"

        ```bash
        cd Harden-Box-For-Samba-AD-Management-Tools
        git pull
        pwsh -File CI/03_Build.ps1
        ```

    === "Un dépôt de l'entreprise"

        ```powershell
        Update-PSResource -Name HMAD -Repository Internal
        ```

    Depuis une archive ou le dépôt de l'entreprise, une nouvelle version n'a pas ce qui était installé dans le
    dossier de la précédente : le runtime Avalonia, téléchargé de nouveau à la première fenêtre, et les
    fichiers ADMX de `Install-PSGPOAdmx` sans `-Path` (`sources/PolicyDefinitions`), à réinstaller.

3. **Vérifiez** dans une nouvelle session PowerShell : l'import donne la nouvelle version, sans la
   ligne `is available`, et la pastille de la barre d'état de la fenêtre est verte.

    ```powershell
    Import-Module HMAD
    Get-Module HMAD -ListAvailable      # la nouvelle version en premier
    ```

Les changements de chaque version sont dans le [journal des modifications](../changelog.md).
