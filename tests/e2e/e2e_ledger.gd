# Rôle : registre partagé des scénarios de bout en bout (T17) — systèmes prêts, scénarios exécutés ou « en attente »,
# cartes obtenues par chaque voie (traçabilité de toutes les cartes de data/cards/, scénario k).
# Exécution : tests (état statique conservé tout au long d'un même lancement du lanceur).
# Les variables statiques survivent à l'instance de test (une instance neuve par méthode) : c'est ce qui permet
# au bilan final (test_zz_bilan.gd) de compter ce que les autres fichiers ont fait.
extends RefCounted

const Catalog := preload("res://tests/content_catalog.gd")

## Voies d'obtention de docs/CARDS.md §2, une par carte : celle qui est PRÉVUE par le catalogue.
const ROUTE_ACHAT := &"achat"                        # magasin : recette dont l'entrée est du Jenny (ou un troc)
const ROUTE_RECETTE := &"recette"                    # établi, forge, cuisine, tailleur ; vente
const ROUTE_FUSION := &"fusion"                      # recette masquée à trois entrées
const ROUTE_BUTIN := &"butin"                        # butin conditionnel d'un monstre
const ROUTE_QUETE_CACHEE := &"quete_cachee"          # quête cachée (récolte, tournée des taverniers)
const ROUTE_QUETE_PNJ := &"quete_pnj"                # quête ou don d'un PNJ
const ROUTE_CONTEXTUEL := &"contextuel"              # déclencheur contextuel (nuit, filet, canne v2, lieu)

const ROUTES: Array[StringName] = [
	ROUTE_ACHAT, ROUTE_RECETTE, ROUTE_FUSION, ROUTE_BUTIN,
	ROUTE_QUETE_CACHEE, ROUTE_QUETE_PNJ, ROUTE_CONTEXTUEL,
]

## Voies qui ne se lisent PAS dans les données : quêtes, dons de PNJ, déclencheurs contextuels. Carte → voie prévue
## (CARDS §2 et §3.3). Une nouvelle carte obtenue par l'une de ces voies s'ajoute ICI, avec son scénario (voir le message
## du bilan). Les cartes obtenues par une recette (achat, recette, fusion) ou par le butin d'un monstre n'ont rien à
## déclarer : card_routes() les déduit de data/recipes/ et data/monsters/.
const MANUAL_ROUTE := {
	# quête cachée
	&"ble": ROUTE_QUETE_CACHEE, &"goujon": ROUTE_QUETE_CACHEE, &"herbe_medicinale": ROUTE_QUETE_CACHEE,
	&"minerai_de_fer": ROUTE_QUETE_CACHEE, &"chope_du_voyageur": ROUTE_QUETE_CACHEE, &"buche": ROUTE_QUETE_CACHEE,
	# quête ou don de PNJ
	&"canne_a_peche": ROUTE_QUETE_PNJ, &"canne_a_peche_v2": ROUTE_QUETE_PNJ, &"meule": ROUTE_QUETE_PNJ,
	&"bottes_de_marche": ROUTE_QUETE_PNJ, &"lettre_scellee": ROUTE_QUETE_PNJ,
	# déclencheur contextuel (feu_follet est aussi un butin : la voie prévue est le contexte)
	&"feu_follet": ROUTE_CONTEXTUEL, &"champignon_lunaire": ROUTE_CONTEXTUEL, &"carpe_doree": ROUTE_CONTEXTUEL,
	&"ceinture_de_contrebandier": ROUTE_CONTEXTUEL,
}

## Où écrire le scénario d'une voie (pour les messages d'échec).
const ROUTE_SCENARIO_FILE := {
	ROUTE_ACHAT: "tests/e2e/test_k_achat.gd (automatique : recette d'achat de data/recipes/)",
	ROUTE_RECETTE: "tests/e2e/test_k_recette.gd (automatique : recette de data/recipes/)",
	ROUTE_FUSION: "tests/e2e/test_k_fusion.gd (automatique : recette masquée de data/recipes/)",
	ROUTE_BUTIN: "tests/e2e/test_k_butin.gd (un test qui tue le monstre, puis cover_if_present)",
	ROUTE_QUETE_CACHEE: "tests/e2e/test_k_quete_cachee.gd (cover_if_present)",
	ROUTE_QUETE_PNJ: "tests/e2e/test_k_quete_pnj.gd (cover_if_present)",
	ROUTE_CONTEXTUEL: "tests/e2e/test_k_contextuel.gd (cover_if_present)",
}

const RECIPE_PRIORITY: Array[StringName] = [ROUTE_FUSION, ROUTE_ACHAT, ROUTE_RECETTE]

static var _routes: Dictionary = {}           # cache de card_routes()

static var ready_systems: Dictionary = {}     # système (StringName) → bool, mesuré une fois par sonde
static var active: Array[String] = []         # scénarios réellement exécutés
static var waiting: Array[String] = []        # scénarios « en attente » : « nom (système, …) »
static var covered: Dictionary = {}           # carte → voie par laquelle un scénario l'a obtenue
static var covered_by: Dictionary = {}        # carte → nom du scénario
static var pending_cards: Dictionary = {}     # carte → système manquant (scénario en attente)
static var files_run: Dictionary = {}         # chemin de chaque fichier de scénario qui a démarré au moins un scénario
static var routes_seen: Dictionary = {}       # voie → vrai (au moins un scénario de cette voie a été lancé)


static func cards_of(route: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var routes := card_routes()
	for card_id: StringName in routes:
		if routes[card_id] == route:
			out.append(card_id)
	out.sort()
	return out


## Carte → voie prévue, déduite des données (T22) : MANUAL_ROUTE d'abord ; sinon une recette qui la produit (masquée = fusion,
## recette d'un magasin qui ne rend pas de Jenny = achat, autre = recette ; la fusion prime, puis l'achat) ; sinon le butin d'un
## monstre. Une carte sans voie est absente du dictionnaire : le bilan l'annonce.
static func card_routes() -> Dictionary:
	if not _routes.is_empty():
		return _routes
	var from_recipes: Dictionary = {}
	for r: RecipeDef in Catalog.recipes():
		for o: CardAmount in r.outputs:
			var route := ROUTE_RECETTE
			if r.hidden:
				route = ROUTE_FUSION
			elif String(r.station).begins_with("shop_") and o.card_id != &"jenny":
				route = ROUTE_ACHAT
			var old: StringName = from_recipes.get(o.card_id, &"")
			if old == &"" or RECIPE_PRIORITY.find(route) < RECIPE_PRIORITY.find(old):
				from_recipes[o.card_id] = route
	var from_loot: Dictionary = {}
	for m: MonsterDef in Catalog.monsters():
		for l: LootRule in m.loot:
			from_loot[l.card_id] = ROUTE_BUTIN
	for c: StringName in Catalog.card_ids():
		if MANUAL_ROUTE.has(c):
			_routes[c] = MANUAL_ROUTE[c]
		elif from_recipes.has(c):
			_routes[c] = from_recipes[c]
		elif from_loot.has(c):
			_routes[c] = from_loot[c]
	return _routes


static func mark_file(path: String) -> void:
	files_run[path] = true


## Fichiers de scénarios (tests/e2e/test_*.gd hors bilan) qui n'ont encore lancé aucun scénario : vide = ordre et
## filtre ne cachent rien. Sert au bilan pour dire « non vérifié » plutôt que de passer au vert à vide.
static func missing_scenario_files() -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at("res://tests/e2e"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_zz_bilan.gd":
			var p := "res://tests/e2e/" + f
			if not files_run.has(p):
				out.append(f)
	out.sort()
	return out


static func add_active(scenario: String) -> void:
	if not active.has(scenario):
		active.append(scenario)


static func add_pending(scenario: String, systems: Array[String]) -> void:
	var line := "%s (%s)" % [scenario, ", ".join(systems)]
	if not waiting.has(line):
		waiting.append(line)


static func mark_route(route: StringName) -> void:
	routes_seen[route] = true


static func cover(card_id: StringName, route: StringName, scenario: String) -> void:
	covered[card_id] = route
	covered_by[card_id] = scenario
	pending_cards.erase(card_id)


static func expect_pending(cards: Array[StringName], system: String) -> void:
	for c: StringName in cards:
		if not covered.has(c):
			pending_cards[c] = system
