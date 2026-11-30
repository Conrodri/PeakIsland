# Rôle : registre partagé des scénarios de bout en bout (T17) — systèmes prêts, scénarios exécutés ou « en attente »,
# cartes obtenues par chaque voie (traçabilité des 47 cartes, scénario k).
# Exécution : tests (état statique conservé tout au long d'un même lancement du lanceur).
# Les variables statiques survivent à l'instance de test (une instance neuve par méthode) : c'est ce qui permet
# au bilan final (test_zz_bilan.gd) de compter ce que les autres fichiers ont fait.
extends RefCounted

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

## Carte → voie prévue (CARDS §2 et §3.3). Les 47 cartes, une fois chacune.
const CARD_ROUTE := {
	# achat (11)
	&"caillou": ROUTE_ACHAT, &"filet": ROUTE_ACHAT, &"torche": ROUTE_ACHAT, &"hache": ROUTE_ACHAT,
	&"faux": ROUTE_ACHAT, &"chapeau_de_paille": ROUTE_ACHAT, &"pioche": ROUTE_ACHAT,
	&"parchemin_de_retour": ROUTE_ACHAT, &"panier_de_l_hotel": ROUTE_ACHAT,
	&"amulette_de_hate": ROUTE_ACHAT, &"carte_au_tresor": ROUTE_ACHAT,
	# recette (14, dont le Jenny par une vente)
	&"rocher": ROUTE_RECETTE, &"farine_de_ble": ROUTE_RECETTE, &"pain": ROUTE_RECETTE,
	&"goujon_grille": ROUTE_RECETTE, &"tisane_d_herbes": ROUTE_RECETTE, &"tarte_du_pecheur": ROUTE_RECETTE,
	&"philtre_lunaire": ROUTE_RECETTE, &"lingot_de_fer": ROUTE_RECETTE, &"epee_de_fer": ROUTE_RECETTE,
	&"casque_de_fer": ROUTE_RECETTE, &"tunique_de_cuir": ROUTE_RECETTE, &"gants_de_bucheron": ROUTE_RECETTE,
	&"fronde": ROUTE_RECETTE, &"jenny": ROUTE_RECETTE,
	# fusion (3)
	&"amulette_du_cyclope": ROUTE_FUSION, &"boule_de_feu": ROUTE_FUSION, &"festin_royal": ROUTE_FUSION,
	# butin (5, dont la Pince de crabe, exemple de T21)
	&"peau_de_loup": ROUTE_BUTIN, &"rondelle_monstre_arbre": ROUTE_BUTIN, &"oeil_de_cyclope": ROUTE_BUTIN,
	&"coeur_de_golem": ROUTE_BUTIN, &"pince_de_crabe": ROUTE_BUTIN,
	# quête cachée (5)
	&"ble": ROUTE_QUETE_CACHEE, &"goujon": ROUTE_QUETE_CACHEE, &"herbe_medicinale": ROUTE_QUETE_CACHEE,
	&"minerai_de_fer": ROUTE_QUETE_CACHEE, &"chope_du_voyageur": ROUTE_QUETE_CACHEE,
	# quête ou don de PNJ (5)
	&"canne_a_peche": ROUTE_QUETE_PNJ, &"canne_a_peche_v2": ROUTE_QUETE_PNJ, &"meule": ROUTE_QUETE_PNJ,
	&"bottes_de_marche": ROUTE_QUETE_PNJ, &"lettre_scellee": ROUTE_QUETE_PNJ,
	# déclencheur contextuel (4)
	&"feu_follet": ROUTE_CONTEXTUEL, &"champignon_lunaire": ROUTE_CONTEXTUEL, &"carpe_doree": ROUTE_CONTEXTUEL,
	&"ceinture_de_contrebandier": ROUTE_CONTEXTUEL,
}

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
	for card_id: StringName in CARD_ROUTE:
		if CARD_ROUTE[card_id] == route:
			out.append(card_id)
	out.sort()
	return out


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
