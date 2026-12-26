# Effects.gd
extends Node

func flash_opacity(node: Node):
	var t = node.get_tree().create_tween()
	t.tween_property(node, "modulate:a", 0.3, 0.1)
	t.tween_property(node, "modulate:a", 1.0, 0.1)

var _in_hit_stop := false

# Freezes the game for an instant and jolts the camera, so big kills land hard.
func punch(strength: float = 18.0) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera:
		var shake := camera.create_tween()
		for i in 5:
			shake.tween_property(camera, "offset", Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength, 0.04)
		shake.tween_property(camera, "offset", Vector2.ZERO, 0.04)
	if _in_hit_stop:
		return
	_in_hit_stop = true
	var normal_speed := Engine.time_scale
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.05, true, false, true).timeout
	Engine.time_scale = normal_speed
	_in_hit_stop = false
