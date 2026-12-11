extends Node2D
class_name DnDVFXManager

## Handles D&D 5r Pixel VFX: Longsword Slash (with hitstop), Magic Missile (3 darts), Fireball (20ft AoE)
@export var slash_tex: Texture2D = preload("res://assets/sprites/vfx_slash.png")
@export var missile_tex: Texture2D = preload("res://assets/sprites/vfx_magic_missile.png")
@export var fireball_tex: Texture2D = preload("res://assets/sprites/vfx_fireball.png")

func spawn_slash(pos: Vector2, flip_x: bool = false) -> void:
	_spawn_sheet_vfx(slash_tex, pos, 5, 16.0, flip_x, true)
	# Hitstop freeze (60ms) for crisp melee impact
	Engine.time_scale = 0.08
	await get_tree().create_timer(0.06, true, false, true).timeout
	Engine.time_scale = 1.0

func spawn_magic_missiles(origin: Vector2, target: Vector2, count: int = 3) -> void:
	for i in range(count):
		var dart := Sprite2D.new()
		dart.texture = missile_tex
		dart.hframes = 4
		dart.global_position = origin + Vector2(0, -14)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		dart.material = mat
		add_child(dart)
		var arc_offset := Vector2(randf_range(-28, 28), -26 - i * 8)
		var mid := (origin + target) * 0.5 + arc_offset
		var tw := create_tween()
		tw.tween_property(dart, "global_position", mid, 0.18 + i * 0.05).set_trans(Tween.TRANS_SINE)
		tw.tween_property(dart, "global_position", target + Vector2(0, -10), 0.16).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func(): dart.queue_free())

func spawn_fireball(origin: Vector2, target: Vector2) -> void:
	var orb := Sprite2D.new()
	orb.texture = fireball_tex
	orb.hframes = 6
	orb.frame = 0
	orb.scale = Vector2(0.5, 0.5)
	orb.global_position = origin + Vector2(0, -16)
	add_child(orb)
	var tw := create_tween()
	tw.tween_property(orb, "global_position", target, 0.34).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		orb.queue_free()
		_spawn_sheet_vfx(fireball_tex, target, 6, 12.0, false, true)
	)

func _spawn_sheet_vfx(tex: Texture2D, pos: Vector2, frames: int, fps: float, flip_x: bool, additive: bool) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.hframes = frames
	sp.flip_h = flip_x
	sp.global_position = pos
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		sp.material = mat
	add_child(sp)
	for f in range(frames):
		sp.frame = f
		await get_tree().create_timer(1.0 / fps).timeout
	sp.queue_free()
