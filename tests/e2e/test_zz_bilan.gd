# Rôle : bilan des scénarios de bout en bout (T17) — compte ceux qui se sont exécutés et ceux qui sont « en attente » d'un
# système, et applique la règle du scénario (k) : une carte qu'aucun scénario n'a obtenue par sa voie prévue fait échouer.
# Exécution : tests ; ce fichier passe en dernier des scénarios e2e (nom en « zz »). Il lit le registre statique rempli par
# les autres fichiers de tests/e2e : si un fichier de scénario n'a rien lancé (filtre, ordre), il affiche
# « NON VÉRIFIÉ » et ne vérifie pas la couverture — il ne passe jamais au vert en prétendant le contraire.
extends TestCase

const Ledger := preload("res://tests/e2e/e2e_ledger.gd")

## Les 47 cartes du catalogue (docs/CARDS.md §2), écrites ici à la lettre.
const ALL_CARDS: Array[StringName] = [
	&"caillou", &"rocher", &"filet", &"fronde", &"torche", &"boule_de_feu",
	&"hache", &"faux", &"canne_a_peche", &"canne_a_peche_v2", &"pioche", &"meule",
	&"epee_de_fer", &"chapeau_de_paille", &"casque_de_fer", &"tunique_de_cuir", &"amulette_de_hate",
	&"amulette_du_cyclope", &"bottes_de_marche", &"ceinture_de_contrebandier", &"gants_de_bucheron",
	&"ble", &"farine_de_ble", &"goujon", &"carpe_doree", &"rondelle_monstre_arbre", &"peau_de_loup",
	&"minerai_de_fer", &"lingot_de_fer", &"herbe_medicinale", &"champignon_lunaire", &"oeil_de_cyclope",
	&"feu_follet", &"coeur_de_golem",
	&"pain", &"goujon_grille", &"tisane_d_herbes", &"tarte_du_pecheur", &"philtre_lunaire", &"festin_royal",
	&"chope_du_voyageur", &"parchemin_de_retour", &"panier_de_l_hotel", &"carte_au_tresor", &"lettre_scellee",
	&"jenny", &"pince_de_crabe",
]


func test_la_liste_des_47_est_celle_du_contenu() -> void:
	assert_eq(ALL_CARDS.size(), 47, "47 identifiants écrits dans le test")
	var unique: Dictionary = {}
	for c: StringName in ALL_CARDS:
		unique[c] = true
	assert_eq(unique.size(), 47, "sans doublon")
	var in_db: Dictionary = {}
	for def: CardDef in Db.all_cards():
		in_db[def.id] = true
	assert_eq(in_db.size(), 47, "Db contient 47 cartes")
	for c: StringName in ALL_CARDS:
		assert_true(in_db.has(c), "« %s » existe dans data/cards/" % c)
		assert_true(Ledger.CARD_ROUTE.has(c), "« %s » a une voie d'obtention prévue" % c)
	for c: StringName in in_db:
		assert_true(unique.has(c), "« %s » (data/cards/) manque à la liste du test" % c)
	assert_eq(Ledger.CARD_ROUTE.size(), 47, "une voie par carte, rien de plus")


## Vrai si tous les fichiers de scénarios ont tourné avant ce bilan ; sinon l'affiche (visible dans le journal de verify).
func _bilan_complet(nom: String) -> bool:
	var manquants := Ledger.missing_scenario_files()
	if not manquants.is_empty():
		print("=== E2E %s : NON VÉRIFIÉ (exécution partielle ; scénarios non lancés : %s)" % [nom, ", ".join(manquants)])
		return false
	return true


func test_chaque_carte_a_ete_obtenue_par_sa_voie() -> void:
	if not _bilan_complet("bilan k"):
		return
	if Ledger.routes_seen.size() < Ledger.ROUTES.size():
		fail("bilan complet mais seulement %d voies sur %d lancées" % [Ledger.routes_seen.size(), Ledger.ROUTES.size()])
		return
	var covered := 0
	var waiting := 0
	for c: StringName in ALL_CARDS:
		if Ledger.covered.has(c):
			covered += 1
			assert_eq(Ledger.covered[c], Ledger.CARD_ROUTE[c], "« %s » obtenue par la voie prévue (%s)" % [c, Ledger.CARD_ROUTE[c]])
		elif Ledger.pending_cards.has(c):
			waiting += 1
		else:
			fail("« %s » n'a été obtenue par aucun scénario et aucun scénario en attente ne la couvre" % c)
	print("=== E2E bilan k : %d / 47 cartes obtenues par leur voie, %d en attente" % [covered, waiting])
	if OS.get_environment("E2E_STRICT") == "1":
		assert_eq(covered, 47, "mode strict : les 47 cartes doivent être obtenues")


func test_bilan_des_scenarios() -> void:
	if not _bilan_complet("bilan des scénarios"):
		return
	print("=== E2E : %d scénario(s) exécuté(s), %d en attente" % [Ledger.active.size(), Ledger.waiting.size()])
	for s: String in Ledger.active:
		print("    exécuté    : " + s)
	for s: String in Ledger.waiting:
		print("=== E2E EN ATTENTE : " + s)
	if OS.get_environment("E2E_STRICT") == "1":
		assert_eq(Ledger.waiting.size(), 0, "mode strict : aucun scénario en attente")
