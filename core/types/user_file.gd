# Rôle : opérations communes sur les fichiers de user:// (mise à l'écart d'un fichier illisible) — ARCHI §4.7, §4.8.
# Exécution : les deux (Save côté serveur, Settings chez chaque instance).
class_name UserFile
extends RefCounted

const BROKEN_SUFFIX := ".broken"


## Renomme path en path + BROKEN_SUFFIX (écrase une copie précédente). Renvoie le code de DirAccess.rename_absolute ;
## les messages (et la suite : verrou, départ à neuf) restent à l'appelant.
static func set_aside_broken(path: String) -> Error:
	var broken := path + BROKEN_SUFFIX
	var abs_broken := ProjectSettings.globalize_path(broken)
	if FileAccess.file_exists(broken):
		DirAccess.remove_absolute(abs_broken)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path), abs_broken)
