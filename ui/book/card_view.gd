# Rôle : dessin d'une carte ou d'un emplacement vide, à partir de CardDef seule (numéro de page, nom, rang,
# couleur de catégorie, icône facultative) avec ses badges : touche, quantité / temps / ∞, recharge, « équipée »,
# page menacée. Sert à la barre rapide et au livre complet — ARCHI §9.2.
# Exécution : client. Aucun accès au livre : le propriétaire remplit les champs puis appelle apply().
extends Control

const Style := preload("res://ui/book/card_style.gd")

enum Kind { EMPTY, EMPTY_PAGE, CARD }

const DIMMED_MODULATE := Color(0.55, 0.55, 0.55, 0.45)
const RANK_PILL_BG := Color(Style.DARK, 0.9)

var kind: Kind = Kind.EMPTY
var def: CardDef
var page_number: int = -1        # numéro affiché (carte numérotée ou page vide) ; -1 = aucun
var title: String = ""           # nom affiché ; toujours vide pour une page vide
var key_text: String = ""        # touche (barre rapide, page Favoris)
var corner_text: String = ""     # quantité, temps restant, charges ou ∞
var corner_paused: bool = false  # temps restant figé (torche rangée) : texte grisé précédé d'un signe pause
var dimmed: bool = false         # quantité zéro : grisé, mais conservé
var selected: bool = false
var equipped: bool = false
var warn_page: bool = false      # l'usage ou la fusion de cet exemplaire viderait sa page
var cooldown_ratio: float = 0.0  # 0 = prête ; 1 = recharge complète restante
var cooldown_text: String = ""
var uid: int = -1                # pile représentée (livre complet) ; -1 = aucune
var fav_slot: int = -1           # emplacement Favoris représenté ; -1 = aucun
var show_rank: bool = true       # lettre de rang du bandeau ; cachée dans la barre rapide (illisible sans légende, G2)

var _hover: bool = false


func _ready() -> void:
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	resized.connect(_on_resized)
	_on_resized()


func show_card(card: CardDef) -> void:
	kind = Kind.CARD
	def = card
	title = card.display_name
	page_number = card.number
	_reset_badges()


func show_empty() -> void:
	kind = Kind.EMPTY
	def = null
	title = ""
	page_number = -1
	_reset_badges()


## Page numérotée vide : numéro seul, sans nom (le joueur ne sait pas d'avance ce qu'il cherche).
func show_empty_page(number: int) -> void:
	kind = Kind.EMPTY_PAGE
	def = null
	title = ""
	page_number = number
	_reset_badges()


func apply() -> void:
	modulate = DIMMED_MODULATE if (dimmed and kind == Kind.CARD) else Color.WHITE
	queue_redraw()


func _reset_badges() -> void:
	corner_text = ""
	corner_paused = false
	dimmed = false
	equipped = false
	warn_page = false
	cooldown_ratio = 0.0
	cooldown_text = ""
	uid = -1


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _on_resized() -> void:
	pivot_offset = size * 0.5


# --- Dessin --------------------------------------------------------------------------------------

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := get_theme_default_font()
	var unit := minf(size.x, size.y / 1.22)          # échelle des textes selon la taille de la carte
	match kind:
		Kind.EMPTY:
			_draw_box(r, Style.EMPTY_BG, _frame_color(Style.EMPTY_LINE), 1 if not selected else 3)
		Kind.EMPTY_PAGE:
			_draw_box(r, Style.EMPTY_BG, _frame_color(Style.EMPTY_LINE), 1)
			var fs := int(unit * 0.30)
			_text(font, Vector2(0, size.y * 0.5 + fs * 0.35), "%03d" % page_number, size.x, fs, Style.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		Kind.CARD:
			_draw_card(r, font, unit)
	if key_text != "":
		_draw_key(font, unit)


func _draw_card(r: Rect2, font: Font, unit: float) -> void:
	var cat := Style.category_color(def.category)
	var border := Style.GOLD if selected else cat.darkened(0.15)
	_draw_box(r, Style.CARD_BG, _frame_color(border), 3 if selected else 2)
	# Bandeau de catégorie : numéro de page à gauche, rang à droite.
	var band_h := maxf(12.0, size.y * 0.2)
	draw_rect(Rect2(3, 3, size.x - 6, band_h), cat.darkened(0.2))
	var small := maxi(9, int(unit * 0.2))
	if page_number >= 0:
		var x := 5.0 if key_text == "" else _key_box_width(font, unit) + 1.0     # la touche couvre le coin gauche
		_text(font, Vector2(x, 3 + band_h * 0.5 + small * 0.36), "%03d" % page_number, size.x * 0.6, small, Style.INK, HORIZONTAL_ALIGNMENT_LEFT)
	if show_rank:
		# Pastille sombre : la couleur du rang reste lisible quel que soit le bandeau de catégorie (G2 : « H » clair
		# sur bandeau rouge illisible). Le sens de la lettre est donné en clair dans le détail (« Rang H · commune »).
		var rank := String(def.rank)
		var rw := maxf(small * 1.1, font.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 4.0)
		var pill := Rect2(size.x - 3 - rw, 3, rw, band_h)
		draw_rect(pill, RANK_PILL_BG)
		_text(font, Vector2(pill.position.x, 3 + band_h * 0.5 + small * 0.36), rank, rw, small, Style.rank_color(def.rank), HORIZONTAL_ALIGNMENT_CENTER, false)
	# Centre : icône si fournie, sinon le nom.
	var body := Rect2(4, 4 + band_h, size.x - 8, size.y - band_h - 8 - small)
	if def.icon != null:
		var tex_size := def.icon.get_size()
		var k := minf(body.size.x / tex_size.x, body.size.y / tex_size.y)
		var ts := tex_size * k
		draw_texture_rect(def.icon, Rect2(body.position + (body.size - ts) * 0.5, ts), false)
	else:
		var fs := maxi(9, int(unit * 0.19))
		var lines := mini(3, maxi(1, int(body.size.y / (fs * 1.15))))
		var y := body.position.y + maxf(0.0, (body.size.y - fs * 1.15 * lines) * 0.5) + fs
		draw_multiline_string(font, Vector2(body.position.x, y), title, HORIZONTAL_ALIGNMENT_CENTER, body.size.x, fs, lines, Style.INK)
	# Badges.
	if equipped:
		var bw := maxf(14.0, unit * 0.32)
		var badge := Rect2(4, size.y - small - 7, bw, small + 3)
		draw_rect(badge, Style.GOLD)
		_text(font, Vector2(badge.position.x, badge.end.y - 3), "ÉQ", bw, small - 1, Color(0.12, 0.09, 0.05), HORIZONTAL_ALIGNMENT_CENTER, false)
	if corner_text != "":
		var fs2 := maxi(10, int(unit * 0.24))
		_text(font, Vector2(0, size.y - 5), corner_text, size.x - 6, fs2, Style.MUTED if corner_paused else Style.INK, HORIZONTAL_ALIGNMENT_RIGHT)
		if corner_paused:
			_draw_pause(font, fs2)
	if warn_page:
		var t := maxf(8.0, unit * 0.2)
		var p := Vector2(size.x - 3, 3 + band_h)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(0, t), p - Vector2(t, 0)]), Style.WARN)
	if cooldown_ratio > 0.0:
		var h := size.y * cooldown_ratio
		draw_rect(Rect2(0, size.y - h, size.x, h), Color(0, 0, 0, 0.62))
		if cooldown_text != "":
			var fs3 := maxi(11, int(unit * 0.3))
			_text(font, Vector2(0, size.y * 0.5 + fs3 * 0.36), cooldown_text, size.x, fs3, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


## Signe pause (deux barres) à gauche du temps figé, dessiné sans dépendre d'un glyphe de la police.
func _draw_pause(font: Font, fs: int) -> void:
	var tw := font.get_string_size(corner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs * 0.62
	var bar := maxf(2.0, fs * 0.16)
	var right := size.x - 6 - tw - fs * 0.3
	var top := size.y - 5 - fs * 0.72
	for x: float in [right - bar, right - bar * 2.6]:
		draw_rect(Rect2(x - 1, top - 1, bar + 2, h + 2), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(x, top, bar, h), Style.MUTED)


func _key_font_size(unit: float) -> int:
	return maxi(10, int(unit * 0.22))


func _key_box_width(font: Font, unit: float) -> float:
	var fs := _key_font_size(unit)
	return maxf(fs * 1.3, font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6)


func _draw_key(font: Font, unit: float) -> void:
	var fs := _key_font_size(unit)
	var w := _key_box_width(font, unit)
	var box := Rect2(-3, -3, w, fs + 4)
	draw_rect(box, Color(Style.DARK, 0.92))
	draw_rect(box, Style.GOLD if selected else Style.EMPTY_LINE, false, 1.0)
	_text(font, Vector2(box.position.x, box.end.y - 3), key_text, w, fs, Style.GOLD if selected else Style.INK, HORIZONTAL_ALIGNMENT_CENTER, false)


func _frame_color(base: Color) -> Color:
	return base.lightened(0.25) if _hover else base


func _draw_box(r: Rect2, bg: Color, border: Color, width: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(4)
	if kind == Kind.CARD:
		sb.shadow_color = Style.SHADOW
		sb.shadow_size = 3
	draw_style_box(sb, r)


func _text(font: Font, pos: Vector2, text: String, width: float, font_size: int, color: Color,
		align: HorizontalAlignment, outline: bool = true) -> void:
	if outline:
		draw_string_outline(font, pos, text, align, width, font_size, 3, Color(0, 0, 0, 0.8))
	draw_string(font, pos, text, align, width, font_size, color)
