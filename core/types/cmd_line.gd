# Rôle : lecture de la ligne de commande (drapeaux et « --clé=valeur »), avant ou après « -- » — ARCHI §3, §4.3.
# Exécution : les deux (Main, Net, outillage de test).
class_name CmdLine
extends RefCounted


## Vrai si le drapeau exact (ex. « --server ») est passé, avant ou après « -- ».
static func has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args() or flag in OS.get_cmdline_args()


## Valeur du premier argument qui commence par prefix (ex. « --port= »), arguments après « -- » d'abord ; "" si absent.
static func value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""
