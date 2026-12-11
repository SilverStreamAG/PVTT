class_name OrganicTerrainRenderer
extends ColorRect

const SHADER_PATH: String = "res://shaders/organic_terrain_blend.gdshader"
const GRASS_TEX_PATH: String = "res://assets/hi_bit/grounds/grass_seamless_256.png"
const COBBLE_TEX_PATH: String = "res://assets/hi_bit/grounds/cobble_seamless_256.png"
const DIRT_TEX_PATH: String = "res://assets/hi_bit/grounds/dirt_seamless_256.png"
const WATER_TEX_PATH: String = "res://assets/hi_bit/grounds/water_seamless_256.png"
const DUNGEON_TEX_PATH: String = "res://assets/hi_bit/grounds/dungeon_stone_seamless_256.png"

var _shader_material: ShaderMaterial = null
var _control_texture: ImageTexture = null
var _control_map_size: Vector2i = Vector2i.ZERO
var _use_dungeon_base: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_ensure_material()
	visible = false


func sync_from_document(doc: LevelDocumentV3, floor_idx: int = 0) -> void:
	if doc == null:
		visible = false
		return
	if floor_idx < 0 or floor_idx >= doc.get_floor_count():
		visible = false
		return
	if not _ensure_material():
		visible = false
		return

	var grid_size: Vector2i = doc.get_grid_size()
	var tile_size_px: int = maxi(int(doc.data.get("tile_size_px", 32)), 1)
	var image: Image = Image.create(grid_size.x, grid_size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var cells: Dictionary = doc.get_floor_cells(floor_idx)
	var floor_count: int = 0
	var dungeon_like_count: int = 0
	for key_var: Variant in cells.keys():
		var key: String = str(key_var)
		if typeof(cells[key_var]) != TYPE_DICTIONARY:
			continue
		var pos: Vector2i = _parse_cell_key(key)
		if pos.x < 0 or pos.y < 0 or pos.x >= grid_size.x or pos.y >= grid_size.y:
			continue
		var cell_data: Dictionary = cells[key_var] as Dictionary
		var terrain_name: String = str(cell_data.get("terrain", "")).strip_edges().to_lower()
		if terrain_name.is_empty() or _is_wall_terrain(terrain_name):
			continue
		floor_count += 1
		var packed: Color = _weights_from_terrain(terrain_name)
		if packed.g >= 0.7:
			dungeon_like_count += 1
		image.set_pixelv(pos, packed)

	_smooth_control_image(image)
	if floor_count <= 0:
		_use_dungeon_base = 0.0
	else:
		_use_dungeon_base = 1.0 if float(dungeon_like_count) / float(floor_count) > 0.45 else 0.0
	_update_control_texture(image)

	size = Vector2(float(grid_size.x * tile_size_px), float(grid_size.y * tile_size_px))
	custom_minimum_size = size
	position = Vector2.ZERO
	_control_map_size = grid_size
	_shader_material.set_shader_parameter("control_map", _control_texture)
	_shader_material.set_shader_parameter("map_pixel_size", size)
	_shader_material.set_shader_parameter("use_dungeon_base", _use_dungeon_base)
	visible = true


func has_valid_material() -> bool:
	return _shader_material != null and _shader_material.shader != null


func get_control_map_size() -> Vector2i:
	return _control_map_size


func get_control_texture() -> Texture2D:
	return _control_texture


func get_current_use_dungeon_base() -> float:
	return _use_dungeon_base


func _ensure_material() -> bool:
	if _shader_material != null and _shader_material.shader != null:
		return true
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader == null:
		push_error("OrganicTerrainRenderer: missing shader at %s" % SHADER_PATH)
		return false
	var grass_tex: Texture2D = _load_or_gen_ground(GRASS_TEX_PATH, "grass")
	var cobble_tex: Texture2D = _load_or_gen_ground(COBBLE_TEX_PATH, "cobble")
	var dirt_tex: Texture2D = _load_or_gen_ground(DIRT_TEX_PATH, "dirt")
	var water_tex: Texture2D = _load_or_gen_ground(WATER_TEX_PATH, "water")
	var dungeon_tex: Texture2D = _load_or_gen_ground(DUNGEON_TEX_PATH, "dungeon")
	if grass_tex == null or cobble_tex == null or dirt_tex == null or water_tex == null or dungeon_tex == null:
		push_error("OrganicTerrainRenderer: missing one or more seamless ground textures")
		return false
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = shader
	_shader_material.set_shader_parameter("tex_grass", grass_tex)
	_shader_material.set_shader_parameter("tex_cobble", cobble_tex)
	_shader_material.set_shader_parameter("tex_dirt", dirt_tex)
	_shader_material.set_shader_parameter("tex_water", water_tex)
	_shader_material.set_shader_parameter("tex_dungeon", dungeon_tex)
	material = _shader_material
	return true


func _update_control_texture(image: Image) -> void:
	if _control_texture == null:
		_control_texture = ImageTexture.create_from_image(image)
		return
	_control_texture.set_image(image)


func _weights_from_terrain(terrain_name: String) -> Color:
	var r: float = 0.0
	var g: float = 0.0
	var b: float = 0.0
	if terrain_name.contains("water"):
		r = 0.82
	if terrain_name.contains("stone") or terrain_name.contains("cobble") or terrain_name.contains("dungeon"):
		g = 0.78
	if terrain_name.contains("mud") or terrain_name.contains("dirt"):
		b = 0.82
	if terrain_name.contains("lava"):
		b = maxf(b, 0.55)
	return Color(r, g, b, 1.0)


func _smooth_control_image(image: Image) -> void:
	var src: Image = image.duplicate()
	var size_i: Vector2i = image.get_size()
	for y: int in range(size_i.y):
		for x: int in range(size_i.x):
			var center: Color = src.get_pixel(x, y)
			if center.a < 0.1:
				continue
			var total: Vector3 = Vector3.ZERO
			var count: int = 0
			for oy: int in range(-1, 2):
				for ox: int in range(-1, 2):
					var nx: int = x + ox
					var ny: int = y + oy
					if nx < 0 or ny < 0 or nx >= size_i.x or ny >= size_i.y:
						continue
					var sample: Color = src.get_pixel(nx, ny)
					if sample.a < 0.1:
						continue
					total += Vector3(sample.r, sample.g, sample.b)
					count += 1
			if count <= 0:
				continue
			var avg: Vector3 = total / float(count)
			var blended: Vector3 = (Vector3(center.r, center.g, center.b) * 2.0 + avg) / 3.0
			image.set_pixel(x, y, Color(blended.x, blended.y, blended.z, center.a))


func _is_wall_terrain(terrain_name: String) -> bool:
	return terrain_name.contains("wall") or terrain_name == "cliff_face"


func _parse_cell_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	if parts.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[0]), int(parts[1]))

func _load_or_gen_ground(path: String, kind: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded: Texture2D = load(path) as Texture2D
		if loaded != null:
			return loaded
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("pvtt_ground_" + kind)
	var pal: Array[Color] = [Color("#3A3940"), Color("#2E2D34"), Color("#45444C"), Color("#232229")]
	match kind:
		"grass":
			pal = [Color("#3C5934"), Color("#314A2A"), Color("#4C6B3E"), Color("#283E22")]
		"cobble":
			pal = [Color("#6A6862"), Color("#575550"), Color("#7A7770"), Color("#43413D")]
		"dirt":
			pal = [Color("#6E5238"), Color("#5D442D"), Color("#7D5F43"), Color("#4A3522")]
		"water":
			pal = [Color("#1E5278"), Color("#184566"), Color("#286794"), Color("#133854")]
	for y in range(64):
		for x in range(64):
			var col: Color = pal[rng.randi_range(0, 3)]
			if (kind == "dungeon" or kind == "cobble") and (y % 16 == 0 or (x + (int(floor(float(y) / 16.0)) % 2) * 8) % 16 == 0):
				col = pal[3]
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
