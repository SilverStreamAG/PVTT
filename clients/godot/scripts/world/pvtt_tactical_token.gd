extends Control
class_name PvttTacticalToken
## PVTT 2D 等距像素战棋 Token（全身序列帧动画 + BG3 鎏金底座环 + 血条）
## 完整实现 ActionBus / CombatWorkflowCPR / CampaignSaveManager 所需的 Token 接口契约。

signal clicked(token_id: String)

const FIGHTER_SHEET := "res://assets/sprites/fighter_sheet.png"
const WIZARD_SHEET := "res://assets/sprites/wizard_sheet.png"

const ANIM_SPECS := {
	"fighter": {"idle": [0, 4, 6.0], "walk": [1, 4, 9.0], "attack": [2, 6, 14.0]},
	"wizard": {"idle": [0, 4, 6.0], "walk": [1, 4, 9.0], "attack": [3, 6, 12.0]},
}

var instance_id: String = ""
var asset_id: String = ""
var character_ref: String = ""
var token_name: String = ""
var faction: String = "player" # "player" | "enemy" | "neutral"
var grid_pos: Vector2i = Vector2i.ZERO
var size_tiles: int = 1
var hp: int = 10
var max_hp: int = 10
var temp_hp: int = 0
var ac: int = 10
var base_speed_ft: int = 30
var remaining_speed_ft: int = 30
var elevation_ft: int = 0
var conditions: Array = []
var exhaustion_level: int = 0
var turn_resources: Dictionary = {"action": true, "bonus": true, "reaction": true}
var character_data: Dictionary = {}

var _portrait_tex: Texture2D
var _sprite: Sprite2D
var _role_key: String = "fighter"
var _use_sheet: bool = false
var _anim_state: String = "idle"
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _is_selected: bool = false
var _is_active_turn: bool = false
var _is_targeted: bool = false
var _tile_px: float = 54.0

func setup_from_combatant(c: Dictionary, start_grid: Vector2i, tile_px: float) -> void:
	instance_id = str(c.get("id", "token"))
	token_name = str(c.get("name", instance_id))
	faction = "player" if bool(c.get("ally", false)) else "enemy"
	grid_pos = start_grid
	hp = int(c.get("hp", 10))
	max_hp = maxi(1, int(c.get("max_hp", 10)))
	temp_hp = int(c.get("temp_hp", 0))
	ac = int(c.get("ac", 10))
	base_speed_ft = int(c.get("speed_ft", 30))
	remaining_speed_ft = base_speed_ft
	conditions = (c.get("conditions", []) as Array).duplicate()
	exhaustion_level = int(c.get("exhaustion_level", 0))
	turn_resources = (c.get("action_economy", {"action": true, "bonus": true, "reaction": true}) as Dictionary).duplicate(true)
	asset_id = str(c.get("portrait", ""))
	if not asset_id.is_empty() and ResourceLoader.exists(asset_id):
		_portrait_tex = load(asset_id)

	_tile_px = tile_px
	var dim := Vector2(tile_px * 1.15, tile_px * 1.15)
	custom_minimum_size = dim
	size = dim
	tooltip_text = "%s (HP %d/%d, AC %d)" % [token_name, hp, max_hp, ac]
	mouse_filter = Control.MOUSE_FILTER_PASS

	_setup_animated_sprite()
	queue_redraw()

func _setup_animated_sprite() -> void:
	if _sprite != null:
		_sprite.queue_free()
		_sprite = null
	_use_sheet = false

	var cls_str := str(character_data.get("class", "")).to_lower()
	var is_caster := (instance_id == "eldrin" or instance_id == "sylvia" or "wizard" in asset_id or "ranger" in asset_id or "wizard" in cls_str)
	var is_martial := (instance_id == "aldrich" or instance_id == "orc_berserker" or instance_id == "goblin_archer" or "paladin" in asset_id or "orc" in asset_id or "goblin" in asset_id)

	var sheet_path := ""
	var vframes := 3
	if is_caster and ResourceLoader.exists(WIZARD_SHEET):
		sheet_path = WIZARD_SHEET
		_role_key = "wizard"
		vframes = 4
	elif is_martial and ResourceLoader.exists(FIGHTER_SHEET):
		sheet_path = FIGHTER_SHEET
		_role_key = "fighter"
		vframes = 3

	if not sheet_path.is_empty():
		var tex := load(sheet_path) as Texture2D
		if tex != null:
			_sprite = Sprite2D.new()
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite.hframes = 6
			_sprite.vframes = vframes
			_sprite.frame = 0
			_sprite.flip_h = (faction == "enemy")
			if faction == "enemy":
				_sprite.modulate = Color(1.0, 0.78, 0.72, 1.0)
			add_child(_sprite)
			_use_sheet = true
			_layout_sprite()

func _layout_sprite() -> void:
	if _sprite == null:
		return
	var scale_f := clampf(size.x / 34.0, 1.25, 2.5)
	_sprite.scale = Vector2(scale_f, scale_f)
	_sprite.position = Vector2(size.x * 0.5, size.y * 0.54)

func _process(delta: float) -> void:
	if not _use_sheet or _sprite == null:
		return
	var role_map: Dictionary = ANIM_SPECS.get(_role_key, ANIM_SPECS["fighter"])
	var spec: Array = role_map.get(_anim_state, role_map["idle"])
	var row: int = int(spec[0])
	var count: int = int(spec[1])
	var fps: float = float(spec[2])
	_anim_timer += delta * fps
	if _anim_timer >= 1.0:
		var steps := int(_anim_timer)
		_anim_timer -= float(steps)
		if _anim_state == "attack" and _anim_frame + steps >= count:
			_anim_state = "idle"
			_anim_frame = 0
		else:
			_anim_frame = (_anim_frame + steps) % count
	_sprite.frame_coords = Vector2i(_anim_frame, row)

func play_anim(state_name: String, facing_x: float = 0.0) -> void:
	_anim_state = state_name
	_anim_frame = 0
	_anim_timer = 0.0
	if _sprite != null and absf(facing_x) > 1.0:
		_sprite.flip_h = facing_x < 0.0

func set_grid_pos(new_pos: Vector2i, tile_px: float = 54.0) -> void:
	grid_pos = new_pos
	_tile_px = tile_px
	_layout_sprite()
	queue_redraw()

func update_hp(new_hp: int, new_max: int) -> void:
	hp = clampi(new_hp, 0, maxi(1, new_max))
	max_hp = maxi(1, new_max)
	tooltip_text = "%s (HP %d/%d, AC %d)" % [token_name, hp, max_hp, ac]
	queue_redraw()

func update_temp_hp(new_temp: int) -> void:
	temp_hp = maxi(0, new_temp)
	queue_redraw()

func update_conditions(new_conds: Array, new_exh: int) -> void:
	conditions = new_conds.duplicate()
	exhaustion_level = clampi(new_exh, 0, 6)
	queue_redraw()

func set_highlight_state(selected: bool, active_turn: bool, targeted: bool = false) -> void:
	_is_selected = selected
	_is_active_turn = active_turn
	_is_targeted = targeted
	queue_redraw()

func get_turn_resources_snapshot() -> Dictionary:
	return turn_resources.duplicate(true)

func to_token_data() -> Dictionary:
	return {
		"instance_id": instance_id,
		"asset_id": asset_id,
		"character_ref": character_ref,
		"name": token_name,
		"faction": faction,
		"grid_pos": grid_pos,
		"size_tiles": size_tiles,
		"hp": hp,
		"max_hp": max_hp,
		"temp_hp": temp_hp,
		"ac": ac,
		"base_speed_ft": base_speed_ft,
		"remaining_speed_ft": remaining_speed_ft,
		"elevation_ft": elevation_ft,
		"conditions": conditions.duplicate(),
		"exhaustion_level": exhaustion_level,
		"turn_resources": turn_resources.duplicate(true),
	}

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(instance_id)

func _draw() -> void:
	var foot_center := Vector2(size.x * 0.5, size.y * 0.74)
	var rx := size.x * 0.34
	var ry := size.y * 0.16
	var ring_col := PvttTokens.COL_EMERALD if faction == "player" else PvttTokens.COL_CRIMSON

	# Ground drop shadow ellipse
	_draw_iso_ellipse(foot_center + Vector2(0, 2.0), rx * 1.05, ry * 1.05, Color(0.03, 0.02, 0.02, 0.55), true)

	# Selection / active-turn / target halo
	if _is_targeted:
		_draw_iso_ellipse(foot_center, rx * 1.28, ry * 1.28, PvttTokens.COL_CRIMSON, false, 2.5)
	elif _is_active_turn:
		_draw_iso_ellipse(foot_center, rx * 1.24, ry * 1.24, PvttTokens.COL_BRASS_BRIGHT, false, 2.5)
	elif _is_selected:
		_draw_iso_ellipse(foot_center, rx * 1.18, ry * 1.18, PvttTokens.COL_ARCANE, false, 2.0)

	# Faction ring under feet
	_draw_iso_ellipse(foot_center, rx, ry, ring_col, false, 2.2)

	# Fallback medallion portrait for creatures without sprite sheet (e.g., Warg)
	if not _use_sheet:
		var center := Vector2(size.x * 0.5, size.y * 0.48)
		var radius := minf(size.x, size.y) * 0.34
		draw_circle(center, radius, PvttTokens.COL_WALNUT)
		if _portrait_tex != null:
			var icon_sz := radius * 1.5
			draw_texture_rect(_portrait_tex, Rect2(center - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz)), false)
		draw_arc(center, radius, 0.0, TAU, 28, ring_col, 2.5, true)
		draw_arc(center, radius - 1.8, 0.0, TAU, 28, PvttTokens.COL_BRASS, 1.0, true)

	# Mini HP bar below feet
	var bar_w := size.x * 0.68
	var bar_h := 4.5
	var bar_pos := Vector2((size.x - bar_w) * 0.5, size.y - 6.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.07, 0.06, 0.05, 0.92), true)
	var hp_ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), ring_col, true)
	if temp_hp > 0:
		var temp_ratio := clampf(float(temp_hp) / maxf(1.0, float(max_hp)), 0.0, 0.45)
		draw_rect(Rect2(bar_pos + Vector2(0, -2.0), Vector2(bar_w * temp_ratio, 1.8)), PvttTokens.COL_ARCANE, true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), PvttTokens.COL_BRASS_DIM, false, 1.0)

func _draw_iso_ellipse(center: Vector2, rx: float, ry: float, col: Color, filled: bool, width: float = 1.5) -> void:
	var pts := PackedVector2Array()
	var segs := 28
	for i in range(segs + (0 if filled else 1)):
		var ang := float(i) / float(segs) * TAU
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	if filled:
		draw_colored_polygon(pts, col)
	else:
		draw_polyline(pts, col, width, true)
