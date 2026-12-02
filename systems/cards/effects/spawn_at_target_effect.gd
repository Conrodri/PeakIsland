# Rôle : effet de carte — fait apparaître une scène au point visé + offset (ex. Rocher au-dessus de la cible) — ARCHI §5.1.
# Exécution : serveur (apply). Paramètres transmis (§11) : params de la donnée + peer, card, tags (carte + &"projectile").
class_name SpawnAtTargetEffect
extends CardEffect

@export_file("*.tscn") var scene_path: String
@export var offset: Vector3
@export var params: Dictionary = {}


func apply(ctx: EffectContext) -> bool:
	if not Net.is_server():
		push_error("SpawnAtTargetEffect.apply appelé hors serveur")
		return false
	if ctx == null or ctx.user == null or ctx.card == null:
		push_error("SpawnAtTargetEffect.apply : contexte incomplet")
		return false
	if scene_path == "":
		push_error("SpawnAtTargetEffect.apply : scene_path vide (carte %s)" % [ctx.card.id])
		return false
	var p := params.duplicate(true)
	var tags: Array = []   # non typé : passe tel quel dans les paramètres d'apparition (§11)
	for tag: StringName in DamageInfo.tags_from(p.get("tags", [])) + ctx.card.tags + [&"projectile"]:
		if not tags.has(tag):
			tags.append(tag)
	p["tags"] = tags
	p["peer"] = ctx.user.peer_id
	p["card"] = ctx.card.id
	var node := CardServices.spawn_entity(scene_path, Transform3D(Basis(), ctx.target_pos + offset), p)
	if node == null:
		push_error("SpawnAtTargetEffect.apply : apparition de %s refusée (carte %s)" % [scene_path, ctx.card.id])
		return false
	return true


func validate() -> Array[String]:
	return CardEffect.scene_faults("apparition", scene_path)
