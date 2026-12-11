class_name FogManager
extends Node2D

const DM_MODULATE: Color = Color.WHITE
const PLAYER_MODULATE: Color = Color(0.12, 0.12, 0.18, 1.0)

var canvas_modulate: CanvasModulate = null
var occluders_layer: Node2D = null
var lights_layer: Node2D = null

var door_occluders: Dictionary = {}
var view_mode: String = "dm"
var global_lighting_enabled: bool = true


func _ready() -> void:
	_ensure_layers()
	_apply_modulate()


func _ensure_layers() -> void:
	if canvas_modulate == null:
		canvas_modulate = get_node_or_null("CanvasModulate") as CanvasModulate
		if canvas_modulate == null:
			canvas_modulate = CanvasModulate.new()
			canvas_modulate.name = "CanvasModulate"
			add_child(canvas_modulate)

	if occluders_layer == null:
		occluders_layer = get_node_or_null("OccludersLayer") as Node2D
		if occluders_layer == null:
			occluders_layer = Node2D.new()
			occluders_layer.name = "OccludersLayer"
			add_child(occluders_layer)

	if lights_layer == null:
		lights_layer = get_node_or_null("LightsLayer") as Node2D
		if lights_layer == null:
			lights_layer = Node2D.new()
			lights_layer.name = "LightsLayer"
			add_child(lights_layer)


func setup_map_lighting(
	map_dict: Dictionary,
	tile_size_px: int,
	feet_per_tile: int,
	doors_by_id: Dictionary
) -> void:
	_ensure_layers()
	door_occluders.clear()

	for child: Node in occluders_layer.get_children():
		occluders_layer.remove_child(child)
		child.queue_free()

	for child: Node in lights_layer.get_children():
		lights_layer.remove_child(child)
		child.queue_free()

	var layers: Dictionary = map_dict.get("layers", {}) as Dictionary
	var wall_entries: Array = layers.get("walls", []) as Array
	for entry_var: Variant in wall_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		if not bool(entry.get("blocks_sight", true)):
			continue
		var gx: int = int(entry.get("x", 0))
		var gy: int = int(entry.get("y", 0))
		var occ: LightOccluder2D = _create_cell_occluder(gx, gy, tile_size_px)
		occ.name = "WallOcc_%d_%d" % [gx, gy]
		occluders_layer.add_child(occ)

	for door_id_var: Variant in doors_by_id.keys():
		var door_id: String = str(door_id_var)
		var door_info: Dictionary = doors_by_id[door_id] as Dictionary
		if not bool(door_info.get("blocks_sight", true)):
			continue
		var gp: Vector2i = door_info.get("grid_pos", Vector2i.ZERO) as Vector2i
		var occ: LightOccluder2D = _create_cell_occluder(gp.x, gp.y, tile_size_px)
		occ.name = "DoorOcc_%s" % door_id
		var is_open: bool = bool(door_info.get("is_open", false))
		occ.visible = not is_open
		occluders_layer.add_child(occ)
		door_occluders[door_id] = occ

	var light_tex: GradientTexture2D = _create_radial_light_texture()
	var light_entries: Array = map_dict.get("lights", []) as Array
	for entry_var: Variant in light_entries:
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var as Dictionary
		var light: PointLight2D = PointLight2D.new()
		light.name = str(entry.get("id", "Light"))
		var gx: int = int(entry.get("x", 0))
		var gy: int = int(entry.get("y", 0))
		light.position = Vector2(
			(float(gx) + 0.5) * float(tile_size_px),
			(float(gy) + 0.5) * float(tile_size_px)
		).round()
		light.color = Color(str(entry.get("color", "#ffaa44")))
		light.energy = float(entry.get("energy", 1.2))
		light.shadow_enabled = true
		light.texture = light_tex
		var radius_ft: float = float(entry.get("radius_ft", 20))
		var radius_px: float = (radius_ft / float(maxi(feet_per_tile, 1))) * float(tile_size_px)
		light.texture_scale = maxf((radius_px * 2.0) / float(light_tex.width), 0.5)
		lights_layer.add_child(light)

	_apply_modulate()


func set_door_occluder_active(door_id: String, active: bool) -> void:
	if door_occluders.has(door_id):
		var occ: LightOccluder2D = door_occluders[door_id] as LightOccluder2D
		if occ != null:
			occ.visible = active


func get_door_occluder(door_id: String) -> LightOccluder2D:
	if door_occluders.has(door_id):
		return door_occluders[door_id] as LightOccluder2D
	return null


func set_view_mode(mode: String) -> void:
	if mode != "dm" and mode != "player":
		return
	view_mode = mode
	_apply_modulate()


func set_global_lighting(enabled: bool) -> void:
	global_lighting_enabled = enabled
	_ensure_layers()
	lights_layer.visible = enabled
	_apply_modulate()


func _apply_modulate() -> void:
	_ensure_layers()
	if view_mode == "player":
		canvas_modulate.color = PLAYER_MODULATE
	else:
		canvas_modulate.color = DM_MODULATE


func has_line_of_sight(
	from_grid: Vector2i,
	to_grid: Vector2i,
	sight_blocking_cells: Dictionary
) -> bool:
	if from_grid == to_grid:
		return true

	var x0: int = from_grid.x
	var y0: int = from_grid.y
	var x1: int = to_grid.x
	var y1: int = to_grid.y

	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy

	var cx: int = x0
	var cy: int = y0

	while true:
		var cell: Vector2i = Vector2i(cx, cy)
		if cell != from_grid and cell != to_grid:
			if bool(sight_blocking_cells.get(cell, false)):
				return false
		if cx == x1 and cy == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			cx += sx
		if e2 <= dx:
			err += dx
			cy += sy

	return true


func _create_cell_occluder(gx: int, gy: int, tile_size_px: int) -> LightOccluder2D:
	var occ: LightOccluder2D = LightOccluder2D.new()
	var poly: OccluderPolygon2D = OccluderPolygon2D.new()
	var x0: float = float(gx * tile_size_px)
	var y0: float = float(gy * tile_size_px)
	var x1: float = x0 + float(tile_size_px)
	var y1: float = y0 + float(tile_size_px)
	poly.polygon = PackedVector2Array([
		Vector2(x0, y0),
		Vector2(x1, y0),
		Vector2(x1, y1),
		Vector2(x0, y1),
	])
	occ.occluder = poly
	return occ


static func _create_radial_light_texture() -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
