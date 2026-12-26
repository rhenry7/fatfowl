extends Node
# Runs the whole difficulty curve. Every enemy in the game is switched on and off from here.
#
# To retune the game, edit WAVES below:
#   title       small text under "Wave N Start!"
#
# Formation waves (clouds line up on the right and dive at the bird):
#   squads      groups that fly in one after another: lists of clouds, or shapes such as
#               a V or a snake (see the top of cloud_spawner.gd)
#   shields     optional; leaders can only be hurt while they wind up and dive
#   divers      how many clouds (or convoys) may dive at the same time
#   dive_speed  dive speed in pixels per second
#   gap         [shortest, longest] pause between dives in seconds
#
# Simple waves (clouds just fly across):
#   clouds      cloud types that can appear (see CLOUD_TYPES in cloud_spawner.gd)
#   count       how many clouds the wave sends in total
#   max_active  how many clouds can be alive at the same time
#   speed       [slowest, fastest] cloud speed in pixels per second
#   gap         [shortest, longest] pause between clouds in seconds
#
# Any wave:
#   lanes       optional background hazards. Each lane runs ONE hazard at a time and
#               rotates through its list; two lanes means two hazards at once.
#   targets     optional big enemies. The wave lasts until they are beaten or gone.

signal wave_started(number: int)
signal wave_cleared(number: int)

const FONT := preload("res://Greek-Freak.ttf")

# Change this to jump straight to a later wave while testing.
const FIRST_WAVE := 1

const WAVES: Array[Dictionary] = [
	{"title": "", "clouds": ["happy"],
		"count": 2, "max_active": 1, "speed": [220, 260], "gap": [1.0, 1.5]},
	{"title": "", "clouds": ["happy", "sad"],
		"count": 4, "max_active": 2, "speed": [230, 290], "gap": [2.0, 3.0]},
	{"title": "Cloud formation!", "divers": 2, "dive_speed": 520, "gap": [1.4, 2.2],
		"squads": [["happy", "happy", "happy", "happy"], ["sad", "sad", "sad", "sad"],
			["angry", "angry", "angry", "angry"]]},
	{"title": "The V!", "divers": 2, "dive_speed": 570, "gap": [1.2, 2.0],
		"squads": [["sad", "sad", "sad", "sad"], ["angry", "angry", "angry"],
			{"shape": "v", "head": "flex", "body": "angry", "count": 7}]},
	{"title": "The Snake!", "divers": 2, "dive_speed": 600, "gap": [1.1, 1.8],
		"squads": [["happy", "happy", "happy", "happy"], ["flex", "flex"],
			{"shape": "snake", "head": "spear", "body": "sad", "count": 6}]},
	{"title": "Beware the fist of Zeus!", "divers": 2, "dive_speed": 630, "gap": [1.2, 1.9],
		"squads": [["sad", "sad", "sad", "sad"],
			{"shape": "v", "head": "stab", "body": "angry", "count": 7},
			{"shape": "snake", "head": "spear", "body": "happy", "count": 6}],
		"lanes": [["fist"]]},
	{"title": "Double snake!", "divers": 2, "dive_speed": 650, "gap": [1.1, 1.8],
		"squads": [["angry", "angry", "angry", "angry"], ["flex", "flex"],
			{"shape": "double_snake", "head": "spear", "body": "sad", "count": 6}],
		"lanes": [["grabber", "fist"]]},
	{"title": "Pegasus rides the lightning!", "divers": 3, "dive_speed": 670, "gap": [1.1, 1.8],
		"squads": [["stab", "angry", "angry"], ["happy", "happy", "happy", "happy"],
			{"shape": "double_snake", "head": "horse", "body": "angry", "count": 5}],
		"lanes": [["bolt"]]},
	{"title": "The Cyclops and his armada!", "divers": 3, "dive_speed": 680, "gap": [1.2, 1.9],
		"squads": [["sad", "sad", "sad", "sad"],
			{"shape": "armada", "head": "spear", "body": "happy", "count": 5, "v_head": "stab", "v_body": "angry"}],
		"targets": ["cyclops"]},
	{"title": "The Harpy! Shields up!", "divers": 3, "dive_speed": 690, "gap": [1.2, 1.9], "shields": true,
		"squads": [["spear", "stab"], ["angry", "angry", "angry", "angry"],
			{"shape": "v", "head": "horse", "body": "angry", "count": 7}],
		"targets": ["harpy"]},
	{"title": "Zeus takes aim!", "divers": 3, "dive_speed": 710, "gap": [1.1, 1.8], "shields": true,
		"squads": [["flex", "flex"], ["sad", "sad", "sad", "sad"],
			{"shape": "armada", "head": "horse", "body": "angry", "count": 5, "v_head": "spear", "v_body": "angry"}],
		"lanes": [["finger_gun", "low_fist"], ["bolt"]]},
	{"title": "Boss: The Serpent!", "clouds": ["happy", "sad", "angry"],
		"count": 9, "max_active": 3, "speed": [380, 520], "gap": [2.0, 3.5],
		"targets": ["snake"]},
	{"title": "Boss: Face of Zeus!", "clouds": ["sad", "angry"],
		"count": 10, "max_active": 3, "speed": [400, 540], "gap": [2.0, 3.0],
		"targets": ["zeus_head"]},
]

# "time" is how long a hazard stays before its lane rotates. "max_time" is how long a target
# stays if it is not beaten, and "hp" is how many hits it takes. The hands take 6.5-7s per sweep, so their times cover two sweeps.
const HAZARDS := {
	"fist": {"path": "Enemies/ZeusFist", "time": 13.0},
	"grabber": {"path": "Enemies/ZeusHurtBox", "time": 14.0},
	"low_fist": {"path": "Enemies2/ZeusFist", "time": 13.0},
	"finger_gun": {"path": "Enemies/ZeusFingerGun", "time": 14.0},
	"bolt": {"path": "Enemies2/LargeBolt", "time": 16.0},
	"second_bolt": {"path": "Enemies3/LargeBolt", "time": 16.0},
	"cyclops": {"path": "RoamingEnemies/Cyclops", "max_time": 45.0, "hp": 14, "score": 2000},
	"harpy": {"path": "RoamingEnemies/Harpy", "max_time": 45.0, "hp": 10, "score": 2000},
	"snake": {"path": "BossEnemies/ZeusSnake", "max_time": 60.0, "hp": 40, "score": 5000},
	"zeus_head": {"path": "BossEnemies/ZeusBossHead", "max_time": 60.0, "hp": 50, "score": 10000},
}
const HAZARD_GROUPS := ["Enemies", "Enemies2", "Enemies3", "Enemies4", "BossEnemies", "RoamingEnemies"]

const ANNOUNCE_TIME := 3.0
const LANE_REST_TIME := 3.0
const FADE_TIME := 0.5
# New hazards fade in and cannot hurt the bird until this has passed.
const WARNING_TIME := 1.0
const CLEAR_BONUS := 500
# A harmless target-practice round follows every wave divisible by this.
const BONUS_EVERY := 2
const BONUS_HIT_POINTS := 200
const BONUS_PERFECT_POINTS := 10000
const CONTROLS_TEXT := "W: Fly    S: Down    A / D: Move    SPACE: Shoot    P: Pause"

var current_wave := 0

var _running := false
# Goes up whenever a wave begins or ends, so leftover lanes know to stop.
var _generation := 0
var _active_hazards: Array[String] = []
var _pending_targets := 0
var _fades := {}

var _announcer: CanvasLayer
var _title: Label
var _subtitle: Label
var _wave_label: Label

@onready var _world: Node = get_parent()
@onready var _spawner: Node = _world.get_node("CloudEnemies")
@onready var _bird: Node = _world.get_node("Bird")

func _ready() -> void:
	_build_announcer()
	_build_hud()
	for group_name in HAZARD_GROUPS:
		for enemy in _world.get_node(group_name).get_children():
			_switch_off(enemy)

func start(first_wave: int = FIRST_WAVE) -> void:
	if _running:
		return
	_running = true
	current_wave = first_wave - 1
	while _running:
		current_wave += 1
		await _play_wave(_wave_config(current_wave))
		if _running and current_wave % BONUS_EVERY == 0:
			await _play_bonus()

func stop() -> void:
	_running = false
	_generation += 1
	_spawner.stop()
	_announcer.visible = false
	for key in _active_hazards.duplicate():
		_hazard_off(key)

func _process(_delta: float) -> void:
	if _running and _bird.IS_DEAD:
		stop()

# --- Waves ---

func _play_wave(wave: Dictionary) -> void:
	_wave_label.text = "Wave %d" % current_wave
	wave_started.emit(current_wave)
	await _announce("Wave %d Start!" % current_wave, wave.get("title", ""), ANNOUNCE_TIME)
	if not _running:
		return

	_generation += 1
	var generation := _generation
	_pending_targets = 0
	for lane in wave.get("lanes", []):
		_run_lane(lane, generation)
	for target in wave.get("targets", []):
		_pending_targets += 1
		_run_target(target, generation)

	await _spawner.run_wave(wave)
	while _running and _pending_targets > 0:
		await get_tree().process_frame
	if not _running:
		return

	_generation += 1
	for key in _active_hazards.duplicate():
		_hazard_off(key)
	await _reward_wave()

func _play_bonus() -> void:
	await _announce("Bonus Round!", "Hit them all!", ANNOUNCE_TIME)
	if not _running:
		return
	var total: int = _spawner.BONUS_RIBBONS.size() * _spawner.BONUS_RIBBON_SIZE
	var hits: int = await _spawner.run_bonus()
	if not _running:
		return
	var perfect := hits == total
	var bonus := BONUS_PERFECT_POINTS if perfect else hits * BONUS_HIT_POINTS
	_bird.add_coin(bonus)
	_world.get_node("Audio/Coin").play()
	await _announce("Perfect!" if perfect else "%d of %d hit" % [hits, total], "+%d" % bonus, 2.5)

func _reward_wave() -> void:
	wave_cleared.emit(current_wave)
	var bonus := CLEAR_BONUS * current_wave
	_bird.add_coin(bonus)
	var reward := "+%d" % bonus
	if _bird.HEARTS < _bird.MAX_HEARTS:
		_bird.heal(1)
		reward += "   +1 Life"
	_world.get_node("Audio/Coin").play()
	await _announce("Wave %d Cleared!" % current_wave, reward, 2.5)

func _wave_config(number: int) -> Dictionary:
	if number <= WAVES.size():
		return WAVES[number - 1]
	return _endless_wave(number)

# After the scripted waves the game keeps going, getting a little harder each time.
func _endless_wave(number: int) -> Dictionary:
	var extra := number - WAVES.size()
	var wave := {"title": "The gods are furious!"}
	if extra % 3 == 0:
		wave.merge({
			"clouds": ["happy", "sad", "angry"],
			"count": mini(10 + extra, 18),
			"max_active": mini(3 + extra / 3, 5),
			"speed": [mini(400 + extra * 10, 500), mini(540 + extra * 15, 700)],
			"gap": [1.5, 2.5],
		})
	else:
		var heads := ["spear", "stab", "horse"]
		var bodies := ["happy", "sad", "angry"]
		var shape := {
			"shape": ["v", "double_snake", "armada"].pick_random(),
			"head": heads.pick_random(), "body": bodies.pick_random(),
			"v_head": heads.pick_random(), "v_body": bodies.pick_random(),
		}
		shape["count"] = 7 if shape["shape"] == "v" else 5
		var squads := [["flex", "flex"], ["angry", "angry", "angry", "angry"], shape]
		if extra >= 4:
			squads.push_front([heads.pick_random(), "angry", "angry"])
		if extra >= 7:
			squads.append({"shape": "snake", "head": "horse", "body": "angry", "count": 6})
		wave.merge({
			"squads": squads,
			"shields": extra % 2 == 0,
			"divers": mini(3 + extra / 6, 4),
			"dive_speed": mini(710 + extra * 10, 850),
			"gap": [maxf(1.1 - extra * 0.03, 0.8), maxf(1.8 - extra * 0.05, 1.3)],
		})
	var arms := ["fist", "grabber", "low_fist", "finger_gun"]
	arms.shuffle()
	if extra % 3 == 0:
		wave["targets"] = [["snake", "zeus_head"].pick_random()]
	else:
		wave["lanes"] = [arms, ["bolt", "second_bolt"]]
		if extra % 3 == 2:
			wave["targets"] = [["cyclops", "harpy"].pick_random()]
	return wave

# --- Hazards ---

func _run_lane(keys: Array, generation: int) -> void:
	var index := 0
	while generation == _generation:
		var key: String = keys[index % keys.size()]
		_hazard_on(key)
		# A lane with a single hazard just leaves it running for the whole wave.
		if keys.size() == 1:
			return
		await _wait(HAZARDS[key]["time"])
		if generation != _generation:
			return
		_hazard_off(key)
		await _wait(LANE_REST_TIME)
		index += 1

func _run_target(key: String, generation: int) -> void:
	_hazard_on(key)
	var target := _hazard(key)
	var time_left: float = HAZARDS[key]["max_time"]
	var has_appeared := false
	while generation == _generation and time_left > 0.0:
		await get_tree().process_frame
		if get_tree().paused:
			continue
		time_left -= get_process_delta_time()
		# Targets hide themselves when they are killed or fly off the left side.
		if target.visible:
			has_appeared = true
		elif has_appeared:
			break
	if generation != _generation:
		return
	_hazard_off(key)
	_pending_targets -= 1

func _hazard(key: String) -> Area2D:
	return _world.get_node(HAZARDS[key]["path"])

func _hazard_on(key: String) -> void:
	var enemy := _hazard(key)
	_stop_fade(key)
	_active_hazards.append(key)
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	if HAZARDS[key].has("hp"):
		enemy.max_hp = HAZARDS[key]["hp"]
		enemy.kill_score = HAZARDS[key]["score"]
	if enemy.has_method("activate"):
		enemy.activate()

	if key in ["bolt", "second_bolt"]:
		# Bolts fade themselves in and arm themselves once they are fully visible.
		enemy.disable_collision()
		_world.get_node("Audio/Thunder").play()
		return
	if key in ["cyclops", "harpy"]:
		# These fly in from off screen, so they need no warning.
		enemy.modulate.a = 1.0
		return

	enemy.modulate.a = 0.0
	enemy.monitoring = false
	var fade := create_tween()
	fade.tween_property(enemy, "modulate:a", 1.0, WARNING_TIME)
	fade.tween_callback(enemy.set.bind("monitoring", true))
	_fades[key] = fade

func _hazard_off(key: String) -> void:
	_active_hazards.erase(key)
	_stop_fade(key)
	var enemy := _hazard(key)
	if not enemy.visible or not _running:
		_switch_off(enemy)
		return
	# Stop it right away so it is harmless, then fade out what is left on screen.
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var fade := create_tween()
	fade.tween_property(enemy, "modulate:a", 0.0, FADE_TIME)
	fade.tween_callback(_switch_off.bind(enemy))
	_fades[key] = fade

func _stop_fade(key: String) -> void:
	if _fades.has(key):
		_fades[key].kill()
		_fades.erase(key)

func _switch_off(enemy: Node) -> void:
	if enemy.has_method("deactivate"):
		enemy.deactivate()
	enemy.visible = false
	enemy.process_mode = Node.PROCESS_MODE_DISABLED

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

# --- Announcements ---

func _build_announcer() -> void:
	_announcer = CanvasLayer.new()
	_announcer.layer = 2
	_announcer.visible = false
	add_child(_announcer)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announcer.add_child(box)
	_title = _make_label(200)
	_subtitle = _make_label(90)
	box.add_child(_title)
	box.add_child(_subtitle)

# Top row of the screen: controls on the far left, current wave on the far right.
func _build_hud() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 69
	row.offset_right = -69
	row.offset_top = 40
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world.get_node("UI").add_child(row)

	var controls := _make_label(44)
	# The Greek font is hard to read at this size.
	controls.remove_theme_font_override("font")
	controls.text = CONTROLS_TEXT
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(controls)

	_wave_label = _make_label(90)
	row.add_child(_wave_label)

func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	return label

func _announce(text: String, subtext: String, duration: float) -> void:
	_title.text = text
	_subtitle.text = subtext
	_announcer.visible = true
	var flash := create_tween().set_loops()
	flash.tween_property(_title, "modulate:a", 0.15, 0.25).from(1.0)
	flash.tween_property(_title, "modulate:a", 1.0, 0.25)
	await _wait(duration)
	flash.kill()
	_announcer.visible = false
