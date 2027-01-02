# L'interface

## Avalonia depuis PowerShell

La fenêtre est en [Avalonia 11](https://avaloniaui.net/), hébergée par PowerShell 7 :

- le **XAML** de chaque fenêtre est une chaîne, lue à l'exécution
  (`AvaloniaRuntimeXamlLoader.Parse`) : aucune assembly compilée dans le module ;
- l'application est démarrée une fois par session, et la fenêtre fait tourner sa propre boucle de
  messages (`Dispatcher.UIThread.MainLoop`) jusqu'à sa fermeture : l'appel bloque, comme une
  console modale ;
- une boucle dans une autre (une fenêtre ouverte depuis une autre) commence par
  `Restore-HMADDispatcherTimer` : Avalonia 11 peut y oublier l'échéance de ses minuteurs, et attendrait que
  la souris bouge ;
- les données des listes et des arbres sont de petites classes PowerShell (`AvaloniaTreeNode`,
  `AvaloniaHistoryNode`, `AvaloniaConfigurationRow`…) : Avalonia se lie à leurs propriétés.

## Une fenêtre pour toutes les consoles { #one-window }

`Start-HMAD` ([sa page](../features/start-hmad.md)) montre les consoles des stratégies de groupe et de
l'annuaire dans une seule fenêtre, avec le code qu'elles ont dans leur propre fenêtre
(`Code/HMAD/Private/HMADConsoleHost.ps1`) :

- Une console est une fonction (`Start-*Window`) dont les gestionnaires trouvent les variables dans la
  portée en cours quand ils s'exécutent, la sienne, puisqu'elle reste dans sa boucle jusqu'à la
  fermeture de la fenêtre. Dans la boucle d'une seule fenêtre, deux consoles prendraient les variables
  l'une de l'autre. Chaque page tourne donc dans un **module dynamique à elle** : les fonctions `Start-*`
  et `Initialize-*` qui font la console y sont recréées et dot-sourcées ; toutes les autres fonctions
  sont celles de HMAD, avec son état (la langue, le thème, les caches, les add-ons).
- `Open-HMADConsole` ouvre une console : dans sa fenêtre quand rien ne l'héberge, sinon dans la page en
  construction. `New-HMADConsoleWindow` lui donne alors, au lieu d'une fenêtre, le contrôle de sa page :
  le logo, le bouton du thème et la barre d'état de la console sont masqués, ceux de la fenêtre servent.
- Une page est construite la première fois que son outil est choisi, puis gardée : un outil reste comme
  il a été laissé. Une page qui ne peut pas s'ouvrir dit pourquoi, avec **Réessayer** ; les autres
  continuent. Une autre langue reconstruit les pages.
- Une fenêtre fermée quitte la mémoire avec ses pages et leurs workers : rien de la session ne les
  retient donc. La liste des fenêtres qui suivent le thème n'a que celles qui sont ouvertes ; le module
  d'une page est créé par `[psmoduleinfo]::new($true)`, car un module de `New-Module` resterait un module
  imbriqué de HMAD jusqu'à la fin de la session ; les propriétés de script des types
  (`HMADGpoType.ps1`) sont des blocs hors du module, car PowerShell garde les types d'un runspace
  fermé. Il reste le code qu'Avalonia compile à chaque lecture d'un XAML.

## Le runtime

`Resources/AvaloniaPackages.json` épingle les 21 paquets NuGet de la fenêtre (Avalonia, Skia,
HarfBuzz, leurs fichiers natifs par runtime) avec le SHA-512 du catalogue nuget.org. À la première
ouverture d'une fenêtre, la console télécharge les paquets du runtime de l'ordinateur, vérifie
chaque empreinte avant d'extraire quoi que ce soit, les prépare, puis les met en place d'un coup :
dans le dossier du module quand on peut y écrire, sinon dans le dossier de données de
l'utilisateur.

## Arbres et détails sans fenêtre

`New-PSGPODirectoryTree`, `New-PSGPOPolicyTree` et `Get-PSGPODirectoryDetail` construisent ce que
montre la fenêtre (nœuds, icônes, libellés, détails) sans aucun type Avalonia : ils sont testés sans
interface.

## Icônes

[Fluent UI System Icons](https://github.com/microsoft/fluentui-system-icons) (MIT), taille 20,
style regular, dans `Resources/Icons` : la fenêtre lit le tracé de chaque SVG comme une géométrie
Avalonia, disponible en XAML sous `{StaticResource Icon.<nom>}`. Des emoji étaient utilisés avant,
mais la plupart des bureaux Linux n'ont pas de police pour les dessiner.

## Pièges rencontrés

!!! note "Les fermetures (closures)"
    Un gestionnaire créé avec `GetNewClosure()` tourne dans un nouveau module dynamique : il ne
    voit plus les fonctions privées du module, ni ses classes. Les gestionnaires capturent d'abord
    ce qu'ils appellent (`$Save = ${function:Save-PSGPODomainConfiguration}`,
    `$RowType = [AvaloniaConfigurationRow]`).

!!! note "Le pipeline"
    La sortie du pipeline enveloppe les objets dans `PSObject`, auquel Avalonia ne sait pas se lier :
    les listes sont construites avec `List[T]` et `foreach`. `if (...) { @(...) }` déroule une liste
    d'un seul élément : les listes sont affectées dans les branches. `Select-Object` enveloppe aussi
    ses objets : une liste faite avec lui prend `.PSObject.BaseObject` de chaque élément.

!!! note "Le bouton de la vue affichée"
    La classe `accent` du thème Fluent ne colore pas un bouton ici : les fenêtres partagent le
    style `Button.active` (`Get-PSGPOWindowResourceXaml`, avec les pinceaux des deux thèmes).

## Le code d'une fenêtre

Chaque contrôle nommé d'une fenêtre (`Name='...'` dans son XAML) est dans une variable de son nom
(`$treeView`, `$applySettingButton`…), créée à partir du XAML en une boucle
(`Get-PSGPOAvaloniaNamedControl`), et non une ligne par contrôle. La console GPO est découpée par
vue : `Start-PSGPOManagerWindow` construit la fenêtre, puis dot-source chaque vue
(`Initialize-PSGPOManagerSettingView`, `...HistoryView`, `...WmiFilterView`…), un fichier chacune,
dont l'état, les fonctions et les gestionnaires vivent dans la portée de la fenêtre tant qu'elle
est ouverte.

Une variable mal orthographiée ne serait que `$null` à l'exécution :
`PSGPOTools.WindowCode.tests.ps1` lit le code de la console (son arbre syntaxique) et échoue sur
une variable lue qui n'est ni affectée ni un contrôle de son XAML.

## Une erreur qu'aucun gestionnaire n'a traitée

Une erreur qui sort d'un gestionnaire (un clic, une minuterie, une action postée) ne ferme pas la
fenêtre : la boucle de chaque fenêtre (`Invoke-PSGPOWindowLoop -KeepOpenOnError`) la reçoit de
`Dispatcher.UIThread.UnhandledException`, l'affiche dans une notification de la fenêtre (en haut à
droite, pendant 30 secondes) et l'écrit dans le journal technique (`ERROR`, avec le script et la
ligne où elle s'est produite). La même erreur répétée dans les 5 secondes n'est dite qu'une fois.
Les tests de l'interface ouvrent les fenêtres sans elle : une erreur y arrête la boucle et fait
échouer le test.

## La barre de la connexion { #la-barre-de-la-connexion }

`New-HMADConsoleWindow` met la même barre au-dessus du contenu de chaque console, seule ou dans la fenêtre de
`Start-HMAD` (`Code/HMAD/Private/HMADConnectionBar.ps1`). Elle reste cachée tant que la console n'a pas dit comment elle
change de domaine, avec `Register-HMADConsoleConnection` et une table :

| Clé | Ce que c'est |
|---|---|
| `Directory` | un bloc : l'annuaire que la console a maintenant, `$null` quand elle n'en a pas |
| `Change` | un bloc qui prend les paramètres de `Get-OADUCDirectory` ou de `Get-PSGPODirectory`, lit le domaine, puis le montre ; il lève une erreur, sans avoir rien changé, quand il ne peut pas |
| `Busy` | un bloc : pourquoi le domaine ne peut pas changer maintenant (une opération, une modification non enregistrée), ou rien |
| `Lazy` | la console ne lit son domaine que quand quelque chose en a besoin |
| `Async` | `Change` lit dans le worker de la console, qui appelle `Complete-HMADConnectionChange` à la fin |
| `Note` | un texte affiché sous les champs |

- La console est changée sur place, pas rouverte : `Change` met le nouvel annuaire à la place de l'ancien, et relit tout ce
  qui en dépend. Ce qui ne dépend pas du domaine reste.
- Le DNS, la liste des contrôleurs de domaine et une première lecture du domaine tournent dans un worker de la barre, créé
  quand elle s'ouvre et supprimé quand elle se ferme. Un mauvais nom ou un contrôleur de domaine qui ne répond pas ne fige
  pas la fenêtre. La console lit ensuite le domaine comme le fait F5.
- La barre refuse d'elle-même tant qu'une fenêtre ouverte depuis la console est ouverte. Dans la fenêtre de `Start-HMAD`,
  toutes les fenêtres ont le même propriétaire : chacune compte pour l'outil qui était affiché quand elle s'est ouverte.
- La configuration d'un domaine va avec son annuaire. Celle de l'outil affiché est celle qui sert au code qui n'a pas
  d'annuaire.

## Les opérations longues en arrière-plan { #les-operations-longues-en-arriere-plan }

La console GPO lit et écrit des choses qui prennent des secondes ou des minutes : Actualiser (F5),
un changement de domaine ou de contrôleur de domaine, Détecter maintenant (onglet État), Sauvegarder et Tout
sauvegarder (onglet Historique), Enregistrer le rapport.... Elles tournent dans un worker de la
console : un runspace à lui, ouvert au démarrage de la console, où HMAD est importé une fois
(quelques secondes sous Windows, où le module est analysé ; la première opération l'attend). La
fenêtre reste dessinée et répond : un bandeau dit ce qui tourne, l'arbre et les détails du domaine
attendent (aucune autre modification ne commence entre-temps), et **Annuler** arrête une lecture
(pas une sauvegarde, qui écrit et n'est pas laissée à moitié).

Le bloc d'une opération tourne dans la portée du module, dans le worker : il trouve les fonctions de
HMAD, et ce dont il a besoin de la fenêtre lui est passé en arguments. Les objets de HMAD vont au
worker et en reviennent tels quels, ses classes étant les mêmes types dans les deux runspaces ; le
worker reçoit la langue de la fenêtre et la configuration du domaine où il travaille au début de l'opération, et les
fichiers ADMX chargés sont des membres statiques, déjà partagés (`PSGPOWindowOperation.ps1`,
`Initialize-PSGPOManagerOperationView`). Les tests de l'interface exécutent plutôt les opérations
sur le fil de la fenêtre, où sont leurs mocks ; le worker a ses propres tests (un résultat, une
erreur, une annulation, une seconde opération refusée).

!!! note "Les classes et les runspaces"
    Une méthode d'une classe de HMAD qui appelle le module s'exécute dans le runspace qui a défini
    la classe, celui de la fenêtre, même quand le worker l'appelle (la lecture des fichiers d'une
    GPO pour un rapport). Ce runspace ne prend un tel appel qu'entre deux commandes de son
    pipeline, jamais pendant la boucle de la fenêtre : le worker attendait sans fin. Pendant une
    opération, sa minuterie exécute `Start-Sleep -Milliseconds 0` toutes les 5 ms, ce qui permet
    à la fenêtre de les prendre. Les classes gardent leur affinité : avec `[NoRunspaceAffinity()]`,
    leurs méthodes chercheraient les fonctions du module dans la session de l'appelant, où une
    closure ou un script de l'utilisateur ne les a pas. Vérifié sur le labo Samba et le labo
    Windows : Actualiser, Détecter maintenant et un rapport dans le worker, la fenêtre répondant
    pendant ce temps.

## Tests de la fenêtre

`Start-PSGPOManagerWindow -OnShown { param($Ui) ... }` (et `Start-PSGPOPasswordPolicyWindow` pour
la console des PSO, sa fenêtre d'un PSO dans `$Ui.Editor`, `Start-HMADWindow` pour la fenêtre de
`Start-HMAD`) ouvre la vraie fenêtre et exécute le bloc
une fois qu'elle est affichée, avec ses contrôles par nom : les tests de l'interface cliquent,
saisissent et vérifient ce que montre la fenêtre, puis la fenêtre se ferme. Ils tournent sous
Windows et dans la session X d'un ordinateur Linux.
