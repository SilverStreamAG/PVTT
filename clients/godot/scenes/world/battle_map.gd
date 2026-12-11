class_name BattleMap
extends Node2D

signal token_selected(token_data: Dictionary)
signal target_changed(token_data: Dictionary)
signal targets_changed(targets: Array)
signal target_pick_mode_changed(active: bool, prompt_text: String)
signal token_context_requested(instance_id: String, screen_pos: Vector2)
signal tool_mode_changed(mode: String)
signal editor_mode_changed(enabled: bool)
signal editor_terrain_picked(terrain: String)

const TOKEN_SCENE: PackedScene = preload("res://scenes/world/token.tscn")
const DEFAULT_MAP_PATH: String = "res://data/maps/starter_crypt.json"
const PIXEL_WIND_SHADER: Shader = preload("res://shaders/pixel_wind.gdshader")
const TACTICAL_SPATIAL_SCRIPT: Script = preload("res://scripts/rules/tactical_spatial_5r.gd")
const PREFAB_TEXTURES: Dictionary = {
	"cottage": "res://assets/hi_bit/prefabs/prefab_cottage.png",
	"market_stall": "res://assets/hi_bit/prefabs/prefab_market_stall.png",
	"fountain": "res://assets/hi_bit/prefabs/prefab_fountain.png",
	"oak_tree": "res://assets/hi_bit/prefabs/prefab_oak_tree.png",
	"street_lamp": "res://assets/hi_bit/prefabs/prefab_street_lamp.png",
	"brazier": "res://assets/hi_bit/prefabs/prefab_brazier.png",
}
const PREFAB_DEFAULT_FOOTPRINTS: Dictionary = {
	"cottage": Vector2i(4, 3),
	"market_stall": Vector2i(3, 2),
	"fountain": Vector2i(2, 2),
	"oak_tree": Vector2i(3, 3),
	"street_lamp": Vector2i(1, 1),
	"brazier": Vector2i(1, 1),
}
const PREFAB_BLOCKING_TYPES: Array[String] = ["cottage", "fountain", "market_stall"]
const PREFAB_LIGHT_TYPES: Array[String] = ["street_lamp", "brazier", "cottage"]
const AURA_INACTIVE_CONDITIONS: Array[String] = [
	"incapacitated",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
	"dead",
]

@export var auto_load_default_map: bool = true

@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var organic_terrain_renderer: ColorRect = $OrganicTerrainRenderer
@onready var decal_layer: TileMapLayer = $DecalLayer
@onready var cliff_layer: TileMapLayer = $CliffLayer
@onready var wall_layer: TileMapLayer = $WallLayer
@onready var props_layer: Node2D = $PropsLayer
@onready var merged_shadow_group: CanvasGroup = $MergedShadowGroup
@onready var overhead_roof_container: Node2D = $OverheadRoofContainer
@onready var fog_manager: FogManager = $FogManager
@onready var tokens_layer: Node2D = $TokensLayer
@onready var emissive_light_layer: Node2D = $EmissiveLightLayer
@onready var atmosphere_canvas_modulate: CanvasModulate = $AtmosphereCanvasModulate
@onready var grid_overlay: GridOverlay = $GridOverlay
@onready var camera_controller: CameraController = $CameraController
@onready var map_loader: MapLoader = $MapLoader

var map_data: Dictionary = {}
var tile_size_px: int = 16
var feet_per_tile: int = 5
var width_tiles: int = 24
var height_tiles: int = 16

var ground_cells: Dictionary = {}
var blocked_cells: Dictionary = {}
var sight_blocking_cells: Dictionary = {}
var difficult_cells: Dictionary = {}
var hazard_cells: Dictionary = {}
var doors_by_id: Dictionary = {}
var doors_by_grid: Dictionary = {}
var components_by_id: Dictionary = {}
var components_by_grid: Dictionary = {}
var trigger_links: Array[Dictionary] = []
var tokens_by_id: Dictionary = {}

var editor_mode: bool = false
var active_v3_doc: LevelDocumentV3 = null
var active_v3_floor_idx: int = 0
var _editor_tool: String = "paint"
var _editor_brush_size: int = 1
var _editor_terrain: String = "stone_floor"
var _editor_elevation_delta_ft: int = 5
var _editor_decal_id: String = "rubble_decal"
var _editor_hazard: String = ""
var _editor_difficult: bool = false
var _editor_component_type: String = "door"
var _editor_prefab_type: String = "cottage"
var _editor_pending_wire_trigger_id: String = ""
var _editor_onion_skin_enabled: bool = false
var _editor_occluder_group_id: String = "roof_01"
var _editor_occluder_tile_id: String = "slate_roof"
var _editor_scatter_density: float = 0.35
var _editor_scatter_seed: int = 0
var _editor_drag_active: bool = false
var _editor_drag_start_cell: Vector2i = Vector2i.ZERO
var _editor_last_paint_cell: Vector2i = Vector2i(1_000_000, 1_000_000)
var _roof_group_layers: Dictionary = {}
var _roof_group_cells: Dictionary = {}
var _roof_group_alpha: Dictionary = {}
var _dm_roof_perspective_enabled: bool = false

var view_mode: String = "dm"
var tool_mode: String = "select"
var selected_token_id: String = ""
var target_token_id: String = ""
var targeted_token_ids: Array[String] = []
var hovered_token_id: String = ""

var combat_active: bool = false
var active_combat_token_id: String = ""

var aoe_config: Dictionary = {
	"spell_name": "火球术",
	"shape": "sphere",
	"size_ft": 20,
	"save_ability": "dex",
	"save_dc": 14,
	"damage_formula": "8d6",
	"damage_type": "fire",
	"half_on_save": true,
}
var _current_aoe_cells: Array[Vector2i] = []

var _dragging_token_id: String = ""
var _drag_start_grid: Vector2i = Vector2i.ZERO
var _drag_last_valid_grid: Vector2i = Vector2i.ZERO
var _measuring_active: bool = false
var _measure_start_grid: Vector2i = Vector2i.ZERO
var _spawn_counter: int = 0
var _target_pick_active: bool = false
var _pending_target_request: Dictionary = {}
var _target_pick_max_targets: int = 1
var _target_pick_allow_repeat: bool = false
var current_map_path: String = ""
var time_of_day: String = "day"
var prefabs_by_id: Dictionary = {}
var _prefab_bounds_cache: Dictionary = {}
var show_prefab_oval_shadows: bool = false
var _emissive_add_material: CanvasItemMaterial = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tokens_layer.y_sort_enabled = true
	props_layer.y_sort_enabled = true
	overhead_roof_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if merged_shadow_group != null:
		merged_shadow_group.self_modulate = Color(0.08, 0.10, 0.16, 0.28)
	if emissive_light_layer != null:
		emissive_light_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_emissive_add_material = CanvasItemMaterial.new()
		_emissive_add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_emissive_add_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		emissive_light_layer.material = _emissive_add_material
	if organic_terrain_renderer != null:
		organic_terrain_renderer.visible = false
	_connect_action_bus()
	set_time_of_day(time_of_day)
	if auto_load_default_map and FileAccess.file_exists(DEFAULT_MAP_PATH):
		load_map(DEFAULT_MAP_PATH)


func _exit_tree() -> void:
	_disconnect_action_bus()


func _get_action_bus() -> Node:
	return get_node_or_null("/root/ActionBus")


func _get_asset_registry() -> Node:
	return get_node_or_null("/root/AssetRegistry")


func _connect_action_bus() -> void:
	var bus: Node = _get_action_bus()
	if bus == null:
		return
	if not bus.is_connected("token_moved", _on_token_moved):
		bus.connect("token_moved", _on_token_moved)
	if not bus.is_connected("token_hp_changed", _on_token_hp_changed):
		bus.connect("token_hp_changed", _on_token_hp_changed)
	if not bus.is_connected("token_temp_hp_changed", _on_token_temp_hp_changed):
		bus.connect("token_temp_hp_changed", _on_token_temp_hp_changed)
	if not bus.is_connected("door_toggled", _on_door_toggled):
		bus.connect("door_toggled", _on_door_toggled)
	if not bus.is_connected("view_mode_changed", _on_view_mode_changed):
		bus.connect("view_mode_changed", _on_view_mode_changed)
	if not bus.is_connected("token_spawned", _on_token_spawned):
		bus.connect("token_spawned", _on_token_spawned)
	if not bus.is_connected("token_deleted", _on_token_deleted):
		bus.connect("token_deleted", _on_token_deleted)
	if not bus.is_connected("token_conditions_changed", _on_token_conditions_changed):
		bus.connect("token_conditions_changed", _on_token_conditions_changed)
	if not bus.is_connected("turn_resource_requested", _on_turn_resource_requested):
		bus.connect("turn_resource_requested", _on_turn_resource_requested)


func _disconnect_action_bus() -> void:
	var bus: Node = _get_action_bus()
	if bus == null:
		return
	if bus.is_connected("token_moved", _on_token_moved):
		bus.disconnect("token_moved", _on_token_moved)
	if bus.is_connected("token_hp_changed", _on_token_hp_changed):
		bus.disconnect("token_hp_changed", _on_token_hp_changed)
	if bus.is_connected("token_temp_hp_changed", _on_token_temp_hp_changed):
		bus.disconnect("token_temp_hp_changed", _on_token_temp_hp_changed)
	if bus.is_connected("door_toggled", _on_door_toggled):
		bus.disconnect("door_toggled", _on_door_toggled)
	if bus.is_connected("view_mode_changed", _on_view_mode_changed):
		bus.disconnect("view_mode_changed", _on_view_mode_changed)
	if bus.is_connected("token_spawned", _on_token_spawned):
		bus.disconnect("token_spawned", _on_token_spawned)
	if bus.is_connected("token_deleted", _on_token_deleted):
		bus.disconnect("token_deleted", _on_token_deleted)
	if bus.is_connected("token_conditions_changed", _on_token_conditions_changed):
		bus.disconnect("token_conditions_changed", _on_token_conditions_changed)
	if bus.is_connected("turn_resource_requested", _on_turn_resource_requested):
		bus.disconnect("turn_resource_requested", _on_turn_resource_requested)


func load_map(map_path: String = DEFAULT_MAP_PATH) -> bool:
	var loaded: Dictionary = map_loader.load_map(
		map_path,
		ground_layer,
		wall_layer,
		props_layer,
		fog_manager
	)
	if loaded.is_empty():
		return false

	current_map_path = map_path
	map_data = loaded.get("map_data", {}) as Dictionary
	tile_size_px = int(loaded.get("tile_size_px", 16))
	feet_per_tile = int(loaded.get("feet_per_tile", 5))
	width_tiles = int(loaded.get("width_tiles", 24))
	height_tiles = int(loaded.get("height_tiles", 16))
	ground_cells = loaded.get("ground_cells", {}) as Dictionary
	blocked_cells = loaded.get("blocked_cells", {}) as Dictionary
	sight_blocking_cells = loaded.get("sight_blocking_cells", {}) as Dictionary
	difficult_cells = loaded.get("difficult_cells", {}) as Dictionary
	hazard_cells = loaded.get("hazard_cells", {}) as Dictionary
	doors_by_id = loaded.get("doors_by_id", {}) as Dictionary
	doors_by_grid = loaded.get("doors_by_grid", {}) as Dictionary
	components_by_id = loaded.get("components_by_id", {}) as Dictionary
	components_by_grid = loaded.get("components_by_grid", {}) as Dictionary
	trigger_links = loaded.get("trigger_links", []) as Array
	active_v3_doc = null
	active_v3_floor_idx = 0
	prefabs_by_id.clear()
	_editor_pending_wire_trigger_id = ""
	_roof_group_layers.clear()
	_roof_group_cells.clear()
	_roof_group_alpha.clear()
	_clear_prefab_runtime_nodes()
	if organic_terrain_renderer != null:
		organic_terrain_renderer.visible = false
	ground_layer.visible = true
	if emissive_light_layer != null:
		emissive_light_layer.visible = false
	if decal_layer != null:
		decal_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		decal_layer.tile_set = ground_layer.tile_set
		decal_layer.clear()
	if cliff_layer != null:
		cliff_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cliff_layer.tile_set = ground_layer.tile_set
		cliff_layer.clear()
	if overhead_roof_container != null:
		for child: Node in overhead_roof_container.get_children():
			overhead_roof_container.remove_child(child)
			child.queue_free()

	grid_overlay.configure(width_tiles, height_tiles, tile_size_px, feet_per_tile)
	grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)
	grid_overlay.set_elevation_labels({}, false)

	_clear_tokens()
	var token_entries: Array = map_data.get("tokens", []) as Array
	for entry_var: Variant in token_entries:
		if typeof(entry_var) == TYPE_DICTIONARY:
			_create_token(entry_var as Dictionary)

	if camera_controller != null:
		camera_controller.global_position = Vector2(
			float(width_tiles * tile_size_px) * 0.5,
			float(height_tiles * tile_size_px) * 0.5
		)

	fog_manager.set_view_mode(view_mode)
	refresh_visibility()
	refresh_roof_occluders()
	_refresh_editor_overlay_visuals()
	return true


func load_level_document_v3(doc: LevelDocumentV3, floor_idx: int = 0) -> void:
	if doc == null:
		return
	active_v3_doc = doc
	active_v3_floor_idx = clampi(floor_idx, 0, maxi(0, doc.get_floor_count() - 1))
	var loaded: Dictionary = map_loader.load_v3_document(doc, active_v3_floor_idx)
	if loaded.is_empty():
		return
	map_data = loaded.get("map_data", {}) as Dictionary
	tile_size_px = int(loaded.get("tile_size_px", 32))
	feet_per_tile = int(loaded.get("feet_per_tile", 5))
	width_tiles = int(loaded.get("width_tiles", 32))
	height_tiles = int(loaded.get("height_tiles", 24))
	ground_cells = loaded.get("ground_cells", {}) as Dictionary
	blocked_cells = loaded.get("blocked_cells", {}) as Dictionary
	sight_blocking_cells = loaded.get("sight_blocking_cells", {}) as Dictionary
	difficult_cells = loaded.get("difficult_cells", {}) as Dictionary
	hazard_cells = loaded.get("hazard_cells", {}) as Dictionary
	doors_by_id = loaded.get("doors_by_id", {}) as Dictionary
	doors_by_grid = loaded.get("doors_by_grid", {}) as Dictionary
	components_by_id = loaded.get("components_by_id", {}) as Dictionary
	components_by_grid = loaded.get("components_by_grid", {}) as Dictionary
	trigger_links = loaded.get("trigger_links", []) as Array
	_roof_group_layers = loaded.get("roof_group_layers", {}) as Dictionary
	_roof_group_cells = loaded.get("roof_group_cells", {}) as Dictionary
	_roof_group_alpha.clear()
	if organic_terrain_renderer != null and organic_terrain_renderer.has_method("sync_from_document"):
		organic_terrain_renderer.call("sync_from_document", active_v3_doc, active_v3_floor_idx)
	ground_layer.visible = false
	_spawn_prefabs_from_active_doc()
	grid_overlay.configure(width_tiles, height_tiles, tile_size_px, feet_per_tile)
	grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)
	_update_elevation_overlay()
	_refresh_token_floor_visibility()
	_refresh_editor_overlay_visuals()
	refresh_visibility()
	refresh_roof_occluders()


func set_editor_mode(enabled: bool) -> void:
	if editor_mode == enabled:
		return
	editor_mode = enabled
	if editor_mode:
		_dragging_token_id = ""
		_measuring_active = false
		grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)
		_editor_drag_active = false
	else:
		_editor_drag_active = false
	_update_elevation_overlay()
	_refresh_editor_overlay_visuals()
	editor_mode_changed.emit(editor_mode)


func set_editor_brush_tool(tool: String) -> void:
	_editor_tool = tool.strip_edges().to_lower()
	if _editor_tool != "component_wire":
		_editor_pending_wire_trigger_id = ""


func set_editor_brush_size(size: int) -> void:
	_editor_brush_size = clampi(size, 1, 3)


func set_editor_terrain(terrain: String) -> void:
	_editor_terrain = terrain.strip_edges()


func set_editor_elevation_delta(delta_ft: int) -> void:
	_editor_elevation_delta_ft = clampi(delta_ft, -40, 40)


func set_editor_occluder_config(group_id: String, tile_id: String) -> void:
	var clean_group: String = group_id.strip_edges()
	if clean_group.is_empty():
		clean_group = "roof_01"
	_editor_occluder_group_id = clean_group
	var clean_tile: String = tile_id.strip_edges()
	if clean_tile.is_empty():
		clean_tile = "slate_roof"
	_editor_occluder_tile_id = clean_tile


func set_dm_roof_perspective_enabled(enabled: bool) -> void:
	_dm_roof_perspective_enabled = enabled
	refresh_roof_occluders()


func set_editor_decal(decal_id: String, density: float = 0.35, seed_val: int = 0) -> void:
	_editor_decal_id = decal_id.strip_edges()
	_editor_scatter_density = clampf(density, 0.0, 1.0)
	_editor_scatter_seed = seed_val


func set_editor_terrain_flags(difficult: bool, hazard: String = "") -> void:
	_editor_difficult = difficult
	_editor_hazard = hazard.strip_edges()


func set_editor_component_type(component_type: String) -> void:
	var clean_type: String = component_type.strip_edges().to_lower()
	if clean_type.is_empty():
		return
	_editor_component_type = clean_type


func set_editor_prefab_type(prefab_type: String) -> void:
	var clean_type: String = prefab_type.strip_edges().to_lower()
	if clean_type.is_empty():
		return
	if not PREFAB_TEXTURES.has(clean_type):
		return
	_editor_prefab_type = clean_type


func set_editor_onion_skin_enabled(enabled: bool) -> void:
	_editor_onion_skin_enabled = enabled
	_refresh_editor_overlay_visuals()


func switch_floor(floor_idx: int) -> bool:
	if active_v3_doc == null:
		return false
	if floor_idx < 0 or floor_idx >= active_v3_doc.get_floor_count():
		return false
	if floor_idx == active_v3_floor_idx:
		return true
	active_v3_floor_idx = floor_idx
	load_level_document_v3(active_v3_doc, active_v3_floor_idx)
	return true


func use_stairs_for_token(instance_id: String) -> Dictionary:
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return { "ok": false, "reason": "token_not_found" }
	if active_v3_doc == null:
		return { "ok": false, "reason": "not_v3_map" }
	var floor_idx: int = tok.floor_index
	var comp: Dictionary = _find_component_at_cell_for_floor(floor_idx, tok.grid_pos, "stairs")
	if comp.is_empty():
		return { "ok": false, "reason": "no_stairs_here" }
	var dest_floor: int = int(comp.get("dest_floor", floor_idx))
	var dest_grid: Vector2i = comp.get("dest_grid", tok.grid_pos) as Vector2i
	if dest_floor < 0 or dest_floor >= active_v3_doc.get_floor_count():
		return { "ok": false, "reason": "invalid_dest_floor" }
	var final_grid: Vector2i = _find_spawn_near(dest_grid, dest_floor, instance_id)
	tok.floor_index = dest_floor
	tok.set_grid_pos(final_grid, tile_size_px)
	switch_floor(dest_floor)
	_refresh_token_floor_visibility()
	refresh_visibility()
	var bus: Node = _get_action_bus()
	if bus != null:
		bus.call("dispatch", {
			"type": "EMIT_COMBAT_LOG",
			"bbcode": "[color=#5DADE2]%s 通过楼梯切换到 %dF (%d,%d)。[/color]" % [
				tok.token_name,
				dest_floor + 1,
				final_grid.x,
				final_grid.y,
			],
		})
	return {
		"ok": true,
		"dest_floor": dest_floor,
		"dest_grid": final_grid,
	}


func interact_component(comp_id: String, actor_id: String = "") -> Dictionary:
	if active_v3_doc == null:
		return { "ok": false, "reason": "not_v3_map" }
	var clean_id: String = comp_id.strip_edges()
	if clean_id.is_empty():
		return { "ok": false, "reason": "empty_component_id" }
	var component: Dictionary = active_v3_doc.get_component_by_id(active_v3_floor_idx, clean_id)
	if component.is_empty():
		return { "ok": false, "reason": "component_not_found" }
	var result: Dictionary = _interact_component_internal(component, actor_id, false)
	if bool(result.get("changed", false)):
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)
	return result


func trigger_map_portal(comp_id: String) -> Dictionary:
	if active_v3_doc == null:
		return { "ok": false, "reason": "not_v3_map" }
	var portal: Dictionary = active_v3_doc.get_component_by_id(active_v3_floor_idx, comp_id)
	if portal.is_empty() or str(portal.get("type", "")) != "map_portal":
		return { "ok": false, "reason": "portal_not_found" }
	var target_map: String = str(portal.get("target_map", "")).strip_edges()
	if target_map.is_empty() or not FileAccess.file_exists(target_map):
		return { "ok": false, "reason": "target_map_not_found" }
	var target_floor: int = maxi(0, int(portal.get("target_floor", 0)))
	var target_grid: Vector2i = portal.get("target_grid", Vector2i.ZERO) as Vector2i
	var bring_party: bool = bool(portal.get("bring_party", true))

	var party_state: Array[Dictionary] = []
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		var faction: String = tok.faction.strip_edges().to_lower()
		if faction != "player" and faction != "pc":
			continue
		party_state.append(tok.to_token_data())

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(target_map))
	if typeof(parsed) != TYPE_DICTIONARY:
		return { "ok": false, "reason": "invalid_target_map_json" }
	var map_dict: Dictionary = parsed as Dictionary
	var loaded_ok: bool = false
	if int(map_dict.get("schema_version", 1)) >= 3 and typeof(map_dict.get("floors", [])) == TYPE_ARRAY:
		var target_doc: LevelDocumentV3 = LevelDocumentV3.from_dict(map_dict)
		load_level_document_v3(target_doc, clampi(target_floor, 0, maxi(0, target_doc.get_floor_count() - 1)))
		loaded_ok = true
	else:
		loaded_ok = load_map(target_map)
	if not loaded_ok:
		return { "ok": false, "reason": "load_target_map_failed" }

	if bring_party:
		var party_by_id: Dictionary = {}
		for state: Dictionary in party_state:
			party_by_id[str(state.get("instance_id", ""))] = state
		var existing_player_ids: Array[String] = []
		for tok_var: Variant in tokens_by_id.values():
			var tok: VttToken = tok_var as VttToken
			if tok == null:
				continue
			var faction: String = tok.faction.strip_edges().to_lower()
			if faction == "player" or faction == "pc":
				existing_player_ids.append(tok.instance_id)
		var bus: Node = _get_action_bus()
		if bus != null:
			for tok_id: String in existing_player_ids:
				bus.call("dispatch", { "type": "DELETE_TOKEN", "instance_id": tok_id })

		var used_cells: Dictionary = {}
		for preserved: Dictionary in party_state:
			var instance_id: String = str(preserved.get("instance_id", "")).strip_edges()
			if instance_id.is_empty():
				continue
			var spawn_cell: Vector2i = _find_spawn_near(target_grid, active_v3_floor_idx, instance_id, used_cells)
			used_cells[spawn_cell] = true
			var spawn_data: Dictionary = preserved.duplicate(true)
			spawn_data["grid_pos"] = spawn_cell
			spawn_data["grid_x"] = spawn_cell.x
			spawn_data["grid_y"] = spawn_cell.y
			spawn_data["floor_index"] = active_v3_floor_idx
			if str(spawn_data.get("asset_id", "")).is_empty():
				spawn_data["asset_id"] = "hero_knight"
			if str(spawn_data.get("faction", "")).is_empty():
				spawn_data["faction"] = "pc"
			if bus != null:
				spawn_data["type"] = "SPAWN_TOKEN"
				bus.call("dispatch", spawn_data)
		_refresh_token_floor_visibility()
		refresh_visibility()

	var log_bus: Node = _get_action_bus()
	if log_bus != null:
		log_bus.call("dispatch", {
			"type": "EMIT_COMBAT_LOG",
			"bbcode": "[color=#BB8FCE]队伍通过传送门进入新地图：%s。[/color]" % target_map.get_file(),
		})
	return {
		"ok": true,
		"target_map": target_map,
		"target_floor": active_v3_floor_idx,
	}


func editor_undo() -> bool:
	if active_v3_doc == null:
		return false
	var ok: bool = active_v3_doc.undo()
	if ok:
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)
	return ok


func editor_redo() -> bool:
	if active_v3_doc == null:
		return false
	var ok: bool = active_v3_doc.redo()
	if ok:
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)
	return ok


func _clear_tokens() -> void:
	tokens_by_id.clear()
	prefabs_by_id.clear()
	selected_token_id = ""
	target_token_id = ""
	targeted_token_ids.clear()
	hovered_token_id = ""
	_dragging_token_id = ""
	_target_pick_active = false
	_pending_target_request.clear()
	for child: Node in tokens_layer.get_children():
		tokens_layer.remove_child(child)
		child.queue_free()
	_clear_prefab_runtime_nodes()
	target_changed.emit({})
	targets_changed.emit([])
	target_pick_mode_changed.emit(false, "")
	refresh_roof_occluders()


func _create_token(data: Dictionary) -> VttToken:
	var token_node: VttToken = TOKEN_SCENE.instantiate() as VttToken
	tokens_layer.add_child(token_node)
	var setup_data: Dictionary = data.duplicate(true)
	if not setup_data.has("floor_index"):
		setup_data["floor_index"] = active_v3_floor_idx if active_v3_doc != null else 0
	token_node.setup(setup_data, tile_size_px, feet_per_tile)
	tokens_by_id[token_node.instance_id] = token_node
	_refresh_token_floor_visibility()
	return token_node


func get_token(instance_id: String) -> VttToken:
	if tokens_by_id.has(instance_id):
		return tokens_by_id[instance_id] as VttToken
	return null


func world_to_grid(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_pos.x / float(tile_size_px)),
		floori(world_pos.y / float(tile_size_px))
	)


func grid_to_world_center(grid_pos: Vector2i) -> Vector2:
	return Vector2(
		(float(grid_pos.x) + 0.5) * float(tile_size_px),
		(float(grid_pos.y) + 0.5) * float(tile_size_px)
	).round()


func is_in_bounds(grid_pos: Vector2i) -> bool:
	return grid_pos.x >= 0 and grid_pos.y >= 0 \
		and grid_pos.x < width_tiles and grid_pos.y < height_tiles


func _is_cell_walkable(grid_pos: Vector2i) -> bool:
	if not is_in_bounds(grid_pos):
		return false
	if bool(blocked_cells.get(grid_pos, false)):
		return false
	if not ground_cells.is_empty() and not bool(ground_cells.get(grid_pos, false)):
		return false
	return true


func has_line_of_sight(from_grid: Vector2i, to_grid: Vector2i) -> bool:
	if from_grid == to_grid:
		return true
	var a: Vector2 = Vector2(from_grid.x + 0.5, from_grid.y + 0.5)
	var b: Vector2 = Vector2(to_grid.x + 0.5, to_grid.y + 0.5)
	var dist: float = a.distance_to(b)
	var steps: int = maxi(2, int(ceil(dist * 4.0)))
	var use_sight_map: bool = not sight_blocking_cells.is_empty()
	for i: int in range(1, steps):
		var t: float = float(i) / float(steps)
		var p: Vector2 = a.lerp(b, t)
		var cell: Vector2i = Vector2i(floori(p.x), floori(p.y))
		if cell == from_grid or cell == to_grid:
			continue
		if use_sight_map:
			if bool(sight_blocking_cells.get(cell, false)):
				return false
		else:
			if bool(blocked_cells.get(cell, false)):
				return false
	return true


func get_token_distance_ft(id_a: String, id_b: String) -> int:
	var tok_a: VttToken = tokens_by_id.get(id_a, null) as VttToken
	var tok_b: VttToken = tokens_by_id.get(id_b, null) as VttToken
	if tok_a == null or tok_b == null:
		return 0
	var size_a: int = maxi(1, tok_a.size_tiles)
	var size_b: int = maxi(1, tok_b.size_tiles)
	var min_cheb: int = 999999
	for ax: int in range(tok_a.grid_pos.x, tok_a.grid_pos.x + size_a):
		for ay: int in range(tok_a.grid_pos.y, tok_a.grid_pos.y + size_a):
			for bx: int in range(tok_b.grid_pos.x, tok_b.grid_pos.x + size_b):
				for by: int in range(tok_b.grid_pos.y, tok_b.grid_pos.y + size_b):
					var d: int = maxi(absi(ax - bx), absi(ay - by))
					if d < min_cheb:
						min_cheb = d
	var horizontal_ft: int = min_cheb * maxi(1, feet_per_tile)
	var vertical_ft: int = absi(tok_a.elevation_ft - tok_b.elevation_ft)
	if vertical_ft <= 0:
		return horizontal_ft
	return int(round(sqrt(float(horizontal_ft * horizontal_ft + vertical_ft * vertical_ft))))


func has_token_line_of_sight(id_a: String, id_b: String) -> bool:
	var tok_a: VttToken = tokens_by_id.get(id_a, null) as VttToken
	var tok_b: VttToken = tokens_by_id.get(id_b, null) as VttToken
	if tok_a == null or tok_b == null:
		return true
	var size_a: int = maxi(1, tok_a.size_tiles)
	var size_b: int = maxi(1, tok_b.size_tiles)
	for ax: int in range(tok_a.grid_pos.x, tok_a.grid_pos.x + size_a):
		for ay: int in range(tok_a.grid_pos.y, tok_a.grid_pos.y + size_a):
			for bx: int in range(tok_b.grid_pos.x, tok_b.grid_pos.x + size_b):
				for by: int in range(tok_b.grid_pos.y, tok_b.grid_pos.y + size_b):
					if has_line_of_sight(Vector2i(ax, ay), Vector2i(bx, by)):
						return true
	return false


func compute_auto_cover(attacker_id: String, target_id: String) -> String:
	var attacker: VttToken = get_token(attacker_id)
	var target: VttToken = get_token(target_id)
	if attacker == null or target == null:
		return "none"
	var start: Vector2 = Vector2(float(attacker.grid_pos.x) + 0.5, float(attacker.grid_pos.y) + 0.5)
	var finish: Vector2 = Vector2(float(target.grid_pos.x) + 0.5, float(target.grid_pos.y) + 0.5)
	var cells: Array[Vector2i] = _trace_ray_cells_for_cover(start, finish)
	var passed_window: bool = false
	var passed_alive_token: bool = false
	for cell: Vector2i in cells:
		if cell == attacker.grid_pos or cell == target.grid_pos:
			continue
		if _cell_crosses_window(cell):
			passed_window = true
			break
		if _cell_has_alive_blocking_token(cell, attacker_id, target_id):
			passed_alive_token = true
	if passed_window:
		return "three_quarters"
	if passed_alive_token:
		return "half"
	return "none"


func _trace_ray_cells_for_cover(start: Vector2, finish: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	var dx: float = absf(finish.x - start.x)
	var dy: float = absf(finish.y - start.y)
	var steps: int = maxi(1, int(ceili(maxf(dx, dy) * 8.0)))
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var p: Vector2 = start.lerp(finish, t)
		var cell: Vector2i = Vector2i(floori(p.x), floori(p.y))
		if seen.has(cell):
			continue
		seen[cell] = true
		out.append(cell)
	return out


func _cell_crosses_window(cell: Vector2i) -> bool:
	if not doors_by_grid.has(cell):
		return false
	var door_id: String = str(doors_by_grid[cell])
	if not doors_by_id.has(door_id):
		return false
	var door_info: Dictionary = doors_by_id[door_id] as Dictionary
	return bool(door_info.get("is_window", false))


func _cell_has_alive_blocking_token(cell: Vector2i, attacker_id: String, target_id: String) -> bool:
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		if tok.floor_index != active_v3_floor_idx and active_v3_doc != null:
			continue
		if tok.instance_id == attacker_id or tok.instance_id == target_id:
			continue
		if tok.hp <= 0:
			continue
		for y: int in range(tok.size_tiles):
			for x: int in range(tok.size_tiles):
				if tok.grid_pos + Vector2i(x, y) == cell:
					return true
	return false


func _is_cell_occupied_by_other(grid_pos: Vector2i, ignore_token_id: String = "", floor_idx: int = 0) -> bool:
	var bus: Node = _get_action_bus()
	for other_id_var: Variant in tokens_by_id.keys():
		var other_id: String = str(other_id_var)
		if other_id == ignore_token_id:
			continue
		if not ignore_token_id.is_empty() and bus != null and bus.has_method("is_mounted_pair"):
			if bool(bus.call("is_mounted_pair", ignore_token_id, other_id)):
				continue
		var other_tok: VttToken = tokens_by_id[other_id] as VttToken
		if other_tok != null and other_tok.floor_index == floor_idx and other_tok.grid_pos == grid_pos:
			return true
	return false


func find_walkable_path(from_grid: Vector2i, to_grid: Vector2i, ignore_token_id: String = "") -> Array[Vector2i]:
	var empty_path: Array[Vector2i] = []
	if not is_in_bounds(from_grid) or not is_in_bounds(to_grid):
		return empty_path
	if from_grid == to_grid:
		return [from_grid]
	var floor_idx: int = active_v3_floor_idx
	if not ignore_token_id.is_empty():
		var ignore_tok: VttToken = get_token(ignore_token_id)
		if ignore_tok != null:
			floor_idx = ignore_tok.floor_index
	if not _is_cell_walkable(to_grid):
		return empty_path
	if _is_cell_occupied_by_other(to_grid, ignore_token_id, floor_idx):
		return empty_path

	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
		Vector2i(1, 1),
		Vector2i(1, -1),
		Vector2i(-1, 1),
		Vector2i(-1, -1),
	]

	var queue: Array[Vector2i] = [from_grid]
	var head: int = 0
	var came_from: Dictionary = { from_grid: from_grid }

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == to_grid:
			var path: Array[Vector2i] = []
			var node: Vector2i = to_grid
			while node != from_grid:
				path.append(node)
				node = came_from[node] as Vector2i
			path.append(from_grid)
			path.reverse()
			return path

		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if came_from.has(nxt):
				continue
			if not _is_cell_walkable(nxt):
				continue
			if d.x != 0 and d.y != 0:
				var ortho_a: Vector2i = Vector2i(cur.x + d.x, cur.y)
				var ortho_b: Vector2i = Vector2i(cur.x, cur.y + d.y)
				if bool(blocked_cells.get(ortho_a, false)) or bool(blocked_cells.get(ortho_b, false)):
					continue
			came_from[nxt] = cur
			queue.append(nxt)

	return empty_path


func set_active_combat_turn(p_combat_active: bool, p_active_instance_id: String) -> void:
	var prev_active_id: String = active_combat_token_id
	combat_active = p_combat_active
	active_combat_token_id = p_active_instance_id
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	if effect_manager != null and not prev_active_id.is_empty() and prev_active_id != active_combat_token_id:
		var prev_tok: VttToken = get_token(prev_active_id)
		var prev_data: Dictionary = prev_tok.to_token_data() if prev_tok != null else {}
		effect_manager.call("on_turn_end", prev_active_id, prev_data)
	if combat_active and not active_combat_token_id.is_empty():
		var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
		if spell_engine != null:
			spell_engine.call("reset_turn_spell_state", active_combat_token_id)
		var combat_workflow_cpr: Node = get_node_or_null("/root/CombatWorkflowCPR")
		if combat_workflow_cpr != null:
			combat_workflow_cpr.call("reset_turn_cpr_state", active_combat_token_id)
		if effect_manager != null:
			effect_manager.call("on_turn_start", active_combat_token_id)
		var tok: VttToken = get_token(active_combat_token_id)
		if tok != null:
			_update_spell_engine_aura_state(tok)
			var eff_speed: int = tok.get_effective_base_speed_ft()
			tok.reset_turn_resources(eff_speed)
			var bus: Node = _get_action_bus()
			if bus != null:
				bus.call("notify_turn_resources_changed", tok.instance_id, tok.get_turn_resources_snapshot())


func get_move_cost_ft(instance_id: String, target_grid: Vector2i) -> int:
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return -1
	if tok.floor_index != active_v3_floor_idx:
		return -1
	if target_grid == tok.grid_pos:
		return 0
	var path: Array[Vector2i] = find_walkable_path(tok.grid_pos, target_grid, instance_id)
	if path.is_empty():
		return -1
	var path_eval: Dictionary = _evaluate_path_elevation(path, tok)
	if not bool(path_eval.get("ok", false)):
		return -1
	return int(path_eval.get("cost_ft", 0))


func can_move_token_to(instance_id: String, target_grid: Vector2i) -> bool:
	if not tokens_by_id.has(instance_id):
		return false
	var tok: VttToken = tokens_by_id[instance_id] as VttToken
	if tok == null:
		return false
	if target_grid == tok.grid_pos:
		return true
	if tok.floor_index != active_v3_floor_idx:
		return false
	if not _is_cell_walkable(target_grid):
		return false
	if _is_cell_occupied_by_other(target_grid, instance_id, tok.floor_index):
		return false
	var path: Array[Vector2i] = find_walkable_path(tok.grid_pos, target_grid, instance_id)
	if path.is_empty():
		return false
	var path_eval: Dictionary = _evaluate_path_elevation(path, tok)
	if not bool(path_eval.get("ok", false)):
		return false
	var cost_ft: int = int(path_eval.get("cost_ft", 0))
	if combat_active and (active_combat_token_id.is_empty() or instance_id == active_combat_token_id):
		if cost_ft > tok.remaining_speed_ft:
			return false
	return true


func try_move_token(instance_id: String, target_grid: Vector2i) -> bool:
	if not can_move_token_to(instance_id, target_grid):
		return false
	var bus: Node = _get_action_bus()
	if bus == null:
		return false
	return bool(bus.call("dispatch", {
		"type": "MOVE_TOKEN",
		"instance_id": instance_id,
		"to_grid": target_grid,
	}))


func set_tool_mode(mode: String) -> void:
	if mode != "select" and mode != "measure" and mode != "interact" and mode != "aoe":
		return
	tool_mode = mode
	if tool_mode != "measure":
		_measuring_active = false
		if _dragging_token_id.is_empty():
			grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)
	if tool_mode != "aoe":
		_current_aoe_cells.clear()
		grid_overlay.set_aoe_cells([], false)
	tool_mode_changed.emit(tool_mode)


func set_aoe_preset(config: Dictionary) -> void:
	aoe_config = config.duplicate(true)
	set_tool_mode("aoe")


func toggle_global_lighting(enabled: bool) -> void:
	fog_manager.set_global_lighting(enabled)


func set_time_of_day(mode: String) -> void:
	var clean_mode: String = mode.strip_edges().to_lower()
	if clean_mode != "day" and clean_mode != "golden_hour" and clean_mode != "night":
		clean_mode = "day"
	time_of_day = clean_mode
	if atmosphere_canvas_modulate != null:
		match time_of_day:
			"golden_hour":
				atmosphere_canvas_modulate.color = Color(1.0, 0.86, 0.68)
			"night":
				atmosphere_canvas_modulate.color = Color(0.36, 0.42, 0.62)
			_:
				atmosphere_canvas_modulate.color = Color(1.0, 1.0, 1.0)
	if emissive_light_layer != null:
		emissive_light_layer.visible = (time_of_day != "day")
	_update_emissive_visibility()


func focus_token(instance_id: String) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok != null and camera_controller != null:
		camera_controller.focus_on(tok.global_position)


func get_view_center_grid() -> Vector2i:
	if camera_controller != null:
		return world_to_grid(camera_controller.global_position)
	return Vector2i(width_tiles / 2, height_tiles / 2)


func refresh_visibility() -> void:
	_refresh_token_floor_visibility()
	if view_mode == "dm":
		for tok_var: Variant in tokens_by_id.values():
			var tok: VttToken = tok_var as VttToken
			if tok != null and tok.floor_index == active_v3_floor_idx:
				tok.visible = true
		return

	var pc_tokens: Array[VttToken] = []
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok != null and tok.floor_index == active_v3_floor_idx and (tok.faction == "pc" or tok.faction == "player"):
			pc_tokens.append(tok)

	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		if tok.floor_index != active_v3_floor_idx:
			tok.visible = false
			continue
		if tok.faction == "pc" or tok.faction == "player":
			tok.visible = true
			continue

		var seen: bool = false
		for pc: VttToken in pc_tokens:
			var dist_ft: int = grid_overlay.calc_distance_ft(pc.grid_pos, tok.grid_pos)
			if dist_ft > pc.vision_ft:
				continue
			if not fog_manager.has_line_of_sight(
				pc.grid_pos,
				tok.grid_pos,
				sight_blocking_cells
			):
				continue
			var light_level: String = _get_light_level_for_grid(tok.grid_pos)
			var observer_data: Dictionary = pc.to_token_data()
			var target_data: Dictionary = tok.to_token_data()
			var vis_res: Dictionary = TACTICAL_SPATIAL_SCRIPT.call(
				"evaluate_vision_visibility",
				observer_data,
				target_data,
				light_level
			) as Dictionary
			if bool(vis_res.get("can_see", true)):
				seen = true
				break
		tok.visible = seen


func _get_light_level_for_grid(grid: Vector2i) -> String:
	var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
	if spell_engine != null and spell_engine.has_method("is_grid_in_darkness_zone"):
		if bool(spell_engine.call("is_grid_in_darkness_zone", grid)):
			return "magical_darkness"
	if time_of_day == "night":
		return "darkness"
	if time_of_day == "golden_hour":
		return "dim"
	return "bright"


func refresh_roof_occluders() -> void:
	_roof_group_alpha.clear()
	for group_id_var: Variant in _roof_group_layers.keys():
		var group_id: String = str(group_id_var)
		var roof_layer: TileMapLayer = _roof_group_layers[group_id] as TileMapLayer
		if roof_layer == null:
			continue
		var should_fade: bool = _dm_roof_perspective_enabled or _group_should_fade_by_tokens(group_id)
		var alpha: float = 0.22 if should_fade else 1.0
		roof_layer.modulate.a = alpha
		_roof_group_alpha[group_id] = alpha


func get_roof_group_alpha(group_id: String) -> float:
	var clean_id: String = group_id.strip_edges()
	if clean_id.is_empty():
		return 1.0
	if _roof_group_alpha.has(clean_id):
		return float(_roof_group_alpha[clean_id])
	return 1.0


func _group_should_fade_by_tokens(group_id: String) -> bool:
	if not _roof_group_cells.has(group_id):
		return false
	var group_cells: Dictionary = _roof_group_cells[group_id] as Dictionary
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		if tok.floor_index != active_v3_floor_idx:
			continue
		var is_selected: bool = (tok.instance_id == selected_token_id)
		var is_alive_pc: bool = (tok.faction == "pc" and tok.hp > 0)
		if not is_selected and not is_alive_pc:
			continue
		var key: String = "%d,%d" % [tok.grid_pos.x, tok.grid_pos.y]
		if group_cells.has(tok.grid_pos) or group_cells.has(key):
			return true
	return false


func _update_elevation_overlay() -> void:
	if active_v3_doc == null:
		grid_overlay.set_elevation_labels({}, false)
		return
	var labels: Dictionary = active_v3_doc.get_elevation_map(active_v3_floor_idx)
	grid_overlay.set_elevation_labels(labels, editor_mode)


func _refresh_token_floor_visibility() -> void:
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		if active_v3_doc == null:
			tok.floor_index = 0
		tok.visible = (tok.floor_index == active_v3_floor_idx)


func _refresh_editor_overlay_visuals() -> void:
	if grid_overlay == null:
		return
	var show_links: bool = editor_mode and active_v3_doc != null and not trigger_links.is_empty()
	grid_overlay.set_trigger_links(trigger_links, show_links)
	if not editor_mode or active_v3_doc == null or not _editor_onion_skin_enabled:
		grid_overlay.set_onion_skin_cells([], false)
		return
	var onion_cells: Array[Vector2i] = []
	for floor_delta: int in [-1, 1]:
		var floor_idx: int = active_v3_floor_idx + floor_delta
		if floor_idx < 0 or floor_idx >= active_v3_doc.get_floor_count():
			continue
		var floor_cells: Dictionary = active_v3_doc.get_floor_cells(floor_idx)
		for key_var: Variant in floor_cells.keys():
			var key: String = str(key_var)
			var parts: PackedStringArray = key.split(",")
			if parts.size() != 2:
				continue
			var cell: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
			if typeof(floor_cells[key_var]) != TYPE_DICTIONARY:
				continue
			var cell_data: Dictionary = floor_cells[key_var] as Dictionary
			var terrain_name: String = str(cell_data.get("terrain", ""))
			if terrain_name.is_empty():
				continue
			if terrain_name.contains("wall") or terrain_name.contains("stairs") or terrain_name == "cliff_face":
				onion_cells.append(cell)
		var comps: Array[Dictionary] = active_v3_doc.get_components(floor_idx)
		for comp: Dictionary in comps:
			var c: Vector2i = comp.get("cell", Vector2i.ZERO) as Vector2i
			onion_cells.append(c)
	grid_overlay.set_onion_skin_cells(onion_cells, not onion_cells.is_empty())


func _spawn_prefabs_from_active_doc() -> void:
	prefabs_by_id.clear()
	_clear_prefab_runtime_nodes()
	if active_v3_doc == null:
		_update_emissive_visibility()
		return
	var prefabs: Array[Dictionary] = active_v3_doc.get_prefabs(active_v3_floor_idx)
	for prefab: Dictionary in prefabs:
		var prefab_id: String = str(prefab.get("id", "")).strip_edges()
		if prefab_id.is_empty():
			continue
		var prefab_type: String = str(prefab.get("prefab_type", "")).strip_edges().to_lower()
		if not PREFAB_TEXTURES.has(prefab_type):
			continue
		var tex_path: String = str(PREFAB_TEXTURES[prefab_type])
		if not ResourceLoader.exists(tex_path):
			continue
		var texture: Texture2D = load(tex_path) as Texture2D
		if texture == null:
			continue
		var grid: Vector2i = prefab.get("grid", Vector2i.ZERO) as Vector2i
		var footprint: Vector2i = prefab.get("footprint", Vector2i.ONE) as Vector2i
		footprint.x = maxi(footprint.x, 1)
		footprint.y = maxi(footprint.y, 1)
		prefabs_by_id[prefab_id] = prefab.duplicate(true)
		var bounds: Dictionary = _get_prefab_opaque_bounds(prefab_type, texture)
		var root: Node2D = _create_prefab_entity(prefab_id, prefab_type, grid, footprint, texture, bounds)
		if root != null:
			tokens_layer.add_child(root)
		if show_prefab_oval_shadows:
			_add_prefab_shadow(prefab_id, grid, footprint, texture, bounds)
		if bool(prefab.get("emits_light", false)):
			_add_prefab_emissive(prefab_id, prefab_type, grid, footprint)
		if PREFAB_BLOCKING_TYPES.has(prefab_type):
			_apply_prefab_blocking(grid, footprint)
	_update_emissive_visibility()


func _get_prefab_opaque_bounds(prefab_type: String, texture: Texture2D) -> Dictionary:
	if _prefab_bounds_cache.has(prefab_type):
		return _prefab_bounds_cache[prefab_type] as Dictionary
	var tex_size: Vector2i = texture.get_size()
	var fallback: Dictionary = {
		"bottom_y": maxi(0, tex_size.y - 1),
		"base_left_x": 0,
		"base_right_x": maxi(0, tex_size.x - 1),
	}
	var img: Image = texture.get_image()
	if img == null or tex_size.x <= 0 or tex_size.y <= 0:
		_prefab_bounds_cache[prefab_type] = fallback
		return fallback
	var bottom_y: int = -1
	for y: int in range(tex_size.y - 1, -1, -1):
		for x: int in range(tex_size.x):
			if img.get_pixel(x, y).a > 0.15:
				bottom_y = y
				break
		if bottom_y >= 0:
			break
	if bottom_y < 0:
		_prefab_bounds_cache[prefab_type] = fallback
		return fallback
	# Measure base horizontal span within the lowest 12px of opaque content.
	var band_top: int = maxi(0, bottom_y - 12)
	var min_x: int = tex_size.x
	var max_x: int = -1
	for y: int in range(band_top, bottom_y + 1):
		for x: int in range(tex_size.x):
			if img.get_pixel(x, y).a > 0.15:
				if x < min_x:
					min_x = x
				if x > max_x:
					max_x = x
	if min_x > max_x:
		min_x = 0
		max_x = maxi(0, tex_size.x - 1)
	var result: Dictionary = {
		"bottom_y": bottom_y,
		"base_left_x": min_x,
		"base_right_x": max_x,
	}
	_prefab_bounds_cache[prefab_type] = result
	return result


func _clear_prefab_runtime_nodes() -> void:
	if tokens_layer != null:
		for child: Node in tokens_layer.get_children():
			if child.is_in_group("prefab_entity"):
				tokens_layer.remove_child(child)
				child.queue_free()
	if merged_shadow_group != null:
		for child: Node in merged_shadow_group.get_children():
			merged_shadow_group.remove_child(child)
			child.queue_free()
	if emissive_light_layer != null:
		for child: Node in emissive_light_layer.get_children():
			emissive_light_layer.remove_child(child)
			child.queue_free()


func _create_prefab_entity(
	prefab_id: String,
	prefab_type: String,
	grid: Vector2i,
	footprint: Vector2i,
	texture: Texture2D,
	bounds: Dictionary = {}
) -> Node2D:
	var tex_size: Vector2i = texture.get_size()
	if tex_size.x <= 0 or tex_size.y <= 0:
		return null
	var bottom_y: int = int(bounds.get("bottom_y", tex_size.y - 1))
	var root: Node2D = Node2D.new()
	root.name = "Prefab_%s" % prefab_id
	root.add_to_group("prefab_entity")
	root.position = Vector2(
		(float(grid.x) + float(footprint.x) * 0.5) * float(tile_size_px),
		float(grid.y + footprint.y) * float(tile_size_px)
	).round()
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.position = Vector2(-float(tex_size.x) * 0.5, -float(bottom_y + 1)).round()
	if prefab_type == "oak_tree" and PIXEL_WIND_SHADER != null:
		var wind_mat: ShaderMaterial = ShaderMaterial.new()
		wind_mat.shader = PIXEL_WIND_SHADER
		wind_mat.set_shader_parameter("phase", float((prefab_id.hash() % 6283)) / 1000.0)
		wind_mat.set_shader_parameter("tex_width", float(tex_size.x))
		sprite.material = wind_mat
	root.add_child(sprite)
	return root


func _add_prefab_shadow(
	prefab_id: String,
	grid: Vector2i,
	footprint: Vector2i,
	texture: Texture2D = null,
	bounds: Dictionary = {}
) -> void:
	if merged_shadow_group == null:
		return
	var center: Vector2 = Vector2(
		(float(grid.x) + float(footprint.x) * 0.5) * float(tile_size_px),
		float(grid.y + footprint.y) * float(tile_size_px)
	).round()
	var rx: float = maxf(6.0, float(footprint.x * tile_size_px) * 0.34)
	var ry: float = maxf(3.0, float(footprint.y * tile_size_px) * 0.14)
	var base_offset_x: float = 0.0
	if texture != null and not bounds.is_empty():
		var tex_w: float = float(texture.get_size().x)
		var left_x: float = float(bounds.get("base_left_x", 0))
		var right_x: float = float(bounds.get("base_right_x", int(tex_w) - 1))
		var base_w: float = maxf(10.0, right_x - left_x + 1.0)
		var base_mid_x: float = (left_x + right_x) * 0.5
		base_offset_x = base_mid_x - tex_w * 0.5
		rx = clampf(base_w * 0.48, 6.0, 62.0)
		ry = clampf(base_w * 0.12, 3.0, 12.0)
	var shadow: Polygon2D = Polygon2D.new()
	shadow.name = "Shadow_%s" % prefab_id
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.color = Color(0.0, 0.0, 0.0, 1.0)
	shadow.polygon = _build_ellipse_polygon(rx, ry, 20)
	# Tuck shadow right under the grounded building base so it never looks floating.
	shadow.position = (center + Vector2(base_offset_x, -3.0)).round()
	merged_shadow_group.add_child(shadow)


func _add_prefab_emissive(prefab_id: String, prefab_type: String, grid: Vector2i, footprint: Vector2i) -> void:
	if emissive_light_layer == null:
		return
	if not PREFAB_LIGHT_TYPES.has(prefab_type):
		return
	var base_center: Vector2 = Vector2(
		(float(grid.x) + float(footprint.x) * 0.5) * float(tile_size_px),
		float(grid.y + footprint.y) * float(tile_size_px)
	).round()
	var offsets: Array[Vector2] = []
	var radius_px: int = 44
	if prefab_type == "street_lamp":
		offsets = [Vector2(0.0, -24.0)]
		radius_px = 54
	elif prefab_type == "brazier":
		offsets = [Vector2(0.0, -12.0)]
		radius_px = 42
	else:
		offsets = [Vector2(-10.0, -24.0), Vector2(10.0, -24.0)]
		radius_px = 40
	var glow_tex: Texture2D = _build_radial_glow_texture(radius_px)
	for i: int in range(offsets.size()):
		var glow: Sprite2D = Sprite2D.new()
		glow.name = "Glow_%s_%d" % [prefab_id, i]
		glow.texture = glow_tex
		glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		glow.centered = true
		glow.position = (base_center + offsets[i]).round()
		glow.modulate = Color(1.0, 0.72, 0.36, 0.95)
		if _emissive_add_material != null:
			glow.material = _emissive_add_material
		glow.add_to_group("prefab_emissive")
		emissive_light_layer.add_child(glow)


func _build_radial_glow_texture(radius_px: int) -> Texture2D:
	var clean_radius: int = maxi(radius_px, 8)
	var size_px: int = clean_radius * 2
	var image: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(float(clean_radius), float(clean_radius))
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dist: float = center.distance_to(Vector2(float(x) + 0.5, float(y) + 0.5))
			var t: float = clampf(1.0 - dist / float(clean_radius), 0.0, 1.0)
			var alpha: float = t * t
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _build_ellipse_polygon(radius_x: float, radius_y: float, segments: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var count: int = maxi(segments, 8)
	for i: int in range(count):
		var angle: float = TAU * (float(i) / float(count))
		out.append(Vector2(cos(angle) * radius_x, sin(angle) * radius_y).round())
	return out


func _apply_prefab_blocking(grid: Vector2i, footprint: Vector2i) -> void:
	for y: int in range(footprint.y):
		for x: int in range(footprint.x):
			var cell: Vector2i = grid + Vector2i(x, y)
			if is_in_bounds(cell):
				blocked_cells[cell] = true


func _update_emissive_visibility() -> void:
	if emissive_light_layer == null:
		return
	if time_of_day == "day":
		emissive_light_layer.visible = false
		return
	emissive_light_layer.visible = true
	var alpha_scale: float = 0.7 if time_of_day == "golden_hour" else 1.0
	for child: Node in emissive_light_layer.get_children():
		var canvas_item: CanvasItem = child as CanvasItem
		if canvas_item == null:
			continue
		canvas_item.visible = true
		canvas_item.modulate.a = alpha_scale


func _evaluate_path_elevation(path: Array[Vector2i], actor: VttToken = null) -> Dictionary:
	var base_cost_ft: int = maxi(0, path.size() - 1) * feet_per_tile
	if path.size() < 2:
		return {
			"ok": true,
			"cost_ft": base_cost_ft,
			"drop_ft": 0,
		}
	var extra_cost_ft: int = 0
	var max_drop_ft: int = 0
	var actor_data: Dictionary = actor.to_token_data() if actor != null else {}
	for i: int in range(path.size() - 1):
		var from_cell: Vector2i = path[i]
		var to_cell: Vector2i = path[i + 1]
		if active_v3_doc != null:
			var from_elev_ft: int = active_v3_doc.get_cell_elevation(active_v3_floor_idx, from_cell)
			var to_elev_ft: int = active_v3_doc.get_cell_elevation(active_v3_floor_idx, to_cell)
			var has_stairs_or_ramp: bool = _terrain_has_stairs_or_ramp(from_cell, to_cell)
			var step_eval: Dictionary = SpatialRules5r.compute_step_elevation_cost_ft(
				from_elev_ft,
				to_elev_ft,
				has_stairs_or_ramp
			)
			if bool(step_eval.get("blocked", false)):
				return {
					"ok": false,
					"cost_ft": -1,
					"drop_ft": 0,
				}
			extra_cost_ft += int(step_eval.get("extra_cost_ft", 0))
			if bool(step_eval.get("will_fall", false)):
				max_drop_ft = maxi(max_drop_ft, int(step_eval.get("drop_ft", 0)))
		if bool(difficult_cells.get(to_cell, false)):
			extra_cost_ft += feet_per_tile
		if not actor_data.is_empty() and _is_hostile_spike_growth_cell(to_cell, actor_data):
			extra_cost_ft += feet_per_tile
	return {
		"ok": true,
		"cost_ft": base_cost_ft + extra_cost_ft,
		"drop_ft": max_drop_ft,
	}


func _terrain_has_stairs_or_ramp(cell_a: Vector2i, cell_b: Vector2i) -> bool:
	if active_v3_doc == null:
		return false
	var terrain_a: String = active_v3_doc.pick_terrain_at(active_v3_floor_idx, cell_a).to_lower()
	var terrain_b: String = active_v3_doc.pick_terrain_at(active_v3_floor_idx, cell_b).to_lower()
	return terrain_a.contains("stairs") \
		or terrain_a.contains("ramp") \
		or terrain_b.contains("stairs") \
		or terrain_b.contains("ramp")


func _is_hostile_spike_growth_cell(cell: Vector2i, actor_data: Dictionary) -> bool:
	var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
	if spell_engine == null:
		return false
	var zones: Array = spell_engine.call("get_persistent_zones") as Array
	var actor_faction: String = str(actor_data.get("faction", "")).strip_edges().to_lower()
	for zone_var: Variant in zones:
		if typeof(zone_var) != TYPE_DICTIONARY:
			continue
		var zone: Dictionary = zone_var as Dictionary
		if not bool(zone.get("active", true)):
			continue
		if str(zone.get("zone_type", "")).strip_edges().to_lower() != "spike_growth":
			continue
		var source_faction: String = str(zone.get("source_faction", "")).strip_edges().to_lower()
		if not actor_faction.is_empty() and not source_faction.is_empty() and actor_faction == source_faction:
			continue
		if _zone_contains_grid(zone, cell):
			return true
	return false


func _zone_contains_grid(zone: Dictionary, cell: Vector2i) -> bool:
	if zone.has("cells") and typeof(zone["cells"]) == TYPE_ARRAY:
		for c_var: Variant in zone["cells"] as Array:
			if c_var is Vector2i and (c_var as Vector2i) == cell:
				return true
	var center: Vector2i = zone.get("center_grid", Vector2i.ZERO) as Vector2i
	var radius_ft: int = maxi(0, int(zone.get("radius_ft", 0)))
	if radius_ft <= 0:
		return center == cell
	var dist_tiles: int = maxi(absi(center.x - cell.x), absi(center.y - cell.y))
	return dist_tiles * feet_per_tile <= radius_ft


func _apply_fall_damage_if_needed(tok: VttToken, path_eval: Dictionary) -> void:
	if tok == null:
		return
	var drop_ft: int = int(path_eval.get("drop_ft", 0))
	if drop_ft < 10:
		return
	var bus: Node = _get_action_bus()
	if bus == null:
		return
	bus.call("dispatch", {
		"type": "RESOLVE_FALL_DAMAGE",
		"instance_id": tok.instance_id,
		"height_ft": drop_ft,
	})


func _select_token(instance_id: String) -> void:
	if not selected_token_id.is_empty():
		var prev: VttToken = get_token(selected_token_id)
		if prev != null:
			prev.set_selected(false)
	selected_token_id = instance_id
	var curr: VttToken = get_token(selected_token_id)
	if curr != null:
		curr.set_selected(true)
		token_selected.emit(curr.to_token_data())
	refresh_roof_occluders()


func _find_token_at_grid(grid_pos: Vector2i) -> VttToken:
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok != null and tok.visible and tok.floor_index == active_v3_floor_idx and tok.grid_pos == grid_pos:
			return tok
	return null


func _interact_with_door() -> bool:
	var bus: Node = _get_action_bus()
	if bus == null:
		return false
	var mouse_grid: Vector2i = world_to_grid(get_global_mouse_position())
	if doors_by_grid.has(mouse_grid):
		var door_id: String = str(doors_by_grid[mouse_grid])
		return _dispatch_door_interaction(door_id)

	if not selected_token_id.is_empty():
		var sel_tok: VttToken = get_token(selected_token_id)
		if sel_tok != null:
			for door_id_var: Variant in doors_by_id.keys():
				var door_id: String = str(door_id_var)
				var door_info: Dictionary = doors_by_id[door_id] as Dictionary
				var door_grid: Vector2i = door_info.get("grid_pos", Vector2i(-999, -999)) as Vector2i
				var chebyshev: int = maxi(
					absi(door_grid.x - sel_tok.grid_pos.x),
					absi(door_grid.y - sel_tok.grid_pos.y)
				)
				if chebyshev <= 1:
					return _dispatch_door_interaction(door_id)
	return false


func _dispatch_door_interaction(door_id: String) -> bool:
	var bus: Node = _get_action_bus()
	if bus == null:
		return false
	if active_v3_doc != null and components_by_id.has(door_id):
		return bool(bus.call("dispatch", {
			"type": "INTERACT_COMPONENT",
			"comp_id": door_id,
			"actor_id": selected_token_id,
		}))
	return bool(bus.call("dispatch", { "type": "TOGGLE_DOOR", "prop_id": door_id }))


func _unhandled_input(event: InputEvent) -> void:
	if editor_mode:
		if _handle_editor_input(event):
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("tool_select"):
		set_tool_mode("select")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("tool_measure"):
		set_tool_mode("measure")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("tool_interact"):
		set_tool_mode("interact")
		_interact_with_door()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE and _target_pick_active:
			cancel_target_picking()
			get_viewport().set_input_as_handled()
			return
		if key_ev.pressed and not key_ev.echo and _target_pick_active \
				and (key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER or key_ev.keycode == KEY_SPACE):
			if confirm_current_target_pick():
				get_viewport().set_input_as_handled()
				return
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_T:
			set_tool_mode("aoe")
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		var world_pos: Vector2 = get_global_mouse_position()
		var grid_pos: Vector2i = world_to_grid(world_pos)
		_update_hover(grid_pos)

		if tool_mode == "aoe":
			_update_aoe_preview(grid_pos)
		elif not _dragging_token_id.is_empty():
			var valid: bool = can_move_token_to(_dragging_token_id, grid_pos)
			var custom_lbl: String = _build_drag_measure_label(_dragging_token_id, grid_pos, valid)
			grid_overlay.set_measure_line(_drag_start_grid, grid_pos, true, valid, custom_lbl)
			var tok: VttToken = get_token(_dragging_token_id)
			if tok != null:
				if valid:
					_drag_last_valid_grid = grid_pos
					tok.position = grid_to_world_center(grid_pos)
				else:
					tok.position = grid_to_world_center(_drag_last_valid_grid)
		elif _measuring_active:
			grid_overlay.set_measure_line(_measure_start_grid, grid_pos, true)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var world_pos: Vector2 = get_global_mouse_position()
		var grid_pos: Vector2i = world_to_grid(world_pos)

		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if _target_pick_active:
				cancel_target_picking()
				get_viewport().set_input_as_handled()
				return
			if tool_mode == "aoe":
				set_tool_mode("select")
				get_viewport().set_input_as_handled()
				return
			if not _dragging_token_id.is_empty():
				_cancel_drag()
				get_viewport().set_input_as_handled()
				return
			var right_tok: VttToken = _find_token_at_grid(grid_pos)
			if right_tok != null:
				_select_token(right_tok.instance_id)
				token_context_requested.emit(right_tok.instance_id, mb.position)
				get_viewport().set_input_as_handled()
				return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _target_pick_active:
					var pick_tok: VttToken = _find_token_at_grid(grid_pos)
					if pick_tok != null and pick_target_token(pick_tok.instance_id):
						get_viewport().set_input_as_handled()
					return

				if tool_mode == "aoe":
					_update_aoe_preview(grid_pos)
					_trigger_aoe_at_preview()
					get_viewport().set_input_as_handled()
					return

				if mb.double_click and doors_by_grid.has(grid_pos):
					var door_id: String = str(doors_by_grid[grid_pos])
					_dispatch_door_interaction(door_id)
					get_viewport().set_input_as_handled()
					return

				if tool_mode == "measure":
					_measuring_active = true
					_measure_start_grid = grid_pos
					grid_overlay.set_measure_line(grid_pos, grid_pos, true)
					get_viewport().set_input_as_handled()
					return

				if tool_mode == "interact" and doors_by_grid.has(grid_pos):
					var door_id: String = str(doors_by_grid[grid_pos])
					_dispatch_door_interaction(door_id)
					get_viewport().set_input_as_handled()
					return

				if Input.is_key_pressed(KEY_SPACE):
					return

				var hit_tok: VttToken = _find_token_at_grid(grid_pos)
				if hit_tok != null:
					if Input.is_key_pressed(KEY_SHIFT):
						toggle_target(hit_tok.instance_id, true)
						_select_token(hit_tok.instance_id)
						get_viewport().set_input_as_handled()
						return
					_select_token(hit_tok.instance_id)
					_dragging_token_id = hit_tok.instance_id
					_drag_start_grid = hit_tok.grid_pos
					_drag_last_valid_grid = hit_tok.grid_pos
					grid_overlay.set_measure_line(_drag_start_grid, _drag_start_grid, true, true)
					get_viewport().set_input_as_handled()
			else:
				if _measuring_active:
					_measuring_active = false
					grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)
				if not _dragging_token_id.is_empty():
					_finish_drag(grid_pos)
					get_viewport().set_input_as_handled()


func _handle_editor_input(event: InputEvent) -> bool:
	if active_v3_doc == null:
		return false
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var drag_cell: Vector2i = world_to_grid(get_global_mouse_position())
			if _editor_tool == "paint" \
					or _editor_tool == "erase" \
					or _editor_tool == "terrain_flags" \
					or _editor_tool == "elevation_up" \
					or _editor_tool == "elevation_down" \
					or _editor_tool == "roof_paint" \
					or _editor_tool == "roof_erase":
				if drag_cell != _editor_last_paint_cell:
					_apply_editor_brush_at(drag_cell, false)
					_editor_last_paint_cell = drag_cell
					return true
		return false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var cell: Vector2i = world_to_grid(get_global_mouse_position())
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_editor_last_paint_cell = Vector2i(1_000_000, 1_000_000)
			if Input.is_key_pressed(KEY_ALT):
				var picked: String = active_v3_doc.pick_terrain_at(active_v3_floor_idx, cell)
				if not picked.is_empty():
					editor_terrain_picked.emit(picked)
				return true
			if _editor_tool == "component_wire":
				_handle_component_wire_click(cell)
				return true
			if _editor_tool == "rect_fill" or _editor_tool == "room_auto_wall":
				_editor_drag_active = true
				_editor_drag_start_cell = cell
				return true
			_apply_editor_brush_at(cell, true)
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _editor_drag_active:
				_editor_drag_active = false
				var target_cell: Vector2i = world_to_grid(get_global_mouse_position())
				_apply_editor_drag_action(_editor_drag_start_cell, target_cell)
				return true
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var right_pick: String = active_v3_doc.pick_terrain_at(active_v3_floor_idx, cell)
			if not right_pick.is_empty():
				editor_terrain_picked.emit(right_pick)
			return true
	return false


func _apply_editor_drag_action(start_cell: Vector2i, end_cell: Vector2i) -> void:
	if active_v3_doc == null:
		return
	var min_x: int = mini(start_cell.x, end_cell.x)
	var min_y: int = mini(start_cell.y, end_cell.y)
	var max_x: int = maxi(start_cell.x, end_cell.x)
	var max_y: int = maxi(start_cell.y, end_cell.y)
	var rect: Rect2i = Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	var changed: int = 0
	if _editor_tool == "rect_fill":
		changed = active_v3_doc.paint_rect(active_v3_floor_idx, rect, _editor_terrain, true)
	elif _editor_tool == "room_auto_wall":
		changed = active_v3_doc.paint_room_auto_wall(active_v3_floor_idx, rect, _editor_terrain, "stone_wall_top", true)
	if changed > 0:
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)


func _apply_editor_brush_at(cell: Vector2i, finalize_stroke: bool) -> void:
	if active_v3_doc == null:
		return
	var changed: int = 0
	match _editor_tool:
		"paint":
			changed = active_v3_doc.paint_cell(active_v3_floor_idx, cell, _editor_terrain, _editor_brush_size, finalize_stroke)
		"erase":
			changed = active_v3_doc.erase_cell(active_v3_floor_idx, cell, _editor_brush_size, finalize_stroke)
		"elevation_up", "elevation_down":
			changed = active_v3_doc.adjust_cell_elevation(
				active_v3_floor_idx,
				cell,
				_editor_elevation_delta_ft,
				_editor_brush_size,
				finalize_stroke
			)
		"flood_fill":
			changed = active_v3_doc.flood_fill(active_v3_floor_idx, cell, _editor_terrain, true)
		"scatter_decal":
			var brush_cells: Array[Vector2i] = _collect_cells_for_editor_brush(cell)
			changed = active_v3_doc.scatter_decal(
				active_v3_floor_idx,
				brush_cells,
				_editor_decal_id,
				_editor_scatter_density,
				_editor_scatter_seed,
				true
			)
		"terrain_flags":
			changed = active_v3_doc.paint_terrain_flags(
				active_v3_floor_idx,
				cell,
				_editor_difficult,
				_editor_hazard,
				_editor_brush_size,
				finalize_stroke
			)
		"roof_paint":
			changed = active_v3_doc.paint_occluder_cell(
				active_v3_floor_idx,
				cell,
				_editor_occluder_group_id,
				_editor_occluder_tile_id,
				_editor_brush_size,
				finalize_stroke
			)
		"roof_erase":
			changed = active_v3_doc.erase_occluder_cell(
				active_v3_floor_idx,
				cell,
				_editor_brush_size,
				finalize_stroke
			)
		"component_place":
			var placed: Dictionary = active_v3_doc.place_component(
				active_v3_floor_idx,
				_build_component_payload_for_cell(cell),
				finalize_stroke
			)
			if not placed.is_empty():
				changed = 1
		"prefab_place":
			var placed_prefab: Dictionary = active_v3_doc.place_prefab(
				active_v3_floor_idx,
				_build_prefab_payload_for_cell(cell),
				finalize_stroke
			)
			if not placed_prefab.is_empty():
				changed = 1
		"prefab_erase":
			if active_v3_doc.remove_prefab_at(active_v3_floor_idx, cell, finalize_stroke):
				changed = 1
		_:
			return
	if changed > 0:
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)


func _collect_cells_for_editor_brush(center: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var offset: int = int(floorf(float(_editor_brush_size - 1) * 0.5))
	for y: int in range(_editor_brush_size):
		for x: int in range(_editor_brush_size):
			cells.append(center + Vector2i(x - offset, y - offset))
	return cells


func _update_hover(grid_pos: Vector2i) -> void:
	var tok: VttToken = _find_token_at_grid(grid_pos)
	var new_id: String = tok.instance_id if tok != null else ""
	if new_id == hovered_token_id:
		return
	if not hovered_token_id.is_empty():
		var prev: VttToken = get_token(hovered_token_id)
		if prev != null:
			prev.set_hovered(false)
	hovered_token_id = new_id
	if not hovered_token_id.is_empty():
		var curr: VttToken = get_token(hovered_token_id)
		if curr != null:
			curr.set_hovered(true)


func _cancel_drag() -> void:
	var tok: VttToken = get_token(_dragging_token_id)
	if tok != null:
		tok.set_grid_pos(_drag_start_grid, tile_size_px)
	_dragging_token_id = ""
	grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)


func _finish_drag(target_grid: Vector2i) -> void:
	var drag_id: String = _dragging_token_id
	_dragging_token_id = ""
	grid_overlay.set_measure_line(Vector2i.ZERO, Vector2i.ZERO, false)

	if target_grid == _drag_start_grid:
		var same_tok: VttToken = get_token(drag_id)
		if same_tok != null:
			same_tok.set_grid_pos(_drag_start_grid, tile_size_px)
		return

	if not try_move_token(drag_id, target_grid):
		var tok: VttToken = get_token(drag_id)
		if tok != null:
			tok.set_grid_pos(_drag_start_grid, tile_size_px)


func _build_component_payload_for_cell(cell: Vector2i) -> Dictionary:
	var payload: Dictionary = {
		"type": _editor_component_type,
		"cell": cell,
	}
	match _editor_component_type:
		"door":
			payload["is_open"] = false
			payload["locked"] = false
			payload["lock_dc"] = 15
			payload["secret"] = false
			payload["perception_dc"] = 12
			payload["variant"] = "single"
		"door_double":
			payload["type"] = "door"
			payload["is_open"] = false
			payload["locked"] = false
			payload["lock_dc"] = 15
			payload["secret"] = false
			payload["perception_dc"] = 12
			payload["variant"] = "double"
		"window", "window_half":
			payload["type"] = "window"
			payload["is_open"] = false
			payload["shuttered"] = false
			payload["cover"] = "three_quarters"
			payload["variant"] = "half"
		"window_full":
			payload["type"] = "window"
			payload["is_open"] = false
			payload["shuttered"] = false
			payload["cover"] = "three_quarters"
			payload["variant"] = "full"
		"secret_door":
			payload["type"] = "door"
			payload["is_open"] = false
			payload["locked"] = false
			payload["lock_dc"] = 15
			payload["secret"] = true
			payload["perception_dc"] = 15
		"lever":
			payload["state"] = false
			payload["targets"] = []
		"pressure_plate":
			payload["state"] = false
			payload["targets"] = []
			payload["one_shot"] = false
		"trap":
			payload["armed"] = true
			payload["damage_formula"] = "2d6"
			payload["damage_type"] = "piercing"
			payload["save_ability"] = "dex"
			payload["save_dc"] = 13
			payload["detect_dc"] = 12
		"chest":
			payload["is_open"] = false
			payload["locked"] = false
			payload["loot"] = []
		"brazier":
			payload["lit"] = true
			payload["bright_radius_ft"] = 20
			payload["dim_radius_ft"] = 40
		"stairs":
			var dest_floor: int = clampi(active_v3_floor_idx + 1, 0, maxi(0, active_v3_doc.get_floor_count() - 1))
			payload["direction"] = "up"
			payload["dest_floor"] = dest_floor
			payload["dest_grid"] = cell
		"map_portal":
			payload["target_map"] = current_map_path if not current_map_path.is_empty() else DEFAULT_MAP_PATH
			payload["target_floor"] = active_v3_floor_idx
			payload["target_grid"] = cell
			payload["bring_party"] = true
			payload["transition_fx"] = "fade"
		_:
			pass
	return payload


func _build_prefab_payload_for_cell(cell: Vector2i) -> Dictionary:
	var footprint: Vector2i = PREFAB_DEFAULT_FOOTPRINTS.get(_editor_prefab_type, Vector2i.ONE) as Vector2i
	var emits_light: bool = PREFAB_LIGHT_TYPES.has(_editor_prefab_type)
	return {
		"prefab_type": _editor_prefab_type,
		"grid": cell,
		"footprint": footprint,
		"emits_light": emits_light,
	}


func _handle_component_wire_click(cell: Vector2i) -> void:
	if active_v3_doc == null:
		return
	var comp: Dictionary = active_v3_doc.get_component_at(active_v3_floor_idx, cell)
	if comp.is_empty():
		_editor_pending_wire_trigger_id = ""
		return
	var comp_id: String = str(comp.get("id", ""))
	var comp_type: String = str(comp.get("type", ""))
	if _editor_pending_wire_trigger_id.is_empty():
		if comp_type != "lever" and comp_type != "pressure_plate":
			return
		_editor_pending_wire_trigger_id = comp_id
		_emit_component_log("[color=#F7DC6F]已选择触发器：%s，点击目标组件完成连线。[/color]" % comp_id)
		return
	if _editor_pending_wire_trigger_id == comp_id:
		_editor_pending_wire_trigger_id = ""
		return
	var ok: bool = active_v3_doc.wire_trigger_to_target(
		active_v3_floor_idx,
		_editor_pending_wire_trigger_id,
		comp_id,
		true
	)
	_editor_pending_wire_trigger_id = ""
	if ok:
		load_level_document_v3(active_v3_doc, active_v3_floor_idx)
		_emit_component_log("[color=#58D68D]机关连线成功。[/color]")


func _find_component_at_cell_for_floor(floor_idx: int, cell: Vector2i, type_filter: String = "") -> Dictionary:
	if active_v3_doc == null:
		return {}
	var clean_filter: String = type_filter.strip_edges().to_lower()
	var components: Array[Dictionary] = active_v3_doc.get_components(floor_idx)
	for comp: Dictionary in components:
		var comp_cell: Vector2i = comp.get("cell", Vector2i.ZERO) as Vector2i
		if comp_cell != cell:
			continue
		var comp_type: String = str(comp.get("type", "")).to_lower()
		if clean_filter.is_empty() or comp_type == clean_filter:
			return comp
	return {}


func _interact_component_internal(component: Dictionary, actor_id: String, from_trigger: bool) -> Dictionary:
	if component.is_empty():
		return { "ok": false, "changed": false }
	var comp_id: String = str(component.get("id", ""))
	var comp_type: String = str(component.get("type", "")).to_lower()
	match comp_type:
		"door":
			var is_open: bool = bool(component.get("is_open", false))
			var locked: bool = bool(component.get("locked", false))
			if locked and not from_trigger:
				_emit_component_log("[color=#F5B041]门被锁住了：%s（需要开锁检定）。[/color]" % comp_id)
				return { "ok": true, "changed": false, "locked": true }
			component["locked"] = false if from_trigger else locked
			component["is_open"] = true if from_trigger else not is_open
			active_v3_doc.place_component(active_v3_floor_idx, component, false)
			if bool(component.get("is_open", false)):
				_emit_component_log("[color=#58D68D]门已打开：%s。[/color]" % comp_id)
			else:
				_emit_component_log("[color=#E67E22]门已关闭：%s。[/color]" % comp_id)
			return { "ok": true, "changed": true }
		"lever", "pressure_plate":
			if comp_type == "pressure_plate" and bool(component.get("one_shot", false)) and bool(component.get("state", false)):
				return { "ok": true, "changed": false }
			component["state"] = not bool(component.get("state", false))
			active_v3_doc.place_component(active_v3_floor_idx, component, false)
			var state_text: String = "开启" if bool(component.get("state", false)) else "关闭"
			_emit_component_log("[color=#7FB3D5]%s 状态切换为 %s：%s。[/color]" % [
				"拉杆" if comp_type == "lever" else "压力板",
				state_text,
				comp_id,
			])
			var targets: Array = component.get("targets", []) as Array
			for target_var: Variant in targets:
				var target_id: String = str(target_var).strip_edges()
				if target_id.is_empty():
					continue
				var target_component: Dictionary = active_v3_doc.get_component_by_id(active_v3_floor_idx, target_id)
				if target_component.is_empty():
					continue
				_interact_component_internal(target_component, actor_id, true)
			return { "ok": true, "changed": true }
		"trap":
			if not bool(component.get("armed", true)):
				return { "ok": true, "changed": false }
			component["armed"] = false
			active_v3_doc.place_component(active_v3_floor_idx, component, false)
			var tok: VttToken = get_token(actor_id)
			if tok != null:
				var save_ability: String = str(component.get("save_ability", "dex"))
				var save_dc: int = int(component.get("save_dc", 13))
				var rules: Node = get_node_or_null("/root/Rules5r")
				var save_res: Dictionary = {}
				if rules != null:
					save_res = rules.call("roll_saving_throw", tok.to_token_data(), save_ability, save_dc, {
						"target_id": tok.instance_id,
						"target_grid": tok.grid_pos,
						"target_faction": tok.faction,
					}) as Dictionary
				var dice: Node = get_node_or_null("/root/DiceEngine")
				var dmg_formula: String = str(component.get("damage_formula", "2d6"))
				var dmg_roll: Dictionary = dice.call("roll", dmg_formula, "normal", tok.token_name, "陷阱伤害") as Dictionary if dice != null else {}
				var raw_dmg: int = maxi(0, int(dmg_roll.get("total", 0)))
				var saved: bool = bool(save_res.get("saved", false))
				var final_dmg: int = floori(float(raw_dmg) * 0.5) if saved else raw_dmg
				var bus: Node = _get_action_bus()
				if bus != null and final_dmg > 0:
					bus.call("dispatch", {
						"type": "CHANGE_HP",
						"instance_id": tok.instance_id,
						"delta": -final_dmg,
					})
				_emit_component_log("[color=#C0392B]陷阱触发：%s，%s 豁免 %d vs DC %d -> %s，受到 %d 点伤害。[/color]" % [
					comp_id,
					tok.token_name,
					int(save_res.get("total", 0)),
					save_dc,
					"成功" if saved else "失败",
					final_dmg,
				])
			else:
				_emit_component_log("[color=#C0392B]陷阱已被触发并解除：%s。[/color]" % comp_id)
			return { "ok": true, "changed": true }
		"chest":
			component["is_open"] = not bool(component.get("is_open", false))
			active_v3_doc.place_component(active_v3_floor_idx, component, false)
			var loot: Array = component.get("loot", []) as Array
			var loot_text: String = "空"
			if not loot.is_empty():
				var names: PackedStringArray = PackedStringArray()
				for item_var: Variant in loot:
					names.append(str(item_var))
				loot_text = "，".join(names)
			_emit_component_log("[color=#F7DC6F]宝箱%s：%s（战利品：%s）。[/color]" % [
				"开启" if bool(component.get("is_open", false)) else "关闭",
				comp_id,
				loot_text,
			])
			return { "ok": true, "changed": true }
		"brazier":
			component["lit"] = not bool(component.get("lit", true))
			active_v3_doc.place_component(active_v3_floor_idx, component, false)
			_emit_component_log("[color=#F5B041]火盆%s：%s。[/color]" % [
				"点亮" if bool(component.get("lit", true)) else "熄灭",
				comp_id,
			])
			return { "ok": true, "changed": true }
		"stairs":
			if actor_id.is_empty():
				return { "ok": true, "changed": false }
			return use_stairs_for_token(actor_id)
		"map_portal":
			return trigger_map_portal(comp_id)
		_:
			return { "ok": false, "changed": false, "reason": "unsupported_component" }


func _auto_trigger_components_for_token(tok: VttToken) -> void:
	if tok == null or active_v3_doc == null:
		return
	var bus: Node = _get_action_bus()
	var floor_idx: int = tok.floor_index
	var cell: Vector2i = tok.grid_pos
	var components: Array[Dictionary] = active_v3_doc.get_components(floor_idx)
	for comp: Dictionary in components:
		var comp_cell: Vector2i = comp.get("cell", Vector2i.ZERO) as Vector2i
		if comp_cell != cell:
			continue
		var comp_type: String = str(comp.get("type", "")).to_lower()
		var comp_id: String = str(comp.get("id", ""))
		if comp_type == "pressure_plate" or comp_type == "trap":
			if bus != null:
				bus.call("dispatch", {
					"type": "INTERACT_COMPONENT",
					"comp_id": comp_id,
					"actor_id": tok.instance_id,
				})
		elif comp_type == "stairs":
			if bus != null:
				bus.call("dispatch", {
					"type": "INTERACT_COMPONENT",
					"comp_id": comp_id,
					"actor_id": tok.instance_id,
				})
			return


func _find_spawn_near(
	origin: Vector2i,
	floor_idx: int,
	ignore_token_id: String = "",
	reserved_cells: Dictionary = {}
) -> Vector2i:
	var local_blocked: Dictionary = blocked_cells
	var local_ground: Dictionary = ground_cells
	if active_v3_doc != null and floor_idx != active_v3_floor_idx:
		local_blocked = active_v3_doc.get_blocked_cells(floor_idx)
		local_ground = active_v3_doc.get_floor_cells(floor_idx)
	for radius: int in range(0, 6):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var candidate: Vector2i = origin + Vector2i(dx, dy)
				if not is_in_bounds(candidate):
					continue
				if bool(local_blocked.get(candidate, false)):
					continue
				if not local_ground.is_empty() and not bool(local_ground.get(candidate, false)):
					if active_v3_doc == null:
						continue
					var terrain_name: String = active_v3_doc.pick_terrain_at(floor_idx, candidate)
					if terrain_name.is_empty():
						continue
				if reserved_cells.has(candidate):
					continue
				if _is_cell_occupied_by_other(candidate, ignore_token_id, floor_idx):
					continue
				return candidate
	return origin


func _emit_component_log(bbcode: String) -> void:
	var bus: Node = _get_action_bus()
	if bus != null:
		bus.call("dispatch", { "type": "EMIT_COMBAT_LOG", "bbcode": bbcode })


func _on_token_moved(instance_id: String, to_grid: Vector2i) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return
	if tok.floor_index != active_v3_floor_idx:
		return
	var from_grid: Vector2i = tok.grid_pos
	if not can_move_token_to(instance_id, to_grid):
		return
	var path: Array[Vector2i] = find_walkable_path(from_grid, to_grid, instance_id)
	if path.is_empty():
		return
	var path_eval: Dictionary = _evaluate_path_elevation(path, tok)
	if not bool(path_eval.get("ok", false)):
		return
	var cost_ft: int = int(path_eval.get("cost_ft", 0))
	tok.set_grid_pos(to_grid, tile_size_px)
	_update_spell_engine_aura_state(tok)

	var bus: Node = _get_action_bus()
	if combat_active and (active_combat_token_id.is_empty() or instance_id == active_combat_token_id) and cost_ft > 0:
		tok.remaining_speed_ft = maxi(0, tok.remaining_speed_ft - cost_ft)
		if bus != null:
			bus.call("notify_turn_resources_changed", tok.instance_id, tok.get_turn_resources_snapshot())

	var moved_tiles: int = maxi(0, path.size() - 1)
	var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
	if spell_engine != null and moved_tiles > 0:
		var spike_res: Dictionary = spell_engine.call(
			"trigger_spike_growth_movement",
			tok.to_token_data(),
			moved_tiles,
			tok.grid_pos
		) as Dictionary
		if bool(spike_res.get("triggered", false)):
			var spike_damage: int = maxi(0, int(spike_res.get("final_damage", 0)))
			if spike_damage > 0 and bus != null:
				bus.call("dispatch", {
					"type": "CHANGE_HP",
					"instance_id": tok.instance_id,
					"delta": -spike_damage,
				})
			if bus != null:
				bus.call("dispatch", {
					"type": "EMIT_COMBAT_LOG",
					"bbcode": "[color=#E67E22][荆棘丛生] %s 在危险区域移动 %d 格，受到 [b]%d[/b] 点穿刺伤害。[/color]" % [
						tok.token_name,
						moved_tiles,
						spike_damage,
					],
				})
		var round_number: int = 1
		if bus != null and bus.has_method("export_state"):
			var state_snapshot: Dictionary = bus.call("export_state") as Dictionary
			var combat_state: Dictionary = state_snapshot.get("combat_state", {}) as Dictionary
			round_number = maxi(1, int(combat_state.get("round", 1)))
		var zone_hits: Array = spell_engine.call(
			"trigger_persistent_zones_for_actor",
			tok.to_token_data(),
			tok.grid_pos,
			"enter",
			round_number
		) as Array
		for hit_var: Variant in zone_hits:
			if typeof(hit_var) != TYPE_DICTIONARY:
				continue
			var hit: Dictionary = hit_var as Dictionary
			var zone_damage: int = maxi(0, int(hit.get("final_damage", 0)))
			if zone_damage > 0 and bus != null:
				bus.call("dispatch", {
					"type": "CHANGE_HP",
					"instance_id": tok.instance_id,
					"delta": -zone_damage,
				})
			var apply_cond: String = str(hit.get("apply_condition", "")).strip_edges().to_lower()
			if not apply_cond.is_empty() and bus != null:
				bus.call("add_condition", tok.instance_id, apply_cond)
			if bus != null:
				bus.call("dispatch", {
					"type": "EMIT_COMBAT_LOG",
					"bbcode": "[color=#BB8FCE][持续区域] %s 触发 %s，受到 [b]%d[/b] 点%s伤害%s。[/color]" % [
						tok.token_name,
						str(hit.get("zone_name", "法术区域")),
						zone_damage,
						str(hit.get("damage_type", "")),
						("，并附加状态 [%s]" % apply_cond) if not apply_cond.is_empty() else "",
					],
				})

	if combat_active and from_grid != to_grid:
		var rules: Node = get_node_or_null("/root/Rules5r")
		if rules != null:
			var all_tokens_data: Array[Dictionary] = []
			var hostile_tokens_data: Array[Dictionary] = []
			var mover_data: Dictionary = tok.to_token_data()
			for other_var: Variant in tokens_by_id.values():
				var other_tok: VttToken = other_var as VttToken
				if other_tok != null and other_tok.floor_index == tok.floor_index:
					var t_data: Dictionary = other_tok.to_token_data()
					all_tokens_data.append(t_data)
					if other_tok.instance_id != tok.instance_id and other_tok.faction != tok.faction:
						hostile_tokens_data.append(t_data)
			var oa_list: Array = rules.call(
				"detect_opportunity_attacks",
				mover_data,
				from_grid,
				to_grid,
				all_tokens_data
			) as Array
			if not oa_list.is_empty() and bus != null:
				var names: PackedStringArray = PackedStringArray()
				for oa_var: Variant in oa_list:
					var oa_dict: Dictionary = oa_var as Dictionary
					names.append(str(oa_dict.get("name", oa_dict.get("instance_id", "敌方"))))
				var bb: String = "[color=#FF5722][b]⚠ 借机攻击警报![/b] %s 离开触及范围 -> %s 可消耗反应发动借机攻击![/color]" % [
					tok.token_name,
					"、".join(names),
				]
				bus.call("dispatch", { "type": "EMIT_COMBAT_LOG", "bbcode": bb })
			if bus != null and not hostile_tokens_data.is_empty():
				bus.call("dispatch", {
					"type": "TRIGGER_OPPORTUNITY_ATTACKS",
					"mover_data": mover_data,
					"from_grid": from_grid,
					"to_grid": to_grid,
					"enemies_data": hostile_tokens_data,
					"context": { "feet_per_tile": feet_per_tile },
				})

	_apply_fall_damage_if_needed(tok, path_eval)
	_auto_trigger_components_for_token(tok)
	refresh_visibility()
	refresh_roof_occluders()


func _build_drag_measure_label(instance_id: String, target_grid: Vector2i, is_valid: bool) -> String:
	if not combat_active:
		return ""
	if not active_combat_token_id.is_empty() and instance_id != active_combat_token_id:
		return ""
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return ""
	var cost_ft: int = get_move_cost_ft(instance_id, target_grid)
	if cost_ft < 0:
		return ""
	if not is_valid and cost_ft > tok.remaining_speed_ft:
		return "%d ft / 剩 %d ft (超速)" % [cost_ft, tok.remaining_speed_ft]
	return "%d ft / 剩 %d ft" % [cost_ft, tok.remaining_speed_ft]


func _on_turn_resource_requested(instance_id: String, resource: String) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return
	var bus: Node = _get_action_bus()
	var log_msg: String = ""

	match resource:
		"dash":
			if bool(tok.turn_resources.get("action", true)):
				tok.turn_resources["action"] = false
			tok.turn_resources["dashed"] = true
			var bonus_speed: int = tok.get_effective_base_speed_ft()
			tok.remaining_speed_ft += bonus_speed
			log_msg = "[color=#5DADE2][%s] 执行 疾走(Dash): 消耗动作，额外获得 +%d ft 移动力 (当前剩余 %d ft)[/color]" % [
				tok.token_name, bonus_speed, tok.remaining_speed_ft
			]
		"disengage":
			if bool(tok.turn_resources.get("action", true)):
				tok.turn_resources["action"] = false
			tok.turn_resources["disengaged"] = true
			log_msg = "[color=#58D68D][%s] 执行 撤离(Disengage): 消耗动作，本回合移动不触发借机攻击[/color]" % [
				tok.token_name
			]
		"dodge":
			if bool(tok.turn_resources.get("action", true)):
				tok.turn_resources["action"] = false
			tok.turn_resources["dodged"] = true
			log_msg = "[color=#F5B041][%s] 执行 回避(Dodge): 消耗动作，本回合针对你的攻击检定具有劣势[/color]" % [
				tok.token_name
			]
		"attack":
			var remaining: int = maxi(0, int(tok.turn_resources.get("attacks_remaining", 1)))
			if remaining > 0:
				tok.turn_resources["attacks_remaining"] = remaining - 1
		"nick":
			tok.turn_resources["nick_used"] = true
		"action", "bonus_action", "reaction":
			tok.turn_resources[resource] = not bool(tok.turn_resources.get(resource, true))

	if bus != null:
		bus.call("notify_turn_resources_changed", tok.instance_id, tok.get_turn_resources_snapshot())
		if not log_msg.is_empty():
			bus.call("dispatch", { "type": "EMIT_COMBAT_LOG", "bbcode": log_msg })


func _update_aoe_preview(target_grid: Vector2i) -> void:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return
	var origin_grid: Vector2i = target_grid
	var caster_tok: VttToken = get_token(selected_token_id)
	if caster_tok == null and not active_combat_token_id.is_empty():
		caster_tok = get_token(active_combat_token_id)
	if caster_tok != null:
		origin_grid = caster_tok.grid_pos

	var shape: String = str(aoe_config.get("shape", "sphere"))
	var size_ft: int = int(aoe_config.get("size_ft", 20))
	_current_aoe_cells.clear()
	# D&D 5r: AoE point of origin cannot be placed on the other side of a solid wall or closed door!
	if caster_tok != null and (bool(blocked_cells.get(target_grid, false)) or not has_line_of_sight(caster_tok.grid_pos, target_grid)):
		grid_overlay.set_aoe_cells(_current_aoe_cells, false)
		return
	var raw_cells: Array = rules.call("get_aoe_cells", shape, origin_grid, target_grid, size_ft, feet_per_tile) as Array
	var blast_origin: Vector2i = origin_grid if (shape == "cone" or shape == "line") else target_grid
	for cell_var: Variant in raw_cells:
		if cell_var is Vector2i:
			var c: Vector2i = cell_var as Vector2i
			if is_in_bounds(c) and not bool(blocked_cells.get(c, false)) and has_line_of_sight(blast_origin, c):
				_current_aoe_cells.append(c)
	grid_overlay.set_aoe_cells(_current_aoe_cells, not _current_aoe_cells.is_empty())


func _trigger_aoe_at_preview() -> void:
	var bus: Node = _get_action_bus()
	if bus == null:
		return
	var caster_name: String = "施法者"
	var caster_tok: VttToken = get_token(selected_token_id)
	if caster_tok == null and not active_combat_token_id.is_empty():
		caster_tok = get_token(active_combat_token_id)
	if caster_tok != null:
		caster_name = caster_tok.token_name

	var cell_set: Dictionary = {}
	for c: Vector2i in _current_aoe_cells:
		cell_set[c] = true

	var target_ids: Array = []
	var targets_data: Array = []
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null or tok.hp <= 0:
			continue
		if cell_set.has(tok.grid_pos):
			target_ids.append(tok.instance_id)
			targets_data.append(tok.to_token_data())

	bus.call("dispatch", {
		"type": "RESOLVE_AOE",
		"caster_name": caster_name,
		"spell_name": str(aoe_config.get("spell_name", "法术")),
		"save_ability": str(aoe_config.get("save_ability", "dex")),
		"save_dc": int(aoe_config.get("save_dc", 13)),
		"damage_formula": str(aoe_config.get("damage_formula", "3d6")),
		"damage_type": str(aoe_config.get("damage_type", "fire")),
		"half_on_save": bool(aoe_config.get("half_on_save", true)),
		"target_ids": target_ids,
		"targets_data": targets_data,
	})
	set_tool_mode("select")


func set_target_token(instance_id: String) -> void:
	set_single_target(instance_id)


func set_single_target(instance_id: String) -> void:
	var clean_id: String = instance_id.strip_edges()
	targeted_token_ids.clear()
	var tok: VttToken = get_token(clean_id)
	if not clean_id.is_empty() and tok != null:
		if view_mode != "player" or tok.visible:
			targeted_token_ids.append(clean_id)
	_emit_targets_changed()


func toggle_target(instance_id: String, multi: bool = false) -> void:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		if not multi:
			clear_targets()
		return
	var tok: VttToken = get_token(clean_id)
	if tok == null or (view_mode == "player" and not tok.visible):
		if not multi:
			clear_targets()
		return
	if multi:
		if targeted_token_ids.has(clean_id):
			targeted_token_ids.erase(clean_id)
		else:
			targeted_token_ids.append(clean_id)
	else:
		if targeted_token_ids.size() == 1 and targeted_token_ids[0] == clean_id:
			targeted_token_ids.clear()
		else:
			targeted_token_ids.clear()
			targeted_token_ids.append(clean_id)
	_emit_targets_changed()


func clear_targets() -> void:
	if targeted_token_ids.is_empty():
		target_token_id = ""
		target_changed.emit({})
		targets_changed.emit([])
		return
	targeted_token_ids.clear()
	_emit_targets_changed()


func get_targeted_token_datas() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in targeted_token_ids:
		var tok: VttToken = get_token(id)
		if tok != null:
			out.append(tok.to_token_data())
	return out


func begin_target_picking(pending_request: Dictionary) -> void:
	start_target_picking(pending_request)


func start_target_picking(pending_request: Dictionary) -> void:
	_pending_target_request = pending_request.duplicate()
	_target_pick_max_targets = maxi(1, int(_pending_target_request.get("max_targets", 1)))
	_target_pick_allow_repeat = bool(_pending_target_request.get("allow_repeat_target", false))
	_target_pick_active = true
	clear_targets()
	if tool_mode != "select":
		set_tool_mode("select")
	var prompt_text: String = str(_pending_target_request.get("prompt_text", "请点击地图上的目标单位（右键或 ESC 取消）"))
	if _target_pick_max_targets > 1:
		var repeat_hint: String = "可重复点击同一目标" if _target_pick_allow_repeat else "不可重复目标"
		prompt_text = "%s（最多 %d，%s；Enter/空格确认）" % [prompt_text, _target_pick_max_targets, repeat_hint]
	target_pick_mode_changed.emit(true, prompt_text)


func cancel_target_picking() -> void:
	if not _target_pick_active:
		return
	var pending_copy: Dictionary = _pending_target_request.duplicate()
	_pending_target_request.clear()
	_target_pick_active = false
	_target_pick_max_targets = 1
	_target_pick_allow_repeat = false
	target_pick_mode_changed.emit(false, "")
	var on_cancelled: Variant = pending_copy.get("on_cancelled", null)
	if on_cancelled is Callable:
		var callback: Callable = on_cancelled as Callable
		if callback.is_valid():
			callback.call()


func is_target_picking() -> bool:
	return _target_pick_active


func get_target_pick_max_targets() -> int:
	return _target_pick_max_targets


func get_target_pick_allow_repeat() -> bool:
	return _target_pick_allow_repeat


func pick_target_token(instance_id: String) -> bool:
	if not _target_pick_active:
		return false
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return false
	if _target_pick_max_targets <= 1:
		return confirm_target_pick(tok.instance_id)

	var clean_id: String = tok.instance_id.strip_edges()
	if _target_pick_allow_repeat:
		if targeted_token_ids.size() < _target_pick_max_targets:
			targeted_token_ids.append(clean_id)
			_emit_targets_changed()
	else:
		if targeted_token_ids.has(clean_id):
			targeted_token_ids.erase(clean_id)
			_emit_targets_changed()
		elif targeted_token_ids.size() < _target_pick_max_targets:
			targeted_token_ids.append(clean_id)
			_emit_targets_changed()

	if targeted_token_ids.size() >= _target_pick_max_targets:
		return confirm_current_target_pick()
	return true


func confirm_current_target_pick() -> bool:
	if not _target_pick_active:
		return false
	if targeted_token_ids.is_empty():
		return false
	var first_id: String = targeted_token_ids[0]
	var tok: VttToken = get_token(first_id)
	if tok == null:
		return false
	var all_targets: Array[Dictionary] = get_targeted_token_datas()
	var pending_copy: Dictionary = _pending_target_request.duplicate()
	_pending_target_request.clear()
	_target_pick_active = false
	_target_pick_max_targets = 1
	_target_pick_allow_repeat = false
	target_pick_mode_changed.emit(false, "")
	var on_target_picked: Variant = pending_copy.get("on_target_picked", null)
	if on_target_picked is Callable:
		var callback: Callable = on_target_picked as Callable
		if callback.is_valid():
			callback.call(tok.to_token_data(), all_targets)
	return true


func confirm_target_pick(instance_id: String) -> bool:
	## Legacy/API confirm: accept this token and finish picking immediately.
	## Interactive map clicks use pick_target_token() to accumulate up to max_targets.
	if not _target_pick_active:
		return false
	var tok: VttToken = get_token(instance_id)
	if tok == null:
		return false
	if _target_pick_max_targets <= 1:
		set_single_target(tok.instance_id)
	else:
		var clean_id: String = tok.instance_id.strip_edges()
		if targeted_token_ids.is_empty():
			targeted_token_ids.append(clean_id)
			_emit_targets_changed()
		elif _target_pick_allow_repeat and targeted_token_ids.size() < _target_pick_max_targets:
			targeted_token_ids.append(clean_id)
			_emit_targets_changed()
		elif not targeted_token_ids.has(clean_id) and targeted_token_ids.size() < _target_pick_max_targets:
			targeted_token_ids.append(clean_id)
			_emit_targets_changed()
	return confirm_current_target_pick()


func _emit_targets_changed() -> void:
	_refresh_target_reticles()
	var target_datas: Array[Dictionary] = get_targeted_token_datas()
	if target_datas.is_empty():
		target_token_id = ""
		target_changed.emit({})
	else:
		target_token_id = str(target_datas[0].get("instance_id", ""))
		target_changed.emit(target_datas[0].duplicate(true))
	targets_changed.emit(target_datas)


func _refresh_target_reticles() -> void:
	var targeted_lookup: Dictionary = {}
	for id: String in targeted_token_ids:
		targeted_lookup[id] = true
	for tok_var: Variant in tokens_by_id.values():
		var tok: VttToken = tok_var as VttToken
		if tok == null:
			continue
		tok.set_targeted(targeted_lookup.has(tok.instance_id))


func _on_token_hp_changed(instance_id: String, new_hp: int, max_hp: int) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok != null:
		tok.update_hp(new_hp, max_hp)
		_update_spell_engine_aura_state(tok)
	refresh_roof_occluders()


func _on_token_temp_hp_changed(instance_id: String, temp_hp: int) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok != null:
		tok.update_temp_hp(temp_hp)


func _on_token_conditions_changed(instance_id: String, conditions: Array, exhaustion_level: int) -> void:
	var tok: VttToken = get_token(instance_id)
	if tok != null:
		tok.update_conditions(conditions, exhaustion_level)
		_update_spell_engine_aura_state(tok)


func _on_door_toggled(prop_id: String, is_open: bool) -> void:
	if not doors_by_id.has(prop_id):
		return
	var door_info: Dictionary = doors_by_id[prop_id] as Dictionary
	door_info["is_open"] = is_open
	var grid_pos: Vector2i = door_info.get("grid_pos", Vector2i.ZERO) as Vector2i

	var sprite: Sprite2D = door_info.get("node", null) as Sprite2D
	var registry: Node = _get_asset_registry()
	if sprite != null and registry != null:
		var aid: String = str(door_info.get("open_asset_id", "")) if is_open else str(door_info.get("closed_asset_id", ""))
		if not aid.is_empty():
			sprite.texture = registry.call("get_atlas_texture", aid) as Texture2D

	if is_open:
		blocked_cells.erase(grid_pos)
		sight_blocking_cells.erase(grid_pos)
	else:
		if bool(door_info.get("blocks_move", true)):
			blocked_cells[grid_pos] = true
		if bool(door_info.get("blocks_sight", true)):
			sight_blocking_cells[grid_pos] = true

	if active_v3_doc != null:
		var floor_component: Dictionary = active_v3_doc.get_component_by_id(active_v3_floor_idx, prop_id)
		if not floor_component.is_empty() and str(floor_component.get("type", "")) == "door":
			floor_component["is_open"] = is_open
			active_v3_doc.place_component(active_v3_floor_idx, floor_component, false)

	fog_manager.set_door_occluder_active(prop_id, not is_open)
	refresh_visibility()


func _on_view_mode_changed(mode: String) -> void:
	view_mode = mode
	fog_manager.set_view_mode(mode)
	refresh_visibility()
	refresh_roof_occluders()


func _on_token_spawned(token_data: Dictionary) -> void:
	var spawn_dict: Dictionary = token_data.duplicate(true)
	if not spawn_dict.has("instance_id") or str(spawn_dict["instance_id"]).is_empty():
		_spawn_counter += 1
		spawn_dict["instance_id"] = "tok_spawn_%d" % _spawn_counter
	_create_token(spawn_dict)
	_refresh_token_floor_visibility()
	refresh_visibility()
	refresh_roof_occluders()


func _on_token_deleted(instance_id: String) -> void:
	if not tokens_by_id.has(instance_id):
		return
	var tok: VttToken = tokens_by_id[instance_id] as VttToken
	tokens_by_id.erase(instance_id)
	if selected_token_id == instance_id:
		selected_token_id = ""
	if targeted_token_ids.has(instance_id):
		targeted_token_ids.erase(instance_id)
		_emit_targets_changed()
	if hovered_token_id == instance_id:
		hovered_token_id = ""
	if _dragging_token_id == instance_id:
		_dragging_token_id = ""
	if tok != null:
		tok.queue_free()
	_refresh_token_floor_visibility()
	refresh_visibility()
	refresh_roof_occluders()


func _update_spell_engine_aura_state(tok: VttToken) -> void:
	if tok == null:
		return
	var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
	if spell_engine == null:
		return
	spell_engine.call(
		"update_aura_source_state",
		tok.instance_id,
		tok.grid_pos,
		_is_token_aura_active(tok)
	)


func _is_token_aura_active(tok: VttToken) -> bool:
	if tok.hp <= 0:
		return false
	for cond: String in tok.conditions:
		if AURA_INACTIVE_CONDITIONS.has(cond.strip_edges().to_lower()):
			return false
	return true
