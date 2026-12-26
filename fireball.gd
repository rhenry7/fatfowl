extends Area2D

const SCREEN_RIGHT_X := 1200.0

@export var speed = 600
var _spent := false
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	sprite.play("fire")
	area_entered.connect(_on_area_entered)

func _physics_process(delta):
	position += transform.x * speed * delta
	if global_position.x > SCREEN_RIGHT_X and not _spent:
		_spent = true
		get_tree().current_scene.get_node("Pausable/Bird").shot_missed()
		_free_projectile()

func _on_area_entered(area: Area2D) -> void:
	if not area.has_method("on_hit") and not area.has_node("VulnerableArea"):
		return
	if _spent:
		return
	_spent = true

	var coin_bonus := 100
	if area.has_method("on_hit"):
		var result = await area.on_hit()
		if result is int:
			coin_bonus = result
	else:
		area.queue_free()

	var bird = get_tree().current_scene.get_node("Pausable/Bird")
	if bird.has_method("add_coin"):
		bird.add_coin(coin_bonus)

	_free_projectile()

func _free_projectile() -> void:
	var projectile_root := get_parent()
	if projectile_root and projectile_root != self:
		projectile_root.queue_free()
	else:
		queue_free()
