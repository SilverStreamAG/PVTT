extends RigidBody3D
class_name Dice3DBody
## 单个 3D 物理多面骰：Cetus 风格 5 层光学宝石着色器 + 倒角金属棱边 + Cinzel 鎏金碑铭体刻字 + 停稳自动读取顶面点数

signal settled(die: Dice3DBody, value: int)
signal bounced(impact_strength: float)

const CINZEL_FONT := preload("res://assets/fonts/Cinzel-Bold.ttf")
const GEM_SHADER := preload("res://shaders/gem_dice.gdshader")

var sides: int = 20
var _faces: Array[Dictionary] = []
var _gem_mat: ShaderMaterial = null
var _is_settled: bool = false
var _settle_timer: float = 0.0
var _alive_timer: float = 0.0
var _last_bounce_time: float = -1.0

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

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = data["mesh"]
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_gem_mat = ShaderMaterial.new()
	_gem_mat.shader = GEM_SHADER

	var c_dark: Color = theme_cfg.get("gem_dark", Color("#051226"))
	var c_body: Color = theme_cfg.get("gem_body", theme_cfg.get("body", Color("#0C2C59")))
	var c_vein: Color = theme_cfg.get("gem_vein", theme_cfg.get("emission", Color("#1C8FB8")))
	var c_light: Color = theme_cfg.get("gem_light", Color("#ADEBFF"))
	var c_metal: Color = theme_cfg.get("edge_metal", Color("#D8B062"))
	var metal_str: float = float(theme_cfg.get("edge_metal_strength", 0.78))

	_gem_mat.set_shader_parameter("gem_dark", Vector3(c_dark.r, c_dark.g, c_dark.b))
	_gem_mat.set_shader_parameter("gem_body", Vector3(c_body.r, c_body.g, c_body.b))
	_gem_mat.set_shader_parameter("gem_vein", Vector3(c_vein.r, c_vein.g, c_vein.b))
	_gem_mat.set_shader_parameter("gem_light", Vector3(c_light.r, c_light.g, c_light.b))
	_gem_mat.set_shader_parameter("edge_metal_color", Vector3(c_metal.r, c_metal.g, c_metal.b))
	_gem_mat.set_shader_parameter("edge_metal_strength", metal_str)
	_gem_mat.set_shader_parameter("gem_core", maxf(0.25, float(data.get("inradius", 0.52)) * 1.15))
	_gem_mat.set_shader_parameter("gem_power", 0.28)

	var planes_raw: Array = data.get("planes", [])
	var padded_planes: Array[Vector4] = []
	for i in range(20):
		if i < planes_raw.size():
			padded_planes.append(planes_raw[i])
		else:
			padded_planes.append(Vector4(0.0, 1.0, 0.0, 10.0))
	_gem_mat.set_shader_parameter("plane_count", mini(planes_raw.size(), 20))
	_gem_mat.set_shader_parameter("gem_planes", padded_planes)

	mesh_inst.material_override = _gem_mat
	add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.shape = data["shape"]
	add_child(col)

	# Inscribed-circle calibrated Cinzel Bold gilded inlay numerals
	var font_sz := 32 if sides == 6 else (25 if sides == 12 else (22 if sides == 10 else 20))
	var opt_lift := 0.022 if (sides == 4 or sides == 8 or sides == 20) else (0.014 if sides == 12 else 0.0)

	for f in _faces:
		var lbl := Label3D.new()
		var val: int = f["value"]
		lbl.font = CINZEL_FONT
		lbl.text = str(val) + ("." if (sides == 10 or sides == 12 or sides == 20) and (val == 6 or val == 9) else "")
		lbl.font_size = font_sz
		lbl.pixel_size = 0.0068
		lbl.modulate = theme_cfg.get("ink", Color("#F6DF9C"))
		lbl.outline_modulate = theme_cfg.get("outline", Color("#120A04"))
		lbl.outline_size = 6
		lbl.double_sided = false
		lbl.no_depth_test = false
		lbl.shaded = false

		var n: Vector3 = f["normal"].normalized()
		var u: Vector3 = f["up"].normalized()
		var right := u.cross(n).normalized()
		var ortho_up := n.cross(right).normalized()
		lbl.transform = Transform3D(Basis(right, ortho_up, n), f["center"] + n * 0.009 + ortho_up * opt_lift)
		add_child(lbl)

	body_entered.connect(_on_body_entered)

func pulse_gem_power(peak: float = 1.65, duration: float = 0.65) -> void:
	if _gem_mat == null:
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if _gem_mat:
			_gem_mat.set_shader_parameter("gem_power", v)
	, 0.28, peak, duration * 0.35)
	tw.tween_method(func(v: float) -> void:
		if _gem_mat:
			_gem_mat.set_shader_parameter("gem_power", v)
	, peak, 0.55, duration * 0.65)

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
