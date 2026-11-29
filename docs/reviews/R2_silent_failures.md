# R2 — échecs silencieux (lecture main 1f6bf90)

Bon : tous les _req_* valident l'expéditeur et journalisent ; create_server/client traités ; écritures Save vérifiées.

## GRAVE
- S1 save.gd:137-140 `_read_file` renvoie {} pour fichier présent mais illisible (FileAccess.open null) → load_player faux → joueur neuf + cartes de départ → autosave écrase la vraie sauvegarde. Idem world.json (save.gd:42-44, 66-68, game.gd:292-293). Fix : état ABSENT/OK/ERREUR ; ERREUR → refuser session ou joueur non sauvegardable ; save_* refusent d'écrire.
- S2 player.gd:174-177 from_dict hp=0 sans émettre died ; _awaiting_respawn faux ; _req_respawn ignore (player.gd:347-349) → joueur bloqué mort à vie. Fix : hp<=0 au chargement → revive(cemetery_hp_ratio) + téléport cimetière (ou flux de mort).
- S3 world.gd:77-89 get_respawn_position/get_site_position site inconnu → push_error + Vector3.ZERO traité comme succès (player.gd:382-389 _server_respawn, return_effect.gd:22, game.gd:351). rest_site/last_town invalides (player.gd:164-165 écrase last_town par ""). Fix : résultat invalide explicite ; repli spawn_site ; valider rest_site/last_town dans from_dict ; ReturnEffect échoue proprement (carte non consommée).
- S4 interactor.gd:219-228 action.execute void puis ok=true ; quests.gd:224-232 quête DONE avant récompenses. Livre plein → récompense perdue ; TakeCard échoue → GiveCard suivant s'exécute (duplication). Fix : execute() -> bool / can_execute pré-vérifié ; choix échoue au 1er échec ; DONE seulement après récompense (sinon état « récompense en attente »).

## MOYEN
- M1 book.gd:513-521 effet en échec : pas de log serveur, effets précédents non annulés, carte non consommée → buff gratuit infini. Fix : push_warning carte+index ; can_apply de tous avant d'appliquer.
- M2 condition.gd:12 `_is_met != negate` : erreur (push_error+false) devient vraie avec negate. Fix tri-état, ERREUR → false toujours.
- M3 db.gd:122 Db.validate() jamais appelé hors tests. Fix : appeler au démarrage, push_error par message. Compléter : filtres d'objectifs, QuestStateCondition.state, events hors Db.EVENTS (events.gd:61), quest_filter.gd:22-23, quest_state_condition.gd:20.
- M4 crafter.gd:133-143 échec à mi-parcours : entrées retirées non rendues. Fix snapshot/rollback.
- M5 save.gd:201-231 _drop_unknown_cards supprime sans copie → .bak + push_error.
- M6 save.gd:69-83 / player.gd:166-173 livre absent/invalide → load_player true avec livre vide. Fix quarantaine + joueur neuf.
- M7 monster.gd:95-98,113-117 def absente → push_warning, monstre fantôme. Fix push_error + despawn serveur.
- M8 monster.gd:583 retour add_card ignoré (butin perdu sans log).
- M9 death_screen.gd:134-148 ferme l'écran avant réponse serveur → refus/réessai = joueur mort sans écran. Fix fermer sur death_screen_closed, afficher refus.
- M10 chunk_streamer.gd:164-168 compute échoue → pas de log, _inflight jamais nettoyé, player.gd:200-206 joueur figé. Fix valider, push_error, nettoyer, message.

## FAIBLE
- F1 settings.gd:121-125 fichier corrompu écrasé sans .broken ; section absente muette.
- F2 db.gd:434-436 dossier de type absent ignoré ; db.gd:416 monde absent.
- F3 push_warning au lieu de push_error pour erreurs de données : chunk_streamer.gd:218,224,230 ; terrain_chunk.gd:114,120 ; monster.gd:79,97,117 ; player.gd:65 ; equipment.gd:160,165,169,178.
- F4 book.gd:409-413 _req_set_favorite refus sans resync client.
- F5 interactor.gd:199-210 retours muets (nœud introuvable) ; interactor.gd:246-248 PNJ libéré → session jamais fermée.
- F6 monster_spawner.gd:71 scene_path vide → push_error à chaque respawn_s (spam), désactiver.
- F7 trade_ui.gd:246-251 push_error répété par ligne.
- F8 net.gd:139-140, 274-275 retours muets.
- F9 gather_node.gd:145 timer créé à chaque _refresh_visual (accumulation).
- F10 game.gd:98-101 contexte vide + M2 negate → condition « pas en ville » vraie hors monde.
