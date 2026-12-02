# PeakIsland — Architecture technique

Référence unique pour tous les agents. Les sections sont numérotées et stables : les prompts y renvoient (« ARCHI §7 »).
Toute signature, tout nom de classe, de signal ou de chemin écrit ici est un **contrat**. On ne le change pas sans le signaler à l'orchestrateur (voir §20).

---

## 1. Principes directeurs

1. **Le contenu est de la donnée.** Ajouter une carte, un PNJ, une quête, une recette, un monstre ou une ville = ajouter un fichier `.tres` ou `.tscn`, pas du code. Le code ne connaît aucun identifiant de contenu (`&"caillou"` n'apparaît jamais dans un `.gd`, sauf dans les tests).
2. **Le serveur décide, le client affiche.** Toute règle de jeu (cartes, dégâts, butin, quêtes, artisanat) s'exécute sur le serveur. Le client envoie des *demandes*.
3. **Un seul chemin de code.** Solo, hôte et serveur dédié exécutent le même code : en solo le joueur est « le serveur » (pair 1).
4. **Les systèmes se parlent par contrats et par bus d'événements**, jamais en allant chercher les nœuds internes d'un autre système.
5. **Simple d'abord.** Pas de prédiction réseau, pas d'ECS, pas de greffon tiers. Primitives géométriques d'abord, modèles Blender ensuite, sans toucher au gameplay.

---

## 2. Décisions techniques

| Sujet | Décision | Raison |
|---|---|---|
| Moteur | Godot **4.7.2 stable**, binaire standard (non .NET) | C'est le binaire installé ; il ne sait pas exécuter du C#. |
| Langage | **GDScript typé** partout | Validation headless immédiate, pas de compilation, itération rapide pour des agents parallèles. Les performances suffisent (la génération de terrain passe par `WorkerThreadPool`). |
| Rendu | Forward+ | Cible PC. |
| Physique | Jolt (`physics/3d/physics_engine="Jolt Physics"`) | Plus stable pour corps rigides (rocher) et `HeightMapShape3D`. |
| Réseau | `MultiplayerAPI` haut niveau + `ENetMultiplayerPeer`, serveur autoritaire | Intégré, suffisant pour ≤ 16 joueurs. |
| Modes | Solo (pair hors-ligne, id 1), hôte-joueur, serveur dédié (`--server`) | Même code partout. |
| Mouvement joueur | Autorité **client** sur son propre déplacement, tout le reste autorité serveur | Jeu coopératif PvE : la prédiction/réconciliation serait de la sur-ingénierie. Point d'extension prévu (§7). |
| Terrain | Heightmap procédurale déterministe (graine + `FastNoiseLite`), découpée en chunks de 64 m générés à l'exécution | Aucun greffon, aucune donnée lourde à versionner, extensible à d'autres biomes. |
| Données | `Resource` `.tres` indexées par identifiant (`StringName`) dans l'autoload `Db` | Références croisées par identifiant : pas de cycles de chargement, fichiers simples à écrire à la main. |
| Tests | Lanceur maison minimal en scène headless (`tests/test_runner.tscn`) | Aucune dépendance (pas de GUT). |
| Sauvegarde | JSON côté serveur dans `user://` | Lisible, versionnable, suffisant. |

Échelle du monde : marche 5 m/s, sprint 8 m/s. Deux minutes de marche ≈ **600 m** entre deux villes. Le premier biome fait 1024 × 1024 m (16 × 16 chunks).

---

## 3. Arborescence

Chaque dossier a un seul propriétaire par vague (voir PLAN.md). `res://` = `C:\Users\const\Documents\PeakIsland\`.

```
project.godot                 # T0 seul. Autoloads, entrées, couches physiques.
main.tscn / main.gd           # Démarrage : menu, ou serveur dédié si --server
core/
  autoload/                   # events.gd db.gd net.gd game.gd world_state.gd quests.gd save.gd settings.gd
  defs/                       # Classes Resource (schémas de données) — gelées après T0
    conditions/  actions/     # Sous-classes de Condition et Action
  types/                      # layers.gd card_stack.gd damage_info.gd effect_context.gd cmd_line.gd user_file.gd anim_setup.gd
systems/
  player/                     # player.tscn player.gd camera_rig.gd
  book/                       # book.gd book_visual.tscn book_visual.gd
  equipment/                  # equipment.gd
  cards/effects/              # Sous-classes de CardEffect
  combat/                     # health.gd hurtbox.gd melee_attack.gd projectiles/ (projectile.gd falling_hazard.gd pebble.tscn boulder.tscn fireball.tscn)
  targeting/                  # target_selector.gd (ciblage local, §11.1)
  vfx/                        # effets visuels locaux des sorts et projectiles (§11.2)
  interaction/                # interactable.gd interactor.gd
  npc/                        # npc.tscn npc.gd
  quests/                     # logique interne du moteur de quêtes
  weather/                    # weather.gd (calcul pur) weather_sample.gd ; fx/ (weather_fx.tscn : ciel, pluie, éclairs) — §15.1
  gathering/                  # gather_node.tscn gather_node.gd
  crafting/                   # crafter.gd craft_station.tscn craft_station.gd
  monsters/                   # monster.gd monster_spawner.gd monster_base.tscn + scènes par monstre
  world/                      # world.tscn world.gd world_gen.gd chunk_streamer.gd area_tag.gd terrain_chunk.gd
  save/                       # sérialisation interne
ui/
  menu/  hud/  book/  dialogue/  trade/  quest_log/  options/ (menu Options en onglets)  pause/ (menu pause en jeu)
  map/ (mini-carte, grande carte, image MapData)
visuals/                      # Scènes d'habillage (voir §17) : characters/ monsters/ props/ buildings/ items/ ; shaders/ (vent, §17.4)
assets/
  models/                     # .glb exportés de Blender
  textures/  audio/
world/
  sites/                      # Scènes de villes et de lieux (town_*.tscn, camp_*.tscn)
    parts/                    # Sous-scènes instanciées dans un site (blemont_tutorial.tscn : tuteur + pantin)
data/
  cards/ npcs/ dialogues/ quests/ recipes/ monsters/ world/
tests/                        # test_runner.tscn test_case.gd test_logger.gd + un sous-dossier par système (contracts/ : T0)
tools/                        # verify.ps1 ; tools/blender/ (lib/ + un dossier par catégorie) ; tools/assets/ (construction et contrôle des .glb, §17)
.verify/                      # journaux de verify.ps1 (non versionné)
docs/
```

---

## 4. Autoloads

Déclarés dans cet ordre dans `project.godot`. Tous existent dès T0 (corps vides), chacun est ensuite rempli par une seule tâche.

| Nom | Fichier | Rôle |
|---|---|---|
| `Events` | `core/autoload/events.gd` | Bus d'événements (§6). Aucune logique. |
| `Db` | `core/autoload/db.gd` | Charge et indexe toutes les Resources de `res://data/`. |
| `Net` | `core/autoload/net.gd` | Session : solo / héberger / rejoindre / quitter. |
| `Game` | `core/autoload/game.gd` | Registre des joueurs, apparition d'entités répliquées, accès au monde. |
| `WorldState` | `core/autoload/world_state.gd` | Registre et état persistant des objets du monde (blé récolté, etc.). |
| `Quests` | `core/autoload/quests.gd` | Moteur de quêtes (visibles et cachées), côté serveur. |
| `Save` | `core/autoload/save.gd` | Persistance. |
| `Settings` | `core/autoload/settings.gd` | Réglages locaux du client : touches, graphismes, son, contrôles (§4.8). |

### 4.1 `Events`
```gdscript
extends Node
# --- Flux gameplay : SERVEUR uniquement (voir catalogue §6) ---
signal game_event(event: StringName, peer_id: int, payload: Dictionary)
func emit_game(event: StringName, peer_id: int, payload: Dictionary = {}) -> void

# --- Signaux locaux d'interface : CLIENT uniquement ---
signal toast(text: String)
signal interact_target_changed(target: Interactable)          # null = plus de cible
signal dialogue_open_requested(npc: NPC, dialogue: DialogueDef)
signal dialogue_closed
signal trade_open_requested(station_id: StringName, station_net_id: StringName)
signal ui_blocking_changed(blocking: bool)                    # vrai = curseur libre, entrées gameplay coupées ; agrégat de set_ui_blocking
signal card_obtained_local(card_id: StringName, count: int)
signal quest_log_changed
signal death_screen_requested(options: Dictionary)           # voir §8.2
signal death_screen_closed                                   # réapparition reçue : l'écran de mort se ferme (§8.2)
signal respawn_refused(text: String)                         # T20 : demande de réapparition refusée ou différée (§8.2)
signal book_completed_local                                  # le joueur local vient de compléter son livre (§9.3)
signal target_changed(target: Node3D)                        # cible du joueur local (§11.1) ; null = plus de cible
signal ui_close_requested                                    # Échap : tout panneau à curseur libre ouvert se ferme (§8.1)
signal options_open_requested                                # ouvrir le menu Options
# --- Blocage du curseur par source (ajout G1) : CLIENT ---
func set_ui_blocking(source: StringName, blocking: bool) -> void   # un panneau s'ouvre / se ferme ; idempotent
func is_ui_blocking() -> bool                                  # vrai tant qu'au moins une source bloque
func clear_ui_blocking() -> void                               # fin de session (main.gd), lanceur de tests
```
Blocage du curseur : chaque panneau à curseur libre appelle `Events.set_ui_blocking(<sa source>, vrai/faux)` (`&"book_ui"`, `&"dialogue"`, `&"trade"`, `&"options"`, `&"pause"`, `&"map"`, `&"death_screen"`) ; **personne n'émet `ui_blocking_changed` directement**. Le signal porte l'agrégat et n'est émis que quand il change : deux panneaux empilés, fermer le premier ne débloque pas. Les consommateurs (`CameraRig` : souris capturée ou libre ; `Player` : déplacement ; `Interactor`, `TargetSelector`, `hud.gd`) lisent `is_ui_blocking()` à leur création puis suivent le signal.

### 4.2 `Db`
```gdscript
extends Node
func card(id: StringName) -> CardDef            # null + push_error si inconnu
func npc(id: StringName) -> NPCDef
func dialogue(id: StringName) -> DialogueDef
func quest(id: StringName) -> QuestDef
func recipe(id: StringName) -> RecipeDef
func monster(id: StringName) -> MonsterDef
func world() -> WorldDef                        # res://data/world/island.tres
func all_cards() -> Array[CardDef]
func numbered_cards() -> Array[CardDef]         # cartes à page réservée, triées par numéro
func all_quests() -> Array[QuestDef]
func recipes_for(station: StringName) -> Array[RecipeDef]
func card_names_for_tag(tag: StringName) -> String   # « Canne à pêche ou Canne à pêche v2 » (cartes portant le tag), le tag lui-même si aucune ; textes d'outil exigé (GatherNode, TradeUI) (T20)
func validate() -> Array[String]                # incohérences (id manquant, doublon, référence morte) ; voir « Validation » ci-dessous
const STATS, RANKS, QUEST_STATES, EVENTS, CATEGORIES, FILTER_REFS   # catalogues contrôlés par validate (T20)
# TESTS : surcouche prioritaire sur les données chargées (ajout T0)
func register_test_def(def: Resource) -> void   # CardDef, NPCDef, DialogueDef, QuestDef, RecipeDef, MonsterDef par id ; WorldDef remplace world()
func clear_test_defs() -> void                  # vide la surcouche ; appelé par le lanceur après chaque test
```
**Validation (T20).** `Db._ready` appelle `validate()` après le chargement et fait un `push_error` par message : un contenu incohérent se voit dès le démarrage (et fait échouer `verify.ps1`). `validate()` contrôle, en plus des références vives (cartes, quêtes, PNJ, dialogues, scènes) :
- monde : météo (`WorldDef.weather`, bornes en §15.1), `currency_card` non vide et existante (défaut `&""`, plus de `&"jenny"` implicite), `spawn_site` existant, ids de site uniques, dossier de type de `res://data/` absent (« dossier de données absent »), monde absent ;
- cartes : `rank` ∈ `Db.RANKS` (H F D B S), clés de `stat_mods` ∈ `Db.STATS` (`move_speed`, `armor`, `max_hp`, `melee_damage` : celles que lit `get_stat`) et valeurs numériques ; chaque effet par `CardEffect.validate()` et `granted_cards()` (voir §5.1) ; ajouter une stat = l'ajouter à `Db.STATS` et lire `get_stat` quelque part ;
- conditions : `ContextCondition.weather` vide ou ∈ `Weather.STATES`, `ContextCondition.site` ∈ sites du monde, `ContextCondition.area` ∈ `AreaTag.area_id` des scènes de sites (lues dans l'état des `PackedScene`, sous-scènes comprises, sans instancier), `QuestStateCondition.state` ∈ `Db.QUEST_STATES`, `EquippedTagCondition.tag` non vide ;
- actions : `OpenTradeAction.station_id` non vide **et ayant des recettes**, et seulement dans un choix de dialogue (jamais en récompense de quête : le magasin est le PNJ du dialogue) ;
- objectifs de quête : `count ≥ 1`, filtres non vides, et les clés de `Db.FILTER_REFS` (`card_id`, `quest_id`, `monster_id`, `npc_id`, `recipe_id`, `site_id`, `area_id`, `site`, `area`) visent un contenu existant ; événement ∈ `Db.EVENTS`.
Le contenu des scènes `world/sites/**` (sous-scènes comprises) est contrôlé par `tests/content/sites/test_sites_data.gd` : `NPC.npc_id`, `MonsterSpawner.monster_id`, `CraftStation.station` (avec recettes), `GatherNode.kind` / `required_tool_tag`, `AreaTag.area_id`, et chaque filtre `kind` d'une quête `gathered` a son `GatherNode`.

Surcouche de tests (T0) : les tests construisent leurs définitions en code et les enregistrent par `Db.register_test_def` ; tous les accesseurs (y compris `all_cards`, `numbered_cards`, `recipes_for`, `CardStack.def()`) les voient en priorité. T0 livre l'index en mémoire, les accesseurs et cette surcouche ; T4 ajoute le chargement disque (`_load_all`) et `validate()` sans changer ce comportement.

Chargement : parcours récursif de `res://data/<type>/`, un `.tres` par définition, indexé par son champ `id`. En build exporté les fichiers portent le suffixe `.remap` : le retirer avant `load()`. Un doublon d'id ou un fichier illisible est une erreur (`push_error`), jamais ignoré en silence.

### 4.3 `Net`
```gdscript
extends Node
const DEFAULT_PORT := 24565
const MAX_PLAYERS := 16
signal session_started(is_server: bool)
signal session_ended(reason: String)
signal peer_joined(peer_id: int, info: Dictionary)   # info = {"name": String, "token": String}
signal peer_left(peer_id: int)
func start_solo() -> Error
func host(port: int = DEFAULT_PORT) -> Error
func join(address: String, port: int = DEFAULT_PORT) -> Error
func start_dedicated(port: int = DEFAULT_PORT) -> Error   # serveur dédié (« --server »), réservé à Main
func leave() -> void
func is_active() -> bool
func is_server() -> bool            # vrai en solo, en hôte et en dédié
func is_dedicated() -> bool
func local_id() -> int
func sender_id() -> int             # get_remote_sender_id(), ou local_id() si 0 (appel local)
func accept_owner_request(owner_peer: int, where: String) -> bool   # garde des RPC _req_ d'un composant de joueur (§7.2)
func valid_port(port: int) -> bool  # 1 à 65535 (join, host, dédié ; Main pour « --port= »)
func get_peer_info(peer_id: int) -> Dictionary
func get_player_name() -> String    # nom du joueur local (profil) ; ajout G1
func set_player_name(player_name: String) -> bool   # écrit le profil ; faux si échec ; pris en compte à la session suivante
```
T0 livre déjà `is_server()`, `local_id()` et `sender_id()` réels (lus sur `multiplayer`) : en pair hors-ligne (cas des tests) ils renvoient vrai, 1 et 1, ce qui permet à toute la logique serveur d'être testée avant T1.

Contrat de présentation (`_req_hello`, validé par `_register_peer`, testable sans second pair) : refus du jeton invalide (32 caractères hexadécimaux) et du **jeton déjà porté par un autre pair connecté** (comparaison insensible à la casse : pas d'usurpation de profil) ; nom vide → « Joueur <id> » ; présentation avant session ou doublon → ignorée avec avertissement. Tout retour anticipé de `Net` est journalisé (`push_warning`).

Cycle de vie : `Net` est seul à appeler `Game.open_world()` / `Game.close_world()` (publics mais « réservé à Net ») et vide `WorldState` à l'ouverture et à la fermeture de chaque session : une session ne voit jamais l'état de la précédente.

`token` : identifiant aléatoire généré une fois et stocké dans `user://profile.cfg` ; il sert de clé de sauvegarde côté serveur (pas de comptes).

### 4.4 `Game`
```gdscript
extends Node
signal player_spawned(player: Player)
signal player_despawned(peer_id: int)
signal local_player_ready(player: Player)
func get_world() -> World
func get_player(peer_id: int) -> Player          # null si absent
func get_players() -> Array[Player]
func get_local_player() -> Player                # null sur serveur dédié
func server_time() -> float                      # secondes Unix du serveur (expiration des cartes)
func time_of_day() -> float                      # 0.0 à 1.0 ; horloge du serveur, recalée chez les clients à la connexion
func is_night() -> bool
func weather_state() -> StringName               # &"sunny" | &"cloudy" | &"rain" | &"storm" ; fonction pure de server_time() (§15.1)
func get_context(peer_id: int) -> Dictionary     # {"night": bool, "weather": StringName, "site": StringName, "area": StringName} — voir §6.1
func open_world() -> Error                       # réservé à Net : charge le monde sous /root
func close_world() -> void                       # réservé à Net
# SERVEUR
func set_time_of_day(tod: float) -> void         # ramenée dans [0, 1[, diffusée à tous (sauvegarde du monde) ; ajout G1
func spawn_entity(scene_path: String, xform: Transform3D, params: Dictionary = {}) -> Node   # ajoute params["net_id"]
func get_entity(net_id: int) -> Node                             # tous les pairs ; null si absente
func net_id_of(node: Node) -> int                                # tous les pairs ; params["net_id"] d'une entité créée par spawn_entity, 0 sinon (sans erreur) ; ajout G1
func despawn_entity(node: Node) -> void
func despawn_or_free(node: Node) -> void                         # despawn_entity si créée par spawn_entity, sinon queue_free (tests)
func notify(peer_id: int, text: String) -> void                 # → Events.toast chez ce client
func open_trade(peer_id: int, station_id: StringName, station_net_id: StringName) -> void
```
Accroche de test : `Game._world_scene_path` (défaut `WORLD_SCENE_PATH`) désigne la scène de monde chargée par `open_world` ; les tests y posent un monde doublure (`tests/net/fake_world.tscn`) et la restaurent en `after_each`. Le code du jeu ne la modifie jamais.

`spawn_entity` passe par un `MultiplayerSpawner` à fonction d'apparition personnalisée (nœud `World/Entities`). Sur chaque pair, avant `_ready`, la scène reçoit `net_setup(params: Dictionary)` si la méthode existe. `params` ne contient que des types sérialisables (pas d'objets). `spawn_entity` attribue à chaque entité un identifiant réseau entier unique, transmis dans `params["net_id"]` (jamais 0) et retrouvé sur tous les pairs par `Game.get_entity`. C'est l'identifiant qu'un client envoie pour désigner sa cible. `Game.net_id_of` est la seule source de l'identifiant réseau d'une entité (ciblage, projectiles, tout système) ; aucun code ne lit `Monster.net_id` pour cela.

### 4.5 `WorldState`
```gdscript
extends Node
signal state_changed(id: StringName, value: Variant)
func id_for(node: Node) -> StringName            # chemin relatif à World, stable sur tous les pairs
func register(id: StringName, node: Node) -> void
func unregister(id: StringName) -> void
func find(id: StringName) -> Node                # null si non chargé
func get_state(id: StringName, default: Variant = null) -> Variant
func set_state(id: StringName, value: Variant) -> void   # SERVEUR ; diffusé à tous + instantané à la connexion
func to_dict() -> Dictionary
func from_dict(d: Dictionary) -> void
func clear() -> void                              # vide l'état sans signal ; appelé par Net aux bornes de session
```
`_cl_snapshot` est volontairement sans `call_local` : le serveur envoie l'instantané aux autres pairs, il détient déjà l'état.

### 4.6 `Quests`
```gdscript
extends Node
signal quest_started(peer_id: int, quest_id: StringName)
signal quest_progressed(peer_id: int, quest_id: StringName, objective: int, value: int)
signal quest_completed(peer_id: int, quest_id: StringName)
# SERVEUR
func start_quest(peer_id: int, quest_id: StringName) -> bool
func get_state(peer_id: int, quest_id: StringName) -> StringName   # &"none" | &"active" | &"done"
func get_progress(peer_id: int, quest_id: StringName) -> Array[int]
func to_dict(peer_id: int) -> Dictionary
func from_dict(peer_id: int, d: Dictionary) -> void
func forget(peer_id: int) -> void
# CLIENT : journal des quêtes VISIBLES du joueur local (les cachées ne quittent jamais le serveur)
func get_local_log() -> Array[Dictionary]   # [{id, title, description, state, objectives:[{text, value, count}]}]
```
**Récompenses (T20)** : quand tous les objectifs sont atteints, les récompenses passent par `Action.execute_all` (§5.2) : toutes ou aucune. La quête ne devient `done` (ou, répétable, ne repart à zéro) **qu'après** leur remise. Si l'une ne peut pas avoir lieu (livre plein le plus souvent), rien n'est remis et la quête reste `active` avec ses objectifs atteints : **récompense en attente**. Le joueur est prévenu une seule fois (`Game.notify` : quête visible nommée, quête cachée par un message neutre). La remise est réessayée à chacun des événements du joueur et à son apparition (une sauvegarde peut contenir une quête dans cet état : aucun nouvel état n'est sauvegardé).

### 4.7 `Save`
```gdscript
extends Node
const VERSION := 1
enum LoadResult { ABSENT, OK, ERROR }            # T20 (R2 S1)
func load_world() -> LoadResult                  # SERVEUR, au démarrage de session ; ABSENT/ERROR = monde neuf
func load_player(peer_id: int) -> LoadResult     # OK = chargé ; ABSENT ou ERROR = nouveau joueur → cartes de départ (§16)
func save_player(peer_id: int) -> void
func save_all() -> void                          # auto toutes les 60 s, à la déconnexion, à la fermeture
```
Fermeture de la fenêtre : un seul point de sauvegarde, `Main._notification(WM_CLOSE_REQUEST)` → `Net.leave()` → `save_all()` côté serveur (solo, hôte, dédié) ; `Save` n'écoute pas la fermeture. Un « Quitter » en jeu doit appeler `Net.leave()` avant `get_tree().quit()` (qui n'envoie pas cette notification). Mise à l'écart d'un fichier illisible (`.broken`) : `UserFile.set_aside_broken(path)` (`core/types/user_file.gd`), partagé avec `Settings`.
`ERROR` (fichier présent mais impossible à ouvrir ou à mettre à l'écart) : le fichier est **verrouillé**, aucune écriture ne l'écrase pendant la session ; `Game` prévient le joueur (`notify`) que sa partie ne sera pas enregistrée. Détails §16.

### 4.8 `Settings`
```gdscript
extends Node                                     # CLIENT uniquement ; fichier user://settings.cfg (ConfigFile)
signal bindings_changed
signal value_changed(key: StringName, value: Variant)     # réglage déjà validé, enregistré et appliqué
const SECTIONS: Array[StringName]                    # [&"video", &"audio", &"controls"], dans l'ordre d'affichage
func get_option_keys(section: StringName) -> Array[StringName]
func get_option_spec(key: StringName) -> Dictionary  # libellé, défaut, choices | min/max/step | booléen, hint
func get_value(key: StringName) -> Variant
func set_value(key: StringName, value: Variant) -> void      # valide, applique, enregistre, émet value_changed si ça change
func apply_quality_preset(level: int) -> void        # 0 Bas … 3 Ultra ; un seul enregistrement
func reset_section(section: StringName) -> void      # défauts d'une section ; un seul enregistrement
func get_remappable_actions() -> Array[StringName]   # dans l'ordre d'affichage
func get_action_label(action: StringName) -> String  # libellé français
func get_binding_text(action: StringName) -> String  # « Clic droit », « Tab », « Maj+Tab »…
func rebind(action: StringName, event: InputEvent) -> void   # remplace la touche, applique à InputMap, sauvegarde
func reset_defaults() -> void                        # recharge les valeurs de project.godot
func format_keys(text: String) -> String             # remplace chaque jeton {key:<action>} par get_binding_text(action)
func key_token_actions(text: String) -> Array[StringName]   # actions désignées par les jetons d'un texte (validation)
func use_defaults(path: String) -> void          # lanceur de tests : défauts (touches comprises) sans fichier, chemin = path
```
**Jetons de touche.** Un texte affiché au joueur (dialogue : texte d'un nœud ou d'un choix) ne cite jamais une touche en dur : il écrit `{key:<action>}` (ex. `{key:book_toggle}`), que l'interface de dialogue remplace par la touche **réelle** du joueur (`format_keys` : disposition du clavier et réassignations comprises, « Clic droit » par défaut). `Db.validate()` signale tout jeton dont l'action n'existe pas dans `project.godot` ; à l'affichage, un jeton inconnu donne « [action] » et un avertissement, jamais le jeton brut.

**Réglages (graphismes, son, contrôles).** Un schéma unique `_SPECS` (clé → section, libellé français, défaut, et soit `choices` = liste `[valeur, libellé]`, soit `min`/`max`/`step` pour un curseur, soit un booléen ; `percent` et `hint` facultatifs) décrit tous les réglages ; le menu Options à onglets est **généré depuis ce schéma** (aucun réglage n'y est écrit en dur). `Settings` est le seul propriétaire : `_validate` n'accepte qu'un choix exact du bon type, arrondit un curseur au pas (puis à 4 décimales, pour que `0.7` reste exactement `0.7`) et le borne, refuse le reste (`push_error` via `set_value`) ; `set_value` valide, applique, enregistre et n'émet `value_changed(key, value)` que si la valeur change réellement. Les préréglages `QUALITY_PRESETS` (Bas, Moyen, Haut, Ultra : échelle de rendu, anticrénelage, ombres, SSAO, distance de vue ; « Haut » = valeurs par défaut) et `reset_section` posent plusieurs valeurs puis n'enregistrent qu'une fois.

| Section | Réglages |
|---|---|
| `video` | `window_mode`, `resolution`, `vsync`, `max_fps`, `render_scale`, `antialiasing`, `shadows`, `ssao`, `view_distance`, `fov`, `ui_scale`, `show_fps` |
| `audio` | `master_volume`, `music_volume`, `effects_volume`, `ambience_volume`, `mute_unfocused` |
| `controls` | `mouse_sensitivity`, `invert_y` |

*Appliqué par `Settings` lui-même* (`_apply`, au chargement puis à chaque changement) : mode et taille de la fenêtre et synchronisation verticale (ignorés sans affichage : serveur dédié, tests), `Engine.max_fps`, fenêtre racine (`scaling_3d_scale` et mode FSR sous 100 %, `msaa_3d`, `screen_space_aa`, `use_taa` selon `antialiasing`, `content_scale_factor` pour `ui_scale`), atlas et filtre des ombres directionnelles (`SHADOW_ATLAS`, `SHADOW_FILTER`), et les bus audio. *Lu par les nœuds* (`get_value` à la création + `value_changed`) : `World` (`shadows` pour l'ombre du soleil, `ssao`, `view_distance`), `CameraRig` (`fov`, `mouse_sensitivity`, `invert_y`), `HUD` (`show_fps`).

**Bus audio.** `default_bus_layout.tres` définit `Master`, `Music`, `Effects` et `Ambience` (les trois derniers envoient vers `Master`) ; chaque volume (0 à 1) règle le bus correspondant (`VOLUME_BUSES`) en décibels (`linear_to_db`). À 0, le bus est coupé (`set_bus_mute`). Avec `mute_unfocused`, `Settings` coupe `Master` quand l'application perd le focus (`NOTIFICATION_APPLICATION_FOCUS_OUT`) et le rétablit au retour.

Au démarrage, `Settings` relit `user://settings.cfg` : les touches sont appliquées à `InputMap` et les réglages validés puis tous appliqués (clé absente : défaut ; valeur invalide : `push_warning` et défaut, sans toucher aux touches).

**Hors du poste du joueur.** *Serveur dédié* (`--server`) : valeurs par défaut, `user://settings.cfg` jamais lu ni écrit (ce sont les réglages du joueur du poste : distance de vue, images/s…), ni `Engine.max_fps` ni la fenêtre touchés. *Ligne de commande du moteur* : Godot retire ses propres arguments d'`OS.get_cmdline_args`, `Settings` les déduit donc de l'état du moteur avant le premier chargement, quand il diffère de `project.godot` (`_read_cmdline_overrides`) : `Engine.max_fps` ≠ `application/run/max_fps` → `--max-fps` ; mode ou taille de la fenêtre ≠ projet → `--resolution` / `-f` / `-m` / `-w` ; position ≠ centrage de départ → `--position`. Le premier chargement ne les écrase pas (`max_fps` ; mode et taille ; pas de recentrage) ; un changement fait ensuite dans le menu s'applique. *Lanceur de tests* (`tests/test_runner.gd`) : avant le premier test, `Settings.use_defaults("user://test_settings_<pid>.cfg")` (défauts et touches de `project.godot`, sans lire ni écrire) ; fichier effacé à la fin ; un test qui redirige `settings_path` rétablit celui d'avant (sinon : fuite signalée, chemin du lanceur rétabli). Toutes les actions de §8.1 sont modifiables ; une touche déjà prise est échangée avec l'action qui la portait (jamais deux actions sur la même touche dans le même mode). Les touches sont un réglage du poste, pas du personnage : elles restent côté client.

---

## 5. Modèle de données (Resources)

Toutes dans `core/defs/`, `class_name` global, champs `@export`. **T0 écrit tous les schémas complets** ; les corps de méthodes sont remplis par la tâche propriétaire. Les références croisées se font par **identifiant** (`StringName`), jamais par référence de Resource (sauf sous-ressources embarquées : effets, règles, conditions, actions).

### 5.1 Cartes
```gdscript
class_name CardDef extends Resource
enum UseMode { NONE, INSTANT, EQUIP }      # NONE = matériau ; INSTANT = exécute effects ; EQUIP = bascule un slot
enum Targeting { NONE, SELF, AIM }         # AIM = point sous le réticule (visée libre) ; si homing : cible sélectionnée (centre du corps)
enum Slot { NONE, WEAPON, HEAD, TORSO, AMULET, BOOTS, BELT, GLOVES }
@export var id: StringName
@export var number: int = -1               # ≥ 0 = carte NUMÉROTÉE (page réservée de ce numéro) ; -1 = carte LIBRE (§9.3)
@export var display_name: String
@export_multiline var description: String
@export var rank: StringName = &"H"
@export var category: StringName = &"special"   # tri des emplacements libres : &"combat" &"tool" &"equipment" &"material" &"food" &"special"
@export var icon: Texture2D                # facultatif : l'UI sait dessiner une carte sans icône
@export var tags: Array[StringName]        # ex. &"weapon", &"axe", &"tool", &"fishing_rod", &"grinder"
@export var stack_max: int = 1             # > 1 interdit si charges > 1 ou lifetime_s > 0
@export var use_mode: UseMode = UseMode.NONE
@export var targeting: Targeting = Targeting.NONE
@export var homing: bool = false           # AIM seulement : vrai = AUTOGUIDÉ sur la cible sélectionnée (tir verrouillé, corps
                                           # seulement) ; faux (défaut) = VISÉE LIBRE au réticule (§11.1). Db.validate : homing
                                           # exige AIM + INSTANT. Aucune carte livrée n'est autoguidée.
@export var range_m: float = 30.0
@export var cooldown_s: float = 0.0
@export var charges: int = 0               # 0 = définitive (jamais consommée) ; 1 = un exemplaire détruit par usage ;
                                           # N > 1 = N usages par exemplaire (non empilable)
@export var lifetime_s: float = 0.0        # 0 = sans limite ; sinon la carte disparaît N s après obtention
@export var lifetime_while_equipped: bool = false   # vrai : lifetime_s ne s'écoule que pendant que la carte est équipée
                                           # (torche : brûle en main) ; rangée, son temps restant est figé (§9.5)
@export var use_conditions: Array[Condition]   # toutes requises pour l'usage (lieu, heure, quête…) ; refus = &"conditions"
@export var effects: Array[CardEffect]     # peut être vide : « carte-clé » dont l'usage ne sert qu'à émettre card_used
@export var equip_slot: Slot = Slot.NONE
@export var weapon: WeaponDef              # si equip_slot == WEAPON
@export var stat_mods: Dictionary          # StringName → float, actif tant que la carte est équipée
@export var held_visual: PackedScene       # facultatif : scène de visuals/items/ tenue en main quand la carte est l'arme équipée, ou pendant le geste quand on la lance (§8.3)
```
Il n'existe que **trois modes** de carte (le catalogue complet est dans `docs/CARDS.md`) :

| Mode | Signification | Réglage |
|---|---|---|
| **Consommable** | Chaque usage détruit un exemplaire (Caillou, Rocher, Pain) | `charges = 1`, empilable : l'usage retire 1 de la pile |
| **Durée** | La carte disparaît après un délai ; usages illimités entre-temps. Avec `lifetime_while_equipped`, le délai ne court que pendant que la carte est équipée (Torche, §9.5) | `lifetime_s > 0`, `charges = 0` |
| **Définitive** | Ne se consomme jamais, usages illimités (Hache, Canne, Faux) | `charges = 0`, `lifetime_s = 0` |

Un **matériau** (`use_mode = NONE`) n'a pas d'usage direct : il est retiré par les recettes, les échanges et les PNJ. Le Jenny en est un.
Il n'y a pas de carte « à effet permanent » : un bonus durable vient d'un équipement définitif (`stat_mods`), un bonus temporaire d'un `BuffEffect`.

```gdscript
class_name WeaponDef extends Resource
@export var damage: float = 10.0
@export var reach_m: float = 2.2
@export var swing_s: float = 0.5

class_name CardAmount extends Resource
@export var card_id: StringName
@export var count: int = 1

class_name CardEffect extends Resource
func apply(ctx: EffectContext) -> bool: return true    # SERVEUR. faux = échec, la charge n'est pas consommée
func can_apply(ctx: EffectContext) -> bool: return true   # SERVEUR, sans effet de jeu : faux si apply échouerait à coup sûr (peut prévenir le joueur) ; T20
func validate() -> Array[String]: return []            # fautes propres à l'effet, sans contexte (Db.validate préfixe la carte) ; T20
func granted_cards() -> Array[StringName]: return []   # cartes que l'effet peut donner : références vives + règle « source » ; T20
static func scene_faults(label: String, path: String) -> Array[String]   # aide : scene_path vide / inexistant
```
Un nouvel effet porte lui-même sa validation (`validate`, `granted_cards`) : `Db.validate` n'énumère plus les types d'effet. Il porte aussi ses échecs prévisibles (`can_apply`, T20) : `GiveCardEffect` (livre sans place pour `count` exemplaires ; le joueur est prévenu par `Book.notify_full`), `HealEffect` (joueur mort), `BuffEffect` (pas d'`Equipment`, stat vide, durée nulle), `ReturnEffect` (aucune taverne ou aucun monde) ; les effets d'apparition gardent la valeur par défaut (leur échec n'est pas prévisible). `SpawnProjectileEffect.apply` refuse (erreur journalisée, carte non consommée) une vitesse de tir non finie (visée NaN / INF).
Effets livrés en phase 1 (`systems/cards/effects/`, schémas créés par T0) :

| Classe | Champs | Usage |
|---|---|---|
| `SpawnProjectileEffect` | `scene_path`, `speed`, `damage`, `gravity`, `extra_tags`, `explosion_radius` (0 = aucune), `explosion_damage` | Caillou, Fronde, Filet, Boule de feu. Vitesse initiale de l'œil (`ctx.origin`) vers `ctx.target_pos`, relevée pour compenser `gravity` (tir tendu, la plus basse des deux solutions ; hors d'atteinte : droit sur `aim_dir`). `life_s` = max(`range_m / speed`, temps de vol jusqu'au point visé + 0,15 s) : un tir en cloche à pleine portée ne meurt pas en route |
| `SpawnAtTargetEffect` | `scene_path`, `offset: Vector3`, `params: Dictionary` | Rocher (apparaît au-dessus de la cible) |
| `HealEffect` | `amount` | Consommable de soin |
| `BuffEffect` | `stat`, `amount`, `duration_s` | Effet temporaire |
| `GiveCardEffect` | `card_id`, `count` | Carte qui en donne une autre |
| `ReturnEffect` | — | Ramène à la taverne de `Player.rest_site` ; échoue (carte non consommée) si aucune ou si le site est introuvable (`World.NO_POSITION`, T20) |

`core/types/` (objets d'exécution, non Resource) :
```gdscript
class_name CardStack extends RefCounted
var uid: int                 # unique dans le livre du joueur
var card_id: StringName
var count: int = 1
var charges_left: int = 0
var expires_at: float = 0.0  # temps serveur ; 0 = jamais, ou décompte figé (left_s)
var left_s: float = 0.0      # carte à durée qui ne s'use qu'équipée, rangée : secondes restantes figées (§9.5) ; 0 sinon
var in_page: bool = false    # vrai = exemplaire rangé dans la page numérotée de sa carte (count = 1)
func def() -> CardDef
func time_left(now: float) -> float   # décompte en cours ou temps figé ; -1 si la pile n'expire pas
func is_paused() -> bool              # temps figé (expires_at = 0, left_s > 0)
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> CardStack

class_name EffectContext extends RefCounted
var user: Player
var card: CardDef
var origin: Vector3          # point de départ (œil/main du joueur)
var aim_dir: Vector3
var target_pos: Vector3      # centre du corps de la cible sélectionnée, sinon point visé validé depuis l'œil : impact du rayon caméra,
                             # arrêté au premier obstacle WORLD entre l'œil et ce point, et ramené à range_m de l'œil (G1)
var target: Node3D           # cible sélectionnée, sinon entité touchée par le rayon, ou null
var locked: bool = false     # vrai = la cible vient d'une sélection (Tab) : seule la zone &"body" peut être touchée

class_name CmdLine extends RefCounted        # cmd_line.gd : ligne de commande, avant ou après « -- » (Main, Net, test multijoueur)
static func has_flag(flag: String) -> bool
static func value(prefix: String) -> String  # "" si absent

class_name UserFile extends RefCounted       # user_file.gd
static func set_aside_broken(path: String) -> Error   # path → path.broken (écrase) ; messages à l'appelant (Save, Settings)

class_name AnimSetup extends RefCounted      # anim_setup.gd (§14.4) : Player et Monster
static func prepare(ap: AnimationPlayer, required: Array[StringName], looped: Array[StringName]) -> Array[String]   # boucles posées ; renvoie les animations obligatoires absentes
```

### 5.2 Conditions et actions (briques partagées dialogues / quêtes / recettes)
```gdscript
class_name Condition extends Resource
@export var negate: bool = false
enum Result { NOT_MET, MET, ERROR }
func _is_met(player: Player) -> bool: return true      # à surcharger ; sur erreur de donnée/contexte : `return _fail("message")`
func _fail(message: String) -> bool                     # push_error + marque l'évaluation ERREUR, renvoie faux
func evaluate(player: Player) -> Result                 # tri-état : negate n'inverse que MET / NOT_MET
func check(player: Player) -> bool                      # evaluate() == MET : une ERREUR est toujours faux, même avec negate
static func all_met(list: Array[Condition], player: Player) -> bool

class_name Action extends Resource
func can_execute(player: Player) -> bool: return true   # SERVEUR : vrai si execute réussira entièrement maintenant, sans effet (T20)
func execute(player: Player) -> bool: return true       # SERVEUR : vrai si l'action a eu lieu (T20 : était -> void)
static func all_can_execute(list: Array[Action], player: Player, context: String) -> bool   # action nulle = erreur (T20)
static func execute_all(list: Array[Action], player: Player, context: String) -> bool       # pré-vérifie TOUTE la liste, puis exécute ; faux sans rien exécuter si une action ne peut pas avoir lieu (T20)
func _check_server(what: StringName) -> bool            # garde des sous-classes : faux + push_error « <Classe>.<what> appelée hors serveur » hors serveur
```
**Atomicité (T20)** : un choix de dialogue et les récompenses d'une quête s'exécutent par `Action.execute_all` : si une action ne peut pas avoir lieu, **aucune** ne s'exécute (pas de carte donnée sans paiement, pas de récompense perdue livre plein). Le choix est alors refusé (session inchangée, pas de `dialogue_choice`) ; pour une quête, voir §4.6 (récompense en attente). Pré-vérifications : `GiveCardAction` exige la place pour tous les exemplaires (`Book.room_for`), `TakeCardAction` assez d'exemplaires, `OpenTradeAction` une session de dialogue ; `StartQuestAction` n'échoue que sur une quête inconnue (déjà active / terminée : simple avertissement). Limite connue : chaque action est vérifiée seule (deux `GiveCardAction` qui visent la dernière place passent la pré-vérification ; la seconde échoue alors en `push_error` et la liste s'arrête).
Livrées en phase 1 :
- Conditions : `HasCardCondition(card_id, count)`, `EquippedTagCondition(tag)`, `QuestStateCondition(quest_id, state)`, `ContextCondition(time: ANY | DAY | NIGHT, site, area, weather)` — lit `Game.get_context` ; un champ vide est indifférent (`weather` : `&"sunny"` | `&"cloudy"` | `&"rain"` | `&"storm"`, §15.1 ; exigé mais absent du contexte : ERREUR). Si un lieu (`site` ou `area`) est exigé alors que le joueur ou le monde est absent, la condition est en ERREUR (faux même avec `negate` : « pas en ville » n'est jamais vrai hors monde). L'énumération s'appelle `ContextCondition.TimeOfDay { ANY, DAY, NIGHT }` (le nom `Time` masquerait le singleton `Time`) ; le champ reste `time`. `QuestStateCondition.state` vaut `&"done"` par défaut.
- Actions : `GiveCardAction(card_id, count)`, `TakeCardAction(card_id, count)`, `StartQuestAction(quest_id)`, `OpenTradeAction(station_id)` (**uniquement dans un choix de dialogue** : enregistre le magasin dans la session, `Interactor.set_trade_station(station_id)`, puis `Game.open_trade` avec `Interactor.get_dialogue_npc_id()` comme `station_net_id` ; le magasin est le PNJ du dialogue, dont le Crafter vérifie la proximité. Hors dialogue — récompense de quête — elle est refusée par `can_execute` (`push_error`) : il n'existe pas de commerce sans PNJ à proximité, et aucune quête du contenu n'en porte en récompense, vérifié par test) (T20), `RestAction` (soin complet + point de réapparition), `EmitEventAction(event, payload)`, `ToastAction(text)`.

### 5.3 PNJ et dialogues
```gdscript
class_name NPCDef extends Resource
@export var id: StringName
@export var display_name: String
@export var role: StringName        # &"tavernkeeper" &"villager" &"adventurer" &"smuggler" &"cook" &"vendor"
@export var dialogue_id: StringName
@export var visual: PackedScene     # scène de visuals/characters/
@export var tint: Color = Color.WHITE

class_name DialogueDef extends Resource
@export var id: StringName
@export var start: StringName
@export var nodes: Array[DialogueNode]
func get_node_by_id(node_id: StringName) -> DialogueNode

class_name DialogueNode extends Resource
@export var id: StringName
@export_multiline var text: String
@export var choices: Array[DialogueChoice]   # vide = bouton « Fermer »

class_name DialogueChoice extends Resource
@export var text: String
@export var next: StringName                 # &"" = fin du dialogue
@export var conditions: Array[Condition]     # choix masqué si non remplies
@export var actions: Array[Action]           # exécutées par le serveur
```
Le rôle est une **donnée**, pas une classe : un tavernier est un PNJ dont le dialogue contient `RestAction`, un vendeur un PNJ dont le dialogue contient `OpenTradeAction`.

### 5.4 Quêtes (visibles et cachées)
```gdscript
class_name QuestDef extends Resource
@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var hidden: bool = false        # cachée : jamais envoyée au client, jamais affichée
@export var auto_start: bool = false    # active pour tout joueur dès la connexion (cas des quêtes cachées)
@export var repeatable: bool = false    # se réarme après récompense (ex. chaque blé ramassé)
@export var prerequisites: Array[Condition]
@export var objectives: Array[QuestObjective]   # toutes requises
@export var rewards: Array[Action]

class_name QuestObjective extends Resource
@export var text: String
@export var event: StringName           # nom d'un événement du catalogue §6
@export var filters: Dictionary         # clé de payload → valeur attendue
@export var conditions: Array[Condition]
@export var count: int = 1
```
Règle de filtre : pour chaque clé de `filters`, la valeur du payload doit être égale ; si la valeur du payload est un tableau, il doit **contenir** la valeur attendue (ex. `{"tags": &"axe"}`).

### 5.5 Recettes et commerce
```gdscript
class_name RecipeDef extends Resource
@export var id: StringName
@export var display_name: String
@export var station: StringName              # ex. &"baker_bench", ou &"shop_blemont_market"
@export var inputs: Array[CardAmount]        # consommées
@export var tool_tags: Array[StringName]     # le livre doit contenir une carte portant chaque tag (non consommée)
@export var conditions: Array[Condition]     # ex. ContextCondition(nuit)
@export var outputs: Array[CardAmount]
@export var hidden: bool = false             # masquée dans l'interface tant que le joueur ne possède pas toutes les entrées
```
Un seul système et une seule interface couvrent quatre besoins :
- **Artisanat** : recette à un établi (`CraftStation`).
- **Fusion de 3 cartes** : une recette à trois entrées précises, `hidden = true`, éventuellement conditionnée (nuit) ; rien d'autre. L'autel de fusion est un `CraftStation` comme un autre.
- **Achat** : recette dont l'entrée est un nombre de Jenny et dont `station` est l'identifiant du magasin.
- **Vente** : recette inverse (entrée = la carte, sortie = des Jenny).

### 5.5.1 Économie du Jenny
Le Jenny est la carte `jenny` : matériau empilable (pile de 9999), **une seule place** dans le livre. Il n'existe aucun compteur de monnaie hors du livre. Sources : butin de monstre (`LootRule`), vente (recette), récompense de quête (`GiveCardAction`), dotation de départ (`WorldDef.starting_cards`). Dépenses : achats, frais inclus dans des recettes de forge, repos à la taverne (`TakeCardAction` puis `RestAction` dans le dialogue), hôtel, contrebandier. Barème dans `docs/CARDS.md` §4.

### 5.6 Monstres, règles de dégâts, butin
```gdscript
class_name MonsterDef extends Resource
enum Behavior { STATIONARY, WANDER, AGGRESSIVE }
@export var id: StringName
@export var display_name: String
@export_file("*.tscn") var scene_path: String
@export var max_hp: float = 50.0
@export var behavior: Behavior = Behavior.AGGRESSIVE
@export var move_speed: float = 3.0
@export var aggro_range: float = 14.0
@export var attack_range: float = 2.0
@export var attack_damage: float = 10.0
@export var attack_cooldown_s: float = 1.5
@export var attack_windup_s: float = 0.4      # délai entre le début de l'attaque et les dégâts (calé sur l'animation, §14.4)
@export var leash_range: float = 40.0         # au-delà (depuis le point d'apparition) : abandon, retour, soin complet
@export var pack_radius: float = 0.0          # > 0 : les monstres du même id dans ce rayon rejoignent le combat
@export var hp_per_extra_player: float = 0.5  # PV max × (1 + ce facteur × (joueurs engagés − 1))
@export var loot_share_threshold: float = 0.2 # part minimale des dégâts pour avoir son propre tirage de butin
@export var active_range_m: float = 80.0      # IA inactive si aucun joueur plus près
@export var despawn_delay_s: float = 4.0      # délai entre la mort et la disparition du cadavre
@export var wander_radius_m: float = 6.0      # rayon d'errance autour du point d'origine
@export var wander_speed_factor: float = 0.5  # part de move_speed pendant l'errance
@export var rest_min_s: float = 2.0           # repos entre deux errances (tirage entre min et max)
@export var rest_max_s: float = 5.0
@export var wander_max_slope: float = 0.7     # pente max (m/m) du trajet d'errance
@export var wander_sideways: bool = false     # marche latérale (crabe)
@export var look_min_s: float = 2.0           # repos : délai entre deux regards autour
@export var look_max_s: float = 5.0           # <= 0 : jamais
@export var look_turn_deg: float = 120.0      # écart maximal d'un regard (degrés)
@export var default_multiplier: float = 1.0   # 0 = invulnérable hors règles
@export var min_hp: float = 0.0               # > 0 : plancher de PV, aucun coup ne descend dessous → ne meurt jamais (pantin)
@export var heal_after_s: float = 0.0         # > 0 : PV remis au maximum après ce délai sans coup reçu
@export var damage_rules: Array[DamageRule]
@export var loot: Array[LootRule]

class_name DamageRule extends Resource
@export var zone: StringName                  # &"" = toute zone
@export var required_tags: Array[StringName]  # tous requis dans DamageInfo.tags
@export var multiplier: float = 1.0
@export var instakill: bool = false

class_name LootRule extends Resource
@export var card_id: StringName
@export var count_min: int = 1
@export var count_max: int = 1
@export var chance: float = 1.0
@export var required_tags: Array[StringName]  # tags du coup fatal (ex. &"axe")
@export var required_zone: StringName         # &"" = indifférent
```
Exemples : Cyclope = `default_multiplier 0` + règle `{zone: &"eye", required_tags: [&"projectile"], instakill: true}`. Monstre-arbre = butin `{card_id: &"rondelle_monstre_arbre", required_tags: [&"axe"]}`. Pantin d'entraînement (tutoriel) = `STATIONARY`, `attack_damage 0`, `move_speed 0`, `min_hp 1`, `heal_after_s 5`, aucun butin : il encaisse (même un coup « instakill » s'arrête au plancher), ne frappe pas, ne meurt pas. `Db.validate()` exige `0 ≤ min_hp < max_hp` et `heal_after_s ≥ 0`.

### 5.7 Monde
```gdscript
class_name WorldDef extends Resource
@export var seed: int
@export var chunk_size: float = 64.0
@export var sea_level: float = 0.0
@export var biomes: Array[BiomeDef]
@export var starting_cards: Array[CardAmount]   # données à tout nouveau joueur
@export var currency_card: StringName = &""     # carte-monnaie du livre (TradeUI : onglets achats / ventes, solde) (G2) ; exigée et vérifiée par Db.validate (pas de défaut)
@export var spawn_site: StringName              # site d'apparition initial
@export var day_length_s: float = 1200.0        # un cycle jour + nuit = 20 min
@export var night_fraction: float = 0.3         # part du cycle qui est la nuit (6 min)
@export var weather: WeatherDef                 # météo (§15.1) ; null = toujours ensoleillé
@export var respawn_timeout_s: float = 15.0     # écran de mort : délai avant le cimetière automatique (§8.2)
@export var tavern_hp_ratio: float = 1.0        # part des PV max rendue au retour à la taverne
@export var cemetery_hp_ratio: float = 0.5      # part des PV max rendue au retour au cimetière
func find_site(site_id: StringName) -> SiteDef  # null si inconnu (l'appelant signale) ; ajout G1
func all_sites() -> Array[SiteDef]              # tous les sites, biome par biome, dans l'ordre (biomes et sites nuls ignorés) ; nouveau tableau à chaque appel

class_name WeatherDef extends Resource          # core/defs/weather_def.gd (§15.1)
@export var change_period_s: float = 240.0      # s entre deux tirages d'état
@export var blend: float = 0.08                 # douceur des transitions (intensité), [0 ; 0,125[
@export var flash_slot_s: float = 2.5           # créneau où peut tomber au plus un éclair
@export var flash_duration_s: float = 0.8       # durée d'un éclair (≤ flash_slot_s)
@export var wind_direction: Vector2 = Vector2(1, 0.35)   # direction de base du vent (x, z)
@export var wind_veer_deg: float = 25.0         # le vent tourne lentement de ± cet angle
@export var sunny: WeatherStateDef              # les quatre états, du plus calme au plus fort
@export var cloudy: WeatherStateDef
@export var rain: WeatherStateDef
@export var storm: WeatherStateDef
func states() -> Array[WeatherStateDef]          # [sunny, cloudy, rain, storm]

class_name WeatherStateDef extends Resource     # core/defs/weather_state_def.gd
@export var chance: float = 1.0                 # fréquence relative de tirage
@export var cloud_cover: float = 0.0            # 0..1 → WeatherSample
@export var rain: float = 0.0                   # 0..1
@export var storm: float = 0.0                  # 0..1
@export var sun_energy: float = 1.0             # facteur (0..2) sur le soleil et la lune
@export var shadow_opacity: float = 1.0         # 0..1 opacité des ombres
@export var ambient_energy: float = 1.0         # facteur (0..2) sur la lumière ambiante
@export var ambient_grey: float = 0.0           # 0..1 gris dans l'ambiante et le brouillard
@export var fog_distance: float = 1.0           # facteur ]0..2] sur les distances du brouillard
@export var wind_strength: float = 1.0          # global shader wind_strength
@export var lightning_per_min: float = 0.0      # orage seulement (Db.validate)

class_name BiomeDef extends Resource
@export var id: StringName
@export var chunk_rect: Rect2i               # emprise en coordonnées de chunk sur la grille globale
@export var base_height: float = 6.0
@export var height_scale: float = 14.0
@export var noise_frequency: float = 0.004
# Couleurs (sRGB) fondues avec le biome voisin sur ±BIOME_BLEND ; en mer, celles des biomes les plus proches (T22)
@export var ground_color: Color
@export var road_color: Color = Color(0.45, 0.37, 0.27, 1.0)      # route peinte sur les sommets
@export var sand_color: Color = Color(0.78, 0.72, 0.52, 1.0)      # plages, lacs, bord de mer, fond de la mer proche
@export var lake_bed_color: Color = Color(0.3, 0.32, 0.22, 1.0)   # fond vaseux des lacs
@export var water_color: Color = Color(0.13, 0.33, 0.5, 0.78)     # mer au large de ce biome (plan d'eau, mer peu profonde de la carte)
@export var lake_water_color: Color = Color(0.25, 0.56, 0.6, 1.0) # eau douce (lacs) sur la mini-carte et la carte ; ajout T22
@export var sites: Array[SiteDef]
@export var roads: Array[RoadDef]
@export var scatter: Array[ScatterRule]

class_name SiteDef extends Resource
@export var id: StringName
@export var display_name: String
@export_file("*.tscn") var scene_path: String
@export var position: Vector2                # x, z monde (centre)
@export var flatten_radius: float = 60.0     # terrain aplani au niveau du centre
@export var load_radius: float = 220.0
@export var is_town: bool = false            # une ville a une taverne et un cimetière
@export var road_access: bool = false        # lieu desservi : une route passe dans sa zone aplanie (Db.validate) ; ajout T22
@export var tavern_offset: Vector3           # point de réapparition « taverne », relatif au centre
@export var cemetery_offset: Vector3         # point de réapparition « cimetière », relatif au centre
@export var lakes: Array[LakeDef] = []       # dépressions creusées dans la zone aplanie (ajout G2-UX)

class_name LakeDef extends Resource          # core/defs/lake_def.gd (ajout G2-UX)
@export var offset: Vector2                  # centre relatif au centre du site (x, z)
@export var radii: Vector2 = Vector2(20, 20) # demi-axes x, z de la rive (ellipse)
@export var depth: float = 3.0               # profondeur du fond sous le sol aplani
@export var shore_width: float = 10.0        # m de pente entre la rive et le fond
@export var beach_width: float = 5.0         # bande de sable peinte autour de la rive

class_name RoadDef extends Resource
@export var points: PackedVector2Array       # polyligne x, z
@export var width: float = 5.0

class_name ScatterRule extends Resource
@export_file("*.tscn") var scene_path: String
@export var per_chunk: int = 12
@export var min_road_distance: float = 6.0
@export var min_site_distance: float = 10.0
@export var salt: int = 0                    # décorrèle les tirages
# Variété (ajout « nature ») ; défauts = dispersion d'origine (mêmes positions, échelle 1) :
@export var scale_min: float = 1.0           # échelle uniforme tirée dans [scale_min, scale_max]
@export var scale_max: float = 1.0
@export_range(0.0, 0.5) var height_jitter: float = 0.0   # étirement vertical ± cette fraction
@export var min_height: float = 0.5          # bande d'altitude, m au-dessus de la mer (≥ 0)
@export var max_height: float = 0.0          # 0 = sans plafond ; sinon > min_height
@export var cluster_frequency: float = 0.0   # 0 = pas de regroupement ; sinon fréquence du bruit de bosquets (≤ 1)
@export_range(0.0, 1.0) var cluster_threshold: float = 0.5   # part du bruit (0..1) sous laquelle on ne sème pas
@export var cluster_salt: int = 0            # même valeur = même carte de bosquets
@export var min_spacing: float = 0.0         # écart minimal entre décors de la règle dans un chunk (0 = libre)
@export var visibility_range_end: float = 0.0   # distance de dessin (0 = toujours)
@export var cast_shadow: bool = true            # false : le décor ne projette pas d'ombre (économie de GPU sur les petits décors)
```

### 5.8 Format `.tres` écrit à la main (modèle à recopier)
```
[gd_resource type="Resource" script_class="CardDef" load_steps=4 format=3]

[ext_resource type="Script" path="res://core/defs/card_def.gd" id="1"]
[ext_resource type="Script" path="res://core/defs/card_effect.gd" id="2"]
[ext_resource type="Script" path="res://systems/cards/effects/spawn_projectile_effect.gd" id="3"]

[sub_resource type="Resource" id="fx_1"]
script = ExtResource("3")
scene_path = "res://systems/combat/projectiles/pebble.tscn"
speed = 28.0
damage = 6.0

[resource]
script = ExtResource("1")
id = &"caillou"
category = &"combat"
stack_max = 99
charges = 1
display_name = "Caillou"
tags = Array[StringName]([&"projectile"])
use_mode = 1
targeting = 2
cooldown_s = 0.6
effects = Array[ExtResource("2")]([SubResource("fx_1")])
```
Tout `.tres` doit être validé par chargement réel (`load()` en headless ou `Db.validate()`). En cas de doute sur la syntaxe, générer le fichier par script (`ResourceSaver.save`) plutôt qu'à la main.

---

## 6. Bus d'événements et quêtes invisibles

Chaque système **émet** ce qui vient de se passer ; il ne sait pas qui écoute. Le moteur de quêtes écoute tout. C'est ce qui rend les quêtes cachées purement déclaratives.

`Events.emit_game(event, peer_id, payload)` — serveur uniquement. Catalogue v1 (toute nouvelle entrée s'ajoute ici) :

| Événement | Émis par | Payload |
|---|---|---|
| `&"card_obtained"` | Book | `card_id`, `count`, `source` (valeurs ci-dessous) |
| `&"card_used"` | Book | `card_id`, `tags`, `target_kind` (`&"monster"`, `&"npc"`, `&"player"`, `&""`), `target_id` (id du monstre ou du PNJ visé), `zone` |
| `&"card_equipped"` | Equipment | `card_id`, `slot`, `equipped: bool` |
| `&"gathered"` | GatherNode | `kind`, `node_id`, `tool_card`, `tags` (tags des cartes équipées) |
| `&"crafted"` | Crafter | `recipe_id`, `station` |
| `&"monster_hit"` | Monster | Chaque coup **d'un joueur** sur un monstre, même à 0 dégât (invulnérable, plancher de PV) : `monster_id`, `card_id` (carte du coup : arme de mêlée ou carte lancée), `tags`, `zone`, `applied` (dégâts appliqués). Sert aux quêtes « toucher tel monstre » (`q_pantin`) |
| `&"monster_killed"` | Monster | Un événement **par bénéficiaire** (§14.2) : `monster_id`, `killer: bool`, `share` (part des dégâts, 0 à 1) ; et, **seulement pour celui qui a porté le coup fatal**, `card`, `tags`, `zone` (vides pour les autres) |
| `&"npc_talked"` | Interactor | `npc_id` |
| `&"dialogue_choice"` | Interactor | `npc_id`, `node_id`, `choice` |
| `&"delivered"` | `EmitEventAction` dans un dialogue | `card_id`, `npc_id` |
| `&"site_entered"` | Game (contexte) | `site_id` |
| `&"area_entered"` | Game (contexte) | `area_id` |
| `&"quest_completed"` | Quests | `quest_id` |
| `&"book_completed"` | Book | `count` (nombre de cartes numérotées) — émis une seule fois par joueur |

Valeurs de `source` de `card_obtained` (troisième paramètre de `Book.add_card`) — toute nouvelle source s'ajoute ici :

| `source` | Émetteur | Cas |
|---|---|---|
| `&"start"` (`Book.SOURCE_START`) | Game | Dotation de départ (`WorldDef.starting_cards`) ; les cartes utilisables passent en favori (§9.4) |
| `&"action"` | `GiveCardAction` | Choix de dialogue, récompense de quête |
| `&"card_effect"` | `GiveCardEffect` | Carte qui en donne une autre |
| `&"loot"` | Monster (T12) | Butin personnel (§14.2) |
| `&"craft"` | Crafter (T13) | Artisanat, fusion, achat, vente (§5.5) |

### 6.1 Contexte : lieu, heure et météo
`Game.get_context(peer_id)` renvoie `{"night": bool, "weather": StringName, "site": StringName, "area": StringName}` :
- `night` : `Game.is_night()`. Cycle jour/nuit : une horloge serveur (`WorldDef.day_length_s`, `night_fraction`), recalée chez les clients à la connexion, sauvegardée avec le monde ; le soleil tourne et la lumière baisse la nuit. Pas d'horaires de PNJ.
- `weather` : `Game.weather_state()`, état de la météo (`&"sunny"`, `&"cloudy"`, `&"rain"`, `&"storm"`), fonction pure du temps serveur et de la graine (§15.1). Utilisable comme filtre de quête (`{weather: &"storm"}`) ou par `ContextCondition.weather` (`&""` = indifférent ; valeur vérifiée par `Db.validate`).
- `site` : site dont le rayon (`flatten_radius`) contient le joueur, sinon `&""`.
- `area` : zone nommée (`AreaTag`, §15) qui contient le joueur, sinon `&""`. Sert aux lieux précis : cimetière, Vieux Chêne, cercle de pierres.

Le serveur recalcule le contexte de chaque joueur une fois par seconde ; un changement émet `site_entered` / `area_entered` et met à jour `Player.last_town` si le site est une ville.

**Avant de comparer les filtres, `Quests` fusionne le contexte dans le payload** (les clés du payload priment). Toute quête peut donc exiger un lieu ou une heure sans que l'émetteur le sache : `card_used {card_id: X, target_id: Y, night: true, area: Z}` = « la bonne carte, sur la bonne cible, de nuit, au bon endroit ».

Les mêmes informations sont disponibles en condition (`ContextCondition`) pour : l'usage d'une carte (`CardDef.use_conditions`), une recette ou une fusion (`RecipeDef.conditions`), un point de récolte (`GatherNode.conditions`), un choix de dialogue. Et un `MonsterSpawner` peut être `only_night`.

Algorithme de `Quests` à chaque événement, pour le joueur `peer_id` : pour chaque quête active (plus les `auto_start`), pour chaque objectif non atteint dont `event` correspond, si les filtres et les conditions passent, incrémenter ; si tous les objectifs sont atteints, exécuter `rewards`, émettre `quest_completed`, puis repasser à zéro si `repeatable`, sinon marquer `done`.

Exemples entièrement en données :
- Ramasser du blé → carte Blé : quête cachée, `auto_start`, `repeatable`, objectif `gathered {kind: &"wheat"}`, récompense `GiveCardAction(ble)`.
- Blé + meule sur l'établi du boulanger → Farine : `RecipeDef` (`station = &"baker_bench"`, `tool_tags = [&"grinder"]`).
- Couper un arbre à la hache → Bûche : `GatherNode` posé dans la scène du lieu (`kind = &"wood"`, `required_tool_tag = &"axe"`, `prompt = "Couper du bois"`, durée 2 s ; l'arbre est l'enfant du point, donc caché tant qu'il est épuisé, la souche est sa voisine et reste), quête cachée `qh_buche` sur `gathered {kind: &"wood"}`.
- Tuer un monstre-arbre à la hache → Rondelles : `LootRule` avec `required_tags = [&"axe"]`.
- Pêcher 5 goujons → Canne à pêche v2 : quête visible donnée par un PNJ (`StartQuestAction`), objectif `gathered {kind: &"goujon"}` ×5.
- Trois trophées → Amulette du cyclope : `RecipeDef` masquée à l'autel de fusion, condition `ContextCondition(NIGHT)`.
- Filet sur un feu follet, de nuit, au cimetière → carte Feu follet : monstre invulnérable sauf tag `net`, spawner `only_night` posé dans les cimetières, `LootRule` à tag `net`.
- Carte au trésor utilisée au Vieux Chêne → Ceinture : `use_conditions = [ContextCondition(area)]` + quête cachée sur `card_used`.

---

## 7. Réseau

### 7.1 Autorité
- Tous les nœuds ont l'autorité **serveur (1)**, sauf le nœud `OwnerSync` de chaque joueur (autorité = pair propriétaire).
- Le client propriétaire déplace son `CharacterBody3D` localement ; `OwnerSync` publie position, rotation, état d'animation, direction de visée. Il émet à 25 Hz (`replication_interval = 0.04`) et non à chaque image : l'interpolation des distants (`REMOTE_SMOOTHING`) lisse l'écart, et la validation serveur du déplacement (§7.1, seaux remplis au rythme du temps réel) ne dépend pas du nombre de paquets.
- Validation serveur du déplacement (T20, R1 B11) : `Player._server_validate_motion(delta)`, à chaque pas physique, sur le serveur, pour chaque joueur distant. La `sync_position` publiée n'est acceptée que si l'écart depuis la dernière position acceptée tient dans trois seaux remplis au rythme permis et plafonnés à `MOTION_WINDOW_S` (2 s) : horizontal = `get_stat(&"move_speed", SPRINT_SPEED) × MOTION_SPEED_MARGIN` (1,25) ; montée = même rythme (pentes) + hauteur de saut (`JUMP_VELOCITY²/2g`) ; descente = `MOTION_MAX_FALL_SPEED` (60 m/s) ; jeu fixe `MOTION_SLACK_M` (1 m). Position non finie ou hors seaux → `sync_position` ramenée à la position acceptée (le serveur ne la suit pas), `push_warning`, et `teleport` du client vers elle. Toute position imposée par le serveur (`teleport`, réapparition, apparition) devient la référence, avec une grâce `TELEPORT_GRACE_S` (1 s) pendant laquelle les positions envoyées avant réception sont ignorées sans correction : réapparition et `ReturnEffect` ne sont jamais rejetés. Limites assumées : un vol lent (< vitesse de sprint) n'est pas détecté, l'altitude n'est pas comparée au terrain.

### 7.2 Les deux seules formes de RPC autorisées
```gdscript
# 1) Demande client → serveur. Préfixe _req_. Toujours validée.
@rpc("any_peer", "call_local", "reliable")
func _req_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int) -> void:
    if not Net.accept_owner_request(_owner_id(), "Book._req_use"): return   # serveur seulement ; un joueur n'agit que pour lui-même (refus journalisé)
    ...

# 2) Notification serveur → client(s). Préfixe _cl_.
@rpc("authority", "call_local", "reliable")
func _cl_sync(data: Dictionary) -> void: ...
```
Appel d'une demande : `_req_use.rpc_id(1, ...)` (fonctionne aussi en solo et en hôte grâce à `call_local`). Les données privées (contenu du livre, quêtes) partent avec `rpc_id(peer_id, ...)` vers le seul propriétaire.

### 7.3 Ce qui est répliqué
| Donnée | Mécanisme | Destinataires |
|---|---|---|
| Apparition des joueurs | `MultiplayerSpawner` → `World/Players`, nœud nommé `str(peer_id)` | tous |
| Position/rotation/animation du joueur | `OwnerSync` (autorité propriétaire) | tous |
| `Health.hp`, `Book.is_open`, `Equipment.weapon_card_id` | `ServerSync` (autorité serveur) | tous |
| `Monster.target_peer`, `Monster.anim_state`, `Health.hp` et `Health.max_hp` des monstres | `MultiplayerSynchronizer` de la scène du monstre | tous |
| Contenu du livre, favoris, équipement complet, journal de quêtes visibles | RPC `_cl_sync` | propriétaire seul |
| Cible sélectionnée, touches | **non répliqués** : état local du client ; la cible voyage dans chaque demande (`target_net_id`) | — |
| Monstres, projectiles, rocher | `Game.spawn_entity` + `MultiplayerSynchronizer` dans la scène | tous |
| État des objets du monde | `WorldState` (delta + instantané à la connexion) | tous |
| Terrain, villes, PNJ, points de récolte | **non répliqués** : générés/chargés à l'identique par chaque pair (déterministe) | — |

### 7.4 Anti-triche minimal
Le serveur vérifie pour chaque demande : l'expéditeur possède bien ce joueur ; le joueur est vivant ; le livre est ouvert côté serveur (pour toute carte) ; la carte existe dans son livre, n'est pas expirée, a des charges, n'est pas en recharge ; l'origine de visée est finie et à moins de 8 m du joueur, la direction de visée finie et non nulle (sinon `&"range"` / `&"bad_dir"` : une visée NaN contournait la limite de 8 m) ; la cible est **recalculée par un rayon serveur** et à portée ; en visée libre (toute carte AIM non `homing` : un `target_net_id` joint est alors **ignoré**), le rayon caméra porte à `range_m` + distance caméra → œil (une cible à portée de l'œil est plus loin de la caméra, 4 m derrière l'épaule), traverse les zones de touche des joueurs (un tir de joueur ne touche aucun joueur : un allié sous le réticule ne raccourcit pas la visée), puis le point visé est contrôlé depuis l'œil du joueur : si un obstacle de la couche WORLD coupe le segment œil → point, la visée s'arrête sur l'obstacle, sans cible ; si le point est à plus de `range_m` de l'œil, il est ramené à `range_m` dans la même direction, sans cible (tir libre, pas de refus) ; `aim_dir` = direction œil → point visé ; pour une carte **autoguidée** (`CardDef.homing`) dont la demande porte un `target_net_id`, l'entité existe, est vivante, à portée de la carte et **en ligne de vue** (aucun obstacle de la couche WORLD entre l'œil du joueur et le centre de son corps), sinon refus ; pour une interaction, la distance joueur–objet ≤ `max_distance + 1 m` (`Interactable.in_reach`) et `can_interact` est vraie ; tout refus serveur est journalisé (`push_warning`) avec le joueur et l'objet. Le client ne peut jamais affirmer « j'ai touché », « j'ai obtenu », « j'ai fabriqué ».

### 7.5 Connexion
1. Le client se connecte et envoie `{"name", "token"}`.
2. Le serveur charge la sauvegarde (`Save.load_player`) ou crée un nouveau joueur avec les cartes de départ (liste `starting_cards` de `WorldDef` — voir note), le fait apparaître, puis envoie l'instantané `WorldState` et l'état privé.
3. Déconnexion : sauvegarde, disparition, `Quests.forget`.

---

## 8. Joueur

Scène `systems/player/player.tscn`, **créée complète par T0** (tous les nœuds, scripts vides). Ensuite personne ne modifie la structure de la scène : chaque tâche remplit son script.

```
Player (CharacterBody3D, player.gd)          couche PLAYER, masque WORLD
├─ CollisionShape3D                          capsule r 0.35, h 1.8
├─ Visual                                    instance de visuals/characters/player.tscn
├─ Hurtbox (Area3D, hurtbox.gd)              zone &"body", couche HURTBOX, health_path ../Health
│   └─ CollisionShape3D                      capsule r 0.4, h 1.8
├─ Health (Node, health.gd)
├─ Book (Node, book.gd)
├─ Equipment (Node, equipment.gd)
├─ Crafter (Node, crafter.gd)
├─ Interactor (Node3D, interactor.gd)
├─ MeleeAttack (Node3D, melee_attack.gd)
├─ TargetSelector (Node, target_selector.gd) ciblage local, §11.1
├─ BookAnchor (Marker3D, position (0, 1.25, -0.55))
│   └─ BookVisual                            instance de systems/book/book_visual.tscn
├─ HandAnchor (Marker3D)                     visuel de l'arme équipée
├─ CameraRig (Node3D, camera_rig.gd)         actif pour le joueur local seulement ; pivot à hauteur des yeux (1,6 m)
│   └─ SpringArm3D                           sphère r 0,2, longueur 3,2 m, masque WORLD ; décalé vers l'épaule droite
│       └─ Camera3D
├─ OwnerSync (MultiplayerSynchronizer)       autorité = propriétaire
└─ ServerSync (MultiplayerSynchronizer)      autorité = serveur
```
Convention d'axes : l'**avant gameplay est −Z** (convention Godot). Les scènes de `visuals/` compensent l'orientation des modèles.

**Caméra par-dessus l'épaule (G2-UX).** Le pivot de `CameraRig` est à hauteur des yeux ; la caméra est décalée de `shoulder_offset` (0,85 m) vers la droite et `shoulder_height` (0,15 m) vers le haut, puis reculée par le `SpringArm3D` : le joueur est à gauche de l'écran, le réticule (centre de l'écran, `ui/hud/crosshair.gd`) reste libre. Collision avec le décor : le décalage latéral est raccourci par un rayon pivot → épaule, le recul par la sphère du `SpringArm3D` (couche WORLD, joueur exclu). `get_aim()` = **rayon du réticule** : origine = caméra, direction = avant de la caméra (recalé sur yaw / pitch au moment de l'appel). Le serveur part de ce rayon pour trouver le point visé, puis le projectile part de `get_eye_position()` (hauteur locale du pivot, jamais la position monde du rig) vers ce point (§9, §11.1) : la direction de tir est recalculée œil → point, jamais copiée du rayon caméra (décalé de ~0,85 m à l'épaule, il ferait manquer une cible de 20 cm à 5 m comme à 30 m). Le réticule (`ui/hud/crosshair.gd`) a un **point central** de 3 px sur contour sombre (livre ouvert : dans l'anneau doré ; livre fermé : entre les quatre traits) : c'est le pixel visé. `CameraRig.get_camera()` expose la caméra (tests, projection). Réglages lus à `activate()` puis à chaud (`Settings.value_changed`) : `fov` (champ de vision de la caméra), `mouse_sensitivity` (multiplicateur de l'export `mouse_sensitivity` ; `look_by(relative)` applique un mouvement de souris) et `invert_y` (inverse le tangage).

```gdscript
class_name Player extends CharacterBody3D
const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
var peer_id: int                          # = name.to_int(), fixé dans _enter_tree
var rest_site: StringName                 # ville de la dernière taverne où le joueur s'est reposé (&"" = aucune)
var last_town: StringName                 # dernière ville visitée (jamais vide : ville d'apparition au départ)
@onready var hurtbox: Hurtbox             # zone &"body" (T20, R1 B4) : les monstres frappent par elle, jamais get_node("Hurtbox")
@onready var health: Health
@onready var book: Book
@onready var equipment: Equipment
@onready var crafter: Crafter
@onready var interactor: Interactor
@onready var melee: MeleeAttack
@onready var target_selector: TargetSelector
@onready var camera_rig: CameraRig
func is_local() -> bool
func get_eye_position() -> Vector3
func get_aim() -> Dictionary              # {"origin": Vector3, "dir": Vector3} — rayon caméra, joueur local
func set_input_blocked(blocked: bool) -> void
func teleport(pos: Vector3) -> void       # SERVEUR → RPC vers le propriétaire ; position non finie refusée (push_error) ; devient la référence de la validation du déplacement (§7.1)
func get_stat(stat: StringName, base: float) -> float   # délègue à equipment + buffs
func request_respawn(choice: StringName) -> void        # CLIENT : &"tavern" ou &"cemetery"
const ACTION_HOLD_S := 0.4                # durée pendant laquelle un geste (cast, attack) occupe anim_state
var anim_state: StringName                # publié par OwnerSync ; le setter joue l'animation chez tous les pairs (§8.3)
var cast_card_id: StringName              # publié par OwnerSync : carte en cours de lancer (&"" hors geste) ; visuel seulement
func play_action(action: StringName, card_id: StringName = &"") -> void   # PROPRIÉTAIRE : &"cast" ou &"attack" ; geste bref, puis retour au déplacement
func to_dict() -> Dictionary              # position, hp, rest_site, last_town, book, equipment
func from_dict(d: Dictionary) -> void     # SERVEUR. Ordre : livre, équipement (validé contre le livre ; recalcule max_hp), hp = clamp(sauvegardé, 0, max_hp courant), position (locale + teleport vers le propriétaire, sinon OwnerSync l'écrase) — G1. T20 : rest_site / last_town inconnus de WorldDef écartés (push_warning ; rest_site → &"", last_town gardé) ; sauvegardé mort (hp ≤ 0) → §8.2
## Accroche de test (T20, R1 B14) : remplace World.get_respawn_position, signature (site_id, kind) -> Vector3 ;
## World.NO_POSITION simule un site introuvable. Vide (défaut, jeu) = Game.get_world(). Jamais posée hors tests.
var respawn_position_provider: Callable
```

### 8.3 Animation du joueur, arme en main

Mêmes principes que pour les monstres (§14.4) : un visuel qui porte ses animations, des noms fixes, des primitives d'abord, un modèle Blender ensuite.

**Contrat du visuel** `visuals/characters/player.tscn` :
- **un seul** `AnimationPlayer`, trouvé par `find_child("AnimationPlayer", true, false)` ;
- animations **obligatoires** : `idle`, `walk`, `sprint` (les trois se bouclent), `cast` (lancer d'une carte), `attack` (coup d'arme) ;
- animations **facultatives** : `jump` (pose en l'air, tenue), `death` (chute, dernière pose tenue). Absentes → `idle` pour le saut, bascule par interpolation pour la mort ;
- `cast` et `attack` durent 0,5 s ; **le geste part à l'image 3 (0,125 s)** : avant, le bras s'arme ; à l'image 3, il est tendu vers l'avant ;
- un nœud **`hand_r`** (`Node3D`) quelque part sous la racine : la main droite, qui suit les animations. En primitives : un `Node3D` animé ; avec un modèle : un `BoneAttachment3D` nommé `hand_r` sur l'os `hand_r`.
- Les noms sont ceux de `anim_state`, déjà publiés par le contrôleur : on ne les renomme pas (`sprint`, pas `run`).

**Qui pose `anim_state`.** Toujours le **propriétaire** (comme la position) ; `OwnerSync` le publie, le setter joue l'animation chez tous les pairs. Aucune règle serveur ne change, aucun RPC n'est ajouté.

| Situation | `anim_state` | Posé par |
|---|---|---|
| immobile, marche, sprint, en l'air | `idle`, `walk`, `sprint`, `jump` | le contrôleur de déplacement (existant) |
| une carte vient d'être utilisée | `cast` pendant `ACTION_HOLD_S` | `Book.card_used(card_id)` (carte acceptée par le serveur, hors cartes d'équipement) → `play_action(&"cast", card_id)` |
| coup d'arme demandé | `attack` pendant `ACTION_HOLD_S` | `MeleeAttack.request_attack` → `play_action(&"attack")` |
| mort, puis réapparition | `death`, puis `idle` | les RPC de mort et de réapparition reçus par le propriétaire |

Pendant `ACTION_HOLD_S`, le déplacement ne remplace pas le geste ; ensuite l'état revient à celui du déplacement. Un même geste redemandé pendant ce délai se rejoue chez le propriétaire seulement (acceptable). Le joueur peut marcher pendant un geste : dans cette phase le geste prend tout le corps, il n'y a pas de mélange haut et bas du corps.

**Calage du lancer.** Le serveur fait apparaître le projectile au moment où il accepte la carte ; le geste commence au même moment chez le propriétaire (à la réception du résultat) et le bras est tendu 0,125 s plus tard. L'éclat de départ du projectile (§11.2) couvre cet écart. C'est purement visuel.

**Arme en main : oui.** `HandAnchor` suit `hand_r` (copie de la transformation à chaque image) et porte une instance de `CardDef.held_visual` de l'arme équipée (`Equipment.weapon_card_id`, déjà répliqué) ; champ vide ou rien d'équipé → rien en main.

**Prise en main.** `hand_r` garde la pose de l'os (aucune rotation imposée dans `visuals/characters/player.tscn` : la main reste dans l'axe du bras). Son repère : **+Y le long de l'avant-bras, du poignet vers les doigts** (bas au repos), **−Z devant le bras** (avant au repos), +X vers le corps ; le poing est à (0 ; 0,06 ; 0). Les modèles d'objets (`assets/models/items/`) ont le manche le long de +Y, l'origine au bout du manche et la lame vers −Z : c'est le nœud `Model` de chaque scène `visuals/items/<objet>.tscn` qui porte la prise en main, propre à l'objet. Hache et pioche : manche vers l'avant, 25° sous l'horizontale, tenu à 8 cm du bout, tranchant vers le bas ; épée : de même, tranchants en haut et en bas ; faux : manche vers l'avant et le haut (40°), lame en haut vers l'avant ; torche : vers l'avant et le haut (55°) ; canne à pêche : vers l'avant et le haut (35°), moulinet dessous ; fronde : tenue par les nœuds des lanières, poche pendante. Contrôle : `tests/visuals/test_held_grip.gd`.

**Objet tenu pendant un lancer.** Règle générale, pas propre à une carte : `play_action(&"cast", card_id)` pose aussi `cast_card_id`, vidé à la fin du geste (`ACTION_HOLD_S`). Chez tous les pairs, tant que `cast_card_id` désigne une carte qui a un `held_visual`, `HandAnchor` montre cet objet **à la place** de l'arme équipée ; ensuite l'arme revient. Aujourd'hui seule la Fronde s'en sert (`visuals/items/sling.tscn`) : on la voit en main le temps du tir. `cast_card_id` est purement visuel : le serveur ne le lit jamais.

Raison de tenir l'arme en main : le nœud et la réplication existent déjà, il ne manque qu'un champ de données, et un coup d'arme sans arme visible ne se lit pas. Concerne les cartes de l'emplacement d'arme : hache, épée, faux, pioche, cannes à pêche, torche. La Fronde n'est pas une arme équipée (elle se lance depuis le livre) : elle n'apparaît en main que pendant le geste.

Un visuel sans `AnimationPlayer`, sans animation obligatoire ou sans `hand_r` → un seul `push_warning`, aucun plantage (l'arme reste alors à la position fixe de `HandAnchor`).

### 8.2 Mort et réapparition
À 0 PV, le joueur tombe, ses entrées sont coupées et l'écran de mort propose **un choix** (`Events.death_screen_requested({"tavern": nom ou "", "cemetery": nom, "timeout_s": 15})`). Les noms sont les `SiteDef.display_name` (`WorldDef.find_site`), le délai et les parts de PV viennent de `WorldDef` (`respawn_timeout_s`, `tavern_hp_ratio`, `cemetery_hp_ratio`) ; le serveur rend les PV par `Health.revive(ratio)` :

| Choix | Disponible si | Lieu | PV au retour |
|---|---|---|---|
| **Taverne** | le joueur s'est déjà reposé dans une taverne (`rest_site` non vide) | taverne de `rest_site` | 100 % |
| **Cimetière** | toujours | cimetière de `last_town` | 50 % |

Sans réponse après 15 s : cimetière. Aucune carte n'est perdue. Le serveur valide le choix (un client ne peut pas choisir la taverne sans `rest_site`) et calcule la position avec `World.get_respawn_position`.

Règles de robustesse (T20, R2 S2/S3/M9) :
- **Jamais bloqué mort.** Un joueur sauvegardé mort (déconnecté sur l'écran de mort) revient à la reconnexion au **cimetière de `last_town` avec 100 % de ses PV** (`Player.from_dict`), sans écran de mort.
- Site de réapparition introuvable (`World.NO_POSITION`) → même lieu (taverne ou cimetière) de `WorldDef.spawn_site` ; si lui aussi est introuvable, la réapparition échoue, le joueur en est averti et une nouvelle tentative au cimetière part après `Player.RESPAWN_RETRY_S` (1 s).
- `_req_respawn` refuse (et journalise) : demande au nom d'un autre joueur, joueur vivant (ni soin ni téléportation), seconde demande, choix inconnu, taverne sans `rest_site`. Les deux derniers refus, et une réapparition différée, sont envoyés au propriétaire : `Player._cl_respawn_refused(text)` → `Events.respawn_refused(text)`.
- Une minuterie d'échéance ne vaut que pour sa mort (`_death_serial`) : celle d'une mort précédente est ignorée.
- **L'écran de mort ne se ferme que sur `Events.death_screen_closed`** (émis par `Player._cl_respawn`, réapparition reçue) : après un choix (boutons grisés, pas de seconde demande) ou à l'échéance, il attend ; `Events.respawn_refused` affiche le refus et rend les choix. Il n'émet jamais `death_screen_closed` lui-même. Se reposer coûte des Jenny (dialogue du tavernier : `TakeCardAction` puis `RestAction`, qui soigne et fixe `rest_site`) : la taverne est le bon choix si l'on a payé, le cimetière est le filet de sécurité gratuit. Chaque ville a donc une taverne **et** un cimetière.

### 8.1 Entrées (toutes définies par T0, en **touches physiques** pour que ZQSD fonctionne sur un clavier AZERTY)
| Action | Touche | Remarque |
|---|---|---|
| `move_forward/back/left/right` | W A S D physiques (= Z Q S D en AZERTY) | |
| `jump` / `sprint` | Espace / Maj | |
| `interact` | E | |
| `book_toggle` | **Clic droit** | Ouvre ou ferme le livre (mode combat, §9.4) |
| `book_browse` | B | Livre complet, curseur libre (§9.4) |
| `card_slot_1` … `card_slot_9` | 1 … 9 | Livre ouvert : **lance** directement la carte de cet emplacement de la barre rapide |
| `card_use` | Clic gauche | Livre ouvert : relance la carte sélectionnée (la dernière lancée) |
| `attack` | Clic gauche | Livre fermé : coup de l'arme équipée |
| `card_next` / `card_prev` | Molette | Livre ouvert : change l'emplacement sélectionné de la barre rapide |
| `target_next` / `target_prev` | Tab / Maj+Tab | Cible le monstre suivant / précédent (§11.1) |
| `target_pick` | Clic molette | Cible le monstre sous le réticule ; en curseur libre, un clic gauche sur un monstre fait de même |
| `map_toggle` | M | Ouvre ou ferme la grande carte (curseur libre) ; refusée si un autre panneau à curseur libre est ouvert |
| `quest_log_toggle` | J | Ouvre ou ferme le journal des quêtes complet (curseur libre, §9.2) ; mêmes refus que la carte |
| `ui_cancel` | Échap | Voir l'ordre ci-dessous |

**Échap, un seul arbitre** (`hud.gd`), dans cet ordre : (0) l'écran de mort est ouvert → rien (il ne se ferme pas sur Échap) ; (1) un panneau à curseur libre est ouvert (livre complet, dialogue, commerce, options, menu pause, grande carte, journal des quêtes) → `Events.ui_close_requested`, il se ferme ; (2) sinon, une cible est sélectionnée → elle est abandonnée ; (3) sinon, le livre est ouvert → il se ferme ; (4) sinon → le **menu pause** s'ouvre (`PauseMenu.open()`). Les panneaux ne lisent pas Échap eux-mêmes : ils écoutent `ui_close_requested`. Seule exception : pendant une capture de touche, le menu Options garde Échap pour annuler la capture (`_input`, avant l'arbitre).

**Le menu pause est le point d'entrée** (pour qui ne connaît pas ses touches) : boutons « Livre », « Journal des quêtes », « Carte », chacun avec la touche actuelle de son action (« Carte  [M] », relue sur `Settings.bindings_changed`). Un clic émet `PauseMenu.panel_requested(action)` ; `hud.gd` passe par **le même chemin que la touche** (`_toggle_panel(action)` : `book_browse` → livre complet, `quest_log_toggle` → journal, `map_toggle` → carte), ouvre le panneau **puis** ferme la pause : la source `&"pause"` n'est rendue qu'après, le curseur reste libre sans à-coup. La touche d'un panneau pressée pendant la pause fait de même. **Échap sur un panneau ouvert depuis la pause le ferme et rend le jeu** (comme s'il avait été ouvert par sa touche) : pas de retour à la pause, qu'un nouvel Échap rouvre. Bouton **« Menu (Échap) »** du HUD (`ui/hud/hud_menu.gd`, en haut à gauche, sous les panneaux du dessus : pause, mort, Options) : cliquable dès que le curseur est libre ; il ferme le panneau ouvert (`ui_close_requested`) et ouvre la pause, la source `&"hud_menu"` tenue le temps du passage (pas d'à-coup). L'écran de mort reste prioritaire : il ferme la pause, et ni la touche, ni le bouton du HUD, ni un bouton de la pause n'ouvrent quoi que ce soit tant qu'il est ouvert.

Menu pause → Options : « Options » masque la pause **sans rendre sa source `&"pause"`** (le curseur reste libre, aucun à-coup) et ouvre les Options ; quand elles se ferment (Échap ou « Fermer », signal `closed`), la pause réapparaît, à l'image suivante : la même pression d'Échap ne la ferme donc pas. Échap sur la pause la ferme (comme « Reprendre »).

**Pourquoi le clic gauche ne cible pas en mode combat** : il est réservé au lancer. Si un clic sur un monstre le ciblait, le premier clic sur un cyclope le sélectionnerait, et une cible sélectionnée est toujours visée au centre du corps (§11.1) : l'œil deviendrait impossible à viser. D'où `target_pick` sur le clic molette.

**Toutes les touches sont modifiables** dans l'onglet « Touches » du menu Options (`ui/options/options_menu.tscn`, ouvert depuis le menu principal et, en jeu, depuis le menu pause) par `Settings.rebind` (§4.8). Les valeurs ci-dessus sont les valeurs par défaut de `project.godot`.

---

## 9. Book (inventaire unique)

Le livre est le seul inventaire. État serveur, copie chez le propriétaire, simple booléen `is_open` visible de tous. Il a deux parties, comme dans Greed Island : des **pages numérotées** (une par carte numérotée, réservée à cette carte) et **45 emplacements libres**. Remplir toutes les pages numérotées est le but du jeu (§9.3).

```gdscript
class_name Book extends Node
const FREE_CAPACITY := 45                              # emplacements libres (piles) ; les pages numérotées viennent en plus
const QUICK_SLOTS := 9                                 # emplacements de la barre rapide = page Favoris
const SOURCE_START := &"start"                         # source de la dotation de départ (Game) : seules ces cartes passent en favori (ajout G1)
signal changed                                         # contenu modifié (serveur et propriétaire)
signal open_changed(is_open: bool)                     # tous les pairs
signal selection_changed(slot: int)                    # local : emplacement sélectionné de la barre rapide (0 à 8)
signal favorites_changed                               # serveur et propriétaire
signal use_result(uid: int, ok: bool, reason: StringName)   # propriétaire
signal progress_changed(owned: int, total: int)        # pages numérotées remplies / total (serveur et propriétaire)
var completed: bool                                    # vrai dès que le livre a été complet une fois (sauvegardé)
var is_open: bool                                      # répliqué par ServerSync ; le setter émet open_changed
var selected_slot: int = 0                             # local ; dernier emplacement lancé ou choisi à la molette
# Lecture (serveur et propriétaire)
func get_stacks() -> Array[CardStack]
func get_stack(uid: int) -> CardStack
func count_of(card_id: StringName) -> int
func has_card(card_id: StringName, count: int = 1) -> bool
func has_tag(tag: StringName) -> bool
func cooldown_left(uid: int) -> float
func get_page(number: int) -> CardStack                # null si la page est vide
func get_free_stacks() -> Array[CardStack]             # triés : catégorie (ordre de CardDef.category ci-dessous) puis nom
func get_favorites() -> Array[StringName]              # QUICK_SLOTS entrées ; &"" = emplacement vide
func uid_for_card(card_id: StringName) -> int          # pile à utiliser pour cette carte (libre d'abord, page en dernier) ; -1 si aucune
func get_progress() -> Vector2i                        # (pages remplies, total)
func free_slots_left() -> int
func removed_card_id(uid: int) -> StringName           # SERVEUR, pendant une mutation : carte de la pile uid qui vient de quitter le livre (&"" sinon) ; sert à Equipment (ajout G1)
func room_for(card_id: StringName) -> int              # exemplaires encore acceptés (page réservée comprise) : à consulter AVANT tout retrait (§9.3 règle 5) ; ajout G1
func notify_full(card_id: StringName) -> void          # SERVEUR : prévient le propriétaire que le livre est plein (carte nommée) ; add_card et GiveCardEffect (T20, ex-_notify_full)
# Mutations SERVEUR
func add_card(card_id: StringName, count: int = 1, source: StringName = &"") -> int   # nombre réellement ajouté
func remove_card(card_id: StringName, count: int = 1) -> bool
func remove_stack(uid: int) -> void
func set_open(open: bool) -> void
func to_dict() -> Dictionary
func from_dict(d: Dictionary) -> void
# Demandes CLIENT (propriétaire)
func request_set_open(open: bool) -> void
func request_use(uid: int, aim_origin: Vector3, aim_dir: Vector3, target_net_id: int = 0) -> void
func use_slot(slot: int) -> void                       # lance le favori de cet emplacement : visée de Player.get_aim(), cible de TargetSelector ; sélectionne l'emplacement
func use_stack(uid: int) -> void                       # même requête que use_slot pour la pile uid, sans favori ni sélection (boutons Utiliser / Équiper du livre complet)
func request_set_favorite(slot: int, card_id: StringName) -> void   # &"" = vider ; un card_id déjà favori ailleurs est déplacé
func request_discard(uid: int, count: int) -> void     # jeter des cartes pour faire de la place
func select_slot(slot: int) -> void
func select_step(step: int) -> void                    # molette ; saute les emplacements vides
```
Raisons d'échec (`use_result.reason`) : `&"closed"`, `&"missing"`, `&"cooldown"`, `&"expired"`, `&"range"` (dont origine de visée non finie), `&"bad_dir"` (`aim_dir` nulle ou non finie, T20), `&"dead"`, `&"not_usable"`, `&"conditions"`, `&"effect_failed"`, `&"no_target"` (cible inconnue, morte, ou `target_net_id` négatif), `&"no_los"` (pas de ligne de vue). Chaque refus est journalisé par `_req_use` (`push_warning` : raison, joueur, uid, carte, cible ; §7.4) ; `_cl_use_result` ne part que vers le propriétaire. Une demande d'un pair qui n'est pas le propriétaire (`_req_set_open`, `_req_use`, `_req_set_favorite`, `_req_discard`, `_req_sync`) est refusée et journalisée sans réponse. `_req_discard` : uid inconnu ou quantité ≤ 0 → refus journalisé ; quantité > pile → la pile entière.

Déroulé d'un usage (serveur) : validations §7.4 → `use_conditions` → **cible** : si `target_net_id ≠ 0`, validation de la cible sélectionnée (§11.1) et visée du centre de son corps (`locked = true`) ; sinon rayon serveur le long de la visée caméra, puis contrôle de ligne de vue et de portée depuis l'œil (§7.4) (toujours, même pour une carte sans ciblage : il renseigne `target_kind` / `target_id` / `zone` de l'événement) → `EffectContext` → si `UseMode.INSTANT`, `can_apply` de **tous** les effets, puis `apply` de chacun (T20 : un effet inapplicable refuse l'usage avant qu'aucun n'ait agi — pas de bonus gratuit répété avec une carte jamais consommée ; tout échec est journalisé avec la carte et l'index de l'effet) ; si `UseMode.EQUIP`, `equipment.toggle(uid)` → consommation → `_cl_sync` au propriétaire → `card_used`.

Consommation : `charges = 0` → rien (définitive). `charges = 1` → la pile perd un exemplaire, et disparaît à zéro. `charges > 1` → `charges_left` décroît, la carte disparaît à zéro. Un usage refusé ou un effet qui échoue ne consomme rien. L'expiration (`lifetime_s`) est vérifiée par une minuterie serveur d'une seconde ; une carte qui ne s'use qu'équipée ne décompte qu'en main (§9.5).

Livre plein : voir §9.3.

`Book.from_dict` écarte avec avertissement les piles vides ou négatives, réattribue un uid nul ou en double (`next_uid` toujours au-delà du plus grand uid chargé) et vide un favori inconnu, non utilisable ou en double (un favori d'une carte absente du livre reste : emplacement épuisé). Il n'émet jamais `book_completed` : un livre rechargé déjà complet ne rejoue pas la victoire. `Book.from_dict` ne touche pas à l'équipement : l'équipement est confronté au livre lors de son propre chargement (`Equipment.from_dict`), qui suit toujours celui du livre (G1).

### 9.4 Modes du livre, barre rapide et page Favoris

**Trois états, côté client :**

| État | Entrée | Curseur | Ce qu'on fait |
|---|---|---|---|
| Livre fermé | — | capturé | Se déplacer, frapper avec l'arme équipée (clic gauche). Barre rapide visible mais **grisée**. |
| **Mode combat** (livre ouvert) | `book_toggle` (clic droit) | capturé | 1 à 9 lancent la carte de l'emplacement ; clic gauche relance la carte sélectionnée ; molette change la sélection. |
| **Livre complet** | `book_browse` (B) | libre | Pages numérotées, progression x / N, équipement, emplacements libres, détail et usage de chaque carte ; utiliser, équiper, mettre en favori, jeter ; glisser une carte vers un favori (page Favoris ou barre rapide du HUD) ou vers un emplacement d'équipement. Ouvre le livre s'il était fermé ; à la fermeture on reste en mode combat. `Events.ui_blocking_changed(true)` pendant ce temps. |

**Page Favoris = barre rapide.** La première page du livre est la page Favoris : `QUICK_SLOTS` (9) emplacements, affichés en permanence en bas de l'écran.
- Un favori est une **référence par `card_id`**, pas une pile : la carte ne quitte ni sa page ni son emplacement libre. Il survit donc à l'épuisement.
- L'emplacement affiche la quantité possédée (`count_of`), la recharge, les charges. Quantité zéro → emplacement grisé, conservé ; il se rallume dès qu'on réobtient la carte.
- Lancer un favori : `use_slot(slot)` → `uid_for_card(card_id)` → `request_use`. Le serveur consomme les doublons d'abord, la page en dernier (§9.3).
- Seules les cartes utilisables (`use_mode ≠ NONE`) peuvent être mises en favori. Une carte d'équipement en favori se bascule d'une touche. Un favori refusé (emplacement hors limites, carte inconnue ou non utilisable) est journalisé et l'état réel repart chez le propriétaire (`favorites_changed`, `_cl_sync` s'il est distant) : son interface oublie le favori refusé (T20).
- **Cartes de départ** : les cartes utilisables de `WorldDef.starting_cards` sont mises en favori automatiquement, dans l'ordre, à la création du joueur. Aucun autre ajout automatique.
- **Les favoris sont tenus par le serveur**, dans `Book` (`to_dict`), synchronisés au propriétaire par le même `_cl_sync` et sauvegardés avec le joueur. Raison : le serveur doit de toute façon les remplir à la création du joueur, ils suivent le personnage d'un poste à l'autre, et cela n'ajoute ni fichier ni canal. (Les touches, elles, sont un réglage du poste : `Settings`, côté client.)

**Agir depuis le livre complet** (`BookUI`, aucune règle nouvelle : tout passe par les demandes existantes de `Book`).
- **Panneau de détail** (colonne de droite) : la carte survolée, sinon celle choisie d'un clic — nom, page, rang, catégorie, mode, exemplaires, « équipée (Main) », description, ligne **Usage** et avertissement de page vidée. La ligne Usage est **dérivée des données** par `ui/book/card_usage.gd` : `use_mode`, ciblage et mode de visée d'une carte AIM (`CardUsage.aim_text` : « Visée libre : vise au réticule (le point central), la cible sélectionnée n'est pas suivie. » ou « Autoguidé : suit la cible sélectionnée (Tab) et la touche au corps ; sans cible, part vers le réticule. »), effets (`HealEffect`, `BuffEffect`, `SpawnProjectileEffect`, `GiveCardEffect`, `ReturnEffect`), `charges`, `lifetime_s`, `cooldown_s`, `equip_slot`, `WeaponDef`, `stat_mods` ; pour une carte `NONE` : recettes **visibles** dont un `tool_tags` est un de ses tags (« Passive — … l'établi du boulanger (Blémont) s'en sert pour Farine de blé »), recettes qui la consomment, trocs et rachats des magasins (nommés par le PNJ dont le dialogue porte l'`OpenTradeAction` de la station), monnaie (`WorldDef.currency_card`). Une recette `hidden` n'est jamais citée. Seuls les noms des cinq établis (`baker_bench`, `kitchen`, `forge`, `stonecutter`, `fusion_altar`) sont une table de l'interface (`CardUsage.STATION_LABELS`) ; un test exige que toute station des recettes ait un nom lisible.
- **Actions de la carte choisie** (une carte seulement survolée n'a pas de boutons) : « Utiliser » (`INSTANT`) ou « Équiper (Main) » / « Déséquiper » (`EQUIP`) → `Book.use_stack(uid)`, **même requête que la barre rapide** (visée de `Player.get_aim()`, cible du `TargetSelector`) : le serveur valide comme d'habitude (livre ouvert — le livre complet l'ouvre —, recharge, conditions, cible…) et la réponse `use_result` s'affiche dans le panneau (« « Pain » : Carte en recharge. », textes `QuickBar.REASON_TEXT`). « Ajouter aux favoris » (premier emplacement vide ; barre pleine → raison dite, rien remplacé) / « Retirer des favoris » → `request_set_favorite`. « Jeter… » avec confirmation. **Double-clic** = action principale.
- **Bande Équipement** : sept emplacements (Main, Tête, Torse, Amulette, Bottes, Ceinture, Gants) montrant la carte équipée (badge « ÉQ ») ; y déposer une carte équipable de cet emplacement l'équipe (même `use_stack`) ; mauvais emplacement ou carte non équipable → raison dite.
- **Refus expliqués** : glisser une carte `NONE` (matériau, outil passif comme la Meule) ne démarre aucun glisser mais affiche une bulle près du curseur et la même ligne dans le panneau (« « Meule à main » ne s'utilise pas directement : gardez-la dans votre livre. ») ; rien n'est envoyé.
- **Barre rapide du HUD** : `HUD` appelle `BookUI.attach_quick_bar(QuickBar)`. Pendant le livre complet, le livre se range au-dessus de la bande de la barre rapide (le voile ne la couvre pas ; hauteur calculée comme la barre se place : 14 px + `QuickBar.SLOT_SIZE.y` à l'échelle du HUD) et ses emplacements passent en `MOUSE_FILTER_STOP` avec le glisser-déposer de la page Favoris : y déposer une carte = `request_set_favorite(i, id)`, glisser un favori hors de la barre = le retirer. Livre complet fermé : emplacements rendus en `MOUSE_FILTER_IGNORE`. `quick_bar.gd` n'a rien de propre au livre complet.

**Rangement automatique des emplacements libres.** Aucun rangement manuel : les piles identiques s'empilent seules et `get_free_stacks()` les renvoie triées par catégorie (`combat`, `tool`, `equipment`, `food`, `material`, `special`) puis par nom. L'ordre manuel est une extension future.

### 9.3 Pages numérotées, emplacements libres, but du jeu

**Données.** Une carte est numérotée si `CardDef.number ≥ 0` ; ce numéro est celui de sa page. Les numéros sont uniques et contigus à partir de 0 (`Db.numbered_cards()`). Toutes les autres cartes sont libres (`number = -1`). La liste des cartes numérotées du premier concept (20 pages, n° 000 à 019) est dans `docs/CARDS.md` §2.7. Ajouter une page = donner un numéro à une carte ; aucun code.

**Règles** (appliquées par le serveur, dans `Book`) :
1. **Rangement automatique.** Dès que le joueur possède au moins un exemplaire d'une carte numérotée, **un** exemplaire occupe sa page (`in_page = true`, `count = 1`). La page est réservée : le premier exemplaire d'une carte numérotée a donc toujours de la place, même emplacements libres pleins.
2. **Doublons.** Tout exemplaire supplémentaire va dans les emplacements libres, où il s'empile normalement (`stack_max`). Les cartes libres ne vont que là.
3. **Consommation.** Recettes, fusions, échanges, PNJ et usages prennent d'abord dans les emplacements libres ; la page n'est entamée qu'en dernier. Si l'exemplaire de la page est consommé, jeté ou perdu et qu'un doublon existe, il remonte aussitôt dans la page.
4. **Progression.** Une page vide ne compte pas : utiliser ou fusionner son **dernier** exemplaire fait reculer la progression. Pour compléter le livre il faut détenir les 20 cartes en même temps (donc refaire les ingrédients consommés par une fusion). Une carte équipée reste dans le livre et compte.
5. **Livre plein.** Si les 45 emplacements libres sont pris et que la carte ne peut ni s'empiler ni aller dans sa page, `add_card` renvoie moins que demandé et le joueur est prévenu (`Game.notify`, carte nommée) ; l'artisanat et les achats sont refusés **avant** de retirer quoi que ce soit. Le joueur fait de la place avec `request_discard`. Rien n'est perdu en silence.
6. **Durée.** Une carte numérotée n'a jamais de `lifetime_s` (elle ne pourrait pas rester en page) : vérifié par `Db.validate()`.

**But du jeu.** `get_progress()` = (pages remplies, total). Quand toutes les pages sont remplies pour la première fois : `completed = true` (sauvegardé), événement `book_completed`, annonce à tous les joueurs, `Events.book_completed_local` chez le propriétaire (écran de victoire). La partie continue ; perdre une carte ensuite n'annule pas la victoire.

**Compatibilité future (aucun code maintenant).** Un échange entre joueurs, puis un hôtel des ventes, se feront côté serveur par retrait d'une pile dans un livre et ajout dans un autre : rien ne s'y oppose (les `uid` sont locaux à chaque livre et réattribués à l'arrivée, `CardStack.to_dict` transporte charges et expiration, les sauvegardes sont toutes sur le serveur ; il suffira d'ajouter une paire `take_stack` / `put_stack` et, pour l'hôtel des ventes, un fichier de sauvegarde du monde). Une limite d'exemplaires par carte dans le monde, comme dans Greed Island, serait un champ `CardDef.world_limit` et un compteur dans `WorldState`.

### 9.5 Cartes qui ne s'usent qu'équipées (Torche)

`CardDef.lifetime_while_equipped = true` (exige `lifetime_s > 0` et une carte équipable : `Db.validate`). Retour de recette : une torche rangée se consumait dans le livre. Règle : elle **ne brûle qu'en main** (équipée = allumée).

- **État par pile.** `lifetime_s > 0` interdit l'empilement : chaque torche est sa propre pile (`count = 1`), avec son propre temps. Deux états exclusifs : **rangée** = `expires_at = 0`, `left_s` = secondes restantes figées ; **en main** = `expires_at` = échéance serveur, `left_s = 0`. Jamais les deux : pas de double décompte. Obtenue : rangée, `left_s = lifetime_s`.
- **Serveur seul juge.** `Book.sync_lifetimes()` (idempotente) accorde ces piles à l'équipement : équipée et figée → `expires_at = maintenant + left_s` ; rangée et en cours → `left_s = expires_at − maintenant`. `Equipment` l'appelle après chaque changement (`toggle`, `unequip_uid`, expiration, chargement) ; si une pile change, le livre émet `changed` et repart chez le propriétaire (`_cl_sync`). Une torche rangée après son échéance (avant la minuterie) n'est jamais figée : elle expire normalement. L'expiration en main est celle de toute carte à durée : minuterie d'une seconde, retirée de la main (`card_equipped` faux), message « « Torche » a expiré. ».
- **Plusieurs torches.** Seule celle en main brûle. Une recette ou un PNJ qui prend une torche (Boule de feu) prend une torche rangée d'abord, **la plus entamée** (ordre de consommation : petites piles, puis temps restant croissant, puis la pile équipée, puis la page) ; la touche de la barre rapide vise la torche en main, sinon la plus entamée.
- **Sauvegarde, déconnexion.** `Book.to_dict` écrit pour une torche en main, en plus d'`expires_at`, son temps restant à cet instant (`left_s`). Au chargement (serveur), `Book.from_dict` remet toute torche à l'état figé, puis `Equipment.from_dict` rallume celle en main : le temps passé hors ligne ne compte pas. **Ancien format** (sans `left_s`, torche décomptée depuis l'obtention) : le temps restant est calculé à l'instant du chargement (`expires_at − maintenant`) et figé ; déjà écoulé → aucune valeur négative, la torche expire à la minuterie suivante.
- **Mort.** Une torche en main continue de brûler jusqu'à la réapparition (elle reste équipée). L'artisanat qui annule (retour arrière) rend une carte neuve, comme pour toute carte à durée.
- **Client.** Le badge de temps (barre rapide, livre complet) montre le temps restant figé grisé, précédé d'un signe pause, sans décompte ; en main, il décompte (`CardStyle.time_paused`, `CardView.corner_paused`). Le détail affiche « Durée en main : 5:00 ».

### 9.1 Visuel
`BookVisual` (`systems/book/book_visual.gd`, `class_name BookVisual extends Node3D`) écoute `Book.open_changed` : à l'ouverture, matérialisation (échelle 0 → 1, 0,35 s) et lévitation devant le torse (oscillation verticale ±3 cm, légère rotation) ; à la fermeture, effet inverse puis masquage. Visible de tous les joueurs. Aucune logique de jeu dans ce script.

Placement (G2-UX) : tant qu'il est ouvert, le livre est posé dans le **repère de visée** (lacet + inclinaison) depuis l'œil : `aim_offset` (0,6 m à droite, 0,5 m sous l'œil, 0,55 m devant), pages basculées de `face_camera_deg` vers la caméra, agrandi de `display_scale`. Repère = caméra chez le propriétaire, `Player.aim_dir` (déjà répliqué) chez les autres pairs : aucun champ réseau ajouté. À l'écran du propriétaire, il reste au même endroit quel que soit le regard : sous le réticule, à sa gauche, devant l'épaule droite, sans le masquer. `BookAnchor` garde sa position de contrat ; elle ne sert plus qu'hors d'un `Player` (tests, aperçu).

### 9.2 Interface
Arbre figé de `ui/hud/hud.tscn` (T0) : `HUD (CanvasLayer, hud.gd)` avec les instances `QuickBar` (`ui/hud/quick_bar.tscn`), `TargetFrame` (`ui/hud/target_frame.tscn`), `BookUI` (`ui/book/book_ui.tscn`), `DialogueUI` (`ui/dialogue/dialogue_ui.tscn`), `TradeUI` (`ui/trade/trade_ui.tscn`), `QuestLog` (`ui/quest_log/quest_log.tscn`), `InteractPrompt` (`ui/hud/interact_prompt.tscn`), `Toast` (`ui/hud/toast.tscn`), `DeathScreen` (`ui/hud/death_screen.tscn`), `OptionsMenu` (`ui/options/options_menu.tscn`). Chaque sous-scène a une racine `Control` plein écran (`mouse_filter` = ignorer) que son propriétaire remplit ; réticule, barre de vie et indicateur jour/nuit se construisent dans ces sous-scènes ou par code dans `hud.gd`. `hud.gd` ajoute aussi par code (l'arbre figé ne change pas) `Crosshair`, `Minimap`, `FpsCounter`, `MapUI`, `QuestJournal` (`ui/quest_log/quest_journal.gd`), `HudMenu` (`ui/hud/hud_menu.gd`) et `PauseMenu` (`ui/pause/pause_menu.tscn`), et passe `QuestLog` juste sous `BookUI` (le livre complet le recouvre) ; ordre d'affichage, du dessous au dessus : … `QuestLog`, `BookUI`, … `MapUI`, `QuestJournal`, `HudMenu`, `PauseMenu`, `DeathScreen`, `OptionsMenu`.

**Briques partagées de l'interface.** `ui/ui_kit.gd` (statique) : `dim_overlay` (fond assombri plein écran qui bloque la souris), `full_center`, `margin_all`, `hud_scale` (échelle du HUD, 1 à 2 selon la hauteur / 720) et `unlink`. `ui/book/card_style.gd` : palette (`DARK` = fond sombre des pastilles) et `slot_key_text(i)` (touche d'un favori, sinon son numéro). `ui/map/map_marks.gd` : dessin des repères et données communes à la mini-carte et à la grande carte (`player_yaw`, `place_marks`, `npc_marks`, `zone_marks`, `player_mark`, `edge_point`, `label_rect`, `gold_frame` en cache ; `draw_npc`, `draw_zone`, `draw_edge_arrow`). Mini-carte : ne redessine que si le joueur a bougé (> 0,5 px), tourné (> 1°) ou si les données ou la touche changent. Invite d'interaction : texte recalculé sur changement de cible ou de touche, puis toutes les 0,2 s (l'indice dépend de l'état du joueur). `Interactor` : un seul parcours du groupe par image et direction du regard calculée sans raycast (lacet de la caméra seul).

Une carte se dessine à partir de `CardDef` seule (nom, numéro de page s'il y en a un, rang, description) ; l'icône est facultative.

- **`QuickBar`** (`ui/hud/quick_bar.tscn`) : toujours visible en bas de l'écran, 9 emplacements numérotés avec leur touche ; grisée livre fermé ; emplacement sélectionné mis en avant ; par emplacement : quantité, recharge, charges, temps restant, badge « équipée », grisé si épuisé. La carte sélectionnée affiche son nom et une ligne de description.
- **`BookUI`** (`ui/book/book_ui.tscn`) : le livre complet (`book_browse`), curseur libre, trois colonnes. À gauche, la page Favoris puis la grille des pages numérotées (page remplie = carte visible ; page vide = numéro seul, sans nom : le joueur ne sait pas d'avance ce qu'il cherche) ; au milieu, la bande Équipement puis les emplacements libres triés ; à droite, le panneau de détail et ses actions (§9.4 « Agir depuis le livre complet »). Compteur **« x / N »** et nombre d'emplacements libres restants toujours visibles. Une carte dont l'usage viderait sa page est signalée. Écran de victoire sur `Events.book_completed_local`.
- **`TargetFrame`** (`ui/hud/target_frame.tscn`) : en haut de l'écran, nom et barre de vie de la cible (`Events.target_changed`).
- **`OptionsMenu`** (`ui/options/options_menu.tscn`) : panneau à onglets (`TabContainer`) « Graphismes », « Son », « Contrôles », « Touches », réduit si l'écran ou l'échelle de l'interface l'imposent (contenu défilant). Les trois premiers sont **générés depuis le schéma de `Settings`** (§4.8 : `SECTIONS`, `get_option_keys`, `get_option_spec`) — aucune liste de réglages dans l'UI : `OptionButton` pour « choices », `HSlider` + valeur (« 75 % » si `percent`, sinon entier suivi de `unit` s'il est donné) pour un curseur, bouton à bascule « Activé / Désactivé » pour un booléen ; infobulle = `hint`. Onglet Graphismes : ligne « Préréglage » (Bas / Moyen / Haut / Ultra → `Settings.apply_quality_preset`) ; « Taille de la fenêtre » grisée hors mode fenêtré. Chaque onglet a « Par défaut » (`reset_section` ; Touches : `reset_defaults`). Les widgets suivent `Settings.value_changed` sans reboucler (`select`, `set_value_no_signal`, `set_pressed_no_signal`). Curseurs : la valeur affichée suit en direct, mais `Settings.set_value` (qui écrit le fichier) n'est appelé qu'au relâchement du glissement (`drag_ended`) ou sur un changement au clavier ; la molette fait défiler la liste, pas le curseur. Onglet Touches : clic → « Appuie sur une touche… », Échap annule la capture, une touche déjà prise est échangée. Contrat : `open()`, `close()`, `is_open()`, signal `closed`, écoute `Events.options_open_requested` / `ui_close_requested`, source de blocage `&"options"`, `begin_listening(action)`. Ouvert depuis le menu principal (bouton « Options ») et depuis le menu pause.
- **`PauseMenu`** (`ui/pause/pause_menu.tscn`, ajouté par code par `hud.gd`) : panneau à curseur libre (source `&"pause"`) ouvert par Échap quand rien d'autre n'est ouvert, ou par le bouton « Menu » du HUD (§8.1). Point d'entrée de tous les panneaux : « Reprendre  [Échap] », « Livre  [B] », « Journal des quêtes  [J] », « Carte  [M] » (touche actuelle de l'action, `KEYED_BUTTONS`, relue sur `Settings.bindings_changed` ; les trois panneaux passent par le signal `panel_requested(action)` et `hud.gd._toggle_panel`, §8.1), « Options » (voir §8.1 : retour à la pause à la fermeture des Options), « Quitter vers le menu principal » (`Net.leave()` : sauvegarde côté serveur, `main.gd` revient au menu sur `session_ended`) et « Quitter le jeu » (`Net.leave()` puis `get_tree().quit()`). L'hôte qui quitte avec d'autres joueurs connectés (`multiplayer.get_peers()`) confirme d'abord, dans le panneau même (« Quitter quand même » / « Annuler »). **L'arbre n'est jamais mis en pause** (`get_tree().paused` reste faux) : la partie est en réseau, le monde continue, ce que le panneau rappelle. Se ferme sur `ui_close_requested` et `death_screen_requested`. Accroches de test : `leave_session`, `quit_game`, `count_other_players` (Callables).
- **`QuestJournal`** (`ui/quest_log/quest_journal.gd`, ajouté par code par `hud.gd`) : journal des quêtes complet, curseur libre (source `&"quest_journal"`), ouvert et fermé par `quest_log_toggle` (J) ou le bouton « Journal des quêtes » de la pause. Rubrique « En cours (n) » : titre, description, objectifs « texte  valeur/total » (verts une fois atteints) ; rubrique « Terminées (n) » : titres. Lit `Quests.get_local_log()` (quêtes visibles seules : les cachées ne quittent jamais le serveur, §4.6), reconstruit sur `quest_log_changed` (tout de suite s'il est ouvert). Défilement si la liste dépasse ; largeur limitée pour laisser libre le coin du bouton « Menu ». Fermé par sa touche, « Fermer », `ui_close_requested` (Échap) et `death_screen_requested`. Le résumé compact `QuestLog` (en haut à droite, quêtes en cours seulement) reste affiché en jeu.
- **`HudMenu`** (`ui/hud/hud_menu.gd`, ajouté par code par `hud.gd`) : bouton discret « Menu (Échap) » (touche réelle de `ui_cancel`) en haut à gauche, sous le compteur d'images/s, jamais focalisable (Espace ne le déclenche pas) ; signal `menu_pressed` → `hud.gd._open_menu` (§8.1). Dessous, une petite aide des touches principales (Interagir, Sortir le livre, Livre complet, Journal des quêtes, Carte), relue sur `Settings.bindings_changed`, masquée tant qu'un panneau à curseur libre est ouvert. Le bouton se masque sous le livre complet (qui occupe tout l'écran : `hidden_when` = `BookUI.is_blocking`, interrogé à chaque image).
- **Carte** (`ui/map/`, nœuds `Minimap` et `MapUI` ajoutés par code dans `hud.gd`, purement client) : `MapData` (`map_data.gd`, `class_name`) calcule une fois par `WorldDef` l'image de l'île depuis `WorldGen` (relief ombré, courbes de niveau, mer, lacs, routes, emprise des villes ; 2 m par pixel, dans `WorkerThreadPool`, gardée en cache ; une seule tâche : un calcul en groupe sur tous les fils affamait le calcul des chunks) et la liste des lieux. Dans la même tâche, juste après l'image, `MapPoints.scan` (`map_points.gd`, `class_name`) lit les **points fixes des scènes de sites** sans rien instancier : pour chaque `SiteDef.scene_path` de `WorldDef.all_sites()`, l'état de la `PackedScene` (`SceneState`, sous-scènes de `parts/` et instances dépliées, propriétés d'instance surchargées, transformations composées, racine posée au centre du site comme `ChunkStreamer`) donne les `NPC` (`npc_id`), `MonsterSpawner` (`monster_id`, `radius`, `only_night`) et `GatherNode` (`kind`) avec leur position (x, z) monde ; rangés dans `MapData.points` (même cache). Un PNJ ou un point déplacé dans une scène suit sans rien recopier ; le serveur et `Db.validate` n'y touchent pas. `QuestZones` (`quest_zones.gd`, statique) calcule depuis le **journal local** (`Quests.get_local_log`, quêtes visibles seulement ; `Db.quest` y lit `event` / `filters` des objectifs non atteints des quêtes actives) les repères de quête : `monster_killed` / `monster_hit` → cercles autour des spawners du monstre (rayon + errance) ; `gathered` → cercles autour des points de récolte du `kind` (nommés d'après la carte que donne la quête cachée de récolte) ; `delivered` / `card_obtained` → sources de la carte : récolte (quête cachée dont les objectifs sont des `gathered` et qui donne la carte), butin (`MonsterDef.loot` des monstres posés), marchand (`OpenTradeAction` du dialogue → recette de magasin qui la produit sans la consommer) ; `delivered` / `npc_talked` → PNJ cible. Cercles voisins fondus (`merge_circles`) ; objectif sans source : rien. PNJ « ! » : son dialogue a un `StartQuestAction` d'une quête **visible** absente du journal (conditions `QuestStateCondition` sur quêtes visibles lues dans ce journal). Une quête cachée ne produit jamais de repère. Recalcul sur `Events.quest_log_changed` et à l'arrivée de la carte. `Minimap` (en haut à droite) : région de 260 m autour du joueur local, nord en haut, flèche orientée selon `CameraRig.yaw`, lieux, PNJ (flèche pointe en bas ; or et « ? » / « ! » pour ceux des quêtes), cercles des zones de quête (rouge : chasse, violet : récolte), flèches de bord vers un PNJ cible ou la zone la plus proche d'un objectif hors cadre (écartées si elles se chevauchent), nom du lieu courant, touche de la carte ; redessin seulement si le joueur bouge ou tourne, ou si les données, la touche ou le journal changent ; l'indicateur d'heure et de météo (`ui/hud/day_night.gd`, §15.1) est placé dessous, dans le même bloc, et le journal des quêtes sous ce bloc (« (voir la carte) » après un objectif repéré ; `QuestLog.set_map_data` appelé par `hud.gd`). `MapUI` (action `map_toggle`) : plein écran, zoom à la molette autour du curseur (vue d'ensemble à 8×), glisser pour déplacer, noms des lieux, joueur, échelle, PNJ (nom au survol, toujours pour ceux des quêtes, tous à partir de 3× ; noms placés par priorité sans chevauchement : survol, villes, PNJ de quête, zones, lieux, autres PNJ), cercles nommés des zones, légende en bas à droite ; source de blocage `&"map"` ; fermée par `map_toggle`, `ui_close_requested` et `death_screen_requested`. Aucun monstre vivant ni autre joueur n'y figure.

---

## 10. Équipement

Sept emplacements (`CardDef.Slot`). Une carte équipée **reste dans le livre**, marquée équipée ; l'emplacement référence son `uid`. Activer une carte `EQUIP` : si elle est déjà équipée → la retire ; sinon → remplace l'occupant de l'emplacement. Activer exige le livre ouvert ; l'équipement reste actif livre fermé. Si la carte quitte le livre (expiration, échange), elle est déséquipée.

```gdscript
class_name Equipment extends Node
signal changed
var weapon_card_id: StringName               # répliqué par ServerSync (visuel en main chez tous)
func get_uid(slot: CardDef.Slot) -> int      # -1 si vide
func get_card(slot: CardDef.Slot) -> CardDef # null si vide
func get_weapon() -> CardDef
func is_equipped(uid: int) -> bool
func get_tags() -> Array[StringName]         # union des tags des cartes équipées
func get_stat(stat: StringName, base: float) -> float
# SERVEUR
func toggle(uid: int) -> bool
func unequip_uid(uid: int) -> void
func add_buff(stat: StringName, amount: float, duration_s: float) -> bool   # bonus temporaire (BuffEffect) ; faux si stat vide ou durée ≤ 0 (ajout G1)
func to_dict() -> Dictionary
func from_dict(d: Dictionary) -> void        # le livre doit être chargé avant ; écarte (push_warning) uid absent du livre, carte non EQUIP, mauvais emplacement ; weapon_card_id déduit de la pile équipée
```
La copie du propriétaire (`_cl_sync`) applique l'état serveur tel quel, sans le confronter à sa copie du livre. Une demande `_req_sync` d'un autre pair que le propriétaire est refusée avec un `push_warning`.
Statistiques v1 : `&"move_speed"`, `&"max_hp"`, `&"melee_damage"`, `&"armor"` (part des dégâts reçus ignorée, plafonnée à 0,8 ; appliquée par `Health` du joueur via `Player.get_stat`). `max_hp` : `Health` écoute le signal `changed` de la propriété publique `Player.equipment` (lue au `ready` du joueur, jamais par nom de nœud) et appelle `set_max_hp(get_stat(&"max_hp", base), true)`.

---

## 11. Combat et zones de touche

```gdscript
class_name DamageInfo extends RefCounted
var amount: float
var tags: Array[StringName]      # &"projectile" | &"melee" + tags de la carte source (ex. &"axe")
var zone: StringName = &"body"   # renseignée par la Hurtbox touchée
var source_peer: int = 0         # 0 = monstre ou environnement
var source_card: StringName
var position: Vector3
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> DamageInfo
static func tags_from(raw: Variant) -> Array[StringName]   # Array quelconque (RPC, paramètres d'apparition) → tags typés

class_name Health extends Node
signal hp_changed(hp: float, max_hp: float)
signal damaged(info: DamageInfo, applied: float)   # émis à chaque coup reçu, MÊME si applied vaut 0 (la menace en dépend)
signal died(info: DamageInfo)
@export var max_hp: float = 100.0              # répliqué (il change avec le nombre de joueurs engagés, §14.3)
var hp: float                                  # répliqué
var default_multiplier: float = 1.0
var rules: Array[DamageRule]
func apply_damage(info: DamageInfo) -> float   # SERVEUR ; renvoie les dégâts appliqués
func heal(amount: float) -> void
func set_max_hp(value: float, keep_ratio: bool = true) -> void   # SERVEUR ; garde le pourcentage de PV
func is_dead() -> bool
func revive(ratio: float = 1.0) -> void        # SERVEUR ; PV = ratio × max_hp, 0 < ratio ≤ 1 (ajout G1)
func matching_rule(info: DamageInfo) -> DamageRule   # première règle qui s'applique (zone, tags) ; null = default_multiplier
func is_immune_to(info: DamageInfo) -> bool    # coup sans effet par nature (multiplicateur 0, pas instakill) ; info.zone fixée

class_name Hurtbox extends Area3D               # couche HURTBOX
@export var zone: StringName = &"body"
@export var health_path: NodePath
func receive_hit(info: DamageInfo) -> float     # fixe info.zone puis appelle Health.apply_damage
func get_entity() -> Node                       # racine de l'entité (Player ou Monster)
```
Résolution dans `apply_damage` : première règle dont la zone correspond (ou vide) et dont tous les `required_tags` sont dans `info.tags` → `instakill` (dégâts = PV restants) ou `amount × multiplier`. Aucune règle → `amount × default_multiplier`. Un résultat nul donne un retour visuel « invulnérable ».

Une entité peut avoir plusieurs `Hurtbox` (corps + œil). En cas de chevauchement, le projectile prend la Hurtbox la plus proche le long de sa trajectoire.

Les attaques de zone (explosion, rocher) frappent toujours la Hurtbox de zone `&"body"` de chaque entité touchée, jamais une zone spéciale : les Hurtbox atteintes sont regroupées par `get_entity()` et seule celle de zone `body` reçoit le coup (une entité dont seule une zone spéciale est dans le rayon n'est pas touchée). Un tir verrouillé ne touche que des zones `body` : il traverse toute zone spéciale, celle de sa cible comme celle de n'importe quelle autre entité sur sa trajectoire (il ne tue jamais l'œil d'un autre cyclope au passage), et il le reste si sa cible meurt en vol (il perd alors seulement le guidage).

```gdscript
class_name CombatRules extends RefCounted      # systems/combat/combat_rules.gd ; SERVEUR (ajout G1)
static func can_hit(info: DamageInfo, hurtbox: Hurtbox) -> bool          # faux si info.source_peer != 0 et que l'entité de la Hurtbox est un Player
static func hurtboxes_in_sphere(world: World3D, center: Vector3, radius: float, max_hits: int) -> Array[Dictionary]   # requête sphère sur HURTBOX (mêlée, explosion, rocher)
static func body_hurtboxes(hits: Array[Dictionary]) -> Array[Hurtbox]    # une Hurtbox body par entité, parmi les résultats d'un intersect_shape
static func resolve_locked(net_id: int, resolver: Callable = Callable()) -> Node3D   # cible verrouillée (§11.1) ou null (ajout T20)
static func closest_point_on_hurtbox(hurtbox: Hurtbox, from: Vector3) -> Vector3     # point des formes le plus proche (mêlée)
```
`resolve_locked` est le **résolveur unique** d'une cible sélectionnée : la mêlée et le projectile l'utilisent (et le livre depuis T20 : `CombatRules.resolve_locked(id, CardServices.get_entity)`, `Book._resolve_locked` supprimé ; portée de la carte, ligne de vue depuis l'œil et classement de la cible restent dans `Book`). Il renvoie l'entité si `net_id > 0`, qu'elle existe (`resolver`, sinon `Game.get_entity`), est un `Node3D` dans l'arbre et non en file de libération, vit (propriété `health` de type `Health` non morte, si présente) et expose `get_aim_point() -> Vector3` ; sinon `null` (entité sans `get_aim_point` : `push_warning`). Duck typing : aucune dépendance à `Monster`. Portée et ligne de vue restent à l'appelant (portée d'arme ou de carte, origine différente). `resolver` (`func(net_id: int) -> Node`) est le point d'accroche des tests : `MeleeAttack.entity_resolver` et `Projectile.entity_resolver` lui sont passés tels quels.
**Pas de tir ami** (jeu coopératif, §21) : projectile, explosion, rocher et mêlée passent tous par `CombatRules.can_hit` avant de frapper. Un coup de joueur ne touche aucun joueur, lanceur compris ; un projectile traverse les joueurs ; un coup de monstre ou de l'environnement (`source_peer` 0) touche les joueurs. C'est le point unique à changer pour un futur PvP.

Projectiles (`systems/combat/projectiles/`) : simulation serveur, balayage par rayon à chaque pas physique (pas de tunnel), touche les `Hurtbox` et le monde.
```gdscript
class_name Projectile extends Node3D
func net_setup(params: Dictionary) -> void
# params : {"velocity": Vector3, "gravity": float, "damage": float, "tags": Array, "peer": int, "card": StringName, "life_s": float,
#           "target_net_id": int (0 = tir libre), "explosion_radius": float (0 = aucune), "explosion_damage": float}
```
Tir libre (`target_net_id = 0`) : pesanteur intégrée **exactement** à chaque pas (`to = from + v·dt − ½·g·dt²`, puis `v.y −= g·dt`) : la parabole passe par le point visé calculé par `SpawnProjectileEffect` (l'ancien Euler semi-implicite tombait ~9 cm trop bas à 30 m en 60 Hz). Retour au tireur (`Game.notify` → bandeau, seulement pour un joueur en jeu) : coup direct sur une zone spéciale qui a pris des dégâts → `ZONE_HIT_TEXT` (« Dans l'œil ! » pour `eye`, « Point faible touché ! » sinon) ; coup direct sur une entité vivante insensible à ce coup (`Health.is_immune_to` : corps du cyclope) → le même texte que la mêlée, `MeleeAttack.NO_EFFECT_TEXT` (« Aucun effet : Cyclope est insensible à ce coup »). Tir verrouillé (`target_net_id ≠ 0`, carte autoguidée seulement) : cap recalculé à chaque pas vers `get_aim_point()` de la cible résolue par `CombatRules.resolve_locked`, sans pesanteur ; zones non `body` traversées (voir plus haut). **Explosion** (`explosion_radius > 0`) à l'impact : zone `body` de chaque entité du rayon sauf celle du coup direct (pour une entité qui expose `get_aim_point`, ce point doit être dans le rayon), `explosion_damage`, tir ami filtré par `CombatRules.can_hit`. Les tags du souffle sont ceux du projectile (dont `&"projectile"` et ceux de la carte) **plus `&"explosion"`** : une `DamageRule` peut ainsi viser le souffle (`required_tags = [&"explosion"]`) distinctement du coup direct, qui ne porte pas ce tag. Attention : le souffle porte aussi `&"projectile"`, mais il ne frappe jamais une zone spéciale (l'œil du cyclope reste hors d'atteinte).
```gdscript
class_name FallingHazard extends Node3D          # systems/combat/projectiles/falling_hazard.gd
func net_setup(params: Dictionary) -> void
func get_impact_radius() -> float                 # rayon d'impact reçu par net_setup (0 avant / si incomplet) ; lu par HazardFx (§11.2) (ajout T20)
```
`boulder.tscn` (rocher) : racine `FallingHazard`, apparaît immobile, tombe après `delay_s`, inflige ses dégâts à l'impact (zone `body` de chaque entité dans `impact_radius`, filtrée par `CombatRules.can_hit`), puis disparaît après `linger_s` ; `params : {"delay_s", "damage", "gravity", "impact_radius", "linger_s", "tags", "peer", "card"}`. Les cinq premières clés sont des valeurs de jeu obligatoires (`FallingHazard.REQUIRED_PARAMS`), fournies par `SpawnAtTargetEffect.params` de la carte (Rocher : 0,5 s, 40, 25 m/s², 1,5 m, 3 s) ; une clé absente = `push_error` et le danger disparaît sans être simulé.

```gdscript
class_name MeleeAttack extends Node3D
func request_attack(aim_dir: Vector3, target_net_id: int = 0) -> void   # CLIENT ; le serveur balaie devant le joueur avec l'arme équipée ;
                                                                        # avec une cible valide à portée d'arme, le coup la touche au corps
func server_attack(sender: int, aim_dir: Vector3, target_net_id: int) -> StringName   # SERVEUR ; &"ok", &"miss" ou refus :
    # &"not_owner", &"dead", &"no_weapon", &"cooldown", &"bad_dir" (aim_dir nul ou non fini, œil non fini) ; refus journalisé par _req_attack
```
**Mesure du coup** : portée, cône et ligne de vue se mesurent vers le **point de la forme** de la zone le plus proche de l'œil (`CombatRules.closest_point_on_hurtbox` : sphère, boîte, capsule, cylindre), jamais vers la position du nœud `Hurtbox` — elle est aux **pieds** du monstre, au ras du sol : un rayon de ligne de vue vers elle finissait dans le terrain et, sans cible verrouillée, aucun coup ne portait (« je ne peux pas taper le monstre-arbre », vrai pour tous les monstres). Portée = `reach_m` jusqu'à la **surface** du corps, quelle que soit sa taille (cyclope, golem, monstre-arbre). Le cône (60° de demi-angle) se juge **au cap** (directions aplaties) : au contact, un monstre bas (crabe, loup) est sous l'œil, hors de tout cône en 3D ; un point de la zone à la verticale de l'œil (< 5 cm à l'horizontale) est dedans ; une visée quasi verticale (jamais envoyée par la caméra, bornée à ±70°) garde le cône en 3D (pas de coup à 360°). La cible verrouillée passe par `CombatRules.resolve_locked`, puis la même portée (surface de sa zone `body`) et une ligne de vue vers ce point ou vers `get_aim_point()` ; elle est touchée par `get_body_hurtbox()`. Sinon (ou si elle est invalide), balayage du cône. `info.position` = point touché. Une visée refusée (`bad_dir`) n'arme pas la cadence. Vérifié par `tests/combat/test_melee_contact.gd` : les 7 monstres réels × les 8 cartes d'arme, joueur au contact (rayon du joueur + `Monster.body_radius()`) puis un demi-pas plus loin, visée à plat et réticule de la caméra d'épaule, par `request_attack` → RPC → serveur.
**Coup sans effet** : un coup porté sur un monstre insensible à cette arme (`Health.is_immune_to` : cyclope hors œil, feu follet hors filet, docs/CARDS.md §7) envoie au joueur (`_cl_no_effect`, RPC vers l'attaquant) le message « Aucun effet : <monstre> est insensible à ce coup », en plus du « 0 » flottant. Un plancher de PV atteint (pantin) n'en est pas un : pas de message.
Sans arme : pas d'attaque (v1), message « Aucune arme équipée ». Pas de coups critiques ni d'esquive dans cette phase : un coup validé touche, ses dégâts sont ceux des règles.

### 11.2 Visuels des projectiles et des sorts

Strict minimum, mais **logique** : on doit comprendre ce qui part, où ça va tomber et ce que ça a touché. Tout est **local à chaque pair et sans effet sur le jeu** : aucun RPC, aucune règle. Les scripts de combat (`projectile.gd`, `falling_hazard.gd`) ne changent pas.

Dossier `systems/vfx/`. Meshes animés par `Tween` et `CPUParticles3D` ; pas de shader sur mesure.

```gdscript
class_name ProjectileFx extends Node3D          # enfant d'une scène de projectile ; anime son nœud frère « Visual »
@export var spin_deg_s: Vector3                 # rotation en vol (caillou)
@export var grow_from: float = 1.0              # échelle de départ → 1 (filet qui s'ouvre : 0,2)
@export var grow_s: float = 0.0
@export var trail: bool = false                 # traînée de particules (boule de feu)
@export var cast_scene: PackedScene             # joué une fois au point de départ (matérialisation)
@export var impact_scene: PackedScene           # joué une fois là où le projectile disparaît
@export var impact_radius: float = 0.0          # > 0 : l'effet d'impact est mis à cette taille (explosion)

class_name HazardFx extends Node3D              # enfant d'une scène FallingHazard (rocher)
@export var marker_scene: PackedScene           # repère au sol sous le point de chute, pendant l'attente et la chute
@export var appear_s: float = 0.3               # matérialisation : échelle 0 → 1
@export var impact_scene: PackedScene           # poussière et secousse à l'atterrissage

class_name OneShotFx extends Node3D             # racine de tout effet ponctuel : se joue à l'entrée dans l'arbre puis se libère
@export var life_s: float = 0.6
```
Fonctionnement : l'effet de départ se joue dans `_ready` (toutes les copies du projectile, chez tous les pairs, y passent). L'effet d'impact se joue quand le projectile quitte l'arbre (`tree_exiting`), à sa dernière position : c'est exactement le moment où le serveur le fait disparaître, donc aucun message réseau n'est nécessaire. `HazardFx` trouve le sol par un rayon vers le bas à l'apparition et détecte l'atterrissage quand le rocher cesse de descendre.

| Carte | Scène de projectile | Ce qu'on voit |
|---|---|---|
| Caillou | `pebble.tscn` | Petit éclat au départ, caillou qui tourne en vol, bouffée de poussière à l'impact. |
| Fronde | `sling_stone.tscn` (nouvelle, racine `Projectile`) | **Bille de pierre**, plus petite et plus rapide que le caillou : rotation vive, **fine traînée claire** qui montre la trajectoire tendue, petit éclat sec à l'impact. Visuel `visuals/items/sling_stone.tscn`. La fronde elle-même (`visuals/items/sling.tscn`) est en main pendant le geste (§8.3). |
| Rocher | `boulder.tscn` | **Repère circulaire au sol** dès l'apparition (on sait où ça tombe), rocher qui se matérialise en l'air pendant le délai de 0,5 s, chute, poussière et anneau de choc à l'atterrissage. |
| Boule de feu | `fireball.tscn` | Boule émissive avec traînée et lueur, **explosion sphérique du rayon réel (2 m)** à l'impact : sphère qui gonfle et s'efface, étincelles, éclair lumineux. |
| Filet | `net.tscn` (nouvelle, racine `Projectile`) | Filet replié au départ qui **s'ouvre en vol**, puis se referme à l'impact. |

Effets partagés : `cast_flash.tscn`, `impact_puff.tscn`, `explosion.tscn`, `ground_marker.tscn`, `shock_ring.tscn`. Le rayon de l'explosion visuelle est celui de la carte : un test compare `impact_radius` de `fireball.tscn` à `explosion_radius` de la carte.

Le geste de lancer du joueur est décrit en §8.3. Hors périmètre de cette phase : effets des soins et des bonus, traces au sol persistantes.

### 11.1 Ciblage

Le ciblage est un **état local du client** : le serveur ne le stocke pas, il valide la cible jointe à chaque demande.

```gdscript
class_name TargetSelector extends Node          # composant du joueur (systems/targeting/target_selector.gd) ; actif chez le propriétaire
const RANGE_M := 30.0
const FOV_DEG := 120.0                          # cône centré sur la direction de la caméra
signal target_changed(target: Monster)          # null = plus de cible ; relayé par Events.target_changed
func get_target() -> Monster                    # null si aucune
func get_target_net_id() -> int                 # 0 si aucune
func select_next(step: int = 1) -> void         # Tab (+1) / Maj+Tab (−1)
func select(monster: Monster) -> void
func pick_under_aim() -> void                   # target_pick : monstre sous le réticule ou sous le curseur
func clear() -> void
```
- **Candidats** : monstres vivants à moins de `RANGE_M`, dans le cône `FOV_DEG`. **Ordre** : d'abord ceux qui visent le joueur local (`Monster.target_peer == Net.local_id()`), puis par distance croissante. Le premier appui prend le premier ; les suivants parcourent la liste.
- **Perte de la cible** : Échap (§8.1), mort ou disparition de la cible, éloignement au-delà de `RANGE_M × 1,5`.
- **Affichage** : surlignage de la cible (contour si le visuel le permet, sinon anneau au sol) et `TargetFrame` en haut de l'écran.
- **Effet sur les cartes : visée libre par défaut.** Une carte `Targeting.AIM` part vers **le point sous le réticule** (rayon caméra validé par le serveur, puis tir de l'œil vers ce point, §8 caméra) ; la cible sélectionnée ne la détourne pas : `Book.use_stack` ne la joint même pas, et le serveur ignore un `target_net_id` joint à une carte en visée libre. La sélection sert à la mêlée verrouillée, au cadre de cible et aux cartes **autoguidées** (`CardDef.homing`, aucune dans le contenu livré, testées avec des définitions de test) : seules celles-ci, avec une cible jointe, visent la cible. Le serveur vérifie alors que la cible existe, vit, est à portée de la carte et en ligne de vue, puis vise **le centre de son corps** (`EffectContext.locked = true`) ; sans cible, une carte autoguidée part vers le réticule comme les autres. Existence et vie : `CombatRules.resolve_locked` (§11), seul résolveur pour la mêlée, le projectile et le livre. Le projectile reçoit `target_net_id = Game.net_id_of(cible)` ; un tir verrouillé sans identifiant réseau échoue (`effect_failed`) plutôt que de partir en tir libre.
- **L'œil du cyclope se vise au réticule.** Caillou, fronde (ou tout projectile direct) lancé avec le point central du réticule sur l'œil : « Dans l'œil ! », le cyclope meurt, **qu'il soit sélectionné ou non** (plus besoin d'Échap). Réticule sur le corps : 0 dégât et « Aucun effet : Cyclope est insensible à ce coup ». Ce qui ne touche jamais une zone spéciale, voulu et protégé : tir verrouillé d'une carte autoguidée (zone `body` seulement, zones spéciales traversées), explosion en zone `body`, rocher en zone `body` (même tombé sur la tête), mêlée verrouillée au corps.

Couches physiques (`core/types/layers.gd`, `class_name Layers`, nommées dans `project.godot`) :

| N° | Constante (valeur de bit) | Contenu |
|---|---|---|
| 1 | `WORLD` (1) | terrain, bâtiments, décors |
| 2 | `PLAYER` (2) | corps des joueurs |
| 3 | `MONSTER` (4) | corps des monstres |
| 4 | `HURTBOX` (8) | zones de touche |
| 5 | `INTERACTABLE` (16) | zones d'interaction |
| 6 | `PROJECTILE` (32) | projectiles |
| 7 | `NPC` (64) | corps des PNJ |

Blocage joueur↔monstre (T22) : le joueur (couche `PLAYER`) a pour masque `WORLD | MONSTER` et le monstre (couche `MONSTER`) `WORLD | PLAYER`. Le joueur est bloqué par le corps des monstres (son `move_and_slide` client, position ensuite validée par §7.1 : se heurter à un corps ne fait que raccourcir le déplacement). Les monstres se déplacent par position directe côté serveur : `Monster._keep_clear_of_players` les arrête à `Monster.contact_distance()` (rayon du joueur `Player.BODY_RADIUS_M` + `Monster.body_radius()`, lu sur la forme de collision du monstre ; plafonné à `attack_range × 0,9` seulement si `Monster.can_attack()`, pour qu'un monstre au contact puisse toujours frapper) sans jamais pousser le joueur, en 3 passes au plus (`KEEP_CLEAR_PASSES`) quand plusieurs joueurs sont au contact. Un but d'errance ou de retour occupé par un joueur compte comme atteint ; un monstre qui ne progresse plus vers son but pendant `STALL_GIVE_UP_S` (errance, retour ; jamais en poursuite) l'abandonne et se repose. À la mort, la collision du corps et des hurtboxes est coupée sur **tous** les pairs (`anim_state = death`), pour qu'un cadavre ne bloque aucun client. Côté client, le refus « Aucune arme équipée » lit `Equipment.weapon_card_id` (répliqué) ; le serveur reste juge (`&"no_weapon"`). Les hurtboxes (`HURTBOX`) et les requêtes de projectile, de mêlée et de visée ne changent pas : aucun corps de monstre ne bloque un projectile.

---

## 12. Interaction (touche E)

```gdscript
class_name Interactable extends Area3D            # couche INTERACTABLE
@export var prompt: String = "Interagir"
@export var net_id: StringName                    # vide → WorldState.id_for(self)
@export var max_distance: float = 3.0
const REACH_MARGIN_M := 1.0                       # §7.4 : tolérance au-delà de max_distance
func in_reach(pos: Vector3) -> bool               # distance ≤ max_distance + REACH_MARGIN_M : validation serveur (Interactor, Crafter, GatherNode) et fermeture des interfaces (dialogue, commerce)
func get_prompt(player: Player) -> String
func can_interact(player: Player) -> bool         # évaluée côté client (affichage) ET serveur (validation)
func interact_local(player: Player) -> void       # client propriétaire, immédiat (ouvrir une interface)
func interact_server(player: Player) -> void      # serveur, après validation

class_name Interactor extends Node3D
func get_target() -> Interactable                 # cible courante du joueur local (interactive : can_interact vrai)
func get_hint_target() -> Interactable            # objet le plus proche à portée et devant le joueur, même non interactif (can_interact faux) ; null si aucun. L'invite affiche son get_prompt sans touche (« Il faut une Canne à pêche équipée ») ; texte évasif pour une règle cachée (G2)
func request_end_dialogue() -> void               # CLIENT : ferme la session serveur (fermeture de la fenêtre de dialogue / commerce) (G2)
func end_dialogue() -> void                       # SERVEUR (push_error ailleurs, T20) : ferme la session de dialogue / commerce, magasin compris ; appelée aussi par l'Interactor lui-même quand le joueur meurt, s'éloigne de son PNJ (max_distance + 1 m) ou que ce PNJ disparaît de WorldState (libéré, tronçon déchargé : avertissement, T20) (G2)
func set_trade_station(station: StringName) -> void   # SERVEUR : magasin (RecipeDef.station) ouvert par le choix en cours ; appelée par OpenTradeAction ; push_error hors session (T20)
func get_trade_station() -> StringName            # SERVEUR : magasin de la session, &"" sinon ; effacé par end_dialogue et begin_dialogue (T20)
func request_interact() -> void
func request_dialogue_choice(npc_net_id: StringName, node_id: StringName, choice: int) -> void
func get_dialogue_npc_id() -> StringName          # SERVEUR : net_id du PNJ du dialogue en cours, &"" sinon (ajout G1)
func begin_dialogue(npc_net_id: StringName, start_node: StringName) -> void   # SERVEUR : ouvre la session de dialogue (NPC.interact_server) ; les choix sont validés contre elle (ajout G1)
signal dialogue_synced(npc_net_id: StringName, node_id: StringName, accepted: bool)   # CLIENT propriétaire : réponse du serveur à chaque choix ; node_id = nœud courant du serveur (next si accepté, inchangé si refusé, &"" = fin) (ajout G1)
```
`Interactor` cherche à chaque image l'`Interactable` valide le plus proche devant le joueur local, émet `Events.interact_target_changed` (le HUD affiche « E — … »). Sur E : `interact_local`, puis `_req_interact(net_id)` → validation serveur → `interact_server`. Tout `Interactable` s'enregistre dans `WorldState` à l'entrée dans l'arbre.

Sous-classes livrées : `NPC` (voir §13), `GatherNode`, `CraftStation`.

```gdscript
class_name GatherNode extends Interactable
@export var kind: StringName                 # &"wheat", &"goujon"…
@export var required_tool_tag: StringName    # &"" = à mains nues ; sinon tag d'une carte ÉQUIPÉE
@export var conditions: Array[Condition]     # ex. ContextCondition(NIGHT) pour le champignon lunaire
@export var duration_s: float = 0.0          # 0 = instantané ; sinon le joueur doit rester à portée
@export var respawn_s: float = 60.0          # 0 = inépuisable (lac)

class_name CraftStation extends Interactable
@export var station: StringName              # ouvre l'interface de commerce/artisanat sur cette station

class_name Crafter extends Node              # composant du joueur
signal craft_result(recipe_id: StringName, ok: bool, reason: StringName)
func can_craft(recipe: RecipeDef) -> bool
func request_craft(recipe_id: StringName, station_net_id: StringName) -> void
```
**Légitimité de la station (T20)** : `station_net_id` désigne soit un `CraftStation` dont `station == recipe.station`, soit le PNJ de la session de dialogue du joueur **dont le magasin ouvert** (`Interactor.get_trade_station()`, posé par l'`OpenTradeAction` du choix réellement joué, conditions comprises) vaut `recipe.station`. Le Crafter ne lit plus la structure des dialogues. Une recette interrompue en cours de route (deux sorties distinctes qui se disputent la dernière place : `room_for` vérifie chaque sortie seule) est **annulée** : sorties déjà ajoutées retirées, entrées rendues (source `&"craft_rollback"`), refus `R_BOOK_FULL` ; un retrait impossible malgré la vérification donne `R_ERROR` (`push_error`), annulé de même. Une `recipe_id` vide est refusée (`R_UNKNOWN_RECIPE`) sans erreur de données.

**Fermeture côté client (T20)** : fermer la fenêtre de dialogue (Échap, « Fermer », éloignement, ouverture d'un autre dialogue) appelle `request_end_dialogue`, comme la fenêtre de commerce. Seule la fermeture provoquée par la réponse du serveur (`dialogue_synced` avec `node_id = &""`) ne la demande pas : le serveur a déjà fermé la session, ou l'a gardée pour le magasin qu'un choix vient d'ouvrir.
`GatherNode` ne donne **aucune carte** : il émet `gathered` ; ce sont les quêtes cachées qui donnent les cartes.

---

## 13. PNJ et dialogues

```gdscript
class_name NPC extends Interactable
@export var npc_id: StringName               # la définition vient de Db.npc(npc_id)
func get_def() -> NPCDef
```
Scène `systems/npc/npc.tscn` : zone d'interaction + corps statique (couche NPC) + point d'ancrage `Visual` rempli depuis `NPCDef.visual` et teinté. Les PNJ sont posés dans les scènes de sites (`world/sites/`) ; ils ne sont pas répliqués. Un groupe cohérent de PNJ et d'objets peut vivre dans une sous-scène de `world/sites/parts/`, instanciée par le site : ainsi `blemont_tutorial.tscn` (Anselme, le tuteur, et le spawner à point fixe du pantin d'entraînement) est posé à quelques mètres du point d'apparition de Blémont, tourné vers lui. Le dialogue du tuteur explique le but (compléter le livre), le livre, les cartes, le combat et la mort, en citant les touches par jetons `{key:<action>}` (§4.8), et donne la quête `q_pantin` (toucher trois fois le pantin, événement `monster_hit`).

Déroulé : E → `interact_local` émet `Events.dialogue_open_requested` → l'interface de dialogue parcourt le `DialogueDef` **localement** (le texte n'est pas secret) ; `NPC.interact_server` ouvre la session serveur (`Interactor.begin_dialogue`) et émet `npc_talked`. À chaque choix, `Interactor.request_dialogue_choice` → le serveur revérifie la proximité, la session (PNJ et nœud) et les conditions, exécute les actions (toutes ou aucune, §5.2 ; sinon refus), avance sa session, émet `dialogue_choice`, puis renvoie au **seul propriétaire** son nœud courant (`_cl_dialogue_synced` → signal `Interactor.dialogue_synced(npc_net_id, node_id, accepted)`), accepté ou non. **L'interface n'avance qu'à cette réponse** : `node_id` = le `next` du choix si accepté, le nœud inchangé si refusé (l'interface y reste ou y revient, avec « Choix indisponible. »), `&""` = fin du dialogue. Filtrage des choix côté client : une `QuestStateCondition` portant sur une quête **visible** est évaluée sur le journal local (`Quests.get_local_log()`, quête absente = `&"none"`) ; seule une condition portant sur une quête **cachée** (`QuestDef.hidden`) laisse le choix affiché, le serveur tranche.

Pendant un dialogue ou un commerce : `Events.ui_blocking_changed(true)`, souris libre, déplacement coupé.

**Animation** : un PNJ n'a qu'une animation, `idle` (respiration, se boucle). Si son visuel contient un `AnimationPlayer` avec `idle`, le PNJ la joue en boucle dès son apparition, avec un décalage de départ aléatoire pour que les PNJ ne respirent pas à l'unisson ; sinon il reste immobile, sans avertissement. Purement local.

---

## 14. Monstres

```gdscript
class_name Monster extends CharacterBody3D          # couche MONSTER
var def: MonsterDef
var net_id: int                                     # copie de params["net_id"] (renseignée par net_setup, T12) ; pour l'identifiant réseau, utiliser Game.net_id_of
var target_peer: int                                # répliqué : joueur actuellement visé (0 = aucun)
const ATTACK_IMPACT_T := 0.4                        # instant de l'impact dans toute animation « attack » (§14.4)
var anim_state: StringName = &"idle"                # répliqué : &"idle" &"run" &"attack" &"death" ; le setter joue l'animation
@onready var health: Health
func net_setup(params: Dictionary) -> void          # {"monster_id": StringName, "spawner_id": StringName, "net_id": int}
func get_aim_point() -> Vector3                     # centre du corps (visée des cibles sélectionnées)
func get_body_hurtbox() -> Hurtbox                  # la Hurtbox de zone &"body"
func add_threat(peer_id: int, amount: float) -> void   # SERVEUR
func get_threat(peer_id: int) -> float
func get_engaged_peers() -> Array[int]              # joueurs présents dans la table de menace

class_name MonsterSpawner extends Marker3D          # posé dans les scènes de sites ; actif sur le serveur seulement
@export var monster_id: StringName
@export var count: int = 1
@export var radius: float = 6.0                     # ≤ 0 : point fixe, le monstre prend la position et le lacet du spawner
@export var respawn_s: float = 90.0
@export var only_night: bool = false                # n'apparaît que la nuit ; ses monstres disparaissent à l'aube
```
`monster_base.tscn` (T0) : racine `Monster` (couche MONSTER, masque WORLD) avec un enfant `Health`. Une scène par monstre dans `systems/monsters/<id>/`, héritée de `monster_base.tscn` : visuel, collision, une ou plusieurs `Hurtbox` nommées par zone. IA serveur : automate simple (repos → errance → poursuite → attaque → retour), piloté par `MonsterDef.behavior` et par la table de menace (§14.1). À la mort : butin personnel (§14.2), cartes ajoutées **directement au livre** de chaque bénéficiaire (aucun objet au sol), événements `monster_killed`, disparition, réapparition par le spawner. Toute scène de monstre a exactement une `Hurtbox` de zone `&"body"`.

Ajouter un monstre = une scène héritée (visuel + zones) + un `MonsterDef`.

**À livrer par T12 (constaté en G1)** : `monster.gd` est encore un squelette. `get_aim_point()` (aujourd'hui `Vector3.ZERO`) et `get_body_hurtbox()` (aujourd'hui `null`) doivent être réels, sinon le ciblage Tab ne trouve aucun candidat, l'explosion et le rocher ne trouvent pas le corps et la mêlée verrouillée retombe sur le balayage ; `net_setup` doit renseigner `def`, `net_id` et les PV depuis le `MonsterDef`. Les scènes `systems/monsters/<id>/<id>.tscn` posées en G1 ne contiennent que le visuel : T12 y ajoute collision, forme de la `Hurtbox` `Body` et zones spéciales. Modèle minimal qui marche : `tests/integration/dummy_monster.gd`.

### 14.1 Menace (aggro)
Chaque monstre tient une table `joueur → menace`, côté serveur.
- **Gain** : à chaque coup reçu d'un joueur (`Health.damaged`), menace += `max(dégâts appliqués, 1)`. Un coup à 0 dégât compte donc pour 1 : un monstre invulnérable se retourne aussi contre celui qui le touche.
- **Choix de la cible** : parmi les joueurs de la table, vivants, celui qui maximise `menace + 5 × (1 − distance / aggro_range)` (le bonus de proximité, borné à 0). On ne change de cible que si le nouveau score dépasse l'actuel de 10 %. Table vide : un monstre `AGGRESSIVE` prend le joueur vivant le plus proche dans `aggro_range` et l'inscrit avec une menace 0 ; `WANDER` et `STATIONARY` ne réagissent qu'aux coups.
- **Meute** (`pack_radius > 0`) : quand un monstre inscrit un joueur dans sa table, les monstres du même `monster_id` dans `pack_radius` l'inscrivent aussi.
- **Laisse** (`leash_range`) : si le monstre s'éloigne de son point d'apparition de plus de `leash_range`, ou si plus aucun joueur de la table n'est vivant dans ce rayon, il abandonne : table et contributions vidées, PV max ramenés à la base, **soin complet**, retour au point d'apparition.
- `target_peer` (répliqué) reflète la cible courante ; le ciblage client s'en sert pour la priorité (§11.1).
Les constantes (1, 5, 10 %) sont des constantes nommées de `monster.gd` ; les rayons et durées (`aggro_range`, `leash_range`, `pack_radius`, `active_range_m`, `wander_radius_m`, `wander_speed_factor`, `rest_min_s`/`rest_max_s`, `despawn_delay_s`) sont dans `MonsterDef`.

**Erreurs de données.** Un monstre apparu sans `MonsterDef` exploitable (`monster_id` inconnu, nœud `Health` absent ; un `monster_id` absent, scène nue d'essai, reste un simple avertissement) journalise un `push_error` puis est retiré par le serveur (`Game.despawn_entity`) : jamais de monstre fantôme. Un `MonsterSpawner` dont le monstre est inconnu ou sans `scene_path` journalise une seule erreur puis se désactive. Un butin qui n'entre pas dans le livre (carte inconnue, livre plein) est journalisé (`push_error`). `MonsterSpawner.tick(delta)` et `Monster._physics_process(delta)` acceptent un temps injecté (tests).

### 14.2 Butin personnel
Le serveur cumule les dégâts **appliqués** par joueur. À la mort :
- **Bénéficiaires** : chaque joueur encore connecté dont la part est ≥ `MonsterDef.loot_share_threshold` (0,2). Celui qui porte le coup fatal est toujours bénéficiaire. Un monstre tué d'un seul coup (cyclope, feu follet) : le tueur a 100 %, puisque les coups précédents ont appliqué 0.
- **Tirage** : chaque bénéficiaire reçoit **son propre tirage** de chaque `LootRule` (chance et quantité tirées séparément), versé dans son livre.
- **Règles conditionnées au coup fatal** (`required_tags` ou `required_zone` non vides) : évaluées sur le `DamageInfo` fatal, et **seul le joueur qui a porté ce coup** peut en bénéficier.
- **Événement** : un `monster_killed` par bénéficiaire, avec `killer` et `share` ; `card`, `tags` et `zone` ne sont renseignés que pour le tueur. Une quête « tuer 3 loups » avance donc pour tous les bénéficiaires ; une quête ou une règle « tuer à la hache » seulement pour celui qui a porté le coup.

### 14.3 Mise à l'échelle
Pas de niveaux. PV max = `def.max_hp × (1 + hp_per_extra_player × (joueurs engagés − 1))`, où les joueurs engagés sont ceux de la table de menace. Recalculé quand un joueur de plus s'engage, par `Health.set_max_hp(valeur, true)` : le **pourcentage** de PV est conservé. Le facteur ne redescend pas pendant un combat ; il revient à la base quand le monstre abandonne (laisse). Les dégâts du monstre ne changent pas.

### 14.4 Animation des monstres

**Contrat d'un visuel de monstre** (`visuals/monsters/<nom>.tscn`), identique pour des primitives et pour un modèle Blender :
- Quelque part sous la racine, **un seul** `AnimationPlayer`, trouvé par `find_child("AnimationPlayer", true, false)`.
- Animations **obligatoires**, noms exacts, dans la bibliothèque par défaut : `idle` (repos, se boucle), `run` (course, se boucle), `attack` (coup, joué une fois).
- Animations **facultatives** : `hit` (coup reçu), `death` (mort). Absentes → le code fait un retour minimal (clignotement, affaissement par interpolation).
- `attack` dure entre 0,7 et 1,2 s et **son impact est à `ATTACK_IMPACT_T` = 0,4 s** : avant, le monstre arme son coup ; à 0,4 s, il frappe ; ensuite, il revient.
- Les repères de zone (`zone_eye`) restent des enfants directs de la racine, **immobiles** : les animations ne déplacent pas la partie du corps qui porte une zone spéciale de plus de 10 cm (le cyclope frappe avec les bras, sa tête ne bouge pas).
- Le code qui joue règle lui-même la boucle de `idle` et `run` (`loop_mode`) : on ne dépend d'aucune convention d'import.

**Qui joue quoi.** Le serveur fixe `Monster.anim_state` selon l'état de l'IA ; la valeur est répliquée (à chaque changement) et son setter joue l'animation chez tous les pairs. `hit` n'est pas répliqué : chaque pair le joue quand il voit les PV du monstre baisser. Un visuel sans `AnimationPlayer` ou sans une animation obligatoire donne un seul `push_warning` et aucun plantage.

| État de l'IA | `anim_state` |
|---|---|
| repos, retour terminé | `idle` |
| errance | `walk` : clip `walk` s'il existe, sinon `run` lu à la vitesse `wander_speed_factor` (calculé par chaque pair depuis la définition, rien de plus répliqué) |
| poursuite, retour | `run` |
| attaque | `attack` |
| mort | `death` |

**IA d'idle (errance vivante).** Au repos (`rest_min_s` à `rest_max_s`), le monstre se tourne de temps en temps, lentement, vers une autre direction (`look_min_s` à `look_max_s`, écart max `look_turn_deg` ; `look_max_s` ≤ 0 = jamais) : la rotation est répliquée comme la position. Le but d'errance est tiré dans `wander_radius_m` autour du point d'apparition, en 6 essais au plus (`Monster.WANDER_GOAL_TRIES`) ; il est refusé en mer (sous `sea_level` + 0,5 m), à moins de 2 m de la rive d'un lac, ou si le trajet dépasse `wander_max_slope` ; sans but valable, le monstre reste au repos. `wander_sideways` : marche latérale (crabe). Tout se règle par monstre dans `data/monsters/*.tres` (loup large et fréquent, golem lent et rare, monstre-arbre presque immobile, feu follet en errance quasi continue, crabe en petits pas latéraux, cyclope près de son antre). Le pantin (`STATIONARY`) ne bouge ni ne se tourne.

**Coup calé sur l'animation.** Une attaque dure `MonsterDef.attack_windup_s` avant de blesser : le serveur passe en `attack`, attend `attack_windup_s`, puis applique les dégâts **seulement si la cible est encore à portée** (`attack_range` × 1,2) — on peut donc esquiver en s'écartant. L'animation est jouée à la vitesse `ATTACK_IMPACT_T / attack_windup_s` pour que son impact tombe à cet instant, quel que soit le monstre. `attack_cooldown_s` compte à partir du début de l'attaque et doit rester supérieur à la durée de l'animation.

**Primitives d'abord.** Dès la vague 2, les visuels en primitives portent ces animations, faites de transformations de l'ensemble du corps : les parties sont regroupées sous un nœud `Model`, et l'`AnimationPlayer` anime `Model` (repos : respiration ; course : rebond et inclinaison ; attaque : recul puis détente vers l'avant ; coup reçu : écrasement bref ; mort : bascule et enfoncement). Les animations sont produites par un script outil et enregistrées en `.tres` (`visuals/monsters/anims/`). Le modèle Blender remplace ensuite `Model` et apporte son propre `AnimationPlayer` : rien d'autre ne change.

---

## 15. Monde, chunks et streaming

Scène `systems/world/world.tscn` :
```
World (Node3D, world.gd)
├─ Environment (WorldEnvironment)
├─ Sun (DirectionalLight3D)
├─ WeatherFx (Node3D, ajouté par code avec affichage et WorldDef.weather, §15.1)
├─ Chunks (Node3D)   (géré par ChunkStreamer ; enfants nommés Chunk_<cx>_<cz>)
├─ Sites (Node3D)    (enfants nommés par l'id du site)
├─ Players (Node3D)  (joueurs, nœuds nommés str(peer_id))
│   └─ Spawner       (MultiplayerSpawner des joueurs, spawn_path "..")
├─ Entities (Node3D) (entités de Game.spawn_entity)
│   └─ Spawner       (MultiplayerSpawner à fonction personnalisée, spawn_path "..")
└─ ChunkStreamer (Node, chunk_streamer.gd, class_name ChunkStreamer)
```
Les spawners sont des enfants nommés `Spawner` du conteneur qu'ils alimentent : `World/Players/1` est bien le joueur 1, et toute itération sur les enfants de `Players` ou `Entities` doit ignorer `Spawner` (filtrer par `is Player`, etc.). Les scènes à faire apparaître et la fonction d'apparition sont configurées par code (T1).
```gdscript
class_name World extends Node3D
func height_at(x: float, z: float) -> float
func snap_to_ground(pos: Vector3) -> Vector3
const NO_POSITION := Vector3(INF, INF, INF)        # T20 (R2 S3) : résultat invalide explicite, à tester par is_finite()
func get_site_position(site_id: StringName) -> Vector3                         # site inconnu : NO_POSITION + push_error
func get_respawn_position(site_id: StringName, kind: StringName) -> Vector3   # kind = &"tavern" | &"cemetery" ; calculé depuis SiteDef, site chargé ou non ; site inconnu : NO_POSITION + push_error
func site_at(pos: Vector3) -> StringName          # &"" si aucun
func area_at(pos: Vector3) -> StringName          # AreaTag contenant pos (le plus petit), &"" si aucun
func is_loaded_at(pos: Vector3) -> bool
func get_view_distance() -> float                  # rayon des chunks chargés (m) ; ajout G2-UX
func fog_amount_at(d: float) -> float              # part de brouillard à d m (formule du shader, météo comprise) ; ajout G2-UX
func get_weather() -> WeatherSample                # dernier échantillon de météo appliqué (§15.1) ; objet réutilisé d'une image à l'autre
func visibility_cap() -> float                     # plafond de visibilité des sites et des décors d'après la distance de vue (§15)

class_name AreaTag extends Marker3D               # zone nommée posée dans une scène de site ; test de distance, pas de physique
@export var area_id: StringName                   # ex. &"cimetiere_blemont", &"vieux_chene"
@export var radius: float = 8.0

class_name WorldGen extends RefCounted           # pur, déterministe, sans nœud
func _init(def: WorldDef) -> void
func height_at(x: float, z: float) -> float
func biome_at(x: float, z: float) -> BiomeDef    # null = mer
func biome_weights(x: float, z: float) -> PackedFloat32Array   # poids des biomes (ordre de WorldDef.biomes), somme 1, continus ; ajout T22
func blend_color(weights: PackedFloat32Array, field: StringName) -> Color   # couleur field de BiomeDef fondue selon weights ; ajout T22
func blend_base_height(weights: PackedFloat32Array) -> float  # base_height fondue (cible des routes) ; ajout T22
func road_distance(x: float, z: float) -> float
func build_chunk_heights(cx: int, cz: int, resolution: int) -> PackedFloat32Array
func lake_depth_at(x: float, z: float) -> float  # creusement des lacs (≥ 0) ; ajouts G2-UX ci-dessous
func lake_edge_distance(x: float, z: float) -> float   # distance à la rive la plus proche, négative dans un lac ; FAR sans lac
func lake_at(x: float, z: float) -> LakeDef      # null hors de tout lac
func lake_beach_weight(x: float, z: float, fade: float) -> float   # 1 sur la plage (beach_width), fondu sur fade m
func road_edge_distance(x: float, z: float) -> float   # distance au BORD de la route la plus proche (< 0 sur la chaussée) ; FAR sans route ; ajout T20
func site_edge_distance(x: float, z: float) -> float   # distance au bord de la zone aplanie du site le plus proche (< 0 dedans) ; FAR sans site ; ajout T20
```
- **Grille globale** de chunks de 64 m. Un biome occupe un rectangle de chunks (`chunk_rect`). Ajouter un biome = ajouter un `BiomeDef` adjacent ; les hauteurs sont fondues sur une marge aux frontières ; hors de tout biome, le terrain descend sous le niveau de la mer.
- **Hauteur** = bruit du biome, aplani vers la hauteur du centre dans `flatten_radius` de chaque site, et adouci le long des routes (vers la `base_height` **fondue** des biomes, `blend_base_height` : pas de marche quand une route passe d'un biome à un autre plus haut), puis **creusé par les lacs** des sites (`SiteDef.lakes`, `LakeDef` : rive en ellipse, pente sur `shore_width`, fond plat à `depth`). `WorldGen.height_at` est la **source unique** de vérité (terrain, placement, IA). Le plan d'eau d'un lac est posé par la scène du site, à la hauteur du sol aplani, sur l'ellipse de la rive ; le terrain peint le fond (sable vers vase selon la profondeur) et une plage de `beach_width`. Port-Goujon : lac de 28 × 36 m, 3,2 m de fond, ponton sur pilotis (`PontonPilotis`) jusqu'au fond, points de pêche à la surface et à portée d'un joueur debout sur le ponton (vérifié par `tests/sites`). Pas de nage : un joueur qui entre dans le lac marche sur le fond.
- **Chunk** = maillage (33 × 33 sommets, couleur par sommet : herbe, route, sable) + `HeightMapShape3D` + décors dispersés (`ScatterRule`, tirage déterministe par graine + coordonnées). Construction des données dans `WorkerThreadPool`, ajout à l'arbre sur le fil principal.
- **Dispersion** (`TerrainChunk._compute_scatter`, pur, identique sur tous les pairs). Par règle et par chunk, `per_chunk` essais ; chaque essai consomme **toujours**, dans cet ordre, x, z, cap sur un premier flux (celui d'origine) puis échelle, étirement, tirage de regroupement sur un second flux (graine dérivée) : un rejet ne décale jamais les essais suivants, et une règle aux valeurs par défaut garde ses positions d'origine (vérifié par `tests/world/test_scatter_variety.gd`). Rejets : clairière (bruit de regroupement), autre biome, route (`min_road_distance`), lieu (`min_site_distance`), hors de la bande d'altitude `[sea_level + min_height, sea_level + max_height]`, trop près d'un décor déjà posé par la même règle dans le chunk (`min_spacing` ; pas de contrôle entre chunks). **Regroupement** : `FastNoiseLite` simplex (graine = `seed ^ (cluster_salt + 1) · 92821`, fréquence `cluster_frequency`), ramené dans 0..1 ; l'essai est gardé si son tirage < `smoothstep(seuil − 0,08, seuil + 0,08, bruit)` (lisière fondue). Le bruit ne dépend que de la graine et de `cluster_salt` : continu entre chunks, et deux règles de même `cluster_salt` partagent leurs bosquets (`TerrainChunk.cluster_noise` / `cluster_density`, publics pour les tests). Entrée produite : `scene`, `name` (`Scatter_<biome>_<règle>_<essai>`), `pos`, `yaw`, `scale` (`Vector3(s, s · (1 ± height_jitter), s)`), `vis_end`, `cast_shadow` ; `build` applique échelle et, si `vis_end > 0`, `visibility_range_end` (marge 10 %) à toute la géométrie du décor, et `SHADOW_CASTING_SETTING_OFF` si `cast_shadow` est faux (`island.tres` : fleurs, fougères, bruyère, ajonc, herbe sèche, roseaux, buissons, souches, troncs, bois flotté ; arbres et rochers gardent leur ombre ; mesuré −16 % de GPU à 2× la résolution). Les arbres ont `visibility_range_end = 380` (≥ fin du brouillard à la vue maximale de 6 chunks, 376 m : aucune disparition visible) ; `ChunkStreamer` la plafonne d'après la distance de vue choisie (voir Plafond de visibilité : ≈ 279 m à 4 chunks). **Normales** : `compute` calcule une seule grille de hauteurs (33 + 2)² (le chunk et un anneau d'un sommet) et en tire hauteurs et normales (différences centrées en double précision : résultat identique à l'ancien calcul à 4 `height_at` de plus par sommet, vérifié par `tests/world/test_terrain_opt.gd`). **Serveur sans affichage** (`Vfx.has_display()` faux) : `compute` ne calcule que les hauteurs (`build_chunk_heights`) et les positions des **décors solides** (`"solids"`, §15.2), et `build` ne crée que le `StaticBody3D`, sa `HeightMapShape3D` et les formes de ces décors (ni maillage, ni couleurs, ni normales, ni décors dessinés) ; les tests qui lisent maillage ou décors posent `Vfx.force_display = true`. `Db.validate` signale les valeurs absurdes (échelle ≤ 0 ou inversée, étirement hors [0 ; 0,5], `min_height` < 0, plafond ≤ plancher, fréquence hors [0 ; 1], seuil hors [0 ; 1[, écart ou distance négatifs, `per_chunk` < 0).
- **Streaming** : le client garde les chunks dans un rayon de `view_distance` chunks (réglage `Settings`, 3 à 6, défaut 4) autour du joueur local et les libère au-delà de `view_distance + 1` (`World` pose `ChunkStreamer.load_radius_chunks` / `unload_radius_chunks` au démarrage et à chaud ; le streamer charge et libère à sa mise à jour suivante, toutes les 0,2 s) ; brouillard de **profondeur** calé sur la distance de vue (net jusqu'à 45 %, opaque au bord des chunks, courbe 2,6, couleur prise au ciel) : les repères des villes (moulin, phare, donjon) restent visibles à 200 m. Le brouillard est recalculé quand la distance change. Le plan d'eau et le fond marin sont bâtis une fois pour la distance maximale (`World.MAX_VIEW_CHUNKS` = 6) : la mer reste complète si la distance augmente en jeu. Le serveur fait de même autour de **chaque** joueur, avec le `view_distance` de son propre `Settings` (un hôte : le sien ; serveur dédié et tests : défaut 4) ; les sites, les monstres et la physique n'en dépendent pas (sites : `load_radius` en mètres ; 3 chunks = 192 m de terrain autour de chaque joueur, plus que toute portée de monstre). Les sites sont chargés quand un joueur entre dans `load_radius`, libérés au-delà de `load_radius + 64`.
- **Budget du fil principal** (`ChunkStreamer`) : tout ce qui touche l'arbre se fait dans `build_budget_ms` (3 ms) par image, avec **au moins une unité** de chaque travail par image (jamais de blocage) : sites lus préparés par morceaux, chunks calculés créés un par un (un chunk coûte 6 à 20 ms décors compris, donc en pratique un par image ; suite possible : construire terrain puis décors en plusieurs temps dans `TerrainChunk.build`), nœuds de sites rattachés par lots, nœuds libérés par morceaux. Seule exception : une unité de préparation de site plus longue que le budget à elle seule (compilation du shader d'un matériau, ~11 ms) tient lieu de l'unité de chunk de l'image (les deux pics ne s'additionnent pas). Calcul des chunks : au plus `max_inflight` = `clampi(cœurs − 2, 2, 8)` tâches basse priorité du `WorkerThreadPool` (de la place reste au calcul de la carte et aux lectures ; test multijoueur inchangé, 23 s).
- **Sites en arrière-plan** : dès `load_radius + site_prefetch_margin` (100 m), la scène est lue par `ResourceLoader.load_threaded_request` ; une fois lue (`load_threaded_get`, appelé même en échec), elle est **préparée par morceaux** puis instanciée **hors de l'arbre** (racine nommée, posée au sol, plafond de visibilité posé). Préparation : la première instanciation d'une scène lue génère d'un bloc, sur le fil principal, ses maillages primitifs (`BoxMesh`, `CylinderMesh`… : surfaces calculées et envoyées au rendu) et ses matériaux (shader d'une combinaison nouvelle) — mesuré avec affichage : Port-Goujon 33 à 38 ms, Blémont 23 à 25 ms, contre ~1 ms une fois préparés. Le streamer liste ces ressources dans l'état de la scène et de ses sous-scènes (`SceneState`, ~0,5 ms), les prépare une par unité (`get_surface_count`, `get_rid`), puis instancie (~1,5 ms). Marche simulée vers les villes (12 m/s, `_process` du streamer par image) : pic Port-Goujon 38 → 12 ms, Blémont 15,6 → 13 ms (pics restants : un chunk). En entrant dans `load_radius`, la racine entre vide dans l'arbre et ses nœuds sont rattachés par lots, parents avant enfants (conteneurs sans script détachés récursivement ; un nœud scripté garde ses enfants pour son `_ready` ; **racine scriptée** : jamais par lots, le site entre entier) ; `owner` est rétabli à la fin. **Chemin synchrone** (tout le site dans l'image) quand le joueur en a besoin : site pas encore lu ou pas encore préparé (apparition, réapparition, téléportation : `load()`, attente de la lecture en cours, ou instanciation de la scène lue) ou joueur à moins de 2 × `flatten_radius` (zone bâtie : collisions des bâtiments tout de suite ; un rattachement par lots en cours y est terminé d'un coup). Préchargement abandonné au-delà de `load_radius + 100 + 64`. Scène introuvable, illisible ou à racine non `Node3D` : `push_error` une fois, site jamais retenté.
- **Libération par morceaux** : un chunk ou un site libéré sort tout de suite du streamer **et de l'arbre** (`remove_child` : tous les `_exit_tree` d'un coup — Interactables désinscrits de `WorldState`, spawners arrêtés, groupes, collisions et rendu retirés ; son nom, qui fait les identifiants de `WorldState.id_for`, est libre pour un retour immédiat, dont les Interactables s'inscrivent normalement), puis ses nœuds sont libérés **hors de l'arbre** dans le budget, enfants d'abord (aucun `_exit_tree` ne tourne plus : nœuds scriptés découpés comme les autres). Mesuré avec affichage : sortie de Blémont (891 nœuds) 0,5 ms, libération complète 2 ms. Le streamer libère à sa sortie de l'arbre ce qui reste en démontage. Avant ce correctif, un site renommé mais resté dans l'arbre gardait ses spawners actifs et, sur un retour immédiat, l'inscription de la nouvelle instance était refusée (« déjà pris ») puis l'ancienne désinscrivait l'id : plus aucun objet inscrit jusqu'au rechargement.
- **Plafond de visibilité** : `World` pose `ChunkStreamer.visibility_cap` = `World.visibility_cap()` = max(fin du brouillard plein au plus grand facteur météo / (1 − 0,1), 250 m) (≈ 279 m à 4 chunks, 418 m à 6, plancher 250 m à 3 : un repère reste lisible à 200 m), à chaud quand `view_distance` change. Appliqué à toute la géométrie des sites et aux décors des chunks (pas au sol) : plage d'origine nulle → le plafond, sinon la plus courte des deux ; marge d'hystérésis 10 % du plafond ; plage d'origine gardée en méta (`_vis_orig`) pour réappliquer un nouveau plafond. Godot mesure la distance de la plage au **centre de la boîte englobante en espace monde** (`RendererSceneCull` : `transformed_aabb.get_center()`) : le plafond est allongé de la demi-diagonale de cette boîte (`ChunkStreamer.half_diagonal`, échelle et rotation des parents comprises), sinon un grand maillage (sous-bois de `bois_central`, 63 m de rayon) disparaissait quand son bord était à ~216 m, avant le brouillard plein. Plafond changé pendant un rattachement par lots : partie rattachée tout de suite, site entier à la fin des lots. Mesuré en forêt : 477 → 280 appels de dessin.
- **Graine d'un biome** : `WorldDef.seed + hash(biome.id)`. L'ordre des biomes dans `WorldDef.biomes` ne change donc pas le relief ; renommer un `id` le change.
- **Couleurs** (T22) : sol, route, sable, fond de lac, mer et eau douce de la carte sont des champs de `BiomeDef`, lus sur le **biome local** par `WorldGen.biome_weights` : le biome le plus « intérieur » (distance signée au bord de son `chunk_rect`) pèse 1, un autre pèse `smoothstep(-B, B, d - d_max + B)` (B = `BIOME_BLEND`, 32 m), puis normalisation. Fondu continu sur ±32 m autour d'une frontière ; en mer, les biomes les plus proches (même fondu entre eux). Pur et déterministe (mêmes couleurs sur chaque pair). Utilisateurs : `TerrainChunk._vertex_color`, le plan d'eau de `World` (grille de 32 m colorée par sommet, `World.water_color_at`), `MapData` (mer peu profonde = `water_color`, lacs = `lake_water_color`, distincte ; le large et les villes ont des couleurs propres à la carte).
- **ChunkStreamer** (`ChunkStreamer`, nœud enfant de `World`, configuré par `World._ready`) :
```gdscript
func setup(def: WorldDef, gen: WorldGen, chunks_root: Node, sites_root: Node) -> void   # active le streaming puis update_now()
func update_now() -> void                  # recalcule chunks et sites à charger / libérer d'après les points d'intérêt (joueurs ; client : le local)
func get_chunk(cx: int, cz: int) -> TerrainChunk   # null si non chargé
func loaded_chunk_count() -> int
func is_settled() -> bool                  # plus rien en file, en calcul, à créer, à lire, à rattacher ni à démonter
func is_loaded_at(pos: Vector3) -> bool    # chunk sous pos construit, OU calcul échoué (voir ci-dessous) ; faux avant setup
func get_site_node(site_id: StringName) -> Node3D   # null si le site n'est pas chargé (ses nœuds peuvent être en cours de rattachement)
func is_site_complete(site_id: StringName) -> bool  # chargé et tous ses nœuds rattachés
func is_site_prefetched(site_id: StringName) -> bool   # lu, préparé et instancié hors de l'arbre
func is_site_requested(site_id: StringName) -> bool    # lecture en arrière-plan en cours, ou lu et en préparation
static func half_diagonal(gi: GeometryInstance3D, basis: Basis) -> float   # demi-diagonale monde de la boîte englobante
var visibility_cap: float                  # plafond des plages de visibilité (m, 0 = aucun), réappliqué à chaud ; posé par World
# @export : build_budget_ms = 3.0, max_inflight, site_unload_margin = 64.0, site_prefetch_margin = 100.0, update_interval_s = 0.2
```
`World.get_streamer() -> ChunkStreamer` donne accès au streamer (tests, outils). Un calcul de chunk invalide (données vides ou de mauvaise taille) est journalisé (`push_error`), le chunk n'est jamais retenté tant qu'il reste dans le rayon, et `is_loaded_at` répond vrai pour qu'un joueur n'attende pas indéfiniment (il tombera faute de sol : l'erreur journalisée est le signal). Les erreurs de données (scène de site ou de décor introuvable) sont des `push_error`, une fois par chemin ; un site dont `scene_path` est vide est ignoré sans bruit.
- **Noms déterministes** : obligatoires, car `WorldState.id_for` repose sur le chemin du nœud.
- **Routes** : polylignes dans `BiomeDef.roads` (n'importe quel biome ; une route peut passer d'un biome à l'autre), peintes dans la couleur des sommets et aplanies. Elles mènent à **n'importe quel lieu** : `SiteDef.road_access` déclare qu'un lieu doit être desservi (une route entre dans sa zone aplanie, vérifié par `Db.validate`). Règle de contenu (`tests/sites`) : chaque bout de route aboutit dans la zone aplanie d'un lieu ou sur une autre route, et le réseau est d'un seul tenant. Les PNJ de bord de route sont dans de petits sites (`camp_*.tscn`).
- Les entités répliquées situées hors des chunks chargés par un client sont masquées chez lui (test de distance). Filtrage d'intérêt réseau : extension future.

Disposition du biome « Prairie » (1024 × 1024 m, triangle de 600 m de côté) :

| Site | Position (x, z) | Caractère |
|---|---|---|
| Blémont | (212, 700) | Grande ville agricole : taverne, hôtel, marché, boulangerie, cimetière, champs de blé |
| Port-Goujon | (812, 700) | Village de pêcheurs au bord du lac : taverne, cuisine, ponton, cimetière |
| Rocaille | (512, 180) | Avant-poste de pierre sur la hauteur : taverne, forge, tailleur de pierre, cimetière |

Chaque ville a une taverne et un cimetière (§8.2). Autres lieux : bois central (monstres-arbres, loups), cercle de pierres (autel de fusion), Vieux Chêne, carrière et antre du cyclope près de Rocaille, planque du contrebandier, deux camps de bord de route. Liste complète et contenu exigé : `docs/CARDS.md` §5.

Le soleil suit `Game.time_of_day()` ; la nuit, la lumière ambiante baisse sans rendre le jeu illisible. Cycle de 20 min dont 6 de nuit (`WorldDef.day_length_s` = 1200, `night_fraction` = 0,3). Rendu (G2-UX) : tonemap ACES, saturation 1,18 ; lumière ambiante en couleur fixe interpolée jour → nuit (gris bleuté → bleu nuit, jamais noire), soleil chaud le jour, lune bleutée la nuit ; couleurs de sommets du terrain lues en sRGB (`vertex_color_is_srgb`). La météo (§15.1) module ensuite ce résultat.

### 15.1 Météo
Cycle ensoleillé → nuageux → pluie → orage (avec éclairs dans les nuages) et retour, en plus du jour et de la nuit. **Aucun état réseau** : la météo est une fonction pure de `Game.server_time()` (recalé chez les clients) et de `WorldDef.seed` ; tous les pairs voient la même météo et les mêmes éclairs au même moment, sans RPC ni sauvegarde.
- **Données** : `WorldDef.weather` (`WeatherDef`, §5.7), quatre `WeatherStateDef`. `null` (ou météo incomplète, signalée par `Db.validate`) = toujours ensoleillé, sans erreur. `Db.validate` borne chaque valeur (période 10 s à 24 h, `blend` < 0,125, éclair ≤ créneau, facteurs de lumière 0..2, intensités 0..1, `fog_distance` ]0 ; 2], vent 0..10, éclairs seulement dans l'orage et au plus un par créneau, somme des `chance` > 0).
- **Pluie** : la carte de hauteur qui arrête les gouttes (`GPUParticlesCollisionHeightField3D`, 256², la plus petite résolution possible) est recentrée à la main par paliers de 8 m (`COLLIDER_STEP`, marge de 6 m) au lieu de suivre la caméra, qui la refaisait à chaque texel parcouru.
- **Modèle** (`systems/weather/weather.gd`, `class_name Weather`, statique) : toutes les `change_period_s`, un tirage haché (graine, numéro de période) choisit un état selon les `chance` ; l'intensité (0..1) vaut le centre de la bande de cet état (bandes de 0,25). Entre deux tirages, elle glisse par `smoothstep` : un passage d'ensoleillé à orage traverse nuageux puis pluie (au moins ~40 s chacun), jamais de saut. État affiché = bande de l'intensité ; valeurs continues = celles des états, fondues sur ± `blend` autour des seuils. Éclairs : créneaux de `flash_slot_s` hachés, probabilité `lightning_per_min × flash_slot_s / 60`, seulement quand l'état affiché est l'orage ; instant, direction (12° à 55° au-dessus de l'horizon) et forme (deux traits puis une lueur) hachés.
- **API** : `Weather.sample_at(def, seed, t, day_amount) -> WeatherSample` ; `sample_into(out, mix_out, def, seed, t, day_amount) -> bool` (chemin chaud de `World`, sans allocation : remplit l'échantillon et les réglages fondus réutilisés ; faux sans météo utilisable ; même résultat que `sample_at` + `mix_at`) ; `state_at(def, seed, t) -> StringName` ; `mix_at(def, seed, t) -> WeatherStateDef` (réglages fondus, `null` sans météo) ; `intensity_at`, `state_for`, `current_state()` (monde de `Db`, horloge de `Game`). Constantes `SUNNY`, `CLOUDY`, `RAIN`, `STORM`, `STATES`.
- **`WeatherSample`** (`systems/weather/weather_sample.gd`, contrat avec les effets) : `state`, `cloud_cover`, `rain`, `storm`, `flash` (0..1), `flash_dir` (unitaire, au-dessus de l'horizon), `wind` (direction × force, repère de `wind_direction`), `day_amount` ; `reset(day)` rend les valeurs par défaut (réutilisation).
- **Réglages lus par `World`** (`Settings.get_value` à la création, puis `value_changed`) : `shadows` (0 coupe `shadow_enabled` du soleil ; 1 à 3 : portée des ombres 60 / 80 / 100 m, l'atlas et le filtre sont réglés par `Settings`), `ssao` (`Environment.ssao_enabled`, rayon 1,5, intensité 1,5) et `view_distance` (voir Streaming). Valeurs par défaut = rendu d'origine.
- **Branchement** (`World._update_lighting`, chaque image, tous les pairs) : énergie du soleil × `sun_energy`, `shadow_opacity` des ombres, ambiante × `ambient_energy` et tirée vers le gris (`ambient_grey`, aussi la couleur du brouillard), distances du brouillard × `fog_distance` (`fog_amount_at` en tient compte). Avec affichage seulement (`Vfx.has_display()`) : globaux de shader `wind_direction` et `wind_strength` (§17.4) réglés par la météo, rendus aux valeurs du projet à la sortie du monde ; nœud `World/WeatherFx` (`systems/weather/fx/weather_fx.tscn`, `class_name WeatherFx extends Node3D`) : `setup(env, sun)` une fois (il remplace lui-même le matériau du ciel, identique à l'actuel quand `cloud_cover` = 0), `apply(sample, camera)` chaque image ; il ne touche ni soleil, ni ambiante, ni brouillard, ni vent, sauf le flash d'éclair qu'il ajoute lui-même. Serveur dédié et tests headless : aucun nœud d'effet. `World.get_weather() -> WeatherSample` : dernier échantillon.
- **Coût du ciel** : Godot recalcule la carte de rayonnement du ciel (reflets, ambiante) quand un uniform du matériau change, quand une lumière lue par le shader (`LIGHT0_*`) bouge, et à chaque image si le shader lit `TIME`. `weather_sky.gdshader` ne lit donc ni `LIGHT0_*` ni `TIME` : l'astre vient des uniforms `sun_dir`, `sun_light` (couleur linéaire × énergie) et `sun_enabled`. `WeatherFx.apply` ne pousse un uniform qu'au-delà d'un seuil (0,5 % relatif ; direction de l'astre 0,1°), sauf pendant un éclair (`flash`, `flash_dir`, `bolt_seed`, `bolt` à chaque image ; `flash` remis exactement à 0 à la fin) : soleil et lumière restent continus, seul le ciel suit par pas. Dérive des nuages : à l'écran par le global de shader `sky_cloud_offset` (chaque image, sans recalcul), dans la carte par `cloud_offset` poussé par pas **absolus** de 0,005 (`CLOUD_OFFSET_EPS`, `AT_CUBEMAP_PASS`), même valeur de départ pour les deux. Le motif n'est pas périodique (hachage entier, octaves tournées et ×2,03) : le décalage croît sans fin, intégré en double précision (dans un `Vector2`, simple précision, les pas d'une image se perdraient au-delà de ~1000 unités) ; un seuil relatif le pousserait à 25 unités près après des heures. Lu en simple précision par le shader : après 24 h de vent fort (~2600 unités), écart sous 1/500 de cellule de bruit. Ciel de `world.tscn` en `PROCESS_MODE_INCREMENTAL`, rayonnement 128. Mesuré : GPU du monde au niveau de la scène sans monde (0,25 ms contre 0,35), mémoire vidéo 142 → 115 Mo ; rendu identique (jour, crépuscule, nuit, orage, éclair). Le ciel procédural sans météo (`WorldDef.weather` nul) suit encore l'astre à chaque image.
- **Réglage de l'île** (`data/world/island.tres`) : période 240 s, `blend` 0,08 ; chances 0,52 / 0,2 / 0,16 / 0,12. Mesuré sur 23 jours (test) : ensoleillé ≈ 45 % (≈ 7 min en moyenne), nuageux ≈ 28 % (≈ 2,5 min), pluie ≈ 17 % (≈ 2,3 min), orage ≈ 9 % (≈ 3,4 min), ≈ 5,6 éclairs par minute d'orage. Soleil ×1 / 0,55 / 0,35 / 0,22 ; brouillard ×1 / 0,85 / 0,62 / 0,48 ; vent 1 / 1,4 / 1,9 / 2,8.
- **HUD** : l'indicateur sous la mini-carte (`ui/hud/day_night.gd`) affiche l'heure du jeu « HH:MM » (pas de 5 min ; `time_of_day` 0 = lever = 6:00, `1 − night_fraction` = coucher = 20:00, linéaire par morceaux : 14 h de jour en 14 min, 10 h de nuit en 6 min ; fonctions pures `minutes_of_day(tod, night_fraction)` et `format_clock(minutes, step)`), le soleil ou la lune, le nom et l'icône de la météo (soleil — étoiles la nuit, nuage, nuage + pluie, nuage + éclair), rafraîchis deux fois par seconde.
- Tests : `tests/weather_fx/` (seuils et cadence des uniforms du ciel, éclair), `tests/world/test_streamer_budget.gd` (budget, sites en arrière-plan et synchrones, libération par morceaux, plafond de visibilité, `all_sites`), `tests/weather/` (déterminisme entre pairs, continuité, proportions, éclairs, validation, branchement dans le monde), `tests/ui/test_day_night.gd` (heure, icône).

---

### 15.2 Collisions des décors
Les décors **solides** bloquent joueurs, caméra (SpringArm, masque WORLD | CAMERA), projectiles et rayons de ligne de vue (couche WORLD) ; les autres se traversent.
- **Forme** : chaque scène de décor solide (`visuals/props`) porte un `StaticBody3D` « Solide » (couche WORLD, masque 0) et une forme simple, debout, mesurée sur le modèle (`assets/models/props/*.glb`) et enfoncée de 0,4 m sous le pied (pentes). Source unique : les **sites** qui instancient ces scènes (`bois_central`, camps, Anse aux Crabes, Vieux Chêne…) ont la collision sans rien changer à leurs scènes, sur tous les pairs (les sites sont chargés partout).

| Scène | Forme (repère du décor, échelle 1) | Modèle mesuré |
|---|---|---|
| `tree` | cylindre r 0,30, h 2,6 (−0,4 → 2,2) | tronc r 0,30, houppier dès 1,5 m |
| `birch` | cylindre r 0,20, h 3,0, décalé z −0,05 | tronc r 0,17, penché |
| `pine` | cylindre r 0,30, h 3,0 | tronc r 0,20 (branches basses r 1,7 traversées) |
| `windswept_tree` | cylindre r 0,30, h 2,2, décalé x −0,1 | pied r 0,24, couché vers −x |
| `rock` | boîte 1,7 × 1,6 × 1,45, centre (0,22 ; 0,4 ; −0,1) | 2,0 × 1,2 × 1,72, décentré (85 % de l'emprise : rocher arrondi) |
| `mossy_boulder` | boîte 1,85 × 1,7 × 1,4, centre (−0,12 ; 0,45 ; 0,03) | 2,16 × 1,38 × 1,61 |
| `stump` | cylindre r 0,40, h 0,95 | r 0,42, h 0,55 |
| `fallen_log` | boîte 2,8 × 1,0 × 0,6 | 2,86 × 0,65 (tronc) × 0,64 |
| `camp_tent` | boîte 3,2 × 2,6 × 3,4 | 3,5 × 2,26 × 3,5 (tente en A) |
Sans forme (traversables) : herbes, fleurs, fougères, bruyère, ajonc, roseaux, buissons, herbe sèche, bois flotté (branche fine), champignons, blé, tombes, panneaux. `old_oak` (Vieux Chêne), étals de marché, menhirs, rochers de l'antre et bâtiments ont déjà leurs corps dans les scènes de site.
- **Dispersion** (`ScatterRule.solid`, défaut faux = comportement d'origine) : décidé **par règle**, d'après l'échelle — `island.tres` : arbres (3 règles), bouleaux, pins, arbres couchés par le vent, rochers (prairie, rivage, lande, rivage de lande), rochers moussus, souches, troncs couchés ; **pas** les cailloux de lande (`rock.tscn` à 0,2–0,45 : 0,24 à 0,54 m de haut), ni bois flotté, buissons, fleurs, fougères, roseaux, bruyère, ajonc, herbe sèche. `TerrainChunk.build` pose les formes de la scène du décor (`solid_shapes_of`, lues une fois et gardées ; `ChunkStreamer.setup` les lit d'avance : `warm_solid_shapes`) comme `CollisionShape3D` « `Solide_<nom du décor>_<i>` » sur le **StaticBody du chunk** (un seul corps par chunk, couche WORLD) : dimensions recalculées à l'échelle (s, sy, s) du tirage (rayon × s, hauteur × sy, boîte composante par composante ; pas de forme mise à l'échelle), au cap du tirage. Le corps propre de la scène est **retiré** de tout décor dessiné (solide ou non) : il n'existerait que chez les clients.
- **Serveur** : le tirage est pur (`_compute_scatter`, un flux par règle) ; sans affichage, `compute` ne tire que les règles solides (`solid_only`) et `build` pose les mêmes formes : mêmes collisions sur tous les pairs (vérifié forme par forme, `tests/world/test_decor_collision.gd`). Projectiles (rayon WORLD | HURTBOX), mêlée (ligne de vue WORLD), chute du rocher, sélection sous le réticule : arrêtés par un tronc côté serveur comme chez le client. L'interaction (touche E) se juge à la distance, sans rayon : un point de récolte au pied d'un arbre reste utilisable.
- **Coût mesuré** (63 chunks de l'île, headless) : 11,4 formes par chunk en moyenne, 24 au plus ; calcul serveur 8,1 ms par chunk contre 7,6 pour les hauteurs seules (fil de travail) ; construction 0,16 ms par chunk (fil principal, budget 3 ms).
- **Routes, apparition** : les règles solides gardent `min_road_distance` (depuis le **bord** de la route) ≥ l'emprise de leur forme à l'échelle maximale et `min_site_distance` > 0 ; les points de réapparition des villes restent dégagés des corps de site (`tests/sites`) ; point d'apparition et routes autour de Blémont sondés libres en session (`World.solid_at`).
- **Monstres** : ils se déplacent par position directe (pas de `move_and_slide`) et ne sont donc pas arrêtés par la physique. Leurs **buts d'errance** évitent les obstacles solides : `Monster.wander_goal_ok` refuse un trajet dont un point (tous les 0,5 m) touche un obstacle (`World.solid_at` : cylindre posé de 0,3 à 1,8 m au-dessus du sol, sol des chunks exclu, rayon 0,6 × `body_radius` borné à [0,2 ; 0,6]) ; départ déjà dans un obstacle ignoré (pour en sortir). La **poursuite** va droit vers le joueur : un monstre peut frôler ou traverser un tronc en chassant (accepté).
```gdscript
func solid_at(pos: Vector3, radius: float) -> bool   # World : obstacle solide (décor, bâtiment) dans le cylindre posé au sol en pos
```

## 16. Sauvegarde

Serveur uniquement. `user://saves/default/world.json` (`WorldState` + heure du jour) et `user://saves/default/players/<token>.json` (`Player.to_dict()` + `Quests.to_dict(peer_id)`). Chaque fichier porte `"v": 1`. Le livre est sauvegardé pile par pile (`CardStack.to_dict`, dont `in_page` et `left_s` : temps restant d'une torche, §9.5) avec `completed` et les favoris (liste de `QUICK_SLOTS` `card_id`, §9.4) ; au chargement, `Book` rétablit lui-même l'invariant des pages (§9.3). Ordre de `Player.from_dict` : livre, puis équipement (validé contre le livre), puis PV bornés au `max_hp` qui résulte de l'équipement, puis position, appliquée aussi chez le propriétaire par `teleport`. Écriture atomique (fichier temporaire puis renommage ; un `.tmp` orphelin est ignoré à la lecture et remplacé à l'écriture suivante). Un identifiant de carte ou de quête inconnu au chargement est écarté **avec** un `push_warning` nommant l'identifiant ; si des cartes ou favoris sont écartés, l'original est d'abord copié en `<fichier>.bak` (`push_error`). Un fichier corrompu (JSON, version, clé `player`/`world` invalide, **livre absent ou invalide**) est renommé `.broken`, signalé, et le joueur (ou le monde) repart à neuf : jamais d'échec muet.

Lecture en trois issues (`Save.LoadResult`, T20, R2 S1) : `ABSENT` (aucun fichier, ou fichier corrompu mis à l'écart) → neuf ; `OK` ; `ERROR` = fichier **présent mais inutilisable** (impossible à ouvrir, à renommer en `.broken` ou à copier en `.bak`) → `push_error`, le chemin est **verrouillé** : toute écriture dessus est refusée (`push_warning`) jusqu'à une relecture réussie ; le joueur joue la session à neuf, prévenu par `Game.notify`, et la vraie sauvegarde n'est jamais écrasée. Même règle pour `world.json`. Un joueur sauvegardé mort revient au cimetière à PV pleins (§8.2). `rest_site` / `last_town` d'un site disparu du contenu sont écartés au chargement (§8).

Côté **client**, un seul fichier : `user://settings.cfg` (`Settings`, §4.8), qui contient les touches (`[bindings]`) et les réglages (`[video]`, `[audio]`, `[controls]`) ; avec `user://profile.cfg` (nom, jeton). Un fichier de réglages illisible est signalé (`push_error`), copié en `settings.cfg.broken` puis remplacé par les valeurs par défaut ; une section `[bindings]` absente est signalée (`push_warning`), une valeur de réglage invalide aussi (valeur par défaut). `set_value` et `rebind` réécrivent le fichier entier : les deux familles de clés y restent toujours.

---

## 17. Pipeline d'assets

**Règle d'isolation** : le gameplay ne référence jamais un `.glb`. Il instancie une scène de `visuals/` (racine `Node3D` sans script, origine aux pieds). Ces scènes contiennent d'abord des primitives ; on remplace ensuite leur contenu par le modèle, sans toucher au reste.

**Niveau visé** : premier jet. Formes simples et lisibles, pas de détail ; ce qui compte est la silhouette, l'échelle et, pour les monstres, des animations logiques.

### 17.1 Conventions Blender → Godot
- 1 unité = 1 mètre. Transformations appliquées. Origine au sol, au centre.
- Face avant du modèle vers −Y Blender (devient +Z Godot) ; la scène de `visuals/` fait le demi-tour si nécessaire.
- Export glTF binaire, +Y vers le haut : `assets/models/<catégorie>/<nom>.glb`, noms en `snake_case`.
- Couleurs plates : matériaux nommés `mat_<couleur>`, palette commune (`tools/blender/lib/`), **pas de textures** dans cette phase. Budgets : décor ≤ 500 triangles, objet ≤ 300, personnage et monstre ≤ 1500, bâtiment ≤ 3000.
- Collisions par suffixe d'objet reconnu à l'import : `-colonly`, `-convcolonly`. Les bâtiments ont une collision simplifiée, pas le maillage visuel.
- Zones spéciales : un objet vide nommé `zone_<nom>` marque l'emplacement d'une `Hurtbox` ; dans la scène de `visuals/`, le repère reste un `Marker3D` enfant direct de la racine, placé au même endroit.
- Décors, bâtiments et objets : maillages statiques. Monstres, joueur et PNJ : animés (§17.2).

### 17.2 Monstres animés
Le plus simple qui passe sans surprise de Blender 5.2 à glTF puis à Godot 4.7 :
- **Une armature simple, liaison rigide.** 4 à 8 os (racine, corps, tête, membres utiles). Toutes les parties sont jointes en **un seul maillage** ; chaque partie est pesée à 100 % sur **un seul os** (pas de déformation, pas de peinture de poids). Pas de contraintes, pas de cinématique inverse, pas de clés de forme.
- **Une action par animation, portée par l'armature**, nommée exactement `idle`, `run`, `attack`, et si possible `hit`, `death`. 24 images par seconde. `idle` et `run` : première et dernière poses identiques (elles seront bouclées). `attack` : impact à l'image 10 (0,4 s), durée totale 0,7 à 1,2 s.
- **Export** : chaque action est posée sur une piste NLA du même nom, export en mode pistes NLA (`export_animation_mode='NLA_TRACKS'`), animations échantillonnées. Le nom de la piste devient le nom de l'animation dans Godot.
- **Vérifié (Blender 5.2.2, Godot 4.7.2)** : les noms de pistes NLA ressortent à l'identique dans l'`AnimationPlayer` importé (`idle`, `run`, `attack`, sans animation `RESET`) ; durée = (dernière image − première) / 24, donc `attack` de 0 à 20 dure 0,833 s, et l'image 10 tombe à 0,417 s (≈ `ATTACK_IMPACT_T`). `export_animation_mode='ACTIONS'` donne aussi les bons noms ; `'ACTIVE_ACTIONS'` n'exporte rien (aucune action active après la mise en pistes). Arbre importé : racine `Node3D` > nœud d'armature > `Skeleton3D` > maillage, et `AnimationPlayer` sous la racine.
- **Contrôle obligatoire après import** : l'`AnimationPlayer` du `.glb` contient bien `idle`, `run`, `attack` avec ces noms exacts. Si l'export produit d'autres noms, on corrige le script d'export, jamais le code du jeu.
- Le cyclope garde la tête fixe (zone `eye`) ; le feu follet n'a qu'un ou deux os (flottement, pulsation).
- **Joueur** (§8.3) : même technique. Os : `root`, `body`, `head`, `arm_l`, `arm_r`, `hand_r` (enfant de `arm_r`, au bout du bras), `leg_l`, `leg_r`. Actions `idle` (0 → 24), `walk` (0 → 16), `sprint` (0 → 12), `jump` (0 → 6, pose tenue), `cast` et `attack` (0 → 12, geste à l'image 3), `death` (0 → 18, pose tenue). Contrôle : `check_glb.ps1 -Require idle,walk,sprint,cast,attack`.
- **PNJ** (§13) : le même corps et la même armature que le joueur (un seul script de base), un accessoire et une couleur par rôle, **une seule action `idle`**. Contrôle : `check_glb.ps1 -Require idle`.

### 17.3 Outils et répartition du travail
| Outil | Rôle | Parallélisme |
|---|---|---|
| **Blender en ligne de commande** (`"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python-exit-code 1 --python <script> -- <arguments>` ; raccourci vérifié : `powershell -File tools\assets\build.ps1 <script>`) | Construit, anime, exporte et rend. Chaque script part d'une scène vide. | **Autant de processus que d'agents** (vérifié : deux Blender simultanés sans conflit). |
| **Codex CLI** (PowerShell, depuis la racine du worktree : `$OutputEncoding = [System.Text.UTF8Encoding]::new($false); Get-Content fiche.md -Raw -Encoding UTF8 \| codex exec -s workspace-write -c 'windows.sandbox="unelevated"' -C . -`) | Écrit les scripts `bpy` à partir d'une fiche précise. | Un appel par modèle ou par petit lot. |
| **Agent Claude (Sonnet)** | Écrit la fiche, lance Blender lui-même, **regarde les rendus**, contrôle l'import Godot, corrige ou fait corriger. | Un agent par catégorie, périmètres exclusifs. |
| **Blender MCP** (instance avec interface) | Inspection ponctuelle d'un cas difficile. Jamais nécessaire. | **Un seul agent à la fois** ; par défaut, personne. |

Règles :
- **Codex écrit, Claude vérifie.** Le compte rendu de Codex ne prouve rien : l'agent relance lui-même le script, lit les images (`Read` sur les PNG) et lance le contrôle Godot. Trois allers-retours au plus avec Codex sur un même modèle ; ensuite l'agent corrige le script lui-même.
- **La fiche donnée à Codex** est autonome : dimensions en mètres, liste des parties (forme, taille, position, couleur), os et parties rattachées, poses clés de chaque animation avec leurs images, chemins de sortie **relatifs au dépôt**, fonctions de `tools/blender/lib/` à utiliser, conventions de §17.1 et §17.2. Aucune information personnelle, aucun chemin absolu.
- Codex tourne en bac à sable `workspace-write`, jamais en accès complet. **Sur ce poste, `-s workspace-write` seul retombe en lecture seule** (« sandbox: read-only », toute commande « blocked by policy ») : `-c 'windows.sandbox="unelevated"'` est indispensable. Sans `$OutputEncoding` en UTF-8, les accents de la fiche arrivent en « ? ». Codex peut lancer Blender depuis son bac à sable si la fiche lui donne le chemin de `blender.exe` ; sinon il écrit seulement le script. Dans tous les cas ses rendus ne prouvent rien : l'agent relance `build.ps1`.
- Piège Blender : dans `key_pose`, `loc` et `rot` sont dans les axes **locaux de l'os** (os vertical : monter = `loc (0, +d, 0)`) ; détail dans `tools/assets/README.md`.
- **Scripts versionnés** : `tools/blender/<catégorie>/<nom>.py` ; un modèle se régénère par une commande. Bibliothèque commune en lecture seule pour les agents d'assets : `tools/blender/lib/pi_common.py` (scène vide, palette et matériaux, primitives, armature rigide, pose de clés, pistes NLA, export `.glb`, rendus).
- **Rendus de contrôle** dans `.verify/renders/<catégorie>/<nom>_*.png` (non versionnés) : 512 px, moteur Cycles sur processeur, 16 échantillons (fonctionne sans affichage). Modèle statique : vues de face, de côté et de trois quarts. Monstre : en plus, **trois images par animation** (début, milieu ou impact, fin).
- **Contrôle Godot** : `tools\assets\check_glb.ps1 <chemin .glb>` importe le fichier et affiche triangles, boîte englobante, noms des nœuds, animations et leurs durées ; code de sortie non nul si un budget ou le contrat d'animation est violé.

### 17.4 Vent sur les décors
- **Shader partagé** `visuals/shaders/wind_sway.gdshader` (spatial, `cull_disabled`, burley, schlick-ggx : même ombrage que les `StandardMaterial3D` importés des `.glb`). Déplacement en espace objet ∝ (hauteur / hauteur du décor)² : pied fixe, cime qui plie. Phase : rafale commune qui traverse le paysage dans le sens du vent (position monde de l'instance, `NODE_POSITION_WORLD`) + décalage pseudo-aléatoire par instance + frémissement fonction de la position de repos du sommet (pas de déchirure entre faces). Les petites plantes oscillent plus vite (fréquence ∝ 1/√hauteur, bornée). Les ombres suivent.
- **Réglage unique** : uniformes globaux de `project.godot` `[shader_globals]` : `wind_direction` (vec2, xz monde, normalisé dans le shader ; défaut (1 ; 0,35)), `wind_strength` (float, 1), `wind_speed` (float, 1). Modifiables en jeu par `RenderingServer.global_shader_parameter_set` (`World` ne pousse le vent de la météo que s'il change de plus de 0,001). Même section : `sky_cloud_offset` (vec2), décalage des nuages du ciel à l'écran (§15.1).
- **Application en une étape** : nœud `WindSway` (`systems/world/wind_sway.gd`, `class_name WindSway`, `extends Node`) enfant direct de la racine d'une scène de `visuals/` (la racine reste un `Node3D` sans script, §17), propriété `strength` = déplacement de la cime en m sous un vent 1. Au `_ready`, sur un pair **avec affichage** (`Vfx.has_display()` ; serveur dédié et tests headless : rien), `WindSway.apply(racine, strength)` remplace chaque surface `StandardMaterial3D` (couleur unie, sans texture, opaque, sans couleur de sommet, ombrée par pixel) des `MeshInstance3D` du décor par un `ShaderMaterial` posé en **surcharge de surface** (le maillage importé n'est pas touché ; un `material_override` est remplacé de même). Couleur, rugosité, métal et spéculaire sont repris. Hauteur du décor et axe de hauteur (transformation racine → maillage) calculés une fois. Les matériaux sont **mis en cache** par (matériau d'origine, force, hauteur, axe) : toutes les instances d'un même décor partagent les mêmes `ShaderMaterial`. Un matériau non convertible est laissé tel quel avec un `push_warning` unique.
- Forces posées : arbre 0,35 ; vieux chêne 0,25 (très léger sur 10 m) ; herbes hautes 0,15 ; blé 0,14. Rochers, bâtiments, objets : pas de `WindSway`. Vérifié par `tests/visuals/test_wind_sway.gd`.

---

---

## 18. Validation headless

```powershell
# Attention : « Godot_v4.7.2-stable_win64.exe » dans Downloads est un DOSSIER ; le binaire est dedans.
$GODOT = "C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
powershell -File tools\verify.ps1                 # écrit par T0 ; code de sortie 0 = tout est vert
powershell -File tools\verify.ps1 -Test book      # n'exécute que les fichiers de test dont le chemin contient « book »
```
`verify.ps1` enchaîne : (1) `--headless --path . --import` (réimporte et reconstruit le cache des `class_name`) ; (2) `--headless --path . res://tests/test_runner.tscn` (les tests, code de sortie ≠ 0 si échec) ; (3) `--headless --path . --quit-after 120` (démarrage de la scène principale). Chaque étape écrit son journal dans `.verify/<étape>.log` (`--log-file`, non versionné) ; le script échoue si le code de sortie est non nul ou si le journal contient `SCRIPT ERROR`, `Parse Error` ou `ERROR:` hors d'un bloc d'erreurs attendues. Le binaire est pris dans la variable d'environnement `GODOT` si elle est définie, sinon à l'emplacement ci-dessus.

Pièges connus :
- Godot sort avec le code **0 même après une `SCRIPT ERROR`** ou une erreur d'analyse : seul le journal fait foi. Le code de sortie et `--log-file` sont fiables depuis PowerShell (`Start-Process -PassThru`, lire `$proc.Handle` avant d'attendre). La variante `_console.exe` est dans le même dossier que le binaire.
- `--import` n'analyse pas les scripts qu'aucune scène ne charge : `tests/contracts/test_all_load.gd` charge chaque `.gd`, `.tscn` et `.tres` du projet pour attraper ces erreurs.
- `.godot/` n'est pas versionné : dans un worktree neuf, lancer `--import` avant tout.
- Godot crée un fichier `.uid` à côté de chaque script : **il se versionne**.
- Les tests se lancent comme une scène, pas avec `--script` (les autoloads n'y sont pas fiables).

Tests : `tests/<système>/test_*.gd` (jamais à la racine de `tests/`, réservée au lanceur), classe `extends TestCase`, méthodes `test_*`, assertions `assert_true`, `assert_false`, `assert_eq` (nombres comparés à epsilon près, `String` et `StringName` égaux si même texte), `assert_null`, `assert_not_null`, `fail` ; attentes `wait_frames(n)`, `wait_physics_frames(n)`, `wait_seconds(s)` ; les méthodes peuvent utiliser `await`. Une instance neuve par méthode : `before_each()` → `test_*()` → `after_each()` ; les nœuds ajoutés par `add_child` sont libérés avec l'instance ; `Db.clear_test_defs()` est appelé après chaque méthode.

Le lanceur s'exécute en pair hors-ligne (`OfflineMultiplayerPeer` : `multiplayer.is_server()` vrai, identifiant 1 — vérifié par T0), ce qui permet de tester toute la logique serveur. Il **n'appelle pas** `Net.start_solo()` (qui charge le monde) : un test qui veut une session complète l'appelle lui-même puis appelle `Net.leave()`.

**Toute erreur journalisée pendant un test le fait échouer** (`push_error`, `SCRIPT ERROR`), même si ses assertions passent. Pour tester un cas d'erreur volontaire : `begin_expect_errors()` … `var n := end_expect_errors(1)` — les erreurs du bloc sont comptées (échec si moins que le minimum) et `verify.ps1` ignore les lignes du journal situées entre les deux marqueurs. Les `push_warning` ne font jamais échouer.

---

## 19. Conventions de code

- GDScript **entièrement typé** (variables, paramètres, retours). C'est imposé par `project.godot` (`debug/gdscript/warnings/untyped_declaration = Error`) : une déclaration non typée est une erreur d'analyse. `:=` (inférence) est accepté ; les variables de boucle `for` en sont dispensées ; les lambdas doivent typer paramètres et retour (`func(a: int) -> bool:`). Indentation par tabulations (convention Godot ; ne pas mélanger avec des espaces). Fichiers `snake_case.gd`, classes `PascalCase`, signaux au passé (`died`, `changed`), constantes `MAJUSCULES`.
- Identifiants de contenu : `StringName` en `snake_case` sans accent (`&"farine_de_ble"`). Textes affichés en français dans les données.
- RPC : uniquement les deux formes de §7.2, préfixes `_req_` et `_cl_`.
- Toute fonction « SERVEUR » commence par `if not Net.is_server(): return` (ou un `assert`).
- Aucun accès du type `get_node("/root/…")` ou `get_parent().get_parent()` vers un autre système : passer par `Player.<composant>`, les autoloads, ou `Events`.
- Aucune erreur avalée : `push_error` / `push_warning` avec le contexte, et un retour explicite. Pas de valeur de repli silencieuse.
- Pas d'identifiant de contenu dans le code (hors tests). Pas de nombre magique de gameplay dans le code : il va dans la Resource.
- Un commentaire d'en-tête par fichier : rôle, côté d'exécution (serveur / client / les deux).
- Interface : textes en français, thème commun `ui/theme.tres` (T0).

---

## 20. Modifier un contrat

Un agent qui a besoin d'un champ, d'un signal ou d'une méthode absents : (1) ne modifie pas les fichiers de `core/` hors de son périmètre ; (2) contourne localement si possible ; (3) écrit la demande dans la rubrique « risques » de son rapport, avec la signature proposée. L'orchestrateur applique le changement entre deux vagues et met ce document à jour. Ajouter un champ `@export` avec valeur par défaut à une Resource est toujours compatible ; renommer ou retirer ne l'est jamais.

---

## 21. Décisions arrêtées et extensions prévues

**Aucune question ouverte.** T0 est fait ; le lot de décisions « combat et interface » validé ensuite est décrit dans les sections concernées et son application au code est listée en §22.

Décisions de l'utilisateur, toutes intégrées :
- Coopératif, pas de joueur contre joueur pour l'instant.
- Hôte-joueur ; serveur dédié gardé possible (`--server`).
- Le Jenny est une carte ; économie en §5.5.1 et `CARDS.md` §4.
- Trois modes de carte : consommable, durée, définitive (usages illimités). Caillou et Rocher sont consommables avec sources répétables.
- Livre = pages numérotées + 45 emplacements libres ; but du jeu = remplir toutes les pages (§9.3).
- Réapparition au choix : taverne (repos payé) ou cimetière de la dernière ville visitée (§8.2).
- Cycle jour/nuit de 20 minutes dont 6 de nuit ; heure affichée de 6:00 (lever) à 20:00 (coucher). Météo à quatre états sans état réseau (§15.1).
- La Fronde est gardée.
- Ciblage par Tab (mêlée verrouillée, cadre de cible, cartes autoguidées) ; cartes en visée libre au réticule ; œil du cyclope visé au réticule (§11.1).
- Clic droit = livre ; touches modifiables (§4.8, §8.1) ; mode combat, barre rapide de 9, page Favoris, livre complet sur B, emplacements libres triés seuls (§9.4).
- Boule de feu, 46e carte, avec explosion de zone (§11, `CARDS.md`).
- Menace, laisse, meute, butin personnel, mise à l'échelle des PV par joueur engagé (§14.1 à §14.3).
- Pas de coups critiques ni d'esquive dans cette phase.
- Pas de tir ami : la règle est `CombatRules.can_hit` (§11), seul endroit à modifier pour un mode PvP (G1).
- Assets de premier jet par Codex et Blender en ligne de commande ; monstres animés (`idle`, `run`, `attack`), visuels logiques des projectiles et des sorts (§11.2, §14.4, §17).
- Un coup de monstre rate si la cible sort de `attack_range` × 1,2 pendant l'armement (§14.4) : c'est la seule esquive de cette phase.
- Joueur animé (`idle`, `walk`, `sprint`, `jump`, `cast`, `attack`, `death`) avec l'arme équipée en main ; PNJ : `idle` seulement (§8.3, §13). La Fronde a son propre projectile et son propre modèle, tenu en main pendant le tir (§8.3, §11.2).
- Un geste (`cast`, `attack`) prend tout le corps, sans mélange avec la marche. **Extension prévue** : mélange haut et bas du corps (`AnimationTree`), sans changer les noms d'animations ni `anim_state`.

Extensions prévues, sans code dans cette phase, vérifiées compatibles avec les contrats : échange de cartes entre joueurs, puis hôtel des ventes (§9.3) ; limite d'exemplaires par carte dans le monde (§9.3) ; joueur contre joueur (toute `Hurtbox` accepte un `DamageInfo`) ; autres biomes (§15) ; ordre manuel des emplacements libres (§9.4) ; critiques et esquive (§11).

---

## 22. Delta contrats post-T0

Bon de commande pour l'agent qui met le code des contrats (commit `50e4218`) au niveau de ce document. Rien d'autre ne change. Comme en T0 : signatures exactes, corps vides renvoyant une valeur neutre, aucune logique de jeu. À la fin, `tools\verify.ps1` doit sortir en 0.

### 22.1 `project.godot`
| Élément | Changement |
|---|---|
| `[autoload]` | Ajouter `Settings="*res://core/autoload/settings.gd"` en dernier (après `Save`). |
| `book_toggle` | Remplacer Tab par le **bouton droit de la souris**. |
| `book_browse` | **Nouvelle** action : touche physique B. |
| `target_next` | **Nouvelle** action : touche physique Tab (sans Maj). |
| `target_prev` | **Nouvelle** action : Maj + Tab (touche physique Tab, `shift_pressed`). |
| `target_pick` | **Nouvelle** action : bouton du milieu de la souris. |
| `card_use`, `attack`, `card_next`, `card_prev`, `card_slot_1…9`, `interact`, déplacements | Inchangés (seul le sens de `card_slot_N` change : lancer, plus sélectionner). |

### 22.2 Schémas `core/defs/` et `systems/cards/effects/` (ajouts de champs `@export`, valeurs par défaut indiquées)
| Fichier | Ajout |
|---|---|
| `card_def.gd` | `category: StringName = &"special"` |
| `monster_def.gd` | `leash_range: float = 40.0`, `pack_radius: float = 0.0`, `hp_per_extra_player: float = 0.5`, `loot_share_threshold: float = 0.2`, `active_range_m: float = 80.0`, `despawn_delay_s: float = 4.0`, `wander_radius_m: float = 6.0`, `wander_speed_factor: float = 0.5`, `rest_min_s: float = 2.0`, `rest_max_s: float = 5.0` |
| `spawn_projectile_effect.gd` | `explosion_radius: float = 0.0`, `explosion_damage: float = 0.0` |

### 22.3 `core/types/`
| Fichier | Changement |
|---|---|
| `effect_context.gd` | Ajouter `var locked: bool = false`. |

### 22.4 Autoloads
| Fichier | Changement |
|---|---|
| `core/autoload/settings.gd` | **Nouveau.** Signaux `bindings_changed`, `value_changed` ; méthodes `get_remappable_actions`, `get_action_label`, `get_binding_text`, `rebind`, `reset_defaults`, `get_option_keys`, `get_option_spec`, `get_value`, `set_value`, `apply_quality_preset`, `reset_section` (§4.8). |
| `default_bus_layout.tres` | Bus audio `Master`, `Music`, `Effects`, `Ambience` (volumes réglés par `Settings`). |
| `tests/settings/test_settings_values.gd` | Tests des réglages : schéma, validation, persistance, préréglages, application (viewport, images/s, bus). |
| `events.gd` | Ajouter les signaux `target_changed(target: Node3D)`, `ui_close_requested`, `options_open_requested`. |
| `game.gd` | Ajouter `get_entity(net_id: int) -> Node`. |

### 22.5 Composants
| Fichier | Changement |
|---|---|
| `systems/book/book.gd` | Ajouter `const QUICK_SLOTS := 9`, signal `favorites_changed`, `get_favorites()`, `uid_for_card(card_id)`, `use_slot(slot)`, `request_set_favorite(slot, card_id)`. **Remplacer** `selected_uid` par `selected_slot: int = 0` ; `selection_changed(uid)` par `selection_changed(slot: int)` ; `select(uid)` par `select_slot(slot: int)`. **Étendre** `request_use(uid, aim_origin, aim_dir, target_net_id: int = 0)`. |
| `systems/combat/health.gd` | Ajouter `set_max_hp(value: float, keep_ratio: bool = true) -> void`. |
| `systems/combat/melee_attack.gd` | Étendre `request_attack(aim_dir: Vector3, target_net_id: int = 0)`. |
| `systems/monsters/monster.gd` | Ajouter `var net_id: int`, `var target_peer: int`, `get_aim_point() -> Vector3`, `get_body_hurtbox() -> Hurtbox`, `add_threat(peer_id, amount)`, `get_threat(peer_id) -> float`, `get_engaged_peers() -> Array[int]`. |
| `systems/targeting/target_selector.gd` | **Nouveau.** `class_name TargetSelector extends Node`, constantes `RANGE_M`, `FOV_DEG`, signal `target_changed(target: Monster)`, `get_target`, `get_target_net_id`, `select_next`, `select`, `pick_under_aim`, `clear` (§11.1). |
| `systems/player/player.gd` | Ajouter `@onready var target_selector: TargetSelector`. |

### 22.6 Scènes
| Scène | Changement |
|---|---|
| `systems/player/player.tscn` | Ajouter le nœud `TargetSelector` (Node, `target_selector.gd`) après `MeleeAttack`. |
| `ui/hud/hud.tscn` | Ajouter les instances `QuickBar`, `TargetFrame` et `OptionsMenu`. |
| `ui/hud/quick_bar.tscn`, `ui/hud/target_frame.tscn`, `ui/options/options_menu.tscn` | **Nouvelles** scènes vides (racine `Control` plein écran, `mouse_filter` = ignorer), comme les autres sous-scènes du HUD. |
| `systems/combat/projectiles/fireball.tscn` | **Nouvelle** scène, racine `Projectile` (même script que `pebble.tscn`). |
| `visuals/items/fireball.tscn` | **Nouvelle** scène d'habillage vide (racine `Node3D`). |
| `systems/monsters/monster_base.tscn` | Ajouter un enfant `Hurtbox` nommé `Body` (zone `&"body"`, `health_path` vers `Health`), sans forme : chaque monstre hérité lui donne la sienne. |

### 22.7 Tests de contrats (`tests/contracts/`)
- Ajouter : autoload `Settings` et ses 5 méthodes + signal ; les 3 signaux d'`Events` ; `Game.get_entity` ; les méthodes, signaux et constantes ajoutés de `Book`, `Health`, `MeleeAttack`, `Monster`, `TargetSelector`, `Player.target_selector` ; les champs ajoutés de `CardDef`, `MonsterDef`, `SpawnProjectileEffect`, `EffectContext`.
- Retirer : `Book.select` et la propriété `selected_uid` (remplacées).
- Vérifier : les actions `book_browse`, `target_next`, `target_prev`, `target_pick` existent dans `InputMap` ; `book_toggle` est un bouton de souris ; `player.tscn` contient `TargetSelector` ; `hud.tscn` contient `QuickBar`, `TargetFrame`, `OptionsMenu` ; `monster_base.tscn` contient `Body`.
- `tests/contracts/test_all_load.gd` charge les nouvelles scènes sans autre modification.

### 22.8 Comportements à ne pas oublier (pour les tâches, pas pour le delta)
`Health.damaged` s'émet aussi quand `applied` vaut 0 ; `Health.max_hp` est répliqué pour les monstres ; `Game.spawn_entity` injecte `params["net_id"]` ; `Book.to_dict` porte les favoris ; les cartes de départ utilisables sont mises en favori par le serveur.

---

## 23. Delta contrats 2 (avant la vague 2)

Bon de commande, comme §22. Signatures exactes, aucune logique. `tools\verify.ps1` en 0 à la fin.

| Fichier | Changement |
|---|---|
| `core/defs/monster_def.gd` | Ajouter `@export var attack_windup_s: float = 0.4` (après `attack_cooldown_s`). |
| `systems/monsters/monster.gd` | Ajouter `const ATTACK_IMPACT_T := 0.4` et `var anim_state: StringName = &"idle"` (commentaire : répliqué, le setter joue l'animation — corps laissé à T12). |
| `tests/contracts/` | Vérifier le champ `MonsterDef.attack_windup_s`, la constante `Monster.ATTACK_IMPACT_T` et la propriété `Monster.anim_state`. |

Rien d'autre ne change dans les contrats :
- Aucune scène de contrat n'est modifiée. L'`AnimationPlayer` vit dans les visuels (`visuals/monsters/`, tâche T24), pas dans `monster_base.tscn`.
- `projectile.gd` et `falling_hazard.gd` (T6, fusionnés) ne changent pas : les effets visuels sont des nœuds enfants ajoutés aux scènes de projectiles par T22.
- `tests/visuals/test_visuals.gd` reste valable tel quel (recherche récursive des maillages, racine sans script, `zone_eye` enfant direct de la racine) : les visuels animés et les modèles importés le respectent.
- Les valeurs par monstre de `attack_windup_s` sont des données, posées par T12 dans `data/monsters/` : loup 0,5 (0,3 avant G2 : impossible à esquiver à réaction humaine ; recharge portée de 1,2 à 1,6 s pour couvrir l'animation) · monstre-arbre 0,6 · golem de pierre 0,7 · cyclope 0,8 · feu follet sans objet (il n'attaque pas). Pendant l'armement, un « ! » rouge (dessiné par-dessus tout, taille fixe) s'affiche au-dessus du monstre chez le joueur visé.

---

## 24. Delta contrats 3 (avant la vague 2)

Bon de commande, comme §22 et §23. Signatures exactes, aucune logique. `tools\verify.ps1` en 0 à la fin.

| Fichier | Changement |
|---|---|
| `core/defs/card_def.gd` | Ajouter `@export var held_visual: PackedScene` (après `stat_mods`), commentaire de §5. |
| `systems/player/player.gd` | Ajouter `const ACTION_HOLD_S := 0.4`, `var cast_card_id: StringName = &""` et `func play_action(action: StringName, card_id: StringName = &"") -> void` (corps vide : `pass`, rempli par T26, qui ajoute aussi `cast_card_id` aux propriétés d'`OwnerSync`). `anim_state` existe déjà : ne pas y toucher. |
| `systems/book/book.gd` | Ajouter `signal card_used(card_id: StringName)` (propriétaire : une carte vient d'être acceptée par le serveur). Déclaration seule ; l'émission, une ligne dans `_cl_use_result`, revient à T26. |
| `tests/contracts/` | Vérifier le champ `CardDef.held_visual`, la constante `Player.ACTION_HOLD_S`, la propriété `Player.cast_card_id`, la méthode `Player.play_action` (deux paramètres) et le signal `Book.card_used`. |
| `tools/assets/check_glb.ps1` et `check_glb.gd` | Ajouter l'option `-Require <liste de noms séparés par des virgules>` : chaque animation nommée doit exister (code 1 sinon), sans autre contrôle de durée. `-Animated` garde son sens actuel (monstres). Ajouter le cas à `selftest.ps1` et une ligne au tableau de `tools/assets/README.md`. |

Rien d'autre ne change dans les contrats :
- La scène `player.tscn` garde sa structure (`HandAnchor` existe déjà) ; `Equipment.weapon_card_id` est déjà répliqué.
- `Book` gagne un signal, rien d'autre ; `MeleeAttack` et `NPC` gardent leurs signatures ; T26 y ajoute seulement des appels internes.
- Un seul champ réseau nouveau, visuel : `Player.cast_card_id`, publié par le propriétaire comme `anim_state`. Le serveur ne le lit pas.
- Les valeurs de `held_visual` sont des données, posées par T26 dans `data/cards/` (hache, épée de fer, faux, pioche, les deux cannes à pêche, torche) et par T22 pour la Fronde.
