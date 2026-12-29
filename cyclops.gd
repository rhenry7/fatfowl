class_name CyclopsEnemy
extends CloudBase
# A giant (cyclops, harpy or surfer). It marches across the screen from right to left, usually with a
# troop of clouds behind it. cloud_spawner.gd creates giants and calls march().

# Sent once, when the giant is killed or has marched off the left side.
signal gone(giant: CyclopsEnemy)

const EnemyHealth := preload("res://enemy_health.gd")
const EXIT_X := -1700.0
# How far a giant that "tilts" leans into its swells, in radians.
const MAX_TILT := 0.3

@onready var animated_sprite: AnimatedSprite2D = $Sprite2D

var _speed := 0.0
var _kill_score := 0
var _weave := 0.0
var _weave_rate := 1.0
var _tilts := false
var _lane_y := 0.0
var _age := 0.0
var _is_gone := false
var _health: Node2D
# The drawing sits away from the node's origin, so movement steers this point instead.
@onready var _center_offset: Vector2 = animated_sprite.position

func _ready() -> void:
	add_to_group("hazard")
	body_entered.connect(_on_body_entered)
	_health = EnemyHealth.new()
	add_child(_health)
	_health.setup(animated_sprite, $CollisionShape2D, 1, true)

# type is an entry of GIANT_TYPES in cloud_spawner.gd.
func march(from: Vector2, speed: float, type: Dictionary) -> void:
	_speed = speed
	_weave = type["weave"]
	_weave_rate = type.get("weave_rate", 1.6)
	_tilts = type.get("tilts", false)
	_kill_score = type["kill_score"]
	_lane_y = from.y
	_health.refill(type["hp"])
	position = from - _center_offset
	animated_sprite.play(Array(animated_sprite.sprite_frames.get_animation_names()).pick_random())

func center() -> Vector2:
	return position + _center_offset

# Where a cloud at this offset should be: it rides the same swells, a little later.
func trail_point(offset: Vector2) -> Vector2:
	return Vector2(center().x + offset.x, _weave_y(_age - offset.x / _speed) + offset.y)

func _weave_y(age: float) -> float:
	return _lane_y + sin(age * _weave_rate) * _weave

func _process(delta: float) -> void:
	_age += delta
	position.x -= _speed * delta
	position.y = _weave_y(_age) - _center_offset.y
	if _tilts:
		# It travels left, so climbing means leaning clockwise.
		animated_sprite.rotation = -cos(_age * _weave_rate) * MAX_TILT
	if center().x < EXIT_X:
		_leave()

func on_hit() -> int:
	if _is_gone or not _health.take_hit():
		return 0
	var bird = get_tree().current_scene.get_node_or_null("Pausable/Bird")
	if bird and bird.has_method("add_kill"):
		bird.add_kill(true)
	ScorePopup.spawn(center(), _kill_score)
	Effects.punch(30.0)
	_leave()
	return _kill_score

func _leave() -> void:
	if _is_gone:
		return
	_is_gone = true
	gone.emit(self)
	queue_free()

func _on_body_entered(body: Node2D) -> void:
	if _is_gone or body.name != "Bird":
		return
	var zapped: AudioStreamPlayer2D = get_tree().current_scene.get_node_or_null("Pausable/Audio/Zapped")
	if zapped != null:
		zapped.play()
	body.take_damage()
