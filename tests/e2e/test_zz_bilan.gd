# Rôle : bilan des scénarios de bout en bout (T17) — compte ceux qui se sont exécutés et ceux qui sont « en attente » d'un
# système, et applique la règle du scénario (k) : une carte qu'aucun scénario n'a obtenue par sa voie prévue fait échouer.
# Exécution : tests ; ce fichier passe en dernier des scénarios e2e (nom en « zz »). Il lit le registre statique rempli par
# les autres fichiers de tests/e2e : si un fichier de scénario n'a rien lancé (filtre, ordre), il affiche
# « NON VÉRIFIÉ » et ne vérifie pas la couverture — il ne passe jamais au vert en prétendant le contraire.
extends TestCase

const Ledger := preload("res://tests/e2e/e2e_ledger.gd")

## Les cartes du catalogue : découvertes dans data/cards/ (T22), plus rien à écrire ici.
func _all_cards() -> Array[StringName]:
	return Ledger.Catalog.card_ids()


func test_chaque_carte_a_une_voie_d_obtention() -> void:
	var in_db: Dictionary = {}
	for def: CardDef in Db.all_cards():
		in_db[def.id] = true
	var on_disk := _all_cards()
	assert_eq(in_db.size(), on_disk.size(), "Db et data/cards/ ont les mêmes cartes")
	var routes := Ledger.card_routes()
	for c: StringName in on_disk:
		assert_true(in_db.has(c), "« %s » (data/cards/) est chargée par Db" % c)
		assert_true(routes.has(c), ("« %s » n'a aucune voie d'obtention : aucune recette (data/recipes/) ne la produit et aucun "
				+ "monstre (data/monsters/) ne la lâche. Si elle s'obtient par une quête, un PNJ ou un déclencheur contextuel, "
				+ "ajoute-la à MANUAL_ROUTE dans tests/e2e/e2e_ledger.gd ET écris le scénario (voir ROUTE_SCENARIO_FILE). "
				+ "Sinon ajoute-lui une recette ou un butin.") % c)
	for c: StringName in Ledger.MANUAL_ROUTE:
		assert_true(in_db.has(c), "MANUAL_ROUTE cite « %s », qui n'existe plus dans data/cards/" % c)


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
	var routes := Ledger.card_routes()
	var all := _all_cards()
	for c: StringName in all:
		if not routes.has(c):
			continue   # signalée par test_chaque_carte_a_une_voie_d_obtention
		if Ledger.covered.has(c):
			covered += 1
			assert_eq(Ledger.covered[c], routes[c], "« %s » obtenue par la voie prévue (%s)" % [c, routes[c]])
		elif Ledger.pending_cards.has(c):
			waiting += 1
		else:
			fail(("« %s » (voie « %s ») n'a été obtenue par aucun scénario et aucun scénario en attente ne la couvre. "
					+ "Écris-le dans %s : obtiens la carte par cette voie puis appelle cover_if_present(&\"%s\", Ledger.ROUTE_..., SCENARIO).")
					% [c, routes[c], Ledger.ROUTE_SCENARIO_FILE.get(routes[c], "tests/e2e/"), c])
	print("=== E2E bilan k : %d / %d cartes obtenues par leur voie, %d en attente" % [covered, all.size(), waiting])
	if OS.get_environment("E2E_STRICT") == "1":
		assert_eq(covered, all.size(), "mode strict : toutes les cartes doivent être obtenues")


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
