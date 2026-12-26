extends Node2D
# Hit points for tougher enemies: a life bar under the enemy and a flash on every hit.

const FLASH_COLOR := Color(1.0, 0.3, 0.3)
const FLASH_TIME := 0.18
const BAR_HEIGHT := 16.0
const BAR_GAP := 30.0
# Keeps the bar visible when the enemy hangs off the bottom of the screen.
const LOWEST_Y := 635.0

var max_hp := 1
var hp := 1
var _sprite: CanvasItem
var _width := 0.0
var _rest_position := Vector2.ZERO
var _flash: Tween

# body is the enemy's collision shape; the bar is centred just below it. Use extra_gap when
# the drawing hangs lower than the shape.
func setup(sprite: CanvasItem, body: CollisionShape2D, hit_points: int, show_bar: bool, extra_gap := 0.0) -> void:
	_sprite = sprite
	var size: Vector2 = body.shape.size
	_width = clampf(size.x * 0.5, 200.0, 420.0)
	_rest_position = body.position + Vector2(0, size.y * 0.5 + BAR_GAP + extra_gap)
	position = _rest_position
	visible = show_bar
	z_index = 1
	refill(hit_points)

func refill(hit_points: int) -> void:
	max_hp = hit_points
	hp = hit_points
	_sprite.modulate = Color.WHITE
	queue_redraw()

# Returns true when this hit was the last one.
func take_hit() -> bool:
	hp -= 1
	queue_redraw()
	if _flash:
		_flash.kill()
	_sprite.modulate = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_sprite, "modulate", Color.WHITE, FLASH_TIME)
	return hp <= 0

func _process(_delta: float) -> void:
	position = _rest_position
	global_position.y = minf(global_position.y, LOWEST_Y)

func _draw() -> void:
	var left := -_width * 0.5
	var fraction := clampf(float(hp) / max_hp, 0.0, 1.0)
	var color := Color("#a6ff7a")
	if fraction <= 0.3:
		color = Color("#ff3303")
	elif fraction <= 0.6:
		color = Color("#ffd23f")
	draw_rect(Rect2(left - 4, -4, _width + 8, BAR_HEIGHT + 8), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(left, 0, _width * fraction, BAR_HEIGHT), color)
