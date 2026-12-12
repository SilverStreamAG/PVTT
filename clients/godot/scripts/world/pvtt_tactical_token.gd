extends Node3D
class_name PvttTacticalToken
## PVTT HD-2D 3D 战术 Token 实体
## - 拥有 8 帧高清像素精灵表（fighter_8f_hd.png / wizard_8f_hd.png）的角色：以 NearestFilter Billboard Sprite3D 驱动 Idle/Walk/Attack 动画
## - 暂无 8 帧精灵表的敌方/NPC：以立牌式 portrait 头像渲染，与 3D 深度排序完全统一

signal token_clicked(token: PvttTacticalToken)
signal step_reached(token: PvttTacticalToken, grid_cell: Vector2i)
signal path_finished(token: PvttTacticalToken, final_cell: Vector2i)

const HERO_FIGHTER_TEX := "res://assets/hd2d/heroes/fighter_8f_hd.png"
const HERO_WIZARD_TEX := "res://assets/hd2d/heroes/wizard_8f_hd.png"

var instance_id: String = ""
var display_name: String = ""
var team: String = "player" # "player" | "enemy" | "npc"
var grid_pos: Vector2i = Vector2i.ZERO
var elevation_ft: int = 0
var current_hp: int = 30
var max_hp: int = 30
var temp_hp: int = 0
var ac: int = 15
var speed_ft: int = 30
var base_speed_ft: int = 30
var remaining_speed_ft: int = 30
var remaining_move_ft: int = 30
var conditions: Array[String] = []
var character_data: CharacterData = null
var action_available: bool = true
var bonus_available: bool = true
var reaction_available: bool = true
var is_dodging: bool = false
var is_disengaged: bool = false
var shield_ac_bonus: int = 0
var concentrating_spell: String = ""
var vision_radius_tiles: int = 7
var portrait_path: String = ""
var sprite_sheet_path: String = ""
var uses_8f_sprite: bool = false

var is_active_turn: bool = false:
	set(v):
		is_active_turn = v
		_refresh_ring_visual()
var is_selected: bool = false:
	set(v):
		is_selected = v
		_refresh_ring_visual()

# 3D 路径行走与 8 帧动画状态
var _walk_path: Array[Vector2i] = []
var _height_sampler: Callable = Callable()
var _anim_state: String = "idle" # "idle" | "walk" | "attack"
var _anim_frame: int = 0
var _anim_timer: float = 0.0
var _facing: int = 1 # 1 = right, -1 = left
var _pulse_time: float = 0.0
var _hit_flash_time: float = 0.0

# 3D 视觉节点
var _sprite: Sprite3D
var _ring_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _shadow_mesh: MeshInstance3D
var _hp_bg: MeshInstance3D
var _hp_fill: MeshInstance3D
var _hp_fill_mat: StandardMaterial3D
var _cond_label: Label3D

func _ready() -> void:
	_build_visuals()

func setup(cfg: Dictionary, height_sampler: Callable = Callable()) -> void:
	instance_id = str(cfg.get("id", ""))
	display_name = str(cfg.get("name", "Unit"))
	team = str(cfg.get("team", "player"))
	var gp_var: Variant = cfg.get("grid_pos", Vector2i.ZERO)
	if gp_var is Vector2i:
		grid_pos = gp_var as Vector2i
	max_hp = maxi(1, int(cfg.get("max_hp", 30)))
	current_hp = clampi(int(cfg.get("hp", max_hp)), 0, max_hp)
	temp_hp = maxi(0, int(cfg.get("temp_hp", 0)))
	ac = int(cfg.get("ac", 15))
	speed_ft = maxi(5, int(cfg.get("speed_ft", 30)))
	base_speed_ft = speed_ft
	remaining_speed_ft = speed_ft
	remaining_move_ft = speed_ft
	portrait_path = str(cfg.get("portrait", ""))
	sprite_sheet_path = str(cfg.get("sprite_sheet", ""))
	_facing = int(cfg.get("facing", 1 if team == "player" else -1))
	_height_sampler = height_sampler

	# 自动匹配高清 8 帧像素小人
	if sprite_sheet_path.is_empty():
		var lid: String = instance_id.to_lower()
		var lname: String = display_name.to_lower()
		if lid == "aldrich" or lid.contains("paladin") or lid.contains("fighter") or lname.contains("奥德里克"):
			sprite_sheet_path = HERO_FIGHTER_TEX
		elif lid == "eldrin" or lid.contains("wizard") or lid.contains("mage") or lname.contains("艾尔德林"):
			sprite_sheet_path = HERO_WIZARD_TEX

	uses_8f_sprite = (not sprite_sheet_path.is_empty()) and ResourceLoader.exists(sprite_sheet_path)

	if is_inside_tree():
		_build_visuals()
		snap_to_grid(grid_pos)

func _build_visuals() -> void:
	for c in get_children():
		c.queue_free()

	# 1. 脚底柔和阴影盘
	_shadow_mesh = MeshInstance3D.new()
	var shad_cyl := CylinderMesh.new()
	shad_cyl.top_radius = 0.34
	shad_cyl.bottom_radius = 0.34
	shad_cyl.height = 0.02
	shad_cyl.radial_segments = 16
	_shadow_mesh.mesh = shad_cyl
	var shad_mat := StandardMaterial3D.new()
	shad_mat.albedo_color = Color(0.05, 0.04, 0.03, 0.48)
	shad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mesh.material_override = shad_mat
	_shadow_mesh.position = Vector3(0.0, 0.015, 0.0)
	add_child(_shadow_mesh)

	# 2. 脚底圆环（阵营/选中/当前回合脉冲）
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.33
	torus.outer_radius = 0.42
	torus.rings = 24
	torus.ring_segments = 8
	_ring_mesh.mesh = torus
	_ring_mesh.scale = Vector3(1.0, 0.16, 1.0)
	_ring_mesh.position = Vector3(0.0, 0.035, 0.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mesh.material_override = _ring_mat
	add_child(_ring_mesh)

	# 3. 角色主体 Sprite3D
	_sprite = Sprite3D.new()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = 0.25
	_sprite.shaded = false

	if uses_8f_sprite:
		var tex: Texture2D = load(sprite_sheet_path) as Texture2D
		_sprite.texture = tex
		_sprite.hframes = 8
		_sprite.vframes = 2
		_sprite.frame_coords = Vector2i(0, 0)
		# 128px 帧高 -> 1.55 世界单位高（与 hd2d-map-toolkit sp.scale.set(1.55, 1.55, 1) 一致）
		_sprite.pixel_size = 1.55 / 128.0
		_sprite.position = Vector3(0.0, 0.72, 0.0)
	else:
		# 暂无 8 帧精灵表的单位：立牌式头像（待后续补齐怪物精灵表）
		if not portrait_path.is_empty() and ResourceLoader.exists(portrait_path):
			var ptex: Texture2D = load(portrait_path) as Texture2D
			_sprite.texture = ptex
			var th: float = float(maxi(1, ptex.get_height()))
			_sprite.pixel_size = 0.92 / th
		_sprite.position = Vector3(0.0, 0.52, 0.0)

	_sprite.flip_h = _facing < 0
	add_child(_sprite)

	# 4. 轻量 3D 头顶血条（不挡角色）
	var bar_y: float = 1.44 if uses_8f_sprite else 1.12
	_hp_bg = MeshInstance3D.new()
	var bg_box := BoxMesh.new()
	bg_box.size = Vector3(0.74, 0.07, 0.02)
	_hp_bg.mesh = bg_box
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.08, 0.06, 0.05, 0.85)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bg.material_override = bg_mat
	_hp_bg.position = Vector3(0.0, bar_y, 0.0)
	add_child(_hp_bg)

	_hp_fill = MeshInstance3D.new()
	var fill_box := BoxMesh.new()
	fill_box.size = Vector3(0.70, 0.045, 0.025)
	_hp_fill.mesh = fill_box
	_hp_fill_mat = StandardMaterial3D.new()
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_fill.material_override = _hp_fill_mat
	_hp_fill.position = Vector3(0.0, bar_y, 0.0)
	add_child(_hp_fill)

	# 5. 头顶 3D 状态异常与专注徽标
	_cond_label = Label3D.new()
	_cond_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cond_label.no_depth_test = true
	_cond_label.shaded = false
	_cond_label.font_size = 26
	_cond_label.outline_size = 8
	_cond_label.outline_modulate = Color(0.05, 0.04, 0.03, 0.95)
	_cond_label.modulate = Color("#F6D47A")
	_cond_label.pixel_size = 0.0068
	_cond_label.position = Vector3(0.0, bar_y + 0.17, 0.0)
	_cond_label.visible = false
	add_child(_cond_label)

	_refresh_ring_visual()
	_refresh_hp_visual()
	_refresh_condition_badge()
	_refresh_condition_badge()

func snap_to_grid(gp: Vector2i) -> void:
	grid_pos = gp
	var wy: float = _sample_height(gp)
	position = Vector3(float(gp.x) + 0.5, wy, float(gp.y) + 0.5)
	elevation_ft = int(round(wy / PvttMapV4Loader.LAYER_H * 5.0))

func set_grid_pos(gp: Vector2i) -> void:
	_walk_path.clear()
	snap_to_grid(gp)

func start_path_walk(path: Array[Vector2i]) -> void:
	_walk_path = path.duplicate()
	if not _walk_path.is_empty():
		_anim_state = "walk"
		_anim_frame = 0
		_anim_timer = 0.0

func play_attack_anim(target_world: Vector3 = Vector3.ZERO) -> void:
	if target_world != Vector3.ZERO:
		var dx: float = target_world.x - position.x
		if absf(dx) > 0.05:
			_facing = 1 if dx >= 0.0 else -1
			if _sprite != null:
				_sprite.flip_h = _facing < 0
	if uses_8f_sprite:
		_anim_state = "attack"
		_anim_frame = 0
		_anim_timer = 0.0

func play_hit_flash() -> void:
	_hit_flash_time = 0.22

func set_hp(new_hp: int, new_max: int = -1, new_temp: int = -1) -> void:
	if new_max > 0:
		max_hp = new_max
	current_hp = clampi(new_hp, 0, max_hp)
	if new_temp >= 0:
		temp_hp = new_temp
	_refresh_hp_visual()
	_refresh_condition_badge()

const COND_LABELS := {
	"prone": "倒地",
	"restrained": "束缚",
	"poisoned": "中毒",
	"unconscious": "昏迷",
	"blessed": "祝福",
	"concentrating": "专注",
}

func set_conditions(conds: Array) -> void:
	conditions.clear()
	for c in conds:
		var cs := str(c)
		if not cs.is_empty() and not conditions.has(cs):
			conditions.append(cs)
	_refresh_condition_badge()

func add_condition(cond: String) -> void:
	if cond.is_empty():
		return
	if not conditions.has(cond):
		conditions.append(cond)
	if cond == "restrained":
		remaining_speed_ft = 0
		remaining_move_ft = 0
	_refresh_condition_badge()

func remove_condition(cond: String) -> void:
	conditions.erase(cond)
	_refresh_condition_badge()

func has_condition(cond: String) -> bool:
	return conditions.has(cond)

func set_concentration(spell_name: String) -> void:
	concentrating_spell = spell_name
	if not spell_name.is_empty():
		add_condition("concentrating")
	else:
		remove_condition("concentrating")
	_refresh_condition_badge()

func clear_concentration() -> String:
	var old_spell := concentrating_spell
	concentrating_spell = ""
	remove_condition("concentrating")
	_refresh_condition_badge()
	return old_spell

func check_concentration_on_damage(dmg: int, con_save_mod: int = 2) -> Dictionary:
	if concentrating_spell.is_empty() or dmg <= 0:
		return {"checked": false}
	var dc: int = maxi(10, dmg / 2)
	var roll: int = randi_range(1, 20)
	var total: int = roll + con_save_mod
	var passed: bool = total >= dc
	var spell_name := concentrating_spell
	if not passed:
		clear_concentration()
		spawn_floating_text("专注中断!", Color("#FF6B6B"), 1.05)
	else:
		spawn_floating_text("专注维持", Color("#6EE7B7"), 0.9)
	return {
		"checked": true,
		"spell": spell_name,
		"dc": dc,
		"roll": roll,
		"total": total,
		"passed": passed,
	}

func get_effective_ac() -> int:
	return ac + shield_ac_bonus

func reset_turn_movement() -> void:
	action_available = true
	bonus_available = true
	reaction_available = true
	is_dodging = false
	is_disengaged = false
	shield_ac_bonus = 0
	if has_condition("restrained") or has_condition("unconscious") or current_hp <= 0:
		remaining_speed_ft = 0
	elif has_condition("prone"):
		remaining_speed_ft = maxi(5, base_speed_ft / 2)
	else:
		remaining_speed_ft = base_speed_ft
	remaining_move_ft = remaining_speed_ft
	_refresh_condition_badge()

func _refresh_condition_badge() -> void:
	if _cond_label == null:
		return
	var tags: PackedStringArray = PackedStringArray()
	if current_hp <= 0:
		tags.append("[昏迷]")
	else:
		for c in conditions:
			if c == "concentrating":
				if not concentrating_spell.is_empty():
					tags.append("[专注:%s]" % concentrating_spell)
				else:
					tags.append("[专注]")
			else:
				tags.append("[%s]" % str(COND_LABELS.get(c, c)))
		if is_dodging:
			tags.append("[回避]")
		if is_disengaged:
			tags.append("[撤离]")
		if shield_ac_bonus > 0:
			tags.append("[护盾+%d]" % shield_ac_bonus)
	if tags.is_empty():
		_cond_label.visible = false
	else:
		_cond_label.text = " ".join(tags)
		_cond_label.visible = true

func spend_movement(cost_ft: int) -> void:
	remaining_speed_ft = maxi(0, remaining_speed_ft - maxi(0, cost_ft))
	remaining_move_ft = remaining_speed_ft

func spawn_floating_text(text_str: String, col: Color = Color("#F5E6C8"), scale_mult: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.shaded = false
	lbl.font_size = int(round(44.0 * scale_mult))
	lbl.outline_size = 12
	lbl.outline_modulate = Color(0.06, 0.04, 0.03, 0.95)
	lbl.modulate = col
	lbl.pixel_size = 0.0085
	var start_y: float = (1.62 if uses_8f_sprite else 1.28) + randf_range(-0.06, 0.08)
	lbl.position = Vector3(randf_range(-0.18, 0.18), start_y, 0.0)
	add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", start_y + 0.85, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.35).set_delay(0.60)
	tw.chain().tween_callback(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
	)

func get_world_center() -> Vector3:
	return position + Vector3(0.0, 0.72 if uses_8f_sprite else 0.50, 0.0)

func _sample_height(gp: Vector2i) -> float:
	if _height_sampler.is_valid():
		return float(_height_sampler.call(gp))
	return 0.22

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	_pulse_time += dt

	# 1. 沿 3D 路径平滑行走（与 hd2d-map-toolkit L2333-L2348 一致）
	if not _walk_path.is_empty():
		var nxt: Vector2i = _walk_path[0]
		var tx: float = float(nxt.x) + 0.5
		var tz: float = float(nxt.y) + 0.5
		var ty: float = _sample_height(nxt)
		var dx: float = tx - position.x
		var dz: float = tz - position.z
		var dist: float = sqrt(dx * dx + dz * dz)
		var move_speed: float = 3.8
		if absf(dx) > 0.01:
			_facing = 1 if dx >= 0.0 else -1
			if _sprite != null:
				_sprite.flip_h = _facing < 0
		if dist <= move_speed * dt:
			position = Vector3(tx, ty, tz)
			grid_pos = nxt
			elevation_ft = int(round(ty / PvttMapV4Loader.LAYER_H * 5.0))
			_walk_path.remove_at(0)
			step_reached.emit(self, nxt)
			if _walk_path.is_empty():
				if _anim_state == "walk":
					_anim_state = "idle"
					_anim_frame = 0
				path_finished.emit(self, grid_pos)
		else:
			position.x += (dx / dist) * move_speed * dt
			position.z += (dz / dist) * move_speed * dt
			position.y = lerpf(position.y, ty, minf(1.0, dt * 10.0))
		if _anim_state != "attack":
			_anim_state = "walk"

	# 2. 8 帧像素动画更新（行 0 = idle/walk，行 1 = attack）
	if uses_8f_sprite and _sprite != null:
		_anim_timer += dt
		var fps: float = 14.0 if _anim_state == "attack" else (11.0 if _anim_state == "walk" else 3.0)
		if _anim_timer >= 1.0 / fps:
			_anim_timer = 0.0
			if _anim_state == "attack":
				_anim_frame += 1
				if _anim_frame >= 8:
					_anim_state = "idle"
					_anim_frame = 0
			elif _anim_state == "walk":
				_anim_frame = (_anim_frame + 1) % 8
			else:
				_anim_frame = (_anim_frame + 1) % 2
		var row: int = 1 if _anim_state == "attack" else 0
		_sprite.frame_coords = Vector2i(_anim_frame, row)

	# 3. 脚底选中/当前回合脉冲
	if _ring_mesh != null:
		if is_selected or is_active_turn:
			var pulse: float = 1.0 + sin(_pulse_time * 5.0) * 0.06
			_ring_mesh.scale = Vector3(pulse, 0.16, pulse)
		else:
			_ring_mesh.scale = Vector3(0.95, 0.16, 0.95)

	# 4. 受击闪白
	if _hit_flash_time > 0.0 and _sprite != null:
		_hit_flash_time = maxf(0.0, _hit_flash_time - dt)
		_sprite.modulate = Color(1.9, 0.55, 0.55, 1.0) if _hit_flash_time > 0.0 else (Color(0.55, 0.55, 0.55, 0.7) if current_hp <= 0 else Color.WHITE)

func _refresh_ring_visual() -> void:
	if _ring_mat == null:
		return
	if is_selected:
		_ring_mat.albedo_color = Color("#F6C95E")
		_ring_mat.albedo_color.a = 0.92
	elif is_active_turn:
		_ring_mat.albedo_color = Color("#56B4D3")
		_ring_mat.albedo_color.a = 0.85
	elif team == "enemy":
		_ring_mat.albedo_color = Color("#C94A4A")
		_ring_mat.albedo_color.a = 0.72
	else:
		_ring_mat.albedo_color = Color("#5BA872")
		_ring_mat.albedo_color.a = 0.68

func _refresh_hp_visual() -> void:
	if _hp_fill == null or _hp_fill_mat == null:
		return
	var ratio: float = clampf(float(current_hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	_hp_fill.scale.x = maxf(0.01, ratio)
	_hp_fill.visible = ratio > 0.0
	if team == "enemy":
		_hp_fill_mat.albedo_color = Color("#D64B4B")
	else:
		_hp_fill_mat.albedo_color = Color("#4EBA72") if ratio > 0.35 else Color("#E69A3A")
	if _sprite != null and _hit_flash_time <= 0.0:
		_sprite.modulate = Color(0.45, 0.42, 0.42, 0.65) if current_hp <= 0 else Color.WHITE
		_sprite.position.y = (0.35 if current_hp <= 0 else (0.72 if uses_8f_sprite else 0.52))
	_refresh_ring_visual()
