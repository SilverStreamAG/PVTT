class_name GridOverlay
extends Node2D

var width_tiles: int = 24
var height_tiles: int = 16
var tile_size_px: int = 16
var feet_per_tile: int = 5

var grid_color: Color = Color(1.0, 1.0, 1.0, 0.16)
var measure_line_color: Color = Color(0.96, 0.78, 0.25, 0.92)
var measure_cell_color: Color = Color(0.96, 0.78, 0.25, 0.28)
var measure_text_color: Color = Color(1.0, 0.96, 0.8, 1.0)
var measure_invalid_line_color: Color = Color("#D94343")
var measure_invalid_cell_color: Color = Color(0.851, 0.263, 0.263, 0.28)

var measure_active: bool = false
var measure_start: Vector2i = Vector2i.ZERO
var measure_end: Vector2i = Vector2i.ZERO
var measure_is_valid: bool = true
var measure_custom_label: String = ""

var aoe_active: bool = false
var aoe_cells: Array[Vector2i] = []
var aoe_fill_color: Color = Color(0.7, 0.35, 0.95, 0.32)
var show_elevation_labels: bool = false
var elevation_labels: Dictionary = {}
var elevation_text_color: Color = Color("#B8E6FF")
var trigger_links: Array[Dictionary] = []
var show_trigger_links: bool = false
var onion_skin_cells: Array[Vector2i] = []
var show_onion_skin: bool = false
var onion_skin_color: Color = Color(0.5, 0.95, 1.0, 0.22)


func configure(p_width_tiles: int, p_height_tiles: int, p_tile_size_px: int, p_feet_per_tile: int) -> void:
	width_tiles = maxi(p_width_tiles, 1)
	height_tiles = maxi(p_height_tiles, 1)
	tile_size_px = maxi(p_tile_size_px, 1)
	feet_per_tile = maxi(p_feet_per_tile, 1)
	queue_redraw()


func calc_distance_ft(start_grid: Vector2i, end_grid: Vector2i) -> int:
	return maxi(absi(end_grid.x - start_grid.x), absi(end_grid.y - start_grid.y)) * feet_per_tile


func set_measure_line(
	start_grid: Vector2i,
	end_grid: Vector2i,
	active: bool,
	is_valid: bool = true,
	custom_label: String = ""
) -> void:
	measure_start = start_grid
	measure_end = end_grid
	measure_active = active
	measure_is_valid = is_valid
	measure_custom_label = custom_label
	queue_redraw()


func set_aoe_cells(
	cells: Array[Vector2i],
	active: bool,
	fill_color: Color = Color(0.7, 0.35, 0.95, 0.32)
) -> void:
	aoe_cells = cells.duplicate()
	aoe_active = active
	aoe_fill_color = fill_color
	queue_redraw()


func set_elevation_labels(labels: Dictionary, active: bool) -> void:
	elevation_labels = labels.duplicate(true)
	show_elevation_labels = active
	queue_redraw()


func set_trigger_links(links: Array[Dictionary], active: bool) -> void:
	trigger_links = links.duplicate(true)
	show_trigger_links = active
	queue_redraw()


func set_onion_skin_cells(cells: Array[Vector2i], active: bool) -> void:
	onion_skin_cells = cells.duplicate()
	show_onion_skin = active
	queue_redraw()


func _draw() -> void:
	var map_w: float = float(width_tiles * tile_size_px)
	var map_h: float = float(height_tiles * tile_size_px)
	var ts: float = float(tile_size_px)

	for x: int in range(width_tiles + 1):
		var px: float = float(x) * ts
		draw_line(Vector2(px, 0.0), Vector2(px, map_h), grid_color, 1.0)

	for y: int in range(height_tiles + 1):
		var py: float = float(y) * ts
		draw_line(Vector2(0.0, py), Vector2(map_w, py), grid_color, 1.0)

	if show_onion_skin and not onion_skin_cells.is_empty():
		for cell: Vector2i in onion_skin_cells:
			if cell.x < 0 or cell.y < 0 or cell.x >= width_tiles or cell.y >= height_tiles:
				continue
			var cell_rect: Rect2 = Rect2(
				Vector2(float(cell.x) * ts, float(cell.y) * ts),
				Vector2(ts, ts)
			)
			draw_rect(cell_rect, onion_skin_color, true)
			draw_rect(cell_rect, Color(onion_skin_color.r, onion_skin_color.g, onion_skin_color.b, 0.6), false, 1.0)

	if show_elevation_labels and not elevation_labels.is_empty():
		var font: Font = ThemeDB.fallback_font
		if font != null:
			for key_var: Variant in elevation_labels.keys():
				var cell: Vector2i = Vector2i.ZERO
				if key_var is Vector2i:
					cell = key_var as Vector2i
				elif typeof(key_var) == TYPE_STRING:
					var parts: PackedStringArray = str(key_var).split(",")
					if parts.size() == 2:
						cell = Vector2i(int(parts[0]), int(parts[1]))
				if cell.x < 0 or cell.y < 0 or cell.x >= width_tiles or cell.y >= height_tiles:
					continue
				var elevation_ft: int = int(elevation_labels[key_var])
				if elevation_ft == 0:
					continue
				var sign: String = "+" if elevation_ft > 0 else ""
				var label_text: String = "%s%d" % [sign, elevation_ft]
				var label_pos: Vector2 = Vector2(
					float(cell.x) * ts + 2.0,
					float(cell.y) * ts + ts - 4.0
				)
				draw_string(font, label_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, elevation_text_color)

	if aoe_active and not aoe_cells.is_empty():
		var border_color: Color = Color(aoe_fill_color.r, aoe_fill_color.g, aoe_fill_color.b, minf(aoe_fill_color.a + 0.45, 0.95))
		for cell: Vector2i in aoe_cells:
			if cell.x < 0 or cell.y < 0 or cell.x >= width_tiles or cell.y >= height_tiles:
				continue
			var cell_rect: Rect2 = Rect2(
				Vector2(float(cell.x) * ts, float(cell.y) * ts),
				Vector2(ts, ts)
			)
			draw_rect(cell_rect, aoe_fill_color, true)
			draw_rect(cell_rect, border_color, false, 1.0)

	if show_trigger_links and not trigger_links.is_empty():
		for link: Dictionary in trigger_links:
			var from_cell: Vector2i = link.get("from_cell", Vector2i.ZERO) as Vector2i
			var to_cell: Vector2i = link.get("to_cell", Vector2i.ZERO) as Vector2i
			if from_cell == to_cell:
				continue
			var start_pos: Vector2 = Vector2(
				(float(from_cell.x) + 0.5) * ts,
				(float(from_cell.y) + 0.5) * ts
			)
			var end_pos: Vector2 = Vector2(
				(float(to_cell.x) + 0.5) * ts,
				(float(to_cell.y) + 0.5) * ts
			)
			_draw_dashed_arrow(start_pos, end_pos, Color(0.95, 0.8, 0.2, 0.95))

	if measure_active:
		var start_center: Vector2 = Vector2(
			(float(measure_start.x) + 0.5) * ts,
			(float(measure_start.y) + 0.5) * ts
		)
		var end_center: Vector2 = Vector2(
			(float(measure_end.x) + 0.5) * ts,
			(float(measure_end.y) + 0.5) * ts
		)
		var end_rect: Rect2 = Rect2(
			Vector2(float(measure_end.x) * ts, float(measure_end.y) * ts),
			Vector2(ts, ts)
		)
		var line_color: Color = measure_line_color if measure_is_valid else measure_invalid_line_color
		var cell_color: Color = measure_cell_color if measure_is_valid else measure_invalid_cell_color
		var text_color: Color = measure_text_color if measure_is_valid else measure_invalid_line_color

		draw_rect(end_rect, cell_color, true)
		draw_rect(end_rect, line_color, false, 1.0)
		draw_line(start_center, end_center, line_color, 1.5)
		draw_circle(start_center, 2.0, line_color)
		draw_circle(end_center, 2.5, line_color)

		var dist_ft: int = calc_distance_ft(measure_start, measure_end)
		var label_text: String = measure_custom_label
		if label_text.is_empty():
			label_text = "%d ft" % dist_ft
			if not measure_is_valid:
				label_text += " (阻挡)"
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var mid: Vector2 = (start_center + end_center) * 0.5 + Vector2(3.0, -4.0)
			draw_string(font, mid, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, text_color)


func _draw_dashed_arrow(start_pos: Vector2, end_pos: Vector2, color: Color) -> void:
	var delta: Vector2 = end_pos - start_pos
	var total_len: float = delta.length()
	if total_len < 1.0:
		return
	var dir: Vector2 = delta / total_len
	var dash_len: float = 6.0
	var gap_len: float = 4.0
	var t: float = 0.0
	while t < total_len:
		var seg_start: Vector2 = start_pos + dir * t
		var seg_end: Vector2 = start_pos + dir * minf(t + dash_len, total_len)
		draw_line(seg_start, seg_end, color, 1.4)
		t += dash_len + gap_len
	var arrow_size: float = 5.0
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var tip: Vector2 = end_pos
	var wing_a: Vector2 = tip - dir * arrow_size + perp * (arrow_size * 0.6)
	var wing_b: Vector2 = tip - dir * arrow_size - perp * (arrow_size * 0.6)
	draw_line(tip, wing_a, color, 1.4)
	draw_line(tip, wing_b, color, 1.4)
