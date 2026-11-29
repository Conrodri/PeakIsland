# Rôle : visuel 3D du livre qui se matérialise et lévite devant le torse ; écoute Book.open_changed — ARCHI §9.1.
# Ouverture : échelle 0 → 1 en appear_s avec léger dépassement, éclat de lumière et d'étincelles, puis lévitation
# (oscillation verticale ± bob_amplitude_m, légère rotation). Fermeture : effet inverse, puis masquage.
# Se relie au Book de son Player (owner de l'instance dans player.tscn) ; visible chez tous les pairs.
# Exécution : client (tous les pairs affichent le livre de chaque joueur). Aucune logique de jeu.
class_name BookVisual
extends Node3D

const MIN_SCALE := 0.001                     # jamais 0 exact : base dégénérée pour la physique et le rendu

@export var appear_s: float = 0.35
@export var bob_amplitude_m: float = 0.03
@export var bob_period_s: float = 2.2
@export var sway_deg: float = 6.0
@export var tilt_deg: float = 12.0
@export var flash_energy: float = 2.5

var _book: Book
var _tween: Tween
var _t: float = 0.0
var _open: bool = false

@onready var _pivot: Node3D = $Pivot
@onready var _flash: OmniLight3D = $Flash
@onready var _sparkles: CPUParticles3D = $Sparkles


func _ready() -> void:
	visible = false
	_pivot.scale = Vector3.ONE * MIN_SCALE
	_flash.light_energy = 0.0
	set_process(false)
	var player := owner as Player
	if player == null:
		return                                   # hors de player.tscn (tests, aperçu) : relié par _bind()
	if player.is_node_ready():
		_bind(player.book)
	else:
		player.ready.connect(_on_player_ready.bind(player), CONNECT_ONE_SHOT)


func _on_player_ready(player: Player) -> void:
	_bind(player.book)


## Relie le visuel à un livre et adopte son état sans animation.
func _bind(book: Book) -> void:
	if _book != null and _book.open_changed.is_connected(_on_open_changed):
		_book.open_changed.disconnect(_on_open_changed)
	_book = book
	if _book == null:
		push_warning("BookVisual : aucun Book à suivre (%s)" % get_path())
		return
	_book.open_changed.connect(_on_open_changed)
	_snap(_book.is_open)


func is_open_shown() -> bool:
	return _open


func _snap(open: bool) -> void:
	if _tween != null:
		_tween.kill()
	_open = open
	visible = open
	_pivot.scale = Vector3.ONE * (1.0 if open else MIN_SCALE)
	set_process(open)


func _on_open_changed(open: bool) -> void:
	if open == _open:
		return
	_open = open
	if _tween != null:
		_tween.kill()
	if not is_inside_tree():
		_snap(open)
		return
	_tween = create_tween()
	if open:
		visible = true
		set_process(true)
		_tween.tween_property(_pivot, "scale", Vector3.ONE, appear_s) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.parallel().tween_property(_flash, "light_energy", flash_energy, appear_s * 0.35)
		_tween.tween_property(_flash, "light_energy", 0.0, appear_s)
		_sparkles.restart()
	else:
		_tween.tween_property(_pivot, "scale", Vector3.ONE * MIN_SCALE, appear_s) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		_tween.parallel().tween_property(_flash, "light_energy", flash_energy * 0.5, appear_s * 0.5)
		_tween.tween_callback(_finish_close)


func _finish_close() -> void:
	_flash.light_energy = 0.0
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_t += delta
	var phase := TAU * _t / maxf(0.1, bob_period_s)
	_pivot.position.y = sin(phase) * bob_amplitude_m
	_pivot.rotation = Vector3(deg_to_rad(-tilt_deg), sin(phase * 0.5) * deg_to_rad(sway_deg), sin(phase) * deg_to_rad(sway_deg * 0.3))
