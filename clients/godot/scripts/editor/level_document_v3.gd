class_name LevelDocumentV3
extends RefCounted

const SCHEMA_VERSION: int = 3
const UNDO_LIMIT: int = 50
const DEFAULT_TILE_SIZE_PX: int = 32
const DEFAULT_FEET_PER_TILE: int = 5
const DEFAULT_FLOOR_TERRAIN: String = "stone_floor"
const DEFAULT_WALL_TERRAIN: String = "stone_wall_top"
const ELEVATION_STEP_FT: int = 5
const MIN_ELEVATION_FT: int = -20
const MAX_ELEVATION_FT: int = 40
const COMPONENT_TYPES: Array[String] = [
	"door",
	"window",
	"lever",
	"pressure_plate",
	"trap",
	"chest",
	"brazier",
	"stairs",
	"map_portal",
]
const PREFAB_TYPES: Array[String] = [
	"cottage",
	"market_stall",
	"fountain",
	"oak_tree",
	"street_lamp",
	"brazier",
]

var data: Dictionary = {}
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []


static func create_empty(map_id: String, map_name: String, width: int = 32, height: int = 24) -> LevelDocumentV3:
	var doc: LevelDocumentV3 = LevelDocumentV3.new()
	var clean_w: int = maxi(width, 1)
	var clean_h: int = maxi(height, 1)
	doc.data = {
		"schema_version": SCHEMA_VERSION,
		"map_id": map_id.strip_edges(),
		"name": map_name.strip_edges(),
		"tile_size_px": DEFAULT_TILE_SIZE_PX,
		"feet_per_tile": DEFAULT_FEET_PER_TILE,
		"grid_size": [clean_w, clean_h],
		"default_floor": 0,
		"floors": [doc._create_floor_dict(0, "Floor 1", 0)],
	}
	return doc


static func create_demo_market_town() -> LevelDocumentV3:
	var doc: LevelDocumentV3 = LevelDocumentV3.create_empty("demo_market_town", "示例集市小镇", 40, 28)
	doc.paint_rect(0, Rect2i(0, 0, 40, 28), "grass_floor", false)

	for y: int in range(5, 23):
		for x: int in range(14, 26):
			var dx: float = float(x - 20)
			var dy: float = float(y - 14)
			if (dx * dx) / 30.0 + (dy * dy) / 22.0 <= 1.0:
				doc.paint_cell(0, Vector2i(x, y), "water_difficult", 1, false)
			elif (dx * dx) / 36.0 + (dy * dy) / 28.0 <= 1.0:
				doc.paint_cell(0, Vector2i(x, y), "mud_difficult", 1, false)

	doc.paint_rect(0, Rect2i(3, 10, 12, 7), "stone_floor", false)
	doc.paint_rect(0, Rect2i(15, 10, 9, 8), "stone_floor", false)
	doc.paint_rect(0, Rect2i(24, 10, 12, 7), "stone_floor", false)
	doc.paint_rect(0, Rect2i(9, 6, 4, 14), "mud_difficult", false)
	doc.paint_rect(0, Rect2i(27, 6, 4, 14), "mud_difficult", false)

	doc.place_prefab(0, {
		"prefab_type": "cottage",
		"grid": Vector2i(4, 4),
		"footprint": Vector2i(4, 3),
		"emits_light": true,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "market_stall",
		"grid": Vector2i(6, 12),
		"footprint": Vector2i(3, 2),
		"emits_light": false,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "market_stall",
		"grid": Vector2i(10, 12),
		"footprint": Vector2i(3, 2),
		"emits_light": false,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "fountain",
		"grid": Vector2i(18, 12),
		"footprint": Vector2i(2, 2),
		"emits_light": false,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "oak_tree",
		"grid": Vector2i(30, 7),
		"footprint": Vector2i(3, 3),
		"emits_light": false,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "street_lamp",
		"grid": Vector2i(16, 9),
		"footprint": Vector2i(1, 1),
		"emits_light": true,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "street_lamp",
		"grid": Vector2i(22, 18),
		"footprint": Vector2i(1, 1),
		"emits_light": true,
	}, false)
	doc.place_prefab(0, {
		"prefab_type": "brazier",
		"grid": Vector2i(28, 14),
		"footprint": Vector2i(1, 1),
		"emits_light": true,
	}, false)
	return doc


static func from_dict(raw: Dictionary) -> LevelDocumentV3:
	var doc: LevelDocumentV3 = LevelDocumentV3.new()
	var schema: int = int(raw.get("schema_version", 1))
	if schema >= SCHEMA_VERSION and typeof(raw.get("floors", [])) == TYPE_ARRAY:
		doc.data = doc._normalize_v3_dict(raw)
	elif raw.has("layers"):
		doc.data = doc._upgrade_v1_dict(raw)
	else:
		doc.data = doc._upgrade_v2_dict(raw)
	return doc


func to_dict() -> Dictionary:
	return data.duplicate(true)


func save_to_file(file_path: String) -> bool:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("LevelDocumentV3: save failed at %s" % file_path)
		return false
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	return true


static func load_from_file(file_path: String) -> LevelDocumentV3:
	if not FileAccess.file_exists(file_path):
		push_error("LevelDocumentV3: file not found at %s" % file_path)
		return null
	var content: String = FileAccess.get_file_as_string(file_path)
	var parsed: Variant = JSON.parse_string(content)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("LevelDocumentV3: invalid JSON at %s" % file_path)
		return null
	return LevelDocumentV3.from_dict(parsed as Dictionary)


func push_undo(label: String) -> void:
	_push_undo_snapshot(label, data.duplicate(true))
	_redo_stack.clear()


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	var entry: Dictionary = _undo_stack.pop_back() as Dictionary
	var current_snapshot: Dictionary = data.duplicate(true)
	_redo_stack.append({
		"label": str(entry.get("label", "")),
		"snapshot": current_snapshot,
	})
	while _redo_stack.size() > UNDO_LIMIT:
		_redo_stack.remove_at(0)
	data = (entry.get("snapshot", {}) as Dictionary).duplicate(true)
	return true


func redo() -> bool:
	if _redo_stack.is_empty():
		return false
	var entry: Dictionary = _redo_stack.pop_back() as Dictionary
	var current_snapshot: Dictionary = data.duplicate(true)
	_push_undo_snapshot(str(entry.get("label", "")), current_snapshot)
	data = (entry.get("snapshot", {}) as Dictionary).duplicate(true)
	return true


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func get_floor_count() -> int:
	var floors: Array = data.get("floors", []) as Array
	return floors.size()


func get_floor_names() -> Array[String]:
	var names: Array[String] = []
	var floors: Array = data.get("floors", []) as Array
	for i: int in range(floors.size()):
		var floor_dict: Dictionary = floors[i] as Dictionary
		names.append(str(floor_dict.get("name", "Floor %d" % (i + 1))))
	return names


func add_floor(floor_name: String, base_elevation_ft: int = 15, record_undo: bool = true) -> int:
	var before: Dictionary = data.duplicate(true)
	var floors: Array = data.get("floors", []) as Array
	var next_idx: int = floors.size()
	var clean_name: String = floor_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Floor %d" % (next_idx + 1)
	var next_base: int = 0
	if next_idx > 0:
		var prev_floor: Dictionary = floors[next_idx - 1] as Dictionary
		next_base = int(prev_floor.get("base_elevation_ft", 0)) + base_elevation_ft
	var floor_dict: Dictionary = _create_floor_dict(next_idx, clean_name, next_base)
	floors.append(floor_dict)
	data["floors"] = floors
	if record_undo:
		_push_undo_snapshot("新增楼层", before)
		_redo_stack.clear()
	return next_idx


func remove_floor(floor_idx: int, record_undo: bool = true) -> bool:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return false
	if floors.size() <= 1:
		return false
	var before: Dictionary = data.duplicate(true)
	floors.remove_at(floor_idx)
	for i: int in range(floors.size()):
		var floor_dict: Dictionary = floors[i] as Dictionary
		floor_dict["floor_index"] = i
		var components: Array = _normalize_components_array(floor_dict.get("components", []))
		var remapped_components: Array = []
		for comp_var: Variant in components:
			if typeof(comp_var) != TYPE_DICTIONARY:
				continue
			var comp: Dictionary = (comp_var as Dictionary).duplicate(true)
			var comp_type: String = str(comp.get("type", ""))
			if comp_type == "stairs":
				var dest_floor: int = int(comp.get("dest_floor", 0))
				if dest_floor > floor_idx:
					comp["dest_floor"] = dest_floor - 1
				elif dest_floor == floor_idx:
					comp["dest_floor"] = i
			elif comp_type == "map_portal":
				var target_floor: int = int(comp.get("target_floor", 0))
				if target_floor > floor_idx:
					comp["target_floor"] = target_floor - 1
				elif target_floor == floor_idx:
					comp["target_floor"] = i
			remapped_components.append(comp)
		floor_dict["components"] = remapped_components
		floors[i] = floor_dict
	data["floors"] = floors
	var default_floor: int = int(data.get("default_floor", 0))
	data["default_floor"] = clampi(default_floor, 0, floors.size() - 1)
	if record_undo:
		_push_undo_snapshot("删除楼层", before)
		_redo_stack.clear()
	return true


func place_prefab(floor_idx: int, prefab: Dictionary, record_undo: bool = true) -> Dictionary:
	if not _is_valid_floor(floor_idx):
		return {}
	var normalized: Dictionary = _normalize_prefab(prefab)
	if normalized.is_empty():
		return {}
	var before: Dictionary = data.duplicate(true)
	var prefabs: Array = _get_floor_prefabs_mut(floor_idx)
	var prefab_id: String = str(normalized.get("id", "")).strip_edges()
	if prefab_id.is_empty():
		prefab_id = _generate_prefab_id(floor_idx, str(normalized.get("prefab_type", "prefab")))
	normalized["id"] = prefab_id
	var grid: Vector2i = _extract_vector2i(normalized.get("grid", [0, 0]))
	var footprint: Vector2i = _extract_vector2i(normalized.get("footprint", [1, 1]))
	if not _is_in_bounds(grid):
		return {}
	if not _is_in_bounds(grid + footprint - Vector2i.ONE):
		return {}
	for i: int in range(prefabs.size() - 1, -1, -1):
		if typeof(prefabs[i]) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = _normalize_prefab(prefabs[i] as Dictionary)
		if str(existing.get("id", "")) == prefab_id:
			prefabs.remove_at(i)
			continue
		if _prefab_intersects(existing, normalized):
			prefabs.remove_at(i)
	prefabs.append(normalized)
	_set_floor_prefabs(floor_idx, prefabs)
	if record_undo:
		_push_undo_snapshot("放置摆件", before)
		_redo_stack.clear()
	return _to_runtime_prefab(normalized)


func remove_prefab_at(floor_idx: int, cell: Vector2i, record_undo: bool = true) -> bool:
	if not _is_valid_floor(floor_idx):
		return false
	var before: Dictionary = data.duplicate(true)
	var prefabs: Array = _get_floor_prefabs_mut(floor_idx)
	var removed: bool = false
	for i: int in range(prefabs.size() - 1, -1, -1):
		if typeof(prefabs[i]) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = _normalize_prefab(prefabs[i] as Dictionary)
		if _prefab_contains_cell(existing, cell):
			prefabs.remove_at(i)
			removed = true
	if removed:
		_set_floor_prefabs(floor_idx, prefabs)
		if record_undo:
			_push_undo_snapshot("移除摆件", before)
			_redo_stack.clear()
	return removed


func get_prefabs(floor_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _is_valid_floor(floor_idx):
		return out
	var prefabs: Array = _get_floor_prefabs_mut(floor_idx)
	for prefab_var: Variant in prefabs:
		if typeof(prefab_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_prefab(prefab_var as Dictionary)
		if normalized.is_empty():
			continue
		out.append(_to_runtime_prefab(normalized))
	return out


func place_component(floor_idx: int, component: Dictionary, record_undo: bool = true) -> Dictionary:
	if not _is_valid_floor(floor_idx):
		return {}
	var normalized: Dictionary = _normalize_component(component)
	if normalized.is_empty():
		return {}
	var before: Dictionary = data.duplicate(true)
	var components: Array = _get_floor_components_mut(floor_idx)
	var comp_id: String = str(normalized.get("id", "")).strip_edges()
	if comp_id.is_empty():
		comp_id = _generate_component_id(floor_idx, str(normalized.get("type", "component")))
	normalized["id"] = comp_id
	var new_cell: Vector2i = _extract_vector2i(normalized.get("cell", [0, 0]))
	if not _is_in_bounds(new_cell):
		return {}
	var new_type: String = str(normalized.get("type", ""))
	var inherited_carved_wall: String = ""
	for i: int in range(components.size() - 1, -1, -1):
		if typeof(components[i]) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = _normalize_component(components[i] as Dictionary)
		if str(existing.get("id", "")) == comp_id:
			inherited_carved_wall = str(existing.get("carved_wall_terrain", ""))
			components.remove_at(i)
			continue
		var existing_cell: Vector2i = _extract_vector2i(existing.get("cell", [0, 0]))
		var existing_type: String = str(existing.get("type", ""))
		# Doors and windows share the same wall-opening slot on a cell
		var same_slot: bool = (existing_type == new_type) or ((new_type == "door" or new_type == "window") and (existing_type == "door" or existing_type == "window"))
		if existing_cell == new_cell and same_slot:
			if inherited_carved_wall.is_empty():
				inherited_carved_wall = str(existing.get("carved_wall_terrain", ""))
			components.remove_at(i)

	# Seamless wall-carving & auto-orientation for doors and windows!
	if new_type == "door" or new_type == "window":
		normalized["wall_orientation"] = _detect_wall_orientation(floor_idx, new_cell)
		var cell_dict: Dictionary = _get_cell_data(floor_idx, new_cell)
		var cur_terrain: String = str(cell_dict.get("terrain", "")).strip_edges().to_lower()
		var match_floor: String = _pick_neighbor_floor_terrain(floor_idx, new_cell)
		if match_floor.contains("wood") or cur_terrain.contains("wood") or cur_terrain.contains("timber"):
			normalized["kit"] = "tavern_timber"
		elif str(normalized.get("kit", "")).is_empty():
			normalized["kit"] = "stone_dungeon"
		if _is_wall_terrain(cur_terrain):
			normalized["carved_wall_terrain"] = cur_terrain
			_set_cell_terrain(floor_idx, new_cell, match_floor)
		elif not inherited_carved_wall.is_empty():
			normalized["carved_wall_terrain"] = inherited_carved_wall
		# For 2-tile Double Door, also carve the adjacent wall cell seamlessly!
		if new_type == "door" and str(normalized.get("variant", "single")) == "double":
			var second_cell: Vector2i = new_cell + (Vector2i(0, 1) if str(normalized["wall_orientation"]) == "vertical" else Vector2i(1, 0))
			if _is_in_bounds(second_cell):
				var cur_t2: String = str(_get_cell_data(floor_idx, second_cell).get("terrain", "")).strip_edges().to_lower()
				if _is_wall_terrain(cur_t2):
					normalized["carved_wall_terrain_2"] = cur_t2
					_set_cell_terrain(floor_idx, second_cell, match_floor)

	components.append(normalized)
	_set_floor_components(floor_idx, components)
	if record_undo:
		_push_undo_snapshot("放置组件", before)
		_redo_stack.clear()
	return _to_runtime_component(normalized)


func _detect_wall_orientation(floor_idx: int, cell: Vector2i) -> String:
	var left_w: bool = _is_wall_terrain(str(_get_cell_data(floor_idx, cell + Vector2i(-1, 0)).get("terrain", "")))
	var right_w: bool = _is_wall_terrain(str(_get_cell_data(floor_idx, cell + Vector2i(1, 0)).get("terrain", "")))
	var up_w: bool = _is_wall_terrain(str(_get_cell_data(floor_idx, cell + Vector2i(0, -1)).get("terrain", "")))
	var down_w: bool = _is_wall_terrain(str(_get_cell_data(floor_idx, cell + Vector2i(0, 1)).get("terrain", "")))
	var horiz_score: int = int(left_w) + int(right_w)
	var vert_score: int = int(up_w) + int(down_w)
	return "vertical" if vert_score > horiz_score else "horizontal"


func _pick_neighbor_floor_terrain(floor_idx: int, cell: Vector2i) -> String:
	var dirs: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	for d: Vector2i in dirs:
		var nb: Vector2i = cell + d
		if not _is_in_bounds(nb):
			continue
		var t: String = str(_get_cell_data(floor_idx, nb).get("terrain", "")).strip_edges().to_lower()
		if not t.is_empty() and not _is_wall_terrain(t):
			return t
	return "stone_floor"


func remove_component_at(floor_idx: int, cell: Vector2i, record_undo: bool = true) -> bool:
	if not _is_valid_floor(floor_idx):
		return false
	var before: Dictionary = data.duplicate(true)
	var components: Array = _get_floor_components_mut(floor_idx)
	var removed: bool = false
	for i: int in range(components.size() - 1, -1, -1):
		if typeof(components[i]) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = _normalize_component(components[i] as Dictionary)
		if _extract_vector2i(existing.get("cell", [0, 0])) == cell:
			var carved_wall: String = str(existing.get("carved_wall_terrain", "")).strip_edges().to_lower()
			if not carved_wall.is_empty():
				_set_cell_terrain(floor_idx, cell, carved_wall)
			components.remove_at(i)
			removed = true
	if removed:
		_set_floor_components(floor_idx, components)
		if record_undo:
			_push_undo_snapshot("移除组件", before)
			_redo_stack.clear()
	return removed


func get_components(floor_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _is_valid_floor(floor_idx):
		return out
	var components: Array = _get_floor_components_mut(floor_idx)
	for comp_var: Variant in components:
		if typeof(comp_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_component(comp_var as Dictionary)
		if normalized.is_empty():
			continue
		out.append(_to_runtime_component(normalized))
	return out


func get_component_by_id(floor_idx: int, comp_id: String) -> Dictionary:
	if not _is_valid_floor(floor_idx):
		return {}
	var clean_id: String = comp_id.strip_edges()
	if clean_id.is_empty():
		return {}
	var components: Array = _get_floor_components_mut(floor_idx)
	for comp_var: Variant in components:
		if typeof(comp_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_component(comp_var as Dictionary)
		if str(normalized.get("id", "")) == clean_id:
			return _to_runtime_component(normalized)
	return {}


func get_component_at(floor_idx: int, cell: Vector2i) -> Dictionary:
	if not _is_valid_floor(floor_idx):
		return {}
	var components: Array = _get_floor_components_mut(floor_idx)
	for comp_var: Variant in components:
		if typeof(comp_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_component(comp_var as Dictionary)
		if _extract_vector2i(normalized.get("cell", [0, 0])) == cell:
			return _to_runtime_component(normalized)
	return {}


func wire_trigger_to_target(floor_idx: int, trigger_id: String, target_id: String, record_undo: bool = true) -> bool:
	if not _is_valid_floor(floor_idx):
		return false
	var clean_trigger: String = trigger_id.strip_edges()
	var clean_target: String = target_id.strip_edges()
	if clean_trigger.is_empty() or clean_target.is_empty():
		return false
	var before: Dictionary = data.duplicate(true)
	var components: Array = _get_floor_components_mut(floor_idx)
	var trigger_index: int = -1
	var trigger_comp: Dictionary = {}
	var target_found: bool = false
	for i: int in range(components.size()):
		if typeof(components[i]) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_component(components[i] as Dictionary)
		var comp_id: String = str(normalized.get("id", ""))
		if comp_id == clean_trigger:
			trigger_index = i
			trigger_comp = normalized
		elif comp_id == clean_target:
			target_found = true
	if trigger_index == -1 or not target_found:
		return false
	var trigger_type: String = str(trigger_comp.get("type", ""))
	if trigger_type != "lever" and trigger_type != "pressure_plate":
		return false
	var targets: Array[String] = _extract_string_array(trigger_comp.get("targets", []))
	if targets.has(clean_target):
		return true
	targets.append(clean_target)
	trigger_comp["targets"] = targets
	components[trigger_index] = trigger_comp
	_set_floor_components(floor_idx, components)
	if record_undo:
		_push_undo_snapshot("机关连线", before)
		_redo_stack.clear()
	return true


func pair_stairs(
	floor_a: int,
	grid_a: Vector2i,
	floor_b: int,
	grid_b: Vector2i,
	record_undo: bool = true
) -> Dictionary:
	if not _is_valid_floor(floor_a) or not _is_valid_floor(floor_b):
		return {}
	if not _is_in_bounds(grid_a) or not _is_in_bounds(grid_b):
		return {}
	var before: Dictionary = data.duplicate(true)
	var pair_id: String = "stairs_pair_%d" % Time.get_unix_time_from_system()
	var comp_a: Dictionary = place_component(floor_a, {
		"type": "stairs",
		"cell": grid_a,
		"direction": "up",
		"dest_floor": floor_b,
		"dest_grid": grid_b,
		"pair_id": pair_id,
	}, false)
	var comp_b: Dictionary = place_component(floor_b, {
		"type": "stairs",
		"cell": grid_b,
		"direction": "down",
		"dest_floor": floor_a,
		"dest_grid": grid_a,
		"pair_id": pair_id,
	}, false)
	if comp_a.is_empty() or comp_b.is_empty():
		data = before
		return {}
	if record_undo:
		_push_undo_snapshot("配对楼梯", before)
		_redo_stack.clear()
	return {
		"ok": true,
		"stairs_a": comp_a,
		"stairs_b": comp_b,
	}


func paint_cell(
	floor_idx: int,
	cell: Vector2i,
	terrain: String,
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var targets: Array[Vector2i] = _collect_brush_cells(cell, brush_size)
	for target: Vector2i in targets:
		if not _is_in_bounds(target):
			continue
		changed += _set_cell_terrain(floor_idx, target, terrain.strip_edges())
	if changed > 0 and record_undo:
		_push_undo_snapshot("画笔", before)
		_redo_stack.clear()
	return changed


func erase_cell(floor_idx: int, cell: Vector2i, brush_size: int = 1, record_undo: bool = true) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var key: String = _cell_key(target)
		if cells.has(key):
			cells.erase(key)
			changed += 1
	if changed > 0 and record_undo:
		_push_undo_snapshot("橡皮擦", before)
		_redo_stack.clear()
	return changed


func paint_rect(floor_idx: int, rect: Rect2i, terrain: String, record_undo: bool = true) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var norm_rect: Rect2i = rect.abs()
	for y: int in range(norm_rect.position.y, norm_rect.end.y):
		for x: int in range(norm_rect.position.x, norm_rect.end.x):
			var target: Vector2i = Vector2i(x, y)
			if not _is_in_bounds(target):
				continue
			changed += _set_cell_terrain(floor_idx, target, terrain.strip_edges())
	if changed > 0 and record_undo:
		_push_undo_snapshot("矩形填充", before)
		_redo_stack.clear()
	return changed


func paint_room_auto_wall(
	floor_idx: int,
	rect: Rect2i,
	floor_terrain: String = DEFAULT_FLOOR_TERRAIN,
	wall_terrain: String = DEFAULT_WALL_TERRAIN,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var norm_rect: Rect2i = rect.abs()
	if norm_rect.size.x <= 0 or norm_rect.size.y <= 0:
		return 0

	changed += paint_rect(floor_idx, norm_rect, floor_terrain, false)
	var ring_rect: Rect2i = Rect2i(
		norm_rect.position - Vector2i.ONE,
		norm_rect.size + Vector2i(2, 2)
	)
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for y: int in range(ring_rect.position.y, ring_rect.end.y):
		for x: int in range(ring_rect.position.x, ring_rect.end.x):
			var pos: Vector2i = Vector2i(x, y)
			if not _is_in_bounds(pos):
				continue
			if norm_rect.has_point(pos):
				continue
			var key: String = _cell_key(pos)
			if cells.has(key):
				var existing: Dictionary = _normalize_cell_data(cells[key] as Dictionary)
				var terrain_name: String = str(existing.get("terrain", ""))
				if not terrain_name.is_empty() and not _is_wall_terrain(terrain_name):
					continue
				# 保留已有非空格数据，不在已有单元上硬覆盖自动墙。
				continue
			changed += _set_cell_terrain(floor_idx, pos, wall_terrain)

	if changed > 0 and record_undo:
		_push_undo_snapshot("房间刷", before)
		_redo_stack.clear()
	return changed


func flood_fill(floor_idx: int, start: Vector2i, target_terrain: String, record_undo: bool = true) -> int:
	if not _is_valid_floor(floor_idx) or not _is_in_bounds(start):
		return 0
	var source_terrain: String = pick_terrain_at(floor_idx, start)
	var clean_target: String = target_terrain.strip_edges()
	if source_terrain == clean_target:
		return 0

	var before: Dictionary = data.duplicate(true)
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var fill_cells: Array[Vector2i] = []
	var dirs: Array[Vector2i] = [
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
	]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if pick_terrain_at(floor_idx, cur) != source_terrain:
			continue
		fill_cells.append(cur)
		for dir: Vector2i in dirs:
			var nxt: Vector2i = cur + dir
			if not _is_in_bounds(nxt):
				continue
			if visited.has(nxt):
				continue
			visited[nxt] = true
			queue.append(nxt)

	var changed: int = 0
	for fill_cell: Vector2i in fill_cells:
		changed += _set_cell_terrain(floor_idx, fill_cell, clean_target)

	if changed > 0 and record_undo:
		_push_undo_snapshot("油漆桶", before)
		_redo_stack.clear()
	return changed


func scatter_decal(
	floor_idx: int,
	cells: Array[Vector2i],
	decal_id: String,
	density: float = 0.35,
	seed_val: int = 0,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx) or cells.is_empty():
		return 0
	var before: Dictionary = data.duplicate(true)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val == 0:
		rng.randomize()
	else:
		rng.seed = seed_val
	var clean_density: float = clampf(density, 0.0, 1.0)
	var clean_decal_id: String = decal_id.strip_edges()
	var changed: int = 0
	var dedupe: Dictionary = {}
	for cell: Vector2i in cells:
		dedupe[cell] = true
	for cell_var: Variant in dedupe.keys():
		var cell_pos: Vector2i = cell_var as Vector2i
		if not _is_in_bounds(cell_pos):
			continue
		if rng.randf() > clean_density:
			continue
		var cell_data: Dictionary = _get_cell_data(floor_idx, cell_pos)
		var terrain_name: String = str(cell_data.get("terrain", ""))
		if terrain_name.is_empty() or _is_wall_terrain(terrain_name):
			continue
		var prev_decal: String = str(cell_data.get("decal", ""))
		if prev_decal == clean_decal_id:
			continue
		cell_data["decal"] = clean_decal_id
		_set_cell_data(floor_idx, cell_pos, cell_data)
		changed += 1

	if changed > 0 and record_undo:
		_push_undo_snapshot("散布贴花", before)
		_redo_stack.clear()
	return changed


func paint_terrain_flags(
	floor_idx: int,
	cell: Vector2i,
	difficult: bool,
	hazard: String = "",
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var clean_hazard: String = hazard.strip_edges()
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var current: Dictionary = _get_cell_data(floor_idx, target)
		var prev_difficult: bool = bool(current.get("difficult", false))
		var prev_hazard: String = str(current.get("hazard", ""))
		if prev_difficult == difficult and prev_hazard == clean_hazard:
			continue
		current["difficult"] = difficult
		current["hazard"] = clean_hazard
		_set_cell_data(floor_idx, target, current)
		changed += 1

	if changed > 0 and record_undo:
		_push_undo_snapshot("地形标签", before)
		_redo_stack.clear()
	return changed


func set_cell_elevation(
	floor_idx: int,
	cell: Vector2i,
	elevation_ft: int,
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var snapped_elevation: int = _snap_elevation_ft(elevation_ft)
	var changed: int = 0
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var current: Dictionary = _get_cell_data(floor_idx, target)
		var previous: int = int(current.get("elevation_ft", 0))
		if previous == snapped_elevation:
			continue
		current["elevation_ft"] = snapped_elevation
		_set_cell_data(floor_idx, target, current)
		changed += 1
	if changed > 0 and record_undo:
		_push_undo_snapshot("高度设置", before)
		_redo_stack.clear()
	return changed


func adjust_cell_elevation(
	floor_idx: int,
	cell: Vector2i,
	delta_ft: int,
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var current: Dictionary = _get_cell_data(floor_idx, target)
		var prev_elevation: int = int(current.get("elevation_ft", 0))
		var next_elevation: int = _snap_elevation_ft(prev_elevation + delta_ft)
		if prev_elevation == next_elevation:
			continue
		current["elevation_ft"] = next_elevation
		_set_cell_data(floor_idx, target, current)
		changed += 1
	if changed > 0 and record_undo:
		_push_undo_snapshot("高度调整", before)
		_redo_stack.clear()
	return changed


func get_cell_elevation(floor_idx: int, cell: Vector2i) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	if not _is_in_bounds(cell):
		return 0
	var current: Dictionary = _get_cell_data(floor_idx, cell)
	return int(current.get("elevation_ft", 0))


func get_cliff_edges(floor_idx: int) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	if not _is_valid_floor(floor_idx):
		return edges
	var grid_size: Vector2i = get_grid_size()
	for y: int in range(grid_size.y - 1):
		for x: int in range(grid_size.x):
			var north_cell: Vector2i = Vector2i(x, y)
			var south_cell: Vector2i = Vector2i(x, y + 1)
			var north_elev: int = get_cell_elevation(floor_idx, north_cell)
			var south_elev: int = get_cell_elevation(floor_idx, south_cell)
			if north_elev <= south_elev:
				continue
			edges.append({
				"cell": north_cell,
				"south_cell": south_cell,
				"drop_ft": north_elev - south_elev,
			})
	return edges


func get_elevation_map(floor_idx: int) -> Dictionary:
	var out: Dictionary = {}
	if not _is_valid_floor(floor_idx):
		return out
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for key_var: Variant in cells.keys():
		var key: String = str(key_var)
		if typeof(cells[key_var]) != TYPE_DICTIONARY:
			continue
		var cell_data: Dictionary = _normalize_cell_data(cells[key_var] as Dictionary)
		var elevation_ft: int = int(cell_data.get("elevation_ft", 0))
		if elevation_ft == 0:
			continue
		out[_parse_cell_key(key)] = elevation_ft
	return out


func paint_occluder_cell(
	floor_idx: int,
	cell: Vector2i,
	group_id: String,
	tile_id: String = "slate_roof",
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var clean_group_id: String = group_id.strip_edges()
	if clean_group_id.is_empty():
		return 0
	var clean_tile_id: String = tile_id.strip_edges()
	if clean_tile_id.is_empty():
		clean_tile_id = "slate_roof"
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var occluders: Dictionary = _get_floor_occluders_mut(floor_idx)
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var key: String = _cell_key(target)
		var existing: Dictionary = {}
		if occluders.has(key) and typeof(occluders[key]) == TYPE_DICTIONARY:
			existing = _normalize_occluder_entry(occluders[key] as Dictionary)
		var prev_group: String = str(existing.get("group_id", ""))
		var prev_tile: String = str(existing.get("tile_id", "slate_roof"))
		if prev_group == clean_group_id and prev_tile == clean_tile_id:
			continue
		occluders[key] = {
			"group_id": clean_group_id,
			"tile_id": clean_tile_id,
		}
		changed += 1
	if changed > 0 and record_undo:
		_push_undo_snapshot("屋顶遮挡绘制", before)
		_redo_stack.clear()
	return changed


func erase_occluder_cell(
	floor_idx: int,
	cell: Vector2i,
	brush_size: int = 1,
	record_undo: bool = true
) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	var before: Dictionary = data.duplicate(true)
	var changed: int = 0
	var occluders: Dictionary = _get_floor_occluders_mut(floor_idx)
	for target: Vector2i in _collect_brush_cells(cell, brush_size):
		if not _is_in_bounds(target):
			continue
		var key: String = _cell_key(target)
		if not occluders.has(key):
			continue
		occluders.erase(key)
		changed += 1
	if changed > 0 and record_undo:
		_push_undo_snapshot("屋顶遮挡擦除", before)
		_redo_stack.clear()
	return changed


func get_occluder_groups_at(floor_idx: int, cell: Vector2i) -> Array[String]:
	var groups: Array[String] = []
	if not _is_valid_floor(floor_idx) or not _is_in_bounds(cell):
		return groups
	var occluders: Dictionary = _get_floor_occluders_mut(floor_idx)
	var key: String = _cell_key(cell)
	if not occluders.has(key) or typeof(occluders[key]) != TYPE_DICTIONARY:
		return groups
	var entry: Dictionary = _normalize_occluder_entry(occluders[key] as Dictionary)
	var group_id: String = str(entry.get("group_id", ""))
	if not group_id.is_empty():
		groups.append(group_id)
	return groups


func get_occluders(floor_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _is_valid_floor(floor_idx):
		return out
	var occluders: Dictionary = _get_floor_occluders_mut(floor_idx)
	for key_var: Variant in occluders.keys():
		var key: String = str(key_var)
		if typeof(occluders[key_var]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = _normalize_occluder_entry(occluders[key_var] as Dictionary)
		var group_id: String = str(entry.get("group_id", ""))
		if group_id.is_empty():
			continue
		var tile_id: String = str(entry.get("tile_id", "slate_roof"))
		out.append({
			"cell": _parse_cell_key(key),
			"group_id": group_id,
			"tile_id": tile_id,
		})
	return out


func pick_terrain_at(floor_idx: int, cell: Vector2i) -> String:
	if not _is_valid_floor(floor_idx):
		return ""
	var key: String = _cell_key(cell)
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	if not cells.has(key) or typeof(cells[key]) != TYPE_DICTIONARY:
		return ""
	var cell_data: Dictionary = _normalize_cell_data(cells[key] as Dictionary)
	return str(cell_data.get("terrain", ""))


func compute_wall_bitmask(floor_idx: int, cell: Vector2i) -> int:
	if not _is_valid_floor(floor_idx):
		return 0
	if not _is_wall_terrain(pick_terrain_at(floor_idx, cell)):
		return 0
	var mask: int = 0
	if _is_wall_terrain(pick_terrain_at(floor_idx, cell + Vector2i(0, -1))):
		mask |= 1
	if _is_wall_terrain(pick_terrain_at(floor_idx, cell + Vector2i(1, 0))):
		mask |= 2
	if _is_wall_terrain(pick_terrain_at(floor_idx, cell + Vector2i(0, 1))):
		mask |= 4
	if _is_wall_terrain(pick_terrain_at(floor_idx, cell + Vector2i(-1, 0))):
		mask |= 8
	return mask


func get_blocked_cells(floor_idx: int) -> Dictionary:
	var blocked: Dictionary = {}
	if not _is_valid_floor(floor_idx):
		return blocked
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for key_var: Variant in cells.keys():
		var key: String = str(key_var)
		var cell_data: Dictionary = _normalize_cell_data(cells[key] as Dictionary)
		if _is_wall_terrain(str(cell_data.get("terrain", ""))):
			blocked[_parse_cell_key(key)] = true
	return blocked


func get_difficult_cells(floor_idx: int) -> Dictionary:
	var difficult_cells: Dictionary = {}
	if not _is_valid_floor(floor_idx):
		return difficult_cells
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for key_var: Variant in cells.keys():
		var key: String = str(key_var)
		var cell_data: Dictionary = _normalize_cell_data(cells[key] as Dictionary)
		var difficult_flag: bool = bool(cell_data.get("difficult", false))
		var terrain_name: String = str(cell_data.get("terrain", ""))
		if difficult_flag or terrain_name.contains("_difficult"):
			difficult_cells[_parse_cell_key(key)] = true
	return difficult_cells


func get_hazard_cells(floor_idx: int) -> Dictionary:
	var hazard_cells: Dictionary = {}
	if not _is_valid_floor(floor_idx):
		return hazard_cells
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	for key_var: Variant in cells.keys():
		var key: String = str(key_var)
		var cell_data: Dictionary = _normalize_cell_data(cells[key] as Dictionary)
		var hazard_name: String = str(cell_data.get("hazard", ""))
		var terrain_name: String = str(cell_data.get("terrain", ""))
		if hazard_name.is_empty() and terrain_name.contains("_hazard"):
			hazard_name = terrain_name
		if not hazard_name.is_empty():
			hazard_cells[_parse_cell_key(key)] = hazard_name
	return hazard_cells


func get_grid_size() -> Vector2i:
	var grid_arr: Array = data.get("grid_size", [32, 24]) as Array
	if grid_arr.size() >= 2:
		return Vector2i(maxi(int(grid_arr[0]), 1), maxi(int(grid_arr[1]), 1))
	return Vector2i(32, 24)


func get_floor_cells(floor_idx: int) -> Dictionary:
	if not _is_valid_floor(floor_idx):
		return {}
	return (_get_floor_cells_mut(floor_idx)).duplicate(true)


func _push_undo_snapshot(label: String, snapshot: Dictionary) -> void:
	_undo_stack.append({
		"label": label.strip_edges(),
		"snapshot": snapshot.duplicate(true),
	})
	while _undo_stack.size() > UNDO_LIMIT:
		_undo_stack.remove_at(0)


func _is_valid_floor(floor_idx: int) -> bool:
	var floors: Array = data.get("floors", []) as Array
	return floor_idx >= 0 and floor_idx < floors.size()


func _create_floor_dict(floor_index: int, floor_name: String, elevation_ft: int) -> Dictionary:
	return {
		"floor_index": floor_index,
		"name": floor_name,
		"base_elevation_ft": elevation_ft,
		"cells": {},
		"occluders": {},
		"prefabs": [],
		"components": [],
	}


func _normalize_v3_dict(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"map_id": str(raw.get("map_id", "untitled_map")),
		"name": str(raw.get("name", "未命名地图")),
		"tile_size_px": maxi(int(raw.get("tile_size_px", DEFAULT_TILE_SIZE_PX)), 1),
		"feet_per_tile": maxi(int(raw.get("feet_per_tile", DEFAULT_FEET_PER_TILE)), 1),
		"default_floor": maxi(int(raw.get("default_floor", 0)), 0),
	}
	var size_arr: Array = raw.get("grid_size", []) as Array
	var width: int = int(raw.get("width_tiles", 32))
	var height: int = int(raw.get("height_tiles", 24))
	if size_arr.size() >= 2:
		width = int(size_arr[0])
		height = int(size_arr[1])
	out["grid_size"] = [maxi(width, 1), maxi(height, 1)]

	var floors_out: Array[Dictionary] = []
	var floors_raw: Array = raw.get("floors", []) as Array
	for i: int in range(floors_raw.size()):
		if typeof(floors_raw[i]) != TYPE_DICTIONARY:
			continue
		var floor_raw: Dictionary = floors_raw[i] as Dictionary
		var floor_dict: Dictionary = _create_floor_dict(
			int(floor_raw.get("floor_index", i)),
			str(floor_raw.get("name", "Floor %d" % (i + 1))),
			int(floor_raw.get("base_elevation_ft", 0))
		)
		floor_dict["cells"] = _normalize_cells_dict(floor_raw.get("cells", {}) as Dictionary)
		floor_dict["occluders"] = _normalize_occluders_dict(floor_raw.get("occluders", {}))
		floor_dict["prefabs"] = _normalize_prefabs_array(floor_raw.get("prefabs", []))
		floor_dict["components"] = _normalize_components_array(floor_raw.get("components", []))
		floors_out.append(floor_dict)
	if floors_out.is_empty():
		floors_out.append(_create_floor_dict(0, "Floor 1", 0))
	out["floors"] = floors_out
	return out


func _upgrade_v1_dict(raw: Dictionary) -> Dictionary:
	var width: int = maxi(int(raw.get("width_tiles", 32)), 1)
	var height: int = maxi(int(raw.get("height_tiles", 24)), 1)
	var out: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"map_id": str(raw.get("map_id", "legacy_map")),
		"name": str(raw.get("name", "旧版地图")),
		"tile_size_px": maxi(int(raw.get("tile_size_px", DEFAULT_TILE_SIZE_PX)), 1),
		"feet_per_tile": maxi(int(raw.get("feet_per_tile", DEFAULT_FEET_PER_TILE)), 1),
		"grid_size": [width, height],
		"default_floor": 0,
		"floors": [],
	}
	var floor0: Dictionary = _create_floor_dict(0, "Floor 1", 0)
	var cells: Dictionary = floor0["cells"] as Dictionary
	var layers: Dictionary = raw.get("layers", {}) as Dictionary
	var ground_entries: Array = layers.get("ground", []) as Array
	var wall_entries: Array = layers.get("walls", []) as Array
	var prop_entries: Array = layers.get("props", []) as Array

	for entry_var: Variant in ground_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var pos: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		if not _is_in_bounds_for_size(pos, Vector2i(width, height)):
			continue
		var terrain_name: String = _terrain_from_legacy_asset(str(entry.get("asset_id", "")), false)
		cells[_cell_key(pos)] = _normalize_cell_data({ "terrain": terrain_name })

	for entry_var: Variant in wall_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var pos: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		if not _is_in_bounds_for_size(pos, Vector2i(width, height)):
			continue
		var wall_name: String = _terrain_from_legacy_asset(str(entry.get("asset_id", "")), true)
		cells[_cell_key(pos)] = _normalize_cell_data({ "terrain": wall_name })

	for entry_var: Variant in prop_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var pos: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		if not _is_in_bounds_for_size(pos, Vector2i(width, height)):
			continue
		var blocks_move: bool = bool(entry.get("blocks_move", false))
		if not blocks_move:
			continue
		var is_open: bool = str(entry.get("state", "closed")).to_lower() == "open"
		if is_open:
			continue
		var existing_cell: Variant = cells.get(_cell_key(pos), {})
		var base_cell: Dictionary = {}
		if typeof(existing_cell) == TYPE_DICTIONARY:
			base_cell = existing_cell as Dictionary
		var cell_data: Dictionary = _normalize_cell_data(base_cell)
		cell_data["terrain"] = DEFAULT_WALL_TERRAIN
		cells[_cell_key(pos)] = cell_data

	floor0["cells"] = cells
	(out["floors"] as Array).append(floor0)
	return out


func _upgrade_v2_dict(raw: Dictionary) -> Dictionary:
	var width: int = 32
	var height: int = 24
	if typeof(raw.get("grid_size", [])) == TYPE_ARRAY:
		var size_arr: Array = raw.get("grid_size", []) as Array
		if size_arr.size() >= 2:
			width = maxi(int(size_arr[0]), 1)
			height = maxi(int(size_arr[1]), 1)
	var out: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"map_id": str(raw.get("map_id", "legacy_v2_map")),
		"name": str(raw.get("name", "旧版地图")),
		"tile_size_px": maxi(int(raw.get("tile_size_px", DEFAULT_TILE_SIZE_PX)), 1),
		"feet_per_tile": maxi(int(raw.get("feet_per_tile", DEFAULT_FEET_PER_TILE)), 1),
		"grid_size": [width, height],
		"default_floor": 0,
		"floors": [],
	}
	var floor0: Dictionary = _create_floor_dict(0, "Floor 1", int(raw.get("base_elevation_ft", 0)))
	var cells: Dictionary = {}
	if typeof(raw.get("cells", {})) == TYPE_DICTIONARY:
		cells = _normalize_cells_dict(raw.get("cells", {}) as Dictionary)
	floor0["cells"] = cells
	(out["floors"] as Array).append(floor0)
	return out


func _normalize_cells_dict(raw_cells: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key_var: Variant in raw_cells.keys():
		var key: String = str(key_var)
		if key.is_empty():
			continue
		if typeof(raw_cells[key_var]) != TYPE_DICTIONARY:
			continue
		out[key] = _normalize_cell_data(raw_cells[key_var] as Dictionary)
	return out


func _normalize_occluders_dict(raw_occluders: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw_occluders) == TYPE_DICTIONARY:
		var raw_dict: Dictionary = raw_occluders as Dictionary
		for key_var: Variant in raw_dict.keys():
			var key: String = str(key_var)
			if key.is_empty():
				continue
			if typeof(raw_dict[key_var]) != TYPE_DICTIONARY:
				continue
			var normalized_entry: Dictionary = _normalize_occluder_entry(raw_dict[key_var] as Dictionary)
			if normalized_entry.is_empty():
				continue
			out[key] = normalized_entry
	elif typeof(raw_occluders) == TYPE_ARRAY:
		for item_var: Variant in raw_occluders as Array:
			if typeof(item_var) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_var as Dictionary
			var grid_pos: Vector2i = Vector2i.ZERO
			if item.has("cell") and item["cell"] is Vector2i:
				grid_pos = item["cell"] as Vector2i
			else:
				grid_pos = Vector2i(int(item.get("x", 0)), int(item.get("y", 0)))
			var entry: Dictionary = _normalize_occluder_entry(item)
			if entry.is_empty():
				continue
			out[_cell_key(grid_pos)] = entry
	return out


func _normalize_occluder_entry(raw_entry: Dictionary) -> Dictionary:
	var group_id: String = str(raw_entry.get("group_id", raw_entry.get("occluder_group_id", ""))).strip_edges()
	if group_id.is_empty():
		return {}
	var tile_id: String = str(raw_entry.get("tile_id", "slate_roof")).strip_edges()
	if tile_id.is_empty():
		tile_id = "slate_roof"
	return {
		"group_id": group_id,
		"tile_id": tile_id,
	}


func _normalize_prefabs_array(raw_prefabs: Variant) -> Array:
	var out: Array = []
	if typeof(raw_prefabs) != TYPE_ARRAY:
		return out
	for prefab_var: Variant in raw_prefabs as Array:
		if typeof(prefab_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_prefab(prefab_var as Dictionary)
		if normalized.is_empty():
			continue
		out.append(normalized)
	return out


func _normalize_prefab(raw: Dictionary) -> Dictionary:
	var prefab_type: String = str(raw.get("prefab_type", raw.get("type", ""))).strip_edges().to_lower()
	if not PREFAB_TYPES.has(prefab_type):
		return {}
	var id_str: String = str(raw.get("id", "")).strip_edges()
	var grid: Vector2i = _extract_vector2i(raw.get("grid", raw.get("cell", [raw.get("x", 0), raw.get("y", 0)])))
	var footprint: Vector2i = _extract_vector2i(raw.get("footprint", _default_prefab_footprint(prefab_type)))
	footprint.x = maxi(footprint.x, 1)
	footprint.y = maxi(footprint.y, 1)
	return {
		"id": id_str,
		"prefab_type": prefab_type,
		"grid": [grid.x, grid.y],
		"footprint": [footprint.x, footprint.y],
		"emits_light": bool(raw.get("emits_light", _default_prefab_emits_light(prefab_type))),
	}


func _to_runtime_prefab(raw_prefab: Dictionary) -> Dictionary:
	var out: Dictionary = raw_prefab.duplicate(true)
	out["grid"] = _extract_vector2i(raw_prefab.get("grid", [0, 0]))
	out["footprint"] = _extract_vector2i(raw_prefab.get("footprint", [1, 1]))
	return out


func _normalize_components_array(raw_components: Variant) -> Array:
	var out: Array = []
	if typeof(raw_components) != TYPE_ARRAY:
		return out
	for comp_var: Variant in raw_components as Array:
		if typeof(comp_var) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = _normalize_component(comp_var as Dictionary)
		if normalized.is_empty():
			continue
		out.append(normalized)
	return out


func _normalize_component(raw: Dictionary) -> Dictionary:
	var comp_type: String = str(raw.get("type", "")).strip_edges().to_lower()
	if not COMPONENT_TYPES.has(comp_type):
		return {}
	var id_str: String = str(raw.get("id", "")).strip_edges()
	var cell: Vector2i = _extract_vector2i(raw.get("cell", raw.get("grid", [raw.get("x", 0), raw.get("y", 0)])))
	var out: Dictionary = {
		"id": id_str,
		"type": comp_type,
		"cell": [cell.x, cell.y],
	}
	match comp_type:
		"door":
			out["is_open"] = bool(raw.get("is_open", false))
			out["locked"] = bool(raw.get("locked", false))
			out["lock_dc"] = maxi(0, int(raw.get("lock_dc", 15)))
			out["secret"] = bool(raw.get("secret", false))
			out["perception_dc"] = maxi(0, int(raw.get("perception_dc", 15)))
			out["variant"] = str(raw.get("variant", "single")).strip_edges().to_lower()
			out["kit"] = str(raw.get("kit", "stone_dungeon")).strip_edges().to_lower()
			out["wall_orientation"] = str(raw.get("wall_orientation", "horizontal")).strip_edges().to_lower()
			var carved_d: String = str(raw.get("carved_wall_terrain", "")).strip_edges().to_lower()
			if not carved_d.is_empty():
				out["carved_wall_terrain"] = carved_d
			var carved_d2: String = str(raw.get("carved_wall_terrain_2", "")).strip_edges().to_lower()
			if not carved_d2.is_empty():
				out["carved_wall_terrain_2"] = carved_d2
		"window":
			out["is_open"] = bool(raw.get("is_open", false))
			out["shuttered"] = bool(raw.get("shuttered", false))
			out["cover"] = str(raw.get("cover", "three_quarters")).strip_edges().to_lower()
			out["variant"] = str(raw.get("variant", "half")).strip_edges().to_lower()
			out["kit"] = str(raw.get("kit", "stone_dungeon")).strip_edges().to_lower()
			out["wall_orientation"] = str(raw.get("wall_orientation", "horizontal")).strip_edges().to_lower()
			var carved_w: String = str(raw.get("carved_wall_terrain", "")).strip_edges().to_lower()
			if not carved_w.is_empty():
				out["carved_wall_terrain"] = carved_w
		"lever":
			out["state"] = bool(raw.get("state", false))
			out["targets"] = _extract_string_array(raw.get("targets", []))
		"pressure_plate":
			out["state"] = bool(raw.get("state", false))
			out["targets"] = _extract_string_array(raw.get("targets", []))
			out["one_shot"] = bool(raw.get("one_shot", false))
		"trap":
			out["armed"] = bool(raw.get("armed", true))
			out["damage_formula"] = str(raw.get("damage_formula", "2d6")).strip_edges()
			out["damage_type"] = str(raw.get("damage_type", "piercing")).strip_edges().to_lower()
			out["save_ability"] = str(raw.get("save_ability", "dex")).strip_edges().to_lower()
			out["save_dc"] = maxi(0, int(raw.get("save_dc", 13)))
			out["detect_dc"] = maxi(0, int(raw.get("detect_dc", 12)))
		"chest":
			out["is_open"] = bool(raw.get("is_open", false))
			out["locked"] = bool(raw.get("locked", false))
			out["loot"] = _extract_string_array(raw.get("loot", []))
		"brazier":
			out["lit"] = bool(raw.get("lit", true))
			out["bright_radius_ft"] = maxi(0, int(raw.get("bright_radius_ft", 20)))
			out["dim_radius_ft"] = maxi(0, int(raw.get("dim_radius_ft", 40)))
		"stairs":
			var direction: String = str(raw.get("direction", "up")).strip_edges().to_lower()
			if direction != "up" and direction != "down":
				direction = "up"
			out["direction"] = direction
			out["dest_floor"] = maxi(0, int(raw.get("dest_floor", 0)))
			var dest_grid: Vector2i = _extract_vector2i(raw.get("dest_grid", [cell.x, cell.y]))
			out["dest_grid"] = [dest_grid.x, dest_grid.y]
			out["pair_id"] = str(raw.get("pair_id", "")).strip_edges()
		"map_portal":
			out["target_map"] = str(raw.get("target_map", "")).strip_edges()
			out["target_floor"] = maxi(0, int(raw.get("target_floor", 0)))
			var target_grid: Vector2i = _extract_vector2i(raw.get("target_grid", [cell.x, cell.y]))
			out["target_grid"] = [target_grid.x, target_grid.y]
			out["bring_party"] = bool(raw.get("bring_party", true))
			out["transition_fx"] = str(raw.get("transition_fx", "fade")).strip_edges().to_lower()
	return out


func _to_runtime_component(raw_component: Dictionary) -> Dictionary:
	var out: Dictionary = raw_component.duplicate(true)
	out["cell"] = _extract_vector2i(raw_component.get("cell", [0, 0]))
	var comp_type: String = str(raw_component.get("type", ""))
	if comp_type == "stairs":
		out["dest_grid"] = _extract_vector2i(raw_component.get("dest_grid", [0, 0]))
	elif comp_type == "map_portal":
		out["target_grid"] = _extract_vector2i(raw_component.get("target_grid", [0, 0]))
	return out


func _extract_vector2i(raw_value: Variant) -> Vector2i:
	if raw_value is Vector2i:
		return raw_value as Vector2i
	if typeof(raw_value) == TYPE_ARRAY:
		var arr: Array = raw_value as Array
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw_value) == TYPE_DICTIONARY:
		var d: Dictionary = raw_value as Dictionary
		return Vector2i(int(d.get("x", 0)), int(d.get("y", 0)))
	return Vector2i.ZERO


func _extract_string_array(raw_value: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw_value) != TYPE_ARRAY:
		return out
	for item: Variant in raw_value as Array:
		var clean: String = str(item).strip_edges()
		if clean.is_empty():
			continue
		out.append(clean)
	return out


func _normalize_cell_data(cell_data: Dictionary) -> Dictionary:
	return {
		"terrain": str(cell_data.get("terrain", "")).strip_edges(),
		"elevation_ft": int(cell_data.get("elevation_ft", 0)),
		"difficult": bool(cell_data.get("difficult", false)),
		"hazard": str(cell_data.get("hazard", "")).strip_edges(),
		"decal": str(cell_data.get("decal", "")).strip_edges(),
	}


func _terrain_from_legacy_asset(asset_id: String, is_wall: bool) -> String:
	var aid: String = asset_id.strip_edges().to_lower()
	if is_wall:
		if aid.contains("cliff"):
			return "cliff_face"
		return DEFAULT_WALL_TERRAIN
	if aid.contains("moss"):
		return "moss_floor"
	if aid.contains("wood"):
		return "wood_floor"
	if aid.contains("grass"):
		return "grass_floor"
	if aid.contains("water"):
		return "water_difficult"
	if aid.contains("mud"):
		return "mud_difficult"
	if aid.contains("lava"):
		return "lava_hazard"
	if aid.contains("snow"):
		return "snow_difficult"
	return DEFAULT_FLOOR_TERRAIN


func _collect_brush_cells(center: Vector2i, brush_size: int) -> Array[Vector2i]:
	var size: int = clampi(brush_size, 1, 3)
	var out: Array[Vector2i] = []
	var start_offset: int = int(floorf(float(size - 1) * 0.5))
	for y: int in range(size):
		for x: int in range(size):
			out.append(center + Vector2i(x - start_offset, y - start_offset))
	return out


func _set_cell_terrain(floor_idx: int, cell: Vector2i, terrain: String) -> int:
	var current: Dictionary = _get_cell_data(floor_idx, cell)
	var previous: String = str(current.get("terrain", ""))
	if previous == terrain:
		return 0
	current["terrain"] = terrain
	_set_cell_data(floor_idx, cell, current)
	return 1


func _get_cell_data(floor_idx: int, cell: Vector2i) -> Dictionary:
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	var key: String = _cell_key(cell)
	if not cells.has(key) or typeof(cells[key]) != TYPE_DICTIONARY:
		return _normalize_cell_data({})
	return _normalize_cell_data(cells[key] as Dictionary)


func _set_cell_data(floor_idx: int, cell: Vector2i, cell_data: Dictionary) -> void:
	var cells: Dictionary = _get_floor_cells_mut(floor_idx)
	var key: String = _cell_key(cell)
	var normalized: Dictionary = _normalize_cell_data(cell_data)
	if _is_cell_empty(normalized):
		cells.erase(key)
	else:
		cells[key] = normalized


func _get_floor_occluders_mut(floor_idx: int) -> Dictionary:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return {}
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	if not floor_dict.has("occluders"):
		floor_dict["occluders"] = {}
	elif typeof(floor_dict["occluders"]) != TYPE_DICTIONARY:
		floor_dict["occluders"] = _normalize_occluders_dict(floor_dict["occluders"])
	floors[floor_idx] = floor_dict
	return floor_dict["occluders"] as Dictionary


func _get_floor_prefabs_mut(floor_idx: int) -> Array:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return []
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	if not floor_dict.has("prefabs"):
		floor_dict["prefabs"] = []
	elif typeof(floor_dict["prefabs"]) != TYPE_ARRAY:
		floor_dict["prefabs"] = _normalize_prefabs_array(floor_dict["prefabs"])
	floors[floor_idx] = floor_dict
	return floor_dict["prefabs"] as Array


func _set_floor_prefabs(floor_idx: int, prefabs: Array) -> void:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return
	var normalized: Array = _normalize_prefabs_array(prefabs)
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	floor_dict["prefabs"] = normalized
	floors[floor_idx] = floor_dict


func _get_floor_components_mut(floor_idx: int) -> Array:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return []
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	if not floor_dict.has("components"):
		floor_dict["components"] = []
	elif typeof(floor_dict["components"]) != TYPE_ARRAY:
		floor_dict["components"] = _normalize_components_array(floor_dict["components"])
	floors[floor_idx] = floor_dict
	return floor_dict["components"] as Array


func _generate_prefab_id(floor_idx: int, prefab_type: String) -> String:
	var clean_type: String = prefab_type.strip_edges().to_lower()
	if clean_type.is_empty():
		clean_type = "prefab"
	var seq: int = 1
	var prefabs: Array = _get_floor_prefabs_mut(floor_idx)
	while true:
		var candidate: String = "%s_%d_%d" % [clean_type, floor_idx, seq]
		var exists: bool = false
		for prefab_var: Variant in prefabs:
			if typeof(prefab_var) != TYPE_DICTIONARY:
				continue
			var prefab_id: String = str((prefab_var as Dictionary).get("id", ""))
			if prefab_id == candidate:
				exists = true
				break
		if not exists:
			return candidate
		seq += 1
	return "%s_%d_1" % [clean_type, floor_idx]


func _set_floor_components(floor_idx: int, components: Array) -> void:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return
	var normalized: Array = _normalize_components_array(components)
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	floor_dict["components"] = normalized
	floors[floor_idx] = floor_dict


func _generate_component_id(floor_idx: int, comp_type: String) -> String:
	var clean_type: String = comp_type.strip_edges().to_lower()
	if clean_type.is_empty():
		clean_type = "component"
	var seq: int = 1
	var components: Array = _get_floor_components_mut(floor_idx)
	while true:
		var candidate: String = "%s_%d_%d" % [clean_type, floor_idx, seq]
		var exists: bool = false
		for comp_var: Variant in components:
			if typeof(comp_var) != TYPE_DICTIONARY:
				continue
			var comp_id: String = str((comp_var as Dictionary).get("id", ""))
			if comp_id == candidate:
				exists = true
				break
		if not exists:
			return candidate
		seq += 1
	return "%s_%d_1" % [clean_type, floor_idx]


func _default_prefab_footprint(prefab_type: String) -> Vector2i:
	match prefab_type:
		"cottage":
			return Vector2i(4, 3)
		"market_stall":
			return Vector2i(3, 2)
		"fountain":
			return Vector2i(2, 2)
		"oak_tree":
			return Vector2i(3, 3)
		"street_lamp", "brazier":
			return Vector2i(1, 1)
		_:
			return Vector2i(1, 1)


func _default_prefab_emits_light(prefab_type: String) -> bool:
	return prefab_type == "street_lamp" or prefab_type == "brazier" or prefab_type == "cottage"


func _prefab_contains_cell(prefab: Dictionary, cell: Vector2i) -> bool:
	var grid: Vector2i = _extract_vector2i(prefab.get("grid", [0, 0]))
	var footprint: Vector2i = _extract_vector2i(prefab.get("footprint", [1, 1]))
	var area: Rect2i = Rect2i(grid, footprint)
	return area.has_point(cell)


func _prefab_intersects(a: Dictionary, b: Dictionary) -> bool:
	var a_grid: Vector2i = _extract_vector2i(a.get("grid", [0, 0]))
	var a_size: Vector2i = _extract_vector2i(a.get("footprint", [1, 1]))
	var b_grid: Vector2i = _extract_vector2i(b.get("grid", [0, 0]))
	var b_size: Vector2i = _extract_vector2i(b.get("footprint", [1, 1]))
	var a_rect: Rect2i = Rect2i(a_grid, a_size)
	var b_rect: Rect2i = Rect2i(b_grid, b_size)
	return a_rect.intersects(b_rect)


func _snap_elevation_ft(value_ft: int) -> int:
	var stepped: int = int(roundi(float(value_ft) / float(ELEVATION_STEP_FT))) * ELEVATION_STEP_FT
	return clampi(stepped, MIN_ELEVATION_FT, MAX_ELEVATION_FT)


func _is_cell_empty(cell_data: Dictionary) -> bool:
	return str(cell_data.get("terrain", "")).is_empty() \
		and int(cell_data.get("elevation_ft", 0)) == 0 \
		and not bool(cell_data.get("difficult", false)) \
		and str(cell_data.get("hazard", "")).is_empty() \
		and str(cell_data.get("decal", "")).is_empty()


func _is_wall_terrain(terrain_name: String) -> bool:
	var t: String = terrain_name.strip_edges().to_lower()
	return t.contains("wall") or t == "cliff_face"


func _get_floor_cells_mut(floor_idx: int) -> Dictionary:
	var floors: Array = data.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		return {}
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	if not floor_dict.has("cells") or typeof(floor_dict["cells"]) != TYPE_DICTIONARY:
		floor_dict["cells"] = {}
		floors[floor_idx] = floor_dict
	return floor_dict["cells"] as Dictionary


func _is_in_bounds(cell: Vector2i) -> bool:
	return _is_in_bounds_for_size(cell, get_grid_size())


func _is_in_bounds_for_size(cell: Vector2i, grid_size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


func _cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


func _parse_cell_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	if parts.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))
