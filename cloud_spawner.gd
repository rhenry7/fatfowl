extends Node2D
# Spawns clouds. wave_manager.gd decides how many, which types and how fast.

const NORMAL_CLOUD_SCENE = preload("res://cloud_enemies.tscn")
const ADVANCED_CLOUD_SCENE = preload("res://advanced_clouds.tscn")

# speed_scale multiplies the wave's cloud speed. weight is how common the type is.
const CLOUD_TYPES := {
	"happy": {"scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 0.9, "hits_required": 1, "kill_score": 100},
	"sad": {"scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.0, "hits_required": 1, "kill_score": 100},
	"angry": {"scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.2, "hits_required": 1, "kill_score": 100},
	"flex": {"scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.0, "hits_required": 1, "kill_score": 300},
	"spear": {"scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.1, "hits_required": 2, "kill_score": 300},
	"stab": {"scene": ADVANCED_CLOUD_SCENE, "weight": 2.0, "speed_scale": 1.0, "hits_required": 2, "kill_score": 300},
	"horse": {"scene": ADVANCED_CLOUD_SCENE, "weight": 1.5, "speed_scale": 0.7, "hits_required": 3, "kill_score": 300},
}

# Just past the right edge of the screen.
@export var spawn_x_min := 1350.0
@export var spawn_x_max := 1650.0
# Fully past the left edge. Advanced clouds are drawn further right, so they need more room.
@export var despawn_x := -1500.0
@export var advanced_despawn_x := -2100.0

# Goes up whenever a wave starts or is stopped, so an old wave knows to quit.
var _generation := 0

func _ready() -> void:
	# The scene still has three hand-placed clouds from an older version.
	for child in get_children():
		child.queue_free()

# Sends one wave of clouds and returns once every cloud has been killed or has flown past.
func run_wave(wave: Dictionary) -> void:
	_generation += 1
	var generation := _generation

	for i in range(int(wave["count"])):
		while generation == _generation and _active_enemy_count() >= int(wave["max_active"]):
			await get_tree().process_frame
		if generation != _generation:
			return
		_spawn_enemy(wave)
		await get_tree().create_timer(randf_range(wave["gap"][0], wave["gap"][1]), false).timeout

	while generation == _generation and _active_enemy_count() > 0:
		await get_tree().process_frame

func stop() -> void:
	_generation += 1

func _spawn_enemy(wave: Dictionary) -> void:
	var type := _pick_enemy_type(wave["clouds"])
	var config: Dictionary = CLOUD_TYPES[type].duplicate()
	config["enemy_type"] = type
	config["min_speed"] = wave["speed"][0] * config["speed_scale"]
	config["max_speed"] = wave["speed"][1] * config["speed_scale"]
	config["spawn_x_min"] = spawn_x_min
	config["spawn_x_max"] = spawn_x_max
	config["despawn_x"] = advanced_despawn_x if config["scene"] == ADVANCED_CLOUD_SCENE else despawn_x

	var enemy: Node = config["scene"].instantiate()
	add_child(enemy)
	enemy.configure(config)

func _active_enemy_count() -> int:
	var count := 0
	for child in get_children():
		if not child.is_queued_for_deletion():
			count += 1
	return count

func _pick_enemy_type(types: Array) -> String:
	var total_weight := 0.0
	for type in types:
		total_weight += CLOUD_TYPES[type]["weight"]

	var roll := randf() * total_weight
	for type in types:
		roll -= CLOUD_TYPES[type]["weight"]
		if roll <= 0.0:
			return type
	return types.back()
