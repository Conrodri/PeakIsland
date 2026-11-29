# Rôle : cartes d'essai construites en code pour les tests d'interface (enregistrées dans la surcouche de Db).
# Exécution : lanceur de tests headless. Db.clear_test_defs() est appelé par le lanceur après chaque test.
extends RefCounted


static func card(id: StringName, display_name: String, category: StringName, use_mode: CardDef.UseMode,
		charges: int = 0, number: int = -1, lifetime_s: float = 0.0) -> CardDef:
	var c := CardDef.new()
	c.id = id
	c.display_name = display_name
	c.description = "Description de %s.\nDeuxième ligne." % display_name
	c.category = category
	c.use_mode = use_mode
	c.charges = charges
	c.number = number
	c.lifetime_s = lifetime_s
	c.stack_max = 20 if charges == 1 else 1
	c.cooldown_s = 2.0
	Db.register_test_def(c)
	return c


## Trois cartes types : consommable numérotée (page 0), définitive d'équipement, consommable de nourriture.
static func register_basic() -> void:
	card(&"t_caillou", "Caillou d'essai", &"combat", CardDef.UseMode.INSTANT, 1, 0)
	card(&"t_hache", "Hache d'essai", &"tool", CardDef.UseMode.EQUIP, 0)
	card(&"t_pain", "Pain d'essai", &"food", CardDef.UseMode.INSTANT, 1)
	card(&"t_ble", "Blé d'essai", &"material", CardDef.UseMode.NONE, 0, 1)
