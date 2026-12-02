# Rôle : T18 — base commune des deux rôles du test à deux processus (serveur, client) : racine MpAutotest, attente d'une
# condition (en temps réel), pause, accès au capteur de journal de la racine, réticule posé sur un point (visée libre),
# carte autoguidée de test (définie à l'identique dans les deux processus).
# Exécution : serveur hôte ou client du test multijoueur (voir tests/mp/mp_autotest.gd). Headless.
extends Node

## Carte AUTOGUIDÉE de test (aucune carte du contenu ne l'est, §11.1) : copie du Caillou avec homing = vrai, enregistrée
## dans la surcouche de tests de Db par les DEUX processus (le client doit la connaître pour lire sa copie du livre).
const HOMING_CARD := &"t_mp_autoguide"
const AIM_PASSES := 6

var _root: Node


## Attend qu'une condition devienne vraie (sondée à chaque image) ; faux si le délai est dépassé.
func _until(cond: Callable, timeout_s: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while not bool(cond.call()):
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _log() -> LogCapture:
	return _root.get(&"log_capture") as LogCapture


## Enregistre HOMING_CARD (copie de base_card, homing vrai, libre) dans la surcouche de tests de Db.
func _register_homing_card(base_card: StringName) -> void:
	var base := Db.card(base_card)
	if base == null:
		push_error("mp_role : carte « %s » absente, carte autoguidée de test impossible" % base_card)
		return
	var c := base.duplicate(true) as CardDef
	c.id = HOMING_CARD
	c.number = -1
	c.display_name = "Caillou autoguidé (test)"
	c.homing = true
	Db.register_test_def(c)


## Pose le réticule du joueur local p sur point (vraie caméra à l'épaule : lacet / tangage recalculés depuis sa
## position, qui bouge avec l'angle) ; renvoie Player.get_aim(), le rayon qu'un client envoie au serveur en visée libre.
func _aim_reticle(p: Player, point: Vector3) -> Dictionary:
	for i in AIM_PASSES:
		var o: Vector3 = p.get_aim()["origin"]
		var d := (point - o).normalized()
		p.camera_rig.yaw = atan2(-d.x, -d.z)
		p.camera_rig.pitch = asin(clampf(d.y, -1.0, 1.0))
		await get_tree().physics_frame
	return p.get_aim()
