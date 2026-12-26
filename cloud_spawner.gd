extends Node2D
# Spawns clouds and commands formations. wave_manager.gd decides what each wave contains.
#
# Formations work like Galaga turned on its side: squads swoop in, line up on the right,
# then peel off and dive left at the bird. Roles decide how a cloud dives:
#   bee        dives at the bird, makes a tight U-turn and flies back to its place
#   butterfly  weaves through in wide S-curves
#   leader     dives straight through, bringing up to two butterflies along as escorts.
#              Shoot the leader mid-dive and its escorts blow up with it.

const NORMAL_CLOUD_SCENE = preload("res://cloud_enemies.tscn")
const ADVANCED_CLOUD_SCENE = preload("res://advanced_clouds.tscn")

# speed_scale multiplies the wave's cloud speed. weight is how common the type is.
const CLOUD_TYPES := {
	"happy": {"role": "bee", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 0.9, "hits_required": 1, "kill_score": 100},
	"sad": {"role": "bee", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.0, "hits_required": 1, "kill_score": 100},
	"angry": {"role": "butterfly", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.2, "hits_required": 1, "kill_score": 100},
	"flex": {"role": "butterfly", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.0, "hits_required": 1, "kill_score": 300},
	"spear": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.1, "hits_required": 2, "kill_score": 300},
	"stab": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 2.0, "speed_scale": 1.0, "hits_required": 2, "kill_score": 300},
	"horse": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 1.5, "speed_scale": 0.7, "hits_required": 3, "kill_score": 300},
}

# Just past the right edge of the screen.
@export var spawn_x_min := 1350.0
@export var spawn_x_max := 1650.0
# Fully past the left edge. Advanced clouds are drawn further right, so they need more room.
@export var despawn_x := -1500.0
@export var advanced_despawn_x := -2100.0

const SMALL_SLOT_X := [200.0, 500.0]
const SMALL_SLOT_Y := [0.0, -280.0, 280.0, -560.0, 560.0]
const LARGE_SLOT_X := [880.0]
const LARGE_SLOT_Y := [0.0, -480.0, 480.0]
const SCREEN_CENTER_Y := -129.0
const DIVE_Y_MIN := -780.0
const DIVE_Y_MAX := 500.0
const EXIT_X := -1700.0

const ENTRY_SPEED := 1200.0
const ENTRY_SPACING := 0.25
const SQUAD_GAP := 0.3
# Dives aim this many seconds ahead of where the bird is moving.
const AIM_LEAD := 0.35
# Clouds shake for this long before diving, as a warning.
const WIND_UP_TIME := 0.45
# Each cloud leaves for good after this many dives, so a wave always ends.
const DIVES_PER_CLOUD := 2
const LEADER_CHANCE := 0.4
# Shooting down a diving leader stops new dives for this long.
const BREATHER_TIME := 2.0
# When this few clouds are left they get desperate: faster, with almost no pause.
const DESPERATE_COUNT := 3
const DESPERATE_SPEED := 1.2
const DESPERATE_GAP := 0.7

const BONUS_RIBBON_SIZE := 5
const BONUS_SPEED := 800.0
const BONUS_RIBBONS := [
	[Vector2(900, -1350), Vector2(500, -500), Vector2(-100, 100), Vector2(400, 400), Vector2(1700, 100)],
	[Vector2(900, 1100), Vector2(500, 250), Vector2(-100, -350), Vector2(400, -650), Vector2(1700, -350)],
	[Vector2(1600, -600), Vector2(600, -600), Vector2(0, -129), Vector2(600, 350), Vector2(1700, 350)],
	[Vector2(1600, 350), Vector2(700, 100), Vector2(200, -500), Vector2(-300, 100), Vector2(-1700, -129)],
]

var _slots := {}
var _squads_done := false
var _dive_cooldown := 0.0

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
	if wave.has("squads"):
		await _run_formation(wave, generation)
		return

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

# --- Formations ---

func _run_formation(wave: Dictionary, generation: int) -> void:
	_slots.clear()
	_squads_done = false
	_dive_cooldown = 1.0
	_bring_in_squads(wave, generation)

	const TICK := 0.1
	while generation == _generation:
		await _wait(TICK)
		_dive_cooldown -= TICK
		var alive := _active_enemy_count()
		if _squads_done and alive == 0:
			return
		var desperate := _squads_done and alive <= DESPERATE_COUNT
		var max_divers: int = wave["divers"] + (1 if desperate else 0)
		if _dive_cooldown > 0.0 or _diving_groups() >= max_divers:
			continue
		if _launch_dive(wave["dive_speed"] * (DESPERATE_SPEED if desperate else 1.0), generation):
			_dive_cooldown = DESPERATE_GAP if desperate else randf_range(wave["gap"][0], wave["gap"][1])

func _bring_in_squads(wave: Dictionary, generation: int) -> void:
	var from_top := randf() < 0.5
	for squad in wave["squads"]:
		for type in squad:
			var slot_position = _free_slot(type)
			while slot_position == null:
				await _wait(0.2)
				if generation != _generation:
					return
				slot_position = _free_slot(type)
			_spawn_in_formation(type, slot_position, from_top)
			await _wait(ENTRY_SPACING)
			if generation != _generation:
				return
		from_top = not from_top
		await _wait(SQUAD_GAP)
		if generation != _generation:
			return
	_squads_done = true

func _spawn_in_formation(type: String, slot_position: Vector2, from_top: bool) -> void:
	var config: Dictionary = CLOUD_TYPES[type].duplicate()
	config["enemy_type"] = type
	var cloud: Node = config["scene"].instantiate()
	add_child(cloud)
	cloud.configure(config)
	cloud.role = config["role"]
	cloud.dives_left = DIVES_PER_CLOUD
	cloud.defeated.connect(_on_cloud_defeated)
	_slots[slot_position] = cloud

	# Everyone in a squad follows the same loop, one behind the other.
	var points: Array[Vector2] = [Vector2(1000, -1350), Vector2(600, -650), Vector2(150, -129), Vector2(500, 250)]
	if not from_top:
		for i in points.size():
			points[i].y = 2.0 * SCREEN_CENTER_Y - points[i].y
	points.append(slot_position)
	cloud.enter_formation(points, ENTRY_SPEED)

func _free_slot(type: String) -> Variant:
	var large: bool = CLOUD_TYPES[type]["scene"] == ADVANCED_CLOUD_SCENE
	for x in LARGE_SLOT_X if large else SMALL_SLOT_X:
		for y in LARGE_SLOT_Y if large else SMALL_SLOT_Y:
			var point := Vector2(x, SCREEN_CENTER_Y + y)
			if not is_instance_valid(_slots.get(point)):
				return point
	return null

func _clouds_holding() -> Array:
	return get_children().filter(func(cloud):
		return not cloud.is_queued_for_deletion() and cloud.state == cloud.State.HOLD)

# A leader and its escorts count as one group.
func _diving_groups() -> int:
	return get_children().filter(func(cloud):
		return cloud.state in [cloud.State.WIND_UP, cloud.State.DIVE] and not cloud.is_escort).size()

func _launch_dive(dive_speed: float, generation: int) -> bool:
	var ready_clouds := _clouds_holding()
	if ready_clouds.is_empty():
		return false
	var leaders := ready_clouds.filter(func(cloud): return cloud.role == "leader")
	var others := ready_clouds.filter(func(cloud): return cloud.role != "leader")
	var group := []
	if not leaders.is_empty() and (others.is_empty() or randf() < LEADER_CHANCE):
		var leader = leaders.pick_random()
		var escorts := others.filter(func(cloud): return cloud.role == "butterfly")
		escorts.sort_custom(func(a, b): return absf(a.slot.y - leader.slot.y) < absf(b.slot.y - leader.slot.y))
		group = [leader] + escorts.slice(0, 2)
	else:
		group = [others.pick_random()]
	_dive_group(group, dive_speed, generation)
	return true

func _dive_group(group: Array, dive_speed: float, generation: int) -> void:
	for i in group.size():
		group[i].wind_up(i > 0)
	await _wait(WIND_UP_TIME)
	if generation != _generation:
		return

	# Aim once, now. The dive does not steer after this.
	var bird := get_parent().get_node("Bird")
	var target: Vector2 = bird.get_node("CollisionShape2D").global_position + bird.velocity * AIM_LEAD
	# x2 points for a diving cloud, x4 for a leader with one escort, x8 with two.
	var multiplier := int(pow(2, group.size()))
	for i in group.size():
		var cloud = group[i]
		if not is_instance_valid(cloud) or cloud.is_queued_for_deletion():
			continue
		var role: String = "leader" if i > 0 else cloud.role
		var points := _dive_points(role, cloud.slot, target, cloud.dives_left <= 1)
		if i > 0:
			cloud.leader = group[0]
			# Escorts fly above and below the leader, slightly behind, in a V.
			for p in range(1, points.size()):
				points[p] += Vector2(160, -280 if i == 1 else 280)
		cloud.dive(points, dive_speed, multiplier if i == 0 else 2)

func _dive_points(role: String, from: Vector2, target: Vector2, last_dive: bool) -> Array[Vector2]:
	var x := clampf(target.x, -1000.0, from.x - 400.0)
	var y := clampf(target.y, DIVE_Y_MIN, DIVE_Y_MAX)
	var run := from.x - x
	# Turn towards whichever half of the screen has more room.
	var side := 1.0 if y < SCREEN_CENTER_Y else -1.0
	match role:
		"bee":
			var turn_x := maxf(x - 200.0, -1100.0)
			var points: Array[Vector2] = [from, Vector2(from.x - run * 0.35, lerpf(from.y, y, 0.6)), Vector2(x + 250, y), Vector2(turn_x, y)]
			if last_dive:
				points.append(Vector2(EXIT_X, y))
			else:
				points.append(Vector2(turn_x - 100, y + side * 170))
				points.append(Vector2(turn_x + 80, y + side * 340))
				points.append(from)
			return points
		"butterfly":
			return [from, Vector2(from.x - run * 0.3, clampf(y - side * 320, DIVE_Y_MIN, DIVE_Y_MAX)),
				Vector2(from.x - run * 0.65, clampf(y + side * 320, DIVE_Y_MIN, DIVE_Y_MAX)),
				Vector2(x, y), Vector2(EXIT_X, y - side * 200)]
	return [from, Vector2(from.x - run * 0.4, lerpf(from.y, y, 0.7)), Vector2(x, y), Vector2(EXIT_X, y)]

func _on_cloud_defeated(cloud: Node) -> void:
	if cloud.role == "leader" and cloud.state == cloud.State.DIVE:
		_dive_cooldown = maxf(_dive_cooldown, BREATHER_TIME)
		Effects.punch()
		for other in get_children():
			if other != cloud and other.leader == cloud and other.state == cloud.State.DIVE:
				other.blow_up.call_deferred()

# --- Bonus round ---

# Ribbons of harmless clouds sweep through for target practice. Returns how many were hit.
func run_bonus() -> int:
	_generation += 1
	var generation := _generation
	var score := {"hits": 0}
	for ribbon in BONUS_RIBBONS:
		var type: String = ["happy", "sad", "angry"].pick_random()
		var points: Array[Vector2] = []
		points.assign(ribbon)
		for i in BONUS_RIBBON_SIZE:
			var config: Dictionary = CLOUD_TYPES[type].duplicate()
			config["enemy_type"] = type
			var cloud: Node = config["scene"].instantiate()
			add_child(cloud)
			cloud.configure(config)
			cloud.monitoring = false # cannot touch the bird
			cloud.defeated.connect(func(_cloud): score["hits"] += 1)
			cloud.dive(points, BONUS_SPEED, 1)
			await _wait(ENTRY_SPACING)
			if generation != _generation:
				return score["hits"]
		await _wait(1.2)
	while generation == _generation and _active_enemy_count() > 0:
		await get_tree().process_frame
	return score["hits"]

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

# --- Simple fly-by clouds ---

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
