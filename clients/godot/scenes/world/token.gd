class_name VttToken
extends Node2D

const COLOR_PC: Color = Color("#4A90E2")
const COLOR_ENEMY: Color = Color("#D94343")
const COLOR_NEUTRAL: Color = Color("#F5B041")
const COLOR_SELECTED: Color = Color("#FFF0A5")
const COLOR_TARGETED: Color = Color("#FF4D4D")
const SPATIAL_RULES_SCRIPT: Script = preload("res://scripts/rules/spatial_rules_5r.gd")

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var name_label: Label = $NameLabel
@onready var vision_light: PointLight2D = $VisionLight

var instance_id: String = ""
var asset_id: String = ""
var token_name: String = ""
var faction: String = "neutral"
var grid_pos: Vector2i = Vector2i.ZERO
var floor_index: int = 0
var size_tiles: int = 1
var vision_ft: int = 60
var hp: int = 10
var max_hp: int = 10
var temp_hp: int = 0
var ac: int = 10
var character_ref: String = ""
var character_data: Dictionary = {}
var class_name_hint: String = ""
var level_hint: int = 1
var tile_size_px: int = 16
var feet_per_tile: int = 5
var elevation_ft: int = 0

var conditions: Array[String] = []
var exhaustion_level: int = 0
var base_speed_ft: int = 30
var remaining_speed_ft: int = 30
var turn_resources: Dictionary = {
	"action": true,
	"bonus_action": true,
	"reaction": true,
	"attacks_remaining": 1,
	"nick_used": false,
	"dashed": false,
	"disengaged": false,
	"dodged": false,
}

var is_selected: bool = false
var is_targeted: bool = false
var is_hovered: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if sprite != null:
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if name_label != null:
		name_label.visible = false
	if vision_light != null and vision_light.texture == null:
		vision_light.texture = _create_radial_light_texture()


func setup(data: Dictionary, p_tile_size_px: int, p_feet_per_tile: int = 5) -> void:
	tile_size_px = maxi(p_tile_size_px, 1)
	feet_per_tile = maxi(p_feet_per_tile, 1)

	instance_id = str(data.get("instance_id", ""))
	if instance_id.is_empty():
		instance_id = "tok_%d" % get_instance_id()
	asset_id = str(data.get("asset_id", ""))
	token_name = str(data.get("name", asset_id))
	faction = str(data.get("faction", "neutral"))
	floor_index = maxi(int(data.get("floor_index", 0)), 0)
	var explicit_size_tiles: int = int(data.get("size_tiles", 0))
	var inferred_size_label: String = str(data.get("size", "")).strip_edges().to_lower()
	if inferred_size_label.is_empty() and data.has("character_data") and typeof(data["character_data"]) == TYPE_DICTIONARY:
		var cdict: Dictionary = data["character_data"] as Dictionary
		inferred_size_label = str(cdict.get("size", "")).strip_edges().to_lower()
	if explicit_size_tiles > 0:
		size_tiles = explicit_size_tiles
	elif not inferred_size_label.is_empty():
		size_tiles = int(SPATIAL_RULES_SCRIPT.call("get_size_tiles", inferred_size_label))
	else:
		size_tiles = 1
	size_tiles = maxi(size_tiles, 1)
	vision_ft = maxi(int(data.get("vision_ft", 60)), 5)
	max_hp = maxi(int(data.get("max_hp", data.get("hp", 10))), 1)
	hp = clampi(int(data.get("hp", max_hp)), 0, max_hp)
	temp_hp = maxi(int(data.get("temp_hp", 0)), 0)
	ac = int(data.get("ac", 10))
	character_ref = str(data.get("character_ref", ""))
	character_data = {}
	if data.has("character_data") and typeof(data["character_data"]) == TYPE_DICTIONARY:
		character_data = (data["character_data"] as Dictionary).duplicate(true)
	class_name_hint = str(data.get("class", "")).strip_edges().to_lower()
	level_hint = maxi(1, int(data.get("level", 1)))
	elevation_ft = int(data.get("elevation_ft", 0))
	base_speed_ft = maxi(int(data.get("base_speed_ft", data.get("speed_ft", 30))), 0)
	exhaustion_level = clampi(int(data.get("exhaustion_level", 0)), 0, 6)
	conditions.clear()
	if data.has("conditions") and typeof(data["conditions"]) == TYPE_ARRAY:
		for c_var: Variant in data["conditions"] as Array:
			conditions.append(str(c_var))
	reset_turn_resources()

	var gx: int = int(data.get("grid_x", 0))
	var gy: int = int(data.get("grid_y", 0))
	if data.has("grid_pos") and data["grid_pos"] is Vector2i:
		var gp: Vector2i = data["grid_pos"] as Vector2i
		gx = gp.x
		gy = gp.y

	name = instance_id
	set_grid_pos(Vector2i(gx, gy), tile_size_px)

	var registry: Node = get_node_or_null("/root/AssetRegistry")
	if sprite != null and not asset_id.is_empty() and registry != null:
		var frames: SpriteFrames = registry.call("get_sprite_frames", asset_id) as SpriteFrames
		if frames != null:
			sprite.sprite_frames = frames
			if frames.has_animation("idle"):
				sprite.play("idle")

	if name_label != null:
		name_label.text = token_name
		name_label.visible = is_hovered

	var bus: Node = get_node_or_null("/root/ActionBus")
	if bus != null:
		bus.call("register_token_hp", instance_id, hp, max_hp, temp_hp)
		bus.call("register_token_conditions", instance_id, conditions, exhaustion_level)

	if vision_light != null:
		if vision_light.texture == null:
			vision_light.texture = _create_radial_light_texture()
		var is_pc: bool = (faction == "pc")
		vision_light.enabled = is_pc
		vision_light.shadow_enabled = is_pc
		vision_light.blend_mode = Light2D.BLEND_MODE_ADD
		vision_light.color = Color(1.0, 0.96, 0.88, 1.0)
		vision_light.energy = 0.22
		var radius_px: float = (float(vision_ft) / float(feet_per_tile)) * float(tile_size_px)
		var tex_size: float = float(vision_light.texture.get_width()) if vision_light.texture != null else 128.0
		vision_light.texture_scale = maxf((radius_px * 2.0) / maxf(tex_size, 1.0), 0.5)

	queue_redraw()


func set_selected(selected: bool) -> void:
	is_selected = selected
	queue_redraw()


func set_targeted(targeted: bool) -> void:
	is_targeted = targeted
	queue_redraw()


func set_hovered(hovered: bool) -> void:
	is_hovered = hovered
	if name_label != null:
		name_label.visible = hovered


func update_hp(new_hp: int, new_max_hp: int) -> void:
	max_hp = maxi(new_max_hp, 1)
	hp = clampi(new_hp, 0, max_hp)
	queue_redraw()


func update_temp_hp(new_temp_hp: int) -> void:
	temp_hp = maxi(new_temp_hp, 0)
	queue_redraw()


func update_conditions(new_conditions: Array, new_exhaustion: int) -> void:
	conditions.clear()
	for c_var: Variant in new_conditions:
		conditions.append(str(c_var))
	exhaustion_level = clampi(new_exhaustion, 0, 6)
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules != null:
		remaining_speed_ft = int(rules.call(
			"get_effective_speed_ft",
			base_speed_ft,
			conditions,
			exhaustion_level,
			bool(turn_resources.get("dashed", false)),
			instance_id
		))
	queue_redraw()


func reset_turn_resources(effective_speed_ft: int = -1) -> void:
	turn_resources = {
		"action": true,
		"bonus_action": true,
		"reaction": true,
		"attacks_remaining": _compute_base_attacks_per_action(),
		"nick_used": false,
		"dashed": false,
		"disengaged": false,
		"dodged": false,
	}
	if effective_speed_ft >= 0:
		remaining_speed_ft = effective_speed_ft
		return
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules != null:
		remaining_speed_ft = int(rules.call(
			"get_effective_speed_ft",
			base_speed_ft,
			conditions,
			exhaustion_level,
			false,
			instance_id
		))
	else:
		remaining_speed_ft = base_speed_ft


func get_effective_base_speed_ft() -> int:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules != null:
		return int(rules.call(
			"get_effective_speed_ft",
			base_speed_ft,
			conditions,
			exhaustion_level,
			false,
			instance_id
		))
	return base_speed_ft


func get_turn_resources_snapshot() -> Dictionary:
	var snap: Dictionary = turn_resources.duplicate(true)
	snap["remaining_speed_ft"] = remaining_speed_ft
	snap["base_speed_ft"] = base_speed_ft
	snap["effective_speed_ft"] = get_effective_base_speed_ft()
	return snap


func set_grid_pos(new_grid: Vector2i, p_tile_size_px: int) -> void:
	grid_pos = new_grid
	tile_size_px = maxi(p_tile_size_px, 1)
	var half: float = float(size_tiles) * 0.5
	position = Vector2(
		(float(grid_pos.x) + half) * float(tile_size_px),
		(float(grid_pos.y) + half) * float(tile_size_px)
	).round()


func set_vision_enabled(enabled: bool) -> void:
	if vision_light != null:
		vision_light.enabled = enabled and (faction == "pc")


func to_token_data() -> Dictionary:
	return {
		"instance_id": instance_id,
		"asset_id": asset_id,
		"name": token_name,
		"faction": faction,
		"floor_index": floor_index,
		"grid_x": grid_pos.x,
		"grid_y": grid_pos.y,
		"grid_pos": grid_pos,
		"size_tiles": size_tiles,
		"vision_ft": vision_ft,
		"hp": hp,
		"max_hp": max_hp,
		"temp_hp": temp_hp,
		"ac": ac,
		"character_ref": character_ref,
		"character_data": character_data.duplicate(true),
		"class": class_name_hint,
		"level": level_hint,
		"elevation_ft": elevation_ft,
		"conditions": conditions.duplicate(),
		"exhaustion_level": exhaustion_level,
		"base_speed_ft": base_speed_ft,
		"remaining_speed_ft": remaining_speed_ft,
		"turn_resources": turn_resources.duplicate(true),
	}


func _compute_base_attacks_per_action() -> int:
	var level: int = level_hint
	var class_name_key: String = class_name_hint
	if not character_ref.is_empty():
		var char_path: String = "res://data/characters/%s.json" % character_ref
		if FileAccess.file_exists(char_path):
			var char_data: CharacterData = CharacterData.load_from_file(char_path)
			if char_data != null:
				level = maxi(1, char_data.level)
				class_name_key = char_data.char_class.strip_edges().to_lower()

	if _is_fighter_class(class_name_key):
		if level >= 20:
			return 4
		if level >= 11:
			return 3
		if level >= 5:
			return 2
		return 1

	if _is_extra_attack_class(class_name_key) and level >= 5:
		return 2
	return 1


func _is_fighter_class(class_name_key: String) -> bool:
	return class_name_key == "fighter" or class_name_key == "战士"


func _is_extra_attack_class(class_name_key: String) -> bool:
	var melee_classes: Array[String] = [
		"fighter",
		"战士",
		"barbarian",
		"野蛮人",
		"paladin",
		"圣武士",
		"ranger",
		"游侠",
		"monk",
		"武僧",
	]
	return melee_classes.has(class_name_key)


func _draw() -> void:
	var half_size: float = float(size_tiles * tile_size_px) * 0.5
	var ring_color: Color = COLOR_NEUTRAL
	if faction == "pc":
		ring_color = COLOR_PC
	elif faction == "enemy":
		ring_color = COLOR_ENEMY

	# 阵营脚底环
	draw_arc(Vector2(0.0, half_size * 0.35), half_size * 0.78, 0.0, TAU, 24, ring_color, 1.5)

	# 选中框
	if is_selected:
		var sel_rect: Rect2 = Rect2(
			Vector2(-half_size, -half_size),
			Vector2(half_size * 2.0, half_size * 2.0)
		)
		draw_rect(sel_rect, COLOR_SELECTED, false, 1.5)

	# 目标锁定框
	if is_targeted:
		var reticle_color: Color = Color("#FF4455")
		var left: float = -half_size - 2.0
		var top: float = -half_size - 2.0
		var right: float = half_size + 2.0
		var bottom: float = half_size + 2.0
		var corner_len: float = maxf(4.0, half_size * 0.42)
		var thickness: float = 2.0
		# 左上角
		draw_rect(Rect2(Vector2(left, top), Vector2(corner_len, thickness)), reticle_color, true)
		draw_rect(Rect2(Vector2(left, top), Vector2(thickness, corner_len)), reticle_color, true)
		# 右上角
		draw_rect(Rect2(Vector2(right - corner_len, top), Vector2(corner_len, thickness)), reticle_color, true)
		draw_rect(Rect2(Vector2(right - thickness, top), Vector2(thickness, corner_len)), reticle_color, true)
		# 左下角
		draw_rect(Rect2(Vector2(left, bottom - thickness), Vector2(corner_len, thickness)), reticle_color, true)
		draw_rect(Rect2(Vector2(left, bottom - corner_len), Vector2(thickness, corner_len)), reticle_color, true)
		# 右下角
		draw_rect(Rect2(Vector2(right - corner_len, bottom - thickness), Vector2(corner_len, thickness)), reticle_color, true)
		draw_rect(Rect2(Vector2(right - thickness, bottom - corner_len), Vector2(thickness, corner_len)), reticle_color, true)

	# 头顶迷你 HP 条
	var bar_w: float = float(size_tiles * tile_size_px) - 2.0
	var bar_h: float = 2.0
	var bar_pos: Vector2 = Vector2(-bar_w * 0.5, -half_size - 3.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.08, 0.08, 0.1, 0.85), true)

	var ratio: float = clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	var hp_color: Color = Color(0.24, 0.82, 0.36, 1.0)
	if ratio <= 0.25:
		hp_color = Color(0.88, 0.24, 0.24, 1.0)
	elif ratio <= 0.5:
		hp_color = Color(0.95, 0.74, 0.2, 1.0)
	if ratio > 0.0:
		draw_rect(Rect2(bar_pos, Vector2(bar_w * ratio, bar_h)), hp_color, true)

	# 状态与力竭简洁缩写提示
	var badges: PackedStringArray = PackedStringArray()
	var rules: Node = get_node_or_null("/root/Rules5r")
	var cond_map: Dictionary = rules.get("CONDITIONS") as Dictionary if rules != null else {}
	for cond: String in conditions:
		if cond_map.has(cond):
			var info: Dictionary = cond_map[cond] as Dictionary
			badges.append(str(info.get("short", cond.left(1).to_upper())))
		else:
			badges.append(cond.left(1).to_upper())
	if exhaustion_level > 0:
		badges.append("E%d" % exhaustion_level)

	if not badges.is_empty():
		var badge_text: String = " ".join(badges)
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var font_size: int = 8
			var text_pos: Vector2 = Vector2(-half_size, half_size + 7.0)
			draw_string(font, text_pos, badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#F5B041"))


static func _create_radial_light_texture() -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
