# R3 — couverture des tests (main 1f6bf90, 570 tests)

Constat : chemins serveur bien couverts (_server_use, server_attack, _server_interact). Couche RPC _req_* quasi non testée : en solo le pair 1 est serveur+propriétaire+expéditeur, la garde « pas propriétaire » ne se déclenche jamais. Moyen : joueur de propriétaire 2 (comme tests/book/test_equipment_load.gd:168 « other ») ou expéditeur forgé.

## A — sécurité serveur
1. book.gd:393-436 _req_set_open/_req_use/_req_set_favorite/_req_discard/_req_sync : refus non-propriétaire non testé (tests/book/test_book.gd).
2. Book._req_discard : uid inconnu, count<=0, count>pile non testés.
3. _req_use : aim_dir NaN/Inf/non normalisé, target_net_id négatif ; _cl_use_result vers le bon pair (tests/book/test_book_use.gd).
4. MeleeAttack bad_dir (aim nul/NaN) non asserté (tests/combat/test_combat.gd).
5. Crafter._req_craft : autre pair, recipe_id vide/inconnu, station vide.
6. Interactor._req_end_dialogue/_req_dialogue_choice jamais appelés : non-propriétaire, choice négatif, node_id ancien (rejeu), npc_net_id ≠ PNJ de session ; end hors session (tests/interaction/test_interaction.gd).
7. Player._req_respawn (player.gd:341) : non-propriétaire, choix inconnu, demande quand VIVANT (ne doit ni soigner ni téléporter : exploit), double demande (tests/player/test_player.gd).
8. Net._req_hello : nom vide, jeton invalide, même jeton pour 2 pairs (usurpation), hello avant start (tests/net/test_session.gd).
9. Aucun e2e client distant → serveur (usage, défausse, craft, interaction forgés) — rôle de T18.

## B — régressions probables
10. Joueur sauvegardé mort (hp=0) → rechargé bloqué (voir R2 S2). Aucun test.
11. test_player.gd:119-170 doublures respawn_position_provider + died.emit direct ; mort par monstre/projectile (source_peer>0) non testée : le monstre lâche sa cible, pas de butin à un mort.
12. Réapparition échouée + RESPAWN_RETRY_S ; mort pendant dialogue / livre ouvert / cast (cast_card_id remis à zéro) ; timer d'une mort périmée.
13. _death_serial : 2 morts rapprochées, le timer de la 1re ne réapparaît pas la 2e.
14. _distribute_loot : bénéficiaire déconnecté/mort, total==0 (environnement), seuil exactement égal, tueur sous le seuil, livre plein du bénéficiaire, LootRule chance 0.0/1.0 (aléa non graine).
15. Menace : cible meurt → cible suivante ; déconnexion dans la table ; PV qui redescendent quand le 2e joueur part.
16-17. MonsterSpawner et despawn : temps réel (wait_seconds) → injecter le temps.
18. Livre plein + doublon de carte numérotée → add_card 0, pas de card_obtained ; craft dont les entrées libèrent la place.
19. Book.from_dict corrompu : uid en doublon, count<=0, favoris vers carte absente ; _next_uid > max chargé (unicité des uid après chargement).
20. book_completed non réémis après rechargement d'un livre complet.
21. not_usable carte matériau ; expired+favori.
22. Save : .tmp orphelin ignoré ; autosave jamais testé ; save_all multi-joueurs ; progression partielle d'objectif (3/5) ; rest_site/last_town d'un site supprimé.
24. ui/hud/day_night.gd sans test ; bornes de la nuit (fposmod).
25. test_clock_context : temps réel ; passage minuit ; chemin _cl_clock rpc jamais exercé en solo.
26-27. Pas de test « le temps passe vraiment jusqu'à la nuit » ; spawners de nuit à l'aube.

## C — faux verts
28. e2e_base need() : scénario « EN ATTENTE » vert hors E2E_STRICT=1 → verify doit poser E2E_STRICT=1 (maintenant que tout est livré).
29/35. test_zz_bilan + Ledger statique : dépend de l'ordre et des fichiers lancés ; filtré il ne vérifie rien.
30. e2e posent eux-mêmes (give, set_night, kill_player, npc posé à la main, freeze, _server_interact direct saute _req_interact).
32. test_contracts : signatures seulement.

## D — fragilité
33. wait_seconds à faible marge : test_combat.gd (22, l.241-626), test_e_hache.gd:54,76, test_g_feu_follet.gd:24, test_gathering.gd, test_solo_session.gd, test_multiplayer.gd:45, cooldowns 0.6 s attendus 0.7 s (test_b_cyclope.gd:39, test_n_ciblage.gd:44, test_p_barre_rapide.gd:34) → wait_until.
34. after_each appelé même sur échec ? état global (Net, WorldState, autoloads).
