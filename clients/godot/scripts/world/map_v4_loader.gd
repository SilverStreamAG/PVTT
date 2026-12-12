extends RefCounted
class_name PvttMapV4Loader
## D&D 5r HD-2D Map Toolkit (`dnd5r-bg3-hd2d-godot4-v4`) JSON 解析器与运行时数据模型
## 与 modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html 保持 1:1 坐标、预设与 3D 多层 A* 寻路一致。

const SUPPORTED_FORMAT := "dnd5r-bg3-hd2d-godot4-v4"
const LAYER_H := 0.68
const WALL_H := 1.32
const WATER_Y := 0.06

var format: String = SUPPORTED_FORMAT
var biome: String = "tavern"
var ground_tex: String = ""
var map_size: Vector2i = Vector2i(14, 14)
var grid_unit_ft: int = 5
var terrain_channels: Array[String] = []
var walls: Array[Dictionary] = []
var decks: Array[Dictionary] = []
var connectors: Array[Dictionary] = [] # stairs: {x, z, layer, style, dirIdx, dir}
var surfaces: Dictionary = {} # Vector2i -> String ("oil"|"fire"|"ice"|"water"|"steam")
var triggers: Array[Dictionary] = []
var free_props: Array[Dictionary] = []
var free_decals: Array[Dictionary] = []
var bridges: Array[Dictionary] = []
var ladders: Array[Dictionary] = []
var mechanisms: Array[Dictionary] = []
var roofs: Array[Dictionary] = []
var hero_spawns: Array[Vector2i] = [Vector2i(6, 6), Vector2i(8, 7)]

static func load_from_file(path: String) -> PvttMapV4Loader:
	if not FileAccess.file_exists(path):
		push_warning("PvttMapV4Loader: file not found: %s" % path)
		return null
	var raw: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("PvttMapV4Loader: invalid JSON in %s" % path)
		return null
	return from_dict(parsed as Dictionary)

static func from_dict(data: Dictionary) -> PvttMapV4Loader:
	var loader := PvttMapV4Loader.new()
	loader.format = str(data.get("format", SUPPORTED_FORMAT))
	loader.biome = str(data.get("biome", "tavern"))
	loader.ground_tex = str(data.get("ground_tex", ""))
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

	var spawns_var: Variant = data.get("hero_spawns", [])
	if spawns_var is Array and (spawns_var as Array).size() >= 2:
		loader.hero_spawns.clear()
		for sp in (spawns_var as Array):
			if sp is Array and (sp as Array).size() >= 2:
				loader.hero_spawns.append(Vector2i(int((sp as Array)[0]), int((sp as Array)[1])))
	return loader

static func _make_wall(x: int, z: int, dir: String, layer: int, style: String, opening: String = "solid", door_open: bool = false, has_torch: bool = false, link_id: String = "") -> Dictionary:
	var d: Dictionary = {
		"x": x, "z": z, "dir": dir, "layer": layer,
		"style": style, "opening": opening, "doorOpen": door_open,
		"hasTorch": has_torch, "torchLit": has_torch,
	}
	if not link_id.is_empty():
		d["linkId"] = link_id
	if opening == "barricade_wood":
		d["hp"] = 15
		d["maxHp"] = 15
		d["destroyed"] = false
	elif opening == "cracked_wall":
		d["hp"] = 20
		d["maxHp"] = 20
		d["destroyed"] = false
	return d

static func create_biome_preset(biome_key: String) -> PvttMapV4Loader:
	if biome_key in ["forge_town", "snow_polar", "arcane_temple", "volcano_planar"]:
		var json_path: String = "res://data/maps/map_%s.json" % biome_key
		var loaded: PvttMapV4Loader = load_from_file(json_path)
		if loaded != null:
			return loaded
	## 1:1 复刻 modules/hd2d-map-toolkit/src/dnd5r_bg3_hd2d_toolkit.html 四生态完整预设
	var walls_arr: Array = []
	var decks_arr: Array = []
	var stairs_arr: Array = []
	var bridges_arr: Array = []
	var ladders_arr: Array = []
	var props_arr: Array = []
	var decals_arr: Array = []
	var surfaces_arr: Array = []
	var triggers_arr: Array = []
	var mechs_arr: Array = []
	var roofs_arr: Array = []
	var spawns: Array = [[6, 6], [8, 7]]

	match biome_key:
		"tavern":
			# 4-sided enclosed Tavern exterior
			for x in range(1, 13):
				var op_n: String = "win_tavern" if (x == 5 or x == 9) else "solid"
				var torch_n: bool = (x == 3 or x == 7 or x == 11)
				walls_arr.append(_make_wall(x, 1, "N", 0, "plaster", op_n, false, torch_n))
			for z in range(1, 12):
				var op_w: String = "win_tavern" if (z == 4 or z == 8) else "solid"
				walls_arr.append(_make_wall(1, z, "W", 0, "plaster", op_w, false, z == 6))
			for x in range(1, 13):
				var op_s: String = "door_wood" if x == 8 else ("win_tavern" if (x == 2 or x == 6 or x == 11) else "solid")
				walls_arr.append(_make_wall(x, 12, "N", 0, "plaster", op_s, x == 8))
			for z in range(1, 12):
				var op_e: String = "win_tavern" if (z == 3 or z == 7 or z == 10) else "solid"
				walls_arr.append(_make_wall(13, z, "W", 0, "plaster", op_e, false))
			# Enclosed private backroom
			for x in range(1, 5):
				var op_b: String = "door_wood" if x == 3 else ("win_tavern" if x == 2 else "solid")
				walls_arr.append(_make_wall(x, 7, "N", 0, "wood", op_b, false, false, "tavern_backroom" if x == 3 else ""))
			for z in range(7, 12):
				var op_bw: String = "door_wood" if z == 9 else ("barricade_wood" if z == 8 else "solid")
				walls_arr.append(_make_wall(5, z, "W", 0, "wood", op_bw, false))
			# 2nd-floor balcony half-cover railings
			walls_arr.append(_make_wall(8, 5, "N", 1, "wood", "fence_wood"))
			walls_arr.append(_make_wall(9, 5, "N", 1, "wood", "fence_wood"))
			walls_arr.append(_make_wall(10, 6, "W", 1, "wood", "fence_wood"))
			walls_arr.append(_make_wall(10, 7, "W", 1, "wood", "fence_wood"))

			decks_arr = [
				{"x0": 7.4, "z0": 1.2, "x1": 13.0, "z1": 5.2, "layer": 1, "style": "mahogany", "stilts": true},
				{"x0": 10.2, "z0": 5.2, "x1": 13.0, "z1": 9.0, "layer": 1, "style": "mahogany", "stilts": true},
			]
			stairs_arr = [
				{"x": 6.9, "z": 3.6, "layer": 1, "style": "stair_wood", "dirIdx": 1},
				{"x": 6.9, "z": 4.6, "layer": 1, "style": "stair_wood", "dirIdx": 1},
			]
			ladders_arr = [
				{"x": 10.15, "z": 8.4, "dir": "W", "layer": 1, "style": "ladder_wood"},
			]
			decals_arr = [
				{"type": "decal_rug", "x": 7.2, "z": 8.6, "scale": 3.0, "rotY": 0.02},
				{"type": "decal_rug", "x": 10.8, "z": 3.2, "scale": 2.3, "rotY": 0.0},
			]
			props_arr = [
				{"type": "prop_hearth", "x": 3.4, "z": 1.75, "scale": 1.12, "flipX": false},
				{"type": "prop_bookshelf", "x": 1.75, "z": 3.8, "scale": 1.0, "flipX": false},
				{"type": "prop_bar", "x": 4.6, "z": 4.7, "scale": 1.08, "flipX": false},
				{"type": "prop_barrels", "x": 2.4, "z": 8.4, "scale": 0.98, "flipX": false},
				{"type": "prop_chest", "x": 2.1, "z": 10.2, "scale": 0.96, "flipX": false},
				{"type": "prop_table", "x": 7.2, "z": 8.2, "scale": 1.02, "flipX": false},
				{"type": "prop_table", "x": 9.2, "z": 10.4, "scale": 1.0, "flipX": true},
				{"type": "prop_table", "x": 10.9, "z": 3.1, "scale": 0.95, "flipX": false},
			]
			surfaces_arr = [
				{"gx": 3, "gz": 8, "type": "oil"},
				{"gx": 3, "gz": 9, "type": "oil"},
				{"gx": 2, "gz": 9, "type": "oil"},
			]
			triggers_arr = [{"gx": 3, "gz": 10, "type": "trap"}]
			mechs_arr = [{"gx": 5, "gz": 4, "type": "lever", "linkId": "tavern_backroom", "activated": false}]
			roofs_arr = [{"x0": 1, "z0": 1, "x1": 13, "z1": 12, "layer": 0, "style": "roof_shingle", "overhang": 0.35}]
			spawns = [[6, 6], [8, 7]]

		"dungeon":
			for x in range(2, 12):
				var op_n: String = "win_stone" if (x == 4 or x == 9) else "solid"
				walls_arr.append(_make_wall(x, 1, "N", 0, "crypt", op_n, false, (x == 3 or x == 7 or x == 10)))
			for z in range(1, 6):
				var op_w: String = "cracked_wall" if z == 2 else ("win_stone" if z == 3 else "solid")
				walls_arr.append(_make_wall(2, z, "W", 0, "crypt", op_w, false, z == 4))
			for z in range(1, 6):
				walls_arr.append(_make_wall(12, z, "W", 0, "crypt", "win_stone" if z == 3 else "solid", false))
			for x in range(2, 12):
				var op_s: String = "door_iron" if (x == 6 or x == 7) else ("win_stone" if (x == 4 or x == 9) else "solid")
				walls_arr.append(_make_wall(x, 6, "N", 0, "crypt", op_s, x == 7, false, "dungeon_gate" if x == 6 else ""))
			walls_arr.append(_make_wall(4, 5, "N", 1, "crypt", "parapet_stone"))
			walls_arr.append(_make_wall(5, 5, "N", 1, "crypt", "parapet_stone"))

			bridges_arr = [
				{"cx": 7.0, "cz": 8.2, "dir": "NS", "length": 4.3, "width": 2.35, "style": "bridge_stone", "baseY": 0.28, "archH": 0.34},
			]
			decks_arr = [
				{"x0": 3.2, "z0": 1.0, "x1": 10.8, "z1": 4.8, "layer": 1, "style": "dungeon", "stilts": false},
				{"x0": 5.2, "z0": 1.0, "x1": 8.8, "z1": 2.8, "layer": 2, "style": "marble", "stilts": false},
			]
			stairs_arr = [
				{"x": 6.5, "z": 5.3, "layer": 1, "style": "stair_stone", "dirIdx": 0},
				{"x": 7.5, "z": 5.3, "layer": 1, "style": "stair_stone", "dirIdx": 0},
				{"x": 7.0, "z": 3.3, "layer": 2, "style": "stair_stone", "dirIdx": 0},
			]
			ladders_arr = [
				{"x": 3.15, "z": 3.4, "dir": "W", "layer": 1, "style": "ladder_wood"},
			]
			props_arr = [
				{"type": "prop_altar", "x": 7.0, "z": 1.9, "scale": 1.12, "flipX": false},
				{"type": "prop_brazier", "x": 4.7, "z": 2.7, "scale": 1.0, "flipX": false},
				{"type": "prop_brazier", "x": 9.3, "z": 2.7, "scale": 1.0, "flipX": true},
				{"type": "prop_pillar", "x": 3.7, "z": 4.4, "scale": 1.05, "flipX": false},
				{"type": "prop_pillar", "x": 10.3, "z": 4.4, "scale": 1.05, "flipX": true},
				{"type": "prop_chest", "x": 9.9, "z": 2.1, "scale": 0.95, "flipX": false},
				{"type": "prop_rubble", "x": 2.5, "z": 6.6, "scale": 1.05, "flipX": false},
				{"type": "prop_rubble", "x": 11.4, "z": 10.4, "scale": 1.12, "flipX": true},
			]
			surfaces_arr = [
				{"gx": 5, "gz": 4, "type": "oil"},
				{"gx": 6, "gz": 4, "type": "oil"},
				{"gx": 9, "gz": 10, "type": "ice"},
				{"gx": 10, "gz": 10, "type": "ice"},
			]
			triggers_arr = [{"gx": 7, "gz": 4, "type": "ambush"}]
			mechs_arr = [
				{"gx": 4, "gz": 9, "type": "pressure_plate", "linkId": "dungeon_gate", "activated": false},
				{"gx": 9, "gz": 4, "type": "lever", "linkId": "dungeon_gate", "activated": false},
			]
			spawns = [[6, 11], [8, 11]]

		"forest":
			bridges_arr = [
				{"cx": 6.8, "cz": 7.2, "dir": "NS", "length": 4.8, "width": 2.15, "style": "bridge_wood", "baseY": 0.34, "archH": 0.44},
			]
			decks_arr = [
				{"x0": 9.5, "z0": 9.5, "x1": 13.35, "z1": 13.35, "layer": 1, "style": "wood", "stilts": true},
			]
			walls_arr = [
				_make_wall(10, 10, "N", 1, "plaster", "win_tavern"),
				_make_wall(11, 10, "N", 1, "plaster", "door_wood", false, true),
				_make_wall(12, 10, "N", 1, "plaster", "win_tavern"),
				_make_wall(10, 10, "W", 1, "plaster", "solid"),
				_make_wall(10, 11, "W", 1, "plaster", "door_wood", true),
				_make_wall(10, 12, "W", 1, "plaster", "solid"),
				_make_wall(10, 13, "N", 1, "plaster", "solid"),
				_make_wall(11, 13, "N", 1, "plaster", "win_tavern"),
				_make_wall(12, 13, "N", 1, "plaster", "solid"),
				_make_wall(13, 10, "W", 1, "plaster", "solid"),
				_make_wall(13, 11, "W", 1, "plaster", "win_tavern"),
				_make_wall(13, 12, "W", 1, "plaster", "solid"),
			]
			stairs_arr = [
				{"x": 8.7, "z": 11.0, "layer": 1, "style": "stair_wood", "dirIdx": 1},
			]
			ladders_arr = [
				{"x": 9.45, "z": 12.1, "dir": "W", "layer": 1, "style": "ladder_vine"},
			]
			decals_arr = [
				{"type": "decal_leaves", "x": 3.9, "z": 10.4, "scale": 2.5, "rotY": 0.4},
				{"type": "decal_leaves", "x": 10.6, "z": 3.2, "scale": 2.7, "rotY": 1.1},
				{"type": "decal_lily", "x": 3.1, "z": 8.3, "scale": 1.7, "rotY": 0.2},
				{"type": "decal_lily", "x": 10.2, "z": 6.1, "scale": 1.55, "rotY": 1.6},
			]
			props_arr = [
				{"type": "prop_pine", "x": 1.9, "z": 2.0, "scale": 1.16, "flipX": false},
				{"type": "prop_pine", "x": 3.8, "z": 2.7, "scale": 0.96, "flipX": true},
				{"type": "prop_maple", "x": 3.4, "z": 10.8, "scale": 1.12, "flipX": false},
				{"type": "prop_ginkgo", "x": 11.2, "z": 2.6, "scale": 1.18, "flipX": false},
				{"type": "prop_boulder", "x": 1.8, "z": 4.9, "scale": 1.08, "flipX": false},
				{"type": "prop_lantern", "x": 5.6, "z": 5.1, "scale": 0.95, "flipX": false},
				{"type": "prop_lantern", "x": 8.0, "z": 9.2, "scale": 0.95, "flipX": true},
				{"type": "prop_shrine", "x": 4.5, "z": 4.1, "scale": 1.02, "flipX": false},
				{"type": "prop_table", "x": 11.3, "z": 11.6, "scale": 0.92, "flipX": false},
			]
			triggers_arr = [{"gx": 6, "gz": 10, "type": "shadow"}]
			roofs_arr = [{"x0": 10, "z0": 10, "x1": 13, "z1": 13, "layer": 1, "style": "roof_shingle", "overhang": 0.34}]
			spawns = [[6, 7], [7, 10]]

		_:
			# desert
			decks_arr = [
				{"x0": 7.75, "z0": 0.75, "x1": 13.25, "z1": 5.25, "layer": 1, "style": "sandstone", "stilts": false},
				{"x0": 9.4, "z0": 1.6, "x1": 12.2, "z1": 3.9, "layer": 2, "style": "marble", "stilts": false},
			]
			stairs_arr = [
				{"x": 7.0, "z": 3.4, "layer": 1, "style": "stair_stone", "dirIdx": 1},
				{"x": 8.8, "z": 3.0, "layer": 2, "style": "stair_stone", "dirIdx": 1},
			]
			for x in range(8, 13):
				var op_n: String = "win_stone" if (x == 9 or x == 11) else "solid"
				walls_arr.append(_make_wall(x, 1, "N", 1, "stone", op_n, false, (x == 8 or x == 10 or x == 12)))
			for z in range(1, 5):
				var op_w: String = "door_wood" if z == 3 else ("win_stone" if z == 2 else "solid")
				walls_arr.append(_make_wall(8, z, "W", 1, "stone", op_w, z == 3))
			for x in range(8, 13):
				walls_arr.append(_make_wall(x, 5, "N", 1, "stone", "win_stone" if x == 10 else "solid", false))
			for z in range(1, 5):
				walls_arr.append(_make_wall(13, z, "W", 1, "stone", "win_stone" if (z == 2 or z == 4) else "solid", false))
			decals_arr = [
				{"type": "decal_lily", "x": 4.2, "z": 8.3, "scale": 1.65, "rotY": 0.3},
				{"type": "decal_rug", "x": 10.7, "z": 2.8, "scale": 2.1, "rotY": 0.0},
			]
			props_arr = [
				{"type": "prop_palm", "x": 2.2, "z": 6.2, "scale": 1.14, "flipX": false},
				{"type": "prop_palm", "x": 6.4, "z": 9.8, "scale": 1.02, "flipX": true},
				{"type": "prop_palm", "x": 2.4, "z": 10.6, "scale": 0.94, "flipX": false},
				{"type": "prop_obelisk", "x": 10.8, "z": 9.6, "scale": 1.12, "flipX": false},
				{"type": "prop_obelisk", "x": 3.0, "z": 2.6, "scale": 0.98, "flipX": true},
				{"type": "prop_brazier", "x": 8.4, "z": 2.2, "scale": 0.96, "flipX": false},
				{"type": "prop_brazier", "x": 8.4, "z": 4.4, "scale": 0.96, "flipX": true},
				{"type": "prop_altar", "x": 10.8, "z": 2.7, "scale": 1.05, "flipX": false},
				{"type": "prop_chest", "x": 11.8, "z": 4.5, "scale": 0.96, "flipX": false},
				{"type": "prop_rubble", "x": 6.1, "z": 6.1, "scale": 1.05, "flipX": false},
			]
			surfaces_arr = [
				{"gx": 8, "gz": 7, "type": "oil"},
				{"gx": 9, "gz": 7, "type": "oil"},
			]
			triggers_arr = [{"gx": 7, "gz": 4, "type": "trap"}]
			spawns = [[6, 7], [7, 8]]

	var payload: Dictionary = {
		"format": SUPPORTED_FORMAT,
		"biome": biome_key,
		"map_size_tiles": [14, 14],
		"grid_unit_ft": 5,
		"walls": walls_arr,
		"decks": decks_arr,
		"connectors": stairs_arr,
		"bridges": bridges_arr,
		"ladders": ladders_arr,
		"free_props": props_arr,
		"free_decals": decals_arr,
		"surfaces": surfaces_arr,
		"triggers": triggers_arr,
		"mechanisms": mechs_arr,
		"roofs": roofs_arr,
		"hero_spawns": spawns,
	}
	return from_dict(payload)

# =========================================================================
# 3D HEIGHT FIELD, WATER, STAIRS & MULTI-LAYER A* PATHFINDING
# =========================================================================
func is_in_bounds(gp: Vector2i) -> bool:
	return gp.x >= 0 and gp.y >= 0 and gp.x < map_size.x and gp.y < map_size.y

func sample_terrain_height(wx: float, wz: float) -> float:
	match biome:
		"tavern", "forge_town", "arcane_temple":
			return 0.22
		"snow_polar":
			var dist_s: float = absf(wz - (8.2 + sin(wx * 0.42) * 0.90))
			var hs: float = 0.26
			if dist_s < 1.8:
				var ts: float = maxf(0.0, 1.0 - dist_s / 1.8)
				hs -= ts * ts * (3.0 - 2.0 * ts) * 0.72
			return hs
		"volcano_planar":
			var dist_v: float = absf(wz - (8.2 + sin(wx * 0.45) * 0.95))
			var hv: float = 0.26
			if dist_v < 1.85:
				var tv: float = maxf(0.0, 1.0 - dist_v / 1.85)
				hv -= tv * tv * (3.0 - 2.0 * tv) * 0.74
			return hv
		"dungeon":
			var dist_c: float = absf(wz - (8.4 + sin(wx * 0.42) * 1.05))
			var h: float = 0.24
			if dist_c < 1.8:
				var t: float = maxf(0.0, 1.0 - dist_c / 1.8)
				h -= t * t * (3.0 - 2.0 * t) * 0.72
			return h
		"forest":
			var river_z: float = 7.2 + sin(wx * 0.46) * 1.65 + cos(wx * 0.22) * 0.65
			var dist_river: float = absf(wz - river_z)
			var hill_h: float = maxf(0.0, 1.0 - Vector2((wx - 2.6) * 0.78, (wz - 2.4) * 0.85).length() / 4.2)
			var h: float = 0.26 + hill_h * hill_h * (3.0 - 2.0 * hill_h) * 1.22
			if dist_river < 2.2:
				var t: float = maxf(0.0, 1.0 - dist_river / 2.2)
				h -= t * t * (3.0 - 2.0 * t) * 0.82
			return h
		_:
			# desert
			var dist_lagoon: float = Vector2((wx - 4.4) * 0.85, (wz - 8.4) * 1.15).length()
			var dune: float = sin(wx * 0.52 + wz * 0.35) * 0.24 + maxf(0.0, 1.0 - Vector2(wx - 11.5, wz - 11.2).length() / 4.2) * 0.72
			var h: float = 0.28 + dune
			if dist_lagoon < 3.1:
				var t: float = maxf(0.0, 1.0 - dist_lagoon / 3.1)
				h -= t * t * (3.0 - 2.0 * t) * 0.88
			return h

func get_deck_height_at(wx: float, wz: float) -> float:
	var best: float = -99.0
	for d in decks:
		var x0: float = float(d.get("x0", 0.0))
		var x1: float = float(d.get("x1", 0.0))
		var z0: float = float(d.get("z0", 0.0))
		var z1: float = float(d.get("z1", 0.0))
		if wx >= x0 and wx <= x1 and wz >= z0 and wz <= z1:
			var layer: float = float(d.get("layer", 1))
			best = maxf(best, 0.22 + layer * LAYER_H)
	return best

func get_bridge_height_at(wx: float, wz: float) -> float:
	var best: float = -99.0
	for b in bridges:
		var cx: float = float(b.get("cx", 0.0))
		var cz: float = float(b.get("cz", 0.0))
		var length: float = float(b.get("length", 4.0))
		var width: float = float(b.get("width", 2.2))
		var bdir: String = str(b.get("dir", "NS"))
		var base_y: float = float(b.get("baseY", 0.28))
		var arch_h: float = float(b.get("archH", 0.35))
		var along: float = (wz - cz) if bdir == "NS" else (wx - cx)
		var across: float = absf(wx - cx) if bdir == "NS" else absf(wz - cz)
		if absf(along) <= length * 0.52 and across <= width * 0.52:
			var u: float = clampf((along + length * 0.5) / maxf(0.01, length), 0.0, 1.0)
			best = maxf(best, base_y + sin(u * PI) * arch_h)
	return best

func get_surface_height_world(wx: float, wz: float) -> float:
	return maxf(sample_terrain_height(wx, wz), maxf(get_deck_height_at(wx, wz), get_bridge_height_at(wx, wz)))

func get_walkable_height_at(gp: Vector2i) -> float:
	return maxf(get_surface_height_world(float(gp.x) + 0.5, float(gp.y) + 0.5), WATER_Y - 0.12)

func is_deep_water_at(wx: float, wz: float) -> bool:
	if biome in ["tavern", "forge_town", "arcane_temple"]:
		return false
	var deck_or_bridge: float = maxf(get_deck_height_at(wx, wz), get_bridge_height_at(wx, wz))
	return deck_or_bridge <= WATER_Y and (WATER_Y - sample_terrain_height(wx, wz)) > 0.34

func is_shallow_water_at(wx: float, wz: float) -> bool:
	if biome in ["tavern", "forge_town", "arcane_temple"]:
		return false
	var deck_or_bridge: float = maxf(get_deck_height_at(wx, wz), get_bridge_height_at(wx, wz))
	var depth: float = WATER_Y - sample_terrain_height(wx, wz)
	return deck_or_bridge <= WATER_Y and depth > 0.02 and depth <= 0.34

func has_stair_or_ladder_at(gp: Vector2i) -> bool:
	var cx: float = float(gp.x) + 0.5
	var cz: float = float(gp.y) + 0.5
	for s in connectors:
		if absf(float(s.get("x", -99.0)) - cx) < 0.72 and absf(float(s.get("z", -99.0)) - cz) < 0.72:
			return true
	for l in ladders:
		if absf(float(l.get("x", -99.0)) - cx) < 0.85 and absf(float(l.get("z", -99.0)) - cz) < 0.85:
			return true
	return false

func get_cell_elevation(gp: Vector2i) -> float:
	return get_walkable_height_at(gp) / LAYER_H * 5.0

func is_edge_blocked(from_cell: Vector2i, to_cell: Vector2i, for_sight: bool = false) -> bool:
	var diff: Vector2i = to_cell - from_cell
	if absi(diff.x) + absi(diff.y) != 1:
		return false
	for w in walls:
		if bool(w.get("destroyed", false)):
			continue
		var wx: int = int(w.get("x", 0))
		var wz: int = int(w.get("z", 0))
		var wdir: String = str(w.get("dir", "N")).to_upper()
		if not _wall_separates(wx, wz, wdir, from_cell, to_cell):
			continue
		var opening: String = str(w.get("opening", "solid"))
		if opening == "door_wood" or opening == "door_iron" or opening.contains("door") or opening.contains("gate") or opening.contains("portal"):
			if bool(w.get("doorOpen", false)):
				continue
			return true
		if opening == "win_tavern" or opening == "win_stone" or opening.contains("window") or opening.contains("rift"):
			if for_sight:
				continue
			return true
		if opening == "fence_wood" or opening == "parapet_stone" or opening == "parapet_sand":
			if for_sight:
				continue
			return true
		return true
	return false

func can_walk_to(from_cell: Vector2i, to_cell: Vector2i) -> int:
	## 返回移动消耗（5 或 10 ft）；不可通行返回 -1
	if not is_in_bounds(to_cell):
		return -1
	if is_edge_blocked(from_cell, to_cell, false):
		return -1
	var wx: float = float(to_cell.x) + 0.5
	var wz: float = float(to_cell.y) + 0.5
	if is_deep_water_at(wx, wz):
		return -1
	var ha: float = get_walkable_height_at(from_cell)
	var hb: float = get_walkable_height_at(to_cell)
	if absf(hb - ha) > 0.48:
		if not (has_stair_or_ladder_at(from_cell) or has_stair_or_ladder_at(to_cell)):
			return -1
	var sf: String = str(surfaces.get(to_cell, ""))
	var is_difficult: bool = (sf == "oil" or sf == "ice" or sf == "fire" or sf == "vines" or sf.begins_with("surf_") or is_shallow_water_at(wx, wz))
	return 10 if is_difficult else 5

func find_path_3d(start_cell: Vector2i, goal_cell: Vector2i, blocked_cells: Dictionary = {}, ally_cells: Dictionary = {}) -> Dictionary:
	## 3D 多层 A* 寻路（友军格可穿过不可停留，敌军格不可穿过），返回 {"ok": bool, "path": Array[Vector2i], "cost_ft": int}
	if start_cell == goal_cell:
		return {"ok": true, "path": [] as Array[Vector2i], "cost_ft": 0}
	if not is_in_bounds(goal_cell) or blocked_cells.has(goal_cell) or ally_cells.has(goal_cell):
		return {"ok": false, "path": [] as Array[Vector2i], "cost_ft": 0}

	var open: Array[Dictionary] = [{"cell": start_cell, "g": 0, "f": (absi(goal_cell.x - start_cell.x) + absi(goal_cell.y - start_cell.y)) * 5}]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_cell: 0}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	while not open.is_empty():
		var best_idx: int = 0
		var best_f: int = int(open[0]["f"])
		for i in range(1, open.size()):
			var fi: int = int(open[i]["f"])
			if fi < best_f:
				best_f = fi
				best_idx = i
		var cur_item: Dictionary = open[best_idx]
		open.remove_at(best_idx)
		var cur: Vector2i = cur_item["cell"] as Vector2i
		if cur == goal_cell:
			var rev_path: Array[Vector2i] = []
			var k: Vector2i = cur
			while k != start_cell:
				rev_path.append(k)
				k = came_from[k] as Vector2i
			rev_path.reverse()
			return {"ok": true, "path": rev_path, "cost_ft": int(g_score[cur])}

		var cur_g: int = int(g_score.get(cur, 999999))
		for d in dirs:
			var nxt: Vector2i = cur + d
			if nxt != goal_cell and blocked_cells.has(nxt):
				continue
			var step_cost: int = can_walk_to(cur, nxt)
			if step_cost < 0:
				continue
			var ng: int = cur_g + step_cost
			if ng < int(g_score.get(nxt, 999999)):
				came_from[nxt] = cur
				g_score[nxt] = ng
				var h: int = (absi(goal_cell.x - nxt.x) + absi(goal_cell.y - nxt.y)) * 5
				open.append({"cell": nxt, "g": ng, "f": ng + h})

	return {"ok": false, "path": [] as Array[Vector2i], "cost_ft": 0}

func toggle_door_near(cell: Vector2i) -> Dictionary:
	for i in range(walls.size()):
		var w: Dictionary = walls[i]
		var op: String = str(w.get("opening", "solid"))
		if not (op == "door_wood" or op == "door_iron" or op.contains("door") or op.contains("gate") or op.contains("portal")):
			continue
		var wx: int = int(w.get("x", 0))
		var wz: int = int(w.get("z", 0))
		if absi(wx - cell.x) <= 1 and absi(wz - cell.y) <= 1:
			var new_open: bool = not bool(w.get("doorOpen", false))
			w["doorOpen"] = new_open
			walls[i] = w
			return {"toggled": true, "open": new_open, "x": wx, "z": wz, "dir": str(w.get("dir", "N")), "wall_index": i}
	return {"toggled": false}

func has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var x1: int = to_cell.x
	var y1: int = to_cell.y
	if x0 == x1 and y0 == y1:
		return true
	var dx: int = absi(x1 - x0)
	var dy: int = absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var cx: int = x0
	var cy: int = y0
	var guard: int = 0
	while (cx != x1 or cy != y1) and guard < 64:
		guard += 1
		var prev := Vector2i(cx, cy)
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			cx += sx
			var step_x := Vector2i(cx, cy)
			if is_edge_blocked(prev, step_x, true):
				return false
			prev = step_x
		if e2 < dx:
			err += dx
			cy += sy
			var step_y := Vector2i(cx, cy)
			if is_edge_blocked(prev, step_y, true):
				return false
		if Vector2i(cx, cy) != to_cell and str(surfaces.get(Vector2i(cx, cy), "")) == "steam":
			return false
	return true


func has_half_cover_between(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	## 检查两点之间是否隔着半掩体护栏（fence_wood / parapet_stone / parapet_sand）或掩体家具
	if from_cell == to_cell:
		return false
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var x1: int = to_cell.x
	var y1: int = to_cell.y
	var dx: int = absi(x1 - x0)
	var dy: int = absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var cx: int = x0
	var cy: int = y0
	var guard: int = 0
	while (cx != x1 or cy != y1) and guard < 64:
		guard += 1
		var prev := Vector2i(cx, cy)
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			cx += sx
			if _edge_has_half_cover(prev, Vector2i(cx, cy)):
				return true
			prev = Vector2i(cx, cy)
		if e2 < dx:
			err += dx
			cy += sy
			if _edge_has_half_cover(prev, Vector2i(cx, cy)):
				return true
		var cur_gp := Vector2i(cx, cy)
		if cur_gp != from_cell and cur_gp != to_cell and _cell_has_cover_prop(cur_gp):
			return true
	return false

func _edge_has_half_cover(a: Vector2i, b: Vector2i) -> bool:
	for w in walls:
		if bool(w.get("destroyed", false)):
			continue
		var op: String = str(w.get("opening", "solid"))
		if op != "fence_wood" and op != "parapet_stone" and op != "parapet_sand":
			continue
		if _wall_separates(int(w.get("x", 0)), int(w.get("z", 0)), str(w.get("dir", "N")).to_upper(), a, b):
			return true
	return false

func _cell_has_cover_prop(gp: Vector2i) -> bool:
	var cx: float = float(gp.x) + 0.5
	var cz: float = float(gp.y) + 0.5
	for pr in free_props:
		var ptype: String = str(pr.get("type", ""))
		if ptype in ["prop_table", "prop_bar", "prop_barrels", "prop_pillar", "prop_boulder", "prop_altar", "prop_hearth", "prop_bookshelf", "prop_rubble", "prop_obelisk"]:
			if absf(float(pr.get("x", -99.0)) - cx) < 0.65 and absf(float(pr.get("z", -99.0)) - cz) < 0.65:
				return true
	return false

func apply_fire_reaction(center: Vector2i, radius_tiles: int) -> Array[String]:
	var triggered: Array[String] = []
	for dz in range(-radius_tiles, radius_tiles + 1):
		for dx in range(-radius_tiles, radius_tiles + 1):
			if dx * dx + dz * dz > radius_tiles * radius_tiles:
				continue
			var gp := Vector2i(center.x + dx, center.y + dz)
			if not is_in_bounds(gp):
				continue
			var cur: String = str(surfaces.get(gp, ""))
			if cur == "oil":
				surfaces[gp] = "fire"
				if not triggered.has("oil_ignite"):
					triggered.append("oil_ignite")
			elif cur == "water" or cur == "ice" or is_shallow_water_at(float(gp.x) + 0.5, float(gp.y) + 0.5):
				surfaces[gp] = "steam"
				if not triggered.has("steam_evap"):
					triggered.append("steam_evap")
			elif absi(dx) + absi(dz) <= 1 and cur.is_empty():
				surfaces[gp] = "fire"
	return triggered

func trigger_mechanism_at(cell: Vector2i, allow_lever: bool = true) -> Dictionary:
	for i in range(mechanisms.size()):
		var m: Dictionary = mechanisms[i]
		var mg := Vector2i(int(m.get("gx", -99)), int(m.get("gz", -99)))
		var mtype: String = str(m.get("type", "lever"))
		var dist := maxi(absi(mg.x - cell.x), absi(mg.y - cell.y))
		var hit := (mg == cell) if mtype == "pressure_plate" else (allow_lever and dist <= 1)
		if not hit:
			continue
		var now_act: bool = not bool(m.get("activated", false))
		m["activated"] = now_act
		mechanisms[i] = m
		var link_id: String = str(m.get("linkId", ""))
		var toggled_doors: int = 0
		if not link_id.is_empty():
			for wi in range(walls.size()):
				var w: Dictionary = walls[wi]
				if str(w.get("linkId", "")) == link_id:
					w["doorOpen"] = now_act
					walls[wi] = w
					toggled_doors += 1
		return {
			"triggered": true,
			"index": i,
			"type": mtype,
			"activated": now_act,
			"link_id": link_id,
			"toggled_doors": toggled_doors,
			"cell": mg,
		}
	return {"triggered": false}

func is_wall_destructible(w: Dictionary) -> bool:
	if bool(w.get("destroyed", false)):
		return false
	var op: String = str(w.get("opening", "solid"))
	return op == "barricade_wood" or op == "cracked_wall"

func find_destructible_wall_near(cell: Vector2i, max_dist: int = 1) -> int:
	for i in range(walls.size()):
		var w: Dictionary = walls[i]
		if not is_wall_destructible(w):
			continue
		var wx: int = int(w.get("x", 0))
		var wz: int = int(w.get("z", 0))
		if maxi(absi(wx - cell.x), absi(wz - cell.y)) <= max_dist:
			return i
	return -1

func damage_destructible_wall(wall_index: int, dmg: int) -> Dictionary:
	if wall_index < 0 or wall_index >= walls.size():
		return {"ok": false}
	var w: Dictionary = walls[wall_index]
	if not is_wall_destructible(w):
		return {"ok": false}
	var op: String = str(w.get("opening", "barricade_wood"))
	var max_hp: int = int(w.get("maxHp", 15 if op == "barricade_wood" else 20))
	var cur_hp: int = int(w.get("hp", max_hp))
	cur_hp = maxi(0, cur_hp - maxi(1, dmg))
	w["hp"] = cur_hp
	var destroyed := cur_hp <= 0
	if destroyed:
		w["destroyed"] = true
	walls[wall_index] = w
	return {
		"ok": true,
		"name": "木质路障" if op == "barricade_wood" else "裂纹石墙",
		"hp": cur_hp,
		"max_hp": max_hp,
		"destroyed": destroyed,
		"cell": Vector2i(int(w.get("x", 0)), int(w.get("z", 0))),
	}

func apply_vine_zone(cells: Array[Vector2i]) -> void:
	for gp in cells:
		if is_in_bounds(gp):
			surfaces[gp] = "vines"

func clear_surface_type(stype: String) -> int:
	var removed := 0
	var keys := surfaces.keys()
	for k in keys:
		if str(surfaces[k]) == stype:
			surfaces.erase(k)
			removed += 1
	return removed

static func _wall_separates(wx: int, wz: int, dir: String, a: Vector2i, b: Vector2i) -> bool:
	if dir == "N":
		if a.x == wx and b.x == wx:
			return (a.y == wz - 1 and b.y == wz) or (a.y == wz and b.y == wz - 1)
	elif dir == "W":
		if a.y == wz and b.y == wz:
			return (a.x == wx - 1 and b.x == wx) or (a.x == wx and b.x == wx - 1)
	return false

static func _copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item in (raw as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out
