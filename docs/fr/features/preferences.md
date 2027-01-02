# Préférences de stratégie de groupe

Le nœud **Préférences** de chaque étendue a les 21 types de préférences de
[MS-GPPREF](https://learn.microsoft.com/fr-fr/openspecs/windows_protocols/ms-gppref/), sous
**Paramètres Windows** et **Paramètres du Panneau de configuration**, comme l'éditeur de Windows les montre.

![Les préférences Registre d'une GPO](../assets/screenshots/11-editor-preferences.fr.png)

| Paramètres Windows | Paramètres du Panneau de configuration |
|---|---|
| Applications (utilisateur), Mappages de lecteurs (utilisateur), Environnement, Fichiers, Dossiers, Fichiers Ini, Registre, Partages réseau (ordinateur), Raccourcis | Sources de données, Périphériques, Options des dossiers, Paramètres Internet (utilisateur), Utilisateurs et groupes locaux, Options réseau, Options d'alimentation, Imprimantes, Options régionales (utilisateur), Tâches planifiées, Services (ordinateur), Menu Démarrer (utilisateur) |

## Les éléments

Les éléments d'un type sont listés dans leur ordre. **Nouvel élément**, **Modifier**, **Monter**,
**Descendre** et **Supprimer** les modifient, avec un formulaire généré d'après le type (schéma [MS-GPPREF]) : les 35
types d'éléments des 21 types de préférences (une imprimante TCP/IP, partagée ou locale ; un groupe
et ses membres ; une tâche planifiée ou immédiate…).

Le formulaire est en onglets, comme les boîtes de dialogue de l'éditeur de gestion des stratégies de
groupe : **Général**, ceux du type quand il en a (Récupération d'un service, Paramètres du port
d'une imprimante TCP/IP, Nombres, Symbole monétaire, Heure et Date des options régionales...), et
**Commun**, les options communes de chaque élément : description, arrêter le traitement en cas
d'erreur, exécuter dans le contexte de sécurité de l'utilisateur, supprimer l'élément quand il n'est
plus appliqué.

Ce qu'un élément contient en XML se modifie en XML, vérifié avant d'être écrit : la définition du
Planificateur de tâches d'une tâche (une tâche valide est proposée pour commencer), les valeurs de
registre des Paramètres Internet, le contenu d'une application.

Un **élément Registre** suggère pendant la frappe les clés des fichiers ADMX chargés pour sa ruche
(`HKEY_LOCAL_MACHINE` : celles des stratégies de l'ordinateur, `HKEY_CURRENT_USER` : celles des
stratégies de l'utilisateur), avec les stratégies qui les écrivent, puis les noms de valeur de la
clé choisie. Quand une stratégie gère la clé, le formulaire le dit : une préférence écrit la valeur
sur les ordinateurs pour de bon, et elle reste quand la GPO ne s'applique plus (elle les
« tatoue »), là où une stratégie est retirée avec sa GPO. Configurez plutôt la stratégie.

![Les clés des fichiers ADMX suggérées dans un élément Registre, et l'avertissement d'une clé gérée par une stratégie](../assets/screenshots/86-registry-suggestions.fr.png){ width="640" }

Un **groupe local** suggère les groupes de tout ordinateur, nommés comme GPMC les nomme
(`Administrators (built-in)`), et remplit leur SID ; ses membres s'ajoutent depuis les comptes bien
connus et ceux du domaine, avec leur SID ([comptes et SID](policy-editor.md#accounts-and-sids)).

## Comment c'est écrit

Le fichier XML du type (`Machine\Preferences\Registry\Registry.xml`…) est lu et écrit avec
`System.Xml`, comme GPMC l'écrit : `clsid` de chaque élément, `uid`, `changed` en UTC, l'image de
l'action. **Ce que la console ne modifie pas est conservé** : le ciblage au niveau de l'élément
(`Filters`), les attributs inconnus.

Ensuite la version de l'étendue augmente, et l'extension côté client du type est déclarée avec son
outil, ainsi que l'outil sous l'extension nulle `{00000000-0000-0000-0000-000000000000}`, comme le
fait GPMC.

!!! danger "Les mots de passe ne sont jamais écrits"
    Les préférences peuvent stocker un mot de passe (`cpassword`), chiffré avec une clé publiée par
    Microsoft : n'importe quel utilisateur du domaine peut le lire (MS14-025). La console n'en écrit
    jamais ; un élément qui en stocke un est signalé, et son mot de passe laissé tel quel.

L'onglet Paramètres, les sauvegardes et l'historique montrent les éléments de préférences, comparés
élément par élément par leur `uid` (le XML qu'ils contiennent, par son empreinte).
