# EZpex

Addon de suivi de quêtes pour **WoW Forever** (client Classic, interface 16001).

EZpex affiche l'objectif en cours sous la minicarte et calcule le **chemin praticable** jusqu'au prochain objectif ou PNJ de rendu. Il trace ce chemin sur la carte du monde et sur la minicarte.

## Fonctions

- **Suivi des quêtes** : à partir de la position du personnage, EZpex ordonne les objectifs et les rendus des quêtes déjà acceptées, en tenant compte des distances. Il peut enchaîner plusieurs zones. Deux réglages séparés limitent l'écart de niveau : au-dessus du personnage (+2 au départ) et en dessous (aucune limite au départ, de 0 à 15 niveaux) ; une quête prête à rendre compte toujours. Décocher une quête dans le suivi des objectifs (ou dans Questie) la retire du trajet, pour se concentrer sur les quêtes encore suivies ; si aucune quête n'est suivie, toutes comptent. Le jeu limite le nombre de quêtes suivies : la case « Inclure les quêtes non suivies » des réglages (décochée au départ) fait compter toutes les quêtes du journal, suivies ou non. EZpex n'a pas de guide de progression : il suit seulement les quêtes du journal.
- **Rendre toutes les quêtes terminées** : le bouton « ? » doré en haut à gauche de la carte du monde (ou `/ezpex rendus`) remplace la route par une tournée de toutes les quêtes prêtes à rendre, suivies ou non, sauf celles passées. La carte montre les arrêts numérotés dans l'ordre et, en doré, le chemin à pied de l'un à l'autre (une ligne droite au-delà de 3 000 mètres ou sans chemin connu, rien entre deux continents). Une quête terminée en route s'ajoute à la tournée. Un second clic, ou « Reprendre les quêtes » dans le suivi, revient au trajet normal ; sinon la tournée s'arrête seule quand tout est rendu. Elle n'est pas mémorisée après un `/reload`.
- **Passer une quête** : le bouton en forme de flèche à droite de l'étape du suivi (ou `/ezpex passer`, ou « Passer cette quête » dans le menu clic droit) retire la quête de la route, objectifs et rendu compris, et EZpex passe à l'étape suivante. Elle reste marquée « (Passée) » dans le suivi jusqu'à « Reprendre cette quête » dans le même menu. Quand toutes les quêtes restantes sont passées, le bouton « Reprendre les quêtes » les ramène toutes. Le choix est mémorisé par personnage et oublié quand la quête quitte le journal.
- **GPS manuel** : un Maj-clic sur la carte pose une destination, qui passe avant les quêtes. Le bouton « Reprendre les quêtes » ramène au plan normal.
- **Récolte à Elwynn**. Le bouton d’herboristerie en haut à gauche de la carte affiche un circuit vert fléché sur la carte et la minicarte. Chaque clic passe à la boucle courte du lac Miroir, au grand circuit par le Val d’Est, puis masque le tracé. Les deux partent du point doré à Comté-de-l’Or (42,3 / 66,2). Le suivi des quêtes et le GPS restent indépendants.
- **Tracé du trajet** sur la carte et la minicarte, avec six styles au choix : Liseré, Fil d'Ariane, Néon, Carte au trésor, Flèches et Fondu. Chaque style a sa propre marque de destination, dorée pour une quête et turquoise pour un point GPS.
- **Flèche de direction** (optionnelle) : elle indique la direction à prendre en suivant le chemin et affiche la distance à pied jusqu'à l'arrivée. On la déplace en la glissant, et un clic droit la masque. Sa taille se règle de 50 à 200 % (molette au-dessus de la flèche, ou boutons - et + des réglages), et son texte peut montrer la distance et l'étape, la distance seule, ou rien.
- **Icônes de quête sur les mobs** : une épée rouge au-dessus des créatures à tuer pour une quête, un sac doré au-dessus de celles qui lâchent un objet de quête encore manquant. Toutes les quêtes du journal comptent, suivies ou non, mais seulement leurs objectifs pas encore terminés : l'icône disparaît quand l'objectif est rempli. Les icônes s'accrochent aux barres de nom des ennemis (réglage « Icônes de quête sur les mobs », coché au départ). Sans le réglage du jeu « Toujours afficher les barres de nom », seule la cible et les mobs en combat ont une barre, donc une icône : la sous-option « Toujours afficher les barres de nom » d'EZpex (cochée au départ) active ce réglage et les barres des ennemis à la connexion et quand on la coche, et rend l'ancienne valeur quand on la décoche. La touche des barres de nom (V par défaut) les masque jusqu'à la prochaine connexion.
- **Pierre de foyer** : un réglage permet de l'inclure ou non dans le calcul des trajets.
- **Suivi façon Questie** : toutes les quêtes suivies (toutes celles du journal si aucune ne l'est), rangées par zone sous des en-têtes gris repliables d'un clic, chacune avec son niveau entre crochets, colorée selon la difficulté, « (Terminée) » ou « (Échouée) », puis ses objectifs en retrait, colorés selon la progression. L'étape d'EZpex (avec l'épingle dorée, aussi posée sur la quête en cours) reste en tête. Au-delà de la hauteur maximale (50 % de l'écran au départ), la molette fait défiler la liste. Clics sur une quête, comme dans Questie : clic gauche pour le journal de quêtes, Maj + clic gauche pour la partager, Ctrl + clic gauche pour guider EZpex vers cette quête seulement (à la place de TomTom), « ne plus suivre » désactivé au départ ; chaque raccourci se change. Le clic droit ouvre le menu de Questie : objectifs, partager, guider vers cette quête seulement ou de nouveau vers toutes, afficher sur la carte, masquer ou afficher ses icônes sur les mobs, réduire, journal de quêtes, lien dans le chat, ne plus suivre, abandonner, lien Wowhead, verrouiller, annuler. La fenêtre « Apparence du suivi » des réglages (ou `/ezpex suivi`) reprend les options du suivi de Questie, avec ses valeurs par défaut : afficher le suivi, suivi automatique des quêtes acceptées, étape d'EZpex en tête, niveau, quêtes de la zone actuelle seulement, quêtes terminées affichées ou réduites, objectifs accomplis et ligne de remise masqués, couleur des objectifs, tri des zones (alphabétique, les plus proches, sans zones) et des quêtes (niveau, avancement, dernières acceptées, les plus proches), avec inversion, raccourcis de clic, en-tête (en haut ou en bas), affichage sans quête, verrouillage, sens d'agrandissement, largeur, hauteur, espacement, fond, bordure, fond au survol, fondu, réduire ou masquer en combat et en instance, police et taille du titre, des zones, des quêtes et des objectifs, contour. Un clic droit sur le titre réduit ou déplie le suivi.
- Le suivi a un fond transparent et se déplace en glissant son titre. Une bulle sur la minicarte ouvre les réglages. Tous les réglages sont mémorisés par personnage.

## Langues

EZpex suit automatiquement la langue du client de jeu. Il gère 10 langues : anglais (langue de base, aussi pour les clients britanniques), allemand, espagnol d'Espagne, espagnol d'Amérique latine, français, coréen, portugais du Brésil, russe, chinois simplifié et chinois traditionnel. Les autres langues retombent sur l'anglais.

- L'interface d'EZpex (réglages, suivi, flèche, messages) est traduite dans `spike/nav/locale.lua`.
- Les noms des quêtes, PNJ, objets et lieux et les indications de voyage viennent des traductions de Polestar.
- Les noms de chaque langue sont dans `EZpex/Lang/Names-<langue>.lua`. Tous les fichiers sont lus à la connexion, mais seul celui de la langue du client garde ses noms en mémoire.

## Commandes

| Commande | Effet |
| --- | --- |
| `/ezpex` ou `/eznav` | Ouvre les réglages |
| `/ezpex reprendre` | Abandonne le point GPS et reprend les quêtes ; sans point GPS, reprend les quêtes passées |
| `/ezpex rendus` | Trace la route vers tous les rendus de quêtes terminées, ou revient au trajet normal |
| `/ezpex passer` | Passe la quête de l'étape en cours |
| `/ezpex suivi` | Ouvre l'apparence du suivi |
| `/ezpex flèche` | Affiche ou masque la flèche de direction |
| `/ezpex munitions` | Guide vers le marchand de munitions le plus proche |
| `/ezpex classe` (ou `maître`) | Guide vers le maître de classe le plus proche |
| `/ezpex familiers` | Guide un chasseur vers le maître des familiers le plus proche |
| `/ezpex farm` | Passe au circuit de récolte suivant, comme le bouton de la carte |
| `/ezpex farm court`, `long` ou `off` | Affiche la boucle courte, le grand circuit ou masque le tracé |

Pour monter l’herboristerie de 19 à 50, commence par la boucle courte. Si d’autres joueurs ont déjà récolté les plantes, essaie le grand circuit. Un clic droit sur le bouton d’herboristerie permet de choisir le circuit et de filtrer les points de la carte du monde par ressource (Terrestrine, Pacifique, Feuillargent et cuivre). Le choix est mémorisé par personnage. Les points indiquent des [emplacements possibles près du circuit](https://playfulls.com/professions/zones/elwynn-forest). Certains sont en sous-sol et leur disponibilité en jeu varie. Le circuit est un tracé fixe, sans recalcul selon le terrain.

Les mots anglais fonctionnent aussi, quelle que soit la langue du client : `resume`, `arrow`, `ammo`, `class`, `trainer`, `pet`.

`/ezpex munitions` cherche, sur le continent du personnage et à vol d'oiseau, le marchand de son camp (ou neutre) le plus proche qui vend les munitions de son arme à distance : des flèches pour un arc ou une arbalète, des balles pour un fusil, l'un ou l'autre sans arme à feu ni arc. On peut forcer le type : `/ezpex munitions flèches` ou `/ezpex munitions balles` (`arrows`, `bullets`). Une ligne du chat donne le nom du marchand, sa zone, ses coordonnées et la distance, et le marchand devient la destination GPS, comme après un Maj-clic : tracé, flèche, puis retour aux quêtes à l'arrivée ou avec `/ezpex reprendre`. La liste des marchands (131) vient du Codex de Polestar, sans les marchands rares, ceux d'une instance ou ceux qui attendent une quête.

`/ezpex classe` fonctionne de la même façon pour le maître de la classe du personnage, de son camp, le plus proche sur son continent. Les maîtres des zones de départ n'enseignent que jusqu'au niveau 6 : au-delà, EZpex préfère un autre maître du continent. La destination porte la hauteur du maître, pour que le trajet atteigne le bon étage dans une capitale. La liste (141 maîtres, un par ville et par classe) vient de Polestar (`Core/ClassTrainers.lua`).

`/ezpex familiers` (ou `pet`) mène de la même façon au maître des familiers de son camp le plus proche, celui qui apprend de nouvelles techniques au familier du chasseur. La liste (18 maîtres, Classic et Forever) reprend celle que Questie montre aux chasseurs, avec les positions de QuestieDB.

Ces recherches ont aussi leur bouton sur la carte du monde, dans le coin en haut à gauche, sous les boutons qui s'y trouvent déjà : un clic fait la même chose que la commande. Le bouton des munitions montre une flèche ou une balle selon l'arme, et n'apparaît que pour les chasseurs, guerriers et voleurs. Celui du maître de classe porte l'icône de la classe. Les chasseurs ont un troisième bouton, dessous, pour le maître des familiers.

## API pour les autres addons

Depuis la version 0.3.1, EZpex publie une table globale en lecture seule, `EZpexAPI`, pour qu'un autre addon affiche son guidage, par exemple dans sa propre flèche. Les coordonnées et les distances sont en unités du monde (yards, comme `UnitPosition` : x vers le nord, y vers l'ouest).

```lua
if EZpexAPI and EZpexAPI.version >= 1 then
    local g = EZpexAPI.Guide()
    if g and g.aimX then
        local angle = math.atan2(g.aimY - g.headY, g.aimX - g.headX) - GetPlayerFacing()
        -- tourner la flèche de `angle`, afficher g.remaining et g.label
    end
end
```

| Champ | Contenu |
| --- | --- |
| `version` | Numéro de l'API (1) |
| `Guide()` | `nil` sans destination, sinon une nouvelle table (voir ci-dessous). Fonctionne que la flèche d'EZpex soit affichée ou non. Prévu pour être appelé jusqu'à une dizaine de fois par seconde |
| `SetArrowHost(nom)` | Un autre addon affiche la flèche : EZpex masque la sienne (le suivi et les tracés restent). `SetArrowHost(nil)` rend la main. Rien n'est mémorisé : à rappeler après chaque `/reload` |
| `GetArrowHost()` | Nom de l'addon hôte, ou `nil` |
| `colors` | Couleurs de la flèche d'EZpex : `ahead` (dans la bonne direction) et `behind` (dos au chemin), en `{r, g, b}` |

La table renvoyée par `Guide()` contient toujours `mode` (`"quest"` ou `"manual"` pour un point posé par Maj-clic), `label` (titre de l'étape), `detail` (instruction de voyage, erreur de trajet ou détail de l'étape), `nextTitle` (étape suivante), `searching` (calcul en cours), `offPath` (le joueur a quitté le chemin) et `arrived`. Tant qu'un chemin à pied existe, elle donne aussi `map`, `headX` et `headY` (position du joueur sur le chemin), `remaining` (distance à pied restante) et `aimX` et `aimY` (point visé 40 yards plus loin sur le chemin, `nil` tout au bout). En vol ou en bateau, il n'y a pas de chemin à pied : l'étape et l'instruction de voyage restent fournies, sans `aimX`. Elle donne aussi `destMap`, `destX` et `destY`, la destination finale de l'étape (objectif, PNJ ou point marqué), pour pointer droit dessus, y compris en vol ou en bateau ; `nil` si l'étape n'a pas de position.

Deux événements passent par `EventRegistry` : `EZpex.StepChanged` (arguments : titre, mode) quand la destination change, et `EZpex.Arrived` (mêmes arguments) une seule fois par étape, à l'arrivée. L'arrivée au bout d'un trajet de voyage (maître de vol, bateau) ne compte pas.

```lua
EventRegistry:RegisterCallback("EZpex.Arrived", function(_, label, mode) print("Arrivé : " .. label) end, monAddon)
```

## Assemblage et installation

Le dépôt contient le code propre à EZpex. Le terrain de navigation, la base de quêtes et le planificateur de voyages viennent de l'addon **Polestar**. L'assemblage les extrait d'une installation locale de Polestar, déjà présente dans le dossier `AddOns` du jeu.

Il faut Python 3 et Lua 5.3 ou plus récent.

```sh
# Assemble l'addon dans un dossier vide, hors du dossier AddOns
python3 spike/nav/package.py /chemin/vers/build

# Ou, si Polestar est installé ailleurs
python3 spike/nav/package.py /chemin/vers/build --addons "/chemin/vers/AddOns"
```

L'installation de Polestar doit comprendre `Polestar_Nav` (et ses deux continents), `Polestar_QuestDB`, `Polestar_Codex` (marchands de munitions), `Polestar` (maîtres de classe) et les paquets de langue `Polestar_<langue>`, comme dans le zip publié de Polestar.

Le dossier produit contient un seul addon, `EZpex`, avec le terrain des deux continents (`Nav/`) et les noms des 10 langues (`Lang/`). Copie-le dans `/Applications/World of Warcraft/_forever_/Interface/AddOns`. Il est autonome en jeu. Tout se charge à la connexion (environ 60 Mo de terrain), ce qui évite un petit gel au premier trajet calculé sur un continent.

Les anciens dossiers ne servent plus : `EZpex_Nav_EK`, `EZpex_Nav_Kalimdor` et `EZpex_Lang_<langue>` (jusqu'à la 0.3.2), `EZpex_Guides` et `EZpex_Guides_<langue>` (jusqu'à la 0.2.0). Supprime-les s'ils existent encore.

`spike/nav/merge.py <dossier AddOns>` convertit une installation à paquets séparés en un seul addon. `package.py` l'applique à la fin de l'assemblage.

Après l'ajout de nouveaux fichiers, en particulier les textures de `media/`, relance complètement le jeu : `/reload` ne charge pas les nouveaux fichiers.

## Tests

Les tests tournent hors du jeu, avec des doublures de l'API WoW. Lance-les depuis la racine du dépôt.

```sh
# Modules isolés
lua spike/nav/style_test.lua
lua spike/nav/locale_test.lua
lua spike/nav/arrow_test.lua
lua spike/nav/minimap_test.lua
lua spike/nav/client_test.lua
lua spike/nav/api_test.lua
lua spike/nav/minimap_button_test.lua
lua spike/nav/tracker_drag_test.lua
lua spike/nav/tracker_style_test.lua
lua spike/nav/trackermenu_test.lua
lua spike/nav/floor_test.lua
lua spike/nav/mapbuttons_test.lua
lua spike/nav/nameplates_test.lua

# Sur un assemblage complet, avec les vraies données
lua spike/nav/installed_test.lua /chemin/vers/build
lua spike/nav/journal_test.lua /chemin/vers/build/EZpex
lua spike/nav/test_travel.lua /chemin/vers/build/EZpex
lua spike/nav/floor_test.lua /chemin/vers/build
lua spike/nav/spawn_test.lua /chemin/vers/build

lua spike/nav/language_test.lua /chemin/vers/build

# Caractères affichables par les polices du jeu de chaque langue (sinon un carré apparaît)
lua spike/nav/glyph_test.lua /chemin/vers/build
```

## Organisation

| Fichier | Rôle |
| --- | --- |
| `spike/nav/client.lua` | Événements du jeu, préférences, plan de quêtes et trajet partagé, carte du monde |
| `spike/nav/navigation.lua` | Recherche de chemin et suivi de la progression sur le trajet |
| `spike/nav/journal.lua` | Plan de quêtes à partir du journal |
| `spike/nav/travel.lua` | Trajets entre zones : pierre de foyer, vols, bateaux |
| `spike/nav/tracker.lua` | Suivi à l'écran (liste façon Questie), fenêtre de réglages, bulle de la minicarte |
| `spike/nav/trackeroptions.lua` | Fenêtre des options du suivi |
| `spike/nav/trackermenu.lua` | Menu clic droit d'une quête et raccourcis de clic |
| `spike/nav/minimap.lua` | Tracé sur la minicarte |
| `spike/nav/mapbuttons.lua` | Boutons de la carte, circuits de récolte et filtres de ressources |
| `spike/nav/style.lua` | Les six styles de tracé et les marques de destination |
| `spike/nav/arrow.lua` | Flèche de direction et distance restante |
| `spike/nav/locale.lua` | Textes de l'interface dans les 10 langues |
| `spike/nav/locales.py` | Liste des langues assemblées et descriptions de l'addon par langue |
| `spike/nav/media_data.py` | Génère les textures TGA à l'assemblage |
| `spike/nav/package.py` | Assemble l'addon depuis Polestar |
| `spike/nav/merge.py` | Regroupe le terrain et les langues dans l'addon principal |
| `spike/nav/questie_sources.py` | Complète les mobs qui lâchent chaque objet et les noms traduits depuis QuestieDB |
| `spike/nav/questie_db.py` | Lit les données que QuestieDB range dans son fichier TOC |
| `.superpowers/brainstorm/` | Maquettes : suivi et GPS, planche des styles de tracé |

## Licences

L'addon assemblé inclut du code et des données de Polestar, sous GPL-3.0, avec leurs licences et crédits : `LICENSE` et `CREDITS.md` à la racine, `Nav/LICENSE` pour le terrain, `Lang/LICENSE-<langue>.txt` et `Lang/CREDITS-<langue>.md` pour les traductions.

La liste des maîtres des familiers (`spike/nav/services_data.py`) reprend celle de Questie et les positions de QuestieDB, tous deux sous GPL-3.0.

Polestar ne garde que les 8 mobs qui lâchent le plus souvent chaque objet, où qu'ils soient. `spike/nav/questie_sources.py` ajoute les autres depuis QuestieDB (GPL-3.0) : les mobs de sa liste, avec un taux d'au moins 5 % dans sa table Wowhead (ou sans taux connu, si l'objet a au plus 20 sources), leurs positions et les noms qui manquent dans les fichiers de langue. `package.py` l'applique à la fin de l'assemblage ; on peut aussi le lancer sur un dossier EZpex déjà assemblé : `python3 spike/nav/questie_sources.py <dossier EZpex>`. QuestieDB doit être installé dans le dossier AddOns.

Le code d'EZpex est sous licence GNU GPL-3.0 (fichier `LICENSE`). Le dépôt ne contient pas les données de Polestar : l'assemblage les extrait d'une installation locale. Version publiée : [EZpex sur CurseForge](https://www.curseforge.com/wow/addons/ezpex).
