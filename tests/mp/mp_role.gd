# Rôle : T18 — base commune des deux rôles du test à deux processus (serveur, client) : racine MpAutotest, attente d'une
# condition (en temps réel), pause, accès au capteur de journal de la racine.
# Exécution : serveur hôte ou client du test multijoueur (voir tests/mp/mp_autotest.gd). Headless.
extends Node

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
