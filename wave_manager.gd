extends Node
# Runs the whole difficulty curve. Every enemy in the game is switched on and off from here.
#
# To retune the game, edit WAVES below:
#   title       small text under "Wave N Start!"
#
# Formation waves (clouds line up on the right and dive at the bird):
#   squads      groups that fly in one after another. Each is a list of clouds in single
#               file: put the strongest first and the weaker ones follow it.
#               Strongest to weakest: horse, spear, stab, flex, angry, sad, happy
#   giants      optional; cyclopes, harpies and surfers that arrive ahead of the squads. "count" is
#               how many, "troop" is the clouds that follow each one.
#   shields     optional; leaders can only be hurt while they wind up and dive
#   divers      how many clouds (or leaders with escorts) may dive at the same time
#   dive_speed  dive speed in pixels per second; also speeds up giants. Each cloud type is
#               a bit faster or slower than this (speed_scale in cloud_spawner.gd)
#   gap         [shortest, longest] pause between dives in seconds
#
# Simple waves (clouds just fly across):
#   clouds      cloud types that can appear (see CLOUD_TYPES in cloud_spawner.gd)
#   count       how many clouds the wave sends in total
#   max_active  how many clouds can be alive at the same time
#   speed       [slowest, fastest] cloud speed in pixels per second
#   gap         [shortest, longest] pause between clouds in seconds
#
# Arm rounds (no clouds, just Zeus): leave out squads and clouds and give only "arms".
#
# Any wave:
#   arms        optional; Zeus punches and grabs, left and right in turn, on the beat. "sets" is a
#               list of [move, how many, beats between them]; see zeus_arms.gd. During a wave the
#               sets take turns with "rest" seconds between them. An arm round plays them once.
#   lanes       optional background hazards. Each lane runs ONE hazard at a time and
#               rotates through its list; two lanes means two hazards at once.
#   targets     optional bosses. The wave lasts until they are beaten or gone.

signal wave_started(number: int)
signal wave_cleared(number: int)

const FONT := preload("res://Greek-Freak.ttf")

# Change this to jump straight to a later wave while testing.
const FIRST_WAVE := 1

# Each new enemy is introduced once, on its own, then comes back in bigger numbers.
const WAVES: Array[Dictionary] = [
	{"title": "", "divers": 1, "dive_speed": 480, "gap": [1.6, 2.2],
		"squads": [["happy", "happy", "happy"], ["happy", "happy", "happy"]]},
	{"title": "", "divers": 1, "dive_speed": 530, "gap": [1.3, 2.0],
		"squads": [["sad", "sad", "happy", "happy"], ["sad", "sad", "happy", "happy"]]},
	{"title": "Angry clouds!", "divers": 2, "dive_speed": 560, "gap": [1.2, 1.9],
		"squads": [["angry", "sad", "sad"], ["angry", "sad", "sad"], ["happy", "happy", "happy"]]},
	{"title": "Round 1: dodge the fists!",
		"arms": {"sets": [["punch", 4, 8], ["punch", 4, 7]]}},
	{"title": "Muscle cloud!", "divers": 2, "dive_speed": 600, "gap": [1.2, 1.8],
		"squads": [["flex", "angry", "angry"], ["sad", "sad", "sad"], ["happy", "happy", "happy"]],
		"arms": {"sets": [["punch", 2, 8]], "rest": 4.0}},

	{"title": "The Cyclops!", "divers": 1, "dive_speed": 600, "gap": [1.2, 1.9],
		"giants": [{"type": "cyclops", "count": 1, "troop": ["sad", "sad"]}],
		"squads": [["angry", "sad", "sad"], ["happy", "happy", "happy"]]},
	{"title": "Follow the leader!", "divers": 2, "dive_speed": 630, "gap": [1.1, 1.7],
		"squads": [["stab", "angry", "angry"], ["flex", "sad", "sad"], ["happy", "happy", "happy", "happy"]],
		"arms": {"sets": [["punch", 3, 7]], "rest": 3.0}},
	{"title": "Two Cyclopes!", "divers": 2, "dive_speed": 640, "gap": [1.2, 1.8],
		"giants": [{"type": "cyclops", "count": 2, "troop": ["angry", "sad"]}],
		"squads": [["flex", "angry", "sad"], ["sad", "sad", "happy", "happy"]]},
	{"title": "Surf's up!", "divers": 2, "dive_speed": 660, "gap": [1.1, 1.7],
		"giants": [{"type": "surfer", "count": 1, "troop": ["happy", "happy", "happy"]}],
		"squads": [["stab", "angry", "angry"], ["flex", "sad", "sad"], ["happy", "happy", "happy"]],
		"arms": {"sets": [["punch", 2, 7]], "rest": 4.0}},
	{"title": "Round 2: slip the grabs!",
		"arms": {"sets": [["grab", 4, 9], ["grab", 4, 8]]}},
	{"title": "Beware the fist of Zeus!", "divers": 2, "dive_speed": 670, "gap": [1.0, 1.6],
		"squads": [["spear", "angry", "angry"], ["stab", "sad", "sad"], ["angry", "happy", "happy", "happy"]],
		"arms": {"sets": [["punch", 4, 7]], "rest": 2.0}},

	{"title": "The Harpy!", "divers": 2, "dive_speed": 680, "gap": [1.1, 1.7],
		"giants": [{"type": "harpy", "count": 1, "troop": ["angry", "angry"]}],
		"squads": [["spear", "angry", "angry"], ["flex", "sad", "sad"], ["happy", "happy", "happy", "happy"]],
		"arms": {"sets": [["grab", 2, 9]], "rest": 4.0}},
	{"title": "Boss: The Serpent!", "clouds": ["happy", "sad", "angry"],
		"count": 9, "max_active": 3, "speed": [340, 480], "gap": [2.0, 3.5],
		"targets": ["snake"],
		"arms": {"sets": [["punch", 2, 7], ["grab", 2, 9]], "rest": 4.0}},
	{"title": "Three Cyclopes!", "divers": 2, "dive_speed": 700, "gap": [1.1, 1.6],
		"giants": [{"type": "cyclops", "count": 3, "troop": ["angry", "sad"]}],
		"squads": [["stab", "angry", "angry"], ["flex", "sad", "sad"], ["happy", "happy", "happy"]]},
	{"title": "Two Surfers!", "divers": 2, "dive_speed": 710, "gap": [1.0, 1.6],
		"giants": [{"type": "surfer", "count": 2, "troop": ["angry", "sad", "sad"]}],
		"squads": [["spear", "angry", "angry"], ["flex", "flex", "sad"], ["sad", "sad", "happy", "happy"]],
		"arms": {"sets": [["grab", 2, 9], ["punch", 3, 7]], "rest": 3.0}},
	{"title": "Pegasus rides the lightning!", "divers": 3, "dive_speed": 720, "gap": [0.9, 1.6],
		"squads": [["horse", "angry", "angry"], ["spear", "angry", "angry"], ["flex", "sad", "sad", "sad"],
			["happy", "happy", "happy", "happy"]],
		"lanes": [["bolt"]],
		"arms": {"sets": [["punch", 4, 6]], "rest": 4.0}},

	{"title": "Round 3: fists and grabs!",
		"arms": {"sets": [["punch", 6, 6], ["grab", 3, 8], ["punch", 6, 6]]}},
	{"title": "Two Harpies!", "divers": 2, "dive_speed": 740, "gap": [1.0, 1.6],
		"giants": [{"type": "harpy", "count": 2, "troop": ["angry", "angry"]}],
		"squads": [["spear", "stab", "angry", "angry"], ["flex", "sad", "sad"], ["sad", "sad", "happy", "happy"]],
		"arms": {"sets": [["grab", 3, 8]], "rest": 4.0}},
	{"title": "Shields up!", "divers": 3, "dive_speed": 760, "gap": [0.9, 1.5], "shields": true,
		"squads": [["horse", "angry", "angry"], ["spear", "stab", "angry", "angry"], ["flex", "sad", "sad", "sad"],
			["sad", "sad", "happy", "happy"]],
		"arms": {"sets": [["grab", 2, 8], ["punch", 4, 6]], "rest": 2.0}},
	{"title": "March of the giants!", "divers": 3, "dive_speed": 770, "gap": [1.0, 1.6],
		"giants": [{"type": "surfer", "count": 1, "troop": ["angry", "sad", "sad"]},
			{"type": "cyclops", "count": 2, "troop": ["angry", "angry"]},
			{"type": "harpy", "count": 1, "troop": ["angry", "angry"]}],
		"squads": [["horse", "angry", "angry"], ["flex", "flex", "sad", "sad"], ["sad", "sad", "happy", "happy"]],
		"arms": {"sets": [["punch", 3, 7]], "rest": 5.0}},
	{"title": "Zeus takes aim!", "divers": 3, "dive_speed": 790, "gap": [0.9, 1.4], "shields": true,
		"squads": [["horse", "spear", "angry", "angry"], ["stab", "angry", "angry"], ["flex", "flex", "sad", "sad"],
			["angry", "sad", "sad", "sad"]],
		"lanes": [["finger_gun"], ["bolt"]],
		"arms": {"sets": [["punch", 4, 6], ["grab", 3, 8]], "rest": 3.0}},
	{"title": "Boss: Face of Zeus!", "clouds": ["sad", "angry"],
		"count": 10, "max_active": 3, "speed": [400, 540], "gap": [2.0, 3.0],
		"targets": ["zeus_head"],
		"arms": {"sets": [["punch", 4, 6], ["grab", 3, 8]], "rest": 2.0}},
]

# "time" is how long a hazard stays before its lane rotates. "max_time" is how long a target
# stays if it is not beaten, and "hp" is how many hits it takes.
const HAZARDS := {
	"finger_gun": {"path": "Enemies/ZeusFingerGun", "time": 14.0},
	"bolt": {"path": "Enemies2/LargeBolt", "time": 16.0},
	"second_bolt": {"path": "Enemies3/LargeBolt", "time": 16.0},
	"snake": {"path": "BossEnemies/ZeusSnake", "max_time": 80.0, "hp": 60, "score": 5000},
	"zeus_head": {"path": "BossEnemies/ZeusBossHead", "max_time": 90.0, "hp": 75, "score": 10000},
}
const ZEUS_ARMS := preload("res://zeus_arms.gd")
const HAZARD_GROUPS := ["Enemies", "Enemies2", "Enemies3", "Enemies4", "BossEnemies"]

const ANNOUNCE_TIME := 3.0
const LANE_REST_TIME := 3.0
const FADE_TIME := 0.5
# New hazards fade in and cannot hurt the bird until this has passed.
const WARNING_TIME := 1.0
const CLEAR_BONUS := 500
# As in Galaga, a harmless target-practice round follows wave 3 and every 4th wave after it.
const FIRST_BONUS := 3
const BONUS_EVERY := 4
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
var _arms: Node2D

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
	_arms = ZEUS_ARMS.new()
	add_child(_arms)

func start(first_wave: int = FIRST_WAVE) -> void:
	if _running:
		return
	_running = true
	current_wave = first_wave - 1
	while _running:
		current_wave += 1
		await _play_wave(_wave_config(current_wave))
		if _running and current_wave % BONUS_EVERY == FIRST_BONUS:
			await _play_bonus()

func stop() -> void:
	_running = false
	_generation += 1
	_spawner.stop()
	_arms.stop()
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

	var arms: Dictionary = wave.get("arms", {})
	if not wave.has("squads") and not wave.has("clouds"):
		await _arms.play_round(arms["sets"])
	else:
		if not arms.is_empty():
			_arms.harass(arms["sets"], arms["rest"])
		await _spawner.run_wave(wave)
	while _running and _pending_targets > 0:
		await get_tree().process_frame
	if not _running:
		return

	_generation += 1
	_arms.stop()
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
	_world.get_node("Audio/Coin").play()
	await _announce("Wave %d Cleared!" % current_wave, "+%d" % bonus, 2.5)

func _wave_config(number: int) -> Dictionary:
	if number <= WAVES.size():
		return WAVES[number - 1]
	return _endless_wave(number)

# After the scripted waves the game keeps going in rounds of four, each round harder than the
# last: leaders with hazards, surfers with cyclopes, harpies with cyclopes, then a boss.
func _endless_wave(number: int) -> Dictionary:
	var extra := number - WAVES.size()
	var game_round := (extra - 1) / 4
	var step := (extra - 1) % 4
	if step == 3:
		return {
			"title": "The gods are furious!",
			"clouds": ["happy", "sad", "angry"],
			"count": mini(12 + game_round * 2, 18),
			"max_active": mini(3 + game_round, 5),
			"speed": [mini(420 + game_round * 25, 500), mini(560 + game_round * 40, 700)],
			"gap": [1.5, 2.5],
			"targets": [["snake", "zeus_head"][game_round % 2]],
			"arms": {"sets": [["punch", 4, 6], ["grab", 3, 8]], "rest": 2.0},
		}

	var leaders := ["horse", "spear", "stab"]
	leaders.shuffle()
	var squads := [[leaders[0], "angry", "angry"], [leaders[1], "angry", "angry"],
		["flex", "flex", "sad", "sad"], ["angry", "sad", "sad", "sad"]]
	for i in mini(game_round, 3):
		squads.append([leaders[i], "angry", "angry", "sad"])
	var wave := {
		"title": "The gods are furious!",
		"squads": squads,
		"shields": step == 0,
		"divers": mini(3 + game_round / 2, 4),
		"dive_speed": mini(790 + extra * 10, 900),
		"arms": {"sets": [["punch", mini(4 + game_round * 2, 8), 6], ["grab", 3, 8]], "rest": maxf(6.0 - game_round, 3.0)},
		"gap": [maxf(0.9 - extra * 0.03, 0.6), maxf(1.4 - extra * 0.05, 1.0)],
	}
	if step == 0:
		wave["lanes"] = [["finger_gun"], ["bolt", "second_bolt"]]
	elif step == 1:
		wave["giants"] = [{"type": "surfer", "count": mini(1 + game_round, 3), "troop": ["angry", "angry", "sad"]},
			{"type": "cyclops", "count": mini(3 + game_round, 4), "troop": ["angry", "angry"]}]
	else:
		wave["giants"] = [{"type": "harpy", "count": mini(2 + game_round, 3), "troop": ["angry", "angry"]},
			{"type": "cyclops", "count": mini(1 + game_round, 3), "troop": ["angry", "sad"]}]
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
