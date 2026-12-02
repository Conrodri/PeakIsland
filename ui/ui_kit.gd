# Rôle : petites briques d'interface identiques d'un écran à l'autre (fond assombri qui bloque la souris, marge
# uniforme, conteneur centré plein écran, échelle du HUD, déconnexion sûre d'un signal) — ARCHI §9.
# Exécution : client. Fonctions statiques, aucune règle de jeu.
extends RefCounted

const HUD_REF_HEIGHT := 720.0        # hauteur de référence (1280 × 720) du HUD ; au-delà, il grandit avec la hauteur
const HUD_MAX_SCALE := 2.0


## Fond assombri plein écran qui bloque la souris derrière l'écran ouvert.
static func dim_overlay(color: Color, node_name: String = "") -> ColorRect:
	var o := ColorRect.new()
	if node_name != "":
		o.name = node_name
	o.color = color
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	return o


## Conteneur plein écran qui centre son enfant et laisse passer la souris.
static func full_center() -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Marge de px pixels sur les quatre côtés.
static func margin_all(px: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, px)
	return m


## Échelle du HUD pour une hauteur d'écran h (px) : 1 à 720 p, jusqu'à 2.
static func hud_scale(h: float) -> float:
	return clampf(h / HUD_REF_HEIGHT, 1.0, HUD_MAX_SCALE)


## Déconnecte callable de sig s'il y est connecté.
static func unlink(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)
