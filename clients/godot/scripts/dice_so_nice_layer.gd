extends Control
class_name DiceSoNiceLayer
## 参考 Dice So Nice! + Cetus 宝石着色器的全屏透明 3D 物理掷骰叠加层
## 特性：透明 SubViewport 3D 物理骰盘 + 5 套宝石级光学主题 + 棚拍反射光照 + 程序化木桌碰撞音效 + 大成功/大失败晶核脉冲特效

const DICE_THEMES := {
	"sapphire": {
		"name": "深海苍蓝",
		"gem_dark": Color("#0b1838"),
		"gem_body": Color("#154f84"),
		"gem_vein": Color("#28aec4"),
		"gem_light": Color("#b2f0df"),
		"bevel_brass": Color("#B38A51"),
		"wire_gold": Color("#F3CA86"),
	},
	"emerald": {
		"name": "冰川翠玉",
		"gem_dark": Color("#062f36"),
		"gem_body": Color("#147869"),
		"gem_vein": Color("#67d6a4"),
		"gem_light": Color("#eff9bd"),
		"bevel_brass": Color("#B38A51"),
		"wire_gold": Color("#F3CA86"),
	},
	"crimson": {
		"name": "绯红石榴",
		"gem_dark": Color("#310e27"),
		"gem_body": Color("#77304b"),
		"gem_vein": Color("#d75d69"),
		"gem_light": Color("#ffd99b"),
		"bevel_brass": Color("#B38A51"),
		"wire_gold": Color("#F3CA86"),
	},
	"brass": {
		"name": "鎏金琥珀",
		"gem_dark": Color("#281305"),
		"gem_body": Color("#70380e"),
		"gem_vein": Color("#df8f2e"),
		"gem_light": Color("#fff0b5"),
		"bevel_brass": Color("#B38A51"),
		"wire_gold": Color("#F3CA86"),
	},
	"arcane": {
		"name": "秘法紫晶",
		"gem_dark": Color("#190a36"),
		"gem_body": Color("#482182"),
		"gem_vein": Color("#9a62f0"),
		"gem_light": Color("#e5d4ff"),
		"bevel_brass": Color("#9BA8B8"),
		"wire_gold": Color("#E0EAF5"),
	},
}

const THEME_ORDER := ["sapphire", "brass", "crimson", "emerald", "arcane"]

var current_theme_key: String = "sapphire"

var _viewport: SubViewport
var _dice_root: Node3D
var _fx_root: Node3D
var _audio_player: AudioStreamPlayer
var _audio_pb: AudioStreamGeneratorPlayback
var _result_banner: PanelContainer
var _result_rtl: RichTextLabel

var _active_dice: Array[Dice3DBody] = []
var _settled_results: Dictionary = {}
var _pending_meta: Dictionary = {}
var _clear_timer: Timer

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_3d_overlay()
	_build_audio()
	_build_result_banner()

	_clear_timer = Timer.new()
	_clear_timer.one_shot = true
	_clear_timer.wait_time = 2.8
	_clear_timer.timeout.connect(clear_dice)
	add_child(_clear_timer)

	PvttTokens.dice_roll_requested.connect(_on_dice_roll_requested)

func cycle_theme() -> String:
	var idx := THEME_ORDER.find(current_theme_key)
	current_theme_key = THEME_ORDER[(idx + 1) % THEME_ORDER.size()]
	return DICE_THEMES[current_theme_key]["name"]

func get_theme_name() -> String:
	return DICE_THEMES[current_theme_key]["name"]

func _build_3d_overlay() -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)

	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.world_3d = World3D.new()
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	svc.add_child(_viewport)

	# Studio Reflection Sky + Transparent Background + ACES Filmic Tonemap
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#1C2F45")
	sky_mat.sky_horizon_color = Color("#2C4259")
	sky_mat.ground_bottom_color = Color("#080E16")
	sky_mat.ground_horizon_color = Color("#162230")
	sky_mat.sun_angle_max = 12.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_energy = 0.65
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env_node.environment = env
	_viewport.add_child(env_node)

	# Cetus 3-Point Jeweler Studio Rig: Warm Key + Cool Cyan Rim + Soft Blue Fill
	var key_light := DirectionalLight3D.new()
	key_light.look_at_from_position(Vector3(-3.7, 5.4, 4.6), Vector3.ZERO, Vector3.UP)
	key_light.light_color = Color("#FFE6C7")
	key_light.light_energy = 2.05
	key_light.shadow_enabled = true
	_viewport.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.look_at_from_position(Vector3(3.6, 1.1, -2.2), Vector3.ZERO, Vector3.UP)
	rim_light.light_color = Color("#8ADDE2")
	rim_light.light_energy = 1.35
	_viewport.add_child(rim_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.look_at_from_position(Vector3(-0.9, -1.1, 3.1), Vector3.ZERO, Vector3.UP)
	fill_light.light_color = Color("#A2C5F1")
	fill_light.light_energy = 0.62
	_viewport.add_child(fill_light)

	# Top-down Perspective Camera looking at the invisible glass dice table
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 14.5, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.fov = 38.0
	cam.current = true
	_viewport.add_child(cam)

	# Invisible Physics Tray (Floor + 4 Walls keeping all dice inside the screen)
	var tray := StaticBody3D.new()
	var tray_pmat := PhysicsMaterial.new()
	tray_pmat.bounce = 0.38
	tray_pmat.friction = 0.65
	tray.physics_material_override = tray_pmat
	_viewport.add_child(tray)

	_add_wall(tray, Vector3(0, -0.5, 0), Vector3(26, 1, 18))     # Floor y=0
	_add_wall(tray, Vector3(0, 6.0, 0), Vector3(26, 1, 18))      # Ceiling
	_add_wall(tray, Vector3(-7.4, 2.5, 0), Vector3(1, 7, 18))    # Left wall
	_add_wall(tray, Vector3(7.4, 2.5, 0), Vector3(1, 7, 18))     # Right wall
	_add_wall(tray, Vector3(0, 2.5, -4.1), Vector3(26, 7, 1))    # Top wall
	_add_wall(tray, Vector3(0, 2.5, 4.1), Vector3(26, 7, 1))     # Bottom wall

	_dice_root = Node3D.new()
	_viewport.add_child(_dice_root)

	_fx_root = Node3D.new()
	_viewport.add_child(_fx_root)

func _add_wall(parent: StaticBody3D, pos: Vector3, sz: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	cs.position = pos
	parent.add_child(cs)

func _build_audio() -> void:
	_audio_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.18
	_audio_player.stream = gen
	_audio_player.volume_db = -8.0
	add_child(_audio_player)
	_audio_player.play()
	_audio_pb = _audio_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _play_clack(strength: float) -> void:
	if _audio_pb == null:
		return
	var frames := mini(_audio_pb.get_frames_available(), 950)
	if frames <= 0:
		return
	var base_freq := randf_range(420.0, 740.0)
	for i in range(frames):
		var t := float(i) / 22050.0
		var env := exp(-t * 65.0) * strength * 0.45
		var wood := sin(TAU * base_freq * t) * 0.55 + sin(TAU * base_freq * 2.31 * t) * 0.25
		var noise := randf_range(-0.35, 0.35)
		var sample := (wood + noise) * env
		_audio_pb.push_frame(Vector2(sample, sample))

func _build_result_banner() -> void:
	_result_banner = PanelContainer.new()
	_result_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_result_banner.offset_top = 138
	_result_banner.offset_left = -220
	_result_banner.offset_right = 220
	_result_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_banner.visible = false
	_result_banner.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.94), PvttTokens.COL_BRASS_BRIGHT, 2, 5, 10))
	add_child(_result_banner)

	_result_rtl = RichTextLabel.new()
	_result_rtl.bbcode_enabled = true
	_result_rtl.fit_content = true
	_result_rtl.scroll_active = false
	_result_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_rtl.add_theme_font_size_override("normal_font_size", 16)
	_result_banner.add_child(_result_rtl)

func _on_dice_roll_requested(meta: Dictionary) -> void:
	# meta: { actor, label, dice: Array[{sides, count}], modifier, adv_mode, accent_hex, suffix }
	clear_dice()
	_pending_meta = meta
	_settled_results.clear()

	var theme_cfg: Dictionary = DICE_THEMES.get(current_theme_key, DICE_THEMES["sapphire"])
	var specs: Array = meta.get("dice", [{"sides": 20, "count": 1}])
	var spawn_idx := 0

	for spec in specs:
		var sides: int = spec["sides"]
		var cnt: int = spec["count"]
		for _k in range(cnt):
			var die := Dice3DBody.new()
			die.setup(sides, theme_cfg)
			# Launch from bottom-right edge with natural Dice So Nice arc & spin
			var row := spawn_idx >> 2
			var col := spawn_idx % 4
			die.position = Vector3(5.6 - float(row) * 0.9, 2.2 + float(spawn_idx) * 0.35, 2.4 - float(col) * 1.15)
			die.rotation = Vector3(randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
			_dice_root.add_child(die)

			var throw_vel := Vector3(randf_range(-10.5, -6.5), randf_range(1.2, 3.2), randf_range(-4.2, 2.2))
			die.linear_velocity = throw_vel
			die.angular_velocity = Vector3(randf_range(-14.0, 14.0), randf_range(-14.0, 14.0), randf_range(-14.0, 14.0))

			die.bounced.connect(_play_clack)
			die.settled.connect(_on_die_settled)
			_active_dice.append(die)
			spawn_idx += 1

func _on_die_settled(die: Dice3DBody, value: int) -> void:
	if not _active_dice.has(die):
		return
	_settled_results[die.get_instance_id()] = {"sides": die.sides, "value": value, "pos": die.global_position}
	if die.sides == 20 and (value == 20 or value == 1):
		die.pulse_gem_power(1.85 if value == 20 else 1.25)
	if _settled_results.size() >= _active_dice.size():
		_finalize_roll()

func _finalize_roll() -> void:
	var actor: String = _pending_meta.get("actor", "冒险者")
	var label: String = _pending_meta.get("label", "掷骰")
	var modifier: int = _pending_meta.get("modifier", 0)
	var adv_mode: int = _pending_meta.get("adv_mode", 0)
	var accent_hex: String = _pending_meta.get("accent_hex", "#D8A657")
	var suffix: String = _pending_meta.get("suffix", "")

	var d20_vals: Array[int] = []
	var d20_positions: Array[Vector3] = []
	var other_vals: Array[int] = []
	var formula_parts: Array[String] = []
	var crit_pos := Vector3.ZERO
	var is_crit := false
	var is_fumble := false

	for die in _active_dice:
		var rec: Dictionary = _settled_results[die.get_instance_id()]
		var v: int = rec["value"]
		var s: int = rec["sides"]
		if s == 20:
			d20_vals.append(v)
			d20_positions.append(rec["pos"])
			if v == 20:
				is_crit = true
				crit_pos = rec["pos"]
			elif v == 1 and not is_crit:
				is_fumble = true
				crit_pos = rec["pos"]
		else:
			other_vals.append(v)
		formula_parts.append("d%d(%d)" % [s, v])

	var base_sum := 0
	var detail_str := ""
	if d20_vals.size() == 2 and adv_mode != 0 and other_vals.is_empty():
		var chosen_idx := (0 if d20_vals[0] >= d20_vals[1] else 1) if adv_mode == 1 else (0 if d20_vals[0] <= d20_vals[1] else 1)
		var chosen := d20_vals[chosen_idx]
		is_crit = (chosen == 20)
		is_fumble = (chosen == 1)
		if is_crit or is_fumble:
			crit_pos = d20_positions[chosen_idx]
		base_sum = chosen
		var tag := "优势" if adv_mode == 1 else "劣势"
		detail_str = "2d20 %s (%d, %d → [b]%d[/b])" % [tag, d20_vals[0], d20_vals[1], chosen]
	else:
		for v in d20_vals:
			base_sum += v
		for v in other_vals:
			base_sum += v
		detail_str = " + ".join(formula_parts)

	var total := base_sum + modifier
	if modifier > 0:
		detail_str += " + %d" % modifier
	elif modifier < 0:
		detail_str += " - %d" % abs(modifier)
	detail_str += " = [b]%d[/b]" % total

	if is_crit:
		detail_str += "  [color=#F3CF8A]★ 大成功![/color]"
		accent_hex = "#F3CF8A"
		_spawn_special_fx(crit_pos, Color("#F3CF8A"))
	elif is_fumble:
		detail_str += "  [color=#E05A5A]✖ 大失败[/color]"
		accent_hex = "#B83B3B"
		_spawn_special_fx(crit_pos, Color("#E04A4A"))

	if not suffix.is_empty():
		detail_str += "\n" + suffix

	PvttTokens.log_roll_requested.emit(actor, label, detail_str, accent_hex)
	_show_banner(actor, label, total, is_crit, is_fumble)
	_clear_timer.start()

func _spawn_special_fx(pos: Vector3, col: Color) -> void:
	# Dice So Nice style radial particle burst on Nat 20 / Nat 1
	var particles := CPUParticles3D.new()
	particles.position = pos + Vector3(0, 0.35, 0)
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = 28
	particles.lifetime = 0.85
	particles.direction = Vector3(0, 1, 0)
	particles.spread = 65.0
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 6.5
	particles.gravity = Vector3(0, -6.0, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.11, 0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	mesh.material = mat
	particles.mesh = mesh
	_fx_root.add_child(particles)

func _show_banner(actor: String, label: String, total: int, is_crit: bool, is_fumble: bool) -> void:
	var badge := "  [color=#F3CF8A]★ NAT 20 大成功![/color]" if is_crit else ("  [color=#E05A5A]✖ NAT 1 大失败[/color]" if is_fumble else "")
	_result_rtl.text = "[center][color=#D8A657]%s · %s[/color]\n[font_size=26][b]%d[/b][/font_size]%s[/center]" % [actor, label, total, badge]
	_result_banner.visible = true
	_result_banner.modulate.a = 0.0
	create_tween().tween_property(_result_banner, "modulate:a", 1.0, 0.15)

func clear_dice() -> void:
	if _clear_timer:
		_clear_timer.stop()
	for d in _active_dice:
		if is_instance_valid(d):
			d.queue_free()
	_active_dice.clear()
	_settled_results.clear()
	for fx in _fx_root.get_children():
		fx.queue_free()
	if _result_banner:
		_result_banner.visible = false
