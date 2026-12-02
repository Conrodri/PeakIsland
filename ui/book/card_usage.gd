# Rôle : textes « Usage » d'une carte du livre complet, dérivés des données seules (use_mode, ciblage, emplacement,
# charges, durée, effets, arme, stat_mods ; tags d'outil exigés par les recettes, entrées de recettes, rachats et
# trocs des marchands nommés par leur PNJ) ; message de refus d'un glisser d'une carte non utilisable — ARCHI §9.4.
# Exécution : client. Fonctions statiques, aucune règle de jeu. Les recettes masquées (hidden) ne sont jamais citées.
extends RefCounted

const Style := preload("res://ui/book/card_style.gd")

## Nom affiché des emplacements d'équipement (bande « Équipement » du livre complet et lignes Usage).
const SLOT_NAMES := {
	CardDef.Slot.WEAPON: "Main",
	CardDef.Slot.HEAD: "Tête",
	CardDef.Slot.TORSO: "Torse",
	CardDef.Slot.AMULET: "Amulette",
	CardDef.Slot.BOOTS: "Bottes",
	CardDef.Slot.BELT: "Ceinture",
	CardDef.Slot.GLOVES: "Gants",
}
## Établis et autels (stations d'artisanat posées dans les sites, sans nom dans les données) ; les magasins, eux, sont
## nommés par le PNJ dont le dialogue ouvre le commerce (OpenTradeAction). Une station absente ici et sans PNJ est
## affichée par son identifiant (test_card_usage le refuse pour le contenu livré).
const STATION_LABELS := {
	&"baker_bench": "l'établi du boulanger (Blémont)",
	&"kitchen": "la cuisine de Port-Goujon",
	&"forge": "la forge de Rocaille",
	&"stonecutter": "le tailleur de pierre de Rocaille",
	&"fusion_altar": "l'autel de fusion du cercle de pierres",
}
const STAT_LABELS := {
	&"move_speed": "vitesse",
	&"armor": "armure",
	&"max_hp": "PV max",
	&"melee_damage": "dégâts au corps à corps",
}
const MAX_LISTED := 3


## Résumé d'une ligne : « Passive », « Se lance », « S'équipe (main) »… (en tête de la ligne Usage).
static func kind_label(def: CardDef) -> String:
	match def.use_mode:
		CardDef.UseMode.INSTANT:
			return "Se lance" if def.targeting == CardDef.Targeting.AIM else "S'utilise"
		CardDef.UseMode.EQUIP:
			return "S'équipe (%s)" % slot_name(def.equip_slot).to_lower()
	if _is_currency(def):
		return "Monnaie"
	if not _tool_recipes(def).is_empty():
		return "Passive"
	return "Matériau" if def.category == &"material" else "Ne s'utilise pas"


## Mode de visée d'une carte AIM (ligne Usage) : visée libre au réticule, ou autoguidée sur la cible sélectionnée.
static func aim_text(def: CardDef) -> String:
	if def.homing:
		return "Autoguidé : suit la cible sélectionnée (Tab) et la touche au corps ; sans cible, part vers le réticule."
	return "Visée libre : vise au réticule (le point central), la cible sélectionnée n'est pas suivie."


static func slot_name(slot: CardDef.Slot) -> String:
	return SLOT_NAMES.get(slot, "?")


## Ligne Usage complète (une ou deux phrases) : ce que fait la carte et comment s'en servir depuis le livre.
static func usage_text(def: CardDef) -> String:
	match def.use_mode:
		CardDef.UseMode.INSTANT:
			return _instant_text(def)
		CardDef.UseMode.EQUIP:
			return _equip_text(def)
	return _passive_text(def)


## Message d'un glisser refusé (carte non utilisable) : court, nomme la carte, dit quoi faire.
static func drag_refusal_text(def: CardDef) -> String:
	return "« %s » ne s'utilise pas directement : gardez-la dans votre livre." % def.display_name


## Nom lisible d'une station : établi connu, sinon « chez <PNJ> » pour un magasin, sinon l'identifiant.
static func station_label(station: StringName) -> String:
	if STATION_LABELS.has(station):
		return STATION_LABELS[station]
	var names := _shop_keepers(station)
	if not names.is_empty():
		return "chez " + _join(names)
	return String(station)


# --- Interne -------------------------------------------------------------------------------------

static func _instant_text(def: CardDef) -> String:
	var parts: Array[String] = []
	var head := kind_label(def)
	head += " vers le point visé" if def.targeting == CardDef.Targeting.AIM else " sur vous"
	var fx := _effects_text(def)
	parts.append(head + (" : " + fx if fx != "" else "") + ".")
	if def.targeting == CardDef.Targeting.AIM:
		parts.append(aim_text(def))
	parts.append(_consumption_text(def))
	parts.append("Bouton « Utiliser » (ou double-clic), ou glissez-la dans vos favoris pour la lancer d'une touche, livre ouvert.")
	return " ".join(parts)


static func _equip_text(def: CardDef) -> String:
	var parts: Array[String] = []
	var stats := _equip_stats(def)
	parts.append(kind_label(def) + (" : " + stats if stats != "" else "") + ".")
	if def.lifetime_s > 0.0:
		parts.append("Dure %s après obtention." % Style.format_time(def.lifetime_s))
	parts.append("Bouton « Équiper » (ou double-clic), glisser sur l'emplacement %s, ou d'une touche en favori ; même geste pour la retirer."
			% slot_name(def.equip_slot))
	return " ".join(parts)


static func _passive_text(def: CardDef) -> String:
	if _is_currency(def):
		return "Monnaie : sert à payer chez les marchands. Elle ne se lance pas."
	var tools := _tool_recipes(def)
	if not tools.is_empty():
		return "Passive — gardez-la dans votre livre : %s. Elle ne se lance pas et ne va pas dans la barre rapide." % _recipe_list(tools, "s'en sert pour")
	var parts: Array[String] = []
	var crafts: Array[RecipeDef] = []
	var trades: Array[RecipeDef] = []
	var sold_at: Array[String] = []
	for r in _visible_recipes():
		if not _has_card(r.inputs, def.id):
			continue
		if _is_shop(r.station):
			if _gives_currency(r):
				for n in _shop_keepers(r.station):
					if not sold_at.has(n):
						sold_at.append(n)
			else:
				trades.append(r)
		else:
			crafts.append(r)
	if not crafts.is_empty():
		parts.append(_recipe_list(crafts, "en fait"))
	if not trades.is_empty():
		parts.append("s'échange %s contre %s" % [station_label(trades[0].station), _outputs_text(trades)])
	if not sold_at.is_empty():
		parts.append("se vend chez " + _join(sold_at))
	if parts.is_empty():
		return "Ne s'utilise pas directement : gardez-la dans votre livre (quêtes, échanges)."
	return "%s — %s. Elle ne se lance pas." % [kind_label(def), " ; ".join(parts)]


## « l'établi du boulanger (Blémont) s'en sert pour Farine de blé » ; plusieurs stations séparées par « ; ».
static func _recipe_list(recipes: Array[RecipeDef], verb: String) -> String:
	var by_station: Dictionary = {}
	var order: Array[StringName] = []
	for r in recipes:
		if not by_station.has(r.station):
			by_station[r.station] = [] as Array[RecipeDef]
			order.append(r.station)
		(by_station[r.station] as Array[RecipeDef]).append(r)
	var out: Array[String] = []
	for st in order:
		out.append("%s %s %s" % [station_label(st), verb, _outputs_text(by_station[st])])
	return " ; ".join(out)


static func _outputs_text(recipes: Array[RecipeDef]) -> String:
	var names: Array[String] = []
	for r in recipes:
		for ca: CardAmount in r.outputs:
			if ca == null:
				continue
			var out := Db.card(ca.card_id)
			var n := out.display_name if out != null else String(ca.card_id)
			if not names.has(n):
				names.append(n)
	return _join(names)


static func _join(names: Array[String]) -> String:
	if names.size() > MAX_LISTED:
		return ", ".join(names.slice(0, MAX_LISTED)) + "…"
	return ", ".join(names)


static func _consumption_text(def: CardDef) -> String:
	var t := ""
	if def.charges == 1:
		t = "Consommée à l'usage."
	elif def.charges > 1:
		t = "%d usages par carte." % def.charges
	else:
		t = "Ne s'use pas."
	if def.lifetime_s > 0.0:
		t += " Dure %s après obtention." % Style.format_time(def.lifetime_s)
	if def.cooldown_s > 0.0:
		t += " Recharge %s s." % _num(def.cooldown_s)
	return t


static func _effects_text(def: CardDef) -> String:
	var out: Array[String] = []
	for fx: CardEffect in def.effects:
		var t := _effect_text(fx)
		if t != "":
			out.append(t)
	return ", ".join(out)


static func _effect_text(fx: CardEffect) -> String:
	if fx is HealEffect:
		return "soigne %s PV" % _num((fx as HealEffect).amount)
	if fx is BuffEffect:
		var b := fx as BuffEffect
		return "%s%s %s pendant %s" % ["+" if b.amount >= 0.0 else "", _num(b.amount), STAT_LABELS.get(b.stat, String(b.stat)),
				Style.format_time(b.duration_s)]
	if fx is SpawnProjectileEffect:
		var p := fx as SpawnProjectileEffect
		if p.explosion_radius > 0.0:
			return "projectile, %s dégâts, explose (%s m)" % [_num(p.damage), _num(p.explosion_radius)]
		return "projectile, %s dégâts" % _num(p.damage)
	if fx is GiveCardEffect:
		var g := fx as GiveCardEffect
		var c := Db.card(g.card_id)
		return "donne %s × %s" % [g.count, c.display_name if c != null else String(g.card_id)]
	if fx is ReturnEffect:
		return "vous ramène à votre taverne"
	return ""


static func _equip_stats(def: CardDef) -> String:
	var out: Array[String] = []
	if def.weapon != null:
		out.append("%s dégâts au corps à corps" % _num(def.weapon.damage))
	for key: Variant in def.stat_mods:
		var v := float(def.stat_mods[key])
		out.append("%s%s %s" % ["+" if v >= 0.0 else "", _num(v), STAT_LABELS.get(StringName(str(key)), str(key))])
	return ", ".join(out)


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v)


static func _visible_recipes() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r in Db.all_recipes():
		if r != null and not r.hidden:
			out.append(r)
	return out


## Recettes visibles qui exigent (sans la consommer) une carte portant un tag de def.
static func _tool_recipes(def: CardDef) -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	if def.tags.is_empty():
		return out
	for r in _visible_recipes():
		for t: StringName in r.tool_tags:
			if def.tags.has(t):
				out.append(r)
				break
	return out


static func _has_card(list: Array[CardAmount], card_id: StringName) -> bool:
	for ca: CardAmount in list:
		if ca != null and ca.card_id == card_id:
			return true
	return false


static func _currency_id() -> StringName:
	var w := Db.world()
	return w.currency_card if w != null else &""


static func _is_currency(def: CardDef) -> bool:
	return def.id != &"" and def.id == _currency_id()


static func _gives_currency(r: RecipeDef) -> bool:
	return _has_card(r.outputs, _currency_id())


static func _is_shop(station: StringName) -> bool:
	return not STATION_LABELS.has(station) and not _shop_keepers(station).is_empty()


## PNJ dont le dialogue ouvre le commerce de cette station (OpenTradeAction), par nom.
static func _shop_keepers(station: StringName) -> Array[String]:
	var out: Array[String] = []
	for n in Db.all_npcs():
		if n == null or n.dialogue_id == &"":
			continue
		var d := Db.dialogue(n.dialogue_id)
		if d != null and _dialogue_opens(d, station) and not out.has(n.display_name):
			out.append(n.display_name)
	out.sort()
	return out


static func _dialogue_opens(d: DialogueDef, station: StringName) -> bool:
	for node: DialogueNode in d.nodes:
		if node == null:
			continue
		for ch: DialogueChoice in node.choices:
			if ch == null:
				continue
			for a: Action in ch.actions:
				if a is OpenTradeAction and (a as OpenTradeAction).station_id == station:
					return true
	return false
