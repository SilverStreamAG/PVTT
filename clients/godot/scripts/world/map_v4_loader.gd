extends RefCounted
class_name PvttMapV4Loader
## D&D 5r HD-2D Map Toolkit (`dnd5r-bg3-hd2d-godot4-v4`) JSON 解析器与运行时数据模型
## 支持直接加载地编导出的 v4 JSON（并向下兼容扩展 bridges / ladders / mechanisms / roofs），
## 提供格边通行阻挡、视线阻挡（LOS）、门开关交互与元素地表连锁反应计算。

const SUPPORTED_FORMAT := "dnd5r-bg3-hd2d-godot4-v4"

var format: String = SUPPORTED_FORMAT
var biome: String = "tavern"
var map_size: Vector2i = Vector2i(14, 14)
var grid_unit_ft: int = 5
var terrain_channels: Array[String] = []
var walls: Array[Dictionary] = []
var decks: Array[Dictionary] = []
var connectors: Array[Dictionary] = []
var surfaces: Dictionary = {} # Vector2i -> String ("oil"|"fire"|"ice"|"water"|"steam")
var triggers: Array[Dictionary] = []
var free_props: Array[Dictionary] = []
var free_decals: Array[Dictionary] = []
var bridges: Array[Dictionary] = []
var ladders: Array[Dictionary] = []
var mechanisms: Array[Dictionary] = []
var roofs: Array[Dictionary] = []

static func load_from_file(path: String) -> PvttMapV4Loader:
	if not FileAccess.file_exists(path):
		push_warning("PvttMapV4Loader: file not found: %s" % path)
		return null
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("PvttMapV4Loader: invalid JSON in %s" % path)
		return null
	return from_dict(parsed as Dictionary)

static func from_dict(data: Dictionary) -> PvttMapV4Loader:
	var loader := PvttMapV4Loader.new()
	loader.format = str(data.get("format", SUPPORTED_FORMAT))
	loader.biome = str(data.get("biome", "tavern"))
	var sz_var: Variant = data.get("map_size_tiles", [14, 14])
	if sz_var is Array and (sz_var as Array).size() >= 2:
		loader.map_size = Vector2i(maxi(4, int((sz_var as Array)[0])), maxi(4, int((sz_var as Array)[1])))
	loader.grid_unit_ft = maxi(5, int(data.get("grid_unit_ft", 5)))

	var tc_var: Variant = data.get("terrain_channels", [])
	if tc_var is Array:
		for t in (tc_var as Array):
			loader.terrain_channels.append(str(t))

	loader.walls = _copy_dict_array(data.get("walls", []))
	loader.decks = _copy_dict_array(data.get("decks", []))
	loader.connectors = _copy_dict_array(data.get("connectors", []))
	loader.triggers = _copy_dict_array(data.get("triggers", []))
	loader.free_props = _copy_dict_array(data.get("free_props", []))
	loader.free_decals = _copy_dict_array(data.get("free_decals", []))
	loader.bridges = _copy_dict_array(data.get("bridges", []))
	loader.ladders = _copy_dict_array(data.get("ladders", []))
	loader.mechanisms = _copy_dict_array(data.get("mechanisms", []))
	loader.roofs = _copy_dict_array(data.get("roofs", []))

	var surf_var: Variant = data.get("surfaces", [])
	if surf_var is Array:
		for s_item in (surf_var as Array):
			if s_item is Dictionary:
				var sd: Dictionary = s_item as Dictionary
				var gp := Vector2i(int(sd.get("gx", 0)), int(sd.get("gz", 0)))
				loader.surfaces[gp] = str(sd.get("type", "oil"))

	return loader

static func create_biome_preset(biome_key: String) -> PvttMapV4Loader:
	## 内置与 hd2d-map-toolkit 四生态一致的 14x14 v4 战术预设，开箱即用
	var payload: Dictionary = {
		"format": SUPPORTED_FORMAT,
		"biome": biome_key,
		"map_size_tiles": [14, 14],
		"grid_unit_ft": 5,
		"walls": [],
		"decks": [],
		"connectors": [],
		"surfaces": [],
		"triggers": [],
		"free_props": [],
		"free_decals": [],
	}
	match biome_key:
		"dungeon":
			payload["walls"] = [
				{"x": 4, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "none", "doorOpen": false},
				{"x": 5, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "none", "doorOpen": false},
				{"x": 6, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "door", "doorOpen": false},
				{"x": 7, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "none", "doorOpen": false},
				{"x": 8, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "window", "doorOpen": false},
				{"x": 9, "z": 5, "dir": "n", "layer": 0, "style": "dungeon", "opening": "none", "doorOpen": false},
			]
			payload["decks"] = [
				{"x0": 3.0, "z0": 1.0, "x1": 11.0, "z1": 5.0, "layer": 1, "style": "dungeon", "stilts": false},
				{"x0": 5.0, "z0": 1.0, "x1": 9.0, "z1": 3.0, "layer": 2, "style": "marble", "stilts": false},
			]
			payload["connectors"] = [
				{"x": 6.5, "z": 5.3, "layer": 1, "style": "stair_stone", "dirIdx": 0, "dir": "N"},
				{"x": 7.5, "z": 5.3, "layer": 1, "style": "stair_stone", "dirIdx": 0, "dir": "N"},
			]
			payload["surfaces"] = [
				{"gx": 5, "gz": 4, "type": "oil"},
				{"gx": 6, "gz": 4, "type": "oil"},
				{"gx": 9, "gz": 10, "type": "ice"},
				{"gx": 10, "gz": 10, "type": "ice"},
			]
		"forest":
			payload["walls"] = [
				{"x": 9, "z": 9, "dir": "w", "layer": 0, "style": "wood", "opening": "door", "doorOpen": false},
				{"x": 9, "z": 10, "dir": "w", "layer": 0, "style": "wood", "opening": "window", "doorOpen": false},
				{"x": 9, "z": 11, "dir": "w", "layer": 0, "style": "wood", "opening": "none", "doorOpen": false},
			]
			payload["decks"] = [
				{"x0": 9.0, "z0": 9.0, "x1": 13.0, "z1": 13.0, "layer": 1, "style": "wood", "stilts": true},
			]
			payload["connectors"] = [
				{"x": 8.7, "z": 11.0, "layer": 1, "style": "stair_wood", "dirIdx": 1, "dir": "E"},
			]
			payload["surfaces"] = [
				{"gx": 4, "gz": 6, "type": "water"},
				{"gx": 4, "gz": 7, "type": "water"},
				{"gx": 5, "gz": 7, "type": "water"},
				{"gx": 5, "gz": 8, "type": "water"},
			]
		"desert":
			payload["walls"] = [
				{"x": 7, "z": 2, "dir": "w", "layer": 0, "style": "sandstone", "opening": "none", "doorOpen": false},
				{"x": 7, "z": 3, "dir": "w", "layer": 0, "style": "sandstone", "opening": "door", "doorOpen": false},
				{"x": 7, "z": 4, "dir": "w", "layer": 0, "style": "sandstone", "opening": "none", "doorOpen": false},
			]
			payload["decks"] = [
				{"x0": 8.0, "z0": 1.0, "x1": 13.0, "z1": 5.0, "layer": 1, "style": "sandstone", "stilts": false},
				{"x0": 9.0, "z0": 2.0, "x1": 12.0, "z1": 4.0, "layer": 2, "style": "marble", "stilts": false},
			]
			payload["connectors"] = [
				{"x": 7.0, "z": 3.4, "layer": 1, "style": "stair_stone", "dirIdx": 1, "dir": "E"},
			]
			payload["surfaces"] = [
				{"gx": 8, "gz": 7, "type": "oil"},
				{"gx": 9, "gz": 7, "type": "oil"},
				{"gx": 4, "gz": 8, "type": "water"},
				{"gx": 5, "gz": 8, "type": "water"},
			]
		_: # "tavern"
			payload["walls"] = [
				{"x": 7, "z": 2, "dir": "w", "layer": 0, "style": "wood", "opening": "none", "doorOpen": false},
				{"x": 7, "z": 3, "dir": "w", "layer": 0, "style": "wood", "opening": "door", "doorOpen": false},
				{"x": 7, "z": 4, "dir": "w", "layer": 0, "style": "wood", "opening": "window", "doorOpen": false},
				{"x": 7, "z": 5, "dir": "w", "layer": 0, "style": "wood", "opening": "none", "doorOpen": false},
				{"x": 8, "z": 5, "dir": "s", "layer": 0, "style": "wood", "opening": "none", "doorOpen": false},
				{"x": 9, "z": 5, "dir": "s", "layer": 0, "style": "wood", "opening": "door", "doorOpen": true},
			]
			payload["decks"] = [
				{"x0": 7.0, "z0": 1.0, "x1": 13.0, "z1": 5.0, "layer": 1, "style": "mahogany", "stilts": true},
				{"x0": 10.0, "z0": 5.0, "x1": 13.0, "z1": 9.0, "layer": 1, "style": "mahogany", "stilts": true},
			]
			payload["connectors"] = [
				{"x": 6.9, "z": 3.6, "layer": 1, "style": "stair_wood", "dirIdx": 1, "dir": "E"},
				{"x": 6.9, "z": 4.6, "layer": 1, "style": "stair_wood", "dirIdx": 1, "dir": "E"},
			]
			payload["surfaces"] = [
				{"gx": 3, "gz": 8, "type": "oil"},
				{"gx": 3, "gz": 9, "type": "oil"},
				{"gx": 2, "gz": 9, "type": "oil"},
			]
	return from_dict(payload)

func is_in_bounds(gp: Vector2i) -> bool:
	return gp.x >= 0 and gp.y >= 0 and gp.x < map_size.x and gp.y < map_size.y

func get_cell_elevation(gp: Vector2i) -> float:
	## 返回该格所处高台高度（单位：3D 世界米，每层 0.85）
	var max_layer := 0
	var cx := float(gp.x) + 0.5
	var cz := float(gp.y) + 0.5
	for d in decks:
		var x0 := float(d.get("x0", 0.0))
		var z0 := float(d.get("z0", 0.0))
		var x1 := float(d.get("x1", 0.0))
		var z1 := float(d.get("z1", 0.0))
		if cx >= x0 and cx <= x1 and cz >= z0 and cz <= z1:
			max_layer = maxi(max_layer, int(d.get("layer", 1)))
	return float(max_layer) * 0.85

func is_edge_blocked(from_cell: Vector2i, to_cell: Vector2i, for_sight: bool = false) -> bool:
	## 校验两相邻格之间是否被墙体/关门阻挡（窗户允许视线穿过但不可通行）
	var dx := to_cell.x - from_cell.x
	var dy := to_cell.y - from_cell.y
	if abs(dx) + abs(dy) != 1:
		return false
	for w in walls:
		if int(w.get("layer", 0)) != 0:
			continue
		var wx := int(w.get("x", -1))
		var wz := int(w.get("z", -1))
		var dir := str(w.get("dir", "n")).to_lower()
		var opening := str(w.get("opening", "none")).to_lower()
		var door_open := bool(w.get("doorOpen", false))

		var blocks := false
		if opening == "door":
			blocks = not door_open
		elif opening == "window":
			blocks = not for_sight
		else:
			blocks = true
		if not blocks:
			continue

		if _wall_separates(wx, wz, dir, from_cell, to_cell):
			return true
	return false

func toggle_door_near(cell: Vector2i) -> Dictionary:
	## 查找并切换与该格相邻的门状态，返回被切换的门信息（若无则空字典）
	for w in walls:
		if str(w.get("opening", "none")).to_lower() != "door":
			continue
		var wx := int(w.get("x", -1))
		var wz := int(w.get("z", -1))
		if abs(wx - cell.x) <= 1 and abs(wz - cell.y) <= 1:
			w["doorOpen"] = not bool(w.get("doorOpen", false))
			return w
	return {}

func has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	## 沿 Bresenham 网格步进校验两点间是否存在实心墙/关门阻挡视线
	var x0 := from_cell.x
	var y0 := from_cell.y
	var x1 := to_cell.x
	var y1 := to_cell.y
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var prev := Vector2i(x0, y0)
	while true:
		var cur := Vector2i(x0, y0)
		if cur != prev:
			if abs(cur.x - prev.x) + abs(cur.y - prev.y) == 1:
				if is_edge_blocked(prev, cur, true):
					return false
			else:
				# 对角步进：两侧均被挡则视为无视线
				var step_x := Vector2i(cur.x, prev.y)
				var step_y := Vector2i(prev.x, cur.y)
				var block_a := is_edge_blocked(prev, step_x, true) or is_edge_blocked(step_x, cur, true)
				var block_b := is_edge_blocked(prev, step_y, true) or is_edge_blocked(step_y, cur, true)
				if block_a and block_b:
					return false
			prev = cur
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return true

func apply_fire_reaction(center: Vector2i, radius_tiles: int) -> Array[String]:
	## 复刻地编工具的元素连锁反应：火焰点燃油面 -> fire，蒸发水面 -> steam
	var reactions: Array[String] = []
	for gx in range(center.x - radius_tiles, center.x + radius_tiles + 1):
		for gz in range(center.y - radius_tiles, center.y + radius_tiles + 1):
			var gp := Vector2i(gx, gz)
			if not is_in_bounds(gp):
				continue
			if maxi(absi(gx - center.x), absi(gz - center.y)) > radius_tiles:
				continue
			var cur := str(surfaces.get(gp, ""))
			if cur == "oil":
				surfaces[gp] = "fire"
				if not reactions.has("oil_ignite"):
					reactions.append("oil_ignite")
			elif cur == "water" or cur == "ice":
				surfaces[gp] = "steam"
				if not reactions.has("steam_evap"):
					reactions.append("steam_evap")
			elif absi(gx - center.x) + absi(gz - center.y) <= 1 and cur.is_empty():
				surfaces[gp] = "fire"
	return reactions

static func _wall_separates(wx: int, wz: int, dir: String, a: Vector2i, b: Vector2i) -> bool:
	var c1 := Vector2i(wx, wz)
	var c2 := c1
	match dir:
		"n": c2 = Vector2i(wx, wz - 1)
		"s": c2 = Vector2i(wx, wz + 1)
		"w": c2 = Vector2i(wx - 1, wz)
		"e": c2 = Vector2i(wx + 1, wz)
		_: return false
	return (a == c1 and b == c2) or (a == c2 and b == c1)

static func _copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item in (raw as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out
