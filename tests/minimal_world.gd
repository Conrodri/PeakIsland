# Rôle : fabrique d'un monde minimal pour les tests de validation de Db (une carte de départ, un site, une monnaie).
# Exécution : tests (fonction statique, sans état) ; utilisé par tests/db/test_db.gd et tests/weather/test_weather_validation.gd.
extends RefCounted


## Monde minimal valide : carte de départ fx_coin, site fx_town ; monnaie et site d'apparition au choix.
static func make(currency: StringName = &"fx_coin", spawn: StringName = &"fx_town") -> WorldDef:
	var w := WorldDef.new()
	var a := CardAmount.new()
	a.card_id = &"fx_coin"
	w.starting_cards = [a] as Array[CardAmount]
	var site := SiteDef.new()
	site.id = &"fx_town"
	var biome := BiomeDef.new()
	biome.id = &"fx_biome"
	biome.sites = [site] as Array[SiteDef]
	w.biomes = [biome] as Array[BiomeDef]
	w.currency_card = currency
	w.spawn_site = spawn
	return w
