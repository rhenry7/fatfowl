extends Node2D
# Spawns clouds and commands formations. wave_manager.gd decides what each wave contains.
#
# Formations work like Galaga turned on its side: squads swoop in, line up on the right,
# then peel off and dive left at the bird. Roles decide how a cloud dives:
#   bee        dives at the bird, makes a tight U-turn and flies back to its place
#   butterfly  weaves through in wide S-curves
#   leader     dives straight through, bringing up to two butterflies along as escorts.
#              Shoot the leader mid-dive and its escorts blow up with it.
# Bees line up in front and shield the butterflies, which shield the leaders.
# A flex cloud splits into two small ones when it is shot.
#
# A squad is either a list of cloud types, which join the grid, or a shape:
#   {"shape": "v", "head": "stab", "body": "angry", "count": 7}
#   {"shape": "snake", ...}          one snake, slithering in from the right
#   {"shape": "double_snake", ...}   two snakes, "count" clouds in each
#   {"shape": "armada", ...}         a double snake with a V between them
#                                    ("v_head" and "v_body" set the clouds in the V)

const NORMAL_CLOUD_SCENE = preload("res://cloud_enemies.tscn")
const ADVANCED_CLOUD_SCENE = preload("res://advanced_clouds.tscn")

# speed_scale multiplies the wave's cloud speed. weight is how common the type is.
const CLOUD_TYPES := {
	"happy": {"role": "bee", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 0.9, "hits_required": 1, "kill_score": 100},
	"sad": {"role": "bee", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.0, "hits_required": 1, "kill_score": 100},
	"angry": {"role": "butterfly", "scene": NORMAL_CLOUD_SCENE, "weight": 5.0, "speed_scale": 1.2, "hits_required": 1, "kill_score": 100},
	"flex": {"role": "butterfly", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.0, "hits_required": 2, "kill_score": 300},
	"spear": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 3.0, "speed_scale": 1.1, "hits_required": 3, "kill_score": 300},
	"stab": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 2.0, "speed_scale": 1.0, "hits_required": 3, "kill_score": 300},
	"horse": {"role": "leader", "scene": ADVANCED_CLOUD_SCENE, "weight": 1.5, "speed_scale": 0.7, "hits_required": 5, "kill_score": 600},
}

# Just past the right edge of the screen.
@export var spawn_x_min := 1350.0
@export var spawn_x_max := 1650.0
# Fully past the left edge. Advanced clouds are drawn further right, so they need more room.
@export var despawn_x := -1500.0
@export var advanced_despawn_x := -2100.0

const BEE_SLOT_X := [200.0, 500.0]
const BUTTERFLY_SLOT_X := [500.0, 200.0]
const SMALL_SLOT_Y := [0.0, -280.0, 280.0, -560.0, 560.0]
const LARGE_SLOT_X := [880.0]
const LARGE_SLOT_Y := [0.0, -480.0, 480.0]
const SCREEN_CENTER_Y := -129.0

# Shapes. The head points at the bird, on the left.
const HEAD_X := 100.0
const HEAD_GAP := 330.0
const V_STEP_X := 180.0
const V_ENTRY_SPEED := 900.0
const SNAKE_STEP_X := 170.0
const SNAKE_ENTRY_SPEED := 750.0
const SNAKE_DIVE_CHANCE := 0.45
# A shape waits until no more clouds than this are left before it arrives.
const CLEAR_COUNT := 3
const SPLIT_SPEED := 600.0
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
# True while a shape is waiting off screen for the last few clouds to go.
var _shape_waiting := false
var _most_alive := 0
var _next_squad_id := 1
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
	_shape_waiting = false
	_most_alive = 0
	_dive_cooldown = 1.0
	_bring_in_squads(wave, generation)

	const TICK := 0.1
	while generation == _generation:
		await _wait(TICK)
		_dive_cooldown -= TICK
		var alive := _active_enemy_count()
		if _squads_done and alive == 0:
			return
		_most_alive = maxi(_most_alive, alive)
		var thinned := 1.0 - float(alive) / maxi(_most_alive, 1)
		var desperate := (_squads_done or _shape_waiting) and alive <= DESPERATE_COUNT
		var max_divers: int = wave["divers"] + (1 if desperate else 0)
		if _dive_cooldown > 0.0 or _diving_groups() >= max_divers:
			continue
		if _launch_dive(wave["dive_speed"] * lerpf(1.0, THINNED_SPEED, thinned), generation):
			_dive_cooldown = randf_range(wave["gap"][0], wave["gap"][1]) * lerpf(1.0, THINNED_GAP, thinned)
			if desperate:
				_dive_cooldown = DESPERATE_GAP

func _bring_in_squads(wave: Dictionary, generation: int) -> void:
	var from_top := randf() < 0.5
	var shields: bool = wave.get("shields", false)
	var after_shape := false
	for squad in wave["squads"]:
		var is_shape := squad is Dictionary
		if is_shape or after_shape:
			_shape_waiting = true
			while _active_enemy_count() > CLEAR_COUNT:
				await _wait(0.1)
				if generation != _generation:
					return
			_shape_waiting = false
			_most_alive = 0
		after_shape = is_shape
		if is_shape:
			await _bring_in_shape(squad, shields, generation)
			if generation != _generation:
				return
			continue
		for type in squad:
			var slot_position = _free_slot(type)
			while slot_position == null:
				await _wait(0.2)
				if generation != _generation:
					return
				slot_position = _free_slot(type)
			_spawn_in_formation(type, slot_position, from_top, shields)
			await _wait(ENTRY_SPACING)
			if generation != _generation:
				return
		from_top = not from_top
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

# --- Shapes ---

func _bring_in_shape(squad: Dictionary, shields: bool, generation: int) -> void:
	match squad["shape"]:
		"v":
			_spawn_v(squad["head"], squad["body"], squad["count"], 215.0, shields)
		"snake":
			await _spawn_snakes(squad, [SCREEN_CENTER_Y], 170.0, shields, generation)
		"double_snake":
			await _spawn_snakes(squad, [-500.0, 240.0], 110.0, shields, generation)
		"armada":
			_spawn_v(squad["v_head"], squad["v_body"], 5, 165.0, shields)
			await _spawn_snakes(squad, [-650.0, 330.0], 50.0, shields, generation)
	# Let the shape finish arriving so the player gets to see it.
	await _wait(1.5)

# The head sits at the point of the V, nearest the bird, with the arms trailing behind it.
func _spawn_v(head: String, body: String, count: int, step_y: float, shields: bool) -> void:
	var squad_id := _new_squad_id()
	var tip := Vector2(HEAD_X, SCREEN_CENTER_Y)
	for i in count:
		var offset := Vector2.ZERO
		if i > 0:
			var row := (i + 1) / 2
			offset = Vector2(HEAD_GAP + V_STEP_X * (row - 1), step_y * row * (-1 if i % 2 == 1 else 1))
		var cloud := _create_cloud(head if i == 0 else body, shields)
		cloud.squad_id = squad_id
		if i == 0:
			cloud.role = "leader"
		# The whole V flies in together, overshoots, then settles back.
		var points: Array[Vector2] = [Vector2(1700, SCREEN_CENTER_Y), Vector2(900, SCREEN_CENTER_Y - 160),
			Vector2(-250, SCREEN_CENTER_Y + 80), tip]
		for p in points.size():
			points[p] += offset
		cloud.enter_formation(points, points.back(), V_ENTRY_SPEED)

# Clouds follow the head along one winding line, then keep slithering in place.
func _spawn_snakes(squad: Dictionary, lanes: Array, sway: float, shields: bool, generation: int) -> void:
	var squad_ids := lanes.map(func(_lane): return _new_squad_id())
	for i in int(squad["count"]):
		var rest_x := HEAD_X if i == 0 else HEAD_X + HEAD_GAP + SNAKE_STEP_X * (i - 1)
		for lane in lanes.size():
			var lane_y: float = lanes[lane]
			var cloud := _create_cloud(squad["head"] if i == 0 else squad["body"], shields)
			cloud.squad_id = squad_ids[lane]
			cloud.snake_index = i
			cloud.snake_sway = sway
			if i == 0:
				cloud.role = "leader"
			# Swoop in from the top or bottom corner, then wind along the lane.
			var corner_y := -1350.0 if lane_y <= SCREEN_CENTER_Y else 1100.0
			var points: Array[Vector2] = [Vector2(1750, corner_y)]
			var x := 1500.0
			while x > rest_x:
				points.append(Vector2(x, lane_y + sin(x / cloud.SNAKE_WAVELENGTH) * sway))
				x -= 100.0
			points.append(Vector2(rest_x, lane_y + sin(rest_x / cloud.SNAKE_WAVELENGTH) * sway))
			cloud.enter_formation(points, Vector2(rest_x, lane_y), SNAKE_ENTRY_SPEED)
		var gap_ahead := HEAD_GAP if i == 0 else SNAKE_STEP_X
		await _wait(gap_ahead / SNAKE_ENTRY_SPEED)
		if generation != _generation:
			return

func _new_squad_id() -> int:
	_next_squad_id += 1
	return _next_squad_id

func _free_slot(type: String) -> Variant:
	var large: bool = CLOUD_TYPES[type]["scene"] == ADVANCED_CLOUD_SCENE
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
	var group := _snake_ready_to_dive(ready_clouds)
	if not group.is_empty() and randf() < SNAKE_DIVE_CHANCE:
		_dive_group(group, dive_speed, generation)
		return true
	if not leaders.is_empty() and (others.is_empty() or randf() < LEADER_CHANCE):
		var leader = leaders.pick_random()
		var escorts := others.filter(func(cloud):
			return cloud.role == "butterfly" if leader.squad_id == 0 else cloud.squad_id == leader.squad_id)
		escorts.sort_custom(func(a, b): return absf(a.slot.y - leader.slot.y) < absf(b.slot.y - leader.slot.y))
		group = [leader] + escorts.slice(0, 2)
	else:
		group = [others.pick_random()]
	_dive_group(group, dive_speed, generation)
	return true

# A snake with at least three clouds in place, head first. Only one snake dives at a time.
func _snake_ready_to_dive(ready_clouds: Array) -> Array:
	var snakes := {}
	for cloud in get_children():
		if cloud.snake_index >= 0 and cloud.is_escort and cloud.state in [cloud.State.WIND_UP, cloud.State.DIVE]:
			return []
	for cloud in ready_clouds:
		if cloud.snake_index >= 0:
			snakes.get_or_add(cloud.squad_id, []).append(cloud)
	var choices := snakes.values().filter(func(members): return members.size() >= 3)
	if choices.is_empty():
		return []
	var snake: Array = choices.pick_random()
	snake.sort_custom(func(a, b): return a.snake_index < b.snake_index)
	return snake

func _dive_group(group: Array, dive_speed: float, generation: int) -> void:
	# Read these first: the leader may be shot while it winds up.
	var snake_dive: bool = group.size() > 1 and group[0].snake_index >= 0 and group[1].snake_index >= 0 \
		and (group.size() > 3 or group[0].role != "leader")
	var front: Vector2 = group[0].slot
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
		if snake_dive:
			# Everyone follows the head's winding path, still one behind the other.
			var trail := _dive_points("butterfly", front, target, true)
			if i > 0:
				cloud.leader = leader
				trail.push_front(cloud.slot)
			cloud.dive(trail, dive_speed, multiplier if i == 0 else 2)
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
