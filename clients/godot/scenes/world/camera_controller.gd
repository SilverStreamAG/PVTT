class_name CameraController
extends Camera2D

const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 6.0
const ZOOM_STEP: float = 1.15

var _is_panning: bool = false
var _space_pressed: bool = false
var _focus_tween: Tween = null


func _ready() -> void:
	zoom = Vector2(3.0, 3.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode == KEY_SPACE:
			_space_pressed = key_ev.pressed
			if not _space_pressed:
				_is_panning = false

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and _space_pressed:
			_is_panning = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at_cursor(ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at_cursor(1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and _is_panning:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		global_position -= mm.relative / zoom
		get_viewport().set_input_as_handled()


func _zoom_at_cursor(factor: float) -> void:
	var before_world: Vector2 = get_global_mouse_position()
	var new_zoom_val: float = clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(new_zoom_val, new_zoom_val)
	var after_world: Vector2 = get_global_mouse_position()
	global_position += (before_world - after_world)


func focus_on(world_pos: Vector2) -> void:
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.tween_property(self, "global_position", world_pos, 0.25) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)
