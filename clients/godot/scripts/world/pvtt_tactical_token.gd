extends Node3D
class_name PvttTacticalToken
## PVTT 3D HD-2D 战棋微缩立牌棋子（Node3D + 鎏金底座 + 像素立牌 Sprite3D + 3D 血条）
## 完整实现 ActionBus / CombatWorkflowCPR / CampaignSaveManager 所需的 Token 接口契约。

var instance_id: String = ""
var asset_id: String = ""
var character_ref: String = ""
var token_name: String = ""
var faction: String = "player" # "player" | "enemy" | "neutral"
var grid_pos: Vector2i = Vector2i.ZERO
var size_tiles: int = 1
var hp: int = 10
var max_hp: int = 10
var temp_hp: int = 0
var ac: int = 10
var base_speed_ft: int = 30
var remaining_speed_ft: int = 30
var elevation_ft: int = 0
var conditions: Array = []
var exhaustion_level: int = 0
var turn_resources: Dictionary = {"action": true, "bonus": true, "reaction": true}
var character_data: Dictionary = {}

var _is_selected: bool = false
var _is_active_turn: bool = false
var _is_targeted: bool = false

var _standee_pivot: Node3D
var _sprite: Sprite3D
var _ring_mesh: MeshInstance3D
var _halo_mesh: MeshInstance3D
var _hp_fill_mesh: MeshInstance3D
var _hp_fill_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _bob_time: float = 0.0

func setup_from_combatant(c: Dictionary, start_grid: Vector2i, _tile_px: float = 54.0) -> void:
	instance_id = str(c.get("id", "token"))
	token_name = str(c.get("name", instance_id))
	faction = "player" if bool(c.get("ally", false)) else "enemy"
	grid_pos = start_grid
	hp = int(c.get("hp", 10))
	max_hp = maxi(1, int(c.get("max_hp", 10)))
	temp_hp = int(c.get("temp_hp", 0))
	ac = int(c.get("ac", 10))
	base_speed_ft = int(c.get("speed_ft", 30))
	remaining_speed_ft = base_speed_ft
	conditions = (c.get("conditions", []) as Array).duplicate()
	exhaustion_level = int(c.get("exhaustion_level", 0))
	turn_resources = (c.get("action_economy", {"action": true, "bonus": true, "reaction": true}) as Dictionary).duplicate(true)
	asset_id = str(c.get("portrait", ""))
	_build_3d_miniature()
	_refresh_visuals()

func _build_3d_miniature() -> void:
	for ch in get_children():
		ch.queue_free()

	var radius := 0.40 * float(size_tiles)
	var faction_col := PvttTokens.COL_EMERALD if faction == "player" else PvttTokens.COL_CRIMSON

	# 1. Walnut pedestal disc
	var base_mi := MeshInstance3D.new()
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = radius
	base_cyl.bottom_radius = radius * 1.08
	base_cyl.height = 0.10
	base_cyl.radial_segments = 24
	base_mi.mesh = base_cyl
	base_mi.position = Vector3(0.0, 0.05, 0.0)
	base_mi.material_override = PvttHD2DTextures.get_material("walnut", Vector3(2, 2, 2), 0.7)
	base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(base_mi)

	# 2. Faction gilded outer ring
	_ring_mesh = MeshInstance3D.new()
	var ring_torus := TorusMesh.new()
	ring_torus.inner_radius = radius * 0.88
	ring_torus.outer_radius = radius * 1.06
	ring_torus.rings = 24
	ring_torus.ring_segments = 10
	_ring_mesh.mesh = ring_torus
	_ring_mesh.position = Vector3(0.0, 0.09, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = faction_col
	ring_mat.metallic = 0.55
	ring_mat.roughness = 0.35
	ring_mat.emission_enabled = true
	ring_mat.emission = faction_col
	ring_mat.emission_energy_multiplier = 0.35
	_ring_mesh.material_override = ring_mat
	add_child(_ring_mesh)

	# 3. Selection / Active-turn / Targeted ground halo
	_halo_mesh = MeshInstance3D.new()
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = radius * 1.12
	halo_torus.outer_radius = radius * 1.28
	halo_torus.rings = 28
	halo_torus.ring_segments = 8
	_halo_mesh.mesh = halo_torus
	_halo_mesh.position = Vector3(0.0, 0.04, 0.0)
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.albedo_color = PvttTokens.COL_BRASS_BRIGHT
	_halo_mesh.material_override = _halo_mat
	_halo_mesh.visible = false
	add_child(_halo_mesh)

	# 4. Upright HD-2D Pixel Standee (billboarded around Y axis)
	_standee_pivot = Node3D.new()
	_standee_pivot.position = Vector3(0.0, 0.10, 0.0)
	add_child(_standee_pivot)

	# Gilded standee backing card (subtle depth in 3D)
	var backing := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(0.84, 0.84)
	backing.mesh = bq
	backing.position = Vector3(0.0, 0.48, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = PvttTokens.COL_BRASS
	bmat.metallic = 0.65
	bmat.roughness = 0.35
	bmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	backing.material_override = bmat
	backing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_standee_pivot.add_child(backing)

	_sprite = Sprite3D.new()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.position = Vector3(0.0, 0.48, 0.02)
	_sprite.render_priority = 2
	if not asset_id.is_empty() and ResourceLoader.exists(asset_id):
		var tex := load(asset_id) as Texture2D
		if tex != null:
			_sprite.texture = tex
			var max_dim := maxf(1.0, maxf(float(tex.get_width()), float(tex.get_height())))
			_sprite.pixel_size = 0.74 / max_dim
	_standee_pivot.add_child(_sprite)

	# 5. Floating 3D HP bar above standee
	var hp_bg := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(0.80, 0.10)
	hp_bg.mesh = bg_quad
	hp_bg.position = Vector3(0.0, 1.02, 0.0)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.07, 0.06, 0.05, 0.92)
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hp_bg.material_override = bg_mat
	_standee_pivot.add_child(hp_bg)

	_hp_fill_mesh = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(0.74, 0.06)
	_hp_fill_mesh.mesh = fill_quad
	_hp_fill_mesh.position = Vector3(0.0, 1.02, 0.0)
	_hp_fill_mat = StandardMaterial3D.new()
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill_mat.albedo_color = faction_col
	_hp_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_fill_mat.no_depth_test = true
	_hp_fill_mesh.material_override = _hp_fill_mat
	_standee_pivot.add_child(_hp_fill_mesh)

func _process(delta: float) -> void:
	if _standee_pivot == null:
		return
	if _is_active_turn or _is_selected:
		_bob_time += delta * 3.2
		_standee_pivot.position.y = 0.10 + sin(_bob_time) * 0.035
	else:
		_standee_pivot.position.y = lerpf(_standee_pivot.position.y, 0.10, minf(1.0, delta * 8.0))

func _refresh_visuals() -> void:
	if _halo_mesh != null and _halo_mat != null:
		if _is_targeted:
			_halo_mesh.visible = true
			_halo_mat.albedo_color = PvttTokens.COL_CRIMSON
		elif _is_active_turn:
			_halo_mesh.visible = true
			_halo_mat.albedo_color = PvttTokens.COL_BRASS_BRIGHT
		elif _is_selected:
			_halo_mesh.visible = true
			_halo_mat.albedo_color = PvttTokens.COL_ARCANE
		else:
			_halo_mesh.visible = false

	if _hp_fill_mesh != null:
		var ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
		_hp_fill_mesh.scale.x = maxf(0.01, ratio)
		_hp_fill_mesh.visible = hp > 0

func set_grid_pos(new_pos: Vector2i, _tile_px: float = 54.0) -> void:
	grid_pos = new_pos

func update_hp(new_hp: int, new_max: int) -> void:
	hp = clampi(new_hp, 0, maxi(1, new_max))
	max_hp = maxi(1, new_max)
	_refresh_visuals()

func update_temp_hp(new_temp: int) -> void:
	temp_hp = maxi(0, new_temp)
	_refresh_visuals()

func update_conditions(new_conds: Array, new_exh: int) -> void:
	conditions = new_conds.duplicate()
	exhaustion_level = clampi(new_exh, 0, 6)

func set_highlight_state(selected: bool, active_turn: bool, targeted: bool = false) -> void:
	_is_selected = selected
	_is_active_turn = active_turn
	_is_targeted = targeted
	_refresh_visuals()

func get_turn_resources_snapshot() -> Dictionary:
	return turn_resources.duplicate(true)

func to_token_data() -> Dictionary:
	return {
		"instance_id": instance_id,
		"asset_id": asset_id,
		"character_ref": character_ref,
		"name": token_name,
		"faction": faction,
		"grid_pos": grid_pos,
		"size_tiles": size_tiles,
		"hp": hp,
		"max_hp": max_hp,
		"temp_hp": temp_hp,
		"ac": ac,
		"base_speed_ft": base_speed_ft,
		"remaining_speed_ft": remaining_speed_ft,
		"elevation_ft": elevation_ft,
		"conditions": conditions.duplicate(),
		"exhaustion_level": exhaustion_level,
		"turn_resources": turn_resources.duplicate(true),
	}
