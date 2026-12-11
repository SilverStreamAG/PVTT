extends RefCounted
class_name PvttHD2DTextures
## 程序化像素风材质工厂（Strict Nearest-Neighbor · Gilded Miniature Diorama）
## 为 3D HD-2D 战棋场景生成低分辨率清晰像素纹理（木板、地牢石砖、森林草地、沙漠砂岩、木骨泥墙、红地毯等）。

static var _cache: Dictionary = {}

static func get_material(kind: String, uv_scale: Vector3 = Vector3.ONE, roughness: float = 0.85) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f_%.2f" % [kind, uv_scale.x, uv_scale.y, roughness]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D

	var tex := _get_texture(kind)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = uv_scale
	mat.roughness = roughness
	mat.metallic = 0.05
	if kind == "window_glow":
		mat.emission_enabled = true
		mat.emission = Color("#FFB85C")
		mat.emission_energy_multiplier = 1.6
	elif kind == "hearth_fire":
		mat.emission_enabled = true
		mat.emission = Color("#FF6A1A")
		mat.emission_energy_multiplier = 2.4
	elif kind == "brass":
		mat.metallic = 0.72
		mat.roughness = 0.34
	_cache[key] = mat
	return mat

static func _get_texture(kind: String) -> ImageTexture:
	var tkey := "tex_" + kind
	if _cache.has(tkey):
		return _cache[tkey] as ImageTexture

	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)

	match kind:
		"floor_tavern":
			_fill_planks(img, Color("#734E30"), Color("#5E3E24"), Color("#3B2413"), rng)
		"deck_mahogany":
			_fill_planks(img, Color("#5E3220"), Color("#4C2617"), Color("#2B130B"), rng)
		"floor_dungeon":
			_fill_stones(img, Color("#3E3D45"), Color("#313038"), Color("#1C1B21"), Color("#334A34"), rng)
		"floor_forest":
			_fill_noise(img, Color("#3E5835"), Color("#314829"), Color("#516C3F"), Color("#4D3E2C"), rng)
		"floor_desert":
			_fill_noise(img, Color("#BC955E"), Color("#A8804A"), Color("#CFA870"), Color("#916B3C"), rng)
		"wall_wood":
			_fill_timber_wall(img, Color("#CCB894"), Color("#4E3420"), Color("#362314"), rng)
		"wall_dungeon":
			_fill_stones(img, Color("#52515A"), Color("#43424A"), Color("#232228"), Color("#3C4F3A"), rng)
		"wall_sandstone":
			_fill_stones(img, Color("#C9A36B"), Color("#B48D56"), Color("#805E34"), Color("#D6B57E"), rng)
		"door_wood":
			_fill_planks(img, Color("#724525"), Color("#5A341A"), Color("#2E190B"), rng)
			for x in range(sz):
				img.set_pixel(x, 7, Color("#2A2624"))
				img.set_pixel(x, 24, Color("#2A2624"))
			for y in range(14, 18):
				for x in range(24, 28):
					img.set_pixel(x, y, Color("#E8BC66"))
		"window_glow":
			img.fill(Color("#FFD384"))
			var half_sz: int = int(sz / 2.0)
			for i in range(sz):
				img.set_pixel(i, 0, Color("#3A2515"))
				img.set_pixel(i, sz - 1, Color("#3A2515"))
				img.set_pixel(0, i, Color("#3A2515"))
				img.set_pixel(sz - 1, i, Color("#3A2515"))
				img.set_pixel(i, half_sz, Color("#4A301B"))
				img.set_pixel(half_sz, i, Color("#4A301B"))
		"carpet_red":
			img.fill(Color("#822426"))
			var borders: Array[int] = [1, 2, sz - 2, sz - 3]
			for i in range(sz):
				for b: int in borders:
					img.set_pixel(i, b, Color("#D8A657"))
					img.set_pixel(b, i, Color("#D8A657"))
		"brass":
			_fill_noise(img, Color("#C69345"), Color("#B07E35"), Color("#E0B262"), Color("#8F6428"), rng)
		"walnut":
			_fill_planks(img, Color("#2A211A"), Color("#221A14"), Color("#16110D"), rng)
		"hearth_fire":
			_fill_noise(img, Color("#FF7A22"), Color("#E04210"), Color("#FFD25A"), Color("#A82208"), rng)
		"foliage":
			_fill_noise(img, Color("#2D4F2B"), Color("#234022"), Color("#3D6938"), Color("#1A301A"), rng)
		_:
			_fill_noise(img, Color("#5A4A3A"), Color("#4B3D30"), Color("#6B5846"), Color("#3A2E24"), rng)

	var tex := ImageTexture.create_from_image(img)
	_cache[tkey] = tex
	return tex

static func _fill_planks(img: Image, c_a: Color, c_b: Color, seam: Color, rng: RandomNumberGenerator) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		var plank_idx: int = int(floor(float(y) / 8.0))
		var is_seam_h := (y % 8 == 0)
		var base := c_a if (plank_idx % 2 == 0) else c_b
		var split_x := (plank_idx * 13 + 7) % w
		for x in range(w):
			if is_seam_h or x == split_x:
				img.set_pixel(x, y, seam)
			else:
				var jitter := rng.randf_range(-0.04, 0.04)
				img.set_pixel(x, y, Color(
					clampf(base.r + jitter, 0.0, 1.0),
					clampf(base.g + jitter, 0.0, 1.0),
					clampf(base.b + jitter, 0.0, 1.0),
					1.0
				))

static func _fill_stones(img: Image, c_a: Color, c_b: Color, mortar: Color, accent: Color, rng: RandomNumberGenerator) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		var row: int = int(floor(float(y) / 8.0))
		var offset := (row % 2) * 8
		for x in range(w):
			if y % 8 == 0 or (x + offset) % 16 == 0:
				img.set_pixel(x, y, mortar)
			else:
				var pick := rng.randf()
				var col_idx: int = int(floor(float(x + offset) / 16.0))
				var base := c_a if (col_idx + row) % 2 == 0 else c_b
				if pick < 0.08:
					base = accent
				var j := rng.randf_range(-0.035, 0.035)
				img.set_pixel(x, y, Color(clampf(base.r + j, 0.0, 1.0), clampf(base.g + j, 0.0, 1.0), clampf(base.b + j, 0.0, 1.0), 1.0))

static func _fill_timber_wall(img: Image, plaster: Color, timber: Color, dark: Color, rng: RandomNumberGenerator) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var is_beam := (y < 4 or y >= h - 4 or x < 3 or x >= w - 3 or absi(x - y) <= 1)
			if is_beam:
				img.set_pixel(x, y, dark if (x == 0 or y == 0) else timber)
			else:
				var j := rng.randf_range(-0.03, 0.03)
				img.set_pixel(x, y, Color(clampf(plaster.r + j, 0.0, 1.0), clampf(plaster.g + j, 0.0, 1.0), clampf(plaster.b + j, 0.0, 1.0), 1.0))

static func _fill_noise(img: Image, c1: Color, c2: Color, c3: Color, c4: Color, rng: RandomNumberGenerator) -> void:
	var palette: Array[Color] = [c1, c2, c3, c4]
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var base: Color = palette[rng.randi_range(0, 3)]
			img.set_pixel(x, y, base)
