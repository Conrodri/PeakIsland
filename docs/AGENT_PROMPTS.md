# PeakIsland — Prompts d'agents

Mode d'emploi pour l'orchestrateur : chaque prompt de tâche = **gabarit commun** (ci-dessous, à coller tel quel) + **bloc de tâche**. Lancer toutes les tâches d'une vague dans un seul message, avec `isolation: "worktree"` pour les agents de code. Les renvois « ARCHI §n » désignent `docs/ARCHITECTURE.md`, « CARDS §n » désignent `docs/CARDS.md` (catalogue des 45 cartes et contenu du monde).

---

## Gabarit commun (à placer en tête de chaque prompt)

```
Tu travailles sur PeakIsland, un jeu 3D multijoueur Godot 4.7.2 en GDScript typé : une île, des villes, des PNJ, et un
livre de cartes qui est le seul inventaire du joueur (façon Greed Island). Le serveur décide de tout ; le contenu est
décrit par des fichiers de données (.tres), pas par du code. But du jeu : remplir les pages numérotées du livre. Le catalogue du contenu (45 cartes, PNJ, monstres,
lieux) est docs/CARDS.md : ses identifiants se reprennent à la lettre.

Dépôt : C:\Users\const\Documents\PeakIsland (tu es dans un worktree git de ce dépôt).
Godot : C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe (hors PATH ; le premier
« .exe » est un dossier). Windows 11, PowerShell.

AVANT DE CODER
1. Lis docs/ARCHITECTURE.md : les sections 1, 7, 18, 19, 20 en entier, plus celles indiquées dans ta tâche.
   Les signatures, signaux, noms de classes et chemins qui y figurent sont des contrats.
2. Lance une fois : & "C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --headless --path . --import
   (le dossier .godot/ n'existe pas dans un worktree neuf).
3. Lis les fichiers squelettes de ton périmètre : ils existent déjà, avec les bonnes signatures et des corps vides.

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

## Vague 1 (12 prompts — chacun précédé du gabarit commun)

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

Acceptation : tests — les données d'essai valides se chargent et validate() est vide ; un jeu d'essai fautif
(doublon, référence morte, carte incohérente) produit un message par faute ; accès à un id inconnu → null.
verify.ps1 en 0.
```

### T5 — Livre, équipement, effets de cartes (Opus)
```
TÂCHE T5 — Logique serveur du livre (seul inventaire), de l'équipement et des effets de cartes.
Lire en plus : ARCHI §5.1, §6 (catalogue), §7.2, §7.4, §9 (en entier, surtout §9.3), §10, §11 (DamageInfo, Projectile).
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
  les actions, émet dialogue_choice. Events.ui_blocking_changed pendant le dialogue ; Échap ferme.
- Invite « E — <texte> » dans le HUD.

Acceptation : tests — interaction hors de portée refusée par le serveur ; à portée, interact_server appelé une
seule fois ; set_state émet state_changed et la valeur est relue ; id_for identique pour deux nœuds de même chemin ;
choix de dialogue à condition fausse → actions non exécutées ; choix valide → actions exécutées et événement émis.
verify.ps1 en 0.
```

### T9 — Interface du livre, visuel lévitant, HUD (Opus)
```
TÂCHE T9 — Expérience du livre (visuel 3D et interface) et HUD.
Lire en plus : ARCHI §4.1 (signaux d'interface), §4.6 (get_local_log), §5.1 (CardDef), §8.1 (entrées), §8.2 (mort),
§9 (en entier), §10, §11 (Health).
Fichiers possédés : ui/book/**, ui/hud/** (sauf interact_prompt.*), ui/quest_log/**, systems/book/book_visual.*,
ui/theme.tres.
(book.gd n'est pas à toi : tu l'utilises par son contrat.)

À faire :
- BookVisual : à l'ouverture, le livre se matérialise devant le torse (échelle 0 → 1 en 0,35 s, léger éclat) et
  lévite (oscillation ±3 cm, légère rotation) ; à la fermeture, effet inverse puis masquage. Visible chez tous les
  joueurs (écoute Book.open_changed). Visuel = instance de visuals/items/book.tscn. Aucune règle de jeu ici.
- Entrées du joueur local : book_toggle et Échap (demande d'ouverture / fermeture), molette et touches 1 à 9
  (sélection), clic gauche livre ouvert → Book.request_use avec Player.get_aim().
- Collection (ARCHI §9.3 et §9.2) : grille des pages numérotées (remplie = carte visible ; vide = numéro seul,
  sans nom), compteur « x / N » et emplacements libres restants toujours visibles livre ouvert, avertissement
  quand l'usage de la carte sélectionnée viderait sa page, possibilité de jeter une carte (request_discard, avec
  confirmation). Écran de victoire sur Events.book_completed_local : sobre, on peut continuer à jouer.
- Interface du livre : visible livre ouvert, sans capturer la souris. Bandeau de cartes en bas, carte sélectionnée
  agrandie avec description ; quantité, charges restantes, temps restant, recharge en cours, badge « équipée ».
  Une carte se dessine à partir de CardDef seule (numéro, nom, rang, couleur selon use_mode) ; icône facultative.
  Message bref quand use_result échoue (texte français par raison).
- HUD : réticule, barre de vie, messages (Events.toast, Events.card_obtained_local), journal des quêtes visibles,
  petit indicateur jour/nuit (Game.time_of_day).
- Écran de mort (ui/hud/death_screen) : sur Events.death_screen_requested, deux choix — « Taverne de <ville> »
  (grisé avec explication si indisponible) et « Cimetière de <ville> » — avec ce que chacun implique (PV), et un
  compte à rebours ; le choix appelle Player.request_respawn.
- Modes de carte lisibles d'un coup d'œil : consommable (quantité), durée (temps restant), définitive (symbole ∞).
- Tout se reconstruit sur signaux (Book.changed, selection_changed, Equipment.changed, Health.hp_changed) ; pas
  d'interrogation à chaque image. Fonctionne à 1280 × 720 et 1920 × 1080.

Conçois d'abord (hiérarchie visuelle, lisibilité en combat, état vide), puis implémente. Le livre de Greed Island
est la signature du jeu : son apparition doit être nette et agréable.

Acceptation : démarrage headless sans erreur ; tests — open_changed(true) rend BookVisual visible, false le masque
après l'animation ; avec un Book d'essai de 3 piles, le bandeau contient 3 cartes ; progress_changed(3, 20) affiche « 3 / 20 » ; une page vide n'affiche pas de nom ; la sélection suit
selection_changed. Si un affichage est disponible, joins une capture. verify.ps1 en 0.
```

### T10 — Cartes, recettes et monstres en données (Sonnet)
```
TÂCHE T10 — Transcrire en fichiers .tres les 45 cartes, toutes les recettes et les 5 monstres du catalogue.
Lire en plus : ARCHI §5 (en entier, surtout §5.1, §5.5, §5.6 et §5.8 pour le format), §6.1, §11 (tags).
Lire en entier : docs/CARDS.md. C'est la source de vérité : tu n'inventes rien, tu ne renommes rien.
Fichiers possédés : data/cards/**, data/recipes/**, data/monsters/**, tests/content/cards/**.

À faire (un fichier par définition, nommé <id>.tres) :
- Les 45 cartes de CARDS §2. Champ number : le numéro de page de CARDS §2.7 pour les 20 cartes numérotées (0 à
  19), -1 pour les 25 autres (la colonne « N° » de CARDS §2 n'est que l'ordre du catalogue). Mode exact : consommable (charges = 1, stack_max de la colonne
  Mode), durée (lifetime_s), définitive (charges = 0, lifetime_s = 0), matériau (use_mode NONE). Tags, emplacement,
  WeaponDef, stat_mods, effets et recharges selon le tableau. Rang selon la colonne Rareté. Description courte en
  français, qui donne envie sans dévoiler les conditions cachées.
- Cartes à condition d'usage : carte_au_tresor (ContextCondition area = vieux_chene, et QuestStateCondition
  « qh_tresor n'est pas terminée ») ; elle n'a pas d'effet (carte-clé).
- Recettes de CARDS §5.5 : artisanat (baker_bench, kitchen, forge, stonecutter), fusions masquées (festin_royal à
  kitchen ; amulette_du_cyclope à fusion_altar avec ContextCondition NIGHT), achats et ventes de chaque magasin
  (une recette par article et par sens), aux prix de CARDS §4.
- Monstres de CARDS §5.3 : règles de dégâts, butin conditionnel (tags axe, pickaxe, net ; zone eye) et butin en
  Jenny (count_min / count_max). scene_path = res://systems/monsters/<id>/<id>.tscn (ces scènes arrivent en vague 2).
- Les quêtes, PNJ et dialogues ne sont pas à toi (T10b) ; ne crée rien dans leurs dossiers.

En cas de doute sur la syntaxe .tres, génère les fichiers avec un script GDScript temporaire (ResourceSaver.save)
que tu ne versionnes pas. Chaque fichier doit être chargé pour de bon.

Acceptation : tests — 45 cartes, id égal au nom de fichier, type correct ; exactement 20 cartes numérotées, pages
0 à 19 uniques et conformes à CARDS §2.7, aucune à durée ; 25 cartes à number = -1 ; les 7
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
appartient à la liste des 45 (liste écrite dans le test). verify.ps1 en 0.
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

Acceptation : tests — chaque scène de la liste se charge, a une racine Node3D sans script, contient au moins un
maillage, et sa boîte englobante tient dans les dimensions prévues avec le bas à y ≈ 0 ; zone_eye existe sur le
cyclope. verify.ps1 en 0.
```

---

## Vague 2 (6 prompts — chacun précédé du gabarit commun)

Pour cette vague, ajouter au gabarit : « Les systèmes de la vague 1 sont fusionnés et fonctionnels : utilise les vrais systèmes et le vrai contenu de data/ dans tes tests. »

### T12 — Monstres (Sonnet)
```
TÂCHE T12 — Monstres : base, IA serveur, apparition (dont nocturne), butin conditionnel, les 5 monstres du catalogue.
Lire en plus : ARCHI §4.4 (spawn_entity, is_night), §5.6, §6, §11, §14. CARDS §3.3 et §5.3.
Fichiers possédés : systems/monsters/**, tests/monsters/**.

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
  de Jenny toujours visible, bouton d'action, Events.ui_blocking_changed, Échap ferme. Sert aussi pour les
  magasins ouverts par Game.open_trade.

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

Acceptation : tests — aller-retour complet identique (livre avec charges et expirations, pages numérotées et completed, équipement, quêtes en
cours et terminées, position, rest_site, last_town, état du monde, heure du jour) ; id de carte inconnu écarté avec avertissement
et le reste chargé ; fichier corrompu renommé .broken ; aucun fichier temporaire restant. verify.ps1 en 0.
```

### T16 — Modèles Blender, lot 1 (Sonnet + Blender)
```
TÂCHE T16 — Modèles low-poly des décors, bâtiments et objets, puis remplacement des visuels provisoires.
Tu es le seul agent à utiliser Blender pendant cette vague (outils mcp__blender__*).
Lire en plus : ARCHI §17 (en entier).
Fichiers possédés : assets/models/props/**, assets/models/buildings/**, assets/models/items/**, tools/blender/**,
visuals/props/**, visuals/buildings/**, visuals/items/**.

À faire :
- Inspecte d'abord la scène Blender ouverte ; travaille dans une collection neuve par modèle ; ne détruis rien
  d'existant.
- Un modèle par scène de visuals/props, visuals/buildings et visuals/items, aux mêmes dimensions que le provisoire.
  Style low-poly, couleurs plates (matériaux mat_<couleur>), une palette commune cohérente, silhouettes nettes.
  Budgets : décor ≤ 500 triangles, bâtiment ≤ 3000.
- Conventions : mètres, transformations appliquées, origine au sol, avant vers −Y Blender. Bâtiments : objet de
  collision simplifié suffixé -colonly.
- Export .glb vers assets/models/<catégorie>/<nom>.glb ; script de génération conservé dans
  tools/blender/lot1_<nom>.py.
- Dans chaque scène de visuals/, remplace les primitives par l'instance du .glb (racine Node3D, origine et
  orientation inchangées, demi-tour si nécessaire).
- Fais un rendu de contrôle de chaque modèle et regarde-le avant d'exporter.

Acceptation : import Godot sans erreur ; nombre de triangles de chaque modèle rapporté et dans le budget ; les tests
de tests/visuals/ passent toujours ; rendus de contrôle listés dans le rapport. verify.ps1 en 0.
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
(k) Traçabilité des 45 cartes : un scénario par voie d'obtention de CARDS §2 (achat, recette, fusion, butin,
    quête cachée, quête de PNJ, déclencheur contextuel) qui obtient chaque carte par sa voie prévue ; la liste
    des 45 identifiants est écrite dans le test, et le test échoue si une carte n'a été obtenue par aucun scénario.
(m) Livre complet : un joueur obtient les 20 cartes numérotées et les détient ensemble → progression 20 / 20,
    book_completed émis une fois ; consommer ensuite une carte de page fait reculer le compteur sans réémettre
    l'événement ; vérifie aussi qu'une fusion prend le doublon et laisse la page remplie.
(l) Économie : avec la dotation de départ, on peut acheter la faux, vendre du blé, puis acheter la hache.

Les scénarios qui dépendent de systèmes pas encore fusionnés (monstres, récolte, artisanat) doivent s'ignorer
proprement avec un message « en attente de <système> » tant que le système est vide, sans échouer ni passer à
tort ; l'orchestrateur les activera à la porte de vague.
Un scénario ne doit pas dépendre de l'ordre d'exécution ni laisser d'état derrière lui.

Acceptation : (a) et (f) verts tout de suite ; les autres verts ou explicitement en attente ; chaque scénario
s'exécute en moins de 20 s. verify.ps1 en 0.
```
