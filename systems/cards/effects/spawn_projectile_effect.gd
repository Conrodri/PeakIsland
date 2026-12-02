# Rôle : effet de carte — lance un projectile (Game.spawn_entity) depuis l'œil du joueur vers la visée (ex. Caillou) — ARCHI §5.1.
# Exécution : serveur (apply). Paramètres transmis : ceux d'ARCHI §11 (Projectile.net_setup).
# Visée libre : la vitesse initiale part de l'ŒIL (ctx.origin) vers le point sous le réticule (ctx.target_pos, rayon
# caméra validé par Book) — pas le long du rayon caméra, décalé à l'épaule : pas de parallaxe, à 5 m comme à 30 m — en
# compensant la gravité (tir tendu) quand c'est possible. Durée de vie : la portée de la carte (range_m / speed), au
# moins le temps de vol jusqu'au point visé (+ LIFE_MARGIN_S) : un tir en cloche à pleine portée ne meurt pas en route.
class_name SpawnProjectileEffect
extends CardEffect

@export_file("*.tscn") var scene_path: String
@export var speed: float = 28.0
@export var damage: float = 6.0
@export var gravity: float = 9.8
@export var extra_tags: Array[StringName] = []
@export var explosion_radius: float = 0.0   # > 0 : explosion à l'impact
@export var explosion_damage: float = 0.0

const LIFE_MARGIN_S := 0.15


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("SpawnProjectileEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null or ctx.card == null:
		push_error("SpawnProjectileEffect.apply : contexte incomplet")
		return false
	if scene_path == "" or speed <= 0.0:
		push_error("SpawnProjectileEffect.apply : scene_path vide ou speed <= 0 (carte %s)" % [ctx.card.id])
		return false
	var velocity := _launch_velocity(ctx)
	if not velocity.is_finite():
		push_error("SpawnProjectileEffect.apply : vitesse de tir non finie %s (carte %s)" % [velocity, ctx.card.id])
		return false
	if velocity == Vector3.ZERO:
		push_error("SpawnProjectileEffect.apply : direction de tir nulle (carte %s)" % [ctx.card.id])
		return false
	var tags: Array = []
	for tag: StringName in ctx.card.tags + extra_tags + ([&"projectile"] as Array[StringName]):
		if not tags.has(tag):
			tags.append(tag)
	var target_net_id := 0
	if ctx.locked:
		# Tir verrouillé : la cible doit garder son identifiant réseau, sinon le tir partirait en tir libre
		# et pourrait toucher une zone spéciale (§11.1).
		target_net_id = Game.net_id_of(ctx.target)
		if target_net_id == 0:
			push_error("SpawnProjectileEffect.apply : cible verrouillée sans identifiant réseau (carte %s)" % [ctx.card.id])
			return false
	var params := {
		"velocity": velocity,
		"gravity": gravity,
		"damage": damage,
		"tags": tags,
		"peer": ctx.user.peer_id,
		"card": ctx.card.id,
		"life_s": _life_s(ctx, velocity),
		"target_net_id": target_net_id,
		"explosion_radius": explosion_radius,
		"explosion_damage": explosion_damage,
	}
	var xform := Transform3D(Basis(), ctx.origin)
	if absf(velocity.normalized().dot(Vector3.UP)) < 0.999:
		xform = xform.looking_at(ctx.origin + velocity, Vector3.UP)
	var node := CardServices.spawn_entity(scene_path, xform, params)
	if node == null:
		push_error("SpawnProjectileEffect.apply : apparition de %s refusée (carte %s)" % [scene_path, ctx.card.id])
		return false
	return true


func validate() -> Array[String]:
	var out := CardEffect.scene_faults("projectile", scene_path)
	if speed <= 0.0:
		out.append("projectile : speed %s <= 0" % speed)
	if explosion_radius > 0.0 and explosion_damage <= 0.0:
		out.append("projectile avec explosion_radius %s > 0 mais sans explosion_damage" % explosion_radius)
	return out


## Durée de vie : range_m / speed, ou le temps de vol horizontal jusqu'au point visé (+ marge) s'il est plus long.
func _life_s(ctx: EffectContext, velocity: Vector3) -> float:
	var life := ctx.card.range_m / speed
	var flat_v := Vector2(velocity.x, velocity.z).length()
	var flat_d := Vector2(ctx.target_pos.x - ctx.origin.x, ctx.target_pos.z - ctx.origin.z).length()
	if flat_v > 0.01 and ctx.target_pos.is_finite():
		life = maxf(life, flat_d / flat_v + LIFE_MARGIN_S)
	return life


## Vitesse initiale vers ctx.target_pos : tir tendu compensant la gravité s'il existe, sinon droit sur aim_dir.
func _launch_velocity(ctx: EffectContext) -> Vector3:
	var dir := ctx.aim_dir.normalized()
	var delta := ctx.target_pos - ctx.origin
	var flat := Vector3(delta.x, 0.0, delta.z)
	var d := flat.length()
	if gravity <= 0.0 or d < 0.01:
		return dir * speed
	var v2 := speed * speed
	var disc := v2 * v2 - gravity * (gravity * d * d + 2.0 * delta.y * v2)
	if disc < 0.0:
		return dir * speed   # hors d'atteinte : tir droit, le projectile retombera avant
	var tan_theta := (v2 - sqrt(disc)) / (gravity * d)
	var horiz := flat / d
	return (horiz + Vector3.UP * tan_theta).normalized() * speed
