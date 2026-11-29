# PeakIsland — Plan de travail

À lire avec `ARCHITECTURE.md` (noté « ARCHI §n ») et `CARDS.md` (catalogue des 45 cartes et contenu du monde exigé, noté « CARDS §n »). Les prompts prêts à l'emploi sont dans `AGENT_PROMPTS.md`.

## Règles d'orchestration

- **Périmètre exclusif** : chaque tâche possède une liste de fichiers ou de dossiers. Un agent ne crée et ne modifie que dans son périmètre. `project.godot`, `core/defs/`, `core/types/` et la structure de `player.tscn`, `world.tscn`, `hud.tscn` appartiennent à T0 puis à l'orchestrateur.
- **Worktrees** : les agents de code d'une même vague tournent en parallèle, chacun dans son worktree, à partir du même commit. L'orchestrateur fusionne, lance `tools\verify.ps1`, puis passe à la vague suivante.
- **Blender** : une seule instance, donc un seul agent Blender à la fois. Il n'écrit que dans `assets/models/`, `tools/blender/` et `visuals/`.
- **Porte de vague** : une vague est terminée quand toutes ses branches sont fusionnées et que `verify.ps1` sort en 0 sur la branche principale.
- **Rapports** : style caveman ultra, format fixe (fait / fichiers / preuve / risques).
- **Demandes de changement de contrat** : remontées dans « risques », appliquées par l'orchestrateur entre deux vagues (ARCHI §20).

## Vue d'ensemble

| Vague | Tâches | En parallèle | But |
|---|---|---|---|
| 0 | T0 | 1 | Socle : dépôt, projet, contrats, squelettes, outil de vérification |
| 1 | T1 à T11, T10b | 12 | Tous les systèmes de base, le contenu en données (45 cartes), les visuels provisoires |
| Porte 1 | G1 | 1 | Fusion, vérification, revue de conformité aux contrats |
| 2 | T12 à T17 | 6 | Monstres (5), récolte et commerce, villes et lieux, sauvegarde, modèles Blender (lot 1), tests de bout en bout |
| Porte 2 | G2 | 1 | Fusion, vérification, première partie jouable en solo |
| 3 | R1 à R3, T18, T19 | 5 | Revues, test à deux instances, modèles Blender (lot 2) |
| 4 | T20, T21 | 2 puis 1 | Corrections issues des revues, recette finale |

Total : **4 vagues de travail + la vague 0, 28 tâches** (T0 à T21, T10b, G1, G2, R1 à R3).

---

## Vague 0 — Socle

### T0 — Amorçage du projet et contrats
- **Objectif** : rendre tout le reste parallélisable. `git init`, `.gitignore` (`.godot/`, `*.tmp`, journaux), `project.godot` (autoloads ARCHI §4, entrées §8.1 en touches physiques, couches §11, Jolt, scène principale), **tous** les schémas de `core/defs/` et `core/types/` complets, les 7 autoloads avec leurs signatures et signaux (corps vides renvoyant une valeur neutre), les scènes squelettes avec leurs scripts vides et leurs `class_name` (`player.tscn` complet selon §8, `world.tscn` selon §15, `main.tscn`, `ui/hud/hud.tscn` qui instancie les sous-scènes vides `book_ui`, `dialogue_ui`, `trade_ui`, `quest_log`, `interact_prompt`, `toast`), les scènes vides aux chemins convenus (`npc.tscn`, `gather_node.tscn`, `craft_station.tscn`, `monster_base.tscn`, `pebble.tscn`, `boulder.tscn`, `book_visual.tscn`, `ui/hud/death_screen.tscn`, toutes les scènes de `visuals/` listées en T11), `data/world/island.tres` minimal, `ui/theme.tres`, le lanceur de tests (`tests/test_runner.tscn`, `tests/test_case.gd`, un test témoin), `tools/verify.ps1`.
- **Fichiers possédés** : tout le dépôt à cet instant.
- **Dépendances** : aucune.
- **Agent** : **Opus**, sans worktree, directement sur la branche principale — c'est la matérialisation des contrats ; une erreur ici se paie douze fois.
- **Acceptation** : `tools\verify.ps1` sort en 0 ; `git status` propre après commit ; chaque classe nommée dans ARCHI §4 à §15 existe avec la signature exacte (vérifié par un test `tests/contracts/test_contracts.gd` qui instancie chaque Resource et vérifie la présence des méthodes et signaux par `has_method` / `has_signal`).

---

## Vague 1 — Systèmes de base (12 tâches en parallèle, toutes ne dépendent que de T0)

| Id | Objectif | Fichiers possédés | Agent | Acceptation |
|---|---|---|---|---|
| **T1** | Session réseau : solo, héberger, rejoindre, quitter, `--server` ; apparition et disparition des joueurs ; `Game.spawn_entity`, `notify`, `open_trade` ; horloge jour/nuit et contexte de lieu (`time_of_day`, `is_night`, `get_context`, événements `site_entered` / `area_entered`, `last_town`) ; menu principal | `core/autoload/net.gd`, `core/autoload/game.gd`, `main.gd`, `main.tscn`, `ui/menu/**`, `tests/net/**` | **Opus** — l'autorité réseau est le point le plus fragile du socle | Test : `Net.start_solo()` → un `Player` nommé `1` sous `World/Players`, `Game.get_local_player()` non nul ; `spawn_entity` appelle `net_setup` ; `is_night()` bascule quand l'horloge avance ; `get_context` renvoie le bon site. Démarrage `--server` sans erreur dans le journal. |
| **T2** | Contrôleur 3e personne : déplacement, sprint, saut, gravité, caméra à bras ressort, blocage des entrées, `get_aim`, `teleport`, mort et réapparition au choix taverne / cimetière (ARCHI §8.2), configuration de `OwnerSync` / `ServerSync` | `systems/player/**` (sans changer l'arbre de `player.tscn`), `tests/player/**` | **Sonnet** — plan clair, motif classique | Test : simuler 2 s d'avance → déplacement ≈ 10 m (±10 %) sur sol plat ; `get_aim()` renvoie une direction normalisée ; `set_input_blocked(true)` fige le joueur ; choix `tavern` refusé sans `rest_site` ; sans choix après 15 s → cimetière de `last_town` à 50 % PV. |
| **T3** | Monde : `WorldGen`, `World`, `ChunkStreamer`, `TerrainChunk`, routes, aplanissement des sites, chargement des sites, dispersion des décors, `AreaTag`, `site_at` / `area_at`, `get_respawn_position`, soleil et lumière suivant `Game.time_of_day()` | `systems/world/**`, `data/world/**`, `tests/world/**` | **Sonnet** — spécification précise en ARCHI §15 ; relu en porte G1 | Tests : `height_at` déterministe (deux instances, mêmes valeurs) ; terrain plat (écart < 0,2 m) dans le rayon d'un site ; déplacer le point d'intérêt de 300 m charge et libère les bons chunks ; noms `Chunk_<cx>_<cz>` ; distances entre villes entre 570 et 630 m ; `area_at` trouve une zone d'essai ; `get_respawn_position` fonctionne site non chargé. |
| **T4** | `Db` : chargement, index, `validate()` (doublons, références mortes entre cartes, recettes, quêtes, PNJ, dialogues, monstres, règles `stack_max`, **carte sans aucune source** ou sans aucun usage, numéros de page uniques et contigus depuis 0, carte numérotée à durée interdite) ; `numbered_cards()` | `core/autoload/db.gd`, `tests/db/**` (avec ses propres données d'essai dans `tests/db/fixtures/`) | **Sonnet** — mécanique bien bornée | Tests : charge les données d'essai ; un doublon d'id et une référence morte sont signalés par `validate()` ; id inconnu → `null` + erreur journalisée. |
| **T5** | Livre, équipement, effets de cartes : toute la logique serveur de ARCHI §9 et §10, les 6 effets de §5.1, les trois modes (consommable empilable, durée, définitive), `use_conditions`, la cible dans `card_used`, la synchronisation vers le propriétaire, l'expiration, les recharges | `systems/book/book.gd`, `systems/equipment/**`, `systems/cards/**`, `tests/book/**` | **Opus** — règles métier centrales du jeu | Tests (cartes d'essai construites en code) : ajout et empilement, livre plein, usage refusé livre fermé (`&"closed"`), pages numérotées (ARCHI §9.3) : premier exemplaire rangé en page même emplacements libres pleins, doublon en emplacement libre, consommation des doublons d'abord, remontée automatique d'un doublon, progression qui recule quand la page se vide, `book_completed` émis une seule fois ; `request_discard` ; consommable empilé : un usage retire un exemplaire, la pile disparaît à zéro ; carte définitive jamais consommée ; usage refusé si `use_conditions` fausse (`&"conditions"`, rien de consommé) ; carte expirée retirée, bascule d'équipement et remplacement dans un même emplacement, déséquipement quand la carte quitte le livre, événements `card_obtained` / `card_used` émis. |
| **T6** | Combat : `Health` (règles de dégâts), `Hurtbox`, `DamageInfo`, `Projectile` (caillou), `FallingHazard` (rocher, délai 0,5 s), `MeleeAttack` | `systems/combat/**`, `tests/combat/**` | **Sonnet** — algorithme entièrement spécifié en ARCHI §11 | Tests : règle cyclope (0 dégât sur le corps, mort immédiate sur zone `eye` avec tag `projectile`, 0 sur l'œil en mêlée) ; un projectile lancé vers une `Hurtbox` la touche et fixe `zone` ; le rocher ne bouge pas avant 0,5 s puis tombe et blesse ; la statistique `armor` réduit les dégâts reçus par un joueur. |
| **T7** | Moteur de quêtes + conditions et actions concrètes : écoute du bus, fusion du contexte (nuit, site, zone) dans le payload, filtres, `ContextCondition`, quêtes cachées, répétables, récompenses, synchronisation du journal visible | `core/autoload/quests.gd`, `systems/quests/**`, `core/defs/conditions/**`, `core/defs/actions/**` (corps seulement, schémas inchangés), `tests/quests/**` | **Opus** — cœur des quêtes invisibles, règles subtiles | Tests : quête cachée répétable (3 événements `gathered` → 3 récompenses) ; filtre sur valeur et sur tableau ; filtre sur le contexte (`night`, `area`) ; quête visible à 5 objectifs → `done` et récompense unique ; une quête cachée n'apparaît jamais dans `get_local_log()`. |
| **T8** | Interaction, `WorldState`, PNJ, dialogues (logique + interface) : détection de cible, touche E, validation serveur, registre et état répliqué, scène PNJ, interface de dialogue, invite « E — … » | `systems/interaction/**`, `systems/npc/**`, `core/autoload/world_state.gd`, `ui/dialogue/**`, `ui/hud/interact_prompt.*`, `tests/interaction/**` | **Sonnet** — contrats détaillés en ARCHI §12 et §13 | Tests : un `Interactable` hors de portée est refusé par le serveur ; à portée, `interact_server` est appelé une fois ; `set_state` émet `state_changed` ; un choix de dialogue dont la condition échoue n'exécute pas ses actions. |
| **T9** | Interface et visuel du livre, HUD : livre qui se matérialise et lévite, bandeau de cartes, sélection, compteurs, barre de vie, messages, journal de quêtes, grille des pages numérotées et compteur « x / N », écran de victoire (livre complet), écran de mort (choix taverne / cimetière, compte à rebours), indicateur jour/nuit | `ui/book/**`, `ui/hud/**` (sauf `interact_prompt.*`), `ui/quest_log/**` (dont `ui/hud/death_screen.*`), `systems/book/book_visual.*`, `ui/theme.tres` | **Opus** — conception d'expérience et d'interface | Démarrage headless sans erreur ; test : `Book.open_changed(true)` rend `BookVisual` visible, `false` le masque ; `Book.changed` reconstruit le bandeau avec le bon nombre de cartes. Capture d'écran jointe au rapport si un affichage est disponible. |
| **T10** | Contenu v1, partie mécanique : les **45 cartes**, toutes les recettes (artisanat, fusions masquées, achats, ventes) et les 5 définitions de monstres, transcrites de CARDS §2 à §5 | `data/cards/**`, `data/recipes/**`, `data/monsters/**`, `tests/content/cards/**` | **Sonnet** — transcription d'un catalogue entièrement spécifié | Tests : 45 cartes dont 20 numérotées (pages 0 à 19 de CARDS §2.7, uniques et contiguës) et 25 libres (`number = -1`), chaque `.tres` se charge avec un `id` égal au nom de fichier ; les 7 emplacements d'équipement sont couverts ; les 3 modes sont représentés ; chaque carte a une source en données ou figure dans la liste des sources tenues par T10b et T14 (quêtes, PNJ, récolte) ; aucune référence morte ; aucun cycle dans le graphe des recettes. |
| **T10b** | Contenu v1, partie narrative : les 14 PNJ (6 rôles), leurs dialogues (indices, repos payant, magasins, remises d'objets), les 14 quêtes (9 cachées, 5 de PNJ) de CARDS §3.4 et §5.2 | `data/npcs/**`, `data/dialogues/**`, `data/quests/**`, `tests/content/story/**` | **Opus** — écriture et règles métier (indices, enchaînement des quêtes) | Tests : chaque `.tres` se charge ; les 6 rôles sont présents ; chaque quête de CARDS §3.4 existe avec le bon événement, les bons filtres et la bonne récompense ; chaque `next` de dialogue pointe sur un nœud existant ; chaque tavernier propose le repos payant ; les identifiants de cartes cités figurent dans la liste de CARDS §2. |
| **T11** | Visuels provisoires en primitives : une scène lisible et distincte par élément (silhouette, couleur) | `visuals/**` | **Sonnet** — exécution d'une liste claire | Chaque scène de la liste se charge, a une racine `Node3D`, une origine au sol et une boîte englobante dans les dimensions prévues (test dans `tests/visuals/**`, aussi possédé). |

**Contenu v1 (T10 et T10b)** : la source de vérité est `docs/CARDS.md`. T10 et T10b n'inventent pas de contenu ; s'ils relèvent une incohérence du catalogue, ils la signalent dans « risques ». Les identifiants (`card_id`, `npc_id`, `kind`, `station`, `area_id`, `monster_id`) sont ceux de CARDS, à la lettre : c'est ce qui permet à T10, T10b, T12, T13 et T14 de travailler en parallèle.

**Visuels (T11)** : `characters/player`, `characters/npc_tavernkeeper`, `npc_villager`, `npc_adventurer`, `npc_smuggler`, `npc_cook`, `npc_vendor` ; `monsters/tree_monster`, `monsters/cyclops` (avec repère `zone_eye`), `monsters/wolf`, `monsters/stone_golem`, `monsters/wisp` ; `items/book`, `items/pebble`, `items/boulder`, `items/net`, `items/axe`, `items/fishing_rod`, `items/scythe`, `items/pickaxe`, `items/sword`, `items/torch` ; `props/tree`, `props/old_oak`, `props/rock`, `props/wheat`, `props/tall_grass`, `props/pebble_pile`, `props/iron_vein`, `props/moon_mushroom`, `props/fishing_spot`, `props/baker_bench`, `props/kitchen`, `props/forge`, `props/stonecutter_bench`, `props/fusion_altar`, `props/market_stall`, `props/grave`, `props/signpost`, `props/camp_tent` ; `buildings/house`, `buildings/tavern`, `buildings/hotel`, `buildings/bakery`, `buildings/smithy`, `buildings/dock`.

### G1 — Porte de la vague 1
- **Objectif** : fusionner les 11 branches, lancer `verify.ps1`, brancher ce qui doit l'être (cartes de départ données à la connexion, HUD relié au joueur local), puis revue de conformité : chaque système respecte-t-il les signatures de `ARCHITECTURE.md` ? Les demandes de changement de contrat sont tranchées ici.
- **Fichiers** : tout (orchestrateur) ; revue en lecture seule.
- **Agent** : orchestrateur (**Opus**) pour la fusion ; un agent **Opus** de revue en lecture seule — décision d'architecture.
- **Acceptation** : `verify.ps1` en 0 sur la branche principale ; en solo, le joueur apparaît sur le terrain, ouvre le livre, lance un caillou ; liste des écarts de contrat vide ou corrigée ; `Db.validate()` renvoie une liste vide sur le contenu réel.

---

## Vague 2 — Contenu jouable (6 tâches en parallèle)

| Id | Objectif | Fichiers possédés | Dépend de | Agent | Acceptation |
|---|---|---|---|---|---|
| **T12** | Monstres : base, IA serveur, spawner (dont `only_night` : apparition la nuit, disparition à l'aube), butin conditionnel, scènes des 5 monstres de CARDS §5.3 (`monstre_arbre`, `cyclope` avec zone `eye`, `loup`, `golem_de_pierre`, `feu_follet`) | `systems/monsters/**`, `tests/monsters/**` | T1, T5, T6, T10 | **Sonnet** — plan clair sur des contrats stables | Tests : cyclope insensible à tout sauf projectile dans l'œil → `oeil_de_cyclope` ; monstre-arbre tué à la hache → `rondelle_monstre_arbre`, tué autrement → rien ; golem achevé à la pioche → `coeur_de_golem`, autrement non ; feu follet insensible sauf au filet → `feu_follet` ; spawner `only_night` : rien le jour, apparition la nuit, disparition à l'aube ; butin en Jenny ; `monster_killed` émis ; réapparition après `respawn_s`. |
| **T13** | Récolte, artisanat, fusion et commerce : `GatherNode` (outil requis, conditions, durée, réapparition via `WorldState`), `CraftStation`, `Crafter`, interface commune artisanat / fusion / achat / vente, recettes masquées | `systems/gathering/**`, `systems/crafting/**`, `ui/trade/**`, `tests/crafting/**`, `tests/gathering/**` | T5, T7, T8, T10, T10b | **Sonnet** — logique simple, bien spécifiée | Tests : récolter du blé émet `gathered` et donne `ble` (par la quête cachée) ; nœud épuisé puis de retour ; pêche refusée sans canne équipée ; champignon lunaire refusé de jour, accepté de nuit ; farine fabriquée seulement avec `ble` + carte à tag `grinder`, la meule n'est pas consommée ; recette masquée absente de la liste tant qu'il manque une entrée ; fusion de l'amulette refusée de jour ; achat retire les Jenny, vente en donne ; livre plein → rien n'est retiré. |
| **T14** | Villes et lieux de CARDS §5.1 : 3 villes distinctes (chacune avec taverne **et cimetière**), 2 camps, bois central, cercle de pierres (autel), Vieux Chêne, carrière, antre du cyclope, planque, lac ; placement des 14 PNJ, stations, points de récolte (CARDS §5.4), spawners (CARDS §5.3), `AreaTag` ; sites, routes, décalages de réapparition dans `island.tres` | `world/sites/**`, `data/world/**` (repris de T3), `tests/sites/**` | T3, T8, T10, T10b, T11 | **Opus** — conception de niveau et lisibilité des lieux | Chaque scène de site se charge ; tests de traçabilité : **chaque** `npc_id`, `station`, `kind`, `monster_id` et `area_id` de CARDS §5 est posé au moins une fois, et rien de posé n'est inconnu de `Db` ; chaque ville est `is_town` avec taverne, cimetière (spawner de feux follets `only_night`) et décalages de réapparition posés sur le sol ; aucun PNJ sous le terrain ; aucun nom de nœud en double. |
| **T15** | Sauvegarde : monde et joueurs, écriture atomique, versions, reprise à la connexion, fichiers corrompus | `core/autoload/save.gd`, `systems/save/**`, `tests/save/**` | T1, T5, T7, T8 | **Sonnet** — sérialisation sur des `to_dict` existants | Tests : aller-retour complet (livre, équipement, quêtes, position, pages numérotées et `completed`, `rest_site`, `last_town`, état du monde, heure du jour) identique ; id de carte inconnu écarté avec avertissement ; fichier corrompu renommé `.broken` et joueur neuf. |
| **T16** | Modèles Blender, lot 1 (décors, bâtiments, objets) puis remplacement dans `visuals/` | `assets/models/props/**`, `assets/models/buildings/**`, `assets/models/items/**`, `tools/blender/**`, `visuals/props/**`, `visuals/buildings/**`, `visuals/items/**` | T11 | **Sonnet** avec les outils Blender — exécution d'une liste selon ARCHI §17 ; seul agent Blender de la vague | Chaque `.glb` s'importe sans erreur ; budgets de triangles respectés (mesurés dans Blender et rapportés) ; les tests de `tests/visuals/` passent toujours ; rendu de contrôle joint par modèle. |
| **T17** | Tests de bout en bout en solo headless : scénarios complets enchaînant les systèmes réels et le contenu réel | `tests/e2e/**` | G1 | **Sonnet** — écriture de scénarios sur des contrats connus | Scénarios verts : (a) nouveau joueur → possède `caillou` et `rocher` ; (b) caillou dans l'œil d'un cyclope → mort ; (c) blé → farine → pain ; (d) quête des 5 goujons → `canne_a_peche_v2` ; (e) hache équipée, livre fermé, monstre-arbre tué → rondelles ; (g) filet sur feu follet de nuit → `feu_follet` ; (h) fusion des trois trophées à l'autel, de nuit → `amulette_du_cyclope` ; (i) carte au trésor refusée ailleurs qu'au Vieux Chêne, puis ceinture obtenue ; (j) mort → choix taverne / cimetière ; (m) **livre complet : les 20 cartes numérotées détenues ensemble → progression 20 / 20 et `book_completed`** ; (k) **traçabilité : chacune des 45 cartes est obtenue au moins une fois par sa voie prévue**. Les scénarios dépendant de T12/T13 sont marqués en attente jusqu'à G2 puis activés. |

### G2 — Porte de la vague 2
- **Objectif** : fusion, `verify.ps1`, activation des scénarios de bout en bout, première partie jouable en solo de bout en bout.
- **Agent** : orchestrateur (**Opus**).
- **Acceptation** : `verify.ps1` en 0 avec tous les scénarios T17 actifs ; parcours manuel : apparition à Blémont, marche jusqu'à Port-Goujon en environ 2 minutes, dialogue avec chaque rôle de PNJ, une carte obtenue par chacune des voies (quête cachée, recette, fusion, butin conditionnel, déclencheur contextuel, quête PNJ, achat) ; le scénario de traçabilité des 45 cartes et le scénario « livre complet » sont verts ; le compteur de pages s'affiche.

---

## Vague 3 — Revues et multijoueur réel (5 tâches en parallèle)

| Id | Objectif | Fichiers possédés | Agent | Acceptation |
|---|---|---|---|---|
| **R1** | Revue d'architecture : respect des principes (aucun identifiant de contenu dans le code, RPC conformes à ARCHI §7.2, validation serveur de chaque demande, aucune dépendance croisée interdite), extensibilité vérifiée en ajoutant sur papier une carte, un monstre et un biome | lecture seule | **Opus** — revue d'architecture | Rapport classé par gravité, chaque point avec fichier et ligne ; liste « ajouts qui exigeraient du code » (doit être vide ou justifiée). |
| **R2** | Chasse aux échecs silencieux : erreurs avalées, valeurs de repli muettes, RPC sans validation, chargements non vérifiés | lecture seule | **silent-failure-hunter** — spécialisé | Rapport avec fichier, ligne et correction proposée. |
| **R3** | Analyse de la couverture de tests : comportements non couverts, tests qui ne prouvent rien | lecture seule | **pr-test-analyzer** — spécialisé | Liste priorisée des tests manquants. |
| **T18** | Test à deux instances : un serveur headless et un client headless piloté par script (`--autotest`) sur la machine locale ; vérifie connexion, apparition croisée, usage de carte validé par le serveur, refus d'une demande falsifiée, état du monde partagé | `tests/mp/**`, `tools/mp_test.ps1` | **Opus** — le multijoueur réel révèle les erreurs d'autorité | `tools\mp_test.ps1` sort en 0 ; journaux serveur et client sans erreur ; une demande d'usage de carte non possédée est refusée et journalisée. |
| **T19** | Modèles Blender, lot 2 (personnages, PNJ par rôle, monstres avec repère `zone_eye`) et remplacement dans `visuals/` | `assets/models/characters/**`, `assets/models/monsters/**`, `tools/blender/**`, `visuals/characters/**`, `visuals/monsters/**` | **Sonnet** avec Blender — seul agent Blender de la vague | Même critère que T16 ; l'œil du cyclope reste touchable (scénario (b) toujours vert). |

## Vague 4 — Corrections et recette

| Id | Objectif | Fichiers possédés | Agent | Acceptation |
|---|---|---|---|---|
| **T20** | Corrections issues de R1, R2, R3 et T18, regroupées par système pour rester parallélisables (un agent par système touché) | selon le système corrigé | **Sonnet** pour les corrections locales, **Opus** si un contrat change | Chaque point de gravité haute est corrigé ou explicitement reporté ; `verify.ps1` et `mp_test.ps1` en 0. |
| **T21** | Recette finale et mode d'emploi : liste de contrôle jouée à deux joueurs, guide « ajouter une carte / un PNJ / une quête / un monstre / un biome » validé en ajoutant réellement un exemple de chaque sans écrire de code | `docs/GUIDE_CONTENU.md`, données d'exemple | **Opus** — vérifie la promesse centrale du squelette | Les cinq ajouts fonctionnent en ne touchant que `data/`, `world/sites/`, `visuals/` (et une scène héritée pour le monstre) ; `verify.ps1` en 0. |

---

## Graphe de dépendances (résumé)

```
T0 ─┬─ T1 ─┐
    ├─ T2  │
    ├─ T3 ─┼──────────── T14 ─┐
    ├─ T4  │                  │
    ├─ T5 ─┼─ T12 ─┐          │
    ├─ T6 ─┘       │          │
    ├─ T7 ──── T13 ┼─ G2 ─┬─ R1, R2, R3 ─┐
    ├─ T8 ──── T15 ┤      ├─ T18 ────────┼─ T20 ─ T21
    ├─ T9          │      └─ T19 ────────┘
    ├─ T10, T10b ─ T17 ┤
    └─ T11 ── T16 ─┘
        (G1 entre la vague 1 et la vague 2)
```

## Risques principaux et parades

| Risque | Parade |
|---|---|
| T0 incomplet → conflits en vague 1 | Test de contrats dans T0 ; l'orchestrateur relit T0 avant de lancer la vague 1. |
| Catalogue et données divergents | `CARDS.md` est la seule source ; identifiants repris à la lettre ; test de traçabilité des 45 cartes (T17) et `Db.validate()` (carte sans source). |
| `.tres` écrits à la main invalides | Chargement réel obligatoire dans l'acceptation ; repli : génération par script. |
| Autorité réseau mal réglée, invisible en solo | T18 (deux instances) ; règle des deux formes de RPC ; revue R1. |
| Chemins de nœuds différents entre pairs → interactions refusées | Noms déterministes imposés (ARCHI §15), vérifiés par T3 et T18. |
| Agents Blender concurrents | Un seul agent Blender par vague (T16, puis T19). |
| Dérive des scènes partagées (`player.tscn`, `hud.tscn`) | Structure figée par T0 ; seul l'orchestrateur la modifie, en porte de vague. |
