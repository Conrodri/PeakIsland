# R1 — architecture (main 1f6bf90)

Verdict : aucun id de contenu dans le code (sauf défaut de schéma B1) ; 12 _req_* valident l'expéditeur, 22 _cl_* autorité. Extensibilité carte/monstre/biome : zéro code.

## HAUTE
- H1 Vecteurs non finis acceptés : book.gd:497 (_req_use, distance 8 m contournée par NaN/INF → projectile vitesse NaN répliqué partout), melee_attack.gd:53 et :122 (dot(NaN) → cône 60° sauté, coup à 360°). Fix : `is_finite()` sur aim_origin/aim_dir → refus journalisé (&"range"/&"bad_dir") ; spawn_projectile_effect.gd:27 velocity.is_finite().

## MOYENNE
- M1 crafter.gd:168-185 _npc_offers ignore les conditions du choix qui porte OpenTradeAction ; Crafter connaît la structure des dialogues. Fix (contrat) : OpenTradeAction.execute enregistre la station dans l'Interactor (SERVEUR set_trade_station/get_trade_station, §12) ; Crafter vérifie dialogue_npc + trade_station == recipe.station ; supprimer _npc_offers.
- M2 crafter.gd:151 vs open_trade_action.gd:2-3 : commerce « hors dialogue » annoncé mais refusé (R_NO_STATION). Fix : Db.validate interdit OpenTradeAction hors dialogue, ou station distante via la session M1 ; aligner §5.2.
- M3 book.gd:400-406, 469-534 refus d'usage non journalisés (§7.4). Fix push_warning dans _req_use.
- M4 Cible verrouillée résolue 3 fois avec 3 règles (book.gd:538-561 tout get_aim_point ; melee_attack.gd:79-97 et projectile.gd:79-92 Monster seul) ; projectile.gd:120-130 tir verrouillé peut tuer l'œil d'un AUTRE cyclope ; cible morte en vol → tir libre peut toucher zone spéciale ; cycle combat↔monsters. Fix (contrat) : CombatRules.resolve_locked(net_id) unique (duck typing) ; tir verrouillé ignore toute zone ≠ body ; garde le drapeau verrouillé si la cible meurt.
- M5 Appels privés entre systèmes : give_card_effect.gd:24 book._notify_full → Book.notify_full public ; hazard_fx.gd:45 lit _impact_radius → FallingHazard.get_impact_radius() ; net.gd:86,198,220 Game._open_world/_close_world → publics « réservé à Net » ; main.gd:36 Net._start_dedicated → start_dedicated public.
- M6 db.gd:201-345 validate trop permissif : currency_card, spawn_site, OpenTradeAction.station_id avec recettes, ContextCondition.site/area, stat_mods/BuffEffect.stat, rangs ; contenu des scènes world/sites (NPC.npc_id, MonsterSpawner.monster_id, CraftStation.station, GatherNode.kind, AreaTag.area_id) non contrôlé. Fix étendre validate + test qui instancie chaque site.

## BASSE
- B1 world_def.gd:11 currency_card défaut &"jenny" → &"" + exigé par validate ; ARCHI §5.7.
- B2 dialogue_ui.gd:60-74 close() n'appelle pas request_end_dialogue (sauf fermeture serveur après ouverture commerce).
- B3 interactor.gd:252 end_dialogue sans garde Net.is_server().
- B4 accès hors contrat : health.gd:42 get_node("Equipment") → Player.equipment ; monster.gd:408 get_node("Hurtbox") → Player.hurtbox (contrat §8) ; book_visual.gd:136 camera_rig.get_aim_ray → Player.get_aim ; gather_node.gd:40, trade_ui.gd:314,446 Crafter.card_names_for_tag → déplacer dans Db.
- B5 db.gd:314-345 chaîne de `is` sur les effets → CardEffect.validate()/granted_cards() polymorphes.
- B6 world_gen.gd:36 graine = seed + i*7919 (indice du biome) → seed + hash(biome.id).
- B7 monster.gd:19-27 ACTIVE_RANGE_M, DESPAWN_DELAY_S, WANDER_RADIUS_M, WANDER_SPEED_FACTOR, REST_MIN_S/MAX_S → champs MonsterDef (mêmes défauts).
- B8 terrain_chunk.gd:7-9, world.gd:26 couleurs route/sable/fond/eau → champs BiomeDef.
- B9 card_style.gd:34-40 rangs codés dans l'UI (acceptable).
- B10 projectile.gd:170-171 tag explosion non documenté §11.
- B11 player.gd:240-251 _server_validate_motion vide : positions client crues (décision §2/§7.1, à rappeler).
- B12 world_state.gd:120 _cl_snapshot sans call_local : commenter.
- B13 interactor.gd:219-223 actions de choix non atomiques → Action.can_execute() (= R2 S4).
- B14 points d'accroche de test non documentés : MeleeAttack/Projectile.entity_resolver, Player.respawn_position_provider, Game._world_scene_path, CardServices.*_override.

## Contrats à documenter (ARCHITECTURE)
CameraRig (class, get_eye_height, activate, is_active, set_look_blocked, get_aim_ray, get_yaw_basis, get_camera, réglages) ; Crafter.refusal_for, R_* ; MeleeAttack.server_attack ; TargetSelector.get_candidates ; GatherNode.is_exhausted ; World.get_streamer ; ChunkStreamer (setup, update_now, get_chunk, loaded_chunk_count, is_settled, is_loaded_at, get_site_node) ; WorldGen.road_edge_distance, site_edge_distance ; Settings.load_settings, event_text ; BookVisual.is_open_shown, aim_basis ; Player.sync_position, sync_yaw, aim_dir ; CardServices ; Vfx ; + nouveaux : notify_full, get_impact_radius, open_world/close_world, start_dedicated, set/get_trade_station, Player.hurtbox, tag explosion, champs BiomeDef/MonsterDef, §5.2 OpenTradeAction.

## Ajouts exigeant du code
Justifiés : nouveau type d'effet/condition/action ; nouveau comportement de monstre (distance, vol, fuite) ; nouvel événement de quête ; nouvelle stat ; nouvelle catégorie de carte.
À corriger : B7, B8, M2, M1, B9.

## Groupes T20
combat : H1 mêlée, M4, M5 get_impact_radius, B4 health, B10 — AVANT livre/vfx
livre : H1 _req_use, M3, M4 (adopte résolveur), M5 notify_full, B4 book_visual
cartes : H1 vitesse finie, M5 give_card_effect, B5 (avec core)
artisanat+interaction+dialogue (un agent) : M1, M2, B2, B3, B4 card_names_for_tag→Db, B13
core+main : M5 open_world/start_dedicated, M6, B1, B5, B12
monstres : B7, B4 Player.hurtbox
joueur : Player.hurtbox
monde : B6, B8
vfx : M5 hazard_fx (après combat)
docs : orchestrateur
