extends CloudBase
# A cloud either flies straight across the screen (FLY_BY) or belongs to a formation.
# Formation clouds are given orders by cloud_spawner.gd: enter, hold, wind up, dive.

signal defeated(cloud: Node)

enum State { FLY_BY, ENTER, HOLD, WIND_UP, DIVE }

const BOB_HEIGHT := 25.0
const OFFSCREEN_RIGHT_X := 1600.0
# Kills this close to the bird are worth double.
const CLOSE_RANGE := 550.0
const HURT_TINT := Color(0.72, 0.6, 1.0)

@export_enum("angry", "happy", "sad", "horse", "stab", "spear", "flex") var enemy_type := "angry"
@export var min_speed := 10.0
@export var max_speed := 2000.0
@export var spawn_speed_bonus := 0.0
@export var spawn_x_min := 1000.0
@export var spawn_x_max := 3200.0
@export var despawn_x := -2500.0
@export var hits_required: int = 1
@export var kill_score: int = 100

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var speed := 0.0
var _hit_count: int = 0

var state := State.FLY_BY
var role := "bee"
var slot := Vector2.ZERO
var dives_left := 0
var is_escort := false
# The leader this cloud is escorting, if any.
var leader: Node
var _path: Curve2D
var _path_distance := 0.0
var _path_speed := 0.0
var _dive_multiplier := 1
# Sprites are drawn away from the node's origin, so paths steer this point instead.
@onready var _center_offset: Vector2 = $CollisionShape2D.position

func _ready() -> void:
	add_to_group("hazard")
	body_entered.connect(_on_body_entered)
	cache_sprite_y_bounds()
	_apply_spawn_settings()

func configure(config: Dictionary) -> void:
	enemy_type = str(config.get("enemy_type", enemy_type))
	min_speed = float(config.get("min_speed", min_speed))
	max_speed = float(config.get("max_speed", max_speed))
	spawn_speed_bonus = float(config.get("spawn_speed_bonus", spawn_speed_bonus))
	spawn_x_min = float(config.get("spawn_x_min", spawn_x_min))
	spawn_x_max = float(config.get("spawn_x_max", spawn_x_max))
	despawn_x = float(config.get("despawn_x", despawn_x))
	hits_required = int(config.get("hits_required", hits_required))
	kill_score = int(config.get("kill_score", kill_score))
	_hit_count = 0
	_apply_spawn_settings()

func _apply_spawn_settings() -> void:
	if not is_inside_tree():
		return
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(enemy_type):
		animated_sprite.play(enemy_type)
	speed_increase_loop()
	position.x = randf_range(spawn_x_min, spawn_x_max)
	position.y = screen_y()
	visible = true
	monitoring = true
	monitorable = true
	set_process(true)
	set_physics_process(false)

	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", false)

func _process(delta: float) -> void:
	match state:
		State.FLY_BY:
			position.x -= speed * delta
			if position.x < despawn_x:
				queue_free()
		State.HOLD:
			var bob := Vector2(0, sin(Time.get_ticks_msec() / 600.0) * BOB_HEIGHT)
			set_center(center().lerp(slot + bob, minf(8.0 * delta, 1.0)))
		State.WIND_UP:
			set_center(slot + Vector2(randf_range(-10, 10), randf_range(-10, 10)))
		State.ENTER, State.DIVE:
			_follow_path(delta)

# --- Formation orders ---

func center() -> Vector2:
	return position + _center_offset

func set_center(point: Vector2) -> void:
	position = point - _center_offset

func enter_formation(points: Array[Vector2], move_speed: float) -> void:
	slot = points.back()
	state = State.ENTER
	_start_path(points, move_speed)

func wind_up(as_escort: bool) -> void:
	state = State.WIND_UP
	is_escort = as_escort

# The path is fixed from here on, so the player can bait a dive and dodge it.
func dive(points: Array[Vector2], move_speed: float, score_multiplier: int) -> void:
	state = State.DIVE
	dives_left -= 1
	_dive_multiplier = score_multiplier
	_start_path(points, move_speed)

func _start_path(points: Array[Vector2], move_speed: float) -> void:
	_path = Curve2D.new()
	for i in points.size():
		var tangent := Vector2.ZERO
		if i > 0 and i < points.size() - 1:
			tangent = (points[i + 1] - points[i - 1]) / 6.0
		_path.add_point(points[i], -tangent, tangent)
	_path_distance = 0.0
	_path_speed = move_speed
	set_center(points[0])

func _follow_path(delta: float) -> void:
	_path_distance += _path_speed * delta
	set_center(_path.sample_baked(_path_distance))
	if _path_distance < _path.get_baked_length():
		return
	if state == State.ENTER or center().distance_to(slot) < 5.0:
		state = State.HOLD
	elif dives_left > 0:
		# Left the screen: come back in from the right and rejoin the formation.
		state = State.ENTER
		_start_path([Vector2(OFFSCREEN_RIGHT_X, slot.y), slot], _path_speed)
	else:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body.name != "Bird":
		return

	var zapped = get_tree().current_scene.get_node("Pausable/Audio/Zapped")
	zapped.play()
	body.take_damage()
	_disable_and_remove()

func on_hit() -> int:
	_hit_count += 1
	if _hit_count < hits_required:
		modulate = HURT_TINT
		return 0
	return _die()

# Used when an escort is caught in its leader's explosion.
func blow_up() -> void:
	var bird = get_tree().current_scene.get_node("Pausable/Bird")
	bird.add_coin(_die())

func _die() -> int:
	_hit_count = 0
	var points := kill_score * (_dive_multiplier if state == State.DIVE else 1)
	var kill_pos := global_position
	var bird = get_tree().current_scene.get_node_or_null("Pausable/Bird")
	if bird and bird.has_method("add_kill"):
		bird.add_kill()
		if bird.get_node("CollisionShape2D").global_position.distance_to(center()) < CLOSE_RANGE:
			points *= 2
	ScorePopup.spawn(kill_pos, points)
	defeated.emit(self)
	_disable_and_remove()
	return points

func _disable_and_remove() -> void:
	visible = false
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	set_process(false)
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
	call_deferred("queue_free")

func speed_increase_loop() -> void:
	_apply_spawn_speed()

func _apply_spawn_speed() -> void:
	var effective_min_speed := min_speed + spawn_speed_bonus
	var effective_max_speed := max_speed + spawn_speed_bonus
	speed = randf_range(effective_min_speed, effective_max_speed)
	print("current speed", speed)
