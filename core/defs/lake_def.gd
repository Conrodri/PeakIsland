# Rôle : lac d'un site — dépression creusée dans le terrain aplani (WorldGen), rive en ellipse — ARCHI §5.7, §15.
# Le plan d'eau lui-même est posé par la scène du site, à la hauteur du sol aplani : la dépression est sous lui.
# Exécution : les deux (donnée chargée par Db sur chaque pair).
class_name LakeDef
extends Resource

@export var offset: Vector2                      # centre relatif au centre du site (x, z)
@export var radii: Vector2 = Vector2(20, 20)     # demi-axes x, z de la rive (m)
@export var depth: float = 3.0                   # profondeur au fond (m sous le sol aplani)
@export var shore_width: float = 10.0            # m de pente entre la rive et le fond
@export var beach_width: float = 5.0             # bande de sable autour de la rive (m)
