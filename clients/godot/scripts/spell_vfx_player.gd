extends Control
class_name SpellVFXPlayer
## PVTT 数据驱动法术特效播放器（Godot 4）
## 仅读取 res://assets/vfx/spells/<spell_id>/<spell_id>_manifest.json 与通用灰白母版，
## 后续美术迭代只需替换对应 PNG 序列帧或调整 JSON 参数，无需改动代码。

signal spell_impact_triggered(spell_id: String, target_pos: Vector2)
signal spell_finished(spell_id: String)

const PALETTE_SHADER_PATH := "res://shaders/vfx_palette_ramp.gdshader"
const SPELL_ROOT := "res://assets/vfx/spells"

var _palette_shader: Shader
var _manifest_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _shake_target: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(PALETTE_SHADER_PATH):
		_palette_shader = load(PALETTE_SHADER_PATH)


func bind_shake_target(target: Control) -> void:
	_shake_target = target


func clear_cache() -> void:
	_manifest_cache.clear()
	_texture_cache.clear()


func play_spell(spell_id: String, caster_pos: Vector2 = Vector2.ZERO, target_pos: Vector2 = Vector2.ZERO) -> bool:
	var manifest := _load_manifest(spell_id)
	if manifest.is_empty():
		if _play_procedural_vfx(spell_id, caster_pos, target_pos):
			return true
		push_warning("SpellVFXPlayer: manifest not found for '%s'" % spell_id)
		return false

	# Fallback screen-relative positions when triggered directly from hotbar without manual targeting
	var sz := size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = get_viewport_rect().size
	if caster_pos == Vector2.ZERO:
		caster_pos = Vector2(sz.x * 0.56, sz.y * 0.58)
	if target_pos == Vector2.ZERO:
		var archetype: String = manifest.get("archetype", "")
		if archetype in ["melee_pillar_smite", "healing_aura", "self_buff"]:
			target_pos = Vector2(sz.x * 0.49, sz.y * 0.48)
		elif archetype == "radial_shockwave":
			target_pos = caster_pos
		else:
			target_pos = Vector2(sz.x * 0.44, sz.y * 0.52)

	var phases: Dictionary = manifest.get("phases", {})
	var impact_delay := 0.0

	if phases.has("cast"):
		var cast_cfg: Dictionary = phases["cast"]
		_spawn_cast_circle(cast_cfg, caster_pos if manifest.get("archetype", "") != "healing_aura" else target_pos)
		impact_delay = float(cast_cfg.get("duration_sec", 0.28)) * 0.72

	if phases.has("projectile"):
		var proj_cfg: Dictionary = phases["projectile"]
		var count: int = int(proj_cfg.get("count", 1))
		var stagger: float = float(proj_cfg.get("stagger_sec", 0.10))
		var dur: float = float(proj_cfg.get("duration_sec", 0.42))
		for i in range(count):
			var launch_delay := impact_delay + i * stagger
			var idx := i
			get_tree().create_timer(launch_delay).timeout.connect(func():
				_spawn_projectile(spell_id, proj_cfg, phases.get("impact", {}), caster_pos + Vector2(0, -28), target_pos, idx, count, dur)
			)
	elif phases.has("impact"):
		var imp_cfg: Dictionary = phases["impact"]
		get_tree().create_timer(impact_delay).timeout.connect(func():
			_spawn_impact(spell_id, imp_cfg, target_pos)
		)
	else:
		get_tree().create_timer(impact_delay + 0.35).timeout.connect(func():
			spell_finished.emit(spell_id)
		)

	return true


func _load_manifest(spell_id: String) -> Dictionary:
	if _manifest_cache.has(spell_id):
		return _manifest_cache[spell_id]
	var path := "%s/%s/%s_manifest.json" % [SPELL_ROOT, spell_id, spell_id]
	if not FileAccess.file_exists(path):
		return {}
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	_manifest_cache[spell_id] = parsed
	return parsed


func _load_tex(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _texture_cache.has(res_path):
		return _texture_cache[res_path]
	if ResourceLoader.exists(res_path):
		var t: Texture2D = load(res_path)
		_texture_cache[res_path] = t
		return t
	return null


func _make_palette_material(ramp: Array, additive: bool = false) -> ShaderMaterial:
	if _palette_shader == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = _palette_shader
	# Manifest ramps may be ordered bright->dark or dark->bright; normalize to dark..core
	var cols: Array[Color] = []
	for hex_str in ramp:
		cols.append(Color(str(hex_str)))
	if cols.size() >= 2 and cols[0].get_luminance() > cols[cols.size() - 1].get_luminance():
		cols.reverse()
	if cols.size() >= 4:
		mat.set_shader_parameter("col_dark", cols[0])
		mat.set_shader_parameter("col_mid", cols[1])
		mat.set_shader_parameter("col_bright", cols[cols.size() - 2])
		mat.set_shader_parameter("col_core", cols[cols.size() - 1])
	mat.set_shader_parameter("emission_boost", 1.25 if additive else 1.1)
	return mat


func _spawn_cast_circle(cfg: Dictionary, foot_pos: Vector2) -> void:
	var tex := _load_tex(str(cfg.get("texture", "")))
	if tex == null:
		return
	var holder := Node2D.new()
	holder.position = foot_pos
	holder.scale = Vector2(1.0, float(cfg.get("iso_squash_y", 0.5)))
	add_child(holder)

	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ramp: Array = cfg.get("palette_ramp", [])
	if ramp.size() >= 4:
		sp.material = _make_palette_material(ramp, str(cfg.get("blend_mode", "add")) == "add")
	var s0 := float(cfg.get("scale_start", 0.45))
	var s1 := float(cfg.get("scale_end", 1.10))
	var dur := float(cfg.get("duration_sec", 0.35))
	var rot_speed := deg_to_rad(float(cfg.get("rotation_deg_per_sec", 220.0)))
	sp.scale = Vector2(s0, s0)
	sp.modulate.a = 0.0
	holder.add_child(sp)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(sp, "scale", Vector2(s1, s1), dur * 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(sp, "rotation", rot_speed * dur, dur + 0.25)
	tw.tween_property(sp, "modulate:a", 1.0, dur * 0.3)
	tw.chain().tween_property(sp, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(holder.queue_free)


func _spawn_projectile(
	spell_id: String,
	cfg: Dictionary,
	impact_cfg: Dictionary,
	start_pos: Vector2,
	end_pos: Vector2,
	index: int,
	total_count: int,
	dur: float
) -> void:
	var tex := _load_tex(str(cfg.get("texture", "")))
	if tex == null:
		if not impact_cfg.is_empty():
			_spawn_impact(spell_id, impact_cfg, end_pos)
		return

	var cell: Array = cfg.get("cell", [48, 32])
	var frame_count: int = int(cfg.get("frames", 4))
	var fps: float = float(cfg.get("fps", 16.0))
	var s_start: float = float(cfg.get("scale_start", 1.8))
	var s_end: float = float(cfg.get("scale_end", 2.4))
	var curve_pow: float = float(cfg.get("scale_curve_power", 1.2))
	var arc_h: float = float(cfg.get("arc_height_px", 48.0))
	var traj: String = str(cfg.get("trajectory", "parabolic"))

	var sp := Sprite2D.new()
	sp.texture = tex
	sp.hframes = max(1, frame_count)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ramp: Array = cfg.get("palette_ramp", [])
	if ramp.size() >= 4:
		sp.material = _make_palette_material(ramp, false)
	sp.position = start_pos
	sp.scale = Vector2(s_start, s_start)
	add_child(sp)

	# Compute control point for Bézier / parabolic arc
	var mid := start_pos.lerp(end_pos, 0.5)
	var ctrl := mid + Vector2(0, -arc_h)
	var final_end := end_pos
	if traj == "curved_bezier_homing" and total_count > 1:
		var spread := (float(index) - float(total_count - 1) * 0.5)
		var perp := (end_pos - start_pos).normalized().orthogonal()
		ctrl = mid + perp * (spread * 115.0) + Vector2(0, -40.0)
		final_end = end_pos + Vector2(spread * 14.0, (index % 2) * 10.0 - 5.0)

	var tw := create_tween()
	tw.tween_method(func(t: float):
		if not is_instance_valid(sp):
			return
		var u := 1.0 - t
		var pos := u * u * start_pos + 2.0 * u * t * ctrl + t * t * final_end
		var next_t := minf(1.0, t + 0.02)
		var nu := 1.0 - next_t
		var next_pos := nu * nu * start_pos + 2.0 * nu * next_t * ctrl + next_t * next_t * final_end
		sp.position = pos
		sp.rotation = (next_pos - pos).angle()
		var eased := 0.35 * t + 0.65 * pow(t, curve_pow)
		var sc := lerpf(s_start, s_end, eased)
		sp.scale = Vector2(sc, sc)
		sp.frame = int(floor(t * dur * fps)) % max(1, frame_count)
	, 0.0, 1.0, dur)

	tw.tween_callback(func():
		if is_instance_valid(sp):
			sp.queue_free()
		if not impact_cfg.is_empty():
			_spawn_impact(spell_id, impact_cfg, final_end)
		elif index == total_count - 1:
			spell_finished.emit(spell_id)
	)


func _spawn_impact(spell_id: String, cfg: Dictionary, target_pos: Vector2) -> void:
	spell_impact_triggered.emit(spell_id, target_pos)
	var tex := _load_tex(str(cfg.get("texture_rgba", "")))
	if tex == null:
		spell_finished.emit(spell_id)
		return

	var frame_count: int = int(cfg.get("frames", 8))
	var fps: float = float(cfg.get("fps", 12.0))
	var cell: Array = cfg.get("cell", [128, 128])
	var anchor: Array = cfg.get("anchor_uv", [0.5, 0.75])
	var render_scale: float = float(cfg.get("render_scale", 3.4 if int(cell[0]) >= 128 else 2.4))
	var shake_frame: int = int(cfg.get("camera_shake_frame", -1))

	var sp := Sprite2D.new()
	sp.texture = tex
	sp.hframes = max(1, frame_count)
	sp.centered = false
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.scale = Vector2(render_scale, render_scale)
	sp.offset = Vector2(-float(cell[0]) * float(anchor[0]), -float(cell[1]) * float(anchor[1]))
	sp.position = target_pos
	var ramp: Array = cfg.get("palette_ramp", [])
	if ramp.size() >= 4:
		sp.material = _make_palette_material(ramp, false)
	add_child(sp)

	# Optional additive glow layer (e.g. fireball bloom)
	var add_sp: Sprite2D = null
	var add_tex := _load_tex(str(cfg.get("texture_additive", "")))
	if add_tex != null:
		add_sp = Sprite2D.new()
		add_sp.texture = add_tex
		add_sp.hframes = max(1, frame_count)
		add_sp.centered = false
		add_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_sp.scale = sp.scale
		add_sp.offset = sp.offset
		add_sp.position = target_pos
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_sp.material = cmat
		add_sp.modulate.a = 0.55
		add_child(add_sp)

	var total_dur := float(frame_count) / maxf(1.0, fps)
	var shaken := false
	var tw := create_tween()
	tw.tween_method(func(f_val: float):
		var fi := clampi(int(floor(f_val)), 0, frame_count - 1)
		if is_instance_valid(sp):
			sp.frame = fi
		if is_instance_valid(add_sp):
			add_sp.frame = fi
		if shake_frame >= 0 and fi >= shake_frame and not shaken:
			shaken = true
			_do_micro_shake()
	, 0.0, float(frame_count), total_dur)

	tw.tween_callback(func():
		if is_instance_valid(sp):
			sp.queue_free()
		if is_instance_valid(add_sp):
			add_sp.queue_free()
		spell_finished.emit(spell_id)
	)


var _shake_tween: Tween = null

func _do_micro_shake() -> void:
	if _shake_target == null or not is_instance_valid(_shake_target):
		return
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	_shake_target.position = Vector2.ZERO
	_shake_tween = create_tween()
	_shake_tween.tween_property(_shake_target, "position", Vector2(5, -4), 0.035)
	_shake_tween.tween_property(_shake_target, "position", Vector2(-4, 3), 0.035)
	_shake_tween.tween_property(_shake_target, "position", Vector2(2, -2), 0.035)
	_shake_tween.tween_property(_shake_target, "position", Vector2.ZERO, 0.04)


func _play_procedural_vfx(spell_id: String, caster_pos: Vector2, target_pos: Vector2) -> bool:
	var sz := size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = get_viewport_rect().size
	if caster_pos == Vector2.ZERO:
		caster_pos = Vector2(sz.x * 0.5, sz.y * 0.55)
	if target_pos == Vector2.ZERO:
		target_pos = Vector2(sz.x * 0.5 + 160.0, sz.y * 0.48)

	match spell_id:
		"lightning_bolt":
			_spawn_lightning_line(caster_pos, target_pos)
			return true
		"burning_hands":
			_spawn_flame_cone(caster_pos, target_pos)
			return true
		"entangle":
			_spawn_vine_ring(target_pos)
			return true
		"healing_word":
			_spawn_heal_pillar(target_pos)
			return true
	return false

func _spawn_lightning_line(start_p: Vector2, end_p: Vector2) -> void:
	spell_impact_triggered.emit("lightning_bolt", end_p)
	var holder := Node2D.new()
	add_child(holder)
	var dir := (end_p - start_p)
	if dir.length() < 20.0:
		dir = Vector2(220.0, -40.0)
	var end_ext := start_p + dir.normalized() * maxf(dir.length(), 280.0)
	var perp := dir.normalized().orthogonal()
	for bolt_i in range(3):
		var line := Line2D.new()
		line.width = 10.0 if bolt_i == 0 else 4.0
		line.default_color = Color("#E8FBFF") if bolt_i == 0 else Color("#4CC9FF")
		var pts := PackedVector2Array()
		var segs := 14
		for k in range(segs + 1):
			var t := float(k) / float(segs)
			var base_pt := start_p.lerp(end_ext, t)
			var jitter := 0.0 if (k == 0 or k == segs) else randf_range(-24.0, 24.0)
			pts.append(base_pt + perp * jitter)
		line.points = pts
		holder.add_child(line)
	var tw := create_tween()
	tw.tween_property(holder, "modulate:a", 0.0, 0.42).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		if is_instance_valid(holder):
			holder.queue_free()
		spell_finished.emit("lightning_bolt")
	)

func _spawn_flame_cone(start_p: Vector2, target_p: Vector2) -> void:
	spell_impact_triggered.emit("burning_hands", target_p)
	var holder := Node2D.new()
	holder.position = start_p
	var ang := (target_p - start_p).angle()
	holder.rotation = ang
	add_child(holder)
	for layer_i in range(2):
		var poly := Polygon2D.new()
		var r_len := 185.0 if layer_i == 0 else 135.0
		var half_a := 0.46 if layer_i == 0 else 0.30
		var pts := PackedVector2Array([Vector2.ZERO])
		for k in range(8):
			var a := lerpf(-half_a, half_a, float(k) / 7.0)
			pts.append(Vector2(cos(a) * r_len, sin(a) * r_len))
		poly.polygon = pts
		poly.color = Color(1.0, 0.36, 0.08, 0.72) if layer_i == 0 else Color(1.0, 0.85, 0.32, 0.85)
		holder.add_child(poly)
	holder.scale = Vector2(0.25, 0.25)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2(1.15, 1.15), 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, 0.45).set_delay(0.14)
	tw.chain().tween_callback(func():
		if is_instance_valid(holder):
			holder.queue_free()
		spell_finished.emit("burning_hands")
	)

func _spawn_vine_ring(center_p: Vector2) -> void:
	spell_impact_triggered.emit("entangle", center_p)
	var holder := Node2D.new()
	holder.position = center_p
	holder.scale = Vector2(1.0, 0.56)
	add_child(holder)
	for ring_i in range(2):
		var line := Line2D.new()
		line.width = 6.0 if ring_i == 0 else 3.5
		line.default_color = Color("#34D399") if ring_i == 0 else Color("#A7F3D0")
		var rad := 95.0 if ring_i == 0 else 58.0
		var pts := PackedVector2Array()
		for k in range(25):
			var a := TAU * float(k) / 24.0
			var w := rad + sin(a * 6.0) * 8.0
			pts.append(Vector2(cos(a) * w, sin(a) * w))
		line.points = pts
		holder.add_child(line)
	holder.scale = Vector2(0.3, 0.16)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2(1.1, 0.62), 0.30).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, 0.50).set_delay(0.22)
	tw.chain().tween_callback(func():
		if is_instance_valid(holder):
			holder.queue_free()
		spell_finished.emit("entangle")
	)

func _spawn_heal_pillar(target_p: Vector2) -> void:
	spell_impact_triggered.emit("healing_word", target_p)
	var holder := Node2D.new()
	holder.position = target_p
	add_child(holder)
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(-32, 20), Vector2(32, 20), Vector2(20, -145), Vector2(-20, -145)])
	poly.color = Color(0.38, 0.92, 0.62, 0.72)
	holder.add_child(poly)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2(1.25, 1.15), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, 0.52).set_delay(0.12)
	tw.chain().tween_callback(func():
		if is_instance_valid(holder):
			holder.queue_free()
		spell_finished.emit("healing_word")
	)
