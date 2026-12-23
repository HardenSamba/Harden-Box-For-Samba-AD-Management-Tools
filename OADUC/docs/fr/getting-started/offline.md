# Installation hors ligne

Pour un poste d'administration (PAW) ou un réseau sans internet. Les archives hors ligne de HMAD ont
l'annuaire et les stratégies de groupe, comme le module : la page
[Installation hors ligne](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/getting-started/offline/) du site principal dit ce que contient une
[release](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases), comment la vérifier (`SHA256SUMS`, son attestation, sa signature) et comment
l'installer.

Cette page a ce que les consoles de l'annuaire (`Show-OADUC*`) lisent en propre.

## Les variables

Pour que rien ne soit jamais cherché sur internet, donnez les variables des deux parties du module :

| Variable | Effet |
|---|---|
| `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD=1`, `OADUC_AVALONIA_NO_DOWNLOAD=1` | le runtime Avalonia n'est jamais téléchargé, ni par `Start-HMAD` ni par une console de l'annuaire ouverte seule : celui de l'archive est utilisé |
| `PSGPOTOOLS_SKIP_UPDATE_CHECK=1`, `OADUC_SKIP_UPDATE_CHECK=1` | les releases sur GitHub ne sont pas lues pour une version plus récente, ni par l'import du module ni par la barre d'état des consoles |

## Le runtime est vérifié à chaque fois

Chaque fichier du runtime Avalonia a son SHA-256 épinglé dans le module
(`Resources/AvaloniaPackages.json`). HMAD les vérifie à chaque chargement, et refuse une
bibliothèque ajoutée à côté : une archive modifiée, ou un fichier du runtime remplacé dans un
dossier où d'autres peuvent écrire, n'est jamais chargé. Le message nomme ce qui diffère ; supprimez
le dossier du runtime, et extrayez-le de nouveau (ou laissez HMAD l'installer, vérifié).

## Un flux NuGet interne { #un-flux-nuget-interne }

Là où les ordinateurs joignent un flux interne mais pas nuget.org, `PSGPOTOOLS_NUGET_SOURCE` le donne à
`Start-HMAD` et à `Avalonia/Get-AvaloniaBinaries.ps1`, et `OADUC_NUGET_SOURCE` à une console de
l'annuaire ouverte seule :

- l'adresse de son index de service (`https://nuget.example.com/v3/index.json` : Artifactory,
  Nexus, ProGet, Azure Artifacts...), ou l'adresse de base de ses paquets
  (`.../v3-flatcontainer/`) ;
- ou un dossier de fichiers `.nupkg` (un partage), à plat ou rangés comme un flux les range.

Quelle que soit la source, un paquet n'est installé qu'avec son SHA-512 épinglé, et chaque fichier
avec son SHA-256. Un téléchargement est essayé trois fois, deux minutes chacune.
