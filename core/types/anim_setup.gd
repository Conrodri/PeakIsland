# Rôle : préparation commune de l'AnimationPlayer d'un visuel (animations obligatoires, boucles) — ARCHI §14.4.
# Exécution : les deux (visuels locaux du joueur et des monstres). Les avertissements restent à l'appelant.
class_name AnimSetup
extends RefCounted


## Met en boucle linéaire chaque animation de looped présente dans ap, puis renvoie les noms des animations de
## required absentes (dans l'ordre de required ; vide si tout y est).
static func prepare(ap: AnimationPlayer, required: Array[StringName], looped: Array[StringName]) -> Array[String]:
	for a: StringName in looped:
		if ap.has_animation(a):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var missing: Array[String] = []
	for a: StringName in required:
		if not ap.has_animation(a):
			missing.append(String(a))
	return missing
