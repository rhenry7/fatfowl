class_name CyclopsEnemy
extends CloudBase
# A giant (cyclops or harpy). It marches across the screen from right to left, usually with a
# troop of clouds behind it. cloud_spawner.gd creates giants and calls march().

# Sent once, when the giant is killed or has marched off the left side.
signal gone(giant: CyclopsEnemy)

const EnemyHealth := preload("res://enemy_health.gd")
const EXIT_X := -1700.0
const WEAVE_RATE := 1.6

@onready var animated_sprite: AnimatedSprite2D = $Sprite2D

var _speed := 0.0
var _kill_score := 0
var _weave := 0.0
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

# weave is how far it swings up and down on the way, in pixels.
func march(from: Vector2, speed: float, weave: float, hit_points: int, kill_score: int) -> void:
	_speed = speed
	_weave = weave
	_kill_score = kill_score
	_lane_y = from.y
	_health.refill(hit_points)
	position = from - _center_offset
	animated_sprite.play(Array(animated_sprite.sprite_frames.get_animation_names()).pick_random())

func center() -> Vector2:
	return position + _center_offset

func _process(delta: float) -> void:
	_age += delta
	position.x -= _speed * delta
	position.y = _lane_y + sin(_age * WEAVE_RATE) * _weave - _center_offset.y
	if center().x < EXIT_X:
		_leave()

func on_hit() -> int:
	if _is_gone or not _health.take_hit():
		return 0
	var bird = get_tree().current_scene.get_node_or_null("Pausable/Bird")
	if bird and bird.has_method("add_kill"):
		bird.add_kill()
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
