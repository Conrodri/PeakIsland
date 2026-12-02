# Rôle : valide les cartes, les recettes et les monstres de data/ (transcription de docs/CARDS.md) par chargement réel des .tres. Les cartes et monstres sont découverts dans data/ (T22) : les règles générales valent pour tout ajout ; les valeurs précises (pages, prix, butin du monstre-arbre…) restent écrites pour les contenus du catalogue.
# Exécution : lanceur de tests headless. N'utilise pas Db (chargement disque écrit par T4) : lit les dossiers directement.
extends TestCase

const Catalog := preload("res://tests/content_catalog.gd")

const CARDS_DIR := "res://data/cards"
const RECIPES_DIR := "res://data/recipes"
const MONSTERS_DIR := "res://data/monsters"

const CATEGORIES: Array[StringName] = [&"combat", &"tool", &"equipment", &"material", &"food", &"special"]
# CARDS §2.7 : page → id.
const PAGES: Array[StringName] = [
	&"meule", &"canne_a_peche_v2", &"tarte_du_pecheur", &"bottes_de_marche", &"tunique_de_cuir",
	&"gants_de_bucheron", &"fronde", &"casque_de_fer", &"epee_de_fer", &"carpe_doree",
	&"champignon_lunaire", &"philtre_lunaire", &"chope_du_voyageur", &"carte_au_tresor",
	&"ceinture_de_contrebandier", &"festin_royal", &"oeil_de_cyclope", &"coeur_de_golem", &"feu_follet",
	&"amulette_du_cyclope",
]
# Cartes sans recette ni butin : leur source est une quête (cachée ou non), un PNJ ou la récolte (CARDS §3.4, §5.4).
const QUEST_NPC_OR_GATHER_SOURCES: Array[StringName] = [
	&"canne_a_peche",             # donnée par Marius (PNJ)
	&"canne_a_peche_v2",          # récompense de q_goujons
	&"meule",                     # récompense de q_meule
	&"bottes_de_marche",          # récompense de q_loups
	&"ceinture_de_contrebandier", # récompense de qh_tresor
	&"chope_du_voyageur",         # récompense de qh_chope
	&"lettre_scellee",            # donnée par Gaspard (PNJ)
	&"ble", &"goujon", &"carpe_doree", &"minerai_de_fer", &"herbe_medicinale", &"champignon_lunaire", &"buche",  # récoltes (qh_*)
]
const STARTING_CARDS: Array[StringName] = [&"caillou", &"rocher", &"jenny"]

var _cards: Dictionary = {}      # id → CardDef
var _recipes: Dictionary = {}    # id → RecipeDef
var _monsters: Dictionary = {}   # id → MonsterDef


func before_each() -> void:
	_cards = _load_dir(CARDS_DIR)
	_recipes = _load_dir(RECIPES_DIR)
	_monsters = _load_dir(MONSTERS_DIR)


## Charge tous les .tres d'un dossier : id → ressource ; vérifie que id == nom de fichier.
func _load_dir(dir_path: String) -> Dictionary:
	var out: Dictionary = {}
	var ids := Catalog.ids_at(dir_path)
	assert_false(ids.is_empty(), "dossier lisible et non vide : " + dir_path)
	for file_id: StringName in ids:
		var f := "%s.tres" % file_id
		var res := load(dir_path.path_join(f))
		assert_not_null(res, "chargement de " + f)
		if res == null:
			continue
		var id: StringName = res.get("id")
		assert_eq(String(id), f.get_basename(), "id égal au nom de fichier : " + f)
		out[id] = res
	return out


func _card_list() -> Array[CardDef]:
	var out: Array[CardDef] = []
	for c: Variant in _cards.values():
		assert_true(c is CardDef, "type CardDef")
		out.append(c as CardDef)
	return out


## Monstres à combattre : tous ceux de data/monsters/ sauf le pantin d'entraînement (cible immobile, non mortelle).
func _combat_monster_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _monsters:
		if id != &"pantin":
			out.append(id)
	return out


func test_cartes_du_bon_type() -> void:
	assert_true(_cards.size() >= 47, "au moins les 47 cartes du catalogue (%d trouvées)" % _cards.size())
	assert_eq(_card_list().size(), _cards.size(), "toutes du type CardDef")


func test_cartes_numerotees() -> void:
	var pages: Dictionary = {}
	var libres: int = 0
	for c: CardDef in _card_list():
		if c.number >= 0:
			assert_false(pages.has(c.number), "page en double : %d" % c.number)
			pages[c.number] = c.id
			assert_eq(c.lifetime_s, 0.0, "carte numérotée sans durée : " + String(c.id))
		else:
			assert_eq(c.number, -1)
			libres += 1
	assert_eq(pages.size(), PAGES.size(), "une page par carte numérotée du catalogue (CARDS §2.7)")
	assert_eq(pages.size() + libres, _cards.size(), "toute carte est numérotée ou libre")
	for page in range(PAGES.size()):
		assert_eq(String(pages.get(page, &"")), String(PAGES[page]), "page %d" % page)


func test_categories() -> void:
	var count: Dictionary = {}
	for c: CardDef in _card_list():
		assert_true(c.category in CATEGORIES, "catégorie de " + String(c.id))
		count[c.category] = int(count.get(c.category, 0)) + 1
	for cat: StringName in CATEGORIES:
		assert_true(int(count.get(cat, 0)) >= 1, "au moins une carte de catégorie " + String(cat))


func test_emplacements_et_modes() -> void:
	var slots: Dictionary = {}
	var consumables: int = 0
	var durations: int = 0
	var materials: int = 0
	var definitives: int = 0
	for c: CardDef in _card_list():
		if c.equip_slot != CardDef.Slot.NONE:
			slots[c.equip_slot] = true
			assert_eq(c.use_mode, CardDef.UseMode.EQUIP, "carte équipable : " + String(c.id))
		if c.equip_slot == CardDef.Slot.WEAPON:
			assert_not_null(c.weapon, "WeaponDef de " + String(c.id))
		if c.lifetime_s > 0.0:
			durations += 1
			assert_eq(c.charges, 0, "durée sans charges : " + String(c.id))
		elif c.charges == 1:
			consumables += 1
		elif c.use_mode == CardDef.UseMode.NONE and c.id != &"meule":
			materials += 1
		else:
			definitives += 1
			assert_eq(c.charges, 0)
		# Aucune pile pour une carte à durée ou à charges multiples.
		if c.lifetime_s > 0.0 or c.charges > 1:
			assert_eq(c.stack_max, 1, "pas de pile : " + String(c.id))
		assert_true(c.stack_max >= 1, "stack_max de " + String(c.id))
		if c.use_mode == CardDef.UseMode.INSTANT:
			assert_true(c.targeting != CardDef.Targeting.NONE, "ciblage de " + String(c.id))
	assert_eq(slots.size(), 7, "les 7 emplacements")
	assert_true(consumables >= 1 and durations >= 1 and materials >= 1 and definitives >= 1, "tous les modes d'usage sont représentés")
	assert_eq(consumables + durations + materials + definitives, _cards.size(), "chaque carte a un mode d'usage")


func test_boule_de_feu() -> void:
	var c: CardDef = _cards[&"boule_de_feu"]
	assert_eq(c.number, -1)
	assert_eq(c.charges, 1)
	assert_eq(c.stack_max, 10)
	assert_eq(c.effects.size(), 1)
	var fx := c.effects[0] as SpawnProjectileEffect
	assert_not_null(fx)
	assert_eq(fx.scene_path, "res://systems/combat/projectiles/fireball.tscn")
	assert_eq(fx.damage, 18.0)
	assert_eq(fx.explosion_radius, 2.0)
	assert_eq(fx.explosion_damage, 8.0)
	assert_true(&"fire" in c.tags and &"projectile" in c.tags)


func test_carte_au_tresor() -> void:
	var c: CardDef = _cards[&"carte_au_tresor"]
	assert_eq(c.effects.size(), 0, "carte-clé")
	assert_eq(c.use_conditions.size(), 2)
	var area: ContextCondition = null
	var quest: QuestStateCondition = null
	for cond: Condition in c.use_conditions:
		if cond is ContextCondition:
			area = cond
		elif cond is QuestStateCondition:
			quest = cond
	assert_not_null(area)
	assert_not_null(quest)
	if area != null:
		assert_eq(area.area, &"vieux_chene")
	if quest != null:
		assert_eq(quest.quest_id, &"qh_tresor")
		# « qh_tresor n'est pas terminée » = (état == done) niée.
		assert_eq(quest.state, &"done")
		assert_true(quest.negate)


func test_recettes_valides() -> void:
	assert_true(_recipes.size() > 0)
	var stations: Dictionary = {}
	for r: Variant in _recipes.values():
		assert_true(r is RecipeDef, "type RecipeDef")
		var rec := r as RecipeDef
		stations[rec.station] = true
		assert_true(rec.inputs.size() > 0 and rec.outputs.size() > 0, "entrées/sorties de " + String(rec.id))
		for a: CardAmount in rec.inputs + rec.outputs:
			assert_true(_cards.has(a.card_id), "%s cite la carte inconnue %s" % [rec.id, a.card_id])
			assert_true(a.count >= 1)
	for s: StringName in [&"baker_bench", &"kitchen", &"forge", &"stonecutter", &"fusion_altar", &"shop_marche",
			&"shop_forge", &"shop_port", &"shop_taverne", &"shop_hotel", &"shop_contrebandier"]:
		assert_true(stations.has(s), "station " + String(s))


func test_fusions() -> void:
	var festin: RecipeDef = _recipes[&"fusion_festin_royal"]
	assert_true(festin.hidden)
	assert_eq(festin.station, &"kitchen")
	assert_eq(festin.inputs.size(), 3)
	var amu: RecipeDef = _recipes[&"fusion_amulette_du_cyclope"]
	assert_true(amu.hidden)
	assert_eq(amu.station, &"fusion_altar")
	assert_eq(amu.conditions.size(), 1)
	assert_eq((amu.conditions[0] as ContextCondition).time, ContextCondition.TimeOfDay.NIGHT)
	var boule: RecipeDef = _recipes[&"fusion_boule_de_feu"]
	assert_true(boule.hidden)
	assert_eq(boule.station, &"fusion_altar")
	assert_eq(boule.inputs.size(), 3)
	assert_eq(boule.outputs.size(), 1)
	assert_eq(boule.outputs[0].card_id, &"boule_de_feu")
	assert_eq(boule.outputs[0].count, 3)
	assert_eq(boule.conditions.size(), 0, "sans condition d'heure")


func test_prix() -> void:
	# CARDS §4 : achats (Jenny → carte) et ventes (carte → Jenny).
	var achats: Dictionary = {
		&"achat_shop_marche_faux": 15, &"achat_shop_marche_hache": 30, &"achat_shop_marche_chapeau_de_paille": 12,
		&"achat_shop_marche_caillou": 2, &"achat_shop_forge_pioche": 40, &"achat_shop_taverne_torche": 3,
		&"achat_shop_taverne_parchemin_de_retour": 10, &"achat_shop_hotel_panier_de_l_hotel": 15,
		&"achat_shop_port_filet": 4, &"achat_shop_contrebandier_amulette_de_hate": 20,
	}
	for id: StringName in achats:
		var r: RecipeDef = _recipes[id]
		assert_eq(r.inputs.size(), 1, String(id))
		assert_eq(r.inputs[0].card_id, &"jenny")
		assert_eq(r.inputs[0].count, achats[id], String(id))
	assert_eq((_recipes[&"achat_shop_marche_caillou"] as RecipeDef).outputs[0].count, 5)
	var ventes: Dictionary = {
		&"vente_shop_marche_ble": 1, &"vente_shop_marche_herbe_medicinale": 2, &"vente_shop_marche_pain": 6,
		&"vente_shop_marche_rondelle_monstre_arbre": 4, &"vente_shop_marche_peau_de_loup": 4, &"vente_shop_marche_buche": 2,
		&"vente_shop_forge_lingot_de_fer": 12, &"vente_shop_forge_peau_de_loup": 4,
		&"vente_shop_forge_rondelle_monstre_arbre": 4, &"vente_shop_port_goujon": 3,
		&"vente_shop_port_goujon_grille": 5, &"vente_shop_port_carpe_doree": 25,
	}
	for id: StringName in ventes:
		var r: RecipeDef = _recipes[id]
		assert_eq(r.outputs.size(), 1, String(id))
		assert_eq(r.outputs[0].card_id, &"jenny")
		assert_eq(r.outputs[0].count, ventes[id], String(id))
	var troc: RecipeDef = _recipes[&"troc_shop_contrebandier_carte_au_tresor"]
	assert_eq(troc.inputs[0].card_id, &"carpe_doree")
	assert_eq(troc.outputs[0].card_id, &"carte_au_tresor")


func test_monstres() -> void:
	assert_true(_monsters.has(&"pantin"), "le pantin d'entraînement")
	for id: StringName in [&"monstre_arbre", &"cyclope", &"loup", &"golem_de_pierre", &"feu_follet"]:
		assert_true(_monsters.has(id), "monstre du catalogue " + String(id))
	for id: StringName in _combat_monster_ids():
		var m := _monsters[id] as MonsterDef
		assert_not_null(m)
		if m == null:
			continue
		assert_eq(m.leash_range, 40.0)
		assert_eq(m.hp_per_extra_player, 0.5)
		assert_eq(m.loot_share_threshold, 0.2)
		assert_eq(m.pack_radius, 12.0 if id == &"loup" else 0.0, String(id))
		assert_eq(m.scene_path, "res://systems/monsters/%s/%s.tscn" % [id, id])
		for l: LootRule in m.loot:
			assert_true(_cards.has(l.card_id), "butin inconnu %s de %s" % [l.card_id, id])
			assert_true(l.count_min >= 1 and l.count_max >= l.count_min)
	var cy: MonsterDef = _monsters[&"cyclope"]
	assert_eq(cy.default_multiplier, 0.0)
	assert_eq(cy.damage_rules.size(), 1)
	assert_eq(cy.damage_rules[0].zone, &"eye")
	assert_true(cy.damage_rules[0].instakill)
	var golem: MonsterDef = _monsters[&"golem_de_pierre"]
	assert_eq(golem.default_multiplier, 0.2)
	assert_eq(golem.damage_rules[0].multiplier, 3.0)
	assert_true(&"pickaxe" in golem.damage_rules[0].required_tags)
	assert_eq(golem.damage_rules[1].multiplier, 2.0)
	assert_true(&"heavy" in golem.damage_rules[1].required_tags)
	var arbre: MonsterDef = _monsters[&"monstre_arbre"]
	assert_eq(arbre.damage_rules[0].multiplier, 3.0)
	assert_true(&"fire" in arbre.damage_rules[0].required_tags)
	var jenny_loot: LootRule = null
	for l: LootRule in arbre.loot:
		if l.card_id == &"jenny":
			jenny_loot = l
	assert_not_null(jenny_loot)
	if jenny_loot != null:
		assert_eq(jenny_loot.count_min, 3)
		assert_eq(jenny_loot.count_max, 6)


func test_pantin_d_entrainement() -> void:
	# CARDS §5.3 : cible du tutoriel de Blémont ; ni attaque, ni déplacement, ni mort, ni butin.
	var p := _monsters.get(&"pantin") as MonsterDef
	assert_not_null(p, "pantin")
	if p == null:
		return
	assert_eq(p.scene_path, "res://systems/monsters/pantin/pantin.tscn")
	assert_eq(p.behavior, MonsterDef.Behavior.STATIONARY)
	assert_eq(p.attack_damage, 0.0)
	assert_eq(p.move_speed, 0.0)
	assert_true(p.min_hp > 0.0 and p.min_hp < p.max_hp)
	assert_true(p.heal_after_s > 0.0)
	assert_eq(p.loot.size(), 0)
	for id: StringName in _combat_monster_ids():
		var m := _monsters.get(id) as MonsterDef
		if m != null:
			assert_eq(m.min_hp, 0.0, "%s mortel" % id)
			assert_eq(m.heal_after_s, 0.0, "%s sans soin automatique" % id)


func test_aucun_cycle_dans_les_recettes() -> void:
	# Arêtes entrée → sortie. Le Jenny (monnaie, achat et vente se répondent) est exclu du graphe.
	var edges: Dictionary = {}
	for r: RecipeDef in _recipes_list():
		for i: CardAmount in r.inputs:
			if i.card_id == &"jenny":
				continue
			for o: CardAmount in r.outputs:
				if o.card_id == &"jenny":
					continue
				if not edges.has(i.card_id):
					edges[i.card_id] = []
				(edges[i.card_id] as Array).append(o.card_id)
	var state: Dictionary = {}   # id → 1 (en cours) | 2 (fini)
	for start: StringName in edges:
		assert_false(_has_cycle(start, edges, state), "cycle depuis " + String(start))


func _has_cycle(node: StringName, edges: Dictionary, state: Dictionary) -> bool:
	if state.get(node, 0) == 2:
		return false
	if state.get(node, 0) == 1:
		return true
	state[node] = 1
	for nxt: StringName in edges.get(node, []):
		if _has_cycle(nxt, edges, state):
			return true
	state[node] = 2
	return false


func _recipes_list() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: Variant in _recipes.values():
		out.append(r as RecipeDef)
	return out


func test_chaque_carte_a_une_source() -> void:
	var sources: Dictionary = {}
	for r: RecipeDef in _recipes_list():
		for o: CardAmount in r.outputs:
			sources[o.card_id] = true
	for m: Variant in _monsters.values():
		for l: LootRule in (m as MonsterDef).loot:
			sources[l.card_id] = true
	for id: StringName in QUEST_NPC_OR_GATHER_SOURCES + STARTING_CARDS:
		assert_true(_cards.has(id), "liste de sources : carte inconnue " + String(id))
		sources[id] = true
	for id: StringName in _cards:
		assert_true(sources.has(id), "carte sans source : " + String(id))


func test_cartes_citees_par_recettes_et_butins_existent() -> void:
	for r: RecipeDef in _recipes_list():
		for a: CardAmount in r.inputs + r.outputs:
			assert_true(_cards.has(a.card_id), "%s : %s" % [r.id, a.card_id])
	for m: Variant in _monsters.values():
		for l: LootRule in (m as MonsterDef).loot:
			assert_true(_cards.has(l.card_id), "%s : %s" % [(m as MonsterDef).id, l.card_id])
