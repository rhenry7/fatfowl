extends Node2D
# Makes the bird feel like it is flying: clouds stream past in layers, the far ones small and
# slow and the near ones big and fast. Clouds that leave on the left come back on the right
# with a new shape, size and height, so the sky never visibly repeats.
#
# To retune it, edit LAYERS (far to near):
#   speed   pixels per second
#   scale   [smallest, largest]
#   gap     [shortest, longest] empty space between clouds, in pixels
#   heights bands the clouds appear in, as [top, bottom]. Near clouds stay out of the middle,
#           where the fighting is.
#   alpha   lower is hazier
#   sway    how far the layer slides, in pixels, when the bird flies up or down
const LAYERS: Array[Dictionary] = [
	{"speed": 60.0, "scale": [0.3, 0.45], "gap": [150, 500], "heights": [[-800, 250]], "alpha": 0.55, "sway": 12.0},
	{"speed": 170.0, "scale": [0.55, 0.8], "gap": [250, 800], "heights": [[-820, -450], [150, 480]], "alpha": 0.8, "sway": 35.0},
	{"speed": 400.0, "scale": [1.1, 1.5], "gap": [400, 1200], "heights": [[-960, -860], [430, 600]], "alpha": 1.0, "sway": 80.0},
]
# The painted backgrounds drift too, very slowly.
const PAINTING_SPEED := 12.0
# Everything speeds up a little with each wave, up to this.
const SPEED_PER_WAVE := 0.04
const MAX_WAVE_SPEED := 1.8
# How much flying forwards or backwards changes the speed.
const BIRD_SPEED_EFFECT := 0.35

const SCREEN_LEFT := -1266.0
const SCREEN_RIGHT := 1134.0
const SCREEN_CENTER_Y := -129.0
const EDGE_MARGIN := 100.0

# Each picture is mostly empty, so these cut out just the cloud.
const CLOUDS := [
	[preload("res://background/SkyBG_Ikarus/Untitled_Artwork-1 12.png"), Rect2(285, 58, 2145, 327)],
	[preload("res://background/SkyBG_Ikarus/Untitled_Artwork-3 7.png"), Rect2(2047, 676, 1120, 240)],
	[preload("res://background/SkyBG_Ikarus/Untitled_Artwork-11 2.png"), Rect2(2176, 1042, 971, 216)],
	[preload("res://background/SkyBG_Ikarus/Untitled_Artwork-5 6.png"), Rect2(70, 1332, 1398, 288)],
	[preload("res://background/SkyBG_Ikarus/Untitled_Artwork-4 7.png"), Rect2(1747, 1429, 1424, 298)],
]

var _layers: Array[Node2D] = []
var _paintings: Array[Sprite2D] = []
var _painting_homes: Array[float] = []
var _painting_offset := 0.0
var _speed := 1.0
var _sway := 0.0

@onready var _bird: CharacterBody2D = get_node("../../Bird")

func _ready() -> void:
	for config in LAYERS:
		var layer := Node2D.new()
		layer.modulate.a = config["alpha"]
		add_child(layer)
		_layers.append(layer)
		# Fill the screen and a bit beyond, so clouds are already there at the start.
		var x := SCREEN_LEFT - randf_range(0, 600)
		while x < SCREEN_RIGHT + 1500.0:
			var cloud := Sprite2D.new()
			cloud.centered = false
			layer.add_child(cloud)
			x = _place(cloud, config, x)
	for painting_name in ["Bg1", "Bg2", "Bg3"]:
		_tile(get_node("../" + painting_name))

# Gives a cloud a new look with its left side at x. Returns where the next one may start.
func _place(cloud: Sprite2D, config: Dictionary, x: float) -> float:
	var picture: Array = CLOUDS.pick_random()
	cloud.texture = picture[0]
	cloud.region_enabled = true
	cloud.region_rect = picture[1]
	cloud.flip_h = randf() < 0.5
	cloud.scale = Vector2.ONE * randf_range(config["scale"][0], config["scale"][1])
	var band: Array = config["heights"].pick_random()
	cloud.position = Vector2(x, randf_range(band[0], band[1]))
	return _right_side(cloud) + randf_range(config["gap"][0], config["gap"][1])

func _right_side(cloud: Sprite2D) -> float:
	return cloud.position.x + cloud.region_rect.size.x * cloud.scale.x

# Mirrored copies join up without a seam. They are children, so they fade with the original.
func _tile(painting: Sprite2D) -> void:
	var width := painting.texture.get_width() - 1.0
	for i in [1, 2]:
		var copy := Sprite2D.new()
		copy.texture = painting.texture
		copy.flip_h = i == 1
		copy.position.x = width * i
		painting.add_child(copy)
	_paintings.append(painting)
	_painting_homes.append(painting.position.x)

func _process(delta: float) -> void:
	var wave: int = get_tree().current_scene.waveManager.current_wave
	var wave_speed := minf(1.0 + SPEED_PER_WAVE * wave, MAX_WAVE_SPEED)
	var push := clampf(_bird.velocity.x / _bird.FLAP_STRENGTH_X, -1.0, 3.0) if not _bird.IS_DEAD else 0.0
	_speed = lerpf(_speed, wave_speed * (1.0 + push * BIRD_SPEED_EFFECT), minf(3.0 * delta, 1.0))
	var height: float = _bird.get_node("CollisionShape2D").global_position.y - SCREEN_CENTER_Y
	_sway = lerpf(_sway, clampf(-height / 700.0, -1.0, 1.0), minf(2.5 * delta, 1.0))

	for i in _layers.size():
		_layers[i].position.y = _sway * LAYERS[i]["sway"]
		_scroll_layer(_layers[i], LAYERS[i], LAYERS[i]["speed"] * _speed * delta)
	_scroll_paintings(PAINTING_SPEED * _speed * delta)

func _scroll_layer(layer: Node2D, config: Dictionary, distance: float) -> void:
	var last_right := SCREEN_RIGHT + EDGE_MARGIN
	for cloud: Sprite2D in layer.get_children():
		cloud.position.x -= distance
		last_right = maxf(last_right, _right_side(cloud))
	for cloud: Sprite2D in layer.get_children():
		if _right_side(cloud) < SCREEN_LEFT - EDGE_MARGIN:
			_place(cloud, config, last_right + randf_range(config["gap"][0], config["gap"][1]))
			last_right = _right_side(cloud)

func _scroll_paintings(distance: float) -> void:
	_painting_offset += distance
	for i in _paintings.size():
		# Each painting removes itself once it has faded out.
		if is_instance_valid(_paintings[i]):
			var loop := (_paintings[i].texture.get_width() - 1.0) * 2.0 * _paintings[i].scale.x
			_paintings[i].position.x = _painting_homes[i] - fmod(_painting_offset, loop)
