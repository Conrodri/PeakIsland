# Rôle : conversion Variant <-> valeurs JSON pour Save (Vector3, StringName, clés non texte) — ARCHI §16.
# Exécution : serveur.
# Encodage : Vector3 -> {"__t": "v3", "x", "y", "z"} ; StringName -> {"__t": "sn", "v"} ;
# Dictionary à clés non texte -> {"__t": "dict", "pairs": [[k, v], ...]}. Au décodage, un nombre entier est
# rendu en int (JSON n'a qu'un type numérique) ; les tableaux deviennent des Array non typés.
extends RefCounted

const TAG := "__t"


static func encode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR3:
			var p := v as Vector3
			return {TAG: "v3", "x": p.x, "y": p.y, "z": p.z}
		TYPE_STRING_NAME:
			return {TAG: "sn", "v": String(v)}
		TYPE_DICTIONARY:
			var d := v as Dictionary
			var all_text := true
			for k: Variant in d:
				if typeof(k) != TYPE_STRING:
					all_text = false
					break
			if all_text:
				var out: Dictionary = {}
				for k: Variant in d:
					out[k] = encode(d[k])
				return out
			var pairs: Array = []
			for k: Variant in d:
				pairs.append([encode(k), encode(d[k])])
			return {TAG: "dict", "pairs": pairs}
		TYPE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
		TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var arr: Array = []
			for e: Variant in v:
				arr.append(encode(e))
			return arr
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return v
		_:
			push_error("SaveJson.encode : type non pris en charge (%s) %s, valeur remplacée par null" % [type_string(typeof(v)), v])
			return null


static func decode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var d := v as Dictionary
			var tag: Variant = d.get(TAG)
			if tag == "v3":
				return Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0)))
			if tag == "sn":
				return StringName(str(d.get("v", "")))
			if tag == "dict":
				var out: Dictionary = {}
				for pair: Variant in d.get("pairs", []):
					if pair is Array and (pair as Array).size() == 2:
						out[decode(pair[0])] = decode(pair[1])
					else:
						push_warning("SaveJson.decode : paire de dictionnaire invalide %s, écartée" % [pair])
				return out
			var res: Dictionary = {}
			for k: Variant in d:
				res[k] = decode(d[k])
			return res
		TYPE_ARRAY:
			var arr: Array = []
			for e: Variant in v:
				arr.append(decode(e))
			return arr
		TYPE_FLOAT:
			var f := v as float
			if is_finite(f) and f == floorf(f) and absf(f) < 9.0e15:
				return int(f)
			return f
		_:
			return v
