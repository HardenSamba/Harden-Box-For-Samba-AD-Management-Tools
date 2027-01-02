# L'interface

## Avalonia depuis PowerShell

Les fenêtres sont en [Avalonia 11](https://avaloniaui.net/), hébergées par PowerShell 7.4 :

- le **XAML** de chaque fenêtre est une chaîne qu'une fonction du module construit
  (`Get-OADUCUsersWindowXaml`, `Get-OADUCAuditLogWindowXaml`...), lue à l'exécution
  (`AvaloniaRuntimeXamlLoader.Parse`) : aucune assembly compilée dans le module. Chacune prend
  `Get-OADUCWindowResourceXaml` : les styles, les icônes et les pinceaux des deux thèmes, les mêmes
  dans chaque fenêtre. Ce qui dépend des données (les éléments d'un menu, les champs d'un
  formulaire) est construit dans le code ;
- l'application est préparée une fois par processus (`SetupWithoutStarting`, le thème Fluent et
  celui du `DataGrid`) ; un module importé à nouveau la reprend. Sous Linux, `DISPLAY` vaut `:0`
  quand le processus n'en a pas ;
- les données des listes sont de petites classes PowerShell (`OADUCAvaloniaAuditRow`,
  `OADUCAvaloniaStatusItem`, `OADUCAvaloniaTreeNode`), pas des `PSCustomObject` : Avalonia se lie à leurs
  propriétés.

## Le runtime

`Resources/AvaloniaPackages.json` épingle les 21 paquets NuGet des fenêtres (Avalonia, Skia,
HarfBuzz, leurs bibliothèques natives par runtime) avec leur SHA-512, et chaque fichier du runtime
de chaque plateforme avec son SHA-256 ([formats de fichiers](file-formats.md#avaloniapackagesjson)).
À la première ouverture d'une fenêtre, la console télécharge depuis nuget.org les paquets du
runtime de l'ordinateur, vérifie chacun avant d'extraire quoi que ce soit, vérifie chaque fichier,
les prépare, puis les met en place d'un coup : dans `Avalonia/bin/<rid>` du module quand on peut y
écrire, sinon dans `HMAD/Avalonia/<version>/<rid>` du dossier de données de l'utilisateur. À
chaque chargement, le runtime est vérifié à nouveau : ses fichiers épinglés, et aucune autre
bibliothèque à côté.

`OADUC_NUGET_SOURCE` donne une autre source (un flux NuGet, ou un dossier de fichiers `.nupkg`) ;
`OADUC_AVALONIA_NO_DOWNLOAD=1` interdit le téléchargement. `HMAD/Avalonia/Get-AvaloniaBinaries.ps1`
installe le runtime à l'avance, ou pour une autre plateforme.

`Start-HMAD` charge le runtime avec la fonction des stratégies de groupe
(`Initialize-PSGPOAvaloniaRuntime`) : les mêmes paquets, les mêmes vérifications et les mêmes dossiers,
avec les variables `PSGPOTOOLS_NUGET_SOURCE` et `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD`.

## Les textes des fenêtres

Les textes sont écrits en anglais dans le code et le XAML. `ConvertTo-OADUCLocalizedXaml` traduit
le XAML d'une fenêtre avant sa lecture : les valeurs de ses attributs `Header`, `Text`, `Content`,
`Watermark`, `PlaceholderText`, `ToolTip.Tip` et `Title`, pas les liaisons (`{...}`). Les textes
que pose le code passent par `Get-OADUCText`. Les deux lisent `Resources/Strings/<culture>.psd1`
([formats de fichiers](file-formats.md#les-textes-de-linterface)).

Une fenêtre est dans la langue qu'on lui donne (`-Language`), par défaut celle de la session. La
liste de l'en-tête de `Start-HMAD` change la langue de tous les outils : la fenêtre s'ouvre de nouveau
sur le même outil, ses consoles sont reconstruites, et le choix est gardé pour le démarrage suivant.
Les commandes, leurs messages et leurs erreurs restent en anglais, sauf les erreurs de connexion, qui
sont dans la langue de la dernière fenêtre affichée dans la session.

## Le thème

Les fenêtres démarrent sur le thème du système. Le bouton **Mode sombre** / **Mode clair** de
n'importe quelle fenêtre (celle de `Start-HMAD`, une console ouverte seule) change toutes les fenêtres
ouvertes, le texte et l'icône de leur bouton aussi ; une fenêtre ouverte plus tard démarre dessus. Le
thème est celui de HMAD, pour les stratégies de groupe comme pour l'annuaire : le choix est gardé dans
les paramètres de l'utilisateur (`Theme`, dans `HMAD/settings.json`), et tant qu'un processus a
une fenêtre, il les regarde une fois par seconde, pour que ses fenêtres suivent un thème choisi dans
un autre processus.

Les pinceaux des deux thèmes (`PrimaryBrush`, `BackgroundBrush`, `TextBrush`...) sont dans
`Get-OADUCWindowResourceXaml` ; les fenêtres les utilisent en `{DynamicResource ...}`.

## Icônes

[Fluent UI System Icons](https://github.com/microsoft/fluentui-system-icons) (MIT), taille 20,
style regular, dans `Resources/Icons` : la fenêtre lit les tracés de chaque SVG comme une géométrie
Avalonia, disponible en XAML sous `{StaticResource Icon.<nom>}`, et dans le code avec
`Get-OADUCIconData`. Ajouter une icône, c'est y ajouter son SVG. Des emoji étaient utilisés avant,
mais la plupart des bureaux Linux n'ont pas de police pour les dessiner.

## Le logo

`Resources/oaduc.png` (256 x 256, transparent) est l'icône de chaque fenêtre (barre de titre,
barre des tâches) et l'image de leur en-tête, affichée en 44 x 44. Un add-on peut en donner
d'autres : son point d'accroche `WindowLogo` est appelé une fois par sorte, `Icon` ou `Header`, et
donne le chemin d'une image ([add-ons](add-ons.md)). Un chemin qui n'est pas un fichier, ou un
point d'accroche qui échoue, garde le logo de HMAD, et le journal technique le dit. Un logo qui ne
peut pas être lu laisse la fenêtre sans lui : ce n'est jamais une raison de ne pas l'ouvrir.

## Sans fenêtre

Les éléments de la barre d'état des consoles sont construits par `Get-OADUCStatusBarItem` sans
aucun type Avalonia : cet ordinateur (son nom, son système, son rôle quand c'est un contrôleur de
domaine), ses adresses, son domaine, le contrôleur de domaine d'où l'annuaire a été lu et le
compte, et la version de HMAD avec une pastille (verte : la dernière des releases sur GitHub ;
orange : une plus récente, sa commande dans l'info-bulle ; grise : les releases n'ont pas été lues).
Ils sont testés sans interface.

## Le code d'une fenêtre

Les contrôles nommés d'une fenêtre (`Name='...'` dans son XAML) sont dans une seule table (`$ui`,
`$dnsUi`...), par leur nom : une console les lit dans son XAML en une boucle
(`Get-OADUCAvaloniaNamedControl`), la fenêtre du journal d'audit à partir de la liste de leurs noms
(`Get-OADUCAvaloniaControl`). Les
fonctions d'une fenêtre sont définies en elle, et son état, ses fonctions et ses gestionnaires
vivent dans la portée de la fenêtre tant qu'elle est ouverte.

!!! note "Les fermetures (closures)"
    Un gestionnaire créé avec `GetNewClosure()` tourne dans un nouveau module dynamique : il ne
    voit plus les fonctions privées du module. HMAD garde les closures pour des données (le jeton
    d'une boucle, l'entrée d'une fenêtre du thème) ; un gestionnaire qui appelle le module n'est
    pas une closure.

## La console des utilisateurs et des ordinateurs { #la-console-des-utilisateurs-et-des-ordinateurs }

`Start-OADUCUsersWindow`, derrière `Show-OADUCUsersAndComputers`, est trop grande pour une seule
fonction : ses vues y sont chargées par dot-sourcing (`Initialize-OADUCUsers*View.ps1` : l'en-tête
et la barre d'état, l'arborescence, la liste, la recherche, les propriétés, les comptes, Nouveau,
et Déplacer, Supprimer, Renommer et Ajouter à un groupe), si bien que leurs fonctions et leurs
gestionnaires vivent dans sa portée, où chaque contrôle nommé est une variable de son nom. Leur
état est dans une seule table, `$console` : un gestionnaire qui affecte une variable ne modifie que
sa propre copie.

- **Lu une fois dessiné** : les objets d'un conteneur, une recherche, les propriétés sont lus dans
  une action postée une fois que la fenêtre a dessiné le clic (`Dispatcher.UIThread.Post`) : un
  contrôleur de domaine lointain ne retient pas le clic, et une lecture qu'un autre clic a rendue
  inutile est abandonnée. Ce qu'une modification dit dans l'état de la liste attend la liste relue
  (`StatusAfterRead`, `SelectAfterRead`).
- **Les menus d'un clic droit** sont préparés à leur ouverture (`Opening`), pour ce qui a été
  cliqué : les éléments que l'objet et le compte permettent, les séparateurs entre ceux affichés ;
  un menu sans rien à afficher ne s'ouvre pas. Les mêmes fonctions (`UpdateObjectMenu`,
  `UpdateTreeMenu`) sont appelées par les tests, car `ContextMenu.Open()` ne déclenche pas
  `Opening`.
- **Les fenêtres des actions** sont créées par des fonctions à elles, possédées par la console :
  `New-OADUCPropertiesWindow`, `New-OADUCNewObjectWindow`, `New-OADUCResetPasswordWindow`,
  `New-OADUCObjectActionWindow` (Supprimer, Renommer, Déplacer), `New-OADUCSelectObjectWindow`
  (Sélectionner des groupes, Sélectionner des utilisateurs, des contacts, des ordinateurs ou des
  groupes), `New-OADUCResultantPasswordWindow` (son panneau partagé avec la console des paramètres de
  mot de passe : `Get-OADUCResultantPasswordPanelXaml`, `Update-OADUCResultantPasswordPanel`). Leur état est dans le `Tag` de la fenêtre et de ses boutons, jamais dans une closure :
  un gestionnaire le trouve dans le contrôle qui l'a déclenché. OK appelle le bloc que la console a
  donné (`-OnAccept`) avec la réponse et un contexte (`-Context`) ; une erreur du bloc est dite dans
  la fenêtre, qui reste ouverte ; sinon elle se ferme.
- **Un texte saisi** est suivi par `PropertyChanged` de `TextBox.TextProperty` : `TextChanged`
  arrive plus tard, après le gestionnaire qui a modifié le texte d'une autre zone (les noms de
  Nouvel objet qui se suivent).

La console des paramètres de mot de passe (`Start-OADUCPasswordPolicyWindow`, derrière
`Show-OADUCPasswordSettings`) est une seule fonction, son état dans `$pso` ; sa fenêtre d'un PSO
(`New-OADUCPasswordPolicyEditorWindow`) garde aussi son état dans son `Tag`. Les variables de la
console ont des noms à elles (`$psoUi`, `$psoWindow`) : le bloc qu'une fenêtre rappelle une fois un
PSO enregistré ou supprimé tourne sous les fonctions de cette fenêtre, dont le `$ui` masquerait
celui de la console.

## La boucle d'une fenêtre

Avalonia préparé avec `SetupWithoutStarting()` ne fait tourner aucune boucle de messages de
lui-même : chaque fenêtre fait tourner la sienne (`Invoke-OADUCWindowLoop`,
`Dispatcher.UIThread.MainLoop`) jusqu'à sa fermeture, et l'appel bloque jusque-là. Le gestionnaire
qui arrête la boucle garde le jeton de sa propre fenêtre (`GetNewClosure`) : fermer une fenêtre
n'arrête que sa boucle. Dans HGPM, un gestionnaire qui cherchait le jeton au moment de s'exécuter
trouvait celui de la fenêtre dont le code tournait alors : fermer son lanceur arrêtait la boucle
d'une console ouverte depuis lui, dont la fenêtre restait ouverte sans son code.

Sous Windows, une fenêtre est mise au premier plan un instant, puis activée (`Show-OADUCWindow`) :
un processus démarré depuis un terminal l'ouvrirait derrière le terminal.

## Une erreur qu'aucun gestionnaire n'a traitée

Une erreur qui sort d'un gestionnaire (un clic, une minuterie, une action postée) ne ferme pas la
fenêtre : la boucle de chaque fenêtre (`Invoke-OADUCWindowLoop -KeepOpenOnError`) la reçoit de
`Dispatcher.UIThread.UnhandledException`, l'affiche dans une notification de la fenêtre (en haut à
droite, pendant 30 secondes, trois au plus) et l'écrit dans le journal technique (`ERROR`, le
titre de la fenêtre comme source, avec l'exception, le script et la ligne où elle s'est produite).
La même erreur répétée dans les 5 secondes n'est dite qu'une fois. Les tests de l'interface ouvrent
les fenêtres sans elle : une erreur y arrête la boucle, ferme la fenêtre et revient à l'appelant :
le test échoue.

## Les consoles dans la fenêtre de Start-HMAD { #les-consoles-dans-la-fenetre-de-start-hmad }

`Start-HMAD` montre les consoles de l'annuaire et des stratégies de groupe dans une seule fenêtre,
dans un seul processus (`Code/HMAD/Private/HMADConsoleHost.ps1`,
[plus de détails sur le site principal](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/fr/technical/user-interface/#one-window)).
Une console a un seul code, pour une fenêtre à elle et pour une page de cette fenêtre :

- Sa commande l'ouvre avec `Open-HMADConsole`, qui exécute sa fonction (`Start-OADUC*Window`,
  `Start-OADUC*Console`) : telle quelle pour une fenêtre à elle ; dans un module dynamique à
  elle pour une page. Les fonctions `Start-*` et `Initialize-*` de la console sont
  recréées dans ce module, ses variables y restent donc : les gestionnaires d'une page ne trouvent
  jamais celles d'une autre. Les autres fonctions sont celles de HMAD, avec sa langue, son thème, ses
  caches et ses add-ons.
- Son XAML passe par `New-HMADConsoleWindow` : une fenêtre, ou le contenu de la page avec ses
  ressources et ses styles. Dans une page, le logo (`logoImage`), le bouton du thème
  (`themeToggleButton`) et la barre d'état (`statusBar`) de la console sont masqués : la fenêtre a
  les siens. Sa barre d'état montre les éléments de la console affichée (`statusBarList`).
- Ses noms sont cherchés dans `Get-HMADNameScope`, ses touches (F5, Ctrl+F) sont traitées sur
  `Get-HMADKeyTarget` : la fenêtre, ou la page.
- `Invoke-OADUCWindowLoop` rend la main tout de suite dans une page : la boucle de la fenêtre de
  `Start-HMAD` la fait tourner.

Une console qui ne s'ouvre pas dit pourquoi dans sa page, avec **Réessayer**, et dans le journal
technique de la partie stratégies de groupe ; les autres outils continuent. Une nouvelle console
utilise ces fonctions et a sa ligne dans `Get-HMADTool` (`HMADTool.ps1`). Les variables du module que
lisent ses fonctions `Start-*` et `Initialize-*` (`$script:`) sont dans la liste de `Open-HMADConsole`.

## Les opérations longues en arrière-plan { #les-operations-longues-en-arriere-plan }

Une console fait tourner ce qui prend des secondes ou des minutes dans un worker
(`OADUCWindowOperation.ps1`) : un runspace à lui, ouvert par `New-OADUCWindowWorker`, où HMAD est
importé une fois (quelques secondes sous Windows, où le module est analysé ; la première opération
l'attend). La fenêtre reste dessinée et répond pendant ce temps. Aucune console de l'annuaire n'y
fait encore tourner d'opération : ses tests le font tourner dans une fenêtre à eux.

- `Start-OADUCWindowOperation` exécute un bloc dans le worker, un à la fois : un second est refusé
  tant qu'un autre tourne. Ce que renvoie le bloc revient à la fenêtre sur son fil (`-Done`), ou
  son erreur (`-Failed`).
- `Stop-OADUCWindowOperation` l'annule : le pipeline du worker est arrêté entre deux commandes (un
  appel à un contrôleur de domaine se termine d'abord), puis `-Cancelled` est appelé.
- Le bloc tourne dans la portée du module, dans le worker : il trouve les fonctions de HMAD, pas
  les variables de la fenêtre ; ce dont il a besoin lui est passé avec `-ArgumentList`. Les objets
  de HMAD vont au worker et en reviennent tels quels, ses classes étant les mêmes types dans les
  deux runspaces. Le worker reçoit la langue et la configuration du domaine de la fenêtre au début
  de l'opération.
- Sans worker (`-Worker $null`), le bloc tourne sur le fil de la fenêtre, posté : les tests de
  l'interface le font là où sont leurs mocks.

!!! note "Les classes et les runspaces"
    Une méthode d'une classe de HMAD qui appelle le module s'exécute dans le runspace qui l'appelle,
    dans son propre import de HMAD : appelée dans le worker, elle trouve l'état du module du worker,
    les add-ons que ce runspace a chargés, pas ceux de la fenêtre. Le test de l'interface le
    vérifie : un add-on de la fenêtre et un autre du worker, et une modification faite dans le
    worker refusée par l'add-on du worker. La minuterie d'une opération exécute
    `Start-Sleep -Milliseconds 0` toutes les 5 ms, pour que le runspace de la fenêtre prenne un
    appel qu'on lui fait depuis un autre fil entre deux commandes de son pipeline, pas seulement à
    la fin de la boucle de la fenêtre. `[NoRunspaceAffinity()]` sur les classes n'est pas la
    solution : leurs méthodes chercheraient les fonctions du module dans la session de l'appelant,
    où une closure ou un script de l'utilisateur ne les a pas.

## Tests de la fenêtre

`Start-OADUCUsersWindow -OnShown { param($Ui) ... }` (et `Start-OADUCPasswordPolicyWindow`,
`Start-OADUCAuditLogWindow` et les autres, les fonctions privées derrière
`Show-OADUCUsersAndComputers`, `Show-OADUCPasswordSettings`, `Show-OADUCAuditLog`...) ouvre la vraie
fenêtre et exécute le bloc une fois qu'elle est affichée, avec ses contrôles par nom : les tests de
l'interface cliquent, saisissent et vérifient ce que montre la fenêtre, puis la fenêtre se ferme, et
une erreur du bloc est l'erreur de l'appel. `Start-HMADWindow -OnShown { param($Ui) ... }` fait de même
pour la fenêtre de `Start-HMAD`, avec `$Ui.ShowPage` pour afficher un outil et `$Ui.State` pour ce qui
est affiché. Ils tournent sous Windows et dans la session X d'un
ordinateur Linux (Xvfb dans la CI), et sont sautés quand le runtime Avalonia n'est pas installé
([tests](tests.md)).
