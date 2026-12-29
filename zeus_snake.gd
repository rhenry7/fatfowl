extends Area2D

const FIREBALL_SCENE := preload("res://snake_fireball.tscn")

@export var amplitude: float = 2.0 # how far back the snake goes to the right off the screen
@export var frequency: float = 2.0 # how far to the right

@onready var sprite = $AnimatedSprite2D

const EnemyHealth := preload("res://enemy_health.gd")
# wave_manager.gd sets these before activating it.
var max_hp := 40
var kill_score := 5000
var _health: Node2D

func on_hit() -> int:
	if not visible:
		return 0
	if _health.take_hit():
		var bird = get_tree().current_scene.get_node_or_null("Pausable/Bird")
		if bird and bird.has_method("add_kill"):
			bird.add_kill(true)
		ScorePopup.spawn(global_position, kill_score)
		Effects.punch(40.0)
		deactivate()
		return kill_score
	return 0

func deactivate():
	visible = false
	set_physics_process(false)
	set_process(false)
	collision_layer = 0
	collision_mask = 0
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)

func activate():
	_health.refill(max_hp)
	visible = true
	set_physics_process(true)
	set_process(true)
	collision_layer = 1  # Or whatever your original layer was
	collision_mask = 1   # Or whatever your original mask was
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", false)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	visible = false
	_health = EnemyHealth.new()
	add_child(_health)
	_health.setup(sprite, $CollisionShape2D, max_hp, true)
	sprite.play("default")
	body_entered.connect(_on_body_entered)
	_run_attack_loop()

func _process(delta: float) -> void:
	position.x = position.x + sin(Time.get_ticks_msec() / 1000.0 * frequency) * amplitude

func _run_attack_loop() -> void:
	while true:
		await get_tree().create_timer(3.5, false).timeout
		if not visible:
			continue
		sprite.play("attack")
		await get_tree().create_timer(0.5, false).timeout
		_fire()
		await sprite.animation_finished
		sprite.play("default")

func _fire() -> void:
	if visible:
		for drift in [-170.0, 0.0, 170.0]:
			_spit(drift)

func _spit(drift: float) -> void:
	var fireball = FIREBALL_SCENE.instantiate()
	fireball.get_node("Area2D").drift = drift
	get_parent().add_child(fireball)
	# Offset counters the Area2D + sprite internal positions in snake_fireball.tscn
	# so the fireball visually appears at the snake's mouth
	fireball.global_position = sprite.global_position - Vector2(1000, 396)

func _on_body_entered(body: Node2D) -> void:
	if body.name == "Bird":
		body.take_damage()
