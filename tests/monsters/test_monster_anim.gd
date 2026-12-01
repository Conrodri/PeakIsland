# Rôle : tests de T12 — animation des monstres (ARCHI §14.4) : anim_state suit l'IA, vitesse de lecture de attack,
# boucle de idle et run, retours minimaux, un seul avertissement. Les visuels d'essai reçoivent un AnimationPlayer
# construit en code (les visuels animés arrivent par T24).
# Exécution : tests (pair hors-ligne, serveur).
extends "res://tests/monsters/monster_test_base.gd"

const Catalog := preload("res://tests/content_catalog.gd")
const LOUP_SCENE := "res://systems/monsters/loup/loup.tscn"


func before_each() -> void:
	super.before_each()
	place(player, FAR_M, FAR_M)   # IA inactive pour les monstres posés à l'origine


func _make_player(names: Array[StringName]) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	var lib := AnimationLibrary.new()
	for n: StringName in names:
		var a := Animation.new()
		a.length = 1.0
		lib.add_animation(n, a)
	ap.add_animation_library("", lib)
	return ap


## Retire les vrais AnimationPlayer du visuel (T24) pour que la doublure soit la seule trouvée par Monster.
func _strip_real_players(m: Monster) -> void:
	for n: Node in m.find_children("*", "AnimationPlayer", true, false):
		n.get_parent().remove_child(n)
		n.free()


## Loup réel (scène héritée) dont le visuel reçoit ap (ou rien), ajouté à l'arbre.
func _direct_wolf(ap: AnimationPlayer) -> Monster:
	var m := (load(LOUP_SCENE) as PackedScene).instantiate() as Monster
	m.net_setup({"monster_id": &"loup", "net_id": 0})
	_strip_real_players(m)
	if ap != null:
		m.get_node("Visual").add_child(ap)
	add_child(m)
	return m


## Monstres mobiles de data/monsters/ (découverts, T22) : tout sauf les cibles immobiles comme le pantin.
func _animated_monster_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for def: MonsterDef in Catalog.monsters():
		if def.behavior != MonsterDef.Behavior.STATIONARY:
			out.append(def.id)
	assert_true(out.size() >= 6, "au moins les 6 monstres mobiles du catalogue (%d)" % out.size())
	return out


## Vrais visuels (T24 ; crabe en primitives, T21) : chaque monstre joue ses vraies animations, en boucle pour idle/run, attack calée sur windup.
func test_real_visuals_play_their_own_animations() -> void:
	for id: StringName in _animated_monster_ids():
		var def := Db.monster(id)
		var m := (load(def.scene_path) as PackedScene).instantiate() as Monster
		m.net_setup({"monster_id": id, "net_id": 0})
		add_child(m)
		var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		assert_not_null(ap, "%s : AnimationPlayer du visuel" % id)
		if ap == null:
			continue
		m.anim_state = &"run"
		assert_eq(ap.current_animation, "run", "%s : run" % id)
		assert_eq(ap.get_animation(&"run").loop_mode, Animation.LOOP_LINEAR, "%s : run en boucle" % id)
		m.anim_state = &"attack"
		assert_eq(ap.current_animation, "attack", "%s : attack" % id)
		if def.attack_windup_s > 0.0:
			assert_true(absf(ap.get_playing_speed() - Monster.ATTACK_IMPACT_T / def.attack_windup_s) < 0.0001,
				"%s : vitesse d'attaque %.3f" % [id, ap.get_playing_speed()])
		m.anim_state = &"idle"
		assert_eq(ap.current_animation, "idle", "%s : idle" % id)
		assert_eq(ap.get_playing_speed(), 1.0, "%s : vitesse normale" % id)
		assert_eq(m.anim_warning_count, 0, "%s : aucun avertissement" % id)
		m.queue_free()


func test_animation_plays_per_state_and_loops_idle_run() -> void:
	var ap := _make_player([&"idle", &"run", &"attack", &"hit", &"death"])
	var m := _direct_wolf(ap)
	m.anim_state = &"run"
	assert_eq(ap.current_animation, "run")
	assert_eq(ap.get_animation(&"run").loop_mode, Animation.LOOP_LINEAR)
	assert_eq(ap.get_animation(&"idle").loop_mode, Animation.LOOP_LINEAR)
	m.anim_state = &"idle"
	assert_eq(ap.current_animation, "idle")
	m.anim_state = &"death"
	assert_eq(ap.current_animation, "death")
	assert_eq(m.anim_warning_count, 0)


func test_attack_playback_speed_matches_windup_for_each_monster() -> void:
	for id: StringName in [&"loup", &"monstre_arbre", &"golem_de_pierre", &"cyclope"]:
		var def := Db.monster(id)
		var ap := _make_player([&"idle", &"run", &"attack"])
		var m := (load(def.scene_path) as PackedScene).instantiate() as Monster
		m.net_setup({"monster_id": id, "net_id": 0})
		_strip_real_players(m)
		m.get_node("Visual").add_child(ap)
		add_child(m)
		m.anim_state = &"attack"
		assert_eq(ap.current_animation, "attack")
		assert_true(absf(ap.get_playing_speed() - Monster.ATTACK_IMPACT_T / def.attack_windup_s) < 0.0001,
			"%s : vitesse %.3f" % [id, ap.get_playing_speed()])
		m.anim_state = &"run"
		assert_eq(ap.get_playing_speed(), 1.0, "vitesse normale hors attaque")


func test_visual_without_animation_player_warns_once_without_error() -> void:
	var m := _direct_wolf(null)
	m.anim_state = &"run"
	m.anim_state = &"attack"
	m.anim_state = &"idle"
	m.anim_state = &"death"
	await wait_frames(2)
	assert_eq(m.anim_warning_count, 1, "un seul avertissement par monstre")


func test_missing_mandatory_animation_warns_once() -> void:
	var ap := _make_player([&"idle"])
	var m := _direct_wolf(ap)
	m.anim_state = &"run"
	m.anim_state = &"attack"
	m.anim_state = &"idle"
	assert_eq(ap.current_animation, "idle")
	assert_eq(m.anim_warning_count, 1)


func test_hit_plays_when_hp_drops_then_state_animation_resumes() -> void:
	var ap := _make_player([&"idle", &"run", &"attack", &"hit"])
	var m := _direct_wolf(ap)
	m.anim_state = &"idle"
	hit_body(m, 5.0, [&"melee"], 1)
	assert_eq(ap.current_animation, "hit")
	m._on_anim_finished(&"hit")
	assert_eq(ap.current_animation, "idle", "retour à l'animation de l'état")


func test_hit_does_not_interrupt_attack() -> void:
	var ap := _make_player([&"idle", &"run", &"attack", &"hit"])
	var m := _direct_wolf(ap)
	m.anim_state = &"attack"
	hit_body(m, 5.0, [&"melee"], 1)
	assert_eq(ap.current_animation, "attack")


func test_minimal_fallbacks_without_hit_and_death_animations() -> void:
	var ap := _make_player([&"idle", &"run", &"attack"])
	var m := _direct_wolf(ap)
	var visual := m.get_node("Visual") as Node3D
	hit_body(m, 5.0, [&"melee"], 1)   # pas d'animation hit : écrasement par interpolation
	await wait_seconds(0.4)
	assert_true(visual.scale.is_equal_approx(Vector3.ONE), "échelle revenue après le coup")
	hit_body(m, 500.0, [&"melee"], 1)
	assert_eq(m.anim_state, &"death")
	await wait_seconds(0.9)
	assert_true(visual.scale.y < 0.5, "affaissement par interpolation")
	assert_eq(m.anim_warning_count, 0)


func test_anim_state_follows_ai_states() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	assert_eq(m.anim_state, &"idle", "repos")
	place(player, 110.0, 100.0)
	await wait_physics_frames(5)
	assert_eq(m.anim_state, &"run", "poursuite")
	var seen_attack := false
	for i in range(300):
		await wait_physics_frames(1)
		if m.anim_state == &"attack":
			seen_attack = true
			break
	assert_true(seen_attack, "attaque")
	hit_body(m, 500.0, [&"melee"], 1)
	assert_eq(m.anim_state, &"death", "mort")


func test_anim_state_run_when_wandering_and_returning() -> void:
	var m := spawn_monster(&"loup", 100.0, 100.0)
	place(player, 130.0, 100.0)
	m._state = Monster.State.WANDER
	m._goal = m.global_position + Vector3(4.0, 0.0, 0.0)
	await wait_physics_frames(5)
	assert_eq(m.anim_state, &"walk", "errance")
	m.global_position += Vector3(-8.0, 0.0, 0.0)   # loin de l'origine : le retour dure
	m._state = Monster.State.RETURN
	await wait_physics_frames(3)
	assert_eq(m.anim_state, &"run", "retour")
