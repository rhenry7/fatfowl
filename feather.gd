# Falling health pickup that continuously loops on screen
extends Area2D

# === Export Variables (adjustable in Inspector) ===
@export var fall_speed: float = 500.0  # Pixels per second the feather falls
@export var bottom_limit: float = 2000.0  # Y position where feather respawns if missed
@export var respawn_wait: float = 75.0  # Seconds until the next feather, whether caught or missed
@onready var animated_sprite = $Feather  # Reference to the animated sprite
@onready var collision = $CollisionShape2D
var _respawning := false

func _ready():
	# Set initial starting position
	position.x = 2000
	position.y = -3000
	
	# Connect the collision signal to detect when player touches feather
	body_entered.connect(_on_body_entered)
	
	# Start playing the falling animation
	if animated_sprite:
		animated_sprite.play("falling")

func _process(delta: float) -> void:
	if _respawning:
		return
	position.y += fall_speed * delta
	if position.y > bottom_limit:
		respawn()

func respawn() -> void:
	_respawning = true
	position.y = -5000
	await get_tree().create_timer(respawn_wait, false).timeout
	# The drawing sits about 1600 left of the node, so this range is on screen.
	position.x = randf_range(400, 2000)
	# Just above the top edge
	position.y = -1300
	_respawning = false

func _on_body_entered(body):
	if _respawning or not body.is_in_group("player"):
		return
	body.heal(1)
	get_tree().current_scene.get_node("Pausable/Audio/Bloop").play()
	respawn()
