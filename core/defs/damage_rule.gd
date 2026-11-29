# Rôle : règle de dégâts reçus par zone et tags — ARCHI §5.6, §11.
# Exécution : les deux (donnée chargée par Db sur chaque pair ; appliquée par le serveur).
class_name DamageRule
extends Resource

@export var zone: StringName                        # &"" = toute zone
@export var required_tags: Array[StringName] = []   # tous requis dans DamageInfo.tags
@export var multiplier: float = 1.0
@export var instakill: bool = false
