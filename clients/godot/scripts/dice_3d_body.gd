extends RigidBody3D
class_name Dice3DBody
## 单个 3D 物理多面骰：真实物理弹跳 + Cinzel 碑铭体按内切圆比例光学居中刻字 + 停稳自动读取顶面点数

signal settled(die: Dice3DBody, value: int)
signal bounced(impact_strength: float)

const CINZEL_FONT := preload("res://assets/fonts/Cinzel-Bold.ttf")

var sides: int = 20
var _faces: Array[Dictionary] = []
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = theme_cfg["body"]
	mat.metallic = theme_cfg["metallic"]
	mat.roughness = theme_cfg["roughness"]
	if theme_cfg.has("emission") and theme_cfg["emission_energy"] > 0.0:
		mat.emission_enabled = true
		mat.emission = theme_cfg["emission"]
		mat.emission_energy_multiplier = theme_cfg["emission_energy"]
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.shape = data["shape"]
	add_child(col)

	# Inscribed-circle calibrated Cinzel Bold font sizes & optical vertical lift
	var font_sz := 32 if sides == 6 else (25 if sides == 12 else (22 if sides == 10 else 20))
	var opt_lift := 0.025 if (sides == 4 or sides == 8 or sides == 20) else (0.015 if sides == 12 else 0.0)

	for f in _faces:
		var lbl := Label3D.new()
		var val: int = f["value"]
		lbl.font = CINZEL_FONT
		lbl.text = str(val) + ("." if (sides == 10 or sides == 12 or sides == 20) and (val == 6 or val == 9) else "")
		lbl.font_size = font_sz
		lbl.pixel_size = 0.0072
		lbl.modulate = theme_cfg["ink"]
		lbl.outline_modulate = theme_cfg["outline"]
		lbl.outline_size = 5
		lbl.double_sided = false
		lbl.no_depth_test = false
		lbl.shaded = false

		var n: Vector3 = f["normal"].normalized()
		var u: Vector3 = f["up"].normalized()
		var right := u.cross(n).normalized()
		var ortho_up := n.cross(right).normalized()
		lbl.transform = Transform3D(Basis(right, ortho_up, n), f["center"] + n * 0.016 + ortho_up * opt_lift)
		add_child(lbl)

	body_entered.connect(_on_body_entered)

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
