# Rôle : palette et textes partagés de l'interface du livre et du HUD (couleur par catégorie et par rang,
# mode d'une carte, textes de coin, durée restante, page menacée) — ARCHI §5.1, §9.2, §9.4.
# Exécution : client. Fonctions statiques, aucune règle de jeu (tout se lit dans CardDef et CardStack).
extends RefCounted

enum Mode { MATERIAL, CONSUMABLE, CHARGES, DURATION, PERMANENT }

const INK := Color(0.95, 0.91, 0.82)
const MUTED := Color(0.68, 0.62, 0.53)
const GOLD := Color(0.90, 0.73, 0.38)
const DANGER := Color(0.95, 0.38, 0.32)
const WARN := Color(1.0, 0.64, 0.22)
const CARD_BG := Color(0.16, 0.125, 0.10)
const EMPTY_BG := Color(0.07, 0.06, 0.05, 0.72)
const EMPTY_LINE := Color(0.50, 0.43, 0.33, 0.55)
const SHADOW := Color(0, 0, 0, 0.55)
## Fond sombre des pastilles et panneaux du HUD ; Color(Style.DARK, alpha) pour l'opacité voulue.
const DARK := Color(0.05, 0.04, 0.03)

const CATEGORY_COLORS := {
	&"combat": Color(0.80, 0.30, 0.25),
	&"tool": Color(0.36, 0.64, 0.44),
	&"equipment": Color(0.38, 0.54, 0.84),
	&"food": Color(0.88, 0.62, 0.26),
	&"material": Color(0.60, 0.54, 0.44),
	&"special": Color(0.66, 0.46, 0.84),
}
const CATEGORY_LABELS := {
	&"combat": "Combat",
	&"tool": "Outil",
	&"equipment": "Équipement",
	&"food": "Nourriture",
	&"material": "Matériau",
	&"special": "Spéciale",
}
const RANK_COLORS := {
	&"H": Color(0.85, 0.83, 0.78),
	&"F": Color(0.55, 0.85, 0.50),
	&"D": Color(0.45, 0.70, 1.0),
	&"B": Color(0.80, 0.55, 1.0),
	&"S": Color(1.0, 0.80, 0.30),
}

const RANK_NAMES := {&"H": "commune", &"F": "peu commune", &"D": "rare", &"B": "épique", &"S": "légendaire"}

static var _warned: Dictionary = {}


static func category_color(category: StringName) -> Color:
	if CATEGORY_COLORS.has(category):
		return CATEGORY_COLORS[category]
	_warn_once("cat:" + String(category), "catégorie de carte inconnue « %s » : couleur « special » utilisée" % category)
	return CATEGORY_COLORS[&"special"]


static func category_label(category: StringName) -> String:
	if CATEGORY_LABELS.has(category):
		return CATEGORY_LABELS[category]
	_warn_once("catl:" + String(category), "catégorie de carte inconnue « %s »" % category)
	return String(category)


## « H · commune » : la lettre de rang (façon Greed Island) suivie de sa rareté en clair (CARDS « Rareté »).
static func rank_label(rank: StringName) -> String:
	if RANK_NAMES.has(rank):
		return "%s · %s" % [rank, RANK_NAMES[rank]]
	_warn_once("rankl:" + String(rank), "rang de carte inconnu « %s »" % rank)
	return String(rank)


static func rank_color(rank: StringName) -> Color:
	if RANK_COLORS.has(rank):
		return RANK_COLORS[rank]
	_warn_once("rank:" + String(rank), "rang de carte inconnu « %s »" % rank)
	return INK


static func mode_of(def: CardDef) -> Mode:
	if def.use_mode == CardDef.UseMode.NONE:
		return Mode.MATERIAL
	if def.lifetime_s > 0.0:
		return Mode.DURATION
	if def.charges == 1:
		return Mode.CONSUMABLE
	if def.charges > 1:
		return Mode.CHARGES
	return Mode.PERMANENT


static func mode_label(def: CardDef) -> String:
	match mode_of(def):
		Mode.MATERIAL:
			return "Matériau"
		Mode.CONSUMABLE:
			return "Consommable"
		Mode.CHARGES:
			return "%d usages par carte" % def.charges
		Mode.DURATION:
			if def.lifetime_while_equipped:
				return "Durée en main : %s" % format_time(def.lifetime_s)
			return "Durée : %s" % format_time(def.lifetime_s)
	return "Définitive"


## « 1:05 », « 12:00 », « 1 h 03 ».
@warning_ignore("integer_division")
static func format_time(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	if s >= 3600:
		return "%d h %02d" % [s / 3600, (s % 3600) / 60]
	return "%d:%02d" % [s / 60, s % 60]


## Secondes restantes d'une carte à durée (décompte en cours ou temps figé) ; -1 si la pile n'expire pas.
static func time_left(stack: CardStack, now: float) -> float:
	if stack == null:
		return -1.0
	return stack.time_left(now)


## Vrai si le temps restant affiché est figé (torche rangée : il ne s'écoule qu'en main) — badge grisé, pause.
static func time_paused(def: CardDef, stack: CardStack) -> bool:
	return mode_of(def) == Mode.DURATION and stack != null and stack.is_paused()


## Texte du coin d'un favori : quantité (consommable), temps restant (durée), charges, ∞ (définitive).
static func quick_corner_text(def: CardDef, stack: CardStack, quantity: int, now: float) -> String:
	match mode_of(def):
		Mode.MATERIAL, Mode.CONSUMABLE:
			return "×%d" % quantity
		Mode.DURATION:
			var left := time_left(stack, now)
			return format_time(left) if left >= 0.0 else ""
		Mode.CHARGES:
			return "%d/%d" % [stack.charges_left, def.charges] if stack != null else "0/%d" % def.charges
	return "∞"


## Texte du coin d'une pile du livre complet : nombre d'exemplaires, temps restant ou charges.
static func stack_corner_text(def: CardDef, stack: CardStack, now: float) -> String:
	match mode_of(def):
		Mode.DURATION:
			var left := time_left(stack, now)
			return format_time(left) if left >= 0.0 else ""
		Mode.CHARGES:
			return "%d/%d" % [stack.charges_left, def.charges]
	return "×%d" % stack.count if stack.count > 1 else ""


## Vrai si un usage (consommable, dernière charge) ou une fusion (matériau) de cette carte viderait sa page
## numérotée : il n'en reste qu'un exemplaire (§9.3, règle 4).
static func use_empties_page(def: CardDef, stack: CardStack, quantity: int) -> bool:
	if def.number < 0 or quantity != 1:
		return false
	match mode_of(def):
		Mode.MATERIAL, Mode.CONSUMABLE:
			return true
		Mode.CHARGES:
			return stack != null and stack.charges_left <= 1
	return false


## Texte de la touche de l'emplacement favori slot (0 à 8) ; sans touche connue (Settings vide, action déliée), le
## numéro de l'emplacement.
static func slot_key_text(slot: int) -> String:
	var text: String = Settings.get_binding_text(StringName("card_slot_%d" % (slot + 1)))
	return text if text != "" else str(slot + 1)


static func _warn_once(key: String, text: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("Interface du livre : " + text)
