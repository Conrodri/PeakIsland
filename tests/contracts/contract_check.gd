# Rôle : outil de vérification d'API pour les tests de contrats (méthodes, signaux, propriétés, arité).
# Exécution : lanceur de tests headless.
extends RefCounted


## Vérifie sur obj : méthodes « nom:arité », signaux « nom:arité », propriétés « nom ».
## Renvoie la liste des écarts (vide = conforme).
static func api(obj: Object, label: String, methods: Array, signals: Array, props: Array) -> Array[String]:
	var errors: Array[String] = []
	var method_args: Dictionary = {}
	for m: Dictionary in obj.get_method_list():
		method_args[m["name"]] = (m["args"] as Array).size()
	var signal_args: Dictionary = {}
	for s: Dictionary in obj.get_signal_list():
		signal_args[s["name"]] = (s["args"] as Array).size()
	for spec: String in methods:
		var parts := spec.split(":")
		var n := parts[0]
		if not obj.has_method(n):
			errors.append("%s.%s() absente" % [label, n])
		elif parts.size() > 1 and int(method_args.get(n, -1)) != int(parts[1]):
			errors.append("%s.%s() : %d paramètre(s) au lieu de %s" % [label, n, int(method_args.get(n, -1)), parts[1]])
	for spec: String in signals:
		var parts := spec.split(":")
		var n := parts[0]
		if not obj.has_signal(n):
			errors.append("signal %s.%s absent" % [label, n])
		elif parts.size() > 1 and int(signal_args.get(n, -1)) != int(parts[1]):
			errors.append("signal %s.%s : %d argument(s) au lieu de %s" % [label, n, int(signal_args.get(n, -1)), parts[1]])
	for p: String in props:
		if not (p in obj):
			errors.append("%s.%s (propriété) absente" % [label, p])
	return errors
