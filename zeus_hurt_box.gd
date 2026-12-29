extends Area2D
# One of Zeus's grabbing hands. zeus_arms.gd moves it.
@onready var sprite:AnimatedSprite2D = $ZeusHand/ZeusHandAnimation

func deactivate():
	visible = false
	set_physics_process(false)
	set_process(false)
	collision_layer = 0
	collision_mask = 0
	for child in get_children():
		if child is CollisionShape2D:
			child.disabled = true

func activate():
	visible = true
	set_physics_process(true)
	set_process(true)
	collision_layer = 1  # Or whatever your original layer was
	collision_mask = 1   # Or whatever your original mask was
	for child in get_children():
		if child is CollisionShape2D:
			child.disabled = false

func _ready():
	process_mode = Node.PROCESS_MODE_DISABLED
	add_to_group("hazard")
	add_to_group("ZeusHand")
	connect("body_entered", Callable(self, "_on_hit"))

func _on_hit(body: Node2D) -> void:
	if body.name != "Bird" or body.is_protected():
		return
	var audio := get_tree().current_scene.get_node("Pausable/Audio")
	audio.get_node("Strangle").play()
	audio.get_node("ZeusLaugh").play()
	body.take_damage()
	body.hide_body()
	sprite.play("HandGrab")
