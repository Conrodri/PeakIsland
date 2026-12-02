# Rôle : coups de mêlée AU CONTACT sur les monstres réels (ARCHI §11) : pour chaque monstre de data/monsters/ et chaque
# carte d'arme du contenu, le joueur arrêté contre le corps du monstre (distance de contact) frappe droit devant, sans
# cible verrouillée, par le vrai chemin (MeleeAttack.request_attack → RPC → serveur) ; le coup porte (PV en baisse,
# multiplicateur des DamageRule compris) ou, si le monstre y est insensible par conception (cyclope hors œil, feu follet
# hors filet : docs/CARDS.md §7), le joueur en est informé par un message « Aucun effet ».
# Régression : la mêlée visait la position du nœud Hurtbox (aux pieds du monstre, au ras du sol) ; le rayon de ligne de
# vue finissait dans le terrain et aucun coup sans cible verrouillée ne portait (« je ne peux pas taper le monstre-arbre »).
# Exécution : tests (session solo sur le vrai monde, monstres réels à IA coupée).
extends "res://tests/e2e/e2e_base.gd"

const MONSTERS: Array[StringName] = [&"crabe", &"cyclope", &"feu_follet", &"golem_de_pierre", &"loup", &"monstre_arbre", &"pantin"]
## Insensibles par conception aux armes de mêlée (docs/CARDS.md §7) : le coup est donné, rien n'est retiré, un message le dit.
const IMMUNE: Array[StringName] = [&"cyclope", &"feu_follet"]
const SHOULDER_RIGHT_M := 0.85     # CameraRig.shoulder_offset
const SHOULDER_UP_M := 0.15        # CameraRig.shoulder_height
const ARM_LENGTH_M := 3.2          # SpringArm3D.spring_length (player.tscn)
const STEP_BACK_M := 0.5           # un demi-pas en arrière du contact : toujours à portée


func _weapons() -> Array[CardDef]:
	var out: Array[CardDef] = []
	for c: CardDef in Db.all_cards():
		if c.weapon != null:
			out.append(c)
	out.sort_custom(func(a: CardDef, b: CardDef) -> bool: return String(a.id) < String(b.id))
	return out


func test_mains_nues_pas_de_coup_et_message() -> void:
	if not await need("mêlée : mains nues", [SYS_MONSTERS]):
		return
	var texts: Array[String] = []
	var on_toast := func(t: String) -> void: texts.append(t)
	Events.toast.connect(on_toast)
	player.melee.request_attack(-player.global_basis.z, 0)
	await wait_frames(2)
	Events.toast.disconnect(on_toast)
	assert_eq(texts, [MeleeAttack.NO_WEAPON_TEXT] as Array[String], "mains nues : aucun coup, message")


func test_chaque_arme_touche_chaque_monstre_au_contact() -> void:
	if not await need("mêlée au contact : tous monstres × toutes armes", [SYS_MONSTERS]):
		return
	var weapons := _weapons()
	assert_true(weapons.size() >= 5, "armes du contenu (%d)" % weapons.size())
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var texts: Array[String] = []
	var on_toast := func(t: String) -> void: texts.append(t)
	Events.toast.connect(on_toast)
	for mid: StringName in MONSTERS:
		var m := await spawn_monster(mid, world.snap_to_ground(player.global_position + fwd * 4.0))
		if m == null:
			continue
		var contact := Player.BODY_RADIUS_M + m.body_radius()
		var hits: Array[Dictionary] = watch_damage(m)
		for dist: float in [contact, contact + STEP_BACK_M]:
			m.global_position = world.snap_to_ground(player.global_position + fwd * dist)
			await wait_physics_frames(2)
			for card: CardDef in weapons:
				equip(card.id)
				open_book(false)
				var eye := player.get_eye_position()
				var cam := eye + right * SHOULDER_RIGHT_M + Vector3.UP * SHOULDER_UP_M - fwd * ARM_LENGTH_M
				# Visée à plat (regard droit devant) et réticule posé sur le corps (rayon de la caméra d'épaule).
				for aim: Vector3 in [fwd, (m.get_aim_point() - cam).normalized()]:
					assert_true(await wait_swing_ready(), "cadence")
					m.health.hp = m.health.max_hp
					hits.clear()
					texts.clear()
					player.melee.request_attack(aim, 0)
					await wait_frames(2)
					var what := "%s, %s, %.2f m, visée %s" % [mid, card.id, dist, aim]
					assert_eq(hits.size(), 1, "coup reçu : %s" % what)
					if hits.size() != 1:
						continue
					var applied := float(hits[0]["applied"])
					if IMMUNE.has(mid) and not card.tags.has(&"net"):
						assert_eq(applied, 0.0, "insensible : %s" % what)
						assert_eq(texts.size(), 1, "message « Aucun effet » : %s" % what)
						if texts.size() == 1:
							assert_true(texts[0].begins_with("Aucun effet"), "texte du message (%s)" % texts[0])
					else:
						assert_true(applied > 0.0, "dégâts appliqués (%.1f) : %s" % [applied, what])
						assert_true(texts.is_empty(), "aucun message parasite : %s %s" % [what, texts])
		Game.despawn_entity(m)
		await wait_physics_frames(2)
	Events.toast.disconnect(on_toast)


func test_monstre_arbre_degats_par_arme() -> void:
	if not await need("mêlée : monstre-arbre, règles de dégâts", [SYS_MONSTERS]):
		return
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var m := await spawn_monster(&"monstre_arbre", world.snap_to_ground(player.global_position + fwd * 4.0))
	m.global_position = world.snap_to_ground(player.global_position + fwd * (Player.BODY_RADIUS_M + m.body_radius()))
	await wait_physics_frames(2)
	# Hache 12 (×1), torche 8 × 3 (feu ×3, docs/CARDS.md §7).
	for pair: Array in [[&"hache", 12.0], [&"torche", 24.0]]:
		equip(pair[0])
		open_book(false)
		assert_true(await wait_swing_ready(), "cadence")
		var hp := m.health.hp
		player.melee.request_attack(fwd, 0)
		await wait_frames(2)
		assert_eq(hp - m.health.hp, pair[1], "monstre-arbre au contact, %s" % pair[0])
