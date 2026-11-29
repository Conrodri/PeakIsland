# Rôle : effet de carte — bonus temporaire de amount sur la statistique stat pendant duration_s — ARCHI §5.1.
# Exécution : serveur (apply). Corps rempli par T5.
class_name BuffEffect
extends CardEffect

@export var stat: StringName
@export var amount: float = 0.0
@export var duration_s: float = 30.0


func apply(ctx: EffectContext) -> bool:
	return false
