class_name MapLoader
extends Node

const V2_TILESET_TEXTURE_PATH: String = "res://assets/tilesets/v2_dungeon/v2_tileset_atlas.png"
const V2_TILESET_META_PATH: String = "res://assets/tilesets/v2_dungeon/v2_atlas_meta.json"

var map_data: Dictionary = {}
var tile_size_px: int = 16
var feet_per_tile: int = 5
var width_tiles: int = 0
var height_tiles: int = 0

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


func load_map(
	map_path: String,
	ground_layer: TileMapLayer,
	wall_layer: TileMapLayer,
	props_root: Node2D,
	fog_manager: Node
) -> Dictionary:
	map_data.clear()
	ground_cells.clear()
	blocked_cells.clear()
	sight_blocking_cells.clear()
	difficult_cells.clear()
	hazard_cells.clear()
	doors_by_id.clear()
	doors_by_grid.clear()
	components_by_id.clear()
	components_by_grid.clear()
	trigger_links.clear()

	if not FileAccess.file_exists(map_path):
		push_error("MapLoader: map file not found at %s" % map_path)
		return {}

	var content: String = FileAccess.get_file_as_string(map_path)
	var parsed: Variant = JSON.parse_string(content)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("MapLoader: invalid JSON in %s" % map_path)
		return {}

	map_data = parsed as Dictionary
	tile_size_px = int(map_data.get("tile_size_px", 16))
	feet_per_tile = int(map_data.get("feet_per_tile", 5))
	width_tiles = int(map_data.get("width_tiles", 24))
	height_tiles = int(map_data.get("height_tiles", 16))

	var layers: Dictionary = map_data.get("layers", {}) as Dictionary
	var ground_entries: Array = layers.get("ground", []) as Array
	var wall_entries: Array = layers.get("walls", []) as Array
	var prop_entries: Array = layers.get("props", []) as Array

	var tile_set_result: Dictionary = _build_tile_set(ground_entries, wall_entries)
	var tile_set: TileSet = tile_set_result.get("tile_set", null) as TileSet
	var asset_to_tile: Dictionary = tile_set_result.get("asset_to_tile", {}) as Dictionary

	if ground_layer != null:
		ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ground_layer.tile_set = tile_set
		ground_layer.clear()
	for entry_var: Variant in ground_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var coords: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		ground_cells[coords] = true
		var asset_id: String = str(entry.get("asset_id", ""))
		if ground_layer != null and asset_to_tile.has(asset_id):
			var tile_info: Dictionary = asset_to_tile[asset_id] as Dictionary
			ground_layer.set_cell(
				coords,
				int(tile_info["source_id"]),
				tile_info["atlas_coords"] as Vector2i
			)

	if wall_layer != null:
		wall_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wall_layer.tile_set = tile_set
		wall_layer.clear()
		for entry_var: Variant in wall_entries:
			if typeof(entry_var) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = entry_var as Dictionary
			var coords: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
			var asset_id: String = str(entry.get("asset_id", ""))
			if asset_to_tile.has(asset_id):
				var tile_info: Dictionary = asset_to_tile[asset_id] as Dictionary
				wall_layer.set_cell(
					coords,
					int(tile_info["source_id"]),
					tile_info["atlas_coords"] as Vector2i
				)
			if bool(entry.get("blocks_move", true)):
				blocked_cells[coords] = true
			if bool(entry.get("blocks_sight", true)):
				sight_blocking_cells[coords] = true

	_spawn_props(prop_entries, props_root)

	if fog_manager != null and fog_manager.has_method("setup_map_lighting"):
		fog_manager.call("setup_map_lighting", map_data, tile_size_px, feet_per_tile, doors_by_id)

	return {
		"map_data": map_data,
		"tile_size_px": tile_size_px,
		"feet_per_tile": feet_per_tile,
		"width_tiles": width_tiles,
		"height_tiles": height_tiles,
		"ground_cells": ground_cells,
		"blocked_cells": blocked_cells,
		"sight_blocking_cells": sight_blocking_cells,
		"difficult_cells": difficult_cells,
		"hazard_cells": hazard_cells,
		"doors_by_id": doors_by_id,
		"doors_by_grid": doors_by_grid,
		"components_by_id": components_by_id,
		"components_by_grid": components_by_grid,
		"trigger_links": trigger_links.duplicate(true),
	}


func load_v3_document(doc: LevelDocumentV3, floor_idx: int = 0) -> Dictionary:
	map_data.clear()
	ground_cells.clear()
	blocked_cells.clear()
	sight_blocking_cells.clear()
	difficult_cells.clear()
	hazard_cells.clear()
	doors_by_id.clear()
	doors_by_grid.clear()
	components_by_id.clear()
	components_by_grid.clear()
	trigger_links.clear()

	if doc == null:
		push_error("MapLoader: load_v3_document received null doc")
		return {}

	var map_dict: Dictionary = doc.to_dict()
	map_data = map_dict.duplicate(true)
	tile_size_px = maxi(int(map_dict.get("tile_size_px", 32)), 1)
	feet_per_tile = maxi(int(map_dict.get("feet_per_tile", 5)), 1)
	var grid_size: Vector2i = doc.get_grid_size()
	width_tiles = grid_size.x
	height_tiles = grid_size.y

	var floors: Array = map_dict.get("floors", []) as Array
	if floor_idx < 0 or floor_idx >= floors.size():
		push_error("MapLoader: floor index out of range for v3 document")
		return {}
	var floor_dict: Dictionary = floors[floor_idx] as Dictionary
	var floor_cells: Dictionary = floor_dict.get("cells", {}) as Dictionary

	var render_layers: Dictionary = _get_v3_render_layers()
	var ground_layer: TileMapLayer = render_layers.get("ground", null) as TileMapLayer
	var wall_layer: TileMapLayer = render_layers.get("wall", null) as TileMapLayer
	var decal_layer: TileMapLayer = render_layers.get("decal", null) as TileMapLayer
	var cliff_layer: TileMapLayer = render_layers.get("cliff", null) as TileMapLayer
	var overhead_roof_container: Node2D = render_layers.get("roof_container", null) as Node2D
	var fog_manager: Node = render_layers.get("fog_manager", null) as Node
	var props_layer: Node2D = render_layers.get("props", null) as Node2D

	if props_layer != null:
		for child: Node in props_layer.get_children():
			props_layer.remove_child(child)
			child.queue_free()

	var tile_bundle: Dictionary = _build_v2_tileset_bundle()
	var tile_set: TileSet = tile_bundle.get("tile_set", null) as TileSet
	var terrain_lookup: Dictionary = tile_bundle.get("terrain_lookup", {}) as Dictionary
	var atlas_texture: Texture2D = tile_bundle.get("atlas_texture", null) as Texture2D
	var atlas_tile_size: int = int(tile_bundle.get("tile_size", 32))
	if tile_set == null:
		push_error("MapLoader: failed to build v3 tileset bundle")
		return {}

	for layer: TileMapLayer in [ground_layer, wall_layer, decal_layer, cliff_layer]:
		if layer == null:
			continue
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.tile_set = tile_set
		layer.clear()
	if overhead_roof_container != null:
		for child: Node in overhead_roof_container.get_children():
			overhead_roof_container.remove_child(child)
			child.queue_free()

	for key_var: Variant in floor_cells.keys():
		var key: String = str(key_var)
		if typeof(floor_cells[key_var]) != TYPE_DICTIONARY:
			continue
		var cell_data: Dictionary = floor_cells[key_var] as Dictionary
		var terrain_name: String = str(cell_data.get("terrain", ""))
		var difficult: bool = bool(cell_data.get("difficult", false))
		var hazard: String = str(cell_data.get("hazard", ""))
		var decal: String = str(cell_data.get("decal", ""))
		var grid_pos: Vector2i = _parse_cell_key(key)
		if not _is_in_bounds(grid_pos):
			continue

		if not terrain_name.is_empty():
			if _is_wall_terrain_name(terrain_name):
				var render_wall_name: String = _pick_wall_render_terrain(terrain_name, doc, floor_idx, grid_pos)
				_set_terrain_cell(wall_layer, terrain_lookup, grid_pos, render_wall_name)
				blocked_cells[grid_pos] = true
				sight_blocking_cells[grid_pos] = true
			else:
				_set_terrain_cell(ground_layer, terrain_lookup, grid_pos, terrain_name)
				ground_cells[grid_pos] = true
		if difficult or terrain_name.contains("_difficult"):
			difficult_cells[grid_pos] = true
		if not hazard.is_empty():
			hazard_cells[grid_pos] = hazard
		elif terrain_name.contains("_hazard"):
			hazard_cells[grid_pos] = terrain_name
		if not decal.is_empty():
			_set_terrain_cell(decal_layer, terrain_lookup, grid_pos, decal)

	var cliff_edges: Array[Dictionary] = doc.get_cliff_edges(floor_idx)
	for edge: Dictionary in cliff_edges:
		if not edge.has("south_cell") or not (edge["south_cell"] is Vector2i):
			continue
		var cliff_cell: Vector2i = edge["south_cell"] as Vector2i
		if not _is_in_bounds(cliff_cell):
			continue
		_set_terrain_cell(cliff_layer, terrain_lookup, cliff_cell, "cliff_face")

	var roof_group_layers: Dictionary = {}
	var roof_group_cells: Dictionary = {}
	var occluders: Array[Dictionary] = doc.get_occluders(floor_idx)
	for occ: Dictionary in occluders:
		if not occ.has("cell") or not (occ["cell"] is Vector2i):
			continue
		var cell: Vector2i = occ["cell"] as Vector2i
		if not _is_in_bounds(cell):
			continue
		var group_id: String = str(occ.get("group_id", "")).strip_edges()
		if group_id.is_empty():
			continue
		var tile_id: String = str(occ.get("tile_id", "slate_roof")).strip_edges()
		if tile_id.is_empty() or not terrain_lookup.has(tile_id):
			tile_id = "slate_roof"
		var roof_layer: TileMapLayer = roof_group_layers.get(group_id, null) as TileMapLayer
		if roof_layer == null:
			roof_layer = TileMapLayer.new()
			roof_layer.name = "RoofGroup_%s" % _sanitize_group_id_for_node_name(group_id)
			roof_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			roof_layer.tile_set = tile_set
			roof_layer.modulate = Color(1.0, 1.0, 1.0, 1.0)
			if overhead_roof_container != null:
				overhead_roof_container.add_child(roof_layer)
			roof_group_layers[group_id] = roof_layer
			roof_group_cells[group_id] = {}
		_set_terrain_cell(roof_layer, terrain_lookup, cell, tile_id)
		var group_cells: Dictionary = roof_group_cells.get(group_id, {}) as Dictionary
		group_cells[cell] = true
		roof_group_cells[group_id] = group_cells

	var floor_components: Array[Dictionary] = doc.get_components(floor_idx)
	var spawned_lights: Array[Dictionary] = _spawn_v3_components(
		floor_components,
		props_layer,
		terrain_lookup,
		atlas_texture,
		atlas_tile_size
	)
	for comp: Dictionary in floor_components:
		var comp_type: String = str(comp.get("type", ""))
		if comp_type == "lever" or comp_type == "pressure_plate":
			var source_id: String = str(comp.get("id", ""))
			var source_cell: Vector2i = comp.get("cell", Vector2i.ZERO) as Vector2i
			var targets: Array = comp.get("targets", []) as Array
			for target_var: Variant in targets:
				var target_id: String = str(target_var).strip_edges()
				if target_id.is_empty() or not components_by_id.has(target_id):
					continue
				var target_comp: Dictionary = components_by_id[target_id] as Dictionary
				var target_cell: Vector2i = target_comp.get("cell", Vector2i.ZERO) as Vector2i
				trigger_links.append({
					"trigger_id": source_id,
					"target_id": target_id,
					"from_cell": source_cell,
					"to_cell": target_cell,
				})

	if fog_manager != null and fog_manager.has_method("setup_map_lighting"):
		var light_map: Dictionary = map_data.duplicate(true)
		var lights: Array = []
		if light_map.has("lights") and typeof(light_map["lights"]) == TYPE_ARRAY:
			lights = (light_map["lights"] as Array).duplicate(true)
		for light_entry: Dictionary in spawned_lights:
			lights.append(light_entry)
		light_map["lights"] = lights
		fog_manager.call("setup_map_lighting", light_map, tile_size_px, feet_per_tile, doors_by_id)

	return {
		"map_data": map_data,
		"tile_size_px": tile_size_px,
		"feet_per_tile": feet_per_tile,
		"width_tiles": width_tiles,
		"height_tiles": height_tiles,
		"ground_cells": ground_cells,
		"blocked_cells": blocked_cells,
		"sight_blocking_cells": sight_blocking_cells,
		"difficult_cells": difficult_cells,
		"hazard_cells": hazard_cells,
		"doors_by_id": doors_by_id,
		"doors_by_grid": doors_by_grid,
		"components_by_id": components_by_id,
		"components_by_grid": components_by_grid,
		"trigger_links": trigger_links.duplicate(true),
		"roof_group_layers": roof_group_layers,
		"roof_group_cells": roof_group_cells,
	}


func _get_asset_registry() -> Node:
	return get_node_or_null("/root/AssetRegistry")


func _get_action_bus() -> Node:
	return get_node_or_null("/root/ActionBus")


func _get_v3_render_layers() -> Dictionary:
	var parent_map: Node = get_parent()
	var ground_layer: TileMapLayer = null
	var wall_layer: TileMapLayer = null
	var decal_layer: TileMapLayer = null
	var cliff_layer: TileMapLayer = null
	var overhead_roof_container: Node2D = null
	var props_layer: Node2D = null
	var fog_manager: Node = null
	if parent_map != null:
		ground_layer = parent_map.get_node_or_null("GroundLayer") as TileMapLayer
		wall_layer = parent_map.get_node_or_null("WallLayer") as TileMapLayer
		decal_layer = parent_map.get_node_or_null("DecalLayer") as TileMapLayer
		cliff_layer = parent_map.get_node_or_null("CliffLayer") as TileMapLayer
		overhead_roof_container = parent_map.get_node_or_null("OverheadRoofContainer") as Node2D
		props_layer = parent_map.get_node_or_null("PropsLayer") as Node2D
		fog_manager = parent_map.get_node_or_null("FogManager")
	return {
		"ground": ground_layer,
		"wall": wall_layer,
		"decal": decal_layer,
		"cliff": cliff_layer,
		"roof_container": overhead_roof_container,
		"props": props_layer,
		"fog_manager": fog_manager,
	}


func _build_v2_tileset_bundle() -> Dictionary:
	if not ResourceLoader.exists(V2_TILESET_TEXTURE_PATH):
		push_error("MapLoader: v2 tileset texture missing at %s" % V2_TILESET_TEXTURE_PATH)
		return {}
	if not FileAccess.file_exists(V2_TILESET_META_PATH):
		push_error("MapLoader: v2 atlas meta missing at %s" % V2_TILESET_META_PATH)
		return {}

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(V2_TILESET_META_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("MapLoader: invalid v2 atlas meta JSON")
		return {}
	var meta: Dictionary = parsed as Dictionary
	var tile_size: int = maxi(int(meta.get("tile_size", 32)), 1)
	var tiles_dict: Dictionary = meta.get("tiles", {}) as Dictionary
	var atlas_tex: Texture2D = load(V2_TILESET_TEXTURE_PATH) as Texture2D
	if atlas_tex == null:
		push_error("MapLoader: failed to load v2 atlas texture")
		return {}

	var tile_set: TileSet = TileSet.new()
	tile_set.tile_size = Vector2i(tile_size, tile_size)
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = atlas_tex
	source.texture_region_size = Vector2i(tile_size, tile_size)
	var source_id: int = tile_set.add_source(source)

	var terrain_lookup: Dictionary = {}
	for terrain_var: Variant in tiles_dict.keys():
		var terrain_name: String = str(terrain_var)
		var tile_meta: Dictionary = tiles_dict[terrain_var] as Dictionary
		if typeof(tile_meta.get("atlas_coords", [])) != TYPE_ARRAY:
			continue
		var coords_arr: Array = tile_meta.get("atlas_coords", []) as Array
		if coords_arr.size() < 2:
			continue
		var atlas_coords: Vector2i = Vector2i(int(coords_arr[0]), int(coords_arr[1]))
		if not source.has_tile(atlas_coords):
			source.create_tile(atlas_coords)
		terrain_lookup[terrain_name] = {
			"source_id": source_id,
			"atlas_coords": atlas_coords,
			"is_prop": bool(tile_meta.get("is_prop", false)),
		}

	return {
		"tile_set": tile_set,
		"terrain_lookup": terrain_lookup,
		"atlas_texture": atlas_tex,
		"tile_size": tile_size,
	}


func _set_terrain_cell(layer: TileMapLayer, terrain_lookup: Dictionary, grid_pos: Vector2i, terrain_name: String) -> void:
	if layer == null:
		return
	if not terrain_lookup.has(terrain_name):
		return
	var tile_info: Dictionary = terrain_lookup[terrain_name] as Dictionary
	layer.set_cell(
		grid_pos,
		int(tile_info.get("source_id", -1)),
		tile_info.get("atlas_coords", Vector2i.ZERO) as Vector2i
	)


func _pick_wall_render_terrain(
	wall_terrain: String,
	doc: LevelDocumentV3,
	floor_idx: int,
	grid_pos: Vector2i
) -> String:
	if wall_terrain != "stone_wall_top":
		return wall_terrain
	var mask: int = doc.compute_wall_bitmask(floor_idx, grid_pos)
	var has_south_neighbor: bool = (mask & 4) == 4
	if has_south_neighbor:
		return "stone_wall_top"
	return "stone_wall_front"


func _is_wall_terrain_name(terrain_name: String) -> bool:
	var clean: String = terrain_name.strip_edges().to_lower()
	return clean.contains("wall") or clean == "cliff_face"


func _parse_cell_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	if parts.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[0]), int(parts[1]))


func _sanitize_group_id_for_node_name(group_id: String) -> String:
	var out: String = ""
	for i: int in range(group_id.length()):
		var ch: String = group_id.substr(i, 1)
		var code: int = ch.unicode_at(0)
		var is_digit: bool = code >= 48 and code <= 57
		var is_upper: bool = code >= 65 and code <= 90
		var is_lower: bool = code >= 97 and code <= 122
		if is_digit or is_upper or is_lower or ch == "_":
			out += ch
		else:
			out += "_"
	return out if not out.is_empty() else "group"


func _spawn_v3_components(
	components: Array[Dictionary],
	props_root: Node2D,
	terrain_lookup: Dictionary,
	atlas_texture: Texture2D,
	tile_size: int
) -> Array[Dictionary]:
	var lights_out: Array[Dictionary] = []
	if props_root != null:
		for child: Node in props_root.get_children():
			props_root.remove_child(child)
			child.queue_free()

	for comp: Dictionary in components:
		var comp_id: String = str(comp.get("id", "")).strip_edges()
		var comp_type: String = str(comp.get("type", "")).strip_edges().to_lower()
		var cell: Vector2i = comp.get("cell", Vector2i.ZERO) as Vector2i
		if not _is_in_bounds(cell):
			continue
		if comp_id.is_empty():
			comp_id = "%s_%d_%d" % [comp_type, cell.x, cell.y]
		var tile_id: String = _pick_component_tile_id(comp)
		var sprite: Sprite2D = _create_v3_component_sprite(comp_id, tile_id, cell, terrain_lookup, atlas_texture, tile_size)
		if sprite != null and props_root != null:
			props_root.add_child(sprite)

		var runtime_comp: Dictionary = comp.duplicate(true)
		runtime_comp["id"] = comp_id
		runtime_comp["cell"] = cell
		runtime_comp["node"] = sprite
		components_by_id[comp_id] = runtime_comp
		if not components_by_grid.has(cell):
			components_by_grid[cell] = []
		var ids: Array = components_by_grid[cell] as Array
		ids.append(comp_id)
		components_by_grid[cell] = ids
		ground_cells[cell] = true

		if comp_type == "door":
			var is_open: bool = bool(comp.get("is_open", false))
			var wall_ori: String = str(comp.get("wall_orientation", "horizontal")).strip_edges().to_lower()
			var d_var: String = str(comp.get("variant", "single")).strip_edges().to_lower()
			var d_kit: String = str(comp.get("kit", "stone_dungeon")).strip_edges().to_lower()
			if d_kit.is_empty():
				d_kit = "stone_dungeon"
			var is_double: bool = (d_var == "double")
			if sprite != null:
				var d_file: String = "door_double_%s.png" % ("open" if is_open else "closed") if is_double else "door_single_%s.png" % ("open" if is_open else "closed")
				var d_abs: String = ProjectSettings.globalize_path("res://assets/hi_bit_192/arch_kits/%s/%s" % [d_kit, d_file])
				if FileAccess.file_exists(d_abs):
					var dimg: Image = Image.load_from_file(d_abs)
					if dimg != null:
						var dtex: ImageTexture = ImageTexture.create_from_image(dimg)
						sprite.texture = dtex
						var dsc: float = float(tile_size_px) / maxf(1.0, float(dtex.get_height()))
						sprite.scale = Vector2(dsc, dsc)
						if is_double:
							if wall_ori == "vertical":
								sprite.position.y += float(tile_size_px) * 0.5
							else:
								sprite.position.x += float(tile_size_px) * 0.5
				if wall_ori == "vertical":
					sprite.rotation_degrees = 90.0
			var door_cells: Array[Vector2i] = [cell]
			if is_double:
				var second_c: Vector2i = cell + (Vector2i(0, 1) if wall_ori == "vertical" else Vector2i(1, 0))
				if _is_in_bounds(second_c):
					door_cells.append(second_c)
			for dc: Vector2i in door_cells:
				blocked_cells.erase(dc)
				sight_blocking_cells.erase(dc)
				doors_by_grid[dc] = comp_id
				if not is_open:
					blocked_cells[dc] = true
					sight_blocking_cells[dc] = true
			doors_by_id[comp_id] = {
				"id": comp_id,
				"grid_pos": cell,
				"cells": door_cells,
				"node": sprite,
				"is_open": is_open,
				"open_asset_id": "prop_door_open",
				"closed_asset_id": "prop_door_closed",
				"blocks_move": true,
				"blocks_sight": true,
				"variant": d_var,
				"kit": d_kit,
				"wall_orientation": wall_ori,
			}
			var bus: Node = _get_action_bus()
			if bus != null:
				bus.call("register_door_state", comp_id, is_open)
		elif comp_type == "window":
			var win_open: bool = bool(comp.get("is_open", false))
			var win_shuttered: bool = bool(comp.get("shuttered", false))
			var win_ori: String = str(comp.get("wall_orientation", "horizontal")).strip_edges().to_lower()
			var w_var: String = str(comp.get("variant", "half")).strip_edges().to_lower()
			if w_var != "half" and w_var != "full":
				w_var = "half"
			var w_kit: String = str(comp.get("kit", "stone_dungeon")).strip_edges().to_lower()
			if w_kit.is_empty():
				w_kit = "stone_dungeon"
			if sprite != null:
				var win_png: String = "res://assets/hi_bit_192/arch_kits/%s/window_%s_%s.png" % [w_kit, w_var, "open" if win_open else "closed"]
				var abs_win: String = ProjectSettings.globalize_path(win_png)
				if FileAccess.file_exists(abs_win):
					var wimg: Image = Image.load_from_file(abs_win)
					if wimg != null:
						var wtex: ImageTexture = ImageTexture.create_from_image(wimg)
						sprite.texture = wtex
						var wsc: float = float(tile_size_px) / maxf(1.0, float(wtex.get_height()))
						sprite.scale = Vector2(wsc, wsc)
				if win_ori == "vertical":
					sprite.rotation_degrees = 90.0
			# Windows ALWAYS allow Line of Sight / Light / Fog-of-War through unless shuttered!
			blocked_cells.erase(cell)
			sight_blocking_cells.erase(cell)
			doors_by_id[comp_id] = {
				"id": comp_id,
				"grid_pos": cell,
				"node": sprite,
				"is_open": win_open,
				"open_asset_id": "prop_door_open",
				"closed_asset_id": "prop_door_closed",
				"blocks_move": true,
				"blocks_sight": win_shuttered,
				"is_window": true,
				"variant": w_var,
				"kit": w_kit,
				"cover": str(comp.get("cover", "three_quarters")),
				"wall_orientation": win_ori,
			}
			doors_by_grid[cell] = comp_id
			var bus_w: Node = _get_action_bus()
			if bus_w != null:
				bus_w.call("register_door_state", comp_id, win_open)
			if not win_open:
				blocked_cells[cell] = true
				if win_shuttered:
					sight_blocking_cells[cell] = true
		elif comp_type == "brazier" and bool(comp.get("lit", true)):
			lights_out.append({
				"id": "brazier_%s" % comp_id,
				"x": cell.x,
				"y": cell.y,
				"color": "#ffb347",
				"energy": 1.2,
				"radius_ft": maxi(10, int(comp.get("dim_radius_ft", 30))),
			})
	return lights_out


func _pick_component_tile_id(comp: Dictionary) -> String:
	var comp_type: String = str(comp.get("type", "")).strip_edges().to_lower()
	match comp_type:
		"door":
			return "door_open" if bool(comp.get("is_open", false)) else "door_closed"
		"lever":
			return "lever_on" if bool(comp.get("state", false)) else "lever_off"
		"pressure_plate":
			return "pressure_plate"
		"trap":
			return "spike_trap"
		"chest":
			return "chest_open" if bool(comp.get("is_open", false)) else "chest_closed"
		"brazier":
			return "brazier_lit"
		"stairs":
			var direction: String = str(comp.get("direction", "up")).strip_edges().to_lower()
			return "stairs_down" if direction == "down" else "stairs_up"
		"map_portal":
			return "map_portal"
		_:
			return "pillar_stone"


func _create_v3_component_sprite(
	comp_id: String,
	tile_id: String,
	cell: Vector2i,
	terrain_lookup: Dictionary,
	atlas_texture: Texture2D,
	tile_size: int
) -> Sprite2D:
	if atlas_texture == null:
		return null
	if not terrain_lookup.has(tile_id):
		return null
	var tile_info: Dictionary = terrain_lookup[tile_id] as Dictionary
	var atlas_coords: Vector2i = tile_info.get("atlas_coords", Vector2i.ZERO) as Vector2i
	var atlas_tex: AtlasTexture = AtlasTexture.new()
	atlas_tex.atlas = atlas_texture
	atlas_tex.region = Rect2(
		float(atlas_coords.x * tile_size),
		float(atlas_coords.y * tile_size),
		float(tile_size),
		float(tile_size)
	)
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = comp_id
	sprite.texture = atlas_tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = true
	sprite.position = Vector2(
		(float(cell.x) + 0.5) * float(tile_size_px),
		(float(cell.y) + 0.5) * float(tile_size_px)
	).round()
	return sprite


func _is_in_bounds(grid_pos: Vector2i) -> bool:
	return grid_pos.x >= 0 and grid_pos.y >= 0 \
		and grid_pos.x < width_tiles and grid_pos.y < height_tiles


func _build_tile_set(ground_entries: Array, wall_entries: Array) -> Dictionary:
	var registry: Node = _get_asset_registry()
	var tile_set: TileSet = TileSet.new()
	tile_set.tile_size = Vector2i(tile_size_px, tile_size_px)

	var unique_assets: Dictionary = {}
	for entry_var: Variant in ground_entries:
		if typeof(entry_var) == TYPE_DICTIONARY:
			var aid: String = str((entry_var as Dictionary).get("asset_id", ""))
			if not aid.is_empty():
				unique_assets[aid] = true
	for entry_var: Variant in wall_entries:
		if typeof(entry_var) == TYPE_DICTIONARY:
			var aid: String = str((entry_var as Dictionary).get("asset_id", ""))
			if not aid.is_empty():
				unique_assets[aid] = true

	var tex_to_source_id: Dictionary = {}
	var tex_to_source: Dictionary = {}
	var asset_to_tile: Dictionary = {}

	for asset_id_var: Variant in unique_assets.keys():
		var asset_id: String = str(asset_id_var)
		if registry == null:
			continue
		var meta: Dictionary = registry.call("get_asset_meta", asset_id) as Dictionary
		if meta.is_empty():
			continue

		var tex_path: String = str(meta.get("texture", ""))
		if tex_path.is_empty():
			continue

		var atlas_tex: Texture2D = registry.call("get_atlas_texture", asset_id) as Texture2D
		var base_tex: Texture2D = null
		if atlas_tex is AtlasTexture:
			base_tex = (atlas_tex as AtlasTexture).atlas
		else:
			base_tex = atlas_tex

		if base_tex == null:
			continue

		var source_id: int = -1
		var source: TileSetAtlasSource = null
		if tex_to_source_id.has(tex_path):
			source_id = int(tex_to_source_id[tex_path])
			source = tex_to_source[tex_path] as TileSetAtlasSource
		else:
			source = TileSetAtlasSource.new()
			source.texture = base_tex
			source.texture_region_size = Vector2i(tile_size_px, tile_size_px)
			source_id = tile_set.add_source(source)
			tex_to_source_id[tex_path] = source_id
			tex_to_source[tex_path] = source

		var atlas_coords: Vector2i = Vector2i.ZERO
		if meta.has("region") and typeof(meta["region"]) == TYPE_ARRAY:
			var region: Array = meta["region"] as Array
			if region.size() == 4:
				atlas_coords = Vector2i(
					int(region[0]) / maxi(tile_size_px, 1),
					int(region[1]) / maxi(tile_size_px, 1)
				)

		if not source.has_tile(atlas_coords):
			source.create_tile(atlas_coords)

		asset_to_tile[asset_id] = {
			"source_id": source_id,
			"atlas_coords": atlas_coords,
		}

	return {
		"tile_set": tile_set,
		"asset_to_tile": asset_to_tile,
	}


func _spawn_props(prop_entries: Array, props_root: Node2D) -> void:
	if props_root != null:
		for child: Node in props_root.get_children():
			props_root.remove_child(child)
			child.queue_free()

	for entry_var: Variant in prop_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var prop_id: String = str(entry.get("id", ""))
		var coords: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		var state: String = str(entry.get("state", ""))
		var is_door: bool = entry.has("open_asset_id") \
			or entry.has("closed_asset_id") \
			or prop_id.contains("door") \
			or state == "closed" \
			or state == "open"

		var is_open: bool = (state == "open")
		var open_asset_id: String = str(entry.get("open_asset_id", entry.get("asset_id", "")))
		var closed_asset_id: String = str(entry.get("closed_asset_id", entry.get("asset_id", "")))
		var active_asset_id: String = str(entry.get("asset_id", ""))
		if is_door:
			active_asset_id = open_asset_id if is_open else closed_asset_id

		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = prop_id if not prop_id.is_empty() else "Prop_%d_%d" % [coords.x, coords.y]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = true
		sprite.position = Vector2(
			(float(coords.x) + 0.5) * float(tile_size_px),
			(float(coords.y) + 0.5) * float(tile_size_px)
		).round()
		var registry: Node = _get_asset_registry()
		if not active_asset_id.is_empty() and registry != null:
			sprite.texture = registry.call("get_atlas_texture", active_asset_id) as Texture2D

		if props_root != null:
			props_root.add_child(sprite)

		var blocks_move: bool = bool(entry.get("blocks_move", false))
		var blocks_sight: bool = bool(entry.get("blocks_sight", false))

		if is_door and not prop_id.is_empty():
			var bus: Node = _get_action_bus()
			if bus != null:
				bus.call("register_door_state", prop_id, is_open)
			doors_by_id[prop_id] = {
				"id": prop_id,
				"grid_pos": coords,
				"node": sprite,
				"is_open": is_open,
				"open_asset_id": open_asset_id,
				"closed_asset_id": closed_asset_id,
				"blocks_move": blocks_move,
				"blocks_sight": blocks_sight,
			}
			doors_by_grid[coords] = prop_id
			ground_cells[coords] = true
			if not is_open:
				if blocks_move:
					blocked_cells[coords] = true
				if blocks_sight:
					sight_blocking_cells[coords] = true
		else:
			if blocks_move:
				blocked_cells[coords] = true
			if blocks_sight:
				sight_blocking_cells[coords] = true
