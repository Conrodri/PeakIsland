# Rôle : tests des lignes « Usage » du livre complet sur le contenu livré (Meule → établi du boulanger, Pain,
# Casque de fer, Torche, Blé) et des règles de dérivation (recette masquée jamais citée, chaque station nommée) —
# ARCHI §9.4.
# Exécution : lanceur de tests headless.
extends TestCase

const CardUsage := preload("res://ui/book/card_usage.gd")


func _usage(id: StringName) -> String:
	return CardUsage.usage_text(Db.card(id))


func test_grinder_names_the_baker_bench() -> void:
	var meule := Db.card(&"meule")
	assert_eq(CardUsage.kind_label(meule), "Passive")
	var t := _usage(&"meule")
	assert_true(t.begins_with("Passive"), "passive (%s)" % t)
	assert_true(t.contains("établi du boulanger"), "nomme la station qui l'exige (%s)" % t)
	assert_true(t.contains("Farine de blé"), "nomme la recette (%s)" % t)
	assert_true(t.contains("ne se lance pas"), "dit qu'elle ne se lance pas (%s)" % t)
	var refusal := CardUsage.drag_refusal_text(meule)
	assert_true(refusal.contains("Meule à main") and refusal.contains("gardez-la dans votre livre"), refusal)


func test_consumable_food() -> void:
	var t := _usage(&"pain")
	assert_true(t.begins_with("S'utilise sur vous"), "sur soi (%s)" % t)
	assert_true(t.contains("soigne"), "effet lu dans les données (%s)" % t)
	assert_true(t.contains("Consommée à l'usage"), "consommable (%s)" % t)
	assert_true(t.contains("« Utiliser »") and t.contains("favoris"), "comment s'en servir (%s)" % t)


func test_aimed_card() -> void:
	var t := _usage(&"caillou")
	assert_true(t.begins_with("Se lance vers le point visé"), t)
	assert_true(t.contains("dégâts"), t)
	assert_true(t.contains("Visée libre : vise au réticule"), "mode de visée dit (%s)" % t)


## Toutes les cartes AIM livrées sont en visée libre (§11.1) ; une carte autoguidée le dit.
func test_aim_mode_line() -> void:
	for id: StringName in [&"caillou", &"fronde", &"rocher", &"filet", &"boule_de_feu"]:
		var def := Db.card(id)
		assert_eq(def.targeting, CardDef.Targeting.AIM, "%s : AIM" % id)
		assert_false(def.homing, "%s : visée libre" % id)
		assert_true(_usage(id).contains("Visée libre : vise au réticule"), "%s (%s)" % [id, _usage(id)])
	var homing := Db.card(&"caillou").duplicate(true) as CardDef
	homing.homing = true
	var t := CardUsage.usage_text(homing)
	assert_true(t.contains("Autoguidé") and not t.contains("Visée libre"), t)


func test_equipment_head() -> void:
	var t := _usage(&"casque_de_fer")
	assert_true(t.begins_with("S'équipe (tête)"), t)
	assert_true(t.contains("« Équiper »") and t.contains("emplacement Tête"), "comment l'équiper (%s)" % t)
	assert_true(t.contains("armure"), "bonus lu dans stat_mods (%s)" % t)


func test_torch() -> void:
	var t := _usage(&"torche")
	assert_true(t.begins_with("S'équipe (main)"), t)
	assert_true(t.contains("8 dégâts"), "dégâts de l'arme (%s)" % t)
	assert_true(t.contains("Dure 5:00"), "durée de vie (%s)" % t)


func test_material_crafts_and_sale() -> void:
	var t := _usage(&"ble")
	assert_true(t.begins_with("Matériau"), t)
	assert_true(t.contains("Farine de blé"), "recette qui le consomme (%s)" % t)
	assert_true(t.contains("se vend chez Basile"), "rachat nommé par le PNJ (%s)" % t)


func test_currency() -> void:
	assert_true(_usage(Db.world().currency_card).begins_with("Monnaie"))


func test_hidden_recipe_never_cited() -> void:
	var secret := CardDef.new()
	secret.id = &"t_secret_in"
	secret.display_name = "Ingrédient secret"
	secret.category = &"material"
	Db.register_test_def(secret)
	var out := CardDef.new()
	out.id = &"t_secret_out"
	out.display_name = "Résultat secret"
	Db.register_test_def(out)
	var r := RecipeDef.new()
	r.id = &"t_secret_recipe"
	r.station = &"fusion_altar"
	r.hidden = true
	var a := CardAmount.new()
	a.card_id = &"t_secret_in"
	a.count = 1
	r.inputs = [a] as Array[CardAmount]
	var b := CardAmount.new()
	b.card_id = &"t_secret_out"
	b.count = 1
	r.outputs = [b] as Array[CardAmount]
	Db.register_test_def(r)
	var t := CardUsage.usage_text(secret)
	assert_false(t.contains("Résultat secret"), "recette masquée : rien dévoilé (%s)" % t)


func test_every_station_has_a_name() -> void:
	var seen := {}
	for r in Db.all_recipes():
		if seen.has(r.station):
			continue
		seen[r.station] = true
		var label := CardUsage.station_label(r.station)
		assert_true(label != String(r.station), "station « %s » sans nom lisible (établi ou PNJ marchand)" % r.station)
