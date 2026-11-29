# PeakIsland — Prompts d'agents

Mode d'emploi pour l'orchestrateur : chaque prompt de tâche = **gabarit commun** (ci-dessous, à coller tel quel) + **bloc de tâche**. Lancer toutes les tâches d'une vague dans un seul message, avec `isolation: "worktree"` pour les agents de code. Les renvois « ARCHI §n » désignent `docs/ARCHITECTURE.md`, « CARDS §n » désignent `docs/CARDS.md` (catalogue des 45 cartes et contenu du monde).

---

## Gabarit commun (à placer en tête de chaque prompt)

```
Tu travailles sur PeakIsland, un jeu 3D multijoueur Godot 4.7.2 en GDScript typé : une île, des villes, des PNJ, et un
livre de cartes qui est le seul inventaire du joueur (façon Greed Island). Le serveur décide de tout ; le contenu est
décrit par des fichiers de données (.tres), pas par du code. But du jeu : remplir les pages numérotées du livre. Le catalogue du contenu (46 cartes, PNJ, monstres,
lieux) est docs/CARDS.md : ses identifiants se reprennent à la lettre.

Dépôt : C:\Users\const\Documents\PeakIsland (tu es dans un worktree git de ce dépôt).
Godot : C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe (hors PATH ; le premier
« .exe » est un dossier). Windows 11, PowerShell.

AVANT DE CODER
1. Lis docs/ARCHITECTURE.md : les sections 1, 7, 18, 19, 20 en entier, plus celles indiquées dans ta tâche.
   Les signatures, signaux, noms de classes et chemins qui y figurent sont des contrats.
2. Lance une fois : & "C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --headless --path . --import
   (le dossier .godot/ n'existe pas dans un worktree neuf).
3. Lis les fichiers squelettes de ton périmètre : ils existent déjà, avec les bonnes signatures et des corps vides
   (T0, puis T0b qui a appliqué le delta d'ARCHI §22).

RÈGLES
- Périmètre : tu ne crées et ne modifies que les fichiers listés dans « Fichiers possédés ». Tout le reste est en
  lecture seule, y compris project.godot, core/defs/, core/types/ et l'arbre de nœuds de player.tscn, world.tscn, hud.tscn.
- Contrats : tu les respectes à la lettre. Tu peux ajouter des méthodes privées (préfixe _) et des fichiers internes
  dans ton périmètre. S'il te manque un champ, un signal ou une méthode publique : ne modifie pas le contrat,
  contourne si possible, et décris la demande (signature proposée, raison) dans la rubrique « risques » du rapport.
- Les autres systèmes sont peut-être encore vides (corps squelettes). Code contre leurs contrats, et dans tes tests
  utilise des doublures ou des données construites en code, pas le contenu réel de data/.
- Aucun identifiant de contenu (nom de carte, de PNJ…) dans le code hors tests. Aucune valeur de gameplay en dur :
  elle va dans la Resource.
- Réseau : seulement les deux formes de RPC d'ARCHI §7.2 (_req_ validée par le serveur, _cl_ émise par le serveur).
  Toute fonction serveur commence par vérifier Net.is_server().
- Aucune erreur avalée : push_error ou push_warning avec le contexte, et un retour explicite.
- GDScript entièrement typé. En-tête de fichier : rôle + côté d'exécution (serveur, client, les deux).
- Versionne les fichiers .uid que Godot crée à côté des scripts.
- Ne fais pas plus que la tâche : pas d'abstraction « au cas où », pas de refactor hors périmètre.

VÉRIFICATION (obligatoire avant le rapport)
- Écris tes tests dans le dossier tests/ de ton périmètre : classe « extends TestCase », méthodes test_*.
- Lance : powershell -File tools\verify.ps1   → le code de sortie doit être 0.
- Lis les journaux produits : aucune ligne SCRIPT ERROR, Parse Error ou ERROR:.
- Fais un commit unique sur ta branche, message « <id tâche> : <résumé> ».

RAPPORT FINAL — style caveman ultra : réponse d'abord, zéro remplissage, tous les faits techniques gardés.
Format fixe, rien d'autre :
FAIT : <ce qui marche, 1 à 5 lignes>
FICHIERS : <chemins créés ou modifiés>
PREUVE : <commande lancée, code de sortie, nombre de tests passés, extrait de journal utile>
RISQUES : <limites connues, hypothèses, demandes de changement de contrat avec signature proposée ; « aucun » sinon>
```

---

## Vague 0

### T0 — Amorçage du projet et contrats (Opus, sans worktree)

```
Tu amorces PeakIsland, un jeu 3D multijoueur Godot 4.7.2 en GDScript typé. Le dossier
C:\Users\const\Documents\PeakIsland ne contient que docs/. Onze agents coderont ensuite en parallèle, chacun dans son
dossier : ton travail est de matérialiser tous les contrats pour qu'ils ne se gênent jamais. Tu ne codes aucune
logique de jeu.

Lis docs/ARCHITECTURE.md en entier et docs/PLAN.md (section T0 et tableaux des vagues 1 et 2, pour connaître les
chemins attendus par chaque tâche).

À produire :
1. git init, .gitignore (.godot/, *.tmp, journaux de vérification), premier commit à la fin.
2. project.godot : nom du projet, scène principale main.tscn, les 7 autoloads dans l'ordre d'ARCHI §4, Jolt, les
   actions d'entrée d'ARCHI §8.1 en touches PHYSIQUES (physical_keycode), les 7 couches physiques nommées d'ARCHI §11.
3. core/types/ et core/defs/ : toutes les classes d'ARCHI §5 et §11 avec leurs champs @export exacts ; les sous-classes
   d'effets (systems/cards/effects/), de conditions et d'actions avec leurs champs, corps vides.
4. Les 7 autoloads : signaux et signatures exacts d'ARCHI §4, corps renvoyant une valeur neutre (null, false, tableau
   vide). Seul Events est complet (emit_game émet le signal).
5. Tous les scripts de composants avec class_name, signaux et signatures exacts (Player, Book, BookVisual, Equipment,
   Health, Hurtbox, Projectile, MeleeAttack, Interactable, Interactor, NPC, GatherNode, CraftStation, Crafter, Monster,
   MonsterSpawner, World, WorldGen, AreaTag), corps vides.
6. Scènes squelettes : systems/player/player.tscn avec l'arbre complet d'ARCHI §8 ; systems/world/world.tscn selon
   §15 ; main.tscn ; ui/hud/hud.tscn instanciant les sous-scènes vides ui/book/book_ui.tscn, ui/dialogue/dialogue_ui.tscn,
   ui/trade/trade_ui.tscn, ui/quest_log/quest_log.tscn, ui/hud/interact_prompt.tscn, ui/hud/toast.tscn ; les scènes
   vides ui/hud/death_screen.tscn, systems/npc/npc.tscn, systems/gathering/gather_node.tscn, systems/crafting/craft_station.tscn,
   systems/monsters/monster_base.tscn, systems/combat/projectiles/pebble.tscn et boulder.tscn,
   systems/book/book_visual.tscn ; une scène Node3D vide pour chaque visuel listé en PLAN T11 ; ui/theme.tres ;
   data/world/island.tres minimal (un biome, pas de site).
7. Tests : tests/test_case.gd (assert_true, assert_eq, assert_null, assert_not_null, prise en charge de await),
   tests/test_runner.tscn + .gd (trouve tests/**/test_*.gd, démarre en solo, exécute, quitte avec un code ≠ 0 en cas
   d'échec), tests/contracts/test_contracts.gd (instancie chaque Resource, vérifie par has_method et has_signal chaque
   méthode et signal publics d'ARCHI §4 à §15).
8. tools/verify.ps1 selon ARCHI §18 (import, tests, démarrage ; journaux via --log-file ; échec si un journal contient
   SCRIPT ERROR, Parse Error ou ERROR: ; code de sortie fiable).

Points d'attention : vérifie réellement que la sortie et le code de retour de Godot sont exploitables depuis
PowerShell (sinon passe par --log-file et Start-Process -Wait -PassThru). Vérifie que le mode solo (pair hors-ligne)
donne bien multiplayer.is_server() vrai et l'identifiant 1 ; si ce n'est pas le cas, note-le pour T1.
Si un contrat d'ARCHITECTURE.md se révèle impossible ou incohérent en l'écrivant, corrige ARCHITECTURE.md et
signale-le : après toi, les contrats sont gelés.

Acceptation : powershell -File tools\verify.ps1 sort en 0 ; git status propre après commit.

Rapport final, style caveman ultra, format fixe :
FAIT / FICHIERS (résumé par dossier) / PREUVE (commande, code de sortie, nombre de tests) / RISQUES (écarts ou
corrections apportés à ARCHITECTURE.md, pièges rencontrés avec Godot en headless).
```

---

### T0b — Delta contrats post-T0 (Sonnet, sans worktree)

```
Tu mets à niveau les contrats de PeakIsland (jeu 3D multijoueur Godot 4.7.2, GDScript typé). T0 a matérialisé les
contrats dans le code (commit 50e4218, 39 tests verts). Un lot de décisions a été validé depuis : docs/ARCHITECTURE.md
est à jour, et sa section 22 « Delta contrats post-T0 » est ton bon de commande. Tu n'écris aucune logique de jeu.

Dépôt : C:\Users\const\Documents\PeakIsland, branche principale, pas de worktree.
Godot : voir ARCHI §18 (le binaire est dans un dossier du même nom).

À faire :
1. Lis ARCHI §22 en entier, puis les sections qu'elle cite (§4.1, §4.4, §4.8, §5.1, §5.6, §8, §8.1, §9, §9.2, §9.4, §11,
   §11.1, §14) pour les signatures exactes.
2. Applique chaque ligne de §22.1 à §22.6, dans l'ordre. Signatures exactes, corps vides renvoyant une valeur neutre,
   en-tête de fichier (rôle, côté d'exécution), GDScript entièrement typé (une déclaration non typée est une erreur).
3. Mets à jour les tests de contrats selon §22.7.
4. Ne touche à aucun fichier que §22 ne cite pas. Si une ligne de §22 est impossible ou incohérente avec le code de
   T0, corrige ARCHITECTURE.md au plus près et signale-le.

Acceptation : powershell -File tools\verify.ps1 sort en 0 ; journaux sans SCRIPT ERROR ; un commit « T0b : delta
contrats post-T0 » ; git status propre.

Rapport final, style caveman ultra, format fixe :
FAIT / FICHIERS / PREUVE (commande, code de sortie, nombre de tests) / RISQUES (lignes de §22 adaptées ou
impossibles, corrections apportées à ARCHITECTURE.md).
```

---

## Vague 1 (13 prompts — chacun précédé du gabarit commun)

### T1 — Session réseau et apparition (Opus)
```
TÂCHE T1 — Session réseau, registre des joueurs, apparition d'entités, horloge et contexte, menu principal.
Lire en plus : ARCHI §4.3, §4.4, §6.1, §7 (en entier), §8.
Fichiers possédés : core/autoload/net.gd, core/autoload/game.gd, main.gd, main.tscn, ui/menu/**, tests/net/**.

À faire :
- Net : start_solo (pair hors-ligne, id 1, is_server vrai), host, join, leave, --server en ligne de commande
  (serveur dédié sans joueur local), échange {name, token} à la connexion (token créé une fois dans
  user://profile.cfg), signaux d'ARCHI §4.3, sender_id().
- Game : chargement de la scène World au début de session, apparition des joueurs par MultiplayerSpawner sous
  World/Players (nœud nommé str(peer_id)) à la position du site WorldDef.spawn_site (via World.snap_to_ground),
  disparition à la déconnexion, registre get_player / get_players / get_local_player, signaux, server_time,
  spawn_entity / despawn_entity (MultiplayerSpawner à fonction personnalisée sous World/Entities, appel de
  net_setup(params) avant _ready), notify et open_trade (RPC vers un client → Events.toast / trade_open_requested).
- Horloge jour/nuit : time_of_day et is_night à partir de WorldDef.day_length_s et night_fraction ; horloge tenue
  par le serveur, envoyée aux clients à la connexion (ils la font ensuite avancer seuls) ; une méthode interne
  permet aux tests de régler l'heure.
- Contexte : get_context(peer_id) = {night, site, area} via World.site_at et World.area_at ; une fois par seconde
  le serveur recalcule le contexte de chaque joueur, émet site_entered / area_entered au changement et met à jour
  Player.last_town quand le site est une ville (SiteDef.is_town).
- À l'arrivée d'un joueur, le serveur appelle Save.load_player(peer_id) ; s'il renvoie faux, il donne les cartes
  WorldDef.starting_cards via player.book.add_card. (Save et Book sont peut-être encore vides : appelle les contrats.)
- Menu principal minimal : Solo, Héberger, Rejoindre (adresse, port), nom du joueur, Quitter. Messages d'erreur clairs.

Si le pair hors-ligne ne permet pas le spawner ou les RPC call_local, replie-toi sur un hôte ENet local refusant les
connexions, et dis-le dans RISQUES.

Complément (lot post-T0) :
- spawn_entity attribue à chaque entité un identifiant réseau entier unique, jamais 0, transmis dans
  params["net_id"] et identique sur tous les pairs ; Game.get_entity(net_id) le retrouve partout (null si absente).
- Menu principal : bouton Options qui affiche une instance de ui/options/options_menu.tscn (scène de T9b).
Tests en plus : deux entités → net_id distincts et non nuls ; get_entity les retrouve ; null après despawn_entity.

Acceptation : tests — start_solo crée un Player nommé « 1 » sous World/Players, get_local_player non nul,
session_started émis ; spawn_entity d'une scène d'essai appelle net_setup avec les paramètres ; leave nettoie tout ;
is_night bascule quand on règle l'heure ; un changement de site émet site_entered une seule fois.
Démarrage avec --server sans erreur dans le journal. verify.ps1 en 0.
```

### T2 — Contrôleur du joueur et caméra (Sonnet)
```
TÂCHE T2 — Contrôleur 3e personne.
Lire en plus : ARCHI §4.1 (death_screen_requested), §7.1, §7.3, §8 (en entier, dont §8.2).
Fichiers possédés : systems/player/** (ne change pas l'arbre de nœuds de player.tscn ; tu peux régler les propriétés
des nœuds existants), tests/player/**.

À faire :
- player.gd selon le contrat d'ARCHI §8 : peer_id tiré du nom du nœud dans _enter_tree, autorité de OwnerSync donnée
  au propriétaire, configuration par code de OwnerSync (position, rotation, état d'animation, direction de visée) et
  de ServerSync (Health:hp, Book:is_open, Equipment:weapon_card_id).
- Déplacement du joueur local seulement : marche 5 m/s, sprint 8 m/s, saut, gravité, rotation du corps vers la
  direction de déplacement, relatif à la caméra. Vitesse lue via get_stat(&"move_speed", WALK_SPEED).
- CameraRig : bras ressort, souris capturée, actif pour le joueur local seulement, libère la souris quand
  Events.ui_blocking_changed(true). get_aim() renvoie le rayon caméra (origine, direction normalisée).
- set_input_blocked, teleport (serveur → RPC _cl_ vers le propriétaire).
- Mort et réapparition selon ARCHI §8.2 : à Health.died, entrées coupées, le serveur envoie au propriétaire les
  options (Events.death_screen_requested) ; request_respawn(choice) est validé par le serveur (taverne refusée sans
  rest_site) ; sans réponse après 15 s → cimetière ; position par World.get_respawn_position ; PV 100 % (taverne)
  ou 50 % (cimetière) ; aucune carte perdue. L'écran lui-même n'est pas à toi (T9).
- to_dict / from_dict (position, hp, rest_site, last_town, book et equipment en déléguant).
- Laisse un point d'extension vide _server_validate_motion() documenté.
- Les joueurs distants sont simplement interpolés vers la position reçue.

Acceptation : tests — sur un sol plat d'essai, 2 s d'avance simulée ≈ 10 m (±10 %) ; sprint ≈ 16 m ; get_aim renvoie
une direction de longueur 1 ; set_input_blocked(true) immobilise ; teleport déplace ; mort puis choix cemetery →
joueur au cimetière de last_town à 50 % PV ; choix tavern sans rest_site refusé ; délai dépassé → cimetière.
verify.ps1 en 0.
```

### T3 — Monde, terrain et streaming (Sonnet)
```
TÂCHE T3 — Génération du terrain, chunks, streaming, routes, chargement des sites.
Lire en plus : ARCHI §5.7, §15 (en entier), §11 (couches).
Fichiers possédés : systems/world/**, data/world/**, tests/world/**.

À faire :
- WorldGen (pur, déterministe, sans nœud) : height_at = bruit du biome (FastNoiseLite, graine de WorldDef) fondu vers
  la hauteur du centre dans flatten_radius de chaque site, adouci le long des routes, fondu aux frontières de biome,
  sous le niveau de la mer hors de tout biome. biome_at, road_distance, build_chunk_heights.
- TerrainChunk : maillage 33 × 33 sommets avec couleur par sommet (herbe, route, sable près de l'eau), normales,
  HeightMapShape3D sur la couche WORLD. Données calculées dans WorkerThreadPool, nœuds ajoutés sur le fil principal.
- ChunkStreamer : points d'intérêt = joueur local sur un client, tous les joueurs sur le serveur (Game.get_players) ;
  charge dans un rayon de 4 chunks, libère au-delà de 5 ; nœuds nommés Chunk_<cx>_<cz> ; budget de création par image
  pour éviter les saccades ; charge les scènes de site sous World/Sites (nœud nommé par l'id du site, posé à la
  hauteur du terrain) quand un point d'intérêt entre dans load_radius, les libère au-delà de load_radius + 64.
- Décors dispersés selon ScatterRule : tirage déterministe (graine + coordonnées de chunk + salt), respect des
  distances aux routes et aux sites, posés sur le sol.
- World : height_at, snap_to_ground, get_site_position, site_at, area_at, get_respawn_position (calculé depuis
  SiteDef.tavern_offset / cemetery_offset, que le site soit chargé ou non), is_loaded_at ; lumière, ciel, brouillard
  à la distance de vue ; plan d'eau au niveau de la mer ; soleil et lumière ambiante suivant Game.time_of_day()
  (nuit plus sombre mais lisible).
- AreaTag (systems/world/area_tag.gd) : zone nommée à rayon, enregistrée dans un groupe ; area_at renvoie la plus
  petite zone contenant le point.
- data/world/island.tres : biome « prairie » de 16 × 16 chunks, les 3 sites aux positions d'ARCHI §15 (scene_path
  vers world/sites/town_blemont.tscn, town_port_goujon.tscn, town_rocaille.tscn — ces scènes n'existent pas encore :
  un site dont la scène manque est signalé par push_warning une seule fois, sans bloquer), 3 routes reliant les
  villes, une règle de dispersion pour les arbres et une pour les rochers, spawn_site = blemont.

Acceptation : tests — deux WorldGen sur la même définition donnent les mêmes hauteurs sur 100 points ; écart de
hauteur < 0,2 m dans le rayon d'aplanissement d'un site ; un point d'intérêt déplacé de 300 m fait charger les
nouveaux chunks et libérer les anciens ; distances entre villes comprises entre 570 et 630 m ; un chunk a bien une
forme de collision ; area_at trouve une zone d'essai et renvoie une chaîne vide en dehors ; get_respawn_position
renvoie un point posé sur le sol pour un site non chargé. verify.ps1 en 0.
```

### T4 — Base de contenu (Sonnet)
```
TÂCHE T4 — Autoload Db : chargement, index et validation du contenu.
Lire en plus : ARCHI §4.2, §5 (en entier).
Fichiers possédés : core/autoload/db.gd, tests/db/** (dont tes données d'essai dans tests/db/fixtures/).

À faire :
- Parcours récursif de res://data/<type>/ pour cards, npcs, dialogues, quests, recipes, monsters ; chargement de
  data/world/island.tres ; index par champ id ; gestion du suffixe .remap des builds exportés.
- Le dossier racine doit être remplaçable pour les tests (méthode interne de rechargement depuis un autre dossier).
- Accesseurs d'ARCHI §4.2 : id inconnu → null + push_error nommant le type et l'id. numbered_cards() renvoie les
  cartes à number ≥ 0 triées par numéro.
- validate() renvoie une liste de messages lisibles : id vide ou en double ; fichier illisible ou de mauvais type ;
  référence morte (carte dans une recette, un butin, une récompense ou une condition ; dialogue d'un PNJ ; next d'un
  choix de dialogue ; quête d'une action ; scene_path inexistant) ; stack_max > 1 avec charges ou durée de vie ;
  numéros de page (number ≥ 0) en double ou non contigus depuis 0 ; carte numérotée avec lifetime_s > 0 ;
  carte EQUIP sans emplacement ; arme sans WeaponDef ; carte sans aucune source (ni recette, ni butin, ni
  récompense de quête ou de dialogue, ni dotation de départ) ; carte sans aucun usage (ni effet, ni emplacement,
  ni entrée de recette, ni condition, ni objet pris par un PNJ) ; événement d'objectif absent du catalogue d'ARCHI §6.

Complément (lot post-T0) : validate() signale aussi une category hors de la liste d'ARCHI §5.1 et un effet de
projectile dont explosion_radius > 0 sans explosion_damage.

Acceptation : tests — les données d'essai valides se chargent et validate() est vide ; un jeu d'essai fautif
(doublon, référence morte, carte incohérente) produit un message par faute ; accès à un id inconnu → null.
verify.ps1 en 0.
```

### T5 — Livre, équipement, effets de cartes (Opus)
```
TÂCHE T5 — Logique serveur du livre (seul inventaire), de l'équipement et des effets de cartes.
Lire en plus : ARCHI §5.1, §6 (catalogue), §7.2, §7.4, §9 (en entier, surtout §9.3 et §9.4), §10, §11 (DamageInfo,
Projectile, §11.1 ciblage), §14 (get_aim_point, get_body_hurtbox).
Fichiers possédés : systems/book/book.gd, systems/equipment/**, systems/cards/**, tests/book/**.
(book_visual.* et ui/book/ ne sont pas à toi.)

À faire :
- Book : piles (CardStack), empilement jusqu'à stack_max, 45 emplacements libres (FREE_CAPACITY) plus une page
  réservée par carte numérotée, uid uniques, add_card qui renvoie le nombre réellement ajouté et prévient le
  joueur si le livre est plein (Game.notify), remove_card, remove_stack, request_discard,
- Pages numérotées : les six règles d'ARCHI §9.3, tenues par une seule fonction interne de remise en ordre appelée
  après chaque mutation et après from_dict (un exemplaire en page dès qu'on en possède un ; doublons en libre ;
  consommation des emplacements libres d'abord ; remontée d'un doublon quand la page se vide). Un uid ne change
  pas quand une pile passe de libre à page (l'équipement référence les uid). get_page, get_free_stacks,
  get_progress, free_slots_left, progress_changed. Premier livre complet : completed = true, événement
  book_completed, annonce à tous (Game.notify), Events.book_completed_local chez le propriétaire ; une seule fois.
- Aussi :
  ouverture et fermeture (demande client → état serveur → is_open répliqué → open_changed), sélection locale.
- Usage d'une carte (demande _req_ → serveur) : toutes les validations d'ARCHI §7.4, use_conditions, rayon de
  visée refait par le serveur à chaque usage (monde + zones de touche + PNJ ; il renseigne target_kind, target_id
  et zone de l'événement card_used), construction de EffectContext, effets pour INSTANT (liste vide permise :
  carte-clé), equipment.toggle pour EQUIP, recharge, raisons d'échec d'ARCHI §9 renvoyées au propriétaire.
- Les trois modes d'ARCHI §5.1 : consommable (charges = 1, empilable : un usage retire un exemplaire de la pile),
  durée (lifetime_s), définitive (jamais consommée). Un usage refusé ou un effet qui échoue ne consomme rien.
- Expiration des cartes à durée de vie (minuterie serveur d'une seconde, temps de Game.server_time()).
- Synchronisation du contenu vers le seul propriétaire (_cl_ avec to_dict), signal changed des deux côtés.
- Equipment : 7 emplacements, bascule, remplacement, déséquipement automatique si la carte quitte le livre,
  get_tags, get_stat (stat_mods + effets temporaires et permanents), weapon_card_id public, to_dict / from_dict.
- Les 6 effets d'ARCHI §5.1 (dont ReturnEffect : téléporte à World.get_respawn_position(rest_site, &"tavern"),
  échoue si rest_site est vide). Les effets d'apparition passent par Game.spawn_entity avec les paramètres documentés
  en ARCHI §11 (tags = tags de la carte + &"projectile").
- Événements émis : card_obtained, card_used, card_equipped.

Tests avec des CardDef construites en code (pas data/) et une doublure pour Game.spawn_entity si nécessaire.

Complément (lot post-T0) :
- Favoris (ARCHI §9.4) : QUICK_SLOTS = 9 références par card_id, tenues par le serveur, dans to_dict / from_dict,
  synchronisées au propriétaire, signal favorites_changed ; request_set_favorite (carte utilisable seulement ; &""
  vide l'emplacement ; un card_id déjà favori ailleurs est déplacé) ; les cartes utilisables données avec la source
  de départ sont mises en favori dans l'ordre. Un favori reste quand la carte est épuisée.
- uid_for_card (pile libre d'abord, page en dernier), use_slot (visée Player.get_aim(), cible
  Player.target_selector.get_target_net_id(), sélectionne l'emplacement), selected_slot, select_slot, select_step
  (saute les emplacements vides), selection_changed(slot).
- get_free_stacks triés par catégorie (ordre d'ARCHI §9.4) puis par nom.
- request_use avec target_net_id : si non nul, le serveur retrouve l'entité (Game.get_entity), vérifie qu'elle est
  vivante, à portée de la carte et en ligne de vue (rayon œil → get_aim_point() sur la couche WORLD), sinon
  &"no_target", &"range" ou &"no_los" ; puis EffectContext.target, target_pos = get_aim_point(), aim_dir vers ce
  point, locked = true. Les effets de projectile transmettent target_net_id et les paramètres d'explosion.
  Sans cible : rayon de visée caméra comme avant, locked = false.
Tests en plus : favori conservé à quantité 0 puis de nouveau lançable ; cartes de départ en favoris ; matériau
refusé en favori ; favoris dans to_dict ; tri des emplacements libres ; cible derrière un mur d'essai → &"no_los" ;
net_id inconnu → &"no_target" ; cible valide → locked et target_pos au centre du corps.

Acceptation : tests — ajout et empilement ; livre plein ; carte numérotée : premier exemplaire en page même avec
45 emplacements libres pris, deuxième en libre ; une recette qui en retire un prend le doublon et la page reste
remplie ; dernier exemplaire retiré → page vide et progression −1 ; doublon restant → il remonte en page ; carte
équipée en page → compte toujours ; toutes les pages remplies → book_completed une seule fois, même après perte
puis regain ; request_discard libère un emplacement ; usage refusé livre fermé (&"closed") ; recharge
(&"cooldown") ; pile de 3 consommables : trois usages, puis la pile disparaît ; carte définitive utilisée 10 fois,
toujours là ; use_conditions fausse → &"conditions" et rien de consommé ; card_used porte target_id quand un
monstre d'essai est visé ; carte expirée retirée et déséquipée ; bascule d'équipement
et remplacement dans le même emplacement ; un effet qui échoue ne consomme pas de charge ; aller-retour
to_dict / from_dict identique ; événements émis avec le bon payload. verify.ps1 en 0.
```

### T6 — Combat et zones de touche (Sonnet)
```
TÂCHE T6 — Santé, règles de dégâts, zones de touche, projectiles, rocher, attaque de mêlée.
Lire en plus : ARCHI §5.6 (DamageRule), §8 (arbre du joueur), §10 (get_weapon, get_tags), §11 (en entier).
Fichiers possédés : systems/combat/**, tests/combat/**.

À faire :
- Health : apply_damage selon l'algorithme exact d'ARCHI §11 (première règle correspondante, instakill,
  multiplicateur, sinon default_multiplier), signaux, heal, revive ; hp modifié seulement par le serveur.
- Hurtbox : couche HURTBOX, receive_hit fixe info.zone, get_entity.
- Projectile (pebble.tscn) : simulation serveur, balayage par rayon à chaque pas physique contre le monde et les
  zones de touche (la plus proche gagne), ignore le tireur, dégâts une seule fois, disparition à l'impact ou en fin
  de vie ; position synchronisée aux clients ; visuel = instance de visuals/items/pebble.tscn.
- FallingHazard (boulder.tscn) : immobile pendant delay_s, puis chute ; dégâts aux zones touchées à l'impact ;
  disparition quelques secondes après ; visuel = visuals/items/boulder.tscn.
- MeleeAttack : demande client → le serveur vérifie vivant, arme équipée, cadence (swing_s), balaie devant le joueur
  sur reach_m, applique un DamageInfo (dégâts de WeaponDef, tags = tags de la carte + &"melee", source_card).
- Joueurs : les dégâts reçus sont réduits par la statistique armor (Player.get_stat(&"armor", 0.0), plafond 0,8) ;
  max_hp suit get_stat(&"max_hp", …).
- Retour visuel minimal chez tous : clignotement à la touche, repère différent quand les dégâts appliqués valent 0.

Complément (lot post-T0), ARCHI §11 et §11.1 :
- Tir verrouillé (params target_net_id ≠ 0) : le projectile va vers get_aim_point() de la cible et, sur cette
  entité, ne peut toucher que get_body_hurtbox() ; ses autres zones sont ignorées. Tir libre : inchangé.
- Explosion (explosion_radius > 0) : à l'impact, après le coup direct, chaque monstre dont le centre du corps est
  dans le rayon, sauf celui du coup direct, reçoit explosion_damage avec les tags du projectile + &"explosion",
  appliqué à sa zone de corps (zone toujours &"body"). Jamais les joueurs.
- fireball.tscn : même script que pebble.tscn, visuel visuals/items/fireball.tscn.
- Health.set_max_hp(value, keep_ratio) : garde le pourcentage de PV ; max_hp répliqué. Health.damaged s'émet à
  chaque coup, même quand les dégâts appliqués valent 0.
- MeleeAttack.request_attack(aim_dir, target_net_id) : avec une cible valide à portée d'arme, le coup la touche au
  corps ; sinon balayage devant le joueur comme prévu.
- Pas de coups critiques ni d'esquive.
Tests en plus : tir verrouillé sur une entité à zones body + eye aux règles du cyclope → touche body, 0 dégât,
vivante ; tir libre dans l'œil → morte ; explosion à côté de cette entité → vivante ; explosion → 8 aux voisins et
rien de plus au monstre du coup direct ; set_max_hp(×1,5) à 50 % de PV → toujours 50 % ; coup à 0 → damaged émis.

Acceptation : tests — entité d'essai aux règles du cyclope : 0 dégât sur le corps, mort immédiate par projectile
sur la zone eye, 0 en mêlée sur l'œil ; projectile lancé vers une zone → touche, zone correcte, un seul coup ;
le rocher ne bouge pas avant delay_s, tombe ensuite et blesse ; mêlée refusée sans arme. verify.ps1 en 0.
```

### T7 — Moteur de quêtes, conditions, actions (Opus)
```
TÂCHE T7 — Quêtes visibles et cachées pilotées par le bus d'événements ; conditions et actions concrètes.
Lire en plus : ARCHI §4.4 (get_context), §4.6, §5.2, §5.4, §6 (en entier, dont §6.1), §8.2, §9 et §10.
Fichiers possédés : core/autoload/quests.gd, systems/quests/**, core/defs/conditions/** et core/defs/actions/**
(corps des méthodes seulement : les champs @export sont gelés), tests/quests/**.

À faire :
- Quests écoute Events.game_event et applique l'algorithme d'ARCHI §6 : état par joueur, quêtes auto_start actives
  dès l'arrivée du joueur, prérequis, fusion de Game.get_context(peer_id) dans le payload avant comparaison (les
  clés du payload priment), filtres (égalité ; « contient » si la valeur du payload est un tableau),
  conditions d'objectif, compteur, récompenses, repeatable, signaux.
- Les récompenses s'exécutent une seule fois par achèvement, même si plusieurs événements arrivent dans la même image.
- Journal : seules les quêtes visibles sont envoyées au propriétaire (_cl_) ; get_local_log côté client ;
  Events.quest_log_changed. Une quête cachée ne quitte jamais le serveur.
- to_dict / from_dict / forget par joueur (identifiants inconnus écartés avec push_warning).
- Conditions : HasCardCondition, EquippedTagCondition, QuestStateCondition, ContextCondition (heure, site, zone).
  RestAction soigne et fixe Player.rest_site sur le site courant. Actions : GiveCardAction, TakeCardAction,
  StartQuestAction, OpenTradeAction (via Game.open_trade), RestAction, EmitEventAction, ToastAction (via Game.notify).
  Elles n'utilisent que les contrats publics de Player, Book, Equipment, Health, Quests, Game.

Tests avec des QuestDef construites en code et un joueur d'essai.

Acceptation : tests — quête cachée répétable : 3 événements → 3 récompenses ; filtre sur valeur simple et sur
tableau ; filtre sur le contexte (night, area) avec une doublure de Game.get_context ; objectif à condition non
remplie → pas de progression ; quête à 3 objectifs npc_talked distincts ; quête visible à compteur 5 → done, récompense
unique, quest_completed émis ; quête cachée absente de get_local_log ; aller-retour to_dict / from_dict.
verify.ps1 en 0.
```

### T8 — Interaction, état du monde, PNJ, dialogues (Sonnet)
```
TÂCHE T8 — Touche E, registre et état des objets du monde, PNJ, dialogues (logique et interface).
Lire en plus : ARCHI §4.5, §5.2, §5.3, §6 (catalogue), §7.4, §12, §13.
Fichiers possédés : systems/interaction/**, systems/npc/**, core/autoload/world_state.gd, ui/dialogue/**,
ui/hud/interact_prompt.* , tests/interaction/**.
(GatherNode, CraftStation et Crafter ne sont pas à toi : vague 2.)

À faire :
- WorldState : id_for (chemin relatif au nœud World), register / unregister / find, get_state / set_state (serveur,
  diffusion à tous, instantané complet envoyé à chaque nouveau client), to_dict / from_dict.
- Interactable (base) : enregistrement automatique dans WorldState, couche INTERACTABLE, contrat d'ARCHI §12.
- Interactor : recherche de la cible valide la plus proche devant le joueur local, Events.interact_target_changed,
  touche E → interact_local puis demande au serveur ; le serveur vérifie distance (max_distance + 1 m), joueur vivant,
  can_interact, puis interact_server.
- NPC (npc.tscn) : corps statique sur la couche NPC, visuel tiré de NPCDef.visual et teinté, nom affiché ;
  interact_local ouvre le dialogue ; le serveur émet npc_talked.
- Dialogue : interface (texte, nom du PNJ, choix filtrés par conditions, clavier et souris), parcours local du
  DialogueDef ; chaque choix part au serveur (request_dialogue_choice) qui revérifie proximité et conditions, exécute
  les actions, émet dialogue_choice. Events.ui_blocking_changed pendant le dialogue ; fermeture sur Events.ui_close_requested (Échap est arbitré par
  le HUD, ARCHI §8.1 : ne lis pas ui_cancel toi-même).
- Invite « E — <texte> » dans le HUD.

Acceptation : tests — interaction hors de portée refusée par le serveur ; à portée, interact_server appelé une
seule fois ; set_state émet state_changed et la valeur est relue ; id_for identique pour deux nœuds de même chemin ;
choix de dialogue à condition fausse → actions non exécutées ; choix valide → actions exécutées et événement émis.
verify.ps1 en 0.
```

### T9 — Livre : visuel, barre rapide, livre complet, HUD (Opus)
```
TÂCHE T9 — Expérience du livre (visuel 3D, barre rapide, livre complet) et HUD.
Lire en plus : ARCHI §4.1 (signaux d'interface), §4.6 (get_local_log), §5.1 (CardDef), §8.1 (entrées, arbitre
d'Échap), §8.2 (mort), §9 (en entier : §9.2 interface, §9.3 pages, §9.4 modes et favoris), §10, §11 (Health).
Fichiers possédés : ui/book/**, ui/hud/** (sauf interact_prompt.* et target_frame.*), ui/quest_log/**,
systems/book/book_visual.*, ui/theme.tres.
(book.gd, le ciblage, target_frame et le menu Options ne sont pas à toi : tu les utilises par leurs contrats.)

À faire :
- BookVisual : à l'ouverture, le livre se matérialise devant le torse (échelle 0 → 1 en 0,35 s, léger éclat) et
  lévite (oscillation ±3 cm, légère rotation) ; à la fermeture, effet inverse puis masquage. Visible chez tous les
  joueurs (écoute Book.open_changed). Visuel = instance de visuals/items/book.tscn. Aucune règle de jeu ici.
- Trois états (ARCHI §9.4) : livre fermé, mode combat (livre ouvert, curseur capturé), livre complet (curseur libre).
- QuickBar (ui/hud/quick_bar.tscn) : 9 emplacements toujours visibles en bas de l'écran, chacun avec sa touche
  (texte tiré de Settings.get_binding_text) ; grisée livre fermé ; emplacement sélectionné mis en avant ; par
  emplacement : quantité, recharge, charges, temps restant, badge « équipée », grisé si quantité 0 (le favori
  reste) ; nom et une ligne de description de la carte sélectionnée. Modes lisibles d'un coup d'œil : consommable
  (quantité), durée (temps restant), définitive (symbole ∞).
- Entrées du joueur local : book_toggle (clic droit) → request_set_open ; livre ouvert : card_slot_1…9 →
  Book.use_slot (lance tout de suite), card_use (clic gauche) → Book.use_slot(selected_slot), molette →
  select_step. Livre fermé : attack (clic gauche) → Player.melee.request_attack avec Player.get_aim() et la cible
  de Player.target_selector. Message bref quand use_result échoue (texte français par raison, dont no_target,
  no_los, conditions).
- BookUI (ui/book/book_ui.tscn) = livre complet sur book_browse (B) : ouvre le livre s'il est fermé, libère le
  curseur (Events.ui_blocking_changed), se ferme sur B ou sur Events.ui_close_requested en laissant le livre ouvert.
  Contenu : page Favoris en premier (9 emplacements ; glisser une carte dessus → request_set_favorite ; glisser
  dehors → vider), grille des pages numérotées (remplie = carte visible ; vide = numéro seul, sans nom),
  emplacements libres dans l'ordre de get_free_stacks (déjà triés : pas de rangement manuel), compteur « x / N » et
  emplacements libres restants, description de la carte survolée, jeter une carte (request_discard, avec
  confirmation), avertissement quand un usage ou une fusion viderait une page. Écran de victoire sur
  Events.book_completed_local : sobre, on peut continuer à jouer.
  Une carte se dessine à partir de CardDef seule (numéro de page, nom, rang, couleur selon la catégorie) ; icône
  facultative.
- Arbitre d'Échap dans hud.gd, dans l'ordre d'ARCHI §8.1 : panneau à curseur libre ouvert → ui_close_requested ;
  sinon cible sélectionnée → Player.target_selector.clear() ; sinon livre ouvert → request_set_open(false) ; sinon
  options_open_requested. Tu es le seul à lire ui_cancel en jeu.
- HUD : réticule, barre de vie, messages (Events.toast, Events.card_obtained_local), journal des quêtes visibles,
  petit indicateur jour/nuit (Game.time_of_day).
- Écran de mort (ui/hud/death_screen) : sur Events.death_screen_requested, deux choix — « Taverne de <ville> »
  (grisé avec explication si indisponible) et « Cimetière de <ville> » — avec ce que chacun implique (PV), et un
  compte à rebours ; le choix appelle Player.request_respawn.
- Tout se reconstruit sur signaux (Book.changed, favorites_changed, selection_changed, progress_changed,
  Equipment.changed, Health.hp_changed, Settings.bindings_changed) ; pas d'interrogation à chaque image.
  Fonctionne à 1280 × 720 et 1920 × 1080.

Conçois d'abord (hiérarchie visuelle, lisibilité en combat, état vide), puis implémente. Le livre de Greed Island
est la signature du jeu : son apparition doit être nette et agréable, et lancer une carte doit tenir en une touche.

Acceptation : démarrage headless sans erreur ; tests — open_changed(true) rend BookVisual visible, false le masque
après l'animation ; avec un Book d'essai à 3 favoris, la barre rapide montre 3 emplacements pleins et 6 vides ;
favori à quantité 0 → grisé, toujours présent ; livre fermé → barre grisée ; card_slot_2 livre ouvert → use_slot(1)
appelé, livre fermé → rien ; progress_changed(3, 20) affiche « 3 / 20 » ; une page vide n'affiche pas de nom ;
death_screen_requested affiche l'écran, bouton taverne désactivé si l'option est vide ; arbitre d'Échap : les
quatre cas, dans l'ordre. Si un affichage est disponible, joins une capture. verify.ps1 en 0.
```

### T9b — Ciblage, cadre de cible, Options et touches (Sonnet)
```
TÂCHE T9b — Sélection de cible (Tab), cadre de cible, menu Options et touches modifiables.
Lire en plus : ARCHI §4.1 (target_changed, ui_close_requested, options_open_requested), §4.8 (Settings), §8.1
(entrées), §11.1 (ciblage, en entier), §14 (contrat de Monster : net_id, target_peer, get_aim_point, health, def).
Fichiers possédés : systems/targeting/**, ui/hud/target_frame.*, ui/options/**, core/autoload/settings.gd,
tests/targeting/**, tests/settings/**.

À faire :
- TargetSelector (composant du joueur, actif chez le propriétaire seulement) selon ARCHI §11.1 : candidats = monstres
  vivants à moins de RANGE_M dans le cône FOV_DEG de la caméra ; ordre = ceux dont target_peer est le joueur local
  d'abord, puis distance croissante ; target_next / target_prev parcourent la liste ; target_pick prend le monstre
  sous le réticule (rayon de Player.get_aim()), et en curseur libre le monstre sous le curseur au clic gauche ;
  perte de la cible à sa mort, à sa disparition, au-delà de RANGE_M × 1,5 ; signal target_changed relayé par
  Events.target_changed. Tu ne lis pas ui_cancel : le HUD appelle clear().
  Le ciblage est purement local : aucune RPC ici, la cible voyage dans les demandes des autres systèmes.
- Surlignage de la cible, visible seulement du joueur local : contour si c'est simple et fiable, sinon anneau au
  sol sous la cible. Aucune modification des scènes de monstres.
- TargetFrame : en haut de l'écran, nom (def.display_name) et barre de vie (health.hp / health.max_hp, sur
  signaux) de la cible ; masqué sans cible ; indique discrètement quand le monstre vise le joueur local.
- Settings : chargement au démarrage de user://settings.cfg et application à InputMap ; rebind (remplace la touche,
  échange avec l'action qui la portait, sauvegarde, bindings_changed) ; reset_defaults (valeurs de project.godot) ;
  libellés français des actions ; texte lisible d'une touche (« Clic droit », « Maj+Tab », « Molette haut »).
  Fichier illisible → push_error, valeurs par défaut, fichier réécrit. Le dossier doit être remplaçable pour les tests.
- OptionsMenu : liste des actions avec leur touche, clic sur une ligne → « Appuie sur une touche… » (clavier ou
  souris, Échap annule), bouton « Par défaut », bouton « Fermer ». S'ouvre sur Events.options_open_requested, se
  ferme sur Events.ui_close_requested, émet Events.ui_blocking_changed. Sert aussi depuis le menu principal.

Tests avec des monstres d'essai (nœuds portant le contrat de Monster ; les vrais monstres arrivent en vague 2).

Acceptation : tests — Tab prend d'abord le monstre qui vise le joueur, puis le plus proche ; monstre hors du cône
ou à plus de 30 m ignoré ; Maj+Tab parcourt à l'envers ; mort de la cible → target_changed(null) ; clear() →
get_target_net_id() vaut 0 ; rebind modifie InputMap, échange une touche déjà prise, et un nouveau chargement du
fichier la retrouve ; reset_defaults rétablit les valeurs d'origine ; fichier corrompu → valeurs par défaut et
erreur signalée (bloc d'erreurs attendues). verify.ps1 en 0.
```

### T10 — Cartes, recettes et monstres en données (Sonnet)
```
TÂCHE T10 — Transcrire en fichiers .tres les 46 cartes, toutes les recettes et les 5 monstres du catalogue.
Lire en plus : ARCHI §5 (en entier, surtout §5.1, §5.5, §5.6 et §5.8 pour le format), §6.1, §11 (tags).
Lire en entier : docs/CARDS.md. C'est la source de vérité : tu n'inventes rien, tu ne renommes rien.
Fichiers possédés : data/cards/**, data/recipes/**, data/monsters/**, tests/content/cards/**.

À faire (un fichier par définition, nommé <id>.tres) :
- Les 46 cartes de CARDS §2 (dont boule_de_feu : SpawnProjectileEffect vers fireball.tscn, explosion_radius 2,
  explosion_damage 8). Champ category selon la section de CARDS §2 (combat, tool, equipment, material, food,
  special). Champ number : le numéro de page de CARDS §2.7 pour les 20 cartes numérotées (0 à
  19), -1 pour les 26 autres (la colonne « N° » de CARDS §2 n'est que l'ordre du catalogue). Mode exact : consommable (charges = 1, stack_max de la colonne
  Mode), durée (lifetime_s), définitive (charges = 0, lifetime_s = 0), matériau (use_mode NONE). Tags, emplacement,
  WeaponDef, stat_mods, effets et recharges selon le tableau. Rang selon la colonne Rareté. Description courte en
  français, qui donne envie sans dévoiler les conditions cachées.
- Cartes à condition d'usage : carte_au_tresor (ContextCondition area = vieux_chene, et QuestStateCondition
  « qh_tresor n'est pas terminée ») ; elle n'a pas d'effet (carte-clé).
- Recettes de CARDS §5.5 : artisanat (baker_bench, kitchen, forge, stonecutter), fusions masquées (festin_royal à
  kitchen ; amulette_du_cyclope à fusion_altar avec ContextCondition NIGHT), achats et ventes de chaque magasin
  (une recette par article et par sens), aux prix de CARDS §4.
- Recette de fusion de la Boule de feu (fusion_altar, masquée, 3 entrées, sortie ×3, sans condition d'heure).
- Champs de menace d'ARCHI §5.6 pour les 5 monstres : leash_range 40, hp_per_extra_player 0,5,
  loot_share_threshold 0,2 ; pack_radius 12 pour le loup, 0 pour les autres.
- Monstres de CARDS §5.3 : règles de dégâts, butin conditionnel (tags axe, pickaxe, net ; zone eye) et butin en
  Jenny (count_min / count_max). scene_path = res://systems/monsters/<id>/<id>.tscn (ces scènes arrivent en vague 2).
- Les quêtes, PNJ et dialogues ne sont pas à toi (T10b) ; ne crée rien dans leurs dossiers.

En cas de doute sur la syntaxe .tres, génère les fichiers avec un script GDScript temporaire (ResourceSaver.save)
que tu ne versionnes pas. Chaque fichier doit être chargé pour de bon.

Acceptation : tests — 46 cartes, id égal au nom de fichier, type correct ; exactement 20 cartes numérotées, pages
0 à 19 uniques et conformes à CARDS §2.7, aucune à durée ; 26 cartes à number = -1 ; chaque carte a une category de la liste ; les 7
emplacements couverts ; les 3 modes représentés ; aucune pile autorisée sur une carte à durée ; chaque carte citée
dans une recette ou un butin existe ; aucun cycle dans le graphe des recettes ; chaque carte a une source en données
(recette, butin) ou figure dans une liste explicite, écrite dans le test, des cartes dont la source est une quête,
un PNJ ou la dotation de départ. verify.ps1 en 0.
Dans RISQUES : toute incohérence trouvée dans CARDS.md.
```

### T10b — PNJ, dialogues et quêtes en données (Opus)
```
TÂCHE T10b — Écrire les 14 PNJ, leurs dialogues et les 14 quêtes du catalogue, en fichiers .tres.
Lire en plus : ARCHI §5.2, §5.3, §5.4, §5.8, §6 (en entier, dont §6.1), §8.2, §13.
Lire en entier : docs/CARDS.md (surtout §3.3, §3.4, §4, §5.2). Identifiants repris à la lettre.
Fichiers possédés : data/npcs/**, data/dialogues/**, data/quests/**, tests/content/story/**.

À faire (un fichier par définition, nommé <id>.tres) :
- Les 14 PNJ de CARDS §5.2 (rôle, dialogue, visuel de visuals/characters/ selon le rôle, teinte propre à chacun).
- Un dialogue par PNJ, avec du caractère et des répliques courtes. Chaque PNJ donne au moins un indice utile sur
  une carte complexe de CARDS §3.3, sans jamais énoncer la règle (on doit pouvoir deviner : la nuit, le cimetière,
  le filet, l'œil, la pioche, le Vieux Chêne, les trois plats, les trois trophées).
- Taverniers : repos payant (choix visible si HasCard jenny 5 : TakeCardAction puis RestAction), magasin
  (OpenTradeAction shop_taverne). Honorine, Basile, Brunhilde, Suzon, Le Furet : leur magasin. Les stations
  d'artisanat sont des établis posés dans le monde, pas des dialogues.
- Quêtes de CARDS §3.4 : les 9 cachées (auto_start ; repeatable sauf qh_tresor et qh_chope) et les 5 de PNJ.
  Remises d'objets (q_meule, q_courrier) : choix de dialogue conditionné par HasCard, actions TakeCardAction +
  EmitEventAction(delivered) ; l'objectif de la quête écoute delivered. Dons de départ de quête (Canne par Marius,
  Lettre par Gaspard) : GiveCardAction + StartQuestAction, protégés par QuestStateCondition pour ne jamais être
  donnés deux fois.
- Les dialogues suivent l'état de la quête (pas commencée, en cours, terminée) par QuestStateCondition.
- Les cartes, recettes et monstres ne sont pas à toi (T10) ; tu cites leurs identifiants tels qu'écrits dans CARDS.

Acceptation : tests — chaque .tres se charge, id égal au nom de fichier ; les 6 rôles présents ; les 14 quêtes
existent avec l'événement, les filtres et les récompenses de CARDS §3.4 ; chaque next de dialogue pointe sur un
nœud existant et chaque dialogue a une sortie ; chaque tavernier a le repos payant ; tout identifiant de carte cité
appartient à la liste des 46 (liste écrite dans le test). verify.ps1 en 0.
Dans RISQUES : toute incohérence trouvée dans CARDS.md, et les indices que tu juges trop obscurs ou trop évidents.
```

### T11 — Visuels provisoires en primitives (Sonnet)
```
TÂCHE T11 — Scènes d'habillage provisoires, faites de primitives.
Lire en plus : ARCHI §8 (convention d'axes), §17.
Lire aussi : docs/PLAN.md, encadré « Visuels (T11) » (liste exacte des scènes).
Fichiers possédés : visuals/**, tests/visuals/**.

À faire : remplir chaque scène vide de la liste. Racine Node3D, origine au sol et au centre, avant vers −Z,
uniquement des MeshInstance3D à maillages primitifs et matériaux de couleur unie (pas de collision, pas de script).
Chaque élément doit être reconnaissable de loin par sa silhouette et sa couleur :
- personnages : hauteur 1,8 m ; un accessoire ou une couleur par rôle de PNJ (tablier, chapeau, sac, capuche…) ;
- monstre-arbre : tronc et houppier, 3 m ; cyclope : 4 m, gros œil unique bien visible à l'avant, avec un Marker3D
  nommé zone_eye au centre de l'œil ; loup : quadrupède bas, 1 m au garrot ; golem de pierre : blocs empilés,
  2,5 m ; feu follet : petite sphère lumineuse (matériau émissif) flottant à 1 m ;
- bâtiments : 6 à 12 m, toits de couleurs différentes par type ; forge ; ponton ;
- objets : livre (30 cm), caillou (10 cm), rocher (sphère de 1,6 m), filet, hache, canne, faux, pioche, épée,
  torche ;
- décors : arbre, vieux chêne (deux fois plus gros, reconnaissable), rocher, touffe de blé, hautes herbes, tas de
  cailloux, filon de fer, champignon lunaire (émissif), point de pêche (bouée), établi du boulanger, cuisine,
  enclume de forge, établi du tailleur, autel de fusion (pierre dressée), étal, tombe, panneau, tente de camp.

Complément (lot post-T0) : items/fireball (sphère orange émissive de 40 cm) s'ajoute à la liste.

Acceptation : tests — chaque scène de la liste se charge, a une racine Node3D sans script, contient au moins un
maillage, et sa boîte englobante tient dans les dimensions prévues avec le bas à y ≈ 0 ; zone_eye existe sur le
cyclope. verify.ps1 en 0.
```

---

## Gabarit assets (à ajouter après le gabarit commun pour T23, T16a, T16b, T16c, T19a, T19b)

Les commandes qui font foi sont celles de `tools/assets/README.md` (validées par T23) : Codex avec `-c 'windows.sandbox="unelevated"'` et `$OutputEncoding` en UTF-8, chemin de `blender.exe` écrit dans chaque fiche, `loc` et `rot` de `key_pose` dans les axes locaux de l'os, image 10 = 0,417 s.

```
RÈGLES D'ASSETS (docs/ARCHITECTURE.md §17, à lire en entier)
Premier jet : formes simples et lisibles, pas de détail. Ce qui compte : silhouette, échelle, couleurs plates,
et pour les monstres des animations logiques.

OUTILS
- Blender 5.2 en ligne de commande, sans interface (plusieurs agents en lancent en même temps, c'est prévu) :
  & "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools\blender\<catégorie>\<nom>.py
  Raccourci du dépôt : powershell -File tools\assets\build.ps1 tools\blender\<catégorie>\<nom>.py
- Codex écrit les scripts bpy. Écris d'abord la fiche du modèle dans un fichier temporaire hors du dépôt, puis :
  $OutputEncoding = [System.Text.UTF8Encoding]::new($false); Get-Content <fiche.md> -Raw -Encoding UTF8 | codex exec -s workspace-write -c 'windows.sandbox="unelevated"' -C . -
  (PowerShell, depuis la racine de ton worktree ; jamais d'accès complet ; sans le réglage windows.sandbox Codex
  retombe en lecture seule et n'écrit rien ; compte 1 à 3 minutes par modèle ; commande validée et modèle de fiche :
  tools/assets/README.md, à lire en entier avant ta première fiche).
- N'utilise pas les outils mcp__blender__* : c'est une instance unique partagée. Si un cas te résiste vraiment,
  demande-le dans RISQUES.

FICHE DONNÉE À CODEX (une par modèle, ou par lot de 3 à 5 modèles simples). Elle doit se suffire à elle-même :
- nom du fichier de script à écrire et du .glb à produire, en chemins relatifs au dépôt ;
- obligation d'utiliser tools/blender/lib/pi_common.py (scène vide, palette, matériaux mat_<couleur>, export,
  rendus) et de ne rien écrire ailleurs que dans les chemins indiqués ;
- dimensions en mètres, origine au sol et au centre, avant vers −Y, budget de triangles ;
- liste des parties : forme, taille, position, couleur de la palette ;
- pour un monstre : os et parties rattachées, poses clés de chaque animation avec leur numéro d'image ;
- rendus attendus dans .verify/renders/<catégorie>/ ;
- le chemin de blender.exe (le seul chemin absolu permis : C:\Program Files\Blender Foundation\Blender 5.2\blender.exe),
  pour que Codex puisse lancer son script ; sinon il écrit seulement le script ;
- aucune information personnelle, aucun autre chemin absolu ;
- pour un monstre, rappelle le piège des axes locaux des os dans pi.key_pose (voir tools/assets/README.md).

TU VÉRIFIES TOI-MÊME, À CHAQUE FOIS (le compte rendu de Codex ne prouve rien)
1. Relance le script avec build.ps1 : il doit réussir à partir de rien.
2. Ouvre chaque rendu PNG avec l'outil Read et regarde-le : silhouette reconnaissable, proportions, posé au sol,
   bien orienté, couleurs. Pour une animation : les trois images racontent bien le geste.
3. powershell -File tools\assets\check_glb.ps1 <chemin .glb> [-Animated] → code 0 (triangles, dimensions, animations ;
   -Animated pour un monstre : exige idle, run, attack ; budget déduit du dossier assets/models/<catégorie>/, ou -Budget <n>).
4. Un défaut : renvoie à Codex une correction précise (« la tête est sous le corps », « run ne revient pas à la pose
   de départ »). Trois allers-retours au plus par modèle ; ensuite corrige le script toi-même. Si le modèle reste
   mauvais, garde le visuel en primitives et signale-le : il ne bloque pas la tâche.

REMPLACEMENT D'UN VISUEL (seulement si visuals/<catégorie>/ est dans ton périmètre)
Dans la scène visuals/<catégorie>/<nom>.tscn : retire les primitives, instancie le .glb. La racine reste un Node3D
sans script ; origine, orientation (avant gameplay = −Z : demi-tour du modèle si nécessaire) et dimensions
inchangées ; les repères existants (Marker3D) restent des enfants directs de la racine, au même endroit.

RAPPORT : au format commun, avec dans PREUVE la liste des modèles (triangles, dimensions, animations) et des
rendus regardés, et dans RISQUES les modèles laissés en primitives.
```

---

## Vague 1bis (2 prompts — lançables pendant la fin de la vague 1)

### T0c — Delta contrats 2 (Sonnet, sans worktree)

```
Tu appliques au code des contrats de PeakIsland (Godot 4.7.2, GDScript typé) la section 23 « Delta contrats 2 » de
docs/ARCHITECTURE.md. Dépôt : C:\Users\const\Documents\PeakIsland, branche principale, pas de worktree. D'autres
agents travaillent dans des worktrees : ne touche qu'aux fichiers cités par §23.

À faire : lis ARCHI §23, puis §5.6 et §14 (dont §14.4) pour les signatures exactes. Ajoute le champ de MonsterDef,
la constante et la propriété de Monster (corps neutre : aucune logique d'animation, elle revient à T12), mets à
jour les tests de contrats. GDScript entièrement typé, tabulations.

Acceptation : powershell -File tools\verify.ps1 sort en 0 ; un commit « T0c : delta contrats 2 » ; git status propre.

Rapport final, style caveman ultra, format fixe : FAIT / FICHIERS / PREUVE / RISQUES.
```

### T23 — Outillage d'assets et preuve de la chaîne (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T23 — Rendre la production d'assets fiable et parallèle : outils communs, puis preuve de bout en bout.
Lire en plus : ARCHI §14.4 (contrat d'animation), §17 (en entier), §18.
Fichiers possédés : tools/blender/lib/**, tools/assets/**, assets/models/_proof/**, tests/assets/**.
Tu passes avant cinq agents d'assets qui dépendront de tes commandes : tout ce que tu écris doit avoir tourné.

À faire :
- tools/blender/lib/pi_common.py : remise à zéro de la scène, palette commune (une vingtaine de couleurs nommées)
  et matériaux mat_<couleur>, aides de primitives (boîte, cylindre, sphère, cône, avec taille et position),
  jonction en un maillage, armature rigide (créer des os, rattacher chaque partie à 100 % à un os), pose de clés
  sur un os, une action par animation, mise en pistes NLA, export .glb conforme à ARCHI §17.1 et §17.2, rendus de
  contrôle (vues statiques ; trois images par animation), comptage des triangles. Fonctions courtes et documentées.
- tools/assets/build.ps1 <script.py> : lance Blender en ligne de commande, échoue si Blender signale une erreur
  Python ou si le .glb attendu n'existe pas. tools/assets/check_glb.ps1 <fichier .glb> [-Animated] : lance Godot
  sans affichage sur tools/assets/check_glb.gd, qui charge le .glb et affiche triangles, boîte englobante, nœuds,
  animations et durées ; code de sortie non nul si budget dépassé, ou, avec -Animated, s'il manque idle, run ou
  attack, ou si attack ne dure pas entre 0,7 et 1,2 s.
- Preuve : fais écrire par Codex, à partir de deux fiches, tools/blender/lib/proof_prop.py (un tonneau) et
  tools/blender/lib/proof_dummy.py (un mannequin de 1,5 m : corps, tête, deux bras, armature rigide, idle, run,
  attack avec impact à l'image 10). Construis, regarde les rendus, contrôle l'import.
- Détermine et note ce qui marche vraiment sur ce poste : la commande Codex exacte, si Codex peut lancer Blender
  depuis son bac à sable, le moteur de rendu utilisable sans affichage (Cycles processeur par défaut), le mode
  d'export qui garde les noms d'animations dans Godot (pistes NLA, sinon actions), et si Godot conserve les noms
  tels quels. Écris-le dans tools/assets/README.md, avec un modèle de fiche pour Codex : c'est ce que liront les
  agents d'assets.
- tests/assets/ : le mannequin importé a un AnimationPlayer avec exactement idle, run, attack ; le tonneau est
  dans son budget.
- Si une convention d'ARCHI §17 se révèle fausse (mode d'export, noms), corrige §17 au plus près et signale-le.

Acceptation : build.ps1 reconstruit les deux modèles à partir de rien ; rendus regardés ; check_glb.ps1 en 0 sur
les deux, en erreur sur un .glb animé sans attack (cas testé) ; README à jour ; verify.ps1 en 0.
```

---

### T0d — Delta contrats 3 (Sonnet, sans worktree)

```
Tu appliques au code des contrats de PeakIsland (Godot 4.7.2, GDScript typé) la section 24 « Delta contrats 3 » de
docs/ARCHITECTURE.md. Dépôt : C:\Users\const\Documents\PeakIsland, branche principale, pas de worktree. Ne touche
qu'aux fichiers cités par §24.

À faire : lis ARCHI §24, puis §5 (CardDef), §8 et §8.3 (Player), tools/assets/README.md. Ajoute le champ
CardDef.held_visual, la constante Player.ACTION_HOLD_S, la propriété Player.cast_card_id, la méthode
Player.play_action(action, card_id) (corps « pass », la logique revient à T26), le signal Book.card_used
(déclaration seule, sans émission), les tests de contrats. Ajoute à check_glb.ps1 et check_glb.gd l'option -Require <noms séparés par
des virgules> : chaque animation nommée doit exister, sinon code 1 ; -Animated ne change pas. Ajoute le cas à
selftest.ps1 (le mannequin d'essai passe avec -Require idle,run,attack et échoue avec -Require idle,walk) et une
ligne au tableau du README. GDScript entièrement typé, tabulations.

Acceptation : powershell -File tools\verify.ps1 sort en 0 ; powershell -File tools\assets\selftest.ps1 sort en 0 ;
un commit « T0d : delta contrats 3 » ; git status propre.

Rapport final, style caveman ultra, format fixe : FAIT / FICHIERS / PREUVE / RISQUES.
```

---

## Vague 2 (14 prompts — chacun précédé du gabarit commun ; les 5 d'assets aussi du gabarit assets)

**Deux temps.** Temps 2a, en parallèle : T12, T13, T14, T15, T17, T22, T24, T26, T19a, T19b. Temps 2b, après fusion
de 2a : T16a, T16b, T16c, T25.

Pour cette vague, ajouter au gabarit : « Les systèmes de la vague 1 sont fusionnés et fonctionnels : utilise les vrais systèmes et le vrai contenu de data/ dans tes tests. »

### T12 — Monstres (Sonnet)
```
TÂCHE T12 — Monstres : base, IA serveur, apparition (dont nocturne), butin conditionnel, animations, les 5 monstres du catalogue.
Lire en plus : ARCHI §4.4 (spawn_entity, get_entity, is_night), §5.6, §6, §11 (dont §11.1), §14 (en entier :
§14.1 menace, §14.2 butin personnel, §14.3 mise à l'échelle). CARDS §3.3 et §5.3.
Fichiers possédés : systems/monsters/**, data/monsters/** (seulement le champ attack_windup_s), tests/monsters/**.

À faire :
- monster_base.tscn + monster.gd : net_setup lit Db.monster(monster_id), règle Health (max_hp, default_multiplier,
  rules), position synchronisée, visuel instancié depuis visuals/monsters/.
- IA serveur, automate simple piloté par MonsterDef.behavior : repos, errance, poursuite du joueur vivant le plus
  proche dans aggro_range, attaque (DamageInfo vers la zone de touche du joueur, cadence attack_cooldown_s), retour
  au point d'origine. Reste posé sur le terrain (World.height_at). Inactif si aucun joueur à moins de 80 m.
- Mort : pour chaque LootRule, vérifie chance, required_tags (tous présents dans les tags du coup fatal) et
  required_zone ; tire le nombre entre count_min et count_max ; ajoute les cartes directement au livre du tueur
  (source_peer) ; émet monster_killed avec le payload d'ARCHI §6 ; disparition après un court délai.
- MonsterSpawner : serveur seulement, fait apparaître count monstres dans radius via Game.spawn_entity, refait
  apparaître après respawn_s. only_night : n'apparaît que si Game.is_night(), et ses monstres disparaissent à l'aube.
- Une scène héritée par monstre, dans systems/monsters/<id>/<id>.tscn : monstre_arbre, cyclope (zone body + zone eye
  alignée sur le repère zone_eye du visuel, assez petite pour demander de viser), loup, golem_de_pierre,
  feu_follet (flotte, erre, n'attaque pas, zone de touche généreuse pour le filet).
- Aucune règle propre à un monstre dans le code : tout vient de MonsterDef (règles de dégâts, butin, comportement).

Complément (lot post-T0) — remplace, là où ils diffèrent, les points « IA » et « Mort » ci-dessus :
- Contrat de Monster : net_id (params["net_id"]), target_peer répliqué, get_aim_point(), get_body_hurtbox() (le
  nœud Body de monster_base.tscn : chaque scène de monstre lui donne sa forme), add_threat, get_threat,
  get_engaged_peers. health.hp et health.max_hp répliqués.
- Menace (ARCHI §14.1) : table joueur → menace ; gain = max(dégâts appliqués, 1) à chaque Health.damaged, donc
  aussi sur un coup à 0 ; cible = score maximal (menace + bonus de proximité), changement seulement au-delà de
  10 % ; table vide : AGGRESSIVE prend le plus proche dans aggro_range, WANDER et STATIONARY ne réagissent qu'aux
  coups ; meute (pack_radius) ; laisse (leash_range) : table et contributions vidées, PV max de base, soin complet,
  retour. Constantes nommées dans monster.gd, rayons dans MonsterDef.
- Butin personnel (ARCHI §14.2) : dégâts appliqués cumulés par joueur ; bénéficiaires = part ≥
  loot_share_threshold, plus toujours le tueur ; un tirage par bénéficiaire et par règle ; règles à required_tags
  ou required_zone : seulement pour le tueur, évaluées sur le coup fatal ; un monster_killed par bénéficiaire
  (killer, share ; card, tags, zone seulement pour le tueur).
- Mise à l'échelle (ARCHI §14.3) : Health.set_max_hp(def.max_hp × (1 + hp_per_extra_player × (engagés − 1)), true)
  quand un joueur de plus entre dans la table ; ne redescend qu'à l'abandon.
Tests en plus (joueurs d'essai, DamageInfo.source_peer) : coup à 0 sur le cyclope → il vise l'attaquant ; le plus
gros dégât prend l'aggro ; loup frappé → les loups dans pack_radius s'engagent, pas ceux au-delà ; joueur parti
au-delà de leash_range → PV pleins, table vide, retour ; deux joueurs à 70 % / 30 % → deux tirages et deux
monster_killed ; joueur à 10 % → rien ; monstre-arbre achevé à la hache par A, B à 40 % au caillou → rondelle pour
A seulement, Jenny pour les deux ; second joueur engagé à 50 % de PV → PV max ×1,5 et toujours 50 % ; cyclope tué
d'un projectile dans l'œil → tueur seul bénéficiaire.

Complément animations (ARCHI §14.4, à lire en entier) :
- anim_state répliqué (à chaque changement) et fixé par le serveur selon l'IA : idle (repos), run (errance,
  poursuite, retour), attack, death. Son setter joue l'animation chez tous les pairs sur l'AnimationPlayer du
  visuel, trouvé par find_child("AnimationPlayer", true, false). Tu règles toi-même la boucle de idle et run.
  hit n'est pas répliqué : chaque pair le joue quand il voit les PV baisser. Animation facultative absente (hit,
  death) → retour minimal par interpolation. Pas d'AnimationPlayer ou animation obligatoire absente → un seul
  push_warning par monstre, aucun plantage (les visuels animés arrivent par une autre tâche, T24).
- Attaque calée : le serveur passe en attack, attend def.attack_windup_s, puis blesse seulement si la cible est
  encore à attack_range × 1,2 ; attack_cooldown_s compte depuis le début de l'attaque. L'animation attack est jouée
  à la vitesse ATTACK_IMPACT_T / attack_windup_s.
- Le monstre se tourne vers sa direction de déplacement, et vers sa cible quand il attaque.
- data/monsters : attack_windup_s = 0,3 (loup), 0,6 (monstre-arbre), 0,7 (golem de pierre), 0,8 (cyclope) ; ne
  change rien d'autre dans ces fichiers.
- Tu ne modifies pas visuals/ ; tes tests utilisent un visuel d'essai dont l'AnimationPlayer est construit en code.
Tests en plus : anim_state suit les états de l'IA ; dégâts appliqués attack_windup_s après le début de l'attaque
(pas avant) ; cible sortie de portée pendant l'armement → aucun dégât ; vitesse de lecture de attack =
ATTACK_IMPACT_T / attack_windup_s ; visuel sans AnimationPlayer → un avertissement, pas d'erreur ; mort → death.

Acceptation : tests avec le vrai contenu — cyclope : caillou sur le corps → 0 dégât, mêlée → 0, projectile sur
l'œil → mort et oeil_de_cyclope ; monstre-arbre tué à la hache → rondelle_monstre_arbre, tué au caillou → rien ;
golem achevé à la pioche → coeur_de_golem, achevé au rocher → pas de cœur ; feu follet : caillou → 0, filet →
feu_follet dans le livre ; spawner only_night : rien de jour, apparition de nuit, disparition à l'aube ; Jenny en
butin ; monster_killed émis avec tags et zone ; l'IA poursuit puis abandonne. verify.ps1 en 0.
```

### T13 — Récolte, artisanat et commerce (Sonnet)
```
TÂCHE T13 — Points de récolte, établis, artisanat, fusion, achat et vente (même système, même interface).
Lire en plus : ARCHI §4.5, §5.5 (dont §5.5.1), §6 (dont §6.1), §10 (get_tags), §12. CARDS §3, §4, §5.4, §5.5.
Fichiers possédés : systems/gathering/**, systems/crafting/**, ui/trade/**, tests/gathering/**, tests/crafting/**.

À faire :
- GatherNode (gather_node.tscn) : can_interact exige le tag d'outil parmi les cartes ÉQUIPÉES si required_tool_tag
  est renseigné (invite explicite sinon : « Il faut … ») et toutes ses conditions (ex. de nuit seulement ; invite
  évasive sinon, sans dévoiler la règle) ; durée (le serveur annule si le joueur s'éloigne) ;
  émission de gathered avec le payload d'ARCHI §6 ; épuisement et réapparition via WorldState (état visible chez
  tous, y compris les joueurs arrivés après) ; respawn_s = 0 → inépuisable. Ne donne aucune carte lui-même.
- CraftStation (craft_station.tscn) : interact_local émet Events.trade_open_requested.
- Recettes masquées (hidden) : absentes de la liste tant que le joueur ne possède pas toutes les entrées ; une
  fusion à 3 cartes est simplement une recette masquée à trois entrées.
- Crafter : can_craft (entrées, outils par tag présents dans le livre, conditions, place dans le livre),
  request_craft → le serveur revérifie tout, plus la proximité de la station (ou du PNJ pour un magasin), retire les
  entrées, ajoute les sorties, émet crafted, renvoie craft_result avec une raison en cas de refus.
  L'opération est tout ou rien : jamais d'entrées retirées sans sorties données.
- Interface : liste des recettes de Db.recipes_for(station), coût et produit dessinés comme des cartes, recettes
  impossibles grisées avec la raison, achats et ventes séparés par onglet quand la station est un magasin, solde
  de Jenny toujours visible, bouton d'action, Events.ui_blocking_changed, fermeture sur Events.ui_close_requested (Échap est arbitré par le HUD, ARCHI §8.1). Sert aussi pour les
  magasins ouverts par Game.open_trade.

Complément (lot post-T0) : la recette de la Boule de feu sort 3 cartes pour 3 entrées ; les entrées numérotées
(Feu follet, Champignon lunaire) sont prises dans les doublons d'abord (règle du livre, ARCHI §9.3) et l'interface
prévient avant de vider une page. Test en plus : fusion avec un Feu follet en double → la page reste remplie.

Acceptation : tests avec le vrai contenu — récolter du blé émet gathered et la quête cachée donne ble ; nœud épuisé
puis de retour après respawn_s ; pêche refusée sans canne équipée, acceptée avec ; farine fabriquée seulement avec
ble + carte à tag grinder, la meule reste dans le livre ; livre plein → fabrication refusée et rien n'est retiré ;
champignon lunaire refusé de jour, récolté de nuit ; recette du festin absente tant qu'il manque un plat ; fusion
de l'amulette refusée de jour, réussie de nuit ; achat au magasin retire les Jenny, vente en donne ; demande de fabrication loin de la station refusée. verify.ps1 en 0.
```

### T14 — Villes et lieux (Opus)
```
TÂCHE T14 — Construire et peupler tous les lieux exigés par le catalogue.
Lire en plus : ARCHI §5.7, §6.1, §8.2, §12, §13, §14 (MonsterSpawner), §15 (en entier).
Lire en entier : docs/CARDS.md §5 (lieux, PNJ, monstres, points de récolte, stations). Identifiants à la lettre.
Fichiers possédés : world/sites/**, data/world/** (repris de T3 : tu ajoutes sites, routes et décalages de
réapparition ; tu ne changes pas les paramètres du terrain sans raison), tests/sites/**.

À faire :
- Trois villes au caractère distinct, reconnaissables de loin et de près (plan, densité, couleurs, repère central),
  avec le contenu exact de CARDS §5.1. Chaque ville a une taverne ET un cimetière : AreaTag du cimetière
  (cimetiere_<ville>), tombes, MonsterSpawner de feux follets only_night ; SiteDef.is_town, tavern_offset et
  cemetery_offset pointant sur des emplacements dégagés.
- Les autres lieux : camps de l'Ouest et de l'Est, bois central (monstres-arbres, loups, champignons lunaires,
  hautes herbes), cercle de pierres (autel de fusion, station fusion_altar), Vieux Chêne (AreaTag vieux_chene, arbre
  remarquable), carrière (filons, tas de cailloux, golems), antre du cyclope (un spawner, terrain dégagé pour
  viser), planque du Furet, lac avec ponton (points de pêche goujon, eaux profondes carpe_doree au bout).
- Peuplement : npc.tscn avec npc_id (les 14 PNJ), craft_station.tscn avec station, gather_node.tscn avec kind, outil
  requis, durée, réapparition et conditions de CARDS §5.4, MonsterSpawner selon CARDS §5.3. Assez de points de
  récolte pour plusieurs joueurs (au moins 12 blés, 6 points de pêche, 6 filons, 8 tas de cailloux, 8 champignons).
- Les bâtiments sont des instances de visuals/buildings/ avec un corps statique simple (couche WORLD) ajouté dans la
  scène du site. Noms de nœuds stables et uniques (ils servent d'identifiants réseau).
- island.tres : un SiteDef par lieu (position, flatten_radius, load_radius adaptés), routes reliant les villes en
  passant par les camps, starting_cards (caillou ×10, rocher ×3, jenny ×20), spawn_site = blemont. Si le terrain
  doit être creusé pour le lac, demande-le dans RISQUES plutôt que de modifier systems/world/.

Conçois d'abord le plan de chaque lieu (croquis textuel dans le rapport), puis construis.

Acceptation : tests — chaque scène de site se charge ; traçabilité : chaque npc_id, station, kind, monster_id et
area_id de CARDS §5 est posé au moins une fois (listes écrites dans le test), et rien de posé n'est inconnu de Db ;
chaque ville est is_town avec taverne, cimetière, spawner de feux follets et décalages de réapparition ; aucun nom
de nœud en double dans un site ; distances entre villes entre 570 et 630 m. verify.ps1 en 0.
```

### T15 — Sauvegarde (Sonnet)
```
TÂCHE T15 — Persistance côté serveur du monde et des joueurs.
Lire en plus : ARCHI §4.5, §4.6, §4.7, §7.5, §8 (to_dict), §16.
Fichiers possédés : core/autoload/save.gd, systems/save/**, tests/save/**.

À faire :
- Fichiers user://saves/default/world.json et user://saves/default/players/<token>.json, champ "v": 1.
- save_player (Player.to_dict + Quests.to_dict), load_player (faux si aucun fichier → nouveau joueur), load_world
  (état du monde + heure du jour),
  save_all ; sauvegarde automatique toutes les 60 s, à la déconnexion d'un joueur, à la fin de session.
- Écriture atomique (fichier temporaire puis renommage). Conversion JSON propre des Vector3 et des StringName.
- Fichier illisible ou de version inconnue : renommé en .broken, push_error avec le chemin, joueur neuf.
  Identifiant inconnu à l'intérieur : écarté avec push_warning. Jamais d'échec muet.
- Le dossier de sauvegarde doit être remplaçable pour les tests.

Complément (lot post-T0) : les favoris font partie de Book.to_dict (aucun fichier en plus) ; les touches sont
dans user://settings.cfg, tenu par Settings (T9b), que tu ne touches pas. Test en plus : favoris identiques après
aller-retour.

Acceptation : tests — aller-retour complet identique (livre avec charges et expirations, pages numérotées et completed, équipement, quêtes en
cours et terminées, position, rest_site, last_town, état du monde, heure du jour) ; id de carte inconnu écarté avec avertissement
et le reste chargé ; fichier corrompu renommé .broken ; aucun fichier temporaire restant. verify.ps1 en 0.
```

### T22 — Effets visuels des projectiles et des sorts (Sonnet)
```
TÂCHE T22 — Donner à chaque projectile un visuel logique : on voit ce qui part, où ça tombe, ce que ça touche.
Lire en plus : ARCHI §11 (en entier, surtout §11.2), §4.4 (spawn_entity et net_setup), §17 (règle d'isolation).
Lire aussi : systems/combat/projectiles/projectile.gd et falling_hazard.gd (T6, fusionnés) — en lecture seule.
Fichiers possédés : systems/vfx/**, systems/combat/projectiles/*.tscn (les scènes, pas les .gd),
data/cards/filet.tres (seulement scene_path), data/cards/fronde.tres (seulement scene_path et held_visual),
visuals/items/sling_stone.tscn et visuals/items/sling.tscn (nouveaux), tests/visuals/test_visuals.gd (seulement les
deux entrées des nouvelles scènes), tests/vfx/**.

Tout est local à chaque pair et sans effet sur le jeu : aucun RPC, aucune règle, aucun changement des scripts de
combat. Un effet ne doit jamais faire échouer un test de combat ni laisser un nœud derrière lui.

À faire :
- OneShotFx, ProjectileFx, HazardFx selon les contrats d'ARCHI §11.2. Meshes animés par Tween et CPUParticles3D ;
  pas de shader sur mesure ; matériaux émissifs pour le feu.
- Effets partagés : cast_flash (éclat bref au départ), impact_puff (bouffée de poussière), explosion (sphère
  émissive qui gonfle jusqu'à son rayon en 0,25 s puis s'efface, étincelles, éclair lumineux), ground_marker
  (anneau au sol qui pulse), shock_ring (anneau qui s'élargit au sol).
- pebble.tscn : éclat au départ, rotation en vol, bouffée à l'impact.
- fireball.tscn : traînée, lueur, explosion à l'impact avec impact_radius = 2 (le rayon de la carte).
- net.tscn (nouvelle, racine Projectile, même script et même synchronisation que pebble.tscn, visuel
  visuals/items/net.tscn) : filet replié qui s'ouvre en vol (grow_from 0,2), se referme à l'impact ; fais pointer
  data/cards/filet.tres dessus.
- boulder.tscn : repère au sol dès l'apparition (rayon vers le bas pour trouver le sol), rocher qui se matérialise
  pendant le délai, poussière et anneau de choc à l'atterrissage (détecté quand le rocher cesse de descendre).
- L'effet de départ se joue dans _ready ; l'effet d'impact quand le projectile quitte l'arbre, à sa dernière
  position, ajouté sous le monde (pas sous le projectile qui disparaît). Sur un serveur sans affichage, ne rien
  créer.

- Fronde, visuel propre : visuals/items/sling_stone.tscn (primitives : bille de pierre claire de 8 cm, racine
  Node3D sans script, ajoutée à la liste de tests/visuals/test_visuals.gd) et sling_stone.tscn (racine Projectile,
  même script et même synchronisation que pebble.tscn). Effets : rotation vive, fine traînée claire (trail), petit
  éclat sec à l'impact (pas la bouffée de poussière du caillou). Fais pointer data/cards/fronde.tres dessus ; ne
  change aucune valeur de la carte (vitesse, dégâts, gravité).
- Modèle de la fronde : visuals/items/sling.tscn (primitives : une lanière de cuir en U de 40 cm avec une poche
  au milieu ; racine Node3D sans script ; origine au point de prise, comme les autres objets tenus en main ;
  ajoutée à test_visuals.gd, qui compte alors 49 scènes). Dans data/cards/fronde.tres : held_visual = cette scène.
  Tu n'écris pas le code qui la montre en main (c'est T26, ARCHI §8.3) : tu fournis la scène et la donnée.
Tests en plus : la carte fronde pointe sur sling_stone.tscn, dont le visuel n'est pas visuals/items/pebble.tscn ;
son held_visual est visuals/items/sling.tscn et se charge.

Acceptation : tests — chaque scène de projectile a son nœud d'effets et se charge ; libérer un projectile fait
apparaître son effet d'impact à sa dernière position, qui se libère seul ; le repère du rocher est sur le sol, à
la verticale du rocher ; impact_radius de fireball.tscn = explosion_radius de la carte boule_de_feu ; la carte
filet pointe sur net.tscn ; tous les tests de tests/combat/ passent toujours. Si un affichage est disponible,
joins une capture de chaque effet. verify.ps1 en 0.
```

### T24 — Animations en primitives : monstres, joueur, PNJ (Sonnet)
```
TÂCHE T24 — Animer en primitives les 5 monstres, le joueur et les 6 PNJ, pour que le jeu soit animé avant les
modèles Blender.
Lire en plus : ARCHI §14.4 et §8.3 (en entier), §13 (animation des PNJ), §17 (règle d'isolation). Lire aussi
tests/visuals/test_visuals.gd.
Fichiers possédés : visuals/monsters/**, visuals/characters/**, tools/gen_anims.gd,
tests/visuals/test_monster_anims.gd, tests/visuals/test_character_anims.gd.

À faire :
- Dans chaque scène de visuals/monsters/ (tree_monster, cyclops, wolf, stone_golem, wisp) : regrouper les parties
  sous un nœud Model (Node3D), ajouter un AnimationPlayer enfant de la racine qui anime Model. La racine reste un
  Node3D sans script ; zone_eye reste enfant direct de la racine du cyclope, au même endroit.
- tools/gen_anims.gd : script outil lancé sans affichage qui construit, pour chaque monstre, une
  AnimationLibrary (idle, run, attack, hit, death) à partir de quelques paramètres (amplitudes, durées) et
  l'enregistre dans visuals/monsters/anims/<nom>.tres. Il se relance sans rien casser.
- Animations faites de transformations de Model, mais logiques et propres à chaque monstre :
  idle = respiration lente ; run = rebond et inclinaison vers l'avant (le loup vite et bas, le golem lourd et
  lent, le feu follet flotte et ondule) ; attack = recul d'armement puis détente vers l'avant avec l'impact à
  0,4 s exactement, puis retour, durée 0,7 à 1,2 s ; hit = écrasement bref ; death = bascule sur le côté puis
  enfoncement (le feu follet rétrécit et s'éteint ; le monstre-arbre tombe comme un arbre).
- Cyclope : l'œil ne doit pas bouger de plus de 10 cm (sa zone de touche est fixe) : son attaque est un
  écrasement vertical du corps, sans avancée.
- idle et run : première et dernière clés identiques. Aucune animation ne laisse Model déplacé à la fin, sauf death.

Joueur (visuals/characters/player.tscn, ARCHI §8.3) :
- Parties regroupées sous Model ; le bras droit et les jambes sont des nœuds à part, pivot à l'épaule et à la
  hanche, pour pouvoir tourner. Un Node3D nommé hand_r au bout du bras droit, enfant du bras (il suit ses rotations).
- AnimationPlayer enfant de la racine, bibliothèque visuals/characters/anims/player.tres, produite par le même
  script outil : idle (respiration, 1 s), walk (jambes et bras en opposition, léger rebond, 0,67 s), sprint (même
  geste plus ample, buste penché, 0,5 s), jump (pose en l'air : jambes repliées, bras écartés, 0,25 s), cast
  (0,5 s : le bras droit s'arme vers l'arrière puis se tend vers l'avant à 0,125 s, puis revient), attack (0,5 s :
  bras droit levé puis abattu vers l'avant à 0,125 s, buste qui accompagne), death (0,75 s : bascule en arrière,
  couché au sol, pose tenue).
- idle, walk, sprint : première et dernière clés identiques. cast et attack reviennent à la pose de repos.
PNJ (les 6 scènes npc_*.tscn, ARCHI §13) : parties sous Model, AnimationPlayer avec la seule animation idle
(respiration, 1,2 s), une bibliothèque commune visuals/characters/anims/npc.tres.
Les racines restent des Node3D sans script ; dimensions et origine inchangées.
Tests en plus (test_character_anims.gd) : joueur — un seul AnimationPlayer, les 7 animations, cast et attack de
0,5 s avec la rotation maximale du bras droit à 0,125 s (±0,05), hand_r présent et déplacé pendant attack, boucles
propres ; PNJ — un seul AnimationPlayer, idle seule.

Acceptation : tests — un seul AnimationPlayer par visuel, avec les 5 animations ; attack entre 0,7 et 1,2 s, pose
extrême à 0,4 s (±0,05) ; idle et run bouclables ; position de l'œil du cyclope stable à 10 cm près pendant
chaque animation ; test_visuals.gd toujours vert (dimensions, origine, zone_eye). verify.ps1 en 0.
```

### T16a — Modèles Blender : décors (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T16a (temps 2b) — Les 18 décors, puis remplacement des visuels provisoires.
Lire en plus : tools/assets/README.md, et chaque scène de visuals/props/ (dimensions à respecter).
Fichiers possédés : assets/models/props/**, tools/blender/props/**, visuals/props/**.
Modèles : tree, old_oak (deux fois plus gros, reconnaissable), rock, wheat, tall_grass, pebble_pile, iron_vein,
moon_mushroom (émissif), fishing_spot, baker_bench, kitchen, forge, stonecutter_bench, fusion_altar, market_stall,
grave, signpost, camp_tent. Budget : 500 triangles chacun.
Regroupe les fiches pour Codex par lots de 3 à 5 modèles proches (végétation, minéraux, établis, mobilier).
Acceptation : acceptation commune des tâches d'assets (PLAN, vague 2) ; les 18 scènes de visuals/props/ instancient
leur .glb ; tests/visuals/ vert ; verify.ps1 en 0.
```

### T16b — Modèles Blender : bâtiments (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T16b (temps 2b) — Les 6 bâtiments, puis remplacement des visuels provisoires.
Lire en plus : tools/assets/README.md, et chaque scène de visuals/buildings/.
Fichiers possédés : assets/models/buildings/**, tools/blender/buildings/**, visuals/buildings/**.
Modèles : house, tavern (enseigne), hotel (le plus haut), bakery (cheminée), smithy (ouvert sur un côté, pierre),
dock (ponton de bois). Toits de couleurs différentes par type : on doit reconnaître un bâtiment de loin. Budget :
3000 triangles chacun. Chaque bâtiment a un objet de collision simplifié suffixé -colonly (une ou deux boîtes).
Une fiche pour Codex par bâtiment.
Acceptation : acceptation commune ; la collision importée existe et n'est pas le maillage visuel ; les 6 scènes de
visuals/buildings/ instancient leur .glb ; tests/visuals/ vert ; verify.ps1 en 0.
```

### T16c — Modèles Blender : objets (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T16c (temps 2b) — Les 13 objets, puis remplacement des visuels provisoires.
Lire en plus : tools/assets/README.md, et chaque scène de visuals/items/.
Fichiers possédés : assets/models/items/**, tools/blender/items/**, visuals/items/**.
Modèles : book (30 cm, couverture marquée : c'est l'objet emblématique du jeu), pebble, sling_stone (bille de
pierre claire de 8 cm, bien ronde, distincte du caillou anguleux), sling (fronde : lanière de cuir en U de 40 cm,
poche au milieu, tenue en main pendant le tir), boulder (1,6 m), fireball
(sphère émissive), net (filet ouvert, plat), axe, fishing_rod, scythe, pickaxe, sword, torch (flamme émissive).
Budget : 300 triangles chacun. Les armes et outils se tiennent par l'origine (origine au milieu du manche).
D'autres systèmes instancient ces visuels (projectiles, livre lévitant, main du joueur) : origine, échelle et
orientation ne doivent pas changer.
Les armes et outils sont aussi tenus en main par le joueur (origine = point de prise, lame ou tête vers +Z Blender,
c'est-à-dire vers le haut quand le manche est vertical) : ne change pas l'orientation du visuel provisoire.
Acceptation : acceptation commune ; les 13 scènes de visuals/items/ instancient leur .glb ; tests/visuals/ vert ;
verify.ps1 en 0.
```

### T19a — Modèles Blender animés : monstres (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T19a — Les 5 monstres, modelés et animés, livrés en .glb. Tu ne touches pas à visuals/monsters/ (le
branchement est la tâche T25, au temps 2b).
Lire en plus : ARCHI §14.4 et §17.2 (en entier), tools/assets/README.md, les scènes de visuals/monsters/ (pour les
dimensions et la position de zone_eye), et tools/blender/lib/proof_dummy.py (exemple qui marche).
Fichiers possédés : assets/models/monsters/**, tools/blender/monsters/**.

Modèles (noms de fichiers : tree_monster, cyclops, wolf, stone_golem, wisp), un à la fois, du plus simple au plus
difficile (wisp, stone_golem, tree_monster, wolf, cyclops). Budget : 1500 triangles.
Pour chacun : une armature simple à liaison rigide (4 à 8 os), un seul maillage, une action par animation nommée
exactement idle, run, attack, et si le temps le permet hit et death ; 24 images par seconde ; idle et run
bouclables ; attack de 0,7 à 1,2 s avec l'impact à l'image 10.
Gestes attendus, simples mais logiques :
- wisp (0,5 m, flotte à 1 m) : idle = flottement et pulsation ; run = file penché vers l'avant ; attack = pulsation
  brusque ; death = rétrécit.
- stone_golem (2,5 m) : idle = léger balancement ; run = pas lourds, bras ballants ; attack = les deux bras levés
  puis abattus.
- tree_monster (3 m) : idle = branches qui ondulent ; run = se dandine sur ses racines ; attack = coup de branche
  latéral ; death = tombe comme un arbre.
- wolf (1 m au garrot) : idle = respiration, tête qui bouge ; run = galop à quatre pattes, pattes avant et arrière
  en opposition ; attack = bond court et morsure (tête en avant, mâchoire).
- cyclops (4 m) : idle = respiration ; run = grandes enjambées ; attack = un bras levé puis abattu vers le sol.
  LA TÊTE NE BOUGE PAS de plus de 10 cm dans aucune animation (sa zone de touche est fixe) ; un objet vide zone_eye
  au centre de l'œil, à la position de visuals/monsters/cyclops.tscn.
Une fiche pour Codex par monstre, avec les poses clés décrites os par os et image par image. Regarde trois rendus
par animation (début, milieu ou impact, fin) avant d'accepter.

Acceptation : pour chaque monstre, check_glb.ps1 -Animated en 0 (idle, run, attack aux noms exacts, durée de
attack, budget) ; rendus regardés et listés ; script versionné qui régénère le .glb ; dimensions à ±10 % du visuel
en primitives. Un monstre qui ne passe pas après trois essais est signalé (il gardera ses primitives animées).
verify.ps1 en 0.
```

### T19b — Modèles Blender animés : joueur et PNJ (Sonnet + Codex) — gabarit commun + gabarit assets
```
TÂCHE T19b (temps 2a) — Le joueur animé et les 6 PNJ au repos, livrés en .glb. Tu ne touches pas à
visuals/characters/ (le branchement est la tâche T25, au temps 2b).
Lire en plus : ARCHI §8.3, §13 et §17.2 (en entier), tools/assets/README.md, les scènes de visuals/characters/ (pour
les dimensions), et tools/blender/lib/proof_dummy.py (exemple qui marche).
Fichiers possédés : assets/models/characters/**, tools/blender/characters/**.

Corps de base, écrit UNE fois dans tools/blender/characters/base_body.py (module importé par les 7 scripts) :
1,8 m, budget 1500 triangles, un seul maillage, armature à liaison rigide avec les os root, body, head, arm_l,
arm_r, hand_r (enfant de arm_r, au bout du bras droit ; c'est là que le jeu accroche l'arme), leg_l, leg_r.
Le module fournit aussi la fonction qui pose l'action idle (respiration : 0 → 24, première = dernière pose).

Joueur (player.glb) — actions aux noms EXACTS, 24 images par seconde :
- idle 0 → 24 ; walk 0 → 16 (jambes et bras en opposition, léger rebond) ; sprint 0 → 12 (plus ample, buste penché) ;
  les trois : première = dernière pose.
- jump 0 → 6 : pose en l'air (jambes repliées, bras écartés), tenue.
- cast 0 → 12 : bras droit armé vers l'arrière à l'image 1, TENDU VERS L'AVANT à l'image 3, retour au repos à 12.
- attack 0 → 12 : bras droit levé à l'image 1, ABATTU VERS L'AVANT à l'image 3, buste qui accompagne, retour à 12.
- death 0 → 18 : bascule en arrière, couché au sol, pose tenue.
PNJ (npc_tavernkeeper : tablier, chope ; npc_villager : chapeau de paille ; npc_adventurer : cape, sac à dos ;
npc_smuggler : capuche, sombre ; npc_cook : toque ; npc_vendor : besace, couleurs vives) : même corps, un accessoire
(pesé sur l'os qui le porte) et une couleur dominante par rôle, UNE SEULE action idle. On doit distinguer les rôles
de loin. Le PNJ est teinté par le jeu : garde des matériaux clairs sur les vêtements.

Une fiche pour Codex pour le corps de base et le joueur (poses décrites os par os, image par image ; rappelle le
piège des axes locaux des os du README), puis une fiche pour le lot des 6 PNJ. Regarde trois rendus par animation
du joueur (début, geste, fin) et un rendu de trois quarts par PNJ avant d'accepter.

Acceptation : check_glb.ps1 assets\models\characters\player.glb -Require idle,walk,sprint,cast,attack en 0 (jump
et death présents si possible) ; cast et attack durent 0,5 s ; l'os hand_r existe et suit le bras ; pour chaque
PNJ : check_glb.ps1 ... -Require idle en 0 ; budgets tenus ; rendus regardés et listés ; scripts versionnés qui
régénèrent les 7 .glb. Un modèle qui ne passe pas après trois essais est signalé (il gardera ses primitives
animées). verify.ps1 en 0.
```

### T26 — Lecteur d'animation du joueur, arme en main, repos des PNJ (Sonnet)
```
TÂCHE T26 — Faire jouer au joueur ses animations chez tous les pairs, lui mettre son arme en main, faire respirer
les PNJ.
Lire en plus : ARCHI §8 (en entier, surtout §8.3), §10 (Equipment), §13, §14.4 (même principe côté monstres).
Lire aussi : systems/player/player.gd (T2), systems/book/book.gd (signal use_result), systems/combat/melee_attack.gd,
systems/npc/npc.gd.
Fichiers possédés : systems/player/** (repris de T2), systems/book/book.gd (une seule ligne : l'émission de
card_used dans _cl_use_result quand ok est vrai), systems/npc/npc.gd (repris de T8 : seulement la lecture de
idle), systems/combat/melee_attack.gd (seulement un appel ajouté dans request_attack), data/cards/*.tres (seulement
le champ held_visual de hache, epee_de_fer, faux, pioche, canne_a_peche, canne_a_peche_v2, torche),
tests/player_anim/**.
Tu ne modifies ni la structure de player.tscn, ni visuals/, ni aucune règle serveur, et tu n'ajoutes aucun RPC.

À faire :
- anim_state (déjà publié par OwnerSync) reçoit un setter qui joue l'animation du même nom sur l'AnimationPlayer du
  visuel (find_child("AnimationPlayer", true, false)), chez tous les pairs. Tu règles toi-même la boucle de idle,
  walk, sprint. jump absente → idle ; death absente → bascule du visuel par interpolation. Visuel sans
  AnimationPlayer ou sans animation obligatoire → un seul push_warning par joueur, aucun plantage.
- play_action(action, card_id) (propriétaire) : pose anim_state = action pendant ACTION_HOLD_S, pendant lesquels
  le déplacement ne l'écrase pas ; ensuite retour à l'état de déplacement. Redemandé pendant le délai : rejoue.
  Pour cast, pose aussi cast_card_id = card_id, vidé à la fin du geste. Ajoute cast_card_id aux propriétés
  publiées par OwnerSync (réplication sur changement), à côté de anim_state. Le serveur ne lit jamais cette valeur.
- cast : Book émet card_used(card_id) chez le propriétaire quand le serveur accepte une carte (ta ligne dans
  _cl_use_result) ; le joueur y répond par play_action(&"cast", card_id), sauf pour une carte d'équipement
  (l'équiper n'est pas un lancer). Refus → rien.
- attack : MeleeAttack.request_attack appelle play_action(&"attack") du joueur parent (une ligne, côté demandeur).
- Mort : à la réception du RPC de mort, le propriétaire pose death (les entrées sont déjà coupées) ; à la
  réapparition, idle.
- Arme en main : HandAnchor copie à chaque image la transformation globale du nœud hand_r du visuel (find_child) ;
  sans hand_r, un avertissement et HandAnchor reste où il est. Quand Equipment.weapon_card_id change (chez tous les
  pairs : compare la valeur à chaque image, ne modifie pas equipment.gd), remplace l'enfant de HandAnchor par une
  instance de Db.card(id).held_visual ; champ vide ou aucune arme → rien.
- Objet tenu pendant un lancer (règle générale, aucun identifiant de carte dans le code) : chez tous les pairs,
  tant que cast_card_id désigne une carte qui a un held_visual, HandAnchor montre cet objet à la place de l'arme
  équipée ; quand cast_card_id se vide, l'arme équipée revient. Carte inconnue ou sans held_visual → l'arme reste.
- data/cards : held_visual = la scène de visuals/items/ correspondante (axe, sword, scythe, pickaxe, fishing_rod
  pour les deux cannes, torch).
- PNJ (npc.gd) : après la pose du visuel, s'il contient un AnimationPlayer avec idle, la jouer en boucle avec un
  décalage de départ aléatoire ; sinon ne rien faire, sans avertissement.
- Tes tests utilisent un visuel d'essai construit en code (AnimationPlayer + hand_r) : les visuels animés arrivent
  par une autre tâche (T24).

Acceptation : tests — changer anim_state joue l'animation, y compris sur un joueur non local ; play_action tient
ACTION_HOLD_S puis rend la main au déplacement ; carte acceptée → cast, cast_card_id posé puis vidé ; carte
refusée ou carte d'équipement → pas de cast ; lancer d'une carte d'essai à held_visual → son objet sous HandAnchor
à la place de l'arme, puis retour de l'arme, aussi sur un joueur non local dont on change cast_card_id ;
request_attack → attack ; mort → death, réapparition → idle ; arme équipée → une instance de held_visual sous
HandAnchor, changée ou retirée quand weapon_card_id change ; HandAnchor suit hand_r ; visuel sans AnimationPlayer
ou sans hand_r → un avertissement, pas d'erreur ; les 7 cartes d'arme ont un held_visual qui se charge ; PNJ avec
idle → en lecture, en boucle ; PNJ sans animation → immobile ; tests/player/, tests/book/, tests/combat/ et
tests/npc/ existants toujours verts. verify.ps1 en 0.
```

### T17 — Tests de bout en bout (Sonnet)
```
TÂCHE T17 — Scénarios de bout en bout en solo headless, avec les vrais systèmes et le vrai contenu.
Lire en plus : ARCHI §6, §8.2, §9, §11, §12, §14, §18. Lire en entier : docs/CARDS.md.
Fichiers possédés : tests/e2e/**.

À faire : un fichier de test par scénario, plus un petit module d'aide (démarrer une session solo, attendre le
joueur local, donner une carte, poser une entité, avancer le temps).
(a) Nouveau joueur : possède caillou ×10, rocher ×3, jenny ×20, livre fermé, PV pleins ; un caillou lancé retire un
    exemplaire de la pile.
(b) Cyclope : caillou sur le corps → aucun dégât ; caillou dans l'œil → mort.
(c) Chaîne blé → farine → pain : récolte, fabrication à l'établi avec la meule, cuisson, usage du pain qui soigne et
    disparaît.
(d) Quête des 5 goujons : dialogue qui la donne, 5 pêches avec la canne équipée, carte canne_a_peche_v2 reçue,
    quête terminée.
(e) Hache : activée livre ouvert → équipée ; livre fermé → attaque de mêlée ; monstre-arbre tué → rondelles ; même
    monstre tué au rocher → aucune rondelle.
(f) Refus : usage d'une carte livre fermé, usage d'une carte non possédée, interaction hors de portée.
(g) Feu follet : de jour le cimetière est vide ; de nuit un feu follet apparaît ; caillou → rien ; filet → carte.
(h) Carte ultime : avec les trois trophées, fusion refusée de jour à l'autel, réussie de nuit.
(i) Carte au trésor : refusée (non consommée) hors du Vieux Chêne ; au Vieux Chêne → ceinture + Jenny ; une
    seconde carte y est refusée.
(j) Mort : choix cimetière → cimetière de la dernière ville à 50 % PV ; après un repos payé, choix taverne → PV
    pleins ; aucune carte perdue.
(k) Traçabilité des 46 cartes : un scénario par voie d'obtention de CARDS §2 (achat, recette, fusion, butin,
    quête cachée, quête de PNJ, déclencheur contextuel) qui obtient chaque carte par sa voie prévue ; la liste
    des 46 identifiants est écrite dans le test, et le test échoue si une carte n'a été obtenue par aucun scénario.
(m) Livre complet : un joueur obtient les 20 cartes numérotées et les détient ensemble → progression 20 / 20,
    book_completed émis une fois ; consommer ensuite une carte de page fait reculer le compteur sans réémettre
    l'événement ; vérifie aussi qu'une fusion prend le doublon et laisse la page remplie.
(n) Ciblage : cyclope sélectionné (Tab) + caillou → 0 dégât, il vit ; cible abandonnée + caillou visé à la main
    dans l'œil → mort. Monstre-arbre sélectionné + caillou → touché au corps sans viser.
(o) Boule de feu : fusion à l'autel → 3 cartes ; lancée sur un loup entouré de deux autres → 18 au premier, 8
    aux deux autres ; lancée au pied d'un cyclope → il vit.
(p) Barre rapide : nouveau joueur → caillou et rocher en favoris 1 et 2 ; use_slot(0) lance un caillou ; pile
    épuisée → favori conservé ; caillou ramassé → de nouveau lançable.
(l) Économie : avec la dotation de départ, on peut acheter la faux, vendre du blé, puis acheter la hache.

Les scénarios qui dépendent de systèmes pas encore fusionnés (monstres, récolte, artisanat) doivent s'ignorer
proprement avec un message « en attente de <système> » tant que le système est vide, sans échouer ni passer à
tort ; l'orchestrateur les activera à la porte de vague.
Un scénario ne doit pas dépendre de l'ordre d'exécution ni laisser d'état derrière lui.

Acceptation : (a) et (f) verts tout de suite ; les autres verts ou explicitement en attente ; chaque scénario
s'exécute en moins de 20 s. verify.ps1 en 0.
```

---

## Vague 2, temps 2b — branchement (T16a, T16b, T16c sont plus haut ; les revues R1 à R3 et T18 sont décrites dans PLAN.md)

### T25 — Branchement des modèles animés : monstres, joueur, PNJ (Sonnet) — gabarit commun
```
TÂCHE T25 (temps 2b) — Remplacer les primitives animées des monstres, du joueur et des PNJ par les modèles animés
de T19a et T19b.
Lire en plus : ARCHI §8.3, §13, §14.4, §17 (en entier), tools/assets/README.md, systems/monsters/monster.gd et
systems/player/player.gd (comment l'animation est jouée et comment hand_r est suivi).
Fichiers possédés : visuals/monsters/**, visuals/characters/**, tests/visuals/test_monster_anims.gd,
tests/visuals/test_character_anims.gd.

À faire, visuel par visuel :
- Lance d'abord le contrôle du .glb : monstres « check_glb.ps1 assets\models\monsters\<nom>.glb -Animated » ;
  joueur « -Require idle,walk,sprint,cast,attack » ; PNJ « -Require idle ». S'il échoue, le visuel garde ses
  primitives animées : signale-le et passe au suivant.
- Dans la scène de visuals/ : remplace le nœud Model par l'instance du .glb (nommée Model), retire l'AnimationPlayer
  provisoire et la bibliothèque .tres devenue inutile. Il ne doit rester qu'un seul AnimationPlayer, celui du
  modèle. Racine Node3D sans script ; origine au sol ; avant gameplay = −Z (demi-tour du modèle si nécessaire).
- Cyclope : zone_eye reste un Marker3D enfant direct de la racine, placé au centre de l'œil du nouveau modèle ;
  vérifie que la zone de touche du monstre (systems/monsters/cyclope/) tombe toujours sur l'œil — si elle doit
  bouger, signale-le dans RISQUES, ne modifie pas systems/.
- Joueur : ajoute sous le Skeleton3D du modèle un BoneAttachment3D nommé hand_r, attaché à l'os hand_r (active
  « Editable Children » sur l'instance, ou crée le nœud avec un chemin de squelette externe). Vérifie qu'une arme
  posée dessus est tenue dans le bon sens ; sinon corrige par la rotation du BoneAttachment3D, pas dans systems/.
- Adapte les deux fichiers de tests pour qu'ils vérifient le contrat sur les deux sortes de visuels (animation de
  Model ou squelette importé) sans rien affaiblir : noms, durées, instant du geste, œil du cyclope stable, hand_r
  qui bouge pendant attack.

Acceptation : test_monster_anims, test_character_anims et test_visuals verts ; tests/monsters/, tests/player_anim/
et les scénarios de combat de tests/e2e/ toujours verts (cyclope tué par un caillou visé à la main dans l'œil) ; si
un affichage est disponible, une capture de chaque monstre (repos, course, attaque), du joueur (marche, lancer,
coup avec une arme en main) et d'un PNJ. verify.ps1 en 0.
```
