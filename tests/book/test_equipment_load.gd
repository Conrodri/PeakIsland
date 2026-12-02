# Rôle : tests du chargement de l'équipement (§10, §16) — confrontation au livre déjà chargé (uid inconnu, carte
# non EQUIP, mauvais emplacement écartés avec avertissement), weapon_card_id cohérent, pas d'arme fantôme au
# chargement d'un joueur — et de son API entre systèmes (add_buff, Book.removed_card_id, _req_sync d'un tiers).
# Exécution : lanceur de tests headless (pair hors-ligne id 1 = serveur ET propriétaire du joueur "1").
extends "res://tests/book/book_test_base.gd"

func before_each() -> void:
	super.before_each()
	capture_warnings()


## Épée équipée (WEAPON), gants dans le livre (GLOVES), blé (matériau) dans le livre.
func _setup() -> void:
	make_player()
	var sword := equip_card(&"t_epee", CardDef.Slot.WEAPON)
	sword.weapon = WeaponDef.new()
	equip_card(&"t_gants", CardDef.Slot.GLOVES, {&"melee_damage": 5.0})
	material(&"t_ble", 99)
	book.add_card(&"t_epee")
	book.add_card(&"t_gants")
	book.add_card(&"t_ble", 3)
	assert_true(player.equipment.toggle(book.uid_for_card(&"t_epee")))


func test_unknown_uid_non_equip_and_wrong_slot_are_dropped_with_warning() -> void:
	_setup()
	var eq := player.equipment
	var sword_uid := book.uid_for_card(&"t_epee")
	var d := eq.to_dict()
	var slots := d["slots"] as Dictionary
	slots[str(int(CardDef.Slot.BOOTS))] = 9999                                      # uid inconnu
	slots[str(int(CardDef.Slot.BELT))] = book.uid_for_card(&"t_ble")                # carte non EQUIP
	slots[str(int(CardDef.Slot.HEAD))] = book.uid_for_card(&"t_gants")              # mauvais emplacement
	eq.from_dict(d)
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), sword_uid, "entrée valide conservée")
	assert_eq(eq.get_uid(CardDef.Slot.BOOTS), -1)
	assert_eq(eq.get_uid(CardDef.Slot.BELT), -1)
	assert_eq(eq.get_uid(CardDef.Slot.HEAD), -1)
	assert_eq(eq.get_uid(CardDef.Slot.GLOVES), -1, "les gants ne glissent pas dans leur emplacement")
	assert_true(warned(["Equipment.from_dict", "9999", "absent du livre"]), "uid inconnu nommé")
	assert_true(warned(["Equipment.from_dict", "t_ble", "non équipable"]), "carte non EQUIP nommée")
	assert_true(warned(["Equipment.from_dict", "t_gants", "emplacement"]), "mauvais emplacement nommé")
	assert_eq(eq.get_stat(&"melee_damage", 10.0), 10.0, "aucun bonus des entrées écartées")


func test_weapon_card_id_follows_weapon_slot() -> void:
	_setup()
	var eq := player.equipment
	var d := eq.to_dict()
	d["weapon"] = "t_gants"
	eq.from_dict(d)
	assert_eq(eq.weapon_card_id, &"t_epee", "weapon_card_id vient de la pile équipée")
	assert_true(warned(["Equipment.from_dict", "t_gants", "incohérente"]))
	# Arme inconnue du livre : écartée, aucune arme fantôme.
	(d["slots"] as Dictionary)[str(int(CardDef.Slot.WEAPON))] = 9999
	d["weapon"] = "t_epee"
	eq.from_dict(d)
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), -1)
	assert_eq(eq.weapon_card_id, &"")
	assert_null(eq.get_weapon())


## Sauvegarde où l'arme équipée n'est plus dans le livre : Player.from_dict charge le livre, puis l'équipement
## qui l'écarte (Book.from_dict ne l'élague plus avant que l'équipement soit chargé).
func test_player_load_without_equipped_stack_has_no_ghost_weapon() -> void:
	_setup()
	var d := player.to_dict()
	var kept: Array = []
	for s: Variant in (d["book"] as Dictionary)["stacks"]:
		if str((s as Dictionary)["card_id"]) != "t_epee":
			kept.append(s)
	(d["book"] as Dictionary)["stacks"] = kept
	player.from_dict(d)
	assert_eq(book.count_of(&"t_epee"), 0)
	assert_eq(player.equipment.get_uid(CardDef.Slot.WEAPON), -1)
	assert_eq(player.equipment.weapon_card_id, &"", "pas d'arme fantôme")
	assert_true(warned(["Equipment.from_dict", "absent du livre"]))


## Book.from_dict seul ne touche plus à l'équipement : l'élagage appartient au chargement de l'équipement, qui
## suit celui du livre.
func test_book_from_dict_leaves_pruning_to_equipment_load() -> void:
	_setup()
	var eq := player.equipment
	var sword_uid := book.uid_for_card(&"t_epee")
	var saved_eq := eq.to_dict()
	var bd := book.to_dict()
	var kept: Array = []
	for s: Variant in bd["stacks"]:
		if str((s as Dictionary)["card_id"]) != "t_epee":
			kept.append(s)
	bd["stacks"] = kept
	var equipped_events := events_of(&"card_equipped").size()
	book.from_dict(bd)
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), sword_uid, "Book.from_dict n'élague pas l'équipement")
	assert_eq(events_of(&"card_equipped").size(), equipped_events, "aucun déséquipement émis par le livre")
	eq.from_dict(saved_eq)
	assert_eq(eq.get_uid(CardDef.Slot.WEAPON), -1, "écartée au chargement de l'équipement")
	assert_eq(eq.weapon_card_id, &"")


func test_add_buff_is_public_and_validates() -> void:
	make_player()
	var eq := player.equipment
	assert_true(eq.add_buff(&"armor", 0.25, 5.0))
	assert_eq(eq.get_stat(&"armor", 0.0), 0.25)
	begin_expect_errors()
	assert_false(eq.add_buff(&"", 1.0, 5.0), "stat vide refusée")
	assert_false(eq.add_buff(&"armor", 1.0, 0.0), "durée nulle refusée")
	end_expect_errors(2)
	assert_eq(eq.get_stat(&"armor", 0.0), 0.25, "rien ajouté par les refus")


## Déséquipement d'une pile sortie du livre : card_equipped nomme la carte via Book.removed_card_id, que la fin
## de la mutation vide.
func test_removed_card_id_names_unequipped_card() -> void:
	_setup()
	var sword_uid := book.uid_for_card(&"t_epee")
	assert_true(book.remove_card(&"t_epee", 1))
	var eqs := events_of(&"card_equipped")
	assert_eq(eqs[-1]["card_id"], &"t_epee")
	assert_eq(eqs[-1]["equipped"], false)
	assert_eq(book.removed_card_id(sword_uid), &"", "trace vidée après la mutation")


func test_req_sync_from_non_owner_iswarned() -> void:
	var other := PLAYER_SCENE.instantiate() as Player
	other.name = "2"
	add_child(other)
	other.equipment._req_sync()   # pair hors-ligne : expéditeur 1, propriétaire 2
	assert_true(warned(["Equipment._req_sync", "pair 1", "propriétaire 2"]))
