extends RigidBody3D
class_name Dice3DBody
## 单个 3D 物理多面骰：Cetus 工艺级四组件（光学宝石切面 + 做旧黄铜倒角 + 抛光立体金丝棱线 + 顶点宝石铆钉）+ 烫金纹样数字图集

signal settled(die: Dice3DBody, value: int)
signal bounced(impact_strength: float)

const GEM_SHADER := preload("res://shaders/gem_dice.gdshader")
static var _atlas_cache: Dictionary = {}

var sides: int = 20
var _faces: Array[Dictionary] = []
var _gem_mat: ShaderMaterial = null
var _is_settled: bool = false
var _settle_timer: float = 0.0
var _alive_timer: float = 0.0
var _last_bounce_time: float = -1.0

static func _get_atlas_texture(sides_key: int) -> Texture2D:
	if _atlas_cache.has(sides_key):
		return _atlas_cache[sides_key]
	var res_path := "res://assets/dice/atlas_d%d.png" % sides_key
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var loaded := load(res_path)
		if loaded is Texture2D:
			tex = loaded
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		var img := Image.new()
		if img.load(abs_path) == OK:
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		_atlas_cache[sides_key] = tex
	return tex

func setup(p_sides: int, theme_cfg: Dictionary) -> void:
	sides = p_sides
	mass = 1.15
	gravity_scale = 2.4
	linear_damp = 0.28
	angular_damp = 0.35
	contact_monitor = true
	max_contacts_reported = 4

	var pmat := PhysicsMaterial.new()
	pmat.bounce = 0.42
	pmat.friction = 0.52
	physics_material_override = pmat

	var data := DicePolyhedra.build(sides)
	_faces = data["faces"]
	var sides_key: int = int(data.get("sides_key", 20))

	# 1. 光学宝石切面（含 Cetus 烫金纹样数字图集与背面折射刻字）
	_gem_mat = ShaderMaterial.new()
	_gem_mat.shader = GEM_SHADER

	var c_dark: Color = theme_cfg.get("gem_dark", Color("#0b1838"))
	var c_body: Color = theme_cfg.get("gem_body", Color("#154f84"))
	var c_vein: Color = theme_cfg.get("gem_vein", Color("#28aec4"))
	var c_light: Color = theme_cfg.get("gem_light", Color("#b2f0df"))
	var c_brass: Color = theme_cfg.get("bevel_brass", Color("#B38A51"))
	var c_wire: Color = theme_cfg.get("wire_gold", Color("#F3CA86"))

	_gem_mat.set_shader_parameter("gem_dark", c_dark)
	_gem_mat.set_shader_parameter("gem_body", c_body)
	_gem_mat.set_shader_parameter("gem_vein", c_vein)
	_gem_mat.set_shader_parameter("gem_light", c_light)
	_gem_mat.set_shader_parameter("gem_core", maxf(0.25, float(data.get("gem_core", 0.99))))
	_gem_mat.set_shader_parameter("die_scale", float(data.get("die_scale", 0.65)))
	_gem_mat.set_shader_parameter("gem_frame", data.get("gem_frame", Basis.IDENTITY))
	_gem_mat.set_shader_parameter("gem_power", 0.12)

	var atlas_tex := _get_atlas_texture(sides_key)
	if atlas_tex != null:
		_gem_mat.set_shader_parameter("cetus_atlas", atlas_tex)

	var planes_raw: Array = data.get("planes", [])
	var back_u_raw: Array = data.get("back_u", [])
	var back_v_raw: Array = data.get("back_v", [])
	var padded_planes: Array[Vector4] = []
	var padded_bu: Array[Vector4] = []
	var padded_bv: Array[Vector4] = []
	for i in range(20):
		if i < planes_raw.size():
			padded_planes.append(planes_raw[i])
			padded_bu.append(back_u_raw[i])
			padded_bv.append(back_v_raw[i])
		else:
			padded_planes.append(Vector4(0.0, 1.0, 0.0, 10.0))
			padded_bu.append(Vector4.ZERO)
			padded_bv.append(Vector4.ZERO)
	_gem_mat.set_shader_parameter("plane_count", mini(planes_raw.size(), 20))
	_gem_mat.set_shader_parameter("gem_planes", padded_planes)
	_gem_mat.set_shader_parameter("gem_back_u", padded_bu)
	_gem_mat.set_shader_parameter("gem_back_v", padded_bv)

	var gem_inst := MeshInstance3D.new()
	gem_inst.name = "GemFacets"
	gem_inst.mesh = data["gem_mesh"]
	gem_inst.material_override = _gem_mat
	gem_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(gem_inst)

	# 2. 真实 3D 做旧黄铜倒角棱带 + 顶点盖片
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = c_brass
	brass_mat.metallic = 0.83
	brass_mat.roughness = 0.32
	var bevel_inst := MeshInstance3D.new()
	bevel_inst.name = "BrassBevel"
	bevel_inst.mesh = data["bevel_mesh"]
	bevel_inst.material_override = brass_mat
	bevel_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(bevel_inst)

	# 3. 真实 3D 凸起抛光金丝棱线
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = c_wire
	wire_mat.metallic = 0.82
	wire_mat.roughness = 0.21
	var wire_inst := MeshInstance3D.new()
	wire_inst.name = "GoldWire"
	wire_inst.mesh = data["wire_mesh"]
	wire_inst.material_override = wire_mat
	wire_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wire_inst)

	# 4. 真实 3D 顶点宝石铆钉
	var rivet_mat := StandardMaterial3D.new()
	rivet_mat.albedo_color = c_vein.lerp(Color.WHITE, 0.35)
	rivet_mat.metallic = 0.42
	rivet_mat.roughness = 0.19
	rivet_mat.clearcoat_enabled = true
	rivet_mat.clearcoat = 0.90
	rivet_mat.clearcoat_roughness = 0.12
	var rivet_inst := MeshInstance3D.new()
	rivet_inst.name = "CabochonRivets"
	rivet_inst.mesh = data["rivet_mesh"]
	rivet_inst.material_override = rivet_mat
	rivet_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rivet_inst)

	var col := CollisionShape3D.new()
	col.shape = data["shape"]
	add_child(col)

	body_entered.connect(_on_body_entered)

func pulse_gem_power(peak: float = 1.65, duration: float = 0.65) -> void:
	if _gem_mat == null:
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if _gem_mat:
			_gem_mat.set_shader_parameter("gem_power", v)
	, 0.12, peak, duration * 0.35)
	tw.tween_method(func(v: float) -> void:
		if _gem_mat:
			_gem_mat.set_shader_parameter("gem_power", v)
	, peak, 0.35, duration * 0.65)

func _on_body_entered(_body: Node) -> void:
	var spd := linear_velocity.length()
	if spd > 0.7 and (_alive_timer - _last_bounce_time) > 0.06:
		_last_bounce_time = _alive_timer
		bounced.emit(clampf(spd / 12.0, 0.15, 1.0))

func _physics_process(delta: float) -> void:
	_alive_timer += delta
	if _is_settled:
		return

	var lin := linear_velocity.length()
	var ang := angular_velocity.length()
	if (lin < 0.09 and ang < 0.14 and _alive_timer > 0.45) or _alive_timer > 3.2:
		_settle_timer += delta
		if _settle_timer >= 0.18 or _alive_timer > 3.2:
			_is_settled = true
			sleeping = true
			settled.emit(self, get_top_value())
	else:
		_settle_timer = 0.0

func get_top_value() -> int:
	if _faces.is_empty():
		return randi_range(1, sides)
	var best_val: int = _faces[0]["value"]
	var best_dot: float = 999.0 if sides == 4 else -999.0
	for f in _faces:
		var world_n: Vector3 = (global_transform.basis * f["normal"]).normalized()
		var d: float = world_n.dot(Vector3.UP)
		if sides == 4:
			if d < best_dot:
				best_dot = d
				best_val = f["value"]
		else:
			if d > best_dot:
				best_dot = d
				best_val = f["value"]
	return best_val
