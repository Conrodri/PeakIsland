# Rôle : doublures de TargetSelector et MeleeAttack pour les tests du HUD (appels enregistrés).
# Exécution : lanceur de tests headless. Jamais ajoutées à l'arbre.
extends RefCounted


class FakeTargets extends TargetSelector:
	var target: Monster
	var cleared: int = 0

	func get_target() -> Monster:
		return target

	func get_target_net_id() -> int:
		return 7 if target != null else 0

	func clear() -> void:
		cleared += 1
		target = null


class FakeMelee extends MeleeAttack:
	var attacks: Array[Vector3] = []
	var target_ids: Array[int] = []

	func request_attack(aim_dir: Vector3, target_net_id: int = 0) -> void:
		attacks.append(aim_dir)
		target_ids.append(target_net_id)
