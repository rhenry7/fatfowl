extends Node2D
# Zeus's two arms. They take turns, left then right, in time with the music: every punch or
# grab lands on a beat. wave_manager.gd decides when they fight.
#
# A set is [move, how many, beats between them], for example ["punch", 6, 8].
# Fewer beats is faster. Keep punches at 5 or more and grabs at 7 or more, so each
# arm has time to rise.
#
# An arm rises slowly, drifting after the bird. Then it locks on: a ring marks the spot and
# shrinks until it lands. After the ring appears the arm no longer steers, and touching it hurts.

# Space City runs at 115 beats per minute. Change this if the music changes.
const BEAT := 60.0 / 115.0
# "arms" is left then right. "lock" is how many seconds before landing the aim is fixed.
# "strike" is how many seconds the arm takes to rise. Keep it longer than "lock".
# "hit_center" is the middle of the hit area, measured from the middle of the drawing.
# "ready_y" is where that point waits below the screen, with just the fingers showing.
# "wrist" is where the drawing ends, in pixels of the picture. Arms never rise so far that it shows.
const MOVES := {
	"punch": {"arms": ["Enemies/ZeusFist", "Enemies2/ZeusFist"], "animation": "default",
		"lock": 1.4, "strike": 2.0, "hit_center": Vector2(-30, -130), "ready_y": 880.0, "wrist": 2060.0},
	"grab": {"arms": ["Enemies2/ZeusHurtBox", "Enemies/ZeusHurtBox"], "animation": "HandWave",
		"lock": 2.0, "strike": 3.0, "hit_center": Vector2(17, -264), "ready_y": 1290.0, "wrist": 2500.0},
}
const FIST_HIT_SIZE := Vector2(620, 640)
const HAND_HIT_RADIUS := 400.0
# A fist cannot reach a bird above this height, so an open hand comes instead.
const FIST_REACH_Y := -480.0
const MIN_GRAB_BEATS := 8
const SCREEN_BOTTOM := 671.0
# How far to its own side an arm comes from.
const SIDE_REACH := 350.0
const START_X_MIN := -1000.0
const START_X_MAX := 870.0
# How fast a rising arm drifts after the bird, in pixels per second.
const FOLLOW_SPEED := 260.0
const HOLD_TIME := 0.5
const RETRACT_TIME := 2.0
# Playback speed of the drawings, where 1 is the speed set in the editor.
const ANIMATION_SPEED := 0.35
const HIDE_DISTANCE := 400.0
const THUMP := preload("res://audio/dull_explosion.wav")

const WARNING := Color("#ff3303")

var _arms := {}
var _rings := {}
# Goes up whenever the arms start or stop, so old sets know to quit.
var _generation := 0
var _thump: AudioStreamPlayer

@onready var _world: Node = get_parent().get_parent()
@onready var _bird: Node = _world.get_node("Bird")
@onready var _music: AudioStreamPlayer2D = _world.get_node("Audio/Music")

func _ready() -> void:
	z_index = 5
	_thump = AudioStreamPlayer.new()
	_thump.stream = THUMP
	_thump.pitch_scale = 0.4
	add_child(_thump)
	for move in MOVES:
		_arms[move] = []
		for side in 2:
			_arms[move].append(_set_up_arm(move, side))

func _set_up_arm(move: String, side: int) -> Dictionary:
	var node: Area2D = _world.get_node(MOVES[move]["arms"][side])
	var sprite: AnimatedSprite2D = node.find_children("*", "AnimatedSprite2D")[0]
	# The arm is the area alone. The solid body inside it would shove the bird around.
	for body: CharacterBody2D in node.find_children("*", "CharacterBody2D"):
		body.collision_layer = 0
		body.collision_mask = 0
	var hit_center: Vector2 = MOVES[move]["hit_center"]
	if sprite.flip_h:
		hit_center.x = -hit_center.x
	hit_center += node.to_local(sprite.global_position)
	var collision: CollisionShape2D = node.get_node("CollisionShape2D")
	collision.position = hit_center
	if collision.shape is RectangleShape2D:
		collision.shape.size = FIST_HIT_SIZE
	else:
		collision.shape.radius = HAND_HIT_RADIUS
	var picture_height := sprite.sprite_frames.get_frame_texture(MOVES[move]["animation"], 0).get_size().y
	var wrist_below_hit: float = (MOVES[move]["wrist"] - picture_height / 2.0) * sprite.scale.y - MOVES[move]["hit_center"].y
	return {"node": node, "sprite": sprite, "hit_center": hit_center, "side": -1.0 if side == 0 else 1.0,
		"highest_y": SCREEN_BOTTOM - wrist_below_hit, "elapsed": 0.0, "land": Vector2.ZERO, "start": Vector2.ZERO}

# Plays the sets once and returns when the last one is over.
func play_round(sets: Array) -> void:
	_generation += 1
	await _play_sets(sets, _generation)
	await _wait(HOLD_TIME + RETRACT_TIME)

# Keeps repeating the sets, resting for this many seconds after each one, until stop().
func harass(sets: Array, rest: float) -> void:
	_generation += 1
	var generation := _generation
	var index := 0
	await _wait(rest)
	while generation == _generation:
		await _play_sets([sets[index % sets.size()]], generation)
		index += 1
		await _wait(rest)

func stop() -> void:
	_generation += 1

func _play_sets(sets: Array, generation: int) -> void:
	for attack_set in sets:
		var move: String = attack_set[0]
		for i in int(attack_set[1]):
			# Punches open with the left, grabs with the right.
			var side := i % 2 if move == "punch" else 1 - i % 2
			if move == "punch" and _bird_position().y < FIST_REACH_Y:
				# Same side, same rhythm, longer reach.
				await _strike("grab", _arms["grab"][side], maxi(attack_set[2], MIN_GRAB_BEATS), generation)
			else:
				await _strike(move, _arms[move][side], attack_set[2], generation)
			if generation != _generation:
				return
			if _bird.is_caught:
				while _bird.is_caught:
					await get_tree().process_frame
				await _wait(BEAT)
			if generation != _generation:
				return

# Returns just after the attack lands. The arm then pulls back by itself.
func _strike(move: String, arm: Dictionary, beats: int, generation: int) -> void:
	var spec: Dictionary = MOVES[move]
	var node: Area2D = arm["node"]
	# The position only updates when audio is mixed, so add the time since then.
	var late := fmod(_music.get_playback_position() + AudioServer.get_time_since_last_mix(), BEAT)
	if late > BEAT * 0.5:
		await _wait(BEAT - late)
		late = 0.0
		if generation != _generation:
			return

	arm["sprite"].speed_scale = ANIMATION_SPEED
	arm["sprite"].play(spec["animation"])
	node.modulate.a = 1.0
	node.process_mode = Node.PROCESS_MODE_INHERIT
	node.activate()
	node.monitoring = false

	arm["land"] = Vector2.ZERO
	arm["elapsed"] = 0.0
	var total := maxf(beats * BEAT - late, spec["strike"] + 0.3)
	var rise := create_tween()
	rise.tween_method(_rise.bind(arm, spec, total, generation), 0.0, total, total)
	await rise.finished
	_rings.erase(node)
	queue_redraw()
	if generation != _generation:
		_retract(arm)
		return
	_thump.play()
	if move == "grab":
		await _wait(HOLD_TIME)
		_retract(arm)
	else:
		_retract_after_hold(arm)

func _retract_after_hold(arm: Dictionary) -> void:
	await _wait(HOLD_TIME)
	_retract(arm)

# An arm on its way back is harmless.
func _retract(arm: Dictionary) -> void:
	var node: Area2D = arm["node"]
	_rings.erase(node)
	queue_redraw()
	node.monitoring = false
	var hidden_at: Vector2 = arm["start"] - _direction(arm) * HIDE_DISTANCE
	var back := create_tween()
	back.tween_method(_place.bind(arm), _center(arm), hidden_at, RETRACT_TIME).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	back.tween_callback(_put_away.bind(node))

func _put_away(node: Area2D) -> void:
	node.deactivate()
	node.process_mode = Node.PROCESS_MODE_DISABLED

# --- Movement ---

# The fingers slide into view first, then the arm rises to its landing point.
func _rise(elapsed: float, arm: Dictionary, spec: Dictionary, total: float, generation: int) -> void:
	var time_left := total - elapsed
	var node: Area2D = arm["node"]
	if time_left > spec["lock"] or arm["land"] == Vector2.ZERO:
		_follow_bird(arm, spec["ready_y"], elapsed - arm["elapsed"])
	elif generation == _generation:
		if not _rings.has(node):
			_rings[node] = {"at": arm["land"], "progress": 0.0}
			node.monitoring = true
		_rings[node]["progress"] = 1.0 - time_left / spec["lock"]
		queue_redraw()
	arm["elapsed"] = elapsed

	var peek_time: float = total - spec["strike"]
	if elapsed < peek_time:
		var hidden := pow(1.0 - elapsed / peek_time, 2.0)
		_place(arm["start"] - _direction(arm) * HIDE_DISTANCE * hidden, arm)
	else:
		var progress: float = (elapsed - peek_time) / spec["strike"]
		_place(arm["start"].lerp(arm["land"], ease(progress, -1.7)), arm)

func _follow_bird(arm: Dictionary, ready_y: float, delta: float) -> void:
	var bird := _bird_position()
	var target := Vector2(bird.x, clampf(bird.y, arm["highest_y"], ready_y - 200.0))
	# A new attack starts right under the bird, then only drifts after it.
	arm["land"] = target if arm["land"] == Vector2.ZERO else arm["land"].move_toward(target, FOLLOW_SPEED * delta)
	var land: Vector2 = arm["land"]
	var lean := (ready_y - land.y) * 0.6
	var x := clampf(land.x + arm["side"] * SIDE_REACH, START_X_MIN, START_X_MAX)
	arm["start"] = Vector2(clampf(x, land.x - lean, land.x + lean), ready_y)

func _bird_position() -> Vector2:
	return _bird.get_node("CollisionShape2D").global_position

func _direction(arm: Dictionary) -> Vector2:
	return arm["start"].direction_to(arm["land"])

# Puts the middle of the hit area at this point.
func _place(center: Vector2, arm: Dictionary) -> void:
	arm["node"].global_position = center - arm["hit_center"]

func _center(arm: Dictionary) -> Vector2:
	return arm["node"].to_global(arm["hit_center"])

# --- Drawing ---

func _draw() -> void:
	for ring in _rings.values():
		var radius := lerpf(190.0, 70.0, ring["progress"])
		draw_arc(ring["at"], radius, 0.0, TAU, 48, WARNING, 12.0, true)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
