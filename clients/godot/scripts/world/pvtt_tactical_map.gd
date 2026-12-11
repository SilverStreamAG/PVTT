extends Control
class_name PvttTacticalMap
## PVTT 2D 像素战棋视口宿主（直接挂载旧战斗工程完整的 scenes/world/battle_map.tscn + token.tscn）
## - 完整保留 2D 像素 TileMapLayer / OrganicTerrainRenderer / FogManager / GridOverlay / CameraController / VttToken
## - 桥接 PlaytableHUD 的左栏工具条、生态光照切换、地图 JSON 导入以及 SpellVFXPlayer 施法坐标投影

signal spell_target_confirmed(action_data: Dictionary, caster_screen: Vector2, target_screen: Vector2, target_grid: Vector2i, hit_token_ids: Array[String], reactions: Array[String])
signal spell_target_cancelled()
signal token_selected(token_id: String)

enum ToolMode {
	SELECT_MOVE = 0,
	MEASURE = 1,
	DRAW = 2,
	SPELL_TARGET = 3,
}

const BATTLE_MAP_SCENE: PackedScene = preload("res://scenes/world/battle_map.tscn")

var show_grid: bool = true
var show_fog: bool = true
var cutaway_layers: bool = false
var tool_mode: int = ToolMode.SELECT_MOVE

var _vp_container: SubViewportContainer
var _viewport: SubViewport
var _battle_map: BattleMap
var _pending_spell_action: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.handle_input_locally = true
	_viewport.physics_object_picking = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp_container.add_child(_viewport)

	_battle_map = BATTLE_MAP_SCENE.instantiate() as BattleMap
	_viewport.add_child(_battle_map)

	if _battle_map != null:
		if not _battle_map.token_selected.is_connected(_on_battle_map_token_selected):
			_battle_map.token_selected.connect(_on_battle_map_token_selected)

func get_battle_map() -> BattleMap:
	return _battle_map

func load_biome(biome_key: String) -> void:
	if _battle_map == null:
		return
	match biome_key:
		"dungeon":
			_battle_map.set_time_of_day("night")
		"tavern":
			_battle_map.set_time_of_day("dusk")
		_:
			_battle_map.set_time_of_day("day")

func load_v4_json_file(path: String) -> bool:
	if _battle_map == null:
		return false
	return _battle_map.load_map(path)

func set_tool_mode(mode: int) -> void:
	if tool_mode == ToolMode.SPELL_TARGET and mode != ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
	tool_mode = mode
	if _battle_map == null:
		return
	match mode:
		ToolMode.SELECT_MOVE:
			_battle_map.set_tool_mode("select")
		ToolMode.MEASURE:
			_battle_map.set_tool_mode("measure")
		ToolMode.DRAW:
			_battle_map.set_tool_mode("fog_reveal")
		ToolMode.SPELL_TARGET:
			_battle_map.set_tool_mode("aoe")

func toggle_grid() -> bool:
	show_grid = not show_grid
	if _battle_map != null and _battle_map.grid_overlay != null:
		_battle_map.grid_overlay.visible = show_grid
	return show_grid

func toggle_fog() -> bool:
	show_fog = not show_fog
	if _battle_map != null and _battle_map.fog_manager != null:
		_battle_map.fog_manager.visible = show_fog
	return show_fog

func toggle_cutaway() -> bool:
	cutaway_layers = not cutaway_layers
	if _battle_map != null:
		_battle_map.set_dm_roof_perspective_enabled(cutaway_layers)
	return cutaway_layers

func begin_spell_targeting(action_data: Dictionary) -> void:
	_pending_spell_action = action_data.duplicate(true)
	tool_mode = ToolMode.SPELL_TARGET
	if _battle_map != null:
		var shape := str(action_data.get("aoe_shape", "single"))
		var r_tiles := int(action_data.get("aoe_radius_tiles", 0))
		if shape == "sphere" or shape == "cube":
			_battle_map.set_aoe_preset({
				"shape": "sphere" if shape == "sphere" else "cube",
				"radius_ft": maxi(5, r_tiles * 5),
				"size_ft": maxi(10, (r_tiles * 2 + 1) * 5),
			})
			_battle_map.set_tool_mode("aoe")
		else:
			_battle_map.set_tool_mode("select")

func cancel_spell_targeting() -> void:
	if tool_mode == ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
		tool_mode = ToolMode.SELECT_MOVE
		if _battle_map != null:
			_battle_map.set_tool_mode("select")
		spell_target_cancelled.emit()

func get_token(instance_id: String) -> VttToken:
	if _battle_map == null:
		return null
	return _battle_map.get_token(instance_id)

func get_caster_screen_pos(actor_id: String = "") -> Vector2:
	if _battle_map == null:
		return size * 0.5
	var tok: VttToken = null
	if not actor_id.is_empty():
		tok = _battle_map.get_token(actor_id)
	if tok == null:
		var active_id := str(GameState.get_active_combatant().get("id", ""))
		if not active_id.is_empty():
			tok = _battle_map.get_token(active_id)
	if tok == null:
		for t_var in _battle_map.tokens_by_id.values():
			if t_var is VttToken:
				tok = t_var as VttToken
				break
	if tok != null:
		return _world_to_screen(tok.global_position)
	return size * 0.5

func _world_to_screen(world_pos: Vector2) -> Vector2:
	if _viewport == null:
		return size * 0.5
	return _viewport.get_canvas_transform() * world_pos

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	if _viewport == null:
		return screen_pos
	return _viewport.get_canvas_transform().affine_inverse() * screen_pos

func _input(event: InputEvent) -> void:
	if tool_mode != ToolMode.SPELL_TARGET or _battle_map == null:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and event.is_action_pressed("ui_cancel"):
		cancel_spell_targeting()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			cancel_spell_targeting()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var world_pos := _screen_to_world(mb.position)
			var target_grid := _battle_map.world_to_grid(world_pos)
			if not _battle_map.is_in_bounds(target_grid):
				return
			var act := _pending_spell_action.duplicate(true)
			var r_tiles := int(act.get("aoe_radius_tiles", 0))
			var hit_ids: Array[String] = []
			for cid in _battle_map.tokens_by_id.keys():
				var tok := _battle_map.tokens_by_id[cid] as VttToken
				if tok == null:
					continue
				var dist_tiles := maxi(absi(tok.grid_pos.x - target_grid.x), absi(tok.grid_pos.y - target_grid.y))
				if dist_tiles <= r_tiles:
					hit_ids.append(str(cid))
			var caster_screen := get_caster_screen_pos()
			var target_screen := _world_to_screen(_battle_map.grid_to_world_center(target_grid))
			var empty_reactions: Array[String] = []
			_pending_spell_action.clear()
			tool_mode = ToolMode.SELECT_MOVE
			_battle_map.set_tool_mode("select")
			spell_target_confirmed.emit(act, caster_screen, target_screen, target_grid, hit_ids, empty_reactions)
			get_viewport().set_input_as_handled()

func _on_battle_map_token_selected(token_data: Dictionary) -> void:
	var tid := str(token_data.get("instance_id", ""))
	if not tid.is_empty():
		token_selected.emit(tid)
