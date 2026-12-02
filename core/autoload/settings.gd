# Rôle : réglages du poste (autoload Settings) — touches remappables, graphismes, son, contrôles — ARCHI §4.8, §8.1.
# Exécution : CLIENT ; fichier user://settings.cfg (ConfigFile), chemin remplaçable pour les tests. Seul propriétaire
# des réglages : il valide, enregistre et applique ce qui est global (fenêtre, images/s, rendu de la fenêtre, atlas
# d'ombres, échelle de l'interface, bus audio) ; les réglages d'un nœud du jeu (ombres et SSAO du soleil et de
# l'environnement, distance de vue, caméra, compteur d'images/s) sont lus par ce nœud (get_value + value_changed).
# Sans affichage (serveur dédié, tests), la fenêtre et la synchronisation verticale ne sont pas touchées.
# Serveur dédié (--server) : valeurs par défaut, fichier jamais lu ni écrit (ce sont les réglages du joueur du poste),
# ni images/s ni fenêtre touchées. Ligne de commande du moteur (--max-fps, --resolution, --position, -f/-m/-w) :
# respectée au premier chargement (un changement fait ensuite dans le menu s'applique). Lanceur de tests : chemin
# temporaire et défauts rechargés avant les tests (use_defaults).
extends Node

signal bindings_changed
## Un réglage (graphismes, son, contrôles) vient de changer : valeur déjà validée, enregistrée et appliquée.
signal value_changed(key: StringName, value: Variant)

const SECTION := "bindings"

## Sections des réglages, dans l'ordre d'affichage, avec leur titre.
const SECTIONS: Array[StringName] = [&"video", &"audio", &"controls"]
const SECTION_TITLES: Dictionary = {&"video": "Graphismes", &"audio": "Son", &"controls": "Contrôles"}

## Bus audio (default_bus_layout.tres) piloté par chaque réglage de volume.
const VOLUME_BUSES: Dictionary = {
	&"master_volume": &"Master", &"music_volume": &"Music", &"effects_volume": &"Effects",
	&"ambience_volume": &"Ambience",
}

## Atlas d'ombres directionnelles et filtre doux par niveau d'ombres (0 = désactivées : World coupe l'ombre du soleil).
const SHADOW_ATLAS: Array[int] = [1024, 1024, 2048, 4096]
const SHADOW_FILTER: Array[int] = [
	RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
]

const QUALITY_PRESET_LABELS: Array[String] = ["Bas", "Moyen", "Haut", "Ultra"]
## Préréglages de qualité posés par apply_quality_preset. « Haut » = valeurs par défaut.
const QUALITY_PRESETS: Array[Dictionary] = [
	{&"render_scale": 0.75, &"antialiasing": 0, &"shadows": 1, &"ssao": false, &"view_distance": 3},
	{&"render_scale": 0.9, &"antialiasing": 1, &"shadows": 2, &"ssao": false, &"view_distance": 4},
	{&"render_scale": 1.0, &"antialiasing": 1, &"shadows": 3, &"ssao": false, &"view_distance": 4},
	{&"render_scale": 1.0, &"antialiasing": 3, &"shadows": 3, &"ssao": true, &"view_distance": 6},
]

## Réglages, dans l'ordre d'affichage. Trois formes : « choices » (liste de [valeur, libellé]), « min »/« max »/« step »
## (curseur ; « percent » : affiché en %), ou booléen (défaut bool : case à cocher). « hint » : infobulle facultative.
const _SPECS: Dictionary = {
	# --- Graphismes ---
	&"window_mode": {"section": &"video", "label": "Mode d'affichage", "default": 0,
		"choices": [[0, "Fenêtré"], [1, "Plein écran fenêtré"], [2, "Plein écran exclusif"]]},
	&"resolution": {"section": &"video", "label": "Taille de la fenêtre", "default": Vector2i(1280, 720),
		"hint": "Mode fenêtré seulement. En plein écran, baisser plutôt la résolution de rendu.",
		"choices": [[Vector2i(1280, 720), "1280 × 720"], [Vector2i(1600, 900), "1600 × 900"],
			[Vector2i(1920, 1080), "1920 × 1080"], [Vector2i(2560, 1440), "2560 × 1440"]]},
	&"vsync": {"section": &"video", "label": "Synchronisation verticale", "default": 1,
		"choices": [[0, "Désactivée"], [1, "Activée"], [2, "Adaptative"]]},
	&"max_fps": {"section": &"video", "label": "Images par seconde max.", "default": 0,
		"choices": [[30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"], [240, "240"], [0, "Illimité"]]},
	&"render_scale": {"section": &"video", "label": "Résolution de rendu", "default": 1.0,
		"min": 0.5, "max": 1.0, "step": 0.05, "percent": true,
		"hint": "Rendu 3D à une résolution réduite puis agrandi (FSR) : bien plus fluide, un peu moins net."},
	&"antialiasing": {"section": &"video", "label": "Anticrénelage", "default": 1,
		"choices": [[0, "Aucun"], [1, "FXAA"], [2, "MSAA 2×"], [3, "MSAA 4×"], [4, "TAA"]]},
	&"shadows": {"section": &"video", "label": "Ombres", "default": 3,
		"choices": [[0, "Désactivées"], [1, "Basses"], [2, "Moyennes"], [3, "Hautes"]]},
	&"ssao": {"section": &"video", "label": "Occlusion ambiante (SSAO)", "default": false},
	&"view_distance": {"section": &"video", "label": "Distance de vue", "default": 4,
		"choices": [[3, "Courte"], [4, "Moyenne"], [5, "Longue"], [6, "Très longue"]]},
	&"fov": {"section": &"video", "label": "Champ de vision", "default": 70.0, "min": 55.0, "max": 100.0, "step": 1.0, "unit": "°"},
	&"ui_scale": {"section": &"video", "label": "Taille de l'interface", "default": 1.0,
		"min": 0.75, "max": 1.5, "step": 0.05, "percent": true},
	&"show_fps": {"section": &"video", "label": "Afficher les images par seconde", "default": false},
	# --- Son ---
	&"master_volume": {"section": &"audio", "label": "Volume général", "default": 1.0,
		"min": 0.0, "max": 1.0, "step": 0.05, "percent": true},
	&"music_volume": {"section": &"audio", "label": "Musique", "default": 0.7,
		"min": 0.0, "max": 1.0, "step": 0.05, "percent": true},
	&"effects_volume": {"section": &"audio", "label": "Effets", "default": 1.0,
		"min": 0.0, "max": 1.0, "step": 0.05, "percent": true},
	&"ambience_volume": {"section": &"audio", "label": "Ambiance", "default": 1.0,
		"min": 0.0, "max": 1.0, "step": 0.05, "percent": true},
	&"mute_unfocused": {"section": &"audio", "label": "Couper le son hors de la fenêtre", "default": false},
	# --- Contrôles ---
	&"mouse_sensitivity": {"section": &"controls", "label": "Sensibilité de la souris", "default": 1.0,
		"min": 0.2, "max": 3.0, "step": 0.05, "percent": true},
	&"invert_y": {"section": &"controls", "label": "Inverser l'axe vertical", "default": false},
}
const _MODIFIER_KEYS: Array[int] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

## Dans l'ordre d'affichage. ui_cancel (Échap) n'en fait pas partie : Échap sert à annuler une capture.
const _ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"interact",
	&"book_toggle", &"book_browse", &"attack", &"card_use", &"card_next", &"card_prev",
	&"card_slot_1", &"card_slot_2", &"card_slot_3", &"card_slot_4", &"card_slot_5",
	&"card_slot_6", &"card_slot_7", &"card_slot_8", &"card_slot_9",
	&"target_next", &"target_prev", &"target_pick",
	&"map_toggle", &"quest_log_toggle",
]

const _LABELS: Dictionary = {
	&"move_forward": "Avancer", &"move_back": "Reculer", &"move_left": "Aller à gauche",
	&"move_right": "Aller à droite", &"jump": "Sauter", &"sprint": "Courir", &"interact": "Interagir",
	&"book_toggle": "Ouvrir / fermer le livre", &"book_browse": "Feuilleter le livre",
	&"attack": "Attaquer", &"card_use": "Relancer la carte", &"card_next": "Emplacement suivant",
	&"card_prev": "Emplacement précédent",
	&"card_slot_1": "Carte 1", &"card_slot_2": "Carte 2", &"card_slot_3": "Carte 3",
	&"card_slot_4": "Carte 4", &"card_slot_5": "Carte 5", &"card_slot_6": "Carte 6",
	&"card_slot_7": "Carte 7", &"card_slot_8": "Carte 8", &"card_slot_9": "Carte 9",
	&"target_next": "Cible suivante", &"target_prev": "Cible précédente", &"target_pick": "Cibler sous le viseur",
	&"map_toggle": "Ouvrir / fermer la carte", &"quest_log_toggle": "Ouvrir / fermer le journal des quêtes",
}

## Libellés de touches spéciales (le reste vient d'OS.get_keycode_string).
const _KEY_NAMES: Dictionary = {
	KEY_TAB: "Tab", KEY_SPACE: "Espace", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_META: "Méta",
	KEY_ENTER: "Entrée", KEY_KP_ENTER: "Entrée (pavé)", KEY_BACKSPACE: "Retour arrière", KEY_ESCAPE: "Échap",
	KEY_UP: "Haut", KEY_DOWN: "Bas", KEY_LEFT: "Gauche", KEY_RIGHT: "Droite", KEY_DELETE: "Suppr",
	KEY_INSERT: "Inser", KEY_HOME: "Début", KEY_END: "Fin", KEY_PAGEUP: "Page haut", KEY_PAGEDOWN: "Page bas",
	KEY_CAPSLOCK: "Verr. Maj",
}

## Deux actions de modes différents (livre fermé / ouvert) qui peuvent partager une touche par défaut.
const _EXEMPT_PAIRS: Array = [[&"attack", &"card_use"]]

## Jeton de touche dans un texte affiché (dialogues) : {key:<action d'InputMap>} → libellé de la touche réelle.
const KEY_TOKEN_PATTERN := "\\{key:([A-Za-z0-9_]+)\\}"

## Fichier des réglages ; les tests le remplacent par un chemin temporaire.
var settings_path: String = "user://settings.cfg"

var _key_token_re: RegEx
var _values: Dictionary = {}        # clé → valeur validée (toutes les clés de _SPECS)
var _focused: bool = true
var _applied_once: bool = false     # premier chargement : tous les réglages globaux sont appliqués
var _dedicated: bool = false        # serveur dédié : défauts, sans fichier, ni images/s ni fenêtre
## Imposés par la ligne de commande du moteur, non écrasés au premier chargement (voir _read_cmdline_overrides).
var _cli_max_fps: bool = false
var _cli_window: bool = false       # --resolution ou -f/-m/-w : mode et taille de la fenêtre gardés
var _cli_position: bool = false     # --position : la fenêtre n'est pas recentrée


func _ready() -> void:
	_dedicated = CmdLine.has_flag("--server")
	_read_cmdline_overrides()
	_reset_values_to_defaults()
	load_settings()


## Réglages imposés par la ligne de commande du moteur. Godot retire ses propres arguments d'OS.get_cmdline_args : ils
## se lisent dans l'état du moteur avant le premier chargement, quand il diffère de project.godot (images/s max., mode
## et taille de la fenêtre, position hors du centrage de départ).
func _read_cmdline_overrides() -> void:
	_cli_max_fps = Engine.max_fps != int(ProjectSettings.get_setting("application/run/max_fps", 0))
	if not _has_window():
		return
	var mode := int(ProjectSettings.get_setting("display/window/size/mode", DisplayServer.WINDOW_MODE_WINDOWED))
	var size := _project_window_size()
	_cli_window = DisplayServer.window_get_mode() != mode or DisplayServer.window_get_size() != size
	var expected := _project_window_position(size)
	_cli_position = expected != Vector2i(-1, -1) and DisplayServer.window_get_position() != expected


## Taille de fenêtre de project.godot (surcharge de taille de fenêtre, sinon taille du viewport).
static func _project_window_size() -> Vector2i:
	var w := int(ProjectSettings.get_setting("display/window/size/window_width_override", 0))
	var h := int(ProjectSettings.get_setting("display/window/size/window_height_override", 0))
	if w <= 0 or h <= 0:
		w = int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152))
		h = int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	return Vector2i(w, h)


## Position de départ de project.godot pour une fenêtre de taille size : position absolue, ou centrée sur l'écran de
## la fenêtre ; (-1, -1) si elle n'est pas prévisible (centrage sur l'écran de la souris ou du clavier).
static func _project_window_position(size: Vector2i) -> Vector2i:
	var kind := int(ProjectSettings.get_setting("display/window/size/initial_position_type", 1))
	if kind == 0:
		return ProjectSettings.get_setting("display/window/size/initial_position", Vector2i.ZERO)
	if kind > 2:
		return Vector2i(-1, -1)
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	return usable.position + (usable.size - size) / 2


## Lanceur de tests : réglages et touches remis aux valeurs par défaut sans lire ni écrire de fichier (appliqués,
## value_changed pour ce qui change), lus ensuite dans path (chemin temporaire, effacé par l'appelant).
func use_defaults(path: String) -> void:
	settings_path = path
	_restore_defaults()
	_load_values(ConfigFile.new())
	bindings_changed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		if not _values.is_empty():
			_apply(&"master_volume")


# --- Réglages (graphismes, son, contrôles) ------------------------------------------------------

## Clés d'une section (&"video", &"audio", &"controls"), dans l'ordre d'affichage.
func get_option_keys(section: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for key: StringName in _SPECS:
		if _SPECS[key]["section"] == section:
			out.append(key)
	return out


## Description d'un réglage (voir _SPECS) ; vide, avec erreur, si la clé est inconnue.
func get_option_spec(key: StringName) -> Dictionary:
	if not _SPECS.has(key):
		push_error("Settings.get_option_spec : réglage inconnu « %s »" % key)
		return {}
	return _SPECS[key]


## Valeur courante (validée) ; null, avec erreur, si la clé est inconnue.
func get_value(key: StringName) -> Variant:
	if not _SPECS.has(key):
		push_error("Settings.get_value : réglage inconnu « %s »" % key)
		return null
	return _values[key]


## Valide (bornes, pas, choix permis), applique, enregistre et émet value_changed si la valeur change.
func set_value(key: StringName, value: Variant) -> void:
	if not _SPECS.has(key):
		push_error("Settings.set_value : réglage inconnu « %s »" % key)
		return
	if _set_silently(key, value):
		_save()


## Pose les valeurs d'un préréglage de qualité (0 = Bas … 3 = Ultra) ; un seul enregistrement.
func apply_quality_preset(level: int) -> void:
	if level < 0 or level >= QUALITY_PRESETS.size():
		push_error("Settings.apply_quality_preset : niveau invalide %d" % level)
		return
	var changed := false
	var preset: Dictionary = QUALITY_PRESETS[level]
	for key: StringName in preset:
		changed = _set_silently(key, preset[key]) or changed
	if changed:
		_save()


## Remet une section (SECTIONS) aux valeurs par défaut ; un seul enregistrement.
func reset_section(section: StringName) -> void:
	if not SECTIONS.has(section):
		push_error("Settings.reset_section : section inconnue « %s »" % section)
		return
	var changed := false
	for key in get_option_keys(section):
		changed = _set_silently(key, _SPECS[key]["default"]) or changed
	if changed:
		_save()


## Valeur validée pour key, ou null si value est inutilisable (type ou choix inconnu). Curseur : arrondi au pas, borné.
func _validate(key: StringName, value: Variant) -> Variant:
	var spec: Dictionary = _SPECS[key]
	if spec.has("choices"):
		for choice: Array in spec["choices"]:
			if typeof(choice[0]) == typeof(value) and choice[0] == value:
				return value
		return null
	if spec.has("min"):
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return null
		if not is_finite(float(value)):
			return null
		var lo: float = spec["min"]
		var step: float = spec["step"]
		# Arrondi à 4 décimales : 0.0 + snappedf(0.7, 0.05) donne 0.7000000000000001, ≠ du défaut 0.7.
		var snapped_v: float = roundf((lo + snappedf(float(value) - lo, step)) * 10000.0) / 10000.0
		return clampf(snapped_v, lo, spec["max"])
	return value if typeof(value) == TYPE_BOOL else null


## Valide, applique et émet value_changed, sans enregistrer ; vrai si la valeur a changé.
func _set_silently(key: StringName, value: Variant) -> bool:
	var v: Variant = _validate(key, value)
	if v == null:
		push_error("Settings : valeur refusée pour « %s » (%s)" % [key, value])
		return false
	if _same_value(_values.get(key), v):
		return false
	_values[key] = v
	_apply(key)
	value_changed.emit(key, v)
	return true


## Égalité de deux valeurs de réglage (type identique ; flottants à l'epsilon près).
func _same_value(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if typeof(a) == TYPE_FLOAT:
		return is_equal_approx(a, b)
	return a == b


func _reset_values_to_defaults() -> void:
	for key: StringName in _SPECS:
		_values[key] = _SPECS[key]["default"]


## Applique un réglage global. Ceux qu'un nœud du jeu lit lui-même (ombres du soleil, SSAO, distance de vue, champ
## de vision, compteur d'images/s, souris) n'ont rien à faire ici : ce nœud écoute value_changed. Serveur dédié :
## ni images/s ni fenêtre.
func _apply(key: StringName) -> void:
	if _dedicated and key in [&"window_mode", &"resolution", &"vsync", &"max_fps"]:
		return
	var v: Variant = _values[key]
	var root := get_tree().root if is_inside_tree() else null
	match key:
		&"window_mode", &"resolution":
			_apply_window()
		&"vsync":
			if _has_window():
				DisplayServer.window_set_vsync_mode([DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED,
					DisplayServer.VSYNC_ADAPTIVE][v])
		&"max_fps":
			Engine.max_fps = v
		&"render_scale":
			if root != null:
				root.scaling_3d_scale = v
				root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if v < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
		&"antialiasing":
			if root != null:
				root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if v == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
				root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X,
					Viewport.MSAA_DISABLED][v]
				root.use_taa = v == 4
		&"shadows":
			RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[v], true)
			RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[v])
		&"ui_scale":
			if root != null:
				root.content_scale_factor = v
		&"master_volume", &"music_volume", &"effects_volume", &"ambience_volume":
			var bus := AudioServer.get_bus_index(VOLUME_BUSES[key])
			if bus < 0:
				push_error("Settings : bus audio « %s » absent (default_bus_layout.tres)" % VOLUME_BUSES[key])
				return
			AudioServer.set_bus_volume_db(bus, linear_to_db(v) if v > 0.0 else -80.0)
			AudioServer.set_bus_mute(bus, v <= 0.0 or (key == &"master_volume" and _muted_by_focus()))
		&"mute_unfocused":
			_apply(&"master_volume")


## Vrai si la ligne de commande du moteur impose ce réglage au lancement (voir _read_cmdline_overrides).
func _set_by_cmdline(key: StringName) -> bool:
	match key:
		&"max_fps":
			return _cli_max_fps
		&"window_mode", &"resolution":
			return _cli_window
	return false


func _muted_by_focus() -> bool:
	return bool(_values.get(&"mute_unfocused", false)) and not _focused


func _has_window() -> bool:
	return DisplayServer.get_name() != "headless"


## Mode de fenêtre ; en fenêtré, taille choisie (jamais plus grande que l'écran), centrée (sauf --position).
func _apply_window() -> void:
	if not _has_window():
		return
	var target: DisplayServer.WindowMode = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][_values[&"window_mode"]]
	if DisplayServer.window_get_mode() != target:
		DisplayServer.window_set_mode(target)
	if target != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size: Vector2i = (_values[&"resolution"] as Vector2i).min(usable.size)
	if DisplayServer.window_get_size() != size:
		DisplayServer.window_set_size(size)
		if not _cli_position:
			DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


## Dans l'ordre d'affichage.
func get_remappable_actions() -> Array[StringName]:
	return _ACTIONS.duplicate()


## Libellé français.
func get_action_label(action: StringName) -> String:
	if not _LABELS.has(action):
		push_warning("Settings.get_action_label : action inconnue « %s »" % action)
		return String(action)
	return _LABELS[action]


## « Clic droit », « Tab », « Maj+Tab »…
func get_binding_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		push_warning("Settings.get_binding_text : action absente de l'InputMap « %s »" % action)
		return ""
	var parts: Array[String] = []
	for ev: InputEvent in InputMap.action_get_events(action):
		var text := event_text(ev)
		if text != "":
			parts.append(text)
	return " / ".join(parts) if not parts.is_empty() else "—"


## Remplace chaque jeton {key:<action>} par la touche actuelle de l'action (get_binding_text : disposition réelle du
## clavier, réassignations comprises). Action inconnue : avertissement, le jeton est remplacé par « [action] ».
func format_keys(text: String) -> String:
	if not text.contains("{key:"):
		return text
	var out := ""
	var from := 0
	for m: RegExMatch in _token_re().search_all(text):
		var action := StringName(m.get_string(1))
		out += text.substr(from, m.get_start() - from)
		if InputMap.has_action(action):
			out += get_binding_text(action)
		else:
			push_warning("Settings.format_keys : action inconnue « %s » dans un jeton de touche" % action)
			out += "[%s]" % action
		from = m.get_end()
	return out + text.substr(from)


## Actions désignées par les jetons {key:<action>} d'un texte, dans l'ordre (sert à la validation des données).
func key_token_actions(text: String) -> Array[StringName]:
	var out: Array[StringName] = []
	if not text.contains("{key:"):
		return out
	for m: RegExMatch in _token_re().search_all(text):
		out.append(StringName(m.get_string(1)))
	return out


func _token_re() -> RegEx:
	if _key_token_re == null:
		_key_token_re = RegEx.create_from_string(KEY_TOKEN_PATTERN)
	return _key_token_re


## Remplace la touche, échange avec l'action qui la portait, applique à InputMap, sauvegarde.
func rebind(action: StringName, event: InputEvent) -> void:
	if not _ACTIONS.has(action):
		push_error("Settings.rebind : action non remappable « %s »" % action)
		return
	var norm := _normalize(event)
	if norm == null:
		push_error("Settings.rebind : événement non géré (%s) pour « %s »" % [event, action])
		return
	var old_events := InputMap.action_get_events(action)
	var old_first: InputEvent = old_events[0] if not old_events.is_empty() else null
	for other in _ACTIONS:
		if other == action or _is_exempt(action, other):
			continue
		var evs := InputMap.action_get_events(other)
		var changed := false
		for i in evs.size():
			if _same_binding(evs[i], norm):
				if old_first != null:
					evs[i] = old_first.duplicate()
				else:
					evs.remove_at(i)
				changed = true
				break
		if changed:
			_apply_events(other, evs)
	_apply_events(action, [norm])
	_save()
	bindings_changed.emit()


## Touches : recharge les valeurs de project.godot, réécrit le fichier (les autres réglages : reset_section).
func reset_defaults() -> void:
	_restore_defaults()
	_save()
	bindings_changed.emit()


## Relit settings_path : touches (appliquées à InputMap) et réglages (validés, appliqués). Fichier absent : touches
## gardées, réglages par défaut. Illisible : erreur, défauts, fichier mis de côté puis réécrit. Réglage invalide :
## avertissement, valeur par défaut. Serveur dédié : valeurs par défaut, fichier non lu.
func load_settings() -> void:
	if _dedicated:
		_load_values(ConfigFile.new())
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(settings_path)
	if err == ERR_FILE_NOT_FOUND:
		_load_values(ConfigFile.new())
		return
	if err != OK:
		push_error("Settings : fichier illisible « %s » (erreur %d) — valeurs par défaut, fichier copié en .broken puis réécrit" % [settings_path, err])
		_set_aside_broken()
		_load_values(ConfigFile.new())
		reset_defaults()
		return
	_load_values(cfg)
	if not cfg.has_section(SECTION):
		push_warning("Settings : section [%s] absente de %s, valeurs par défaut gardées" % [SECTION, settings_path])
		return
	for key in cfg.get_section_keys(SECTION):
		var action := StringName(key)
		if not _ACTIONS.has(action):
			push_warning("Settings : action inconnue « %s » dans %s, ignorée" % [key, settings_path])
			continue
		var events := _parse_events(cfg.get_value(SECTION, key))
		if events.is_empty():
			push_error("Settings : touche invalide pour « %s » dans %s, valeur par défaut gardée" % [key, settings_path])
			continue
		_apply_events(action, events)
	bindings_changed.emit()


## Réglages de cfg (clé absente : défaut ; invalide : avertissement, défaut). Applique tout au premier chargement
## (sauf ce que la ligne de commande impose), ensuite seulement ce qui change (avec value_changed).
func _load_values(cfg: ConfigFile) -> void:
	var first := not _applied_once
	_applied_once = true
	# Toutes les valeurs d'abord, puis les applications : un réglage peut en lire un autre
	# (window_mode s'applique avec resolution).
	var changed_keys: Array[StringName] = []
	for key: StringName in _SPECS:
		var section := String(_SPECS[key]["section"])
		var v: Variant = _SPECS[key]["default"]
		if cfg.has_section_key(section, String(key)):
			var raw: Variant = cfg.get_value(section, String(key))
			var checked: Variant = _validate(key, raw)
			if checked == null:
				push_warning("Settings : valeur invalide pour « %s » dans %s (%s), valeur par défaut gardée" % [key, settings_path, raw])
			else:
				v = checked
		if not _same_value(_values.get(key), v):
			changed_keys.append(key)
		_values[key] = v
	for key: StringName in _SPECS:
		var changed := key in changed_keys
		if (first or changed) and not (first and _set_by_cmdline(key)):
			_apply(key)
		if changed:
			value_changed.emit(key, _values[key])


## Met le fichier de réglages illisible de côté (« .broken », écrase une copie précédente) avant qu'il soit réécrit.
func _set_aside_broken() -> void:
	var err := UserFile.set_aside_broken(settings_path)
	if err != OK:
		push_error("Settings : impossible de renommer « %s » en .broken (erreur %d)" % [settings_path, err])


## Nom de la touche selon la disposition réelle du clavier (AZERTY : la touche physique W s'affiche « Z »). Les
## raccourcis restent physiques ; seul le libellé suit la disposition. Headless : pas de clavier, disposition QWERTY.
func _key_name(k: InputEventKey) -> String:
	var shown: int = int(k.physical_keycode)
	if shown == KEY_NONE:
		shown = int(k.keycode)
	elif DisplayServer.get_name() != "headless":
		var label: int = int(DisplayServer.keyboard_get_label_from_physical(k.physical_keycode))
		if label != KEY_NONE:
			shown = label & KEY_CODE_MASK
	return _KEY_NAMES[shown] if _KEY_NAMES.has(shown) else OS.get_keycode_string(shown as Key)


## Texte lisible d'un événement : « Clic droit », « Maj+Tab », « Molette haut ».
func event_text(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		var b := ev as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_LEFT: return "Clic gauche"
			MOUSE_BUTTON_RIGHT: return "Clic droit"
			MOUSE_BUTTON_MIDDLE: return "Clic molette"
			MOUSE_BUTTON_WHEEL_UP: return "Molette haut"
			MOUSE_BUTTON_WHEEL_DOWN: return "Molette bas"
			MOUSE_BUTTON_WHEEL_LEFT: return "Molette gauche"
			MOUSE_BUTTON_WHEEL_RIGHT: return "Molette droite"
			_: return "Bouton %d" % b.button_index
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var key_name := _key_name(k)
		var prefix := ""
		if k.ctrl_pressed:
			prefix += "Ctrl+"
		if k.alt_pressed:
			prefix += "Alt+"
		if k.shift_pressed:
			prefix += "Maj+"
		if k.meta_pressed:
			prefix += "Méta+"
		return prefix + key_name
	return ""


# --- Interne -------------------------------------------------------------------------------------

func _is_exempt(a: StringName, b: StringName) -> bool:
	for pair: Array in _EXEMPT_PAIRS:
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return true
	return false


func _apply_events(action: StringName, events: Array) -> void:
	if not InputMap.has_action(action):
		push_error("Settings : action absente de l'InputMap « %s »" % action)
		return
	InputMap.action_erase_events(action)
	for ev: InputEvent in events:
		InputMap.action_add_event(action, ev)


func _restore_defaults() -> void:
	for action in _ACTIONS:
		var setting := "input/%s" % action
		if not ProjectSettings.has_setting(setting):
			push_error("Settings : valeur par défaut introuvable pour « %s » dans project.godot" % action)
			continue
		var d: Dictionary = ProjectSettings.get_setting(setting)
		var events: Array = d.get("events", [])
		_apply_events(action, events.map(func(e: InputEvent) -> InputEvent: return e.duplicate()))


func _save() -> void:
	if _dedicated:
		return   # jamais les réglages du joueur du poste
	var cfg := ConfigFile.new()
	for action in _ACTIONS:
		if not InputMap.has_action(action):
			continue
		var list: Array = []
		for ev: InputEvent in InputMap.action_get_events(action):
			var d := _serialize(ev)
			if not d.is_empty():
				list.append(d)
		cfg.set_value(SECTION, String(action), list)
	for key: StringName in _SPECS:
		cfg.set_value(String(_SPECS[key]["section"]), String(key), _values[key])
	var err := cfg.save(settings_path)
	if err != OK:
		push_error("Settings : écriture impossible de « %s » (erreur %d)" % [settings_path, err])


func _serialize(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return {"t": "key", "code": int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode),
			"shift": k.shift_pressed, "ctrl": k.ctrl_pressed, "alt": k.alt_pressed, "meta": k.meta_pressed}
	if ev is InputEventMouseButton:
		return {"t": "mouse", "button": int((ev as InputEventMouseButton).button_index)}
	return {}


func _parse_events(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item: Variant in value:
		if typeof(item) != TYPE_DICTIONARY:
			return []
		var d: Dictionary = item
		if d.get("t") == "key" and typeof(d.get("code")) == TYPE_INT:
			var k := InputEventKey.new()
			k.physical_keycode = int(d["code"]) as Key
			k.shift_pressed = bool(d.get("shift", false))
			k.ctrl_pressed = bool(d.get("ctrl", false))
			k.alt_pressed = bool(d.get("alt", false))
			k.meta_pressed = bool(d.get("meta", false))
			out.append(k)
		elif d.get("t") == "mouse" and typeof(d.get("button")) == TYPE_INT:
			var m := InputEventMouseButton.new()
			m.button_index = int(d["button"]) as MouseButton
			out.append(m)
		else:
			return []
	return out


## Copie propre (touche physique, modifieurs) ; null si l'événement n'est ni clavier ni bouton de souris.
func _normalize(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var src := event as InputEventKey
		var k := InputEventKey.new()
		k.physical_keycode = src.physical_keycode if src.physical_keycode != KEY_NONE else src.keycode
		if k.physical_keycode == KEY_NONE:
			return null
		if not _MODIFIER_KEYS.has(int(k.physical_keycode)):
			k.shift_pressed = src.shift_pressed
			k.ctrl_pressed = src.ctrl_pressed
			k.alt_pressed = src.alt_pressed
			k.meta_pressed = src.meta_pressed
		return k
	if event is InputEventMouseButton:
		var m := InputEventMouseButton.new()
		m.button_index = (event as InputEventMouseButton).button_index
		return m
	return null


func _same_binding(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		var ka := a as InputEventKey
		var kb := b as InputEventKey
		var ca: int = int(ka.physical_keycode) if ka.physical_keycode != KEY_NONE else int(ka.keycode)
		var cb: int = int(kb.physical_keycode) if kb.physical_keycode != KEY_NONE else int(kb.keycode)
		return ca == cb and ka.shift_pressed == kb.shift_pressed and ka.ctrl_pressed == kb.ctrl_pressed \
			and ka.alt_pressed == kb.alt_pressed and ka.meta_pressed == kb.meta_pressed
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false
