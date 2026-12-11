extends Control
class_name PvttTacticalToken
## PVTT 战棋棋子 Token（BG3 × HD-2D 鎏金微缩棋子）
## 完整实现 ActionBus / CombatWorkflowCPR / CampaignSaveManager 所需的 Token 接口契约。

signal clicked(token_id: String)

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
	custom_minimum_size = Vector2(tile_px * size_tiles, tile_px * size_tiles)
	size = custom_minimum_size
	tooltip_text = "%s (HP %d/%d, AC %d)" % [token_name, hp, max_hp, ac]
	mouse_filter = Control.MOUSE_FILTER_PASS
	queue_redraw()

func set_grid_pos(new_pos: Vector2i, tile_px: float = 54.0) -> void:
	grid_pos = new_pos
	_tile_px = tile_px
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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(instance_id)

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42

	# Ground drop shadow
	draw_circle(center + Vector2(0, 4), radius * 1.02, Color(0.03, 0.02, 0.02, 0.62))

	# Outer active / target / selection halo
	if _is_targeted:
		draw_arc(center, radius + 5.0, 0.0, TAU, 36, PvttTokens.COL_CRIMSON, 3.0, true)
	elif _is_active_turn:
		draw_arc(center, radius + 4.5, 0.0, TAU, 36, PvttTokens.COL_BRASS_BRIGHT, 3.0, true)
	elif _is_selected:
		draw_arc(center, radius + 3.5, 0.0, TAU, 36, PvttTokens.COL_ARCANE, 2.5, true)

	# Medallion base disc
	draw_circle(center, radius, PvttTokens.COL_WALNUT)

	# Crisp pixel portrait centered inside medallion
	if _portrait_tex != null:
		var icon_sz := radius * 1.52
		var rect := Rect2(center - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz))
		draw_texture_rect(_portrait_tex, rect, false)

	# Faction gilded ring
	var ring_col := PvttTokens.COL_EMERALD if faction == "player" else PvttTokens.COL_CRIMSON
	draw_arc(center, radius, 0.0, TAU, 32, ring_col, 3.0, true)
	draw_arc(center, radius - 2.0, 0.0, TAU, 32, PvttTokens.COL_BRASS, 1.2, true)

	# Mini HP bar at bottom of token
	var bar_w := size.x * 0.78
	var bar_h := 5.0
	var bar_pos := Vector2((size.x - bar_w) * 0.5, size.y - 7.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.07, 0.06, 0.05, 0.92), true)
	var hp_ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), ring_col, true)
	if temp_hp > 0:
		var temp_ratio := clampf(float(temp_hp) / maxf(1.0, float(max_hp)), 0.0, 0.45)
		draw_rect(Rect2(bar_pos + Vector2(0, -2.5), Vector2(bar_w * temp_ratio, 2.0)), PvttTokens.COL_ARCANE, true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), PvttTokens.COL_BRASS_DIM, false, 1.0)
