# Rôle : réglages du poste, touches remappables (autoload Settings) — ARCHI §4.8, §8.1.
# Exécution : CLIENT uniquement ; fichier user://settings.cfg (ConfigFile), dossier remplaçable pour les tests.
extends Node

signal bindings_changed

const SECTION := "bindings"
const _MODIFIER_KEYS: Array[int] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

## Dans l'ordre d'affichage. ui_cancel (Échap) n'en fait pas partie : Échap sert à annuler une capture.
const _ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"interact",
	&"book_toggle", &"book_browse", &"attack", &"card_use", &"card_next", &"card_prev",
	&"card_slot_1", &"card_slot_2", &"card_slot_3", &"card_slot_4", &"card_slot_5",
	&"card_slot_6", &"card_slot_7", &"card_slot_8", &"card_slot_9",
	&"target_next", &"target_prev", &"target_pick",
	&"map_toggle",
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
	&"map_toggle": "Ouvrir / fermer la carte",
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


func _ready() -> void:
	load_settings()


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


## Recharge les valeurs de project.godot, réécrit le fichier.
func reset_defaults() -> void:
	_restore_defaults()
	_save()
	bindings_changed.emit()


## Relit settings_path et applique à InputMap. Fichier absent : valeurs du projet. Illisible : erreur, défauts, réécrit.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(settings_path)
	if err == ERR_FILE_NOT_FOUND:
		return
	if err != OK:
		push_error("Settings : fichier illisible « %s » (erreur %d) — valeurs par défaut, fichier copié en .broken puis réécrit" % [settings_path, err])
		_set_aside_broken()
		reset_defaults()
		return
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


## Met le fichier de réglages illisible de côté (« .broken », écrase une copie précédente) avant qu'il soit réécrit.
func _set_aside_broken() -> void:
	var broken := settings_path + ".broken"
	var from_abs := ProjectSettings.globalize_path(settings_path)
	var to_abs := ProjectSettings.globalize_path(broken)
	if FileAccess.file_exists(broken):
		DirAccess.remove_absolute(to_abs)
	var err := DirAccess.rename_absolute(from_abs, to_abs)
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
