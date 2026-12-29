extends Node2D
# Spawns clouds and commands formations. wave_manager.gd decides what each wave contains.
#
# Formations work like Galaga turned on its side: squads swoop in, line up on the right,
# then peel off and dive left at the bird. Roles decide how a cloud dives:
#   bee        dives at the bird, makes a tight U-turn and flies back to its place
#   butterfly  weaves through in wide S-curves
#   leader     dives straight through, bringing up to two weaker clouds along as escorts.
#              Shoot the leader mid-dive and its escorts blow up with it.
# Bees line up in front and shield the butterflies, which shield the leaders.
# A flex cloud splits into two small ones when it is shot.
#
# Each squad is a list of cloud types that flies in single file, so list the strongest first
# and the weaker ones follow it in. Giants (cyclopes, harpies and surfers) outrank every cloud: they
# arrive before the squads and march across the screen with their own troop behind them.
# When a giant falls or leaves, its troop joins the formation.

const NORMAL_CLOUD_SCENE = preload("res://cloud_enemies.tscn")
const ADVANCED_CLOUD_SCENE = preload("res://advanced_clouds.tscn")

# speed_scale multiplies the wave's cloud speed or dive speed. weight is how common the type is.
# tint is optional and colours the drawing (multiplied, so white changes nothing).
const CLOUD_TYPES := {
	"happy": {"role": "bee", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 0.9, "hits_required": 1, "kill_score": 100},
	"sad": {"role": "bee", "tint": Color(1.0, 0.83, 1.05), "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.0, "hits_required": 2, "kill_score": 100},
	"angry": {"role": "butterfly", "tint": Color(1.0, 0.54, 0.56), "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.2, "hits_required": 2, "kill_score": 100},
	"flex": {"role": "butterfly", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.0, "hits_required": 3, "kill_score": 300},
	"spear": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.1, "hits_required": 5, "kill_score": 300},
	"stab": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 2.0, "speed_scale": 1.25, "hits_required": 5, "kill_score": 300},
	"horse": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 1.5, "speed_scale": 0.7, "hits_required": 8, "kill_score": 600},
}

# speed is in pixels per second at GIANT_BASE_DIVE_SPEED; waves with faster dives have faster giants.
# weave is how far it swings up and down on the way, in pixels, and weave_rate how quickly.
# single_file puts the troop in one line behind it instead of in pairs.
const GIANT_TYPES := {
	"cyclops": {"scene": preload("res://cyclops.tscn"), "speed": 150.0, "weave": 0.0, "hp": 20, "kill_score": 2000},
	"harpy": {"scene": preload("res://harpy.tscn"), "speed": 240.0, "weave": 170.0, "hp": 14, "kill_score": 2000},
	"surfer": {"scene": preload("res://surfer.tscn"), "speed": 320.0, "weave": 280.0, "weave_rate": 1.2,
		"tilts": true, "single_file": true, "hp": 9, "kill_score": 1500},
}
const GIANT_BASE_DIVE_SPEED := 540.0
const GIANT_START_X := 1500.0
# Distance between one giant and the next, so there is always room to fly around them.
const GIANT_SPACING := 1000.0
const GIANT_LANE_OFFSET := 290.0
# The squads wait until the first giant is dead or has marched past this point.
const GIANT_PASSED_X := 250.0
# A troop follows behind its giant.
const TROOP_GAP_X := 520.0
const TROOP_STEP_X := 300.0
const TROOP_OFFSET_Y := 170.0

# Just past the right edge of the screen.
@export var spawn_x_min := 1350.0
@export var spawn_x_max := 1650.0
# Fully past the left edge. Advanced clouds are drawn further right, so they need more room.
@export var despawn_x := -1500.0
@export var advanced_despawn_x := -2100.0

@onready var _giant_parent: Node = get_parent().get_node("RoamingEnemies")

const BEE_SLOT_X := [200.0, 500.0]
const BUTTERFLY_SLOT_X := [500.0, 200.0]
const SMALL_SLOT_Y := [0.0, -280.0, 280.0, -560.0, 560.0]
const LARGE_SLOT_X := [880.0]
const LARGE_SLOT_Y := [0.0, -480.0, 480.0]
const SCREEN_CENTER_Y := -129.0

const SPLIT_SPEED := 600.0
const DIVE_Y_MIN := -780.0
const DIVE_Y_MAX := 500.0
const EXIT_X := -1700.0

const ENTRY_SPEED := 1200.0
const ENTRY_SPACING := 0.25
const LARGE_ENTRY_SPACING := 0.55
const SQUAD_GAP := 0.3
# Dives aim this many seconds ahead of where the bird is moving.
const AIM_LEAD := 0.35
# Clouds shake for this long before diving, as a warning.
const WIND_UP_TIME := 0.45
# Each cloud leaves for good after this many dives, so a wave always ends.
const DIVES_PER_CLOUD := 3
const LEADER_CHANCE := 0.4
const MAX_ESCORTS := 2
# No cloud dives faster than this, however late the wave or quick the cloud.
const MAX_DIVE_SPEED := 1000.0
# Shooting down a diving leader stops new dives for this long.
const BREATHER_TIME := 2.0
# When this few clouds are left they get desperate: faster, with almost no pause.
const DESPERATE_COUNT := 3
const DESPERATE_GAP := 0.7
# As a group of clouds thins out, dives speed up and the pauses shrink, up to these.
const THINNED_SPEED := 1.2
const THINNED_GAP := 0.55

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
var _giants_done := false
var _giants: Array[CyclopsEnemy] = []
var _most_alive := 0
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
	for giant in _giants:
		giant.queue_free()
	_giants.clear()

# --- Formations ---

func _run_formation(wave: Dictionary, generation: int) -> void:
	_slots.clear()
	_squads_done = false
	_giants_done = false
	_most_alive = 0
	_dive_cooldown = 1.0
	_bring_in_giants(wave, generation)
	_bring_in_squads(wave, generation)

	const TICK := 0.1
	while generation == _generation:
		await _wait(TICK)
		_dive_cooldown -= TICK
		var alive := _active_enemy_count()
		var all_arrived := _squads_done and _giants_done
		if all_arrived and alive == 0 and _giants.is_empty():
			return
		_most_alive = maxi(_most_alive, alive)
		var thinned := 1.0 - float(alive) / maxi(_most_alive, 1)
		var desperate := all_arrived and alive <= DESPERATE_COUNT
		var max_divers: int = wave["divers"] + (1 if desperate else 0)
		if _dive_cooldown > 0.0 or _diving_groups() >= max_divers:
			continue
		if _launch_dive(wave["dive_speed"] * lerpf(1.0, THINNED_SPEED, thinned), generation):
			_dive_cooldown = randf_range(wave["gap"][0], wave["gap"][1]) * lerpf(1.0, THINNED_GAP, thinned)
			if desperate:
				_dive_cooldown = DESPERATE_GAP

# Squads take turns coming from the top, the bottom, and both sides at once.
func _bring_in_squads(wave: Dictionary, generation: int) -> void:
	if wave.has("giants"):
		var first := _giants[0]
		while is_instance_valid(first) and first.center().x > GIANT_PASSED_X:
			await _wait(0.1)
			if generation != _generation:
				return
	var shields: bool = wave.get("shields", false)
	var entrance := randi() % 3
	for squad in wave["squads"]:
		for i in squad.size():
			var type: String = squad[i]
			var slot_position = _free_slot(type)
			while slot_position == null:
				await _wait(0.2)
				if generation != _generation:
					return
				slot_position = _free_slot(type)
			var from_top: bool = entrance == 0 or (entrance == 2 and i % 2 == 0)
			_spawn_in_formation(type, slot_position, from_top, shields)
			await _wait(LARGE_ENTRY_SPACING if _is_large(type) else ENTRY_SPACING)
			if generation != _generation:
				return
		entrance = (entrance + 1) % 3
		await _wait(SQUAD_GAP)
		if generation != _generation:
			return
	_squads_done = true

func _create_cloud(type: String, shields: bool) -> Node:
	var config: Dictionary = CLOUD_TYPES[type].duplicate()
	config["enemy_type"] = type
	var cloud: Node = config["scene"].instantiate()
	add_child(cloud)
	cloud.configure(config)
	cloud.role = config["role"]
	cloud.dives_left = DIVES_PER_CLOUD
	cloud.shielded = shields and config["role"] == "leader"
	cloud.defeated.connect(_on_cloud_defeated)
	return cloud

func _spawn_in_formation(type: String, slot_position: Vector2, from_top: bool, shields: bool) -> void:
	var cloud := _create_cloud(type, shields)
	_slots[slot_position] = cloud

	# Everyone in a squad follows the same loop, one behind the other.
	var points: Array[Vector2] = [Vector2(1000, -1350), Vector2(600, -650), Vector2(150, -129), Vector2(500, 250)]
	if not from_top:
		for i in points.size():
			points[i].y = 2.0 * SCREEN_CENTER_Y - points[i].y
	points.append(slot_position)
	cloud.enter_formation(points, slot_position, ENTRY_SPEED)

# --- Giants ---

func _bring_in_giants(wave: Dictionary, generation: int) -> void:
	var side := 1.0 if randf() < 0.5 else -1.0
	var pace: float = wave["dive_speed"] / GIANT_BASE_DIVE_SPEED
	var queue := []
	for group in wave.get("giants", []):
		for i in int(group["count"]):
			queue.append(group)
	for i in queue.size():
		var type: Dictionary = GIANT_TYPES[queue[i]["type"]]
		var speed: float = type["speed"] * pace
		# A lone giant takes the middle. Several alternate between the top and the bottom.
		var lane_y := SCREEN_CENTER_Y
		if queue.size() > 1:
			lane_y += GIANT_LANE_OFFSET * side
			side = -side
		var giant: CyclopsEnemy = type["scene"].instantiate()
		_giant_parent.add_child(giant)
		_giants.append(giant)
		giant.gone.connect(_on_giant_gone)
		giant.march(Vector2(GIANT_START_X, lane_y), speed, type)
		var troop: Array = queue[i].get("troop", [])
		for t in troop.size():
			var offset := Vector2(TROOP_GAP_X + TROOP_STEP_X * (t / 2), TROOP_OFFSET_Y * (1.0 if t % 2 == 1 else -1.0))
			if type.get("single_file", false):
				offset = Vector2(TROOP_GAP_X + TROOP_STEP_X * t, 0.0)
			_create_cloud(troop[t], false).follow(giant, offset)
		if i < queue.size() - 1:
			await _wait(GIANT_SPACING / speed)
			if generation != _generation:
				return
	_giants_done = true

func _on_giant_gone(giant: CyclopsEnemy) -> void:
	_giants.erase(giant)
	for cloud in get_children():
		if cloud.is_queued_for_deletion() or cloud.state != cloud.State.FOLLOW or cloud.leader != giant:
			continue
		cloud.leader = null
		var start: Vector2 = cloud.center()
		var home = _free_slot(cloud.enemy_type)
		if home == null:
			home = Vector2(clampf(start.x, 100.0, 900.0), clampf(start.y, DIVE_Y_MIN, DIVE_Y_MAX))
		else:
			_slots[home] = cloud
		# If the giant got away, its troop circles round and comes back in from the right.
		if start.x < despawn_x + 300.0:
			start = Vector2(cloud.OFFSCREEN_RIGHT_X, home.y)
		cloud.enter_formation([start, home] as Array[Vector2], home, SPLIT_SPEED)

func _is_large(type: String) -> bool:
	return CLOUD_TYPES[type]["scene"] == ADVANCED_CLOUD_SCENE

func _free_slot(type: String) -> Variant:
	var large := _is_large(type)
	var columns := LARGE_SLOT_X
	if not large:
		columns = BEE_SLOT_X if CLOUD_TYPES[type]["role"] == "bee" else BUTTERFLY_SLOT_X
	for x in columns:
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
		# Butterflies make the best escorts. Bees fill in when there are not enough of them.
		others.sort_custom(func(a, b):
			if a.role != b.role:
				return a.role == "butterfly"
			return absf(a.slot.y - leader.slot.y) < absf(b.slot.y - leader.slot.y))
		group = [leader] + others.slice(0, MAX_ESCORTS)
	else:
		group = [others.pick_random()]
	# The one in front sets the pace for its escorts.
	var speed_scale: float = CLOUD_TYPES[group[0].enemy_type]["speed_scale"]
	_dive_group(group, minf(dive_speed * speed_scale, MAX_DIVE_SPEED), generation)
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
	var multiplier := int(pow(2, mini(group.size(), 3)))
	var leader: Node = group[0] if is_instance_valid(group[0]) else null
	for i in group.size():
		var cloud = group[i]
		if not is_instance_valid(cloud) or cloud.is_queued_for_deletion():
			continue
		var role: String = "leader" if i > 0 else cloud.role
		var points := _dive_points(role, cloud.slot, target, cloud.dives_left <= 1)
		if i > 0:
			cloud.leader = leader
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

# Two small clouds pop out of a big one and join the fight for a single dive each.
func _split(cloud: Node) -> void:
	for side in [-1.0, 1.0]:
		var small := _create_cloud("happy", false)
		small.dives_left = 1
		var home := Vector2(clampf(cloud.center().x + 150.0, 100.0, 900.0),
			clampf(cloud.center().y + side * 260.0, DIVE_Y_MIN, DIVE_Y_MAX))
		small.enter_formation([cloud.center(), home] as Array[Vector2], home, SPLIT_SPEED)

func _on_cloud_defeated(cloud: Node) -> void:
	if cloud.enemy_type == "flex" and not cloud.blown_up:
		_split.call_deferred(cloud)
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
