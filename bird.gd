extends CharacterBody2D
const KILL_SOUND := preload("res://audio/dull_explosion.wav")
const GRAVITY = 100.0
# const FLAP_STRENGTH = -350.0 # original speed
var FLAP_STRENGTH = -350.0
const FLAP_STRENGTH_X = 400.0
const SPEED = 10.0
const TOP_Y = -850
const BOTTOM_Y = 1500
var MAX_HEARTS := 3
var HEARTS := 3
var IS_DEAD := false
var is_invincible := false
# Set while one of Zeus's hands is holding the bird.
var is_caught := false
var invincibility_duration := 1.6
var fireball = preload("res://fireball.tscn")
const GREEK_FREAK_FONT = preload("res://Greek-Freak.ttf")
var shots_fired: int = 0
var enemies_killed: int = 0
var damage_taken: int = 0
@onready var sprite:AnimatedSprite2D = $AnimatedSprite2D
@onready var hearts_container := get_tree().current_scene.get_node("Pausable/UI/HeartsContainer")
@onready var game_over_card := get_tree().current_scene.get_node("Pausable/UI/GameOver")
@onready var coinDisplay = get_tree().current_scene.get_node("Pausable/UI/Coins")
@onready var distanceDisplay = get_tree().current_scene.get_node("Pausable/UI/Distance")
@onready var dash_bar: ProgressBar = get_tree().current_scene.get_node("Pausable/UI/DashBar")
@onready var feathers:int = 0
@onready var coins: int = 0
@onready var distance:int = 0
var tracking = true
# multiply base speed
const DASH_MULTIPLIER := 5.0
# how long the burst lasts
const DASH_DURATION := 0.25
# lockout before next dash
const DASH_COOLDOWN := 2.0
#  how fast the second tap must come in
const DOUBLE_TAP_WINDOW := 0.3
# Galaga-style ammo: only this many shots can be in the air at once. A shot comes back
# when it hits something or leaves the screen, so hits reload faster than misses.
const MAX_SHOTS_LIMIT := 5
const SHOT_SPEED_LIMIT := 1600.0
const MAX_HEARTS_LIMIT := 5
# The ammo circles use the same red as the fireball drawing.
const AMMO_COLOR := Color("#ff3303")
const AMMO_ICON_SIZE := 52
var MAX_SHOTS := 3
var SHOT_SPEED := 800.0
var _shots_in_air := 0
# Kills in a row without a missed shot. Each one raises the pitch of the kill sound.
var kill_streak := 0
var _kill_sound: AudioStreamPlayer
var _big_kill_sound: AudioStreamPlayer
var _ammo_row: HBoxContainer
var _dash_active := false
var _dash_dir := 0
var _dash_timer := 0.0
var _cooldown_timer := 0.0
var _last_tap_time := {"fly-left": -1.0, "fly-right": -1.0}

func is_protected() -> bool:
	return IS_DEAD or is_invincible or is_caught

func fall_damage():
	if is_protected():
		return  # Ignore damage if dead or invincible
	damage_taken += 1
	get_tree().current_scene.get_node("Pausable/Audio/FallDamage").play()
	# Start invincibility period
	remove_heart()  # Only call once
	is_invincible = true
	respawn()
	await start_invincibility_visual()  # Wait for visual to complete
	
	if HEARTS <= 0:
		die()
	else:
		# End invincibility after duration
		is_invincible = false

func remove_heart():
	if HEARTS <= 0 or is_invincible:
		return
	HEARTS -= 1
	var heart_to_hide = hearts_container.get_child(HEARTS)
	var c = heart_to_hide.modulate
	heart_to_hide.modulate = Color(c.r, c.g, c.b, 0.0)
	
func add_heart():
	if IS_DEAD or MAX_HEARTS == HEARTS:
		return
	# Get the heart that was previously hidden
	var heart_to_show = hearts_container.get_child(HEARTS)
	heart_to_show.visible = true  # Ensure it's visible
	var c = heart_to_show.modulate
	heart_to_show.modulate = Color(c.r, c.g, c.b, 1.0)
	HEARTS += 1
 
func heal(amount: int): 
	for i in range(amount):
		add_heart()
	print("Healed! Current health: ", HEARTS, "/", MAX_HEARTS)
	
func add_coin(amount: int):
	coins += amount
	coinDisplay.text = str(coins)
	print("Coin added! Current coins: ", coins)
	
func shoot():
	shots_fired += 1
	var bullet = fireball.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = $Muzzle.global_position
	bullet.get_node("Area2D").speed = SHOT_SPEED
	_shots_in_air += 1
	bullet.tree_exited.connect(_on_shot_gone)
	_update_ammo()
	

func _ready() -> void:
	coinDisplay.text = str(feathers)
	add_to_group("player")
	print("Global Position: ", global_position)
	position.x = 300
	position.y = -100
	$BirdHurtBox.body_entered.connect(_on_body_entered)
	sprite.play("fly")
	_setup_ammo()
	_track_distance()

func _setup_ammo() -> void:
	dash_bar.visible = false
	_ammo_row = HBoxContainer.new()
	_ammo_row.position = Vector2(69, 125)
	dash_bar.get_parent().add_child.call_deferred(_ammo_row)
	_ammo_row.add_theme_constant_override("separation", 18)
	var circle := StyleBoxFlat.new()
	circle.bg_color = AMMO_COLOR
	circle.set_corner_radius_all(AMMO_ICON_SIZE / 2)
	circle.corner_detail = 16
	for i in MAX_SHOTS_LIMIT:
		var icon := Panel.new()
		icon.add_theme_stylebox_override("panel", circle)
		icon.custom_minimum_size = Vector2(AMMO_ICON_SIZE, AMMO_ICON_SIZE)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo_row.add_child(icon)
	_update_ammo()

	_kill_sound = _add_sound_player(KILL_SOUND, 0.0)
	_big_kill_sound = _add_sound_player(KILL_SOUND, 3.0)
	_big_kill_sound.pitch_scale = 0.6

# Lets a few explosions overlap instead of cutting each other off.
func _add_sound_player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	player.max_polyphony = 4
	add_child(player)
	return player

# Bright icons are ready to fire, faint ones are in the air.
func _update_ammo() -> void:
	for i in _ammo_row.get_child_count():
		var icon: Panel = _ammo_row.get_child(i)
		icon.visible = i < MAX_SHOTS
		icon.modulate.a = 1.0 if i < MAX_SHOTS - _shots_in_air else 0.2

func _on_shot_gone() -> void:
	if not is_inside_tree():
		return
	_shots_in_air -= 1
	_update_ammo()

func shot_missed() -> void:
	kill_streak = 0


func _track_distance():
	while tracking:
		if !get_tree().paused:
			await get_tree().create_timer(2).timeout
			distance += 1
			distanceDisplay.text =  str(distance) + " Meters"
		else:
			await get_tree().process_frame

func _on_body_entered(body):
	print("Collision with:", body.name)
	if body.is_in_group("ZeusHand"):
		hide_body()
	if body.is_in_group("hazard"):
		take_damage()
	if body.is_in_group("heal"):
		heal(1)
	if body.is_in_group("coins"):
		add_coin(1)

	
func hide_body():
	is_caught = true
	sprite.visible = false
	await get_tree().create_timer(2.5, false).timeout
	sprite.visible = true
	position.x = 300
	position.y = -2000
	is_caught = false
	if IS_DEAD:
		return
	# A moment of safety after being let go.
	is_invincible = true
	await start_invincibility_visual()
	is_invincible = false
		
# big is for giants and bosses, which get a deeper, slower explosion.
func add_kill(big := false) -> void:
	enemies_killed += 1
	if big:
		_big_kill_sound.play()
	else:
		_kill_sound.pitch_scale = minf(1.0 + kill_streak * 0.03, 1.3)
		_kill_sound.play()
	kill_streak += 1

func add_max_shots() -> void:
	MAX_SHOTS = mini(MAX_SHOTS + 1, MAX_SHOTS_LIMIT)
	_update_ammo()

func add_max_hearts() -> void:
	MAX_HEARTS = mini(MAX_HEARTS + 1, MAX_HEARTS_LIMIT)

func add_flap_strength(amount: float) -> void:
	FLAP_STRENGTH -= amount

func add_shot_speed(amount: float) -> void:
	SHOT_SPEED = minf(SHOT_SPEED + amount, SHOT_SPEED_LIMIT)

func take_damage():
	if is_protected():
		return  # Ignore damage if dead or invincible
	damage_taken += 1
	# Start invincibility period
	remove_heart()
	is_invincible = true
	
	print("Player took damage! Hearts left:", HEARTS)
	sprite.play("shocked")
	
	if HEARTS <= 0:
		die()
	else:
		# Run invincibility visual and timer
		await start_invincibility_visual()
		is_invincible = false

# Visual feedback during invincibility
func start_invincibility_visual():
	# Blink effect - now matches invincibility_duration
	var blink_count = int(invincibility_duration * 5)  # 5 blinks per second
	for i in range(blink_count):
		sprite.modulate.a = 0.5  # Semi-transparent
		await get_tree().create_timer(0.1).timeout
		sprite.modulate.a = 1.0  # Fully visible
		await get_tree().create_timer(0.1).timeout
	
	# Ensure sprite is fully visible at the end
	sprite.modulate.a = 1.0

func die():
	if IS_DEAD:
		return
	IS_DEAD = true
	tracking = false
	velocity = Vector2.ZERO
	print("GAME OVER")
	call_deferred("_disable_gameplay_for_game_over")
	var scene = get_tree().current_scene
	var audio_root = scene.get_node("Pausable/Audio")
	for child in audio_root.get_children():
		if (child is AudioStreamPlayer or child is AudioStreamPlayer2D) and child.name != "Music":
			child.stop()
	var scrollSprite: AnimatedSprite2D = scene.get_node("Pausable/UI/GameOverScroll")
	scene.get_node("Pausable/UI/GameOverScroll").visible = true
	scene.get_node("Pausable/UI/GameOver").visible = true
	scene.get_node("Control/Paper").play()
	await get_tree().create_timer(0.5).timeout
	scrollSprite.play()
	await get_tree().create_timer(1).timeout
	scene.get_node("Control/ZeusGameOver").play()
	scene.get_node("Pausable/Bird").visible = false
	await get_tree().create_timer(0.5).timeout
	_show_game_over_stats()

func _show_game_over_stats() -> void:
	var ui: CanvasLayer = get_tree().current_scene.get_node("Pausable/UI")
	var vp_center: Vector2 = get_viewport_rect().size / 2.0
	var color = Color8(33, 27, 197)

	var container = VBoxContainer.new()
	container.position = vp_center + Vector2(-480, -375)
	container.custom_minimum_size = Vector2(520, 340)
	container.alignment = BoxContainer.ALIGNMENT_CENTER

	var stats = [
		["Wave Reached", get_tree().current_scene.waveManager.current_wave],
		["Shots Fired", shots_fired],
		["Enemies Killed", enemies_killed],
		["Accuracy", int((enemies_killed / float(shots_fired)) * 100) if shots_fired > 0 else 0],
		["Damage Taken", damage_taken],
		["Score", coins],
		["Miles Traveled", distance],
	]
	var intro := Label.new()
	intro.text = "GAME OVER"
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	intro.add_theme_font_override("font", GREEK_FREAK_FONT)
	intro.add_theme_font_size_override("font_size", 125)
	intro.add_theme_color_override("font_color", color)
	container.add_child(intro)
	
	for stat in stats:
		var label := Label.new()
		label.text = "%s ................ %d" % [stat[0], stat[1]]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", GREEK_FREAK_FONT)
		label.add_theme_font_size_override("font_size", 72)
		label.add_theme_color_override("font_color", color)
		container.add_child(label) 

	ui.add_child(container)

func _disable_gameplay_for_game_over() -> void:
	var scene = get_tree().current_scene
	scene.get_node("Pausable/Bird").process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("Pausable/Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("Pausable/Enemies2").process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("Pausable/CloudEnemies").process_mode = Node.PROCESS_MODE_DISABLED
		
func respawn() -> void:
	position.x = -100
	position.y = -1350

func _on_area_2d_body_entered(body):
	_on_body_entered(body)

func _physics_process(delta: float) -> void:
	if IS_DEAD:
		return
	# Add the gravity.
	velocity.y += GRAVITY * delta
	velocity.y = clamp(velocity.y, FLAP_STRENGTH, GRAVITY)
	velocity.x = 0
	position.y = clamp(position.y, TOP_Y, BOTTOM_Y)
	position.x = clamp(position.x, 20, 2500) # 20 is the left edge of the screen
	
	if(position.y > 1000):
		fall_damage()

	_update_dash(delta)
	
	if Input.is_action_just_pressed("Fire"):
		_try_fire()
	
	if Input.is_action_pressed("fly"):
		velocity.y = FLAP_STRENGTH
		sprite.play("fly")
	
	if Input.is_action_pressed("fly-down"):
		velocity.y = -FLAP_STRENGTH
		sprite.play("fly")

	var move_x := _get_horizontal_velocity()
	if move_x != 0.0:
		velocity.x = move_x
		sprite.play("fly")

	move_and_slide()

func _update_dash(delta: float) -> void:
	if _dash_timer > 0.0:
		_dash_timer -= delta
		if _dash_timer <= 0.0:
			_dash_active = false
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	var now := Time.get_ticks_msec() / 1000.0
	for action in ["fly-right", "fly-left"]:
		if Input.is_action_just_pressed(action):
			var dir := 1 if action == "fly-right" else -1
			if now - _last_tap_time[action] <= DOUBLE_TAP_WINDOW and _cooldown_timer <= 0.0:
				_dash_active = true
				_dash_dir = dir
				_dash_timer = DASH_DURATION
				_cooldown_timer = DASH_COOLDOWN
			_last_tap_time[action] = now

func _try_fire() -> void:
	if not is_caught and _shots_in_air < MAX_SHOTS:
		shoot()

func _get_horizontal_velocity() -> float:
	if _dash_active:
		return FLAP_STRENGTH_X * DASH_MULTIPLIER * _dash_dir
	if Input.is_action_pressed("fly-right"):
		return FLAP_STRENGTH_X
	if Input.is_action_pressed("fly-left"):
		return -FLAP_STRENGTH_X
	return 0.0
