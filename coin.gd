# Falling health pickup that continuously loops on screen
extends Area2D

# === Export Variables (adjustable in Inspector) ===
@export var health_amount: int = 20  # Amount of health/hearts to give player
@export var fall_speed: float = 100.0  # Pixels per second the feather falls
@export var bottom_limit: float = 1400.0  # Y position where feather respawns if missed
@onready var animated_sprite = $Coin  # Reference to the animated sprite
@onready var collision = $CoinShape

# How common each coin is. Rubies give an extra shot, so they are rare.
var coin_weights = {"Gold": 6, "Silver": 3, "Ruby": 1}
var coin_type = "Silver"
func _ready():
	_randomize_coin()
	# Set initial starting position
	position.x = 2000
	position.y = -3000
	
	# Connect the collision signal to detect when player touches feather
	body_entered.connect(_on_body_entered)
	
	# Start playing the falling animation
	if animated_sprite:
		_randomize_coin()

func _process(delta: float) -> void:
	# Move feather downward each frame
	position.y += fall_speed * delta
	# Check if feather has fallen past the bottom of the screen
	if position.y > bottom_limit:
		respawn()

func respawn() -> void:
	# Reset feather to top of screen
	position.y = -2000
	position.x = randf_range(400, 2000)
	_randomize_coin()
	await get_tree().create_timer(0.5).timeout
	# Randomize horizontal position for variety 

func _randomize_coin() -> void:
	coin_type = coin_weights.keys()[RandomNumberGenerator.new().rand_weighted(coin_weights.values())]
	animated_sprite.play(coin_type)
	
func _on_body_entered(body):
	var pos: Vector2 = collision.global_position
	# Check if the object that collided is the player
	# call_deferred(collision).disabled = true
	if body.is_in_group("player"):
		# Check if player has a heal method
		if body.has_method("add_coin"):
			# Give player 1 heart (change to health_amount if you want to use the export variable)
			if coin_type == "Gold":
				body.add_coin(5_000)
				ScorePopup.spawn(pos, 5_000)
				respawn()
			elif coin_type == "Ruby":
				body.add_max_shots()
				ScorePopup.spawn(pos, "Extra Shot")
				respawn()
			else: # else will be Silver
				body.add_flap_strength(100.0)
				ScorePopup.spawn(pos, "Flight Bonus")
				respawn()
			get_tree().current_scene.get_node("Pausable/Audio/Coin").play()

		# Respawn feather at top immediately after collection
