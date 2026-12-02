# Rôle : points de vie et résolution des règles de dégâts — ARCHI §11.
# Exécution : hp décidé par le SERVEUR, répliqué à tous (ServerSync / synchronizer de la scène, plus _cl_ ici
# pour hp_changed côté client et le retour visuel de touche).
class_name Health
extends Node

signal hp_changed(hp: float, max_hp: float)
signal damaged(info: DamageInfo, applied: float)
signal died(info: DamageInfo)

## Part maximale des dégâts ignorée par l'armure d'un joueur (ARCHI §10).
const ARMOR_CAP := 0.8
const FLASH_S := 0.15
const FLASH_HIT_COLOR := Color(1.0, 0.15, 0.1, 0.55)
const FLASH_ZERO_COLOR := Color(0.55, 0.75, 1.0, 0.55)
const ZERO_LABEL_RISE_M := 1.0
const ZERO_LABEL_S := 0.7

@export var max_hp: float = 100.0

var hp: float                                  # répliqué
var default_multiplier: float = 1.0
var rules: Array[DamageRule] = []
## Plancher de PV (MonsterDef.min_hp) : > 0 = un coup ne descend jamais sous ce seuil, l'entité ne meurt pas.
var min_hp: float = 0.0

var _base_max_hp: float = 0.0                  # joueur : PV max de base avant la statistique max_hp
var _hp_initialized: bool = false


func _init() -> void:
	hp = max_hp


func _ready() -> void:
	if not Net.is_server():
		return
	if not _hp_initialized:
		hp = max_hp
		_hp_initialized = true
	var owner_node := get_parent()
	if owner_node != null and owner_node.has_method(&"get_stat"):
		_base_max_hp = max_hp
		# Player.equipment est un @onready : il n'est renseigné qu'au _ready du parent, après le nôtre.
		if owner_node.is_node_ready():
			_bind_owner_equipment()
		else:
			owner_node.ready.connect(_bind_owner_equipment, CONNECT_ONE_SHOT)
		_refresh_player_max_hp.call_deferred()


## SERVEUR ; renvoie les dégâts appliqués.
func apply_damage(info: DamageInfo) -> float:
	if not Net.is_server():
		push_error("Health.apply_damage appelé hors serveur (%s)" % get_path())
		return 0.0
	if info == null:
		push_error("Health.apply_damage : info null (%s)" % get_path())
		return 0.0
	if is_dead():
		return 0.0
	var instakill := false
	var raw := info.amount * default_multiplier
	var rule := matching_rule(info)
	if rule != null:
		instakill = rule.instakill
		raw = hp if instakill else info.amount * rule.multiplier
	if not instakill:
		raw *= 1.0 - _armor()
	var applied := clampf(raw, 0.0, maxf(hp - maxf(min_hp, 0.0), 0.0))
	hp -= applied
	_hp_initialized = true
	if applied > 0.0:
		hp_changed.emit(hp, max_hp)
	damaged.emit(info, applied)
	_broadcast_hit(applied, info.position)
	if hp <= 0.0:
		hp = 0.0
		died.emit(info)
	return applied


## Première règle de dégâts qui s'applique à ce coup (zone, puis tous ses tags requis) ; null = default_multiplier.
func matching_rule(info: DamageInfo) -> DamageRule:
	for rule: DamageRule in rules:
		if rule == null:
			continue
		if rule.zone != &"" and rule.zone != info.zone:
			continue
		if not _has_all_tags(info.tags, rule.required_tags):
			continue
		return rule
	return null


## Ce coup est-il sans effet par nature (multiplicateur 0, ni mise à mort) ? Distinct d'un plancher de PV atteint.
## info.zone doit être fixée (Hurtbox.receive_hit le fait).
func is_immune_to(info: DamageInfo) -> bool:
	var rule := matching_rule(info)
	if rule != null:
		return not rule.instakill and rule.multiplier <= 0.0
	return default_multiplier <= 0.0


## SERVEUR. keep_ratio : conserve le pourcentage de PV (§14.3).
func set_max_hp(value: float, keep_ratio: bool = true) -> void:
	if not Net.is_server():
		push_error("Health.set_max_hp appelé hors serveur (%s)" % get_path())
		return
	if value <= 0.0:
		push_error("Health.set_max_hp : valeur %s invalide (%s)" % [value, get_path()])
		return
	var ratio := hp / max_hp if max_hp > 0.0 else 1.0
	max_hp = value
	hp = ratio * value if keep_ratio else minf(hp, value)
	_hp_initialized = true
	hp_changed.emit(hp, max_hp)
	_broadcast_state()


func heal(amount: float) -> void:
	if not Net.is_server():
		push_error("Health.heal appelé hors serveur (%s)" % get_path())
		return
	if amount <= 0.0 or is_dead():
		return
	var before := hp
	hp = minf(hp + amount, max_hp)
	_hp_initialized = true
	if hp != before:
		hp_changed.emit(hp, max_hp)
		_broadcast_state()


func is_dead() -> bool:
	return hp <= 0.0


## SERVEUR. Rend ratio × max_hp (0 < ratio ≤ 1) : retour de mort (taverne 100 %, cimetière 50 %, §8.2).
func revive(ratio: float = 1.0) -> void:
	if not Net.is_server():
		push_error("Health.revive appelé hors serveur (%s)" % get_path())
		return
	if ratio <= 0.0 or ratio > 1.0:
		push_error("Health.revive : ratio %s hors de ]0, 1] (%s)" % [ratio, get_path()])
		return
	hp = max_hp * ratio
	_hp_initialized = true
	hp_changed.emit(hp, max_hp)
	_broadcast_state()


# --- Interne -------------------------------------------------------------------------------------

func _has_all_tags(have: Array[StringName], required: Array[StringName]) -> bool:
	for t: StringName in required:
		if not have.has(t):
			return false
	return true


## Part de dégâts ignorée : statistique armor du joueur, plafonnée ; 0 pour un monstre.
func _armor() -> float:
	var owner_node := get_parent()
	if owner_node == null or not owner_node.has_method(&"get_stat"):
		return 0.0
	return clampf(float(owner_node.call(&"get_stat", &"armor", 0.0)), 0.0, ARMOR_CAP)


## Joueur : un changement d'équipement recalcule les PV max. Lit la propriété publique equipment du parent
## (Player.equipment, §8) par duck typing, comme MeleeAttack, sans dépendre du nom du nœud.
func _bind_owner_equipment() -> void:
	var owner_node := get_parent()
	if owner_node == null:
		return
	var equipment: Variant = owner_node.get(&"equipment")
	if not is_instance_valid(equipment) or not (equipment as Object).has_signal(&"changed"):
		push_warning("Health %s : le parent n'expose pas d'equipment avec un signal changed ; PV max non suivis" % get_path())
		return
	if not (equipment as Object).is_connected(&"changed", _refresh_player_max_hp):
		(equipment as Object).connect(&"changed", _refresh_player_max_hp)


func _refresh_player_max_hp() -> void:
	var owner_node := get_parent()
	if owner_node == null or _base_max_hp <= 0.0:
		return
	var target := float(owner_node.call(&"get_stat", &"max_hp", _base_max_hp))
	if target > 0.0 and not is_equal_approx(target, max_hp):
		set_max_hp(target, true)


func _broadcast_state() -> void:
	if is_inside_tree():
		_cl_state.rpc(hp, max_hp)


func _broadcast_hit(applied: float, pos: Vector3) -> void:
	if is_inside_tree():
		_cl_hit.rpc(applied, pos, hp, max_hp)


@rpc("authority", "call_local", "reliable")
func _cl_state(new_hp: float, new_max_hp: float) -> void:
	if multiplayer.is_server():
		return
	hp = new_hp
	max_hp = new_max_hp
	hp_changed.emit(hp, max_hp)


@rpc("authority", "call_local", "reliable")
func _cl_hit(applied: float, pos: Vector3, new_hp: float, new_max_hp: float) -> void:
	if not multiplayer.is_server():
		hp = new_hp
		max_hp = new_max_hp
		hp_changed.emit(hp, max_hp)
	if DisplayServer.get_name() == "headless":
		return
	_play_feedback(applied, pos)


## Retour visuel minimal : clignotement rouge à la touche ; bleu pâle et « 0 » flottant si rien n'est appliqué.
func _play_feedback(applied: float, pos: Vector3) -> void:
	var root := get_parent()
	if root == null:
		return
	var zero := applied <= 0.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = FLASH_ZERO_COLOR if zero else FLASH_HIT_COLOR
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	for n: Node in meshes:
		(n as MeshInstance3D).material_overlay = mat
	if not meshes.is_empty():
		var tw := create_tween()
		tw.tween_interval(FLASH_S)
		tw.tween_callback(_clear_overlays.bind(meshes, mat))
	if zero and root is Node3D:
		var label := Label3D.new()
		label.text = "0"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.modulate = FLASH_ZERO_COLOR
		root.add_child(label)
		var start := (root as Node3D).to_local(pos) if pos != Vector3.ZERO else Vector3(0.0, 1.5, 0.0)
		label.position = start
		var tl := label.create_tween()
		tl.set_parallel(true)
		tl.tween_property(label, "position:y", start.y + ZERO_LABEL_RISE_M, ZERO_LABEL_S)
		tl.tween_property(label, "modulate:a", 0.0, ZERO_LABEL_S)
		tl.chain().tween_callback(label.queue_free)


func _clear_overlays(meshes: Array[Node], mat: Material) -> void:
	for n: Node in meshes:
		if is_instance_valid(n) and (n as MeshInstance3D).material_overlay == mat:
			(n as MeshInstance3D).material_overlay = null
