extends CharacterBody2D
class_name IsoCharacter

## D&D 5r 2:1 Isometric Character Controller (Fighter / Wizard)
@export var character_name: String = "Valen"
@export var role: String = "fighter" # "fighter" or "wizard"
@export var move_speed: float = 92.0
@export var speed_feet: int = 30 # 6 tiles (5ft per tile)

@onready var sprite: Sprite2D = $Sprite2D

var anim_state: String = "idle"
var anim_timer: float = 0.0
var anim_frame: int = 0
var is_acting: bool = false
var target_pos: Vector2 = Vector2.ZERO
var has_target: bool = false

const ROW_COUNTS := {
	"fighter": {"idle": [0, 4, 6.0], "walk": [1, 4, 9.0], "slash": [2, 6, 14.0]},
	"wizard": {"idle": [0, 4, 6.0], "walk": [1, 4, 9.0], "cast_missile": [2, 5, 12.0], "cast_fireball": [3, 6, 12.0]}
}

func _ready() -> void:
	target_pos = global_position

func _physics_process(delta: float) -> void:
	if not is_acting:
		var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if input_dir != Vector2.ZERO:
			has_target = false
			# 2:1 isometric vertical foreshortening
			velocity = Vector2(input_dir.x, input_dir.y * 0.5).normalized() * move_speed
			sprite.flip_h = input_dir.x < 0.0
			_set_state("walk")
		elif has_target:
			var diff := target_pos - global_position
			if diff.length() > 3.0:
				velocity = diff.normalized() * move_speed
				sprite.flip_h = diff.x < 0.0
				_set_state("walk")
			else:
				velocity = Vector2.ZERO
				has_target = false
				_set_state("idle")
		else:
			velocity = Vector2.ZERO
			_set_state("idle")
		move_and_slide()
	_update_animation(delta)

func move_to_world(pos: Vector2) -> void:
	target_pos = pos
	has_target = true

func play_action(action_name: String) -> void:
	if not ROW_COUNTS[role].has(action_name):
		return
	is_acting = true
	velocity = Vector2.ZERO
	has_target = false
	anim_state = action_name
	anim_frame = 0
	anim_timer = 0.0

func _set_state(next_state: String) -> void:
	if anim_state != next_state:
		anim_state = next_state
		anim_frame = 0
		anim_timer = 0.0

func _update_animation(delta: float) -> void:
	var cfg: Array = ROW_COUNTS[role][anim_state]
	var row: int = cfg[0]
	var count: int = cfg[1]
	var fps: float = cfg[2]
	anim_timer += delta
	if anim_timer >= 1.0 / fps:
		anim_timer = 0.0
		anim_frame += 1
		if anim_frame >= count:
			if is_acting:
				is_acting = false
				_set_state("idle")
			else:
				anim_frame = 0
	sprite.frame_coords = Vector2i(anim_frame, row)
