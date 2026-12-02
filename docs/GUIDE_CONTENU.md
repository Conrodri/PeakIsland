# PeakIsland — Ajouter du contenu sans écrire de code

Ce guide s'adresse à quelqu'un qui n'est pas programmeur. Il donne cinq recettes pas à pas : ajouter une **carte**, un **PNJ** (avec son dialogue), une **quête**, un **monstre** et un **biome**.

Chaque recette a été suivie pour de vrai (tâche T21). Le jeu contient maintenant un exemple de chaque, et ces exemples servent de modèles à recopier :

| Ajout | Exemple livré | Fichiers |
|---|---|---|
| Carte | **Pince de crabe** (matériau, carte libre) | `data/cards/pince_de_crabe.tres`, `data/recipes/vente_shop_port_pince_de_crabe.tres` |
| PNJ et dialogue | **Noé**, ramasseur d'épaves | `data/npcs/noe.tres`, `data/dialogues/noe.tres`, `world/sites/parts/cabane_de_noe.tscn` |
| Quête | **Les hameçons de Noé** (`q_pinces`) | `data/quests/q_pinces.tres` |
| Monstre | **Crabe des grèves** (`crabe`) | `data/monsters/crabe.tres`, `systems/monsters/crabe/crabe.tscn`, `visuals/monsters/crab.tscn` |
| Biome et lieu | **La lande** et l'**Anse aux Crabes** | `data/world/island.tres` (biome `lande`, site `anse_aux_crabes`), `world/sites/anse_aux_crabes.tscn` |

Ensemble, ils forment une petite histoire jouable. Au sud de Blémont, une lande descend vers la mer jusqu'à l'Anse aux Crabes. Noé y vit et demande trois pinces de crabe. Les crabes de la grève en lâchent une sept fois sur dix. Noé paie 12 Jennys, et Suzon, à Port-Goujon, rachète les pinces en trop pour 2 Jennys pièce.

Aucun fichier `.gd` (code du jeu) n'a été modifié pour ces ajouts. Les tests découvrent le contenu tout seuls (voir §7) : l'ajout n'a plus à les compléter, sauf pour les scénarios de bout en bout des cartes de butin, de quête ou de contexte.

---

## 1. Avant de commencer

### 1.1 Où vit le contenu

| Dossier | Contenu | Format |
|---|---|---|
| `data/cards/` | une carte par fichier | `.tres` (ressource `CardDef`) |
| `data/npcs/` | un PNJ par fichier | `.tres` (`NPCDef`) |
| `data/dialogues/` | un dialogue par fichier | `.tres` (`DialogueDef`) |
| `data/quests/` | une quête par fichier | `.tres` (`QuestDef`) |
| `data/recipes/` | une recette, un achat ou une vente par fichier | `.tres` (`RecipeDef`) |
| `data/monsters/` | un monstre par fichier | `.tres` (`MonsterDef`) |
| `data/world/island.tres` | le monde : biomes, lieux, routes, décor, cartes de départ | `.tres` (`WorldDef`), **un seul fichier** |
| `world/sites/` | une scène par lieu ; `world/sites/parts/` pour les morceaux réutilisables | `.tscn` (scène) |
| `visuals/` | l'apparence : personnages, monstres, objets, décors | `.tscn` |
| `systems/monsters/<id>/` | la scène de jeu de chaque monstre, héritée de `monster_base.tscn` | `.tscn` |

Le jeu lit **tout seul** chaque fichier `.tres` posé dans `data/<type>/`, sous-dossiers compris. Il n'y a aucune liste à tenir à jour dans le code.

### 1.2 Trois règles qui évitent la plupart des erreurs

1. **L'identifiant (`id`) est égal au nom du fichier**, en minuscules, sans accent ni espace, mots séparés par `_`. Exemple : `id = &"pince_de_crabe"` dans `pince_de_crabe.tres`. Les textes affichés (`display_name`, `description`, répliques) sont en français normal, avec accents.
2. **On se réfère aux autres contenus par leur identifiant**, jamais par leur nom affiché. Par exemple, le butin du crabe cite `pince_de_crabe`, pas « Pince de crabe ».
3. **Le plus sûr est de partir d'un fichier existant.** Dans l'éditeur Godot, ouvrez le panneau *Système de fichiers*, faites un clic droit sur un `.tres` voisin puis *Dupliquer…*, renommez-le, et modifiez les champs dans l'*Inspecteur*. On peut aussi recopier un fichier dans un éditeur de texte : le format est décrit en annexe A.

### 1.3 Comment le jeu signale une erreur de contenu : `Db.validate`

Au démarrage, le jeu relit tout le contenu et vérifie qu'il tient debout : chaque référence existe, chaque carte peut être obtenue et sert à quelque chose, chaque scène citée existe, et ainsi de suite. Chaque faute devient **une ligne d'erreur** de la forme :

```
ERROR: Db.validate : <quoi> '<identifiant>' (<quelle partie>) : <le problème>
```

Exemple réel, rencontré pendant T21, où le monstre a été écrit avant la carte qu'il lâche :

```
ERROR: Db.validate : monstre 'crabe' (butin) : carte inconnue 'pince_de_crabe'
```

On le lit ainsi : dans le monstre `crabe`, partie *butin*, la carte `pince_de_crabe` n'existe pas encore. Une fois la carte créée, l'erreur disparaît.

Où voir ces lignes :
- en lançant le jeu depuis l'éditeur : panneau *Sortie* / *Débogueur* ;
- après `verify.ps1` : dans `.verify/boot.log` (le démarrage du jeu) et en fin de `.verify/out.txt`, qui recopie les lignes fautives.

Le tableau ci-dessous reprend les messages de `core/autoload/db.gd`, avec leur sens :

| Message | Ce que ça veut dire | Que faire |
|---|---|---|
| `carte inconnue 'x'` | Un contenu cite une carte qui n'existe pas | Corriger la faute de frappe, ou créer `data/cards/x.tres` |
| `quête inconnue 'x'`, `PNJ '…' : dialogue inconnu 'x'` | Même chose pour une quête ou un dialogue | Idem |
| `carte 'x' : aucune source (ni recette, ni butin, …)` | Personne ne peut obtenir cette carte | La donner : butin, recette, récompense, `GiveCardAction`, dotation de départ |
| `carte 'x' : aucun usage (ni effet, ni emplacement, …)` | La carte ne sert à rien | Lui donner un effet, un emplacement, ou la faire prendre (recette, PNJ, condition) |
| `category 'x' hors liste`, `rang 'x' hors liste` | Valeur non prévue | Catégories : `combat` `tool` `equipment` `material` `food` `special`. Rangs : `H` `F` `D` `B` `S` |
| `stack_max N > 1 incompatible avec charges` / `avec lifetime_s` | Une carte à usages multiples ou à durée ne s'empile pas | Mettre `stack_max = 1` |
| `carte EQUIP sans emplacement`, `arme sans WeaponDef` | Carte d'équipement incomplète | Remplir `equip_slot`, et `weapon` pour une arme |
| `stat_mods 'x' : statistique inconnue` | Statistique qui n'existe pas | `move_speed`, `armor`, `max_hp`, `melee_damage` seulement |
| `numéro de page N en double`, `numéros de page non contigus` | Les cartes numérotées doivent aller de 0 à N sans trou ni doublon | Voir §2.2 |
| `scene_path vide` / `scene_path inexistant '…'` | Chemin de scène absent ou faux (monstre, projectile, lieu, décor) | Corriger le chemin `res://…` |
| `événement 'x' absent du catalogue` | Un objectif de quête attend un événement que le jeu n'émet pas | Choisir un événement du §4.2 |
| `filtre 'x' vide`, `(filtre monster_id) : monstre inconnu(e) 'x'` | Un filtre d'objectif ne pourra jamais être rempli | Corriger la valeur |
| `zone inconnue 'x' (aucun AreaTag de ce nom …)` | Une condition ou un filtre cite une zone non posée | Poser un `AreaTag` de ce nom dans une scène de lieu |
| `site inconnu 'x'` | Lieu absent d'`island.tres` | Corriger, ou déclarer le lieu (§6) |
| `nœud de départ inconnu`, `next inconnu 'x'` | Dialogue mal relié | Vérifier les `id` des nœuds |
| `jeton de touche inconnu {key:x}` | Réplique qui cite une touche inexistante | Utiliser une action de `project.godot` (§3.3) |
| `(action OpenTrade) : commerce hors dialogue` / `station 'x' sans recette` | Magasin mal branché | `OpenTradeAction` seulement dans un choix de dialogue, et au moins une recette sur la station |
| `min_hp … hors de [0, max_hp[` | Monstre « immortel » mal réglé | `0 ≤ min_hp < max_hp` |
| `site 'x' en double`, `spawn_site inconnu` | Monde incohérent | Corriger `island.tres` |
| `fichier de mauvais type`, `id vide dans …`, `… en double : A et B` | Fichier rangé dans le mauvais dossier, sans id, ou id déjà pris | Ranger, nommer ou renommer |

### 1.4 Vérifier : `verify.ps1`

Depuis le dossier du projet, dans PowerShell :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\verify.ps1 > .verify\out.txt
```

Puis lisez **la fin** de `.verify/out.txt`. La dernière ligne dit `=== verify : TOUT EST VERT ===` ou `ÉCHEC`. Au-dessus, chaque étape (import, tests, démarrage, test à deux joueurs) indique `OK` ou recopie ses lignes d'erreur. Le détail des tests est dans `.verify/tests.log` : cherchez `ÉCHEC`.

- Pour aller vite pendant qu'on écrit : `tools\verify.ps1 -Test content -NoMp` ne lance que les tests dont le chemin contient « content », sans le test à deux joueurs.
- **Ne jamais** filtrer la sortie de `verify.ps1` avec `| Select-Object -First …` : cela coupe le processus et donne un faux échec. Redirigez toujours vers un fichier.

Enfin, **jouez** : `verify.ps1` prouve que le contenu est cohérent, pas qu'il est amusant.

---

## 2. Recette 1 : ajouter une carte

Exemple : `data/cards/pince_de_crabe.tres`.

### 2.1 Créer le fichier

Dupliquez une carte du même genre : `peau_de_loup.tres` pour un matériau, `pain.tres` pour un soin, `hache.tres` pour une arme, `caillou.tres` pour un projectile. Puis réglez les champs :

| Champ | Rôle | Valeurs |
|---|---|---|
| `id` | identifiant = nom du fichier | `&"pince_de_crabe"` |
| `display_name`, `description` | textes affichés | français |
| `number` | **-1 = carte libre** ; 0, 1, 2… = carte numérotée (une page réservée du livre) | voir §2.2 |
| `category` | rangement dans le livre | `combat`, `tool`, `equipment`, `material`, `food`, `special` |
| `rank` | rareté (couleur de la carte) | `H` commune, `F`, `D`, `B`, `S` légendaire |
| `stack_max` | taille de la pile | 1 = pas de pile ; 99 pour un matériau |
| `use_mode` | ce que fait la carte quand on l'utilise | `0` matériau (aucun usage direct), `1` instantané (exécute `effects`), `2` équipement |
| `targeting` | visée | `0` aucune, `1` soi-même, `2` cible visée |
| `charges` | `0` = jamais consommée ; `1` = un exemplaire détruit par usage ; N = N usages | |
| `lifetime_s` | `0` = permanente ; sinon disparaît N secondes après obtention | |
| `lifetime_while_equipped` | vrai = la durée ne s'écoule que pendant que la carte est équipée, figée quand elle est rangée (Torche) | carte équipable à durée seulement |
| `cooldown_s`, `range_m` | recharge et portée | secondes, mètres |
| `effects` | ce qui se passe à l'usage | `SpawnProjectileEffect`, `SpawnAtTargetEffect`, `HealEffect`, `BuffEffect`, `GiveCardEffect`, `ReturnEffect` |
| `use_conditions` | usage permis seulement si… | conditions du §3.2 (ex. de nuit, dans telle zone) |
| `equip_slot` | emplacement d'équipement | `0` aucun, `1` arme, `2` tête, `3` torse, `4` amulette, `5` bottes, `6` ceinture, `7` gants |
| `weapon` | dégâts, allonge et durée du coup | obligatoire si `equip_slot = 1` |
| `stat_mods` | bonus tant que la carte est équipée | `move_speed`, `armor`, `max_hp`, `melee_damage` |
| `tags` | mots-clés lus par les règles | ex. `axe`, `projectile`, `fishing_rod` |
| `held_visual` | objet tenu en main | scène de `visuals/items/` (facultatif) |

Les trois « modes » du jeu (voir `docs/CARDS.md` §1) :
- **consommable** : `charges = 1`, empilable ;
- **à durée** : `lifetime_s > 0`, `charges = 0`, `stack_max = 1` ;
- **définitive** : `charges = 0`, `lifetime_s = 0`.

La pince est un matériau. Son fichier complet tient en quelques lignes :

```
[resource]
script = ExtResource("1_card")
id = &"pince_de_crabe"
display_name = "Pince de crabe"
description = "Dure comme du bois flotté. Noé en fait des hameçons, Suzon en fait de la soupe."
category = &"material"
stack_max = 99
```

Les champs non écrits gardent leur valeur par défaut : `number = -1`, `rank = H`, `use_mode = 0`.

### 2.2 Carte libre ou numérotée ?

Le **but du jeu** est de remplir les pages numérotées du livre, 20 aujourd'hui. Une carte numérotée **change ce but**. Elle demande :
- un numéro qui suit le dernier (20), sans trou ni doublon : sinon `numéros de page non contigus` ou `numéro de page … en double` ;
- aucune durée (`lifetime_s = 0`) ;
- une source répétable, pour que le livre reste finissable ;
- la mise à jour de `docs/CARDS.md` §2.7 et, pour une carte numérotée seulement, de `PAGES` dans `tests/content/cards/test_cards_data.gd`.

Pour un ajout ordinaire, gardez `number = -1` (carte libre), comme la pince.

### 2.3 La brancher : une source et un usage

Une carte sans **source** (rien ne la donne) ou sans **usage** (elle ne sert à rien) est refusée par `Db.validate`.

| Pour **obtenir** la carte (source) | Où l'écrire |
|---|---|
| Butin d'un monstre | `loot` d'un `data/monsters/*.tres` (règle `LootRule`) |
| Fabrication, achat ou troc | `outputs` d'une recette `data/recipes/*.tres` |
| Récompense de quête | `rewards` d'une quête (`GiveCardAction`) |
| Don d'un PNJ | `actions` d'un choix de dialogue (`GiveCardAction`) |
| Récolte | quête cachée `auto_start` et `repeatable` sur l'événement `gathered` (voir `qh_ble.tres`) |
| Dotation de départ | `starting_cards` d'`island.tres` |
| Une autre carte qui la donne | `GiveCardEffect` dans les `effects` de cette autre carte |

| Pour **utiliser** la carte (usage) | Où l'écrire |
|---|---|
| Effet direct, équipement | dans la carte elle-même (`effects`, `equip_slot`) |
| Ingrédient, ou objet vendu | `inputs` d'une recette |
| Objet remis à un PNJ | `TakeCardAction` dans un choix de dialogue |
| Condition « posséder la carte » | `HasCardCondition` |
| Outil exigé | un tag de la carte cité dans `tool_tags` d'une recette |

Pour la pince, on a branché :
- **la source** : le butin du crabe, dans `data/monsters/crabe.tres`, `card_id = &"pince_de_crabe"` et `chance = 0.7` ;
- **deux usages** : la remise à Noé (`TakeCardAction` dans `data/dialogues/noe.tres`) et la vente à Suzon (`data/recipes/vente_shop_port_pince_de_crabe.tres`).

Une **vente** est une recette dont l'entrée est la carte et la sortie des Jennys. Son `station` est le magasin du PNJ, ici `shop_port`, celui de Suzon. Un **achat** est l'inverse. Les noms de fichiers suivent l'usage : `vente_<magasin>_<carte>`, `achat_<magasin>_<carte>`, `craft_<carte>`, `fusion_<carte>`. Règle d'économie (`CARDS.md` §4) : un prix de vente reste inférieur au coût de fabrication.

### 2.4 Vérifier

1. `verify.ps1` : aucune ligne `Db.validate` dans `boot.log`.
2. Tests (§7) : une carte obtenue par une **recette** (achat, craft, fusion) n'a rien à déclarer, le scénario est automatique. Une carte lâchée par un monstre demande un scénario de butin dans `tests/e2e/test_k_butin.gd` (modèle : `tests/e2e/test_q_anse_aux_crabes.gd`). Une carte de quête, de PNJ ou de contexte s'ajoute aussi à `MANUAL_ROUTE` dans `tests/e2e/e2e_ledger.gd`, avec son scénario. En mode strict, toute carte doit être obtenue au moins une fois ; le message d'échec dit quoi écrire.
3. Ajoutez la ligne de la carte dans `docs/CARDS.md`.

---

## 3. Recette 2 : ajouter un PNJ et son dialogue

Exemple : Noé (`data/npcs/noe.tres`, `data/dialogues/noe.tres`).

### 3.1 La fiche du PNJ (`data/npcs/<id>.tres`)

| Champ | Rôle |
|---|---|
| `id`, `display_name` | identifiant, nom affiché au-dessus de sa tête et dans le dialogue |
| `role` | `tavernkeeper`, `villager`, `adventurer`, `smuggler`, `cook`, `vendor`. C'est une étiquette : ce que fait le PNJ vient de son dialogue |
| `dialogue_id` | l'identifiant de son dialogue |
| `visual` | sa silhouette : `res://visuals/characters/npc_<role>.tscn` (les tests l'exigent selon le rôle) |
| `tint` | sa couleur ; **différente de celle des autres PNJ** (vérifié par les tests) |

### 3.2 Le dialogue (`data/dialogues/<id>.tres`)

Un dialogue est un ensemble de **nœuds**, c'est-à-dire de répliques du PNJ. Chaque nœud propose des **choix** au joueur.

| Élément | Champs |
|---|---|
| `DialogueDef` | `id`, `start` (id du premier nœud), `nodes` |
| `DialogueNode` | `id`, `text` (la réplique), `choices` (aucun choix = un bouton « Fermer ») |
| `DialogueChoice` | `text`, `next` (id du nœud suivant ; vide = fin du dialogue), `conditions` (choix caché si elles ne sont pas remplies), `actions` (exécutées par le serveur, **toutes ou aucune**) |

**Conditions** disponibles :
- `HasCardCondition(card_id, count)` ;
- `QuestStateCondition(quest_id, state)`, avec `state` à `none` (jamais commencée), `active` ou `done` ;
- `EquippedTagCondition(tag)` ;
- `ContextCondition(time, site, area, weather)`, avec `time` à `0` peu importe, `1` jour ou `2` nuit, et `weather` vide (peu importe) ou `&"sunny"`, `&"cloudy"`, `&"rain"`, `&"storm"` (voir §6.8). Un filtre d'objectif de quête peut aussi exiger `weather`.

Chaque condition a une case `negate` qui l'inverse.

**Actions** disponibles :
- `GiveCardAction(card_id, count)` et `TakeCardAction(card_id, count)` ;
- `StartQuestAction(quest_id)` ;
- `OpenTradeAction(station_id)` : ouvre le magasin ;
- `RestAction` : soin complet et point de réapparition ;
- `EmitEventAction(event, payload)` ;
- `ToastAction(text)` : petit message à l'écran.

Modèles tout faits à recopier :

| Le PNJ doit… | Choix à écrire | Exemple |
|---|---|---|
| vendre | `OpenTradeAction(&"shop_x")` ; il faut au moins une recette avec `station = &"shop_x"` | `basile.tres` |
| offrir le repos | conditions `HasCard(jenny, 5)` ; actions `TakeCard(jenny, 5)` puis `RestAction` | `gaspard.tres` |
| lancer une quête | condition `QuestState(q, none)` ; action `StartQuestAction(q)` | `noe.tres`, choix « Marché conclu. » |
| recevoir des objets | conditions `QuestState(q, active)` + `HasCard(carte, N)` ; actions `TakeCard(carte, N)` puis `EmitEvent(delivered, {card_id, npc_id})` | `noe.tres`, choix « Voici trois pinces de crabe. » |
| parler de la quête en cours ou finie | un choix conditionné par `QuestState(q, active)`, un autre par `QuestState(q, done)` | `noe.tres` |

Règles vérifiées par les tests :
- depuis chaque nœud, on doit pouvoir sortir par des choix **sans condition** : prévoyez toujours « Au revoir. » ou « Autre chose… » ;
- une `GiveCardAction` dans un dialogue n'est permise qu'au départ d'une quête (pour ne pas pouvoir la répéter à l'infini).

### 3.3 Citer une touche dans une réplique

Écrivez `{key:<action>}` : le jeu affiche la touche choisie par le joueur. Exemple : « Ouvre ton livre avec {key:book_toggle}. »

Actions disponibles : `move_forward`, `move_back`, `move_left`, `move_right`, `jump`, `sprint`, `interact`, `book_toggle`, `book_browse`, `target_next`, `target_prev`, `target_pick`, `card_use`, `attack`, `card_next`, `card_prev`, `map_toggle`.

### 3.4 Le poser dans le monde

Un PNJ n'apparaît que s'il est **posé dans la scène d'un lieu** (`world/sites/…`).

1. Ouvrez la scène du lieu, ou une sous-scène de `world/sites/parts/`.
2. *Instancier une scène enfant* (icône de maillon) → `res://systems/npc/npc.tscn`.
3. Dans l'Inspecteur, réglez `npc_id` sur l'id du PNJ.
4. Placez-le **au sol** (`y = 0`) et dans la zone aplanie du lieu, à moins de `flatten_radius - 1` m du centre.
5. Tournez-le vers l'endroit d'où vient le joueur : l'avant d'un PNJ est la direction **−Z** (flèche bleue de l'éditeur, côté opposé).

**Sous-scène `parts/`** : un groupe cohérent (un PNJ et son décor) peut vivre dans une petite scène à part, instanciée par le lieu. Noé, sa tente, sa barque retournée et son séchoir à filets sont dans `world/sites/parts/cabane_de_noe.tscn`. Cette sous-scène est posée dans `anse_aux_crabes.tscn` :

```
[ext_resource type="PackedScene" path="res://world/sites/parts/cabane_de_noe.tscn" id="1_cabane"]
[node name="CabaneDeNoe" parent="." instance=ExtResource("1_cabane")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -7, 0, -5)
```

Le tutoriel de Blémont fonctionne de la même façon : `parts/blemont_tutorial.tscn`.

### 3.5 Vérifier

1. `verify.ps1`.
2. Tests (§7) : rien à compléter. Le PNJ doit seulement être posé dans la scène d'un lieu (le test le réclame), avoir un rôle connu, une silhouette de ce rôle et une teinte unique. `NPC_ROLES` et `NPC_SHOPS` (`tests/content/story/test_story_data.gd`) ne servent qu'à fixer le rôle et le magasin attendus ; ils sont facultatifs.
3. En jeu : approchez-vous. L'invite « E — Parler à Noé » doit s'afficher, puis le dialogue s'ouvre. Testez chaque branche.

---

## 4. Recette 3 : ajouter une quête

Exemple : `data/quests/q_pinces.tres`.

### 4.1 Les champs

| Champ | Rôle |
|---|---|
| `id`, `title`, `description` | identifiant, titre et texte du journal de quêtes |
| `hidden` | `true` = quête **cachée** : jamais montrée au joueur (sert aux récoltes, aux secrets) |
| `auto_start` | `true` = active pour tout joueur dès la connexion (quêtes cachées) ; sinon il faut un `StartQuestAction` |
| `repeatable` | `true` = se réarme après la récompense (ex. chaque blé ramassé) |
| `prerequisites` | conditions à remplir pour qu'elle puisse avancer |
| `objectives` | liste d'objectifs, **tous** requis |
| `rewards` | actions exécutées à la fin, toutes ou aucune (en général `GiveCardAction`) |

Un objectif (`QuestObjective`) a les champs suivants :
- `text` : la ligne affichée dans le journal ;
- `event` : l'événement attendu ;
- `filters` : les valeurs exigées dans cet événement ;
- `conditions` : des conditions en plus ;
- `count` : combien de fois il faut l'événement.

### 4.2 Les événements qu'on peut attendre

| `event` | Quand | Clés utiles dans `filters` |
|---|---|---|
| `gathered` | une récolte | `kind` (`wheat`, `goujon`, …) |
| `monster_killed` | un monstre tué (chaque bénéficiaire) | `monster_id` |
| `monster_hit` | un coup porté à un monstre | `monster_id`, `zone` |
| `card_used` | une carte utilisée | `card_id`, `target_id`, `zone` |
| `card_obtained` | une carte reçue | `card_id`, `source` |
| `card_equipped` | une carte équipée | `card_id`, `slot` |
| `crafted` | une recette faite | `recipe_id`, `station` |
| `npc_talked` | une conversation commencée | `npc_id` |
| `dialogue_choice` | un choix de dialogue | `npc_id`, `node_id` |
| `delivered` | une remise, émise par `EmitEventAction` dans un dialogue | `card_id`, `npc_id` |
| `site_entered`, `area_entered` | entrée dans un lieu ou une zone | `site_id`, `area_id` |
| `quest_completed` | une autre quête finie | `quest_id` |
| `book_completed` | livre complet | — |

On peut toujours ajouter `night` (`true`/`false`), `site` ou `area` dans les filtres. Le jeu les connaît pour chaque événement : par exemple, « tuer un loup **de nuit** » s'écrit `monster_killed {monster_id: loup, night: true}`.

### 4.3 Trois modèles

- **Quête donnée par un PNJ** (`q_pinces`, `q_meule`). Le dialogue la lance (§3.2) et l'objectif est `delivered`. Dans le fichier :
  ```
  event = &"delivered"
  filters = { "card_id": &"pince_de_crabe", "npc_id": &"noe" }
  ```
  Le choix de remise du dialogue émet exactement ces deux valeurs.
- **Chasse** (`q_loups`) : objectif `monster_killed`, `filters = { "monster_id": &"loup" }`, `count = 3`.
- **Récolte cachée** (`qh_ble`) : `hidden`, `auto_start` et `repeatable` à `true`, objectif `gathered {kind: wheat}`, récompense `GiveCardAction(ble, 1)`. C'est ainsi qu'un point de récolte « donne » une carte.

Le PNJ qui reçoit une remise doit aussi être celui du filtre `npc_id`. Écrivez les valeurs des filtres comme des identifiants (`&"noe"`), pas comme du texte simple.

### 4.4 Vérifier

1. `verify.ps1`. Les erreurs typiques sont `événement absent du catalogue`, `filtre … vide`, `(filtre npc_id) : PNJ inconnu(e)` et `count 0 < 1`.
2. Tests (§7) : rien à compléter. Une quête sans `auto_start` doit être démarrée par un dialogue (le test le réclame). `QUESTS` et `NPC_QUESTS` (`tests/content/story/test_story_data.gd`) ne servent qu'à fixer les valeurs attendues ; elles sont facultatives.
3. En jeu : acceptez la quête (elle apparaît dans le journal), remplissez l'objectif, rendez-la.

---

## 5. Recette 4 : ajouter un monstre

Exemple : le crabe des grèves. Un monstre, c'est **trois fichiers** et un point d'apparition.

### 5.1 Le visuel (`visuals/monsters/<nom>.tscn`)

C'est ce qu'on voit. Le contrat est le même pour des formes simples (primitives) et pour un modèle Blender :
- la racine est un `Node3D` **sans script**, avec l'origine **aux pieds** (le bas du modèle à `y = 0`) ;
- l'**avant** du monstre regarde vers **−Z**. Un modèle exporté de Blender regarde dans l'autre sens : il faut le faire pivoter d'un demi-tour (180°) dans cette scène, comme `wolf.tscn` le fait sur son nœud `Model` ;
- il contient **un seul** `AnimationPlayer`, avec les animations `idle` (repos, en boucle), `run` (course, en boucle) et `attack` (coup). `hit` (coup reçu) et `death` (mort) sont facultatives : sans elles, le jeu fait un clignotement et un affaissement ;
- `attack` dure entre 0,7 et 1,2 s, et **le coup porte à 0,4 s**.

Le crabe (`visuals/monsters/crab.tscn`) est fait de primitives : sphères aplaties, cylindres et boîtes, regroupés sous un nœud `Model`. Son `AnimationPlayer` anime `Model` :
- respiration au repos ;
- rebond et roulis à la course ;
- recul puis détente vers l'avant pour l'attaque, pinces levées ;
- écrasement quand il est touché ;
- retournement sur le dos à la mort.

### 5.2 La scène de jeu (`systems/monsters/<id>/<id>.tscn`)

Dans l'éditeur : *Scène → Nouvelle scène héritée…* → `res://systems/monsters/monster_base.tscn`. Puis :
1. ajoutez à la racine un `CollisionShape3D` : le volume qui bute contre le décor ;
2. sous le nœud existant `Body` (la zone qui reçoit les coups), ajoutez un `CollisionShape3D` qui couvre le corps ;
3. instanciez le visuel et nommez ce nœud **`Visual`** ;
4. *(facultatif)* pour une zone spéciale, comme l'œil du cyclope : ajoutez une autre `Hurtbox` avec `zone = &"eye"`, et un repère `Marker3D` nommé `zone_eye` dans le visuel.

Enregistrez sous `systems/monsters/crabe/crabe.tscn`. Le fichier du crabe fait vingt lignes.

### 5.3 La fiche (`data/monsters/<id>.tres`)

| Champ | Rôle | Crabe |
|---|---|---|
| `id`, `display_name` | | `crabe`, « Crabe des grèves » |
| `scene_path` | la scène du §5.2 | `res://systems/monsters/crabe/crabe.tscn` |
| `max_hp` | points de vie | 30 |
| `behavior` | `0` immobile, `1` errant (ne riposte que si on le frappe), `2` agressif (attaque à vue) | `1` |
| `move_speed`, `aggro_range`, `attack_range` | vitesse, distance de repérage, allonge | 3,5 ; 8 ; 1,8 |
| `attack_damage`, `attack_cooldown_s`, `attack_windup_s` | dégâts ; temps entre deux attaques ; délai avant que le coup porte (l'animation s'y cale). **Règle de jeu vérifiée par les tests** : `attack_windup_s` ≥ 0,5 s (le coup se voit venir et s'esquive), et `attack_windup_s` / 0,4 < `attack_cooldown_s` (l'animation finit avant la recharge) | 6 ; 1,6 ; 0,5 |
| `leash_range` | au-delà, il abandonne et rentre se soigner | 40 (défaut) |
| `pack_radius` | > 0 : ses congénères proches rejoignent le combat | 0 |
| `wander_radius_m`, `rest_min_s`, `rest_max_s` | errance autour du point d'apparition | 8 |
| `default_multiplier`, `damage_rules` | résistances : multiplicateur par zone et tags du coup (`0` = invulnérable hors règle) | — |
| `min_hp`, `heal_after_s` | plancher de PV (ne meurt jamais) et soin automatique (le pantin) | — |
| `loot` | butin : `card_id`, `count_min`, `count_max`, `chance`, et en option `required_tags` / `required_zone` (exiger la hache, l'œil…) | Pince ×1 à 70 %, Jenny 1 à 3 |

Chaque joueur qui a fait au moins 20 % des dégâts reçoit **son propre** tirage de butin, directement dans son livre.

### 5.4 Le faire apparaître

Dans la scène d'un lieu, ajoutez un `Marker3D`, attachez-lui le script `res://systems/monsters/monster_spawner.gd` et réglez :
- `monster_id` ;
- `count` : combien de monstres ;
- `radius` : zone d'apparition (0 = point fixe, tourné comme le marqueur) ;
- `respawn_s` : délai de réapparition ;
- `only_night` : seulement la nuit.

À l'Anse aux Crabes, le nœud `CrabesSpawner` fait apparaître 3 crabes dans un rayon de 7 m, avec une réapparition après 60 s.

### 5.5 Vérifier

1. `verify.ps1`. Erreurs typiques : `scene_path inexistant`, `(butin) : carte inconnue`. Le test `test_every_attack_is_dodgeable_and_fits_its_cooldown` refuse un armement trop court : c'est arrivé au crabe, réglé d'abord à 0,45 s.
   - Au jeu, un point d'apparition dont le monstre est inconnu journalise **une** erreur puis se désactive.
   - Un visuel sans `AnimationPlayer`, ou sans `idle`/`run`/`attack`, donne **un** avertissement.
2. Tests (§7) : le monstre doit être posé dans un lieu (`MonsterSpawner`) ; son visuel et son animation sont contrôlés automatiquement. Si le monstre lâche une carte nouvelle, voir la recette 1 (scénario de butin). Facultatif : ses dimensions attendues dans `tests/visuals/test_visuals.gd` (`EXPECTED`) et `MONSTER_SITES` dans `tests/sites/test_sites.gd`.
3. En jeu, regardez-le : repos, course, attaque (le coup doit porter quand les pinces s'abattent), mort, butin.

---

## 6. Recette 5 : ajouter un biome (et un lieu)

Exemple : la **lande**, accolée au sud de la prairie, et son lieu l'**Anse aux Crabes**.

### 6.1 Comment le monde est découpé

Le monde est une grille de carrés de **64 m** (des « chunks »). Un biome occupe un **rectangle** de chunks (`chunk_rect`) : une colonne de départ, une ligne de départ, une largeur et une hauteur. La prairie est `Rect2i(0, 0, 16, 16)`, soit 1024 × 1024 m. Hors de tout biome, le terrain plonge sous la mer.

La lande est `Rect2i(4, 16, 8, 4)` : colonnes 4 à 11, lignes 16 à 19. Elle occupe donc x de 256 à 768 m et z de 1024 à 1280 m, juste au sud de la prairie, avec la mer au-delà.

Règles de placement :
- **collez** le nouveau biome à un biome existant : les reliefs, les couleurs et la hauteur des routes se fondent sur ±32 m de part et d'autre de la frontière ;
- un trou d'un chunk entre deux biomes donne un bras de mer (on marche au fond, il n'y a pas de nage) ;
- au-delà de deux chunks, la traversée est impossible : le terrain n'est pas construit si loin des biomes.

### 6.2 Écrire le biome (`data/world/island.tres`)

Il n'y a qu'**un** fichier de monde. On y ajoute un bloc `BiomeDef`, puis on l'ajoute à la liste `biomes` :

```
[sub_resource type="Resource" id="Resource_lande"]
script = ExtResource("2_biome")
id = &"lande"
chunk_rect = Rect2i(4, 16, 8, 4)
base_height = 6.0
height_scale = 7.0
noise_frequency = 0.005
ground_color = Color(0.46, 0.55, 0.29, 1)
sites = Array[ExtResource("3_site")]([SubResource("Site_anse_aux_crabes")])
scatter = Array[ExtResource("5_scatter")]([SubResource("Scatter_lande_rocks"), SubResource("Scatter_lande_trees")])
…
[resource]
biomes = Array[ExtResource("2_biome")]([SubResource("Resource_prairie"), SubResource("Resource_lande")])
```

| Champ | Rôle |
|---|---|
| `id` | identifiant. **Il sert aussi de graine au relief** : le renommer change les collines |
| `chunk_rect` | l'emprise (§6.1) |
| `base_height`, `height_scale`, `noise_frequency` | hauteur moyenne, amplitude et finesse des collines. Une route qui passe vers un voisin plus haut monte en pente douce sur la bande de fondu (±32 m) |
| `ground_color` | couleur de l'herbe. Fondue avec celle du voisin sur ±32 m autour de la frontière |
| `road_color`, `sand_color`, `lake_bed_color`, `water_color` | couleurs des routes, plages, fonds de lac et mer. Chaque biome a les siennes, jusque dans la mer qui le borde (fondues entre deux biomes voisins). La lande a un sable plus gris et une mer plus verte que la prairie |
| `lake_water_color` | teinte de l'eau douce (lacs des lieux) sur la mini-carte et la carte M, distincte de la mer |
| `sites` | les lieux du biome (§6.3) |
| `roads` | routes : liste de points x, z et largeur. Une route peut sortir du biome et mener à n'importe quel lieu. Chaque bout doit arriver dans la zone aplanie d'un lieu ou sur une autre route (vérifié par les tests). La lande déclare la route de l'Anse aux Crabes : elle part de la route Blémont–Port-Goujon, dans la prairie |
| `scatter` | décors semés au hasard (`ScatterRule`) : scène, nombre d'essais par chunk, distances aux routes et aux lieux, `salt` (une valeur différente par règle), et la variété : taille, altitude, bosquets, écart, distance de vue (§6.6) |

La prairie sème ses arbres en **bosquets** séparés de clairières, plus un arbre isolé de temps en temps, des rochers de tailles variées et de petits rochers de grève au bord de mer. La lande est plus **rocailleuse et clairsemée** : amas de rochers et de cailloux, quelques arbres rabougris en petits groupes, rochers de grève au ras de l'eau.

### 6.3 Déclarer le lieu (`SiteDef`, dans le même fichier)

| Champ | Rôle | Anse aux Crabes |
|---|---|---|
| `id`, `display_name` | identifiant ; nom affiché sur la carte et la mini-carte | `anse_aux_crabes`, « Anse aux Crabes » |
| `scene_path` | la scène du lieu | `res://world/sites/anse_aux_crabes.tscn` |
| `position` | centre (x, z) en mètres | `(512, 1244)`, au bord de la mer. Un lieu ne touche jamais l'eau : son raccord de 40 m autour de la zone aplanie repousse la côte. La mer commence à environ 18 m du bord de la zone aplanie |
| `flatten_radius` | rayon du terrain aplani ; tout le contenu jouable doit y tenir | 30 |
| `load_radius` | distance à laquelle le lieu se charge | 180 |
| `is_town`, `tavern_offset`, `cemetery_offset` | une **ville** a une taverne et un cimetière (points de réapparition) | non |
| `road_access` | le lieu doit être desservi : une route (`roads`, de n'importe quel biome) entre dans sa zone aplanie. Sinon, `Db.validate` le signale | oui |
| `lakes` | lacs creusés dans la zone aplanie (voir Port-Goujon) | — |

Les zones aplanies de deux lieux ne doivent pas se toucher (vérifié par les tests).

### 6.4 Construire la scène du lieu (`world/sites/<id>.tscn`)

La racine est un `Node3D`. Son origine est le **centre** du lieu, au niveau du sol aplani. Y poser :
- du décor : scènes de `visuals/props/` et `visuals/buildings/`, ou primitives ;
- les PNJ (§3.4), les points d'apparition (§5.4) et les sous-scènes de `parts/` ;
- si besoin :
  - des points de récolte : `systems/gathering/gather_node.tscn`, avec `kind` ;
  - des établis : `systems/crafting/craft_station.tscn`, avec `station` ;
  - des zones nommées : `AreaTag`, avec `area_id` et `radius`.

Règles vérifiées par les tests :
- tout ce qui est jouable reste à moins de `flatten_radius - 1` m du centre et pas sous le sol ;
- un PNJ est posé **sur** le sol ;
- les noms des nœuds sont uniques ;
- un `StaticBody3D` posé directement dans la scène est sur la couche `WORLD`, avec un masque à 0 et une forme de collision en premier enfant.

L'Anse aux Crabes contient :
- un disque de sable (la grève) ;
- un panneau « Anse aux Crabes » tourné vers le nord, d'où vient le joueur ;
- des rochers et du bois flotté ;
- la cabane de Noé (sous-scène) ;
- le point d'apparition des crabes, côté mer.

### 6.5 Vérifier

1. `verify.ps1`. Erreurs typiques : `site '…' : scene_path inexistant`, `site '…' en double`, `biome '…' (dispersion) : scene_path inexistant`, `biome '…' (dispersion rock.tscn) : échelle invalide …` (§6.6).
2. Tests (§7) : rien à compléter, les tests parcourent tous les sites de `island.tres`. Seuls les tests propres au monde (nombre de biomes, emprise, routes) peuvent demander une retouche si la géométrie change.
3. En jeu :
   - la carte (touche M) montre le nouveau biome et le nom du lieu ;
   - la mini-carte affiche le nom du lieu quand on y entre ;
   - marchez jusqu'à la frontière, regardez le relief et la couleur.

### 6.6 Semer des décors variés (`ScatterRule`)

Chaque règle de `scatter` sème **une** scène de `visuals/props/`. Le tirage est le même sur toutes les machines : changer une règle change le paysage pour tout le monde, de la même façon. Une règle sans les champs de variété se comporte comme avant (même taille, partout au-dessus de l'eau).

| Champ | Rôle | Valeur par défaut |
|---|---|---|
| `per_chunk` | nombre d'**essais** par carré de 64 m. Les essais rejetés (route, lieu, clairière, altitude, écart) ne donnent rien : avec des bosquets, prévoyez 2 à 3 fois plus d'essais | 12 |
| `scale_min`, `scale_max` | taille tirée au hasard entre ces deux bornes (1 = taille du modèle) | 1, 1 |
| `height_jitter` | étirement vertical en plus, ± cette part (0,1 = ± 10 %). Entre 0 et 0,5 | 0 |
| `min_height`, `max_height` | bande d'altitude, en mètres **au-dessus de la mer**. `max_height` = 0 : pas de plafond. Bord de mer, plage : 0,3 à 1,8 (roseaux, bois flotté). Jamais sous 0 | 0,5 et 0 |
| `cluster_frequency` | bosquets et clairières : 0 = semé partout ; sinon environ 1 / taille d'un motif en mètres (0,012 : bosquets d'une quarantaine de mètres ; 0,02 : plus petits). Au plus 1 | 0 |
| `cluster_threshold` | part du terrain laissée en clairière (0,6 : peu de bosquets, serrés ; 0,3 : presque partout) | 0,5 |
| `cluster_salt` | carte des bosquets. Deux règles avec la même valeur partagent leurs bosquets (des buissons **sous** les arbres) ; une autre valeur, d'autres bosquets | 0 |
| `min_spacing` | écart minimal en mètres entre deux décors de cette règle dans un même carré (des troncs qui ne se touchent pas) | 0 |
| `visibility_range_end` | au-delà de cette distance (m), le décor n'est plus dessiné. Pour les **petits** décors (cailloux, fleurs : 60 à 100 ; rochers : 140 à 170). Les arbres restent visibles (0) | 0 |

Exemple : des roseaux au bord de l'eau, et des buissons dans les mêmes bosquets que les arbres de la prairie (`cluster_salt` = 0 pour les deux).

```
[sub_resource type="Resource" id="Scatter_reeds"]
script = ExtResource("5_scatter")
scene_path = "res://visuals/props/reeds.tscn"
per_chunk = 10
min_road_distance = 4.0
min_site_distance = 10.0
salt = 11
scale_min = 0.8
scale_max = 1.2
height_jitter = 0.15
min_height = 0.2
max_height = 1.2
min_spacing = 1.5
visibility_range_end = 90.0

[sub_resource type="Resource" id="Scatter_bushes"]
script = ExtResource("5_scatter")
scene_path = "res://visuals/props/bush.tscn"
per_chunk = 14
min_road_distance = 5.0
min_site_distance = 10.0
salt = 12
scale_min = 0.7
scale_max = 1.3
cluster_frequency = 0.012
cluster_threshold = 0.45
visibility_range_end = 120.0
```

Puis ajoutez `SubResource("Scatter_reeds")` et `SubResource("Scatter_bushes")` à la liste `scatter` du biome. Une valeur absurde (taille nulle, plafond sous le plancher, seuil de 1…) est signalée par `verify.ps1`.

À ne pas faire : semer une scène qui sert aussi de **point de récolte** (`tall_grass`, `wheat`, `moon_mushroom`, `pebble_pile`). Le joueur la prendrait pour une plante à cueillir alors qu'elle n'est qu'un décor.

### 6.7 Un décor qui bouge au vent

Les plantes et les arbres se balancent au vent. Pour qu'un décor de `visuals/props/` bouge :

1. Ouvrez sa scène (`visuals/props/<nom>.tscn`).
2. Ajoutez un nœud enfant de la racine, de type `Node`, nommé `WindSway`, avec le script `res://systems/world/wind_sway.gd`.
3. Réglez `strength` : déplacement de la cime, en mètres, sous un vent normal. Repères : herbe, blé, fleurs 0,1 à 0,15 ; fougère, buisson 0,15 à 0,2 ; arbre 0,3 à 0,35 ; très grand arbre 0,25 (ça paraît peu sur 10 m : c'est voulu).

En texte, ajoutez ces lignes à la scène (et passez `load_steps` à une unité de plus) :

```
[ext_resource type="Script" path="res://systems/world/wind_sway.gd" id="2_wind"]
…
[node name="WindSway" type="Node" parent="."]
script = ExtResource("2_wind")
strength = 0.15
```

Rien d'autre à faire : le pied reste fixe et la cime plie, chaque plante a sa propre cadence, une rafale traverse le paysage, les petites plantes frémissent plus vite que les grands arbres. Les couleurs restent celles du modèle. Le modèle doit venir de la palette commune (couleurs unies, sans texture ni transparence), avec l'origine au sol ; sinon la surface reste immobile et un avertissement le signale.

Le vent est réglé **une seule fois pour tout le jeu**, dans `project.godot`, section `[shader_globals]` : `wind_direction` (direction, en x et z), `wind_strength` (1 = normal, 0 = calme plat, 2 = tempête), `wind_speed` (rythme).

Pas de vent sur les rochers, bâtiments et objets. Le vent ne coûte rien au serveur : il n'est calculé que sur les machines qui affichent le jeu.

En jeu, la météo (§6.8) renforce ce vent : plus fort sous la pluie et l'orage, et il tourne lentement.

### 6.8 Régler la météo

Le ciel passe par quatre états : **ensoleillé**, **nuageux**, **pluie**, **orage** (avec des éclairs dans les nuages), toujours dans cet ordre (jamais d'orage qui tombe d'un ciel bleu). L'heure et la météo s'affichent sous la mini-carte. Tous les joueurs voient la même météo au même moment ; il n'y a rien à sauvegarder.

Tout se règle dans `data/world/island.tres`, dans la ressource `Weather_island` (type `WeatherDef`) et ses quatre états `Weather_sunny`, `Weather_cloudy`, `Weather_rain`, `Weather_storm` (type `WeatherStateDef`).

Réglages généraux (`Weather_island`) :

| Champ | Rôle | Valeur livrée |
|---|---|---|
| `change_period_s` | secondes entre deux « tirages » de l'état suivant ; un état dure souvent une à trois périodes | 240 |
| `blend` | douceur des passages (0 = net, 0,12 au plus) | 0,08 |
| `flash_slot_s` / `flash_duration_s` | créneau où peut tomber un éclair / durée d'un éclair | 2,5 / 0,8 |
| `wind_direction` / `wind_veer_deg` | direction de base du vent (x, z) / il tourne lentement de ± cet angle | (1 ; 0,35) / 25 |

Réglages de chaque état :

| Champ | Rôle | Ensoleillé | Nuageux | Pluie | Orage |
|---|---|---|---|---|---|
| `chance` | fréquence relative de tirage | 0,52 | 0,2 | 0,16 | 0,12 |
| `cloud_cover` | nuages (0 = ciel bleu, 1 = couvert et sombre) | 0,12 | 0,65 | 0,85 | 1 |
| `rain` / `storm` | pluie / activité orageuse (0 à 1) | 0 / 0 | 0 / 0 | 0,7 / 0 | 1 / 1 |
| `sun_energy` | multiplie la lumière du soleil (et de la lune) | 1 | 0,55 | 0,35 | 0,22 |
| `shadow_opacity` | ombres (1 = nettes, 0 = aucune) | 1 | 0,6 | 0,35 | 0,2 |
| `ambient_energy` / `ambient_grey` | lumière ambiante : intensité / part de gris | 1 / 0 | 0,92 / 0,35 | 0,82 / 0,6 | 0,7 / 0,75 |
| `fog_distance` | multiplie la distance du brouillard (0,5 = deux fois plus proche) | 1 | 0,85 | 0,62 | 0,48 |
| `wind_strength` | force du vent sur les plantes | 1 | 1,4 | 1,9 | 2,8 |
| `lightning_per_min` | éclairs par minute (**orage seulement**, 0 ailleurs) | 0 | 0 | 0 | 5 |

Avec ces valeurs, sur une longue durée : ensoleillé ≈ 45 % du temps (environ 7 min d'affilée), nuageux ≈ 28 %, pluie ≈ 17 %, orage ≈ 9 % (environ 3 min). Un état intermédiaire dure toujours au moins une quarantaine de secondes. Les `chance` décident des tirages ; comme on traverse les états intermédiaires pour passer de l'un à l'autre, nuageux et pluie paraissent un peu plus fréquents que leur `chance`.

Pour supprimer la météo, retirez la ligne `weather = SubResource("Weather_island")` du `[resource]` : le ciel reste toujours ensoleillé. `Db.validate` signale toute valeur absurde (période négative, éclairs hors de l'orage, facteur négatif, `blend` trop grand, toutes les `chance` à 0…) ; une météo invalide n'est pas appliquée.

Vérifier : `powershell -File tools\verify.ps1` (les tests `tests/weather/` mesurent les proportions avec des valeurs d'essai proches de celles-ci). Pour voir la météo en jeu, lancez le jeu et regardez l'icône sous la mini-carte : elle change toutes les quelques minutes.

---

## 7. Les listes de contrôle des tests

Le code du jeu n'a besoin d'aucune modification, et depuis T22 les **tests découvrent le contenu tout seuls** : ils parcourent `data/` (via `tests/content_catalog.gd`), `world/sites/` et `visuals/`. Un fichier ajouté au bon endroit est vérifié sans toucher aux tests. Un oubli (carte sans voie d'obtention, PNJ ou monstre posé nulle part, quête que personne ne démarre, magasin inconnu) fait échouer un test dont le message dit quoi faire.

Reste à la main, volontairement :

| Ajout | Fichier de test | Quand le compléter |
|---|---|---|
| Carte lâchée par un monstre | `tests/e2e/test_k_butin.gd` | toujours : un scénario qui tue le monstre, puis `cover_if_present` (garde-fou : sans lui, le bilan E2E échoue) |
| Carte de quête, de PNJ ou de contexte | `tests/e2e/e2e_ledger.gd` (`MANUAL_ROUTE`) et le scénario `tests/e2e/test_k_*.gd` de sa voie | toujours (ces voies ne se lisent pas dans les données) |
| Carte achetée, fabriquée ou fusionnée | aucun | jamais : voie et scénario sont déduits de `data/recipes/` |
| Carte numérotée | `tests/content/cards/test_cards_data.gd` (`PAGES`) | seulement si elle prend une page du livre |
| PNJ, quête, monstre, lieu, biome | aucun | valeurs précises facultatives : `NPC_ROLES`, `NPC_SHOPS`, `QUESTS`, `NPC_QUESTS` (`test_story_data.gd`), `MONSTER_SITES` (`test_sites.gd`), `EXPECTED` (`test_visuals.gd`) |
| Décor qui bouge au vent | `tests/visuals/test_wind_sway.gd` (`VEGETAL`) | facultatif : l'y ajouter fige son nœud `WindSway` |
| Biome | `tests/world/test_world_gen.gd`, `tests/contracts/test_scenes.gd` | seulement si l'emprise ou les routes changent (nombre de routes, points « mer ») |

Les valeurs écrites à la main (prix, butin du monstre-arbre, pages, rôle d'un PNJ du catalogue…) fixent le catalogue de `docs/CARDS.md` : si l'une change par erreur, le test échoue. Une valeur ajoutée n'a pas à y figurer.

Le message d'un oubli est explicite. Par exemple : `« pince_de_crabe » n'a aucune voie d'obtention : aucune recette ne la produit et aucun monstre ne la lâche`.

---

## 8. Limites connues du squelette

Ce que l'ajout réel des cinq exemples a révélé. Rien de bloquant : tout a été fait sans code. Mais voici ce qu'un auteur de contenu ne peut **pas** régler par les données.

1. **Largeur du fondu fixe.** Entre deux biomes, relief, couleurs et routes se fondent sur ±32 m (`WorldGen.BIOME_BLEND`). Cette largeur ne se règle pas par biome.
2. **Eau des lacs en 3D posée par la scène du lieu.** `lake_water_color` ne colore que les cartes. Le plan d'eau d'un lac, en jeu, garde le matériau de la scène du lieu (par exemple `town_port_goujon.tscn`).
3. **Un lieu ne descend pas jusqu'à l'eau.** La zone aplanie est à la hauteur du terrain au centre, et son raccord de 40 m (`WorldGen.FLATTEN_BLEND`) repousse la côte. Un lieu « au bord de la mer » a donc une pente d'une vingtaine de mètres entre sa zone aplanie et l'eau.
4. **Une route est une polyligne peinte et aplanie, sans pont.** Une route posée sur la mer y fait une chaussée (le terrain monte vers la hauteur de base des biomes voisins).
5. **Un seul fichier de monde** (`data/world/island.tres`, chemin fixé dans `Db`). Deux auteurs qui ajoutent chacun un biome modifient le même fichier.
6. **Les scénarios E2E des cartes de butin, de quête et de contexte** s'écrivent à la main (§7), et leur voie dans `MANUAL_ROUTE` pour les deux dernières. Tout le reste des tests découvre le contenu dans `data/`.

---

## Annexe A. Le format `.tres` en clair

Un `.tres` est un fichier texte en trois parties :

```
[gd_resource type="Resource" script_class="QuestDef" format=3]        ← en-tête : le type

[ext_resource type="Script" path="res://core/defs/quest_def.gd" id="1_quest_def"]   ← les « modèles » utilisés
[ext_resource type="Script" path="res://core/defs/actions/give_card_action.gd" id="3_give_card_action"]

[sub_resource type="Resource" id="GiveCardAction_2"]                   ← les petits morceaux (actions, conditions…)
script = ExtResource("3_give_card_action")
card_id = &"jenny"
count = 12

[resource]                                                              ← l'objet principal
script = ExtResource("1_quest_def")
id = &"q_pinces"
rewards = Array[ExtResource("4_action")]([SubResource("GiveCardAction_2")])
```

- `&"texte"` désigne un identifiant ; `"texte"` un texte affiché.
- Chaque `id="…"` d'un `ext_resource` ou d'un `sub_resource` est un nom interne au fichier : il doit être unique dans le fichier, peu importe sa forme.
- Une liste s'écrit `Array[Type]([élément, élément])`.
- Les champs absents prennent leur valeur par défaut.
- Les nombres des listes à choix (`use_mode`, `behavior`, `equip_slot`, `time`) sont donnés dans les tableaux de ce guide.

En cas de doute, ouvrez le fichier dans l'éditeur Godot. S'il s'ouvre et que l'Inspecteur montre vos valeurs, la syntaxe est bonne.

## Annexe B. Lancer le jeu et vérifier à deux

- **Solo** : lancer le projet, puis bouton *Solo* du menu.
- **À deux sur le même poste** : lancer deux fois le jeu. Chaque instance doit avoir son propre profil, sinon les deux joueurs partagent le même jeton : lancez la seconde avec `-- --profile=joueur2`, par exemple `& "<Godot>.exe" --path . -- --profile=joueur2`. La première clique *Héberger* (port 24565 par défaut), la seconde *Rejoindre* sur `127.0.0.1`.
- **Test automatique à deux instances** : `powershell -File tools\mp_test.ps1`. `verify.ps1` le lance de lui-même à la fin.

La liste de contrôle de la recette finale, à jouer à deux, est dans `docs/RECETTE.md`.
