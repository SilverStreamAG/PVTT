extends Control
class_name PvttTacticalMap
## PVTT 实时 HD-2D 3D 正交战术地图渲染器（1:1 移植自 modules/hd2d-map-toolkit）
## - 使用 assets/hd2d/biomes/ 42 张原图实时拼装地形、二层木台、楼梯、桥梁、墙体/开关门/发光窗、道具、地毯与地表
## - 使用 assets/hd2d/heroes/ 高清 8 帧像素小人（fighter_8f_hd / wizard_8f_hd）跑 3D 多层 A* 寻路与攻击动画
## - 默认不叠加多余棋盘线（Grid 按钮按需开关），支持 Q/E 90° 旋转相机与前墙自动剖切

signal spell_target_confirmed(action: Dictionary, caster_screen: Vector2, target_screen: Vector2, target_grid: Vector2i, hit_token_ids: Array[String], reactions: Array[String])
signal spell_target_cancelled()
signal token_selected(token_id: String)

enum ToolMode { SELECT_MOVE, MEASURE, DRAW, SPELL_TARGET }

const BIOME_TEX_DIR := "res://assets/hd2d/biomes/"
const HERO_FIGHTER_TEX := "res://assets/hd2d/heroes/paladin_m_8f_hd.png"
const HERO_WIZARD_TEX := "res://assets/hd2d/heroes/wizard_m_8f_hd.png"
const HERO_RANGER_F_TEX := "res://assets/hd2d/heroes/ranger_f_8f_hd.png"

const PROP_SPECS := {
	"prop_pine":      {"scale": 2.55, "light": null},
	"prop_maple":     {"scale": 2.45, "light": null},
	"prop_ginkgo":    {"scale": 2.50, "light": null},
	"prop_palm":      {"scale": 2.55, "light": null},
	"prop_obelisk":   {"scale": 2.25, "light": null},
	"prop_boulder":   {"scale": 1.35, "light": null},
	"prop_lantern":   {"scale": 1.35, "light": {"color": "#ffc66e", "energy": 1.4, "range": 4.8, "y": 0.9, "mode": "steady"}},
	"prop_shrine":    {"scale": 1.60, "light": null},
	"prop_table":     {"scale": 1.42, "light": {"color": "#ffb85c", "energy": 0.65, "range": 3.0, "y": 0.65, "mode": "steady"}},
	"prop_bar":       {"scale": 1.92, "light": null},
	"prop_barrels":   {"scale": 1.30, "light": null},
	"prop_bookshelf": {"scale": 1.80, "light": {"color": "#ffc978", "energy": 0.55, "range": 2.8, "y": 0.85, "mode": "steady"}},
	"prop_hearth":    {"scale": 2.15, "light": {"color": "#ff7b29", "energy": 2.4, "range": 7.0, "y": 0.75, "mode": "flicker"}},
	"prop_railing":   {"scale": 1.48, "light": null},
	"prop_pillar":    {"scale": 2.35, "light": null},
	"prop_brazier":   {"scale": 1.50, "light": {"color": "#ff6e1f", "energy": 2.2, "range": 6.5, "y": 0.95, "mode": "flicker"}},
	"prop_altar":     {"scale": 1.82, "light": {"color": "#38e2ff", "energy": 1.6, "range": 5.2, "y": 0.60, "mode": "pulse"}},
	"prop_chest":     {"scale": 1.08, "light": null},
	"prop_rubble":    {"scale": 1.40, "light": null},
	"prop_gate":      {"scale": 2.25, "light": null},
	# --- Pack 01: Interior Tavern & Gothic Town ---
	"prop_forge_furnace":    {"scale": 2.25, "light": {"color": "#ff7220", "energy": 2.5, "range": 7.0, "y": 0.80, "mode": "flicker"}},
	"prop_anvil_bench":      {"scale": 1.28, "light": null},
	"prop_quench_trough":    {"scale": 1.28, "light": null},
	"prop_weapon_rack":      {"scale": 1.65, "light": null},
	"prop_armor_stand":      {"scale": 1.80, "light": null},
	"prop_market_stall_red": {"scale": 2.15, "light": null},
	"prop_market_stall_gold":{"scale": 2.15, "light": null},
	"prop_gothic_lamp":      {"scale": 2.05, "light": {"color": "#ffcc70", "energy": 1.7, "range": 5.2, "y": 1.40, "mode": "steady"}},
	"prop_plaza_fountain":   {"scale": 2.10, "light": null},
	"prop_merchant_cart":    {"scale": 1.75, "light": null},
	"prop_tavern_booth":     {"scale": 1.55, "light": null},
	"prop_notice_board":     {"scale": 1.55, "light": null},
	"prop_street_crates":    {"scale": 1.28, "light": null},
	"prop_town_well":        {"scale": 1.75, "light": null},
	# --- Pack 02: Arcane Library & Temple ---
	"prop_arcane_bookshelf": {"scale": 2.10, "light": null},
	"prop_orrery_desk":      {"scale": 1.75, "light": {"color": "#66dcff", "energy": 1.3, "range": 4.5, "y": 0.90, "mode": "pulse"}},
	"prop_temple_altar":     {"scale": 2.05, "light": {"color": "#ffe08a", "energy": 1.8, "range": 5.5, "y": 0.90, "mode": "pulse"}},
	"prop_mansion_fireplace":{"scale": 2.15, "light": {"color": "#ff7a28", "energy": 2.2, "range": 6.2, "y": 0.75, "mode": "flicker"}},
	"prop_alchemy_table":    {"scale": 1.55, "light": {"color": "#58e2b8", "energy": 1.1, "range": 3.8, "y": 0.75, "mode": "pulse"}},
	"prop_lectern_tome":     {"scale": 1.45, "light": {"color": "#ffe49a", "energy": 0.9, "range": 3.2, "y": 0.80, "mode": "steady"}},
	"prop_church_pew":       {"scale": 1.38, "light": null},
	"prop_marble_statue":    {"scale": 2.25, "light": null},
	"prop_candelabra_gold":  {"scale": 1.85, "light": {"color": "#ffd078", "energy": 1.5, "range": 4.8, "y": 1.20, "mode": "flicker"}},
	"prop_velvet_armchair":  {"scale": 1.35, "light": null},
	"prop_arcane_globe":     {"scale": 1.75, "light": {"color": "#56d4ff", "energy": 1.5, "range": 4.8, "y": 1.00, "mode": "pulse"}},
	"prop_potion_shelf":     {"scale": 1.75, "light": null},
	"prop_temple_brazier_gold":{"scale": 1.60, "light": {"color": "#ffa438", "energy": 1.9, "range": 5.4, "y": 1.00, "mode": "flicker"}},
	"prop_grandfather_clock":{"scale": 2.15, "light": null},
	# --- Pack 03: Dungeon, Crypt & Mine ---
	"prop_glow_crystal":     {"scale": 1.65, "light": {"color": "#58d8ff", "energy": 1.6, "range": 4.8, "y": 0.80, "mode": "pulse"}},
	"prop_crypt_brazier":    {"scale": 1.55, "light": {"color": "#ff7828", "energy": 1.9, "range": 5.4, "y": 0.95, "mode": "flicker"}},
	"prop_sarcophagus":      {"scale": 1.50, "light": null},
	"prop_dwarf_dome":       {"scale": 2.20, "light": null},
	"prop_mine_cart":        {"scale": 1.40, "light": null},
	"prop_dungeon_pillar":   {"scale": 2.35, "light": null},
	"prop_iron_cage":        {"scale": 1.85, "light": null},
	"prop_crypt_urns":       {"scale": 1.15, "light": null},
	"prop_stalagmite":       {"scale": 1.90, "light": null},
	"prop_treasure_hoard":   {"scale": 1.35, "light": {"color": "#ffd866", "energy": 1.1, "range": 3.5, "y": 0.50, "mode": "pulse"}},
	"prop_mine_lantern_post":{"scale": 1.85, "light": {"color": "#ffbe58", "energy": 1.5, "range": 4.6, "y": 1.25, "mode": "flicker"}},
	"prop_wall_chains":      {"scale": 1.50, "light": null},
	"prop_crypt_well":       {"scale": 1.65, "light": null},
	"prop_glow_mushroom":    {"scale": 1.25, "light": {"color": "#64f0b8", "energy": 1.0, "range": 3.4, "y": 0.45, "mode": "pulse"}},
	# --- Pack 04: Snow & Polar ---
	"prop_snow_campfire":    {"scale": 1.35, "light": {"color": "#ff7d28", "energy": 2.4, "range": 6.5, "y": 0.65, "mode": "flicker"}},
	"prop_ice_altar":        {"scale": 1.95, "light": {"color": "#68e4ff", "energy": 1.9, "range": 5.6, "y": 0.85, "mode": "pulse"}},
	"prop_snow_pine":        {"scale": 2.55, "light": null},
	"prop_fur_tent":         {"scale": 2.15, "light": null},
	"prop_snow_sled":        {"scale": 1.42, "light": null},
	"prop_firewood_stack":   {"scale": 1.22, "light": null},
	"prop_ice_stalagmite":   {"scale": 1.95, "light": null},
	"prop_nordic_braziers":  {"scale": 1.58, "light": {"color": "#ff862c", "energy": 1.9, "range": 5.2, "y": 0.95, "mode": "flicker"}},
	"prop_snow_boulder":     {"scale": 1.42, "light": null},
	"prop_frozen_barrels":   {"scale": 1.30, "light": null},
	"prop_wolf_banner":      {"scale": 2.05, "light": null},
	"prop_dead_winter_stump":{"scale": 1.30, "light": null},
	"prop_ice_chest":        {"scale": 1.15, "light": null},
	# --- Pack 05: Castle & Ruins ---
	"prop_war_tent":         {"scale": 2.20, "light": null},
	"prop_ruin_pillar":      {"scale": 2.30, "light": null},
	"prop_royal_throne":     {"scale": 2.05, "light": null},
	"prop_ballista":         {"scale": 1.65, "light": null},
	"prop_banner_stand":     {"scale": 2.05, "light": null},
	"prop_knight_statue":    {"scale": 2.25, "light": null},
	"prop_siege_barricade":  {"scale": 1.45, "light": null},
	"prop_castle_brazier":   {"scale": 1.58, "light": {"color": "#ff8428", "energy": 1.9, "range": 5.4, "y": 0.95, "mode": "flicker"}},
	"prop_weapon_crate_fort":{"scale": 1.30, "light": null},
	"prop_training_dummy":   {"scale": 1.55, "light": null},
	"prop_ruin_obelisk":     {"scale": 2.25, "light": null},
	"prop_banquet_table":    {"scale": 1.55, "light": null},
	"prop_collapsed_arch_pile":{"scale": 1.55, "light": null},
	"prop_castle_well":      {"scale": 1.75, "light": null},
	# --- Pack 06: Wilderness Extreme ---
	"prop_gnarled_tree":     {"scale": 2.55, "light": null},
	"prop_grove_fountain":   {"scale": 2.05, "light": null},
	"prop_magma_vent":       {"scale": 1.55, "light": {"color": "#ff5014", "energy": 2.0, "range": 5.2, "y": 0.60, "mode": "flicker"}},
	"prop_obsidian_crystal": {"scale": 1.85, "light": null},
	"prop_swamp_totem":      {"scale": 1.95, "light": {"color": "#72e88c", "energy": 1.2, "range": 4.0, "y": 1.10, "mode": "pulse"}},
	"prop_swamp_reed_clump": {"scale": 1.35, "light": null},
	"prop_elven_lantern":    {"scale": 1.85, "light": {"color": "#9ef2d8", "energy": 1.5, "range": 4.8, "y": 1.15, "mode": "pulse"}},
	"prop_giant_toadstool":  {"scale": 1.75, "light": null},
	"prop_sunken_rowboat":   {"scale": 1.50, "light": null},
	"prop_volcanic_boulder": {"scale": 1.45, "light": null},
	# --- Pack 07: Planar & Night Lighting ---
	"prop_fire_portal":      {"scale": 2.40, "light": {"color": "#ff5e1a", "energy": 2.6, "range": 6.8, "y": 1.10, "mode": "flicker"}},
	"prop_arcane_portal":    {"scale": 2.40, "light": {"color": "#52ccff", "energy": 2.5, "range": 6.8, "y": 1.10, "mode": "pulse"}},
	"prop_astral_obelisk":   {"scale": 2.35, "light": {"color": "#88b4ff", "energy": 1.2, "range": 4.4, "y": 1.20, "mode": "pulse"}},
	"prop_night_lantern":    {"scale": 1.85, "light": {"color": "#ffcc72", "energy": 1.5, "range": 4.8, "y": 1.20, "mode": "steady"}},
	"prop_fey_tree_glow":    {"scale": 2.55, "light": {"color": "#7ef0e8", "energy": 1.4, "range": 5.0, "y": 1.30, "mode": "pulse"}},
	"prop_moon_brazier":     {"scale": 1.58, "light": {"color": "#80d8ff", "energy": 1.7, "range": 5.0, "y": 0.95, "mode": "pulse"}},
	"prop_astral_sundial_pillar":{"scale": 2.05, "light": {"color": "#a8c8ff", "energy": 1.1, "range": 4.0, "y": 1.10, "mode": "steady"}},
	"prop_waystone_rune":    {"scale": 1.70, "light": {"color": "#60c8ff", "energy": 1.1, "range": 4.0, "y": 0.90, "mode": "pulse"}},
	"prop_night_campfire":   {"scale": 1.35, "light": {"color": "#ff8028", "energy": 2.2, "range": 6.0, "y": 0.65, "mode": "flicker"}},
	"prop_floating_crystal_orb":{"scale": 1.95, "light": {"color": "#a87aff", "energy": 2.2, "range": 6.2, "y": 1.10, "mode": "pulse"}},
	"prop_fey_lantern_flower":{"scale": 1.35, "light": {"color": "#88f2d8", "energy": 1.0, "range": 3.6, "y": 0.70, "mode": "pulse"}},
	"prop_planar_mirror":    {"scale": 2.05, "light": {"color": "#a6d4ff", "energy": 1.3, "range": 4.2, "y": 1.00, "mode": "pulse"}},
	"prop_night_tent":       {"scale": 2.10, "light": null},
}

var map_data: PvttMapV4Loader = null
var tokens_by_id: Dictionary = {} # String -> PvttTacticalToken
var selected_token_id: String = ""
var tool_mode: ToolMode = ToolMode.SELECT_MOVE
var show_grid: bool = false
var show_fog: bool = false
var auto_cutaway: bool = true

# 法术瞄准状态
var _pending_spell: Dictionary = {}
var _hover_grid: Vector2i = Vector2i(-1, -1)
var _measure_start: Vector2i = Vector2i(-1, -1)
var _active_path_preview: Array[Vector2i] = []
var _hover_path_preview: Array[Vector2i] = []
var _hover_path_over_budget: bool = false
var _hover_los_blocked: bool = false

# 3D 视口与相机状态（1:1 复刻 hd2d-map-toolkit）
var _vp_container: SubViewportContainer
var _viewport: SubViewport
var _world_root: Node3D
var _camera: Camera3D
var _world_env: WorldEnvironment
var _dir_light: DirectionalLight3D

var _terrain_group: Node3D
var _deck_group: Node3D
var _wall_group: Node3D
var _prop_group: Node3D
var _surface_group: Node3D
var _grid_group: Node3D
var _overlay_group: Node3D
var _unit_group: Node3D
var _mech_group: Node3D
var _roof_group: Node3D
var _fog_group: Node3D

var _cam_target_angle: float = PI * 0.25
var _cam_current_angle: float = PI * 0.25
var _cam_elev: float = PI / 4.8
var _cam_dist: float = 26.0
var _cam_size: float = 11.4
var _cam_pan: Vector3 = Vector3(7.0, 0.4, 7.0)
var _is_panning: bool = false
var _last_mouse: Vector2 = Vector2.ZERO

# 动态动画列表与贴图缓存
var _tex_cache: Dictionary = {} # String -> Texture2D
var _door_anim_targets: Array[Dictionary] = [] # {pivot: Node3D, wall_index: int, world_pos: Vector3}
var _destructible_targets: Array[Dictionary] = [] # {wall_index: int, world_pos: Vector3, label: Label3D}
var _mech_targets: Array[Dictionary] = [] # {index: int, type: String, handle: Node3D, plate: MeshInstance3D, plate_mat: StandardMaterial3D, world_pos: Vector3}
var _roof_targets: Array[Dictionary] = [] # {node: Node3D, mat: StandardMaterial3D, x0: float, z0: float, x1: float, z1: float, alpha: float}
var _fog_tiles: Dictionary = {} # Vector2i -> MeshInstance3D
var _fog_mats: Dictionary = {} # Vector2i -> StandardMaterial3D
var _fog_state: Dictionary = {} # Vector2i -> int (0=unseen, 1=explored, 2=visible)
var _animated_lights: Array[Dictionary] = [] # {light: OmniLight3D, base: float, mode: String, phase: float}
var _hover_cursor_mesh: MeshInstance3D
var _time_acc: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	_setup_3d_viewport()
	load_biome("tavern")
	if Engine.has_singleton("ActionBus") or has_node("/root/ActionBus"):
		var bus: Node = get_node_or_null("/root/ActionBus")
		if bus != null and bus.has_method("bind_battle_map"):
			bus.call("bind_battle_map", self)
		if bus != null and bus.has_signal("token_hp_changed") and not bus.is_connected("token_hp_changed", _on_bus_hp_changed):
			bus.connect("token_hp_changed", _on_bus_hp_changed)
		if bus != null and bus.has_signal("token_conditions_changed") and not bus.is_connected("token_conditions_changed", _on_bus_conditions_changed):
			bus.connect("token_conditions_changed", _on_bus_conditions_changed)
	if has_node("/root/GameState"):
		var gs: Node = get_node("/root/GameState")
		if gs.has_signal("turn_changed") and not gs.is_connected("turn_changed", _on_gs_turn_changed):
			gs.connect("turn_changed", _on_gs_turn_changed)

func _setup_3d_viewport() -> void:
	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.world_3d = World3D.new()
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	_vp_container.add_child(_viewport)

	_world_root = Node3D.new()
	_world_root.name = "HD2DWorld"
	_viewport.add_child(_world_root)

	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1c1512")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ffdfa8")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world_env.environment = env
	_world_root.add_child(_world_env)

	_dir_light = DirectionalLight3D.new()
	_dir_light.light_color = Color("#ffcf87")
	_dir_light.light_energy = 0.95
	_dir_light.shadow_enabled = true
	_dir_light.shadow_bias = 0.04
	_world_root.add_child(_dir_light)
	_dir_light.look_at_from_position(Vector3(14.0, 22.0, 10.0), Vector3(7.0, 0.0, 7.0), Vector3.UP)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = _cam_size
	_camera.near = 0.1
	_camera.far = 120.0
	_camera.current = true
	_world_root.add_child(_camera)

	_terrain_group = _add_group("TerrainGroup")
	_deck_group = _add_group("DeckGroup")
	_wall_group = _add_group("WallGroup")
	_surface_group = _add_group("SurfaceGroup")
	_prop_group = _add_group("PropGroup")
	_grid_group = _add_group("GridGroup")
	_overlay_group = _add_group("OverlayGroup")
	_unit_group = _add_group("UnitGroup")
	_mech_group = _add_group("MechGroup")
	_roof_group = _add_group("RoofGroup")
	_fog_group = _add_group("FogGroup")

	# 悬停单格轻量光标
	_hover_cursor_mesh = _make_flat_tile_mesh(Color(0.95, 0.80, 0.42, 0.28), 0.94)
	_hover_cursor_mesh.visible = false
	_world_root.add_child(_hover_cursor_mesh)

	_update_camera_transform()

func _add_group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_world_root.add_child(n)
	return n

func _clear_group(g: Node3D) -> void:
	if g == null:
		return
	for c in g.get_children():
		c.queue_free()

func _load_biome_tex(filename: String) -> Texture2D:
	var key: String = filename if filename.ends_with(".png") else (filename + ".png")
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D
	var full_path: String = BIOME_TEX_DIR + key
	if ResourceLoader.exists(full_path):
		var tex: Texture2D = load(full_path) as Texture2D
		_tex_cache[key] = tex
		return tex
	return null

func _make_pixel_mat(tex_name: String, uv_scale: Vector3 = Vector3.ONE, tint: Color = Color.WHITE, transparent: bool = false, unshaded: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var tex: Texture2D = _load_biome_tex(tex_name)
	if tex != null:
		mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = uv_scale
	mat.roughness = 0.92
	mat.metallic = 0.0
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

# =========================================================================
# BIOME & V4 MAP LOADING
# =========================================================================
func load_biome(biome_key: String) -> void:
	map_data = PvttMapV4Loader.create_biome_preset(biome_key)
	_apply_biome_lighting(biome_key)
	_cam_pan = Vector3(float(map_data.map_size.x) * 0.5, 0.4, float(map_data.map_size.y) * 0.5)
	_cam_size = 11.4
	_camera.size = _cam_size
	_fog_state.clear()
	_rebuild_scene_geometry()
	_spawn_default_tokens()
	_recompute_fog()
	_update_camera_transform()

func load_v4_json_file(path: String) -> bool:
	var loaded: PvttMapV4Loader = PvttMapV4Loader.load_from_file(path)
	if loaded == null:
		return false
	map_data = loaded
	_apply_biome_lighting(map_data.biome)
	_cam_pan = Vector3(float(map_data.map_size.x) * 0.5, 0.4, float(map_data.map_size.y) * 0.5)
	_fog_state.clear()
	_rebuild_scene_geometry()
	_spawn_default_tokens()
	_recompute_fog()
	_update_camera_transform()
	return true

func _apply_biome_lighting(biome_key: String) -> void:
	var env: Environment = _world_env.environment
	match biome_key:
		"tavern":
			env.background_color = Color("#1c1512")
			env.ambient_light_color = Color("#ffdfa8")
			env.ambient_light_energy = 0.68
			_dir_light.light_color = Color("#ffcf87")
			_dir_light.light_energy = 0.92
		"dungeon":
			env.background_color = Color("#0f131b")
			env.ambient_light_color = Color("#88a4cc")
			env.ambient_light_energy = 0.50
			_dir_light.light_color = Color("#9cb6de")
			_dir_light.light_energy = 0.65
		"forest":
			env.background_color = Color("#182524")
			env.ambient_light_color = Color("#fff5d8")
			env.ambient_light_energy = 0.80
			_dir_light.light_color = Color("#fff1cc")
			_dir_light.light_energy = 1.12
		"forge_town":
			env.background_color = Color("#1a1412")
			env.ambient_light_color = Color("#ffe0b2")
			env.ambient_light_energy = 0.70
			_dir_light.light_color = Color("#ffcf88")
			_dir_light.light_energy = 0.95
		"snow_polar":
			env.background_color = Color("#101824")
			env.ambient_light_color = Color("#c2dcff")
			env.ambient_light_energy = 0.80
			_dir_light.light_color = Color("#dceeff")
			_dir_light.light_energy = 1.05
		"arcane_temple":
			env.background_color = Color("#141220")
			env.ambient_light_color = Color("#dfd8ff")
			env.ambient_light_energy = 0.72
			_dir_light.light_color = Color("#ffe4b8")
			_dir_light.light_energy = 0.90
		"volcano_planar":
			env.background_color = Color("#160f18")
			env.ambient_light_color = Color("#c89cff")
			env.ambient_light_energy = 0.56
			_dir_light.light_color = Color("#ffb38a")
			_dir_light.light_energy = 0.82
		_:
			env.background_color = Color("#291e14")
			env.ambient_light_color = Color("#ffeec2")
			env.ambient_light_energy = 0.85
			_dir_light.light_color = Color("#ffe6a3")
			_dir_light.light_energy = 1.18

func _rebuild_scene_geometry() -> void:
	_animated_lights.clear()
	_build_terrain()
	_build_decks_stairs_bridges()
	_build_walls()
	_build_props_and_decals()
	_build_surfaces()
	_build_mechanisms()
	_build_roofs()
	_rebuild_fog_mesh()
	_rebuild_grid_overlay()
	_rebuild_aoe_overlay()

# =========================================================================
# 1. TERRAIN & WATER
# =========================================================================
func _build_terrain() -> void:
	_clear_group(_terrain_group)
	if map_data == null:
		return
	var mw: float = float(map_data.map_size.x)
	var mh: float = float(map_data.map_size.y)
	var subdiv: int = 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step_x: float = mw / float(subdiv)
	var step_z: float = mh / float(subdiv)
	for iz in range(subdiv):
		for ix in range(subdiv):
			var x0: float = float(ix) * step_x
			var x1: float = float(ix + 1) * step_x
			var z0: float = float(iz) * step_z
			var z1: float = float(iz + 1) * step_z
			var v00 := Vector3(x0, map_data.sample_terrain_height(x0, z0), z0)
			var v10 := Vector3(x1, map_data.sample_terrain_height(x1, z0), z0)
			var v11 := Vector3(x1, map_data.sample_terrain_height(x1, z1), z1)
			var v01 := Vector3(x0, map_data.sample_terrain_height(x0, z1), z1)
			var uv00 := Vector2(x0 * 0.5, z0 * 0.5)
			var uv10 := Vector2(x1 * 0.5, z0 * 0.5)
			var uv11 := Vector2(x1 * 0.5, z1 * 0.5)
			var uv01 := Vector2(x0 * 0.5, z1 * 0.5)

			st.set_uv(uv00); st.add_vertex(v00)
			st.set_uv(uv10); st.add_vertex(v10)
			st.set_uv(uv11); st.add_vertex(v11)

			st.set_uv(uv00); st.add_vertex(v00)
			st.set_uv(uv11); st.add_vertex(v11)
			st.set_uv(uv01); st.add_vertex(v01)

	st.generate_normals()
	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.mesh = st.commit()
	var base_tex: String = map_data.ground_tex if not map_data.ground_tex.is_empty() else "tex_wood"
	if map_data.ground_tex.is_empty():
		match map_data.biome:
			"dungeon":        base_tex = "tex_dungeon"
			"forest":         base_tex = "tex_grass"
			"desert":         base_tex = "tex_sand"
			"forge_town":     base_tex = "tex_gothic_cobble"
			"snow_polar":     base_tex = "tex_trampled_snow"
			"arcane_temple":  base_tex = "tex_temple_marble"
			"volcano_planar": base_tex = "tex_basalt_crack"
	terrain_mesh.material_override = _make_pixel_mat(base_tex)
	_terrain_group.add_child(terrain_mesh)

	# 底座厚裙边（营造立体微缩沙盘感）
	var skirt := MeshInstance3D.new()
	var skirt_box := BoxMesh.new()
	skirt_box.size = Vector3(mw, 0.55, mh)
	skirt.mesh = skirt_box
	skirt.position = Vector3(mw * 0.5, -0.06, mh * 0.5)
	skirt.material_override = _make_pixel_mat("tex_cliff", Vector3(mw * 0.4, 0.5, mh * 0.4), Color(0.55, 0.48, 0.42))
	_terrain_group.add_child(skirt)

	# 酒馆后屋深红木地板区（x:1..5, z:7..12）
	if map_data.biome == "tavern":
		var back_floor := MeshInstance3D.new()
		var bp := PlaneMesh.new()
		bp.size = Vector2(4.0, 5.0)
		back_floor.mesh = bp
		back_floor.position = Vector3(3.0, 0.228, 9.5)
		back_floor.material_override = _make_pixel_mat("tex_mahogany", Vector3(2.0, 2.5, 1.0))
		_terrain_group.add_child(back_floor)

	# 地牢 / 森林 / 沙漠 / 雪原 / 熔岩水域平面
	if not (map_data.biome in ["tavern", "forge_town", "arcane_temple"]):
		var water := MeshInstance3D.new()
		var wp := PlaneMesh.new()
		wp.size = Vector2(mw - 0.08, mh - 0.08)
		water.mesh = wp
		water.position = Vector3(mw * 0.5, PvttMapV4Loader.WATER_Y, mh * 0.5)
		var w_col: Color = Color(0.24, 0.68, 0.72, 0.74)
		if map_data.biome == "dungeon":
			w_col = Color(0.14, 0.48, 0.46, 0.76)
		elif map_data.biome == "snow_polar":
			w_col = Color(0.32, 0.66, 0.85, 0.74)
		elif map_data.biome == "volcano_planar":
			w_col = Color(1.0, 0.32, 0.09, 0.90)
		var w_mat := StandardMaterial3D.new()
		w_mat.albedo_color = w_col
		w_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		w_mat.roughness = 0.22
		if map_data.biome == "volcano_planar":
			w_mat.emission_enabled = true
			w_mat.emission = Color("#ff4a14")
			w_mat.emission_energy_multiplier = 1.35
		water.material_override = w_mat
		_terrain_group.add_child(water)

# =========================================================================
# 2. DECKS, STAIRS, BRIDGES & LADDERS
# =========================================================================
func _build_decks_stairs_bridges() -> void:
	_clear_group(_deck_group)
	if map_data == null:
		return

	# 二层木台 / 高台
	for d in map_data.decks:
		var x0: float = float(d.get("x0", 0.0))
		var x1: float = float(d.get("x1", 1.0))
		var z0: float = float(d.get("z0", 0.0))
		var z1: float = float(d.get("z1", 1.0))
		var layer: float = float(d.get("layer", 1))
		var style: String = str(d.get("style", "wood"))
		var stilts: bool = bool(d.get("stilts", true))
		var w: float = maxf(0.2, x1 - x0)
		var depth: float = maxf(0.2, z1 - z0)
		var top_y: float = 0.22 + layer * PvttMapV4Loader.LAYER_H
		var thick: float = 0.16 if stilts else (layer * PvttMapV4Loader.LAYER_H)
		var tex_key: String = "tex_" + style
		if _load_biome_tex(tex_key) == null:
			tex_key = "tex_mahogany"

		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(w, thick, depth)
		slab.mesh = box
		slab.position = Vector3((x0 + x1) * 0.5, top_y - thick * 0.5, (z0 + z1) * 0.5)
		slab.material_override = _make_pixel_mat(tex_key, Vector3(w * 0.5, 1.0, depth * 0.5))
		_deck_group.add_child(slab)

		if stilts:
			var post_h: float = top_y - thick - 0.18
			if post_h > 0.05:
				var corners: Array[Vector2] = [
					Vector2(x0 + 0.16, z0 + 0.16), Vector2(x1 - 0.16, z0 + 0.16),
					Vector2(x0 + 0.16, z1 - 0.16), Vector2(x1 - 0.16, z1 - 0.16),
				]
				var post_mat: StandardMaterial3D = _make_pixel_mat("tex_mahogany", Vector3.ONE, Color(0.72, 0.60, 0.50))
				for c in corners:
					var post := MeshInstance3D.new()
					var pbox := BoxMesh.new()
					pbox.size = Vector3(0.14, post_h, 0.14)
					post.mesh = pbox
					post.position = Vector3(c.x, 0.18 + post_h * 0.5, c.y)
					post.material_override = post_mat
					_deck_group.add_child(post)

	# 楼梯
	for s in map_data.connectors:
		var sx: float = float(s.get("x", 0.0))
		var sz: float = float(s.get("z", 0.0))
		var layer: float = float(s.get("layer", 1))
		var style: String = str(s.get("style", "stair_wood"))
		var dir_idx: int = int(s.get("dirIdx", 1))
		var stair_root := Node3D.new()
		var base_y: float = 0.22 + (layer - 1.0) * PvttMapV4Loader.LAYER_H
		stair_root.position = Vector3(sx, base_y, sz)
		var rot_map: Array[float] = [0.0, -PI * 0.5, PI, PI * 0.5]
		stair_root.rotation.y = rot_map[dir_idx % 4]
		var smat: StandardMaterial3D = _make_pixel_mat("tex_wood" if style == "stair_wood" else "tex_dungeon")
		var steps: int = 5
		for i in range(steps):
			var frac: float = float(i + 1) / float(steps)
			var step_h: float = frac * PvttMapV4Loader.LAYER_H
			var step_m := MeshInstance3D.new()
			var sbox := BoxMesh.new()
			sbox.size = Vector3(0.96, step_h, 1.0 / float(steps))
			step_m.mesh = sbox
			step_m.position = Vector3(0.0, step_h * 0.5, 0.5 - (float(i) + 0.5) / float(steps))
			step_m.material_override = smat
			stair_root.add_child(step_m)
		_deck_group.add_child(stair_root)

	# 拱桥
	for b in map_data.bridges:
		var cx: float = float(b.get("cx", 7.0))
		var cz: float = float(b.get("cz", 7.0))
		var length: float = float(b.get("length", 4.2))
		var width: float = float(b.get("width", 2.2))
		var bdir: String = str(b.get("dir", "NS"))
		var base_y: float = float(b.get("baseY", 0.28))
		var arch_h: float = float(b.get("archH", 0.36))
		var bstyle: String = str(b.get("style", "bridge_wood"))
		var bmat: StandardMaterial3D = _make_pixel_mat("tex_wood" if bstyle == "bridge_wood" else "tex_dungeon")
		var segs: int = 10
		var seg_len: float = length / float(segs)
		for i in range(segs):
			var u: float = (float(i) + 0.5) / float(segs)
			var along: float = (u - 0.5) * length
			var y: float = base_y + sin(u * PI) * arch_h
			var seg := MeshInstance3D.new()
			var sbox := BoxMesh.new()
			sbox.size = Vector3(width, 0.16, seg_len + 0.04) if bdir == "NS" else Vector3(seg_len + 0.04, 0.16, width)
			seg.mesh = sbox
			seg.position = Vector3(cx, y - 0.08, cz + along) if bdir == "NS" else Vector3(cx + along, y - 0.08, cz)
			seg.material_override = bmat
			_deck_group.add_child(seg)

# =========================================================================
# 3. WALLS, DOORS, WINDOWS, RAILINGS & WALL TORCHES
# =========================================================================
func _is_front_cutaway_wall(w: Dictionary) -> bool:
	if not auto_cutaway:
		return false
	var op: String = str(w.get("opening", "solid"))
	if op == "fence_wood" or op == "parapet_stone" or op == "parapet_sand":
		return false
	var wx: float = float(w.get("x", 0))
	var wz: float = float(w.get("z", 0))
	var wdir: String = str(w.get("dir", "N"))
	var mx: float = wx + (0.5 if wdir == "N" else 0.0)
	var mz: float = wz + (0.0 if wdir == "N" else 0.5)
	var cam_dir := Vector2(cos(_cam_target_angle), sin(_cam_target_angle))
	var to_wall := Vector2(mx - float(map_data.map_size.x) * 0.5, mz - float(map_data.map_size.y) * 0.5)
	return to_wall.dot(cam_dir) > 2.2

func _build_walls() -> void:
	_clear_group(_wall_group)
	_door_anim_targets.clear()
	_destructible_targets.clear()
	if map_data == null:
		return

	for i in range(map_data.walls.size()):
		var w: Dictionary = map_data.walls[i]
		if bool(w.get("destroyed", false)):
			continue
		var wx: int = int(w.get("x", 0))
		var wz: int = int(w.get("z", 0))
		var wdir: String = str(w.get("dir", "N"))
		var layer: float = float(w.get("layer", 0))
		var style: String = str(w.get("style", "plaster"))
		var opening: String = str(w.get("opening", "solid"))

		var base_y: float = 0.22 + layer * PvttMapV4Loader.LAYER_H
		var is_cutaway: bool = _is_front_cutaway_wall(w)
		var is_half: bool = (opening == "fence_wood" or opening == "parapet_stone" or opening == "parapet_sand")
		var wall_h: float = 0.26 if is_cutaway else (0.52 if is_half else PvttMapV4Loader.WALL_H)

		var tex_key: String = "tex_plaster_wall"
		match style:
			"crypt": tex_key = "tex_crypt_wall"
			"wood":  tex_key = "tex_wood"
			"stone": tex_key = "tex_sandstone"
			_:
				var custom_key: String = style if style.begins_with("tex_") else ("tex_" + style)
				if _load_biome_tex(custom_key) != null:
					tex_key = custom_key

		var wroot := Node3D.new()
		if wdir == "N":
			wroot.position = Vector3(float(wx) + 0.5, base_y, float(wz))
		else:
			wroot.position = Vector3(float(wx), base_y, float(wz) + 0.5)
			wroot.rotation.y = PI * 0.5
		_wall_group.add_child(wroot)

		var wall_mat: StandardMaterial3D = _make_pixel_mat(tex_key, Vector3(1.0, wall_h / PvttMapV4Loader.WALL_H, 1.0))

		var is_door_op: bool = (opening == "door_wood" or opening == "door_iron" or opening.contains("door") or opening.contains("gate") or opening.contains("portal"))
		var is_win_op: bool = (opening == "win_tavern" or opening == "win_stone" or opening.contains("window") or opening.contains("rift") or opening.contains("arch_ice"))
		if is_door_op and not is_cutaway:
			# 门框两侧柱 + 门楣
			var lintel := MeshInstance3D.new()
			var lbox := BoxMesh.new()
			lbox.size = Vector3(1.04, 0.22, 0.20)
			lintel.mesh = lbox
			lintel.position = Vector3(0.0, wall_h - 0.11, 0.0)
			lintel.material_override = wall_mat
			wroot.add_child(lintel)

			# 可旋转门板
			var door_pivot := Node3D.new()
			door_pivot.position = Vector3(-0.42, 0.0, 0.0)
			if bool(w.get("doorOpen", false)):
				door_pivot.rotation.y = -PI * 0.48
			wroot.add_child(door_pivot)

			var leaf := MeshInstance3D.new()
			var dbox := BoxMesh.new()
			dbox.size = Vector3(0.84, wall_h - 0.22, 0.10)
			leaf.mesh = dbox
			leaf.position = Vector3(0.42, (wall_h - 0.22) * 0.5, 0.0)
			var door_tex: String = opening if opening.begins_with("arch_") else ("arch_door_wood" if opening == "door_wood" else "arch_door_iron")
			leaf.material_override = _make_pixel_mat(door_tex)
			door_pivot.add_child(leaf)

			_door_anim_targets.append({
				"pivot": door_pivot,
				"wall_index": i,
				"world_pos": wroot.position + Vector3(0.0, 0.55, 0.0),
			})
		elif is_win_op and not is_cutaway:
			# 实墙主体 + 嵌发光窗贴片
			var body := MeshInstance3D.new()
			var wbox := BoxMesh.new()
			wbox.size = Vector3(1.04, wall_h, 0.18)
			body.mesh = wbox
			body.position = Vector3(0.0, wall_h * 0.5, 0.0)
			body.material_override = wall_mat
			wroot.add_child(body)

			var win_tex: String = opening if opening.begins_with("arch_") else ("arch_win_tavern" if opening == "win_tavern" else "arch_win_stone")
			var win_mat: StandardMaterial3D = _make_pixel_mat(win_tex, Vector3.ONE, Color.WHITE, true)
			win_mat.emission_enabled = true
			win_mat.emission = Color("#d8a6ff") if opening.contains("stained") else (Color("#ffcf77") if (opening == "win_tavern" or opening.contains("shop")) else Color("#7ab8e8"))
			win_mat.emission_energy_multiplier = 0.55
			for side in [-1.0, 1.0]:
				var wp := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2(0.72, 0.78)
				wp.mesh = q
				wp.position = Vector3(0.0, wall_h * 0.55, side * 0.10)
				if side < 0.0:
					wp.rotation.y = PI
				wp.material_override = win_mat
				wroot.add_child(wp)
		else:
			# 实墙 / 剖切矮墙 / 半掩体护栏 / 可破坏木栅
			var body := MeshInstance3D.new()
			var wbox := BoxMesh.new()
			wbox.size = Vector3(1.04, wall_h, 0.16 if is_half else 0.20)
			body.mesh = wbox
			body.position = Vector3(0.0, wall_h * 0.5, 0.0)
			var mat_use: StandardMaterial3D = wall_mat
			if opening == "barricade_wood":
				mat_use = _make_pixel_mat("tex_wood", Vector3(1.0, 1.0, 1.0), Color(0.85, 0.65, 0.45))
			elif opening == "cracked_wall":
				mat_use = _make_pixel_mat("tex_crypt_wall", Vector3(1.0, 1.0, 1.0), Color(0.72, 0.68, 0.76))
			body.material_override = mat_use
			wroot.add_child(body)
			if opening == "barricade_wood" or opening == "cracked_wall":
				var whp: int = int(w.get("hp", 15))
				var wmax: int = int(w.get("maxHp", 15))
				var hlbl := Label3D.new()
				hlbl.text = "%s %d/%d" % ["木栅" if opening == "barricade_wood" else "裂墙", whp, wmax]
				hlbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				hlbl.no_depth_test = true
				hlbl.shaded = false
				hlbl.font_size = 24
				hlbl.outline_size = 6
				hlbl.modulate = Color("#F5C36A")
				hlbl.pixel_size = 0.0065
				hlbl.position = Vector3(0.0, wall_h + 0.18, 0.0)
				wroot.add_child(hlbl)
				_destructible_targets.append({
					"wall_index": i,
					"world_pos": wroot.position + Vector3(0.0, wall_h * 0.55, 0.0),
					"label": hlbl,
				})

		# 壁挂火把（非剖切墙）
		if bool(w.get("hasTorch", false)) and bool(w.get("torchLit", true)) and not is_cutaway:
			var flame := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.08
			sph.height = 0.16
			flame.mesh = sph
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = Color("#ffaa33")
			fmat.emission_enabled = true
			fmat.emission = Color("#ff8822")
			fmat.emission_energy_multiplier = 2.4
			flame.material_override = fmat
			flame.position = Vector3(0.0, wall_h * 0.72, 0.18)
			wroot.add_child(flame)

			var tlight := OmniLight3D.new()
			tlight.light_color = Color("#ff9840")
			tlight.light_energy = 1.6
			tlight.omni_range = 4.6
			tlight.position = Vector3(0.0, wall_h * 0.78, 0.28)
			wroot.add_child(tlight)
			_animated_lights.append({"light": tlight, "base": 1.6, "mode": "flicker", "phase": float(wx * 3 + wz * 7)})

# =========================================================================
# 4. PROPS & DECALS (Real HD-2D Sprites!)
# =========================================================================
func _build_props_and_decals() -> void:
	_clear_group(_prop_group)
	if map_data == null:
		return

	# 地毯、落叶、睡莲等贴地贴花
	for dc in map_data.free_decals:
		var dtype: String = str(dc.get("type", "decal_rug"))
		var dx: float = float(dc.get("x", 0.0))
		var dz: float = float(dc.get("z", 0.0))
		var sc: float = float(dc.get("scale", 2.0))
		var rot_y: float = float(dc.get("rotY", 0.0))
		var tex: Texture2D = _load_biome_tex(dtype)
		if tex == null:
			continue
		var y: float = map_data.get_surface_height_world(dx, dz) + 0.025
		if dtype == "decal_lily":
			y = maxf(y, PvttMapV4Loader.WATER_Y + 0.025)
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.axis = Vector3.AXIS_Y
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.pixel_size = sc / float(maxi(1, tex.get_width()))
		sp.position = Vector3(dx, y, dz)
		sp.rotation.y = rot_y
		_prop_group.add_child(sp)

	# 家具、壁炉、树木、祭坛等 Billboard 像素道具
	for pr in map_data.free_props:
		var ptype: String = str(pr.get("type", "prop_table"))
		var px: float = float(pr.get("x", 0.0))
		var pz: float = float(pr.get("z", 0.0))
		var pscale: float = float(pr.get("scale", 1.0))
		var flip_x: bool = bool(pr.get("flipX", false))
		var tex: Texture2D = _load_biome_tex(ptype)
		if tex == null:
			continue
		var spec: Dictionary = PROP_SPECS.get(ptype, {"scale": 1.4, "light": null}) as Dictionary
		var world_h: float = float(spec.get("scale", 1.4)) * pscale
		var y: float = map_data.get_surface_height_world(px, pz)

		var sp := Sprite3D.new()
		sp.texture = tex
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.alpha_scissor_threshold = 0.25
		sp.flip_h = flip_x
		sp.pixel_size = world_h / float(maxi(1, tex.get_height()))
		sp.position = Vector3(px, y + world_h * 0.45, pz)
		_prop_group.add_child(sp)

		var lcfg_var: Variant = spec.get("light", null)
		if lcfg_var is Dictionary:
			var lcfg: Dictionary = lcfg_var as Dictionary
			var lnode := OmniLight3D.new()
			lnode.light_color = Color(str(lcfg.get("color", "#ffcc88")))
			var energy: float = float(lcfg.get("energy", 1.2))
			lnode.light_energy = energy
			lnode.omni_range = float(lcfg.get("range", 4.5))
			lnode.position = Vector3(px, y + float(lcfg.get("y", 0.8)), pz)
			_prop_group.add_child(lnode)
			var lmode: String = str(lcfg.get("mode", "steady"))
			if lmode == "flicker" or lmode == "pulse":
				_animated_lights.append({"light": lnode, "base": energy, "mode": lmode, "phase": px * 1.7 + pz * 2.3})

# =========================================================================
# 5. ELEMENTAL SURFACES (Oil / Fire / Ice / Steam)
# =========================================================================
func _build_surfaces() -> void:
	_clear_group(_surface_group)
	if map_data == null:
		return
	for gp_var in map_data.surfaces.keys():
		var gp: Vector2i = gp_var as Vector2i
		var stype: String = str(map_data.surfaces[gp])
		var wx: float = float(gp.x) + 0.5
		var wz: float = float(gp.y) + 0.5
		var wy: float = map_data.get_walkable_height_at(gp) + 0.03

		var tex_name: String = ""
		if stype.begins_with("surf_"): tex_name = stype
		elif stype == "oil": tex_name = "surf_oil"
		elif stype == "fire" or stype.contains("lava") or stype.contains("fire_rift"): tex_name = "surf_fire"
		elif stype == "ice": tex_name = "surf_ice"

		if not tex_name.is_empty():
			var tex: Texture2D = _load_biome_tex(tex_name)
			if tex != null:
				var sp := Sprite3D.new()
				sp.texture = tex
				sp.axis = Vector3.AXIS_Y
				sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				sp.pixel_size = 1.02 / float(maxi(1, tex.get_width()))
				sp.position = Vector3(wx, wy, wz)
				_surface_group.add_child(sp)
		else:
			var col: Color = Color(0.85, 0.91, 0.94, 0.58) if stype == "steam" else (Color(0.20, 0.76, 0.36, 0.62) if stype == "vines" else Color(0.22, 0.72, 0.80, 0.55))
			var tile := _make_flat_tile_mesh(col, 0.96)
			tile.position = Vector3(wx, wy, wz)
			_surface_group.add_child(tile)

		if stype == "fire":
			var fl := OmniLight3D.new()
			fl.light_color = Color("#ff6a1a")
			fl.light_energy = 1.8
			fl.omni_range = 3.8
			fl.position = Vector3(wx, wy + 0.55, wz)
			_surface_group.add_child(fl)
			_animated_lights.append({"light": fl, "base": 1.8, "mode": "flicker", "phase": wx + wz})

# =========================================================================
# 5B. STAGE 3: MECHANISMS (LEVERS / PRESSURE PLATES), ROOFS & FOG OF WAR
# =========================================================================
func _build_mechanisms() -> void:
	_clear_group(_mech_group)
	_mech_targets.clear()
	if map_data == null:
		return
	for i in range(map_data.mechanisms.size()):
		var m: Dictionary = map_data.mechanisms[i]
		var gx: int = int(m.get("gx", 0))
		var gz: int = int(m.get("gz", 0))
		var mtype: String = str(m.get("type", "lever"))
		var act: bool = bool(m.get("activated", false))
		var wx: float = float(gx) + 0.5
		var wz: float = float(gz) + 0.5
		var wy: float = map_data.get_walkable_height_at(Vector2i(gx, gz))

		var root_m := Node3D.new()
		root_m.position = Vector3(wx, wy, wz)
		_mech_group.add_child(root_m)

		if mtype == "pressure_plate":
			var plate := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.72, 0.06, 0.72)
			plate.mesh = pbox
			plate.position = Vector3(0.0, 0.015 if act else 0.04, 0.0)
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = Color("#48D8B8") if act else Color("#8A7B64")
			pmat.emission_enabled = act
			pmat.emission = Color("#34C9A8")
			pmat.emission_energy_multiplier = 0.85
			pmat.metallic = 0.45
			pmat.roughness = 0.45
			plate.material_override = pmat
			root_m.add_child(plate)
			_mech_targets.append({"index": i, "type": mtype, "handle": null, "plate": plate, "plate_mat": pmat, "world_pos": root_m.position + Vector3(0, 0.1, 0)})
		else:
			# 3D Brass Lever Base + Pivoting Handle
			var base_m := MeshInstance3D.new()
			var bbox := BoxMesh.new()
			bbox.size = Vector3(0.34, 0.12, 0.24)
			base_m.mesh = bbox
			base_m.position = Vector3(0.0, 0.06, 0.0)
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color("#B58E4F")
			bmat.metallic = 0.78
			bmat.roughness = 0.35
			base_m.material_override = bmat
			root_m.add_child(base_m)

			var pivot := Node3D.new()
			pivot.position = Vector3(0.0, 0.10, 0.0)
			pivot.rotation.z = -0.55 if act else 0.55
			root_m.add_child(pivot)

			var rod := MeshInstance3D.new()
			var rcyl := CylinderMesh.new()
			rcyl.top_radius = 0.032
			rcyl.bottom_radius = 0.038
			rcyl.height = 0.52
			rod.mesh = rcyl
			rod.position = Vector3(0.0, 0.26, 0.0)
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = Color("#6B4226")
			rod.material_override = rmat
			pivot.add_child(rod)

			var knob := MeshInstance3D.new()
			var ksph := SphereMesh.new()
			ksph.radius = 0.075
			ksph.height = 0.15
			knob.mesh = ksph
			knob.position = Vector3(0.0, 0.52, 0.0)
			var kmat := StandardMaterial3D.new()
			kmat.albedo_color = Color("#56E0A8") if act else Color("#E8B858")
			kmat.emission_enabled = true
			kmat.emission = kmat.albedo_color
			kmat.emission_energy_multiplier = 0.65
			knob.material_override = kmat
			pivot.add_child(knob)

			_mech_targets.append({"index": i, "type": mtype, "handle": pivot, "plate": knob, "plate_mat": kmat, "world_pos": root_m.position + Vector3(0, 0.35, 0)})

func _build_roofs() -> void:
	_clear_group(_roof_group)
	_roof_targets.clear()
	if map_data == null:
		return
	for rf in map_data.roofs:
		var x0: float = float(rf.get("x0", 1.0))
		var z0: float = float(rf.get("z0", 1.0))
		var x1: float = float(rf.get("x1", 5.0))
		var z1: float = float(rf.get("z1", 5.0))
		var layer: float = float(rf.get("layer", 0.0))
		var ov: float = float(rf.get("overhang", 0.3))
		var w: float = maxf(1.0, (x1 - x0) + ov * 2.0)
		var d: float = maxf(1.0, (z1 - z0) + ov * 2.0)
		var base_y: float = 0.22 + layer * PvttMapV4Loader.LAYER_H + PvttMapV4Loader.WALL_H + 0.05

		var roof_mesh := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = Vector3(w, 0.24, d)
		roof_mesh.mesh = rbox
		roof_mesh.position = Vector3((x0 + x1) * 0.5, base_y + 0.12, (z0 + z1) * 0.5)
		var rmat := _make_pixel_mat("tex_mahogany", Vector3(w * 0.5, 1.0, d * 0.5), Color(0.56, 0.38, 0.28, 0.92), true)
		rmat.roughness = 0.85
		roof_mesh.material_override = rmat
		_roof_group.add_child(roof_mesh)
		_roof_targets.append({
			"node": roof_mesh,
			"mat": rmat,
			"x0": x0, "z0": z0, "x1": x1, "z1": z1,
			"alpha": 0.92,
		})

func _rebuild_fog_mesh() -> void:
	_clear_group(_fog_group)
	_fog_tiles.clear()
	_fog_mats.clear()
	if map_data == null:
		return
	for z in range(map_data.map_size.y):
		for x in range(map_data.map_size.x):
			var gp := Vector2i(x, z)
			var tile := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(1.02, 1.02)
			tile.mesh = pm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.03, 0.04, 0.06, 0.88)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.render_priority = 5
			tile.material_override = mat
			var wy: float = map_data.get_walkable_height_at(gp) + 0.09
			tile.position = Vector3(float(x) + 0.5, wy, float(z) + 0.5)
			tile.visible = false
			_fog_group.add_child(tile)
			_fog_tiles[gp] = tile
			_fog_mats[gp] = mat

func _recompute_fog() -> void:
	if map_data == null:
		return
	if not show_fog:
		for gp in _fog_tiles.keys():
			(_fog_tiles[gp] as MeshInstance3D).visible = false
		for tok_var in tokens_by_id.values():
			(tok_var as PvttTacticalToken).visible = true
		return

	# 1. Downgrade previously visible tiles (2) to explored (1)
	for gp in _fog_tiles.keys():
		var cur_st: int = int(_fog_state.get(gp, 0))
		if cur_st == 2:
			_fog_state[gp] = 1

	# 2. Compute union of player-team line-of-sight vision
	var viewers: Array[PvttTacticalToken] = []
	for tok_var in tokens_by_id.values():
		var tok: PvttTacticalToken = tok_var as PvttTacticalToken
		if tok.team == "player" and tok.current_hp > 0:
			viewers.append(tok)
	if viewers.is_empty() and tokens_by_id.has(selected_token_id):
		viewers.append(tokens_by_id[selected_token_id] as PvttTacticalToken)

	for vtok in viewers:
		var rad: int = maxi(4, vtok.vision_radius_tiles)
		for dz in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if dx * dx + dz * dz > rad * rad:
					continue
				var gp := Vector2i(vtok.grid_pos.x + dx, vtok.grid_pos.y + dz)
				if not map_data.is_in_bounds(gp):
					continue
				if map_data.has_line_of_sight(vtok.grid_pos, gp):
					_fog_state[gp] = 2

	# 3. Apply fog visuals
	for gp in _fog_tiles.keys():
		var st: int = int(_fog_state.get(gp, 0))
		var tile: MeshInstance3D = _fog_tiles[gp] as MeshInstance3D
		var mat: StandardMaterial3D = _fog_mats[gp] as StandardMaterial3D
		if st >= 2:
			tile.visible = false
		elif st == 1:
			tile.visible = true
			mat.albedo_color = Color(0.04, 0.05, 0.08, 0.50)
		else:
			tile.visible = true
			mat.albedo_color = Color(0.02, 0.03, 0.05, 0.90)

	# 4. Hide enemy tokens standing outside current player vision
	for tok_var in tokens_by_id.values():
		var tok: PvttTacticalToken = tok_var as PvttTacticalToken
		if tok.team == "enemy":
			tok.visible = int(_fog_state.get(tok.grid_pos, 0)) >= 2
		else:
			tok.visible = true

# =========================================================================
# 6. OPTIONAL GRID & OVERLAYS (Off by default!)
# =========================================================================
func _rebuild_grid_overlay() -> void:
	_clear_group(_grid_group)
	if not show_grid or map_data == null:
		return
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.82, 0.62, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	var mw: int = map_data.map_size.x
	var mh: int = map_data.map_size.y
	for x in range(mw + 1):
		for z in range(mh):
			var y0: float = map_data.get_surface_height_world(float(x), float(z)) + 0.035
			var y1: float = map_data.get_surface_height_world(float(x), float(z + 1)) + 0.035
			im.surface_add_vertex(Vector3(float(x), y0, float(z)))
			im.surface_add_vertex(Vector3(float(x), y1, float(z + 1)))
	for z in range(mh + 1):
		for x in range(mw):
			var y0: float = map_data.get_surface_height_world(float(x), float(z)) + 0.035
			var y1: float = map_data.get_surface_height_world(float(x + 1), float(z)) + 0.035
			im.surface_add_vertex(Vector3(float(x), y0, float(z)))
			im.surface_add_vertex(Vector3(float(x + 1), y1, float(z)))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	_grid_group.add_child(mi)

func _rebuild_aoe_overlay() -> void:
	_clear_group(_overlay_group)
	if map_data == null:
		return
	# 1. 正在行走的路径点
	if not _active_path_preview.is_empty():
		for gp in _active_path_preview:
			var tile := _make_flat_tile_mesh(Color(0.32, 0.88, 0.58, 0.38), 0.68)
			tile.position = Vector3(float(gp.x) + 0.5, map_data.get_walkable_height_at(gp) + 0.04, float(gp.y) + 0.5)
			_overlay_group.add_child(tile)
	# 2. 悬停移动路径预览（绿=本回合可达，琥珀黄=超出当前移动力）
	elif tool_mode == ToolMode.SELECT_MOVE and not _hover_path_preview.is_empty():
		var path_col: Color = Color(0.92, 0.68, 0.22, 0.34) if _hover_path_over_budget else Color(0.32, 0.86, 0.56, 0.32)
		for gp in _hover_path_preview:
			var tile := _make_flat_tile_mesh(path_col, 0.62)
			tile.position = Vector3(float(gp.x) + 0.5, map_data.get_walkable_height_at(gp) + 0.038, float(gp.y) + 0.5)
			_overlay_group.add_child(tile)
	# 3. 法术 AoE 模板预览（视线受阻时呈暗红）
	if tool_mode == ToolMode.SPELL_TARGET and map_data.is_in_bounds(_hover_grid):
		var aoe_cells: Array[Vector2i] = _get_aoe_cells(_hover_grid, _pending_spell)
		var aoe_col: Color = Color(0.45, 0.12, 0.14, 0.48) if _hover_los_blocked else Color(0.95, 0.38, 0.18, 0.40)
		for gp in aoe_cells:
			var tile := _make_flat_tile_mesh(aoe_col, 0.92)
			tile.position = Vector3(float(gp.x) + 0.5, map_data.get_walkable_height_at(gp) + 0.045, float(gp.y) + 0.5)
			_overlay_group.add_child(tile)

func _make_flat_tile_mesh(col: Color, tile_size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(tile_size, tile_size)
	mi.mesh = p
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	return mi

# =========================================================================
# 7. TOKENS SPAWN & SYNC
# =========================================================================
func _spawn_default_tokens() -> void:
	_clear_group(_unit_group)
	tokens_by_id.clear()
	if map_data == null:
		return

	var ally_spots: Array[Vector2i] = [Vector2i(6, 6), Vector2i(8, 7), Vector2i(7, 8)]
	var enemy_spots: Array[Vector2i] = [Vector2i(9, 4), Vector2i(10, 6), Vector2i(6, 4)]
	if map_data.biome == "dungeon":
		ally_spots = [Vector2i(6, 11), Vector2i(8, 11), Vector2i(7, 10)]
		enemy_spots = [Vector2i(6, 3), Vector2i(8, 3), Vector2i(7, 4)]
	elif map_data.biome == "forest":
		ally_spots = [Vector2i(6, 7), Vector2i(7, 10), Vector2i(6, 9)]
		enemy_spots = [Vector2i(11, 11), Vector2i(4, 5), Vector2i(8, 4)]
	elif map_data.biome == "desert":
		ally_spots = [Vector2i(6, 7), Vector2i(7, 8), Vector2i(5, 8)]
		enemy_spots = [Vector2i(10, 3), Vector2i(9, 6), Vector2i(5, 4)]
	elif map_data.biome == "forge_town":
		ally_spots = [Vector2i(5, 8), Vector2i(7, 10), Vector2i(4, 9)]
		enemy_spots = [Vector2i(4, 3), Vector2i(10, 3), Vector2i(9, 8)]
	elif map_data.biome == "snow_polar":
		ally_spots = [Vector2i(6, 11), Vector2i(8, 11), Vector2i(7, 10)]
		enemy_spots = [Vector2i(4, 3), Vector2i(10, 3), Vector2i(7, 6)]
	elif map_data.biome == "arcane_temple":
		ally_spots = [Vector2i(6, 10), Vector2i(8, 10), Vector2i(7, 9)]
		enemy_spots = [Vector2i(9, 3), Vector2i(3, 4), Vector2i(8, 6)]
	elif map_data.biome == "volcano_planar":
		ally_spots = [Vector2i(6, 11), Vector2i(8, 11), Vector2i(7, 10)]
		enemy_spots = [Vector2i(7, 3), Vector2i(4, 3), Vector2i(10, 3)]

	var roster: Array[Dictionary] = []
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.get("combatants") is Array:
		var ai: int = 0
		var ei: int = 0
		for c_var in (gs.get("combatants") as Array):
			if not (c_var is Dictionary):
				continue
			var c: Dictionary = c_var as Dictionary
			var is_ally: bool = bool(c.get("ally", true))
			var gp: Vector2i = ally_spots[ai % ally_spots.size()] if is_ally else enemy_spots[ei % enemy_spots.size()]
			if is_ally:
				ai += 1
			else:
				ei += 1
			var cid: String = str(c.get("id", "unit"))
			var sheet: String = ""
			if cid == "aldrich":
				sheet = HERO_FIGHTER_TEX
			elif cid == "eldrin":
				sheet = HERO_WIZARD_TEX
			elif cid == "sylvia":
				sheet = HERO_RANGER_F_TEX
			roster.append({
				"id": cid,
				"name": str(c.get("name", cid)),
				"team": "player" if is_ally else "enemy",
				"grid_pos": gp,
				"hp": int(c.get("hp", 30)),
				"max_hp": int(c.get("max_hp", 30)),
				"temp_hp": int(c.get("temp_hp", 0)),
				"ac": int(c.get("ac", 15)),
				"speed_ft": int(c.get("speed_ft", 30)),
				"portrait": str(c.get("portrait", "")),
				"sprite_sheet": sheet,
				"facing": 1 if is_ally else -1,
			})
	else:
		roster = [
			{"id": "aldrich", "name": "奥德里克", "team": "player", "grid_pos": ally_spots[0], "hp": 44, "max_hp": 44, "ac": 18, "speed_ft": 30, "portrait": "res://assets/ui/portraits/portrait_paladin.png", "sprite_sheet": HERO_FIGHTER_TEX, "facing": 1},
			{"id": "eldrin", "name": "艾尔德林", "team": "player", "grid_pos": ally_spots[1], "hp": 32, "max_hp": 32, "ac": 14, "speed_ft": 30, "portrait": "res://assets/ui/portraits/portrait_wizard.png", "sprite_sheet": HERO_WIZARD_TEX, "facing": -1},
		]

	var bus: Node = get_node_or_null("/root/ActionBus")
	for cfg in roster:
		var tok := PvttTacticalToken.new()
		_unit_group.add_child(tok)
		tok.setup(cfg, Callable(self, "_sample_walkable_height"), Callable(self, "_sample_surface_type"), Callable(self, "_get_camera_3d"))
		tok.step_reached.connect(_on_token_step_reached)
		tok.path_finished.connect(_on_token_path_finished)
		tokens_by_id[tok.instance_id] = tok
		if bus != null and bus.has_method("register_token_hp"):
			bus.call("register_token_hp", tok.instance_id, tok.current_hp, tok.max_hp, tok.temp_hp)

	var active_id: String = "aldrich"
	if gs != null and gs.has_method("get_active_combatant"):
		var ac: Dictionary = gs.call("get_active_combatant") as Dictionary
		if not ac.is_empty() and tokens_by_id.has(str(ac.get("id", ""))):
			active_id = str(ac["id"])
	selected_token_id = active_id
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		(tokens_by_id[tid] as PvttTacticalToken).is_active_turn = (tid == active_id)
	_refresh_token_selection()

func _sample_walkable_height(gp: Vector2i) -> float:
	if map_data == null:
		return 0.22
	return map_data.get_walkable_height_at(gp)

func _sample_surface_type(gp: Vector2i) -> String:
	if map_data == null:
		return ""
	var sf: String = str(map_data.surfaces.get(gp, ""))
	if not sf.is_empty():
		return sf
	var wx: float = float(gp.x) + 0.5
	var wz: float = float(gp.y) + 0.5
	if map_data.is_shallow_water_at(wx, wz):
		return "water"
	return ""

func _get_camera_3d() -> Camera3D:
	return _camera

func _refresh_token_selection() -> void:
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		var tok: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
		tok.is_selected = (tid == selected_token_id)

# =========================================================================
# 8. CAMERA, INPUT & 3D RAYCAST INTERACTION
# =========================================================================
func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	_time_acc += dt

	# 相机平滑旋转 + 八方旅人式柔和跟拍（仅当角色行走且玩家未手动拖拽时）
	var cam_dirty := false
	if absf(_cam_target_angle - _cam_current_angle) > 0.001:
		_cam_current_angle = lerpf(_cam_current_angle, _cam_target_angle, minf(1.0, dt * 8.0))
		cam_dirty = true
	if not _is_panning and map_data != null:
		var walker: PvttTacticalToken = null
		for tok_var in tokens_by_id.values():
			var tk: PvttTacticalToken = tok_var as PvttTacticalToken
			if tk != null and tk.is_walking():
				walker = tk
				break
		if walker != null:
			var tx: float = clampf(walker.position.x, 3.0, maxf(3.0, float(map_data.map_size.x) - 3.0))
			var tz: float = clampf(walker.position.z, 3.0, maxf(3.0, float(map_data.map_size.y) - 3.0))
			var next_pan := Vector3(lerpf(_cam_pan.x, tx, minf(1.0, dt * 3.0)), _cam_pan.y, lerpf(_cam_pan.z, tz, minf(1.0, dt * 3.0)))
			if next_pan.distance_squared_to(_cam_pan) > 0.00001:
				_cam_pan = next_pan
				cam_dirty = true
	if cam_dirty:
		_update_camera_transform()

	# 开关门绕轴平滑动画
	for d in _door_anim_targets:
		var pivot: Node3D = d["pivot"] as Node3D
		var widx: int = int(d["wall_index"])
		if is_instance_valid(pivot) and map_data != null and widx < map_data.walls.size():
			var is_open: bool = bool(map_data.walls[widx].get("doorOpen", false))
			var target_rot: float = -PI * 0.48 if is_open else 0.0
			pivot.rotation.y = lerpf(pivot.rotation.y, target_rot, minf(1.0, dt * 10.0))

	# 火焰闪烁与祭坛脉冲光源
	for item in _animated_lights:
		var lnode: OmniLight3D = item["light"] as OmniLight3D
		if not is_instance_valid(lnode):
			continue
		var base_e: float = float(item["base"])
		var ph: float = float(item["phase"])
		if str(item["mode"]) == "flicker":
			lnode.light_energy = base_e * (0.86 + sin(_time_acc * 11.0 + ph) * 0.10 + sin(_time_acc * 19.0 + ph) * 0.06)
		else:
			lnode.light_energy = base_e * (0.75 + sin(_time_acc * 3.2 + ph) * 0.25)

	# 拉杆/压力板动态动画
	for mt in _mech_targets:
		var midx: int = int(mt["index"])
		if map_data == null or midx >= map_data.mechanisms.size():
			continue
		var is_act: bool = bool(map_data.mechanisms[midx].get("activated", false))
		var pmat: StandardMaterial3D = mt["plate_mat"] as StandardMaterial3D
		if str(mt["type"]) == "lever":
			var hnode: Node3D = mt["handle"] as Node3D
			if is_instance_valid(hnode):
				hnode.rotation.z = lerpf(hnode.rotation.z, -0.55 if is_act else 0.55, minf(1.0, dt * 10.0))
			if pmat != null:
				pmat.albedo_color = Color("#56E0A8") if is_act else Color("#E8B858")
				pmat.emission = pmat.albedo_color
		else:
			var pl: MeshInstance3D = mt["plate"] as MeshInstance3D
			if is_instance_valid(pl):
				pl.position.y = lerpf(pl.position.y, 0.015 if is_act else 0.04, minf(1.0, dt * 10.0))
			if pmat != null:
				pmat.albedo_color = Color("#48D8B8") if is_act else Color("#8A7B64")
				pmat.emission_enabled = is_act

	# 屋顶遮挡自动平滑淡出（当任意友方或选中 Token 处于建筑内，或开启切墙时淡出）
	for rf in _roof_targets:
		var rnode: Node3D = rf["node"] as Node3D
		var rmat: StandardMaterial3D = rf["mat"] as StandardMaterial3D
		if not is_instance_valid(rnode) or rmat == null:
			continue
		var inside := false
		if auto_cutaway:
			for tok_var in tokens_by_id.values():
				var tok: PvttTacticalToken = tok_var as PvttTacticalToken
				if tok.team == "player" or tok.instance_id == selected_token_id:
					var px: float = float(tok.grid_pos.x) + 0.5
					var pz: float = float(tok.grid_pos.y) + 0.5
					if px >= float(rf["x0"]) and px <= float(rf["x1"]) and pz >= float(rf["z0"]) and pz <= float(rf["z1"]):
						inside = true
						break
		var target_a: float = 0.0 if inside else 0.92
		var cur_a: float = lerpf(float(rf["alpha"]), target_a, minf(1.0, dt * 8.0))
		rf["alpha"] = cur_a
		rmat.albedo_color.a = cur_a
		rnode.visible = cur_a > 0.04

func _update_camera_transform() -> void:
	if _camera == null:
		return
	var offset := Vector3(
		cos(_cam_current_angle) * cos(_cam_elev) * _cam_dist,
		sin(_cam_elev) * _cam_dist,
		sin(_cam_current_angle) * cos(_cam_elev) * _cam_dist
	)
	_camera.position = _cam_pan + offset
	_camera.look_at(_cam_pan, Vector3.UP)

func rotate_camera_90(dir: int = 1) -> void:
	_cam_target_angle += float(dir) * (PI * 0.5)
	if auto_cutaway:
		_build_walls()

func _unhandled_key_input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_Q:
			rotate_camera_90(-1)
		elif kc == KEY_E:
			rotate_camera_90(1)

func _gui_input(event: InputEvent) -> void:
	if map_data == null or _camera == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_size = clampf(_cam_size - 0.85, 5.5, 20.0)
			_camera.size = _cam_size
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_size = clampf(_cam_size + 0.85, 5.5, 20.0)
			_camera.size = _cam_size
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed and tool_mode == ToolMode.SPELL_TARGET and mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_spell_targeting()
				accept_event()
				return
			_is_panning = mb.pressed
			_last_mouse = mb.position
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_handle_left_click(mb.position, mb.shift_pressed)
			accept_event()
			return

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_panning:
			var delta_m: Vector2 = mm.position - _last_mouse
			_last_mouse = mm.position
			var scale_f: float = _cam_size / maxf(240.0, size.y)
			var fwd := Vector3(-cos(_cam_current_angle), 0.0, -sin(_cam_current_angle))
			var right := Vector3(-fwd.z, 0.0, fwd.x)
			_cam_pan += right * (-delta_m.x * scale_f) + fwd * (delta_m.y * scale_f * 1.35)
			_update_camera_transform()
			accept_event()
			return
		_update_hover(mm.position)

func _screen_to_world_grid(screen_pos: Vector2) -> Dictionary:
	## 从正交相机发射射线，与当前地形/木台高度求交（迭代收敛 3 次精准命中二层木台）
	var ray_orig: Vector3 = _camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = _camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return {"hit": false}

	var est_y: float = 0.22
	var hit_pt := Vector3.ZERO
	for _iter in range(4):
		var t: float = (est_y - ray_orig.y) / ray_dir.y
		hit_pt = ray_orig + ray_dir * t
		if hit_pt.x >= 0.0 and hit_pt.z >= 0.0 and hit_pt.x < float(map_data.map_size.x) and hit_pt.z < float(map_data.map_size.y):
			est_y = map_data.get_surface_height_world(hit_pt.x, hit_pt.z)

	var gp := Vector2i(int(floor(hit_pt.x)), int(floor(hit_pt.z)))
	if not map_data.is_in_bounds(gp):
		return {"hit": false}
	return {"hit": true, "point": hit_pt, "grid": gp}

func _pick_mechanism_at_screen(screen_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = 34.0
	for mt in _mech_targets:
		if str(mt["type"]) != "lever":
			continue
		var wp: Vector3 = mt["world_pos"] as Vector3
		var sp: Vector2 = _camera.unproject_position(wp)
		var dist: float = sp.distance_to(screen_pos)
		if dist < best_dist:
			best_dist = dist
			best_idx = int(mt["index"])
	return best_idx

func _pick_destructible_at_screen(screen_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = 36.0
	for dt_item in _destructible_targets:
		var wp: Vector3 = dt_item["world_pos"] as Vector3
		var sp: Vector2 = _camera.unproject_position(wp)
		var dist: float = sp.distance_to(screen_pos)
		if dist < best_dist:
			best_dist = dist
			best_idx = int(dt_item["wall_index"])
	return best_idx

func _pick_door_at_screen(screen_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_dist: float = 34.0
	for d in _door_anim_targets:
		var wp: Vector3 = d["world_pos"] as Vector3
		var sp: Vector2 = _camera.unproject_position(wp)
		var dist: float = sp.distance_to(screen_pos)
		if dist < best_dist:
			best_dist = dist
			best_idx = int(d["wall_index"])
	return best_idx

func _pick_token_at_screen(screen_pos: Vector2) -> PvttTacticalToken:
	var best_tok: PvttTacticalToken = null
	var best_dist: float = 42.0
	for tok_var in tokens_by_id.values():
		var tok: PvttTacticalToken = tok_var as PvttTacticalToken
		var sp: Vector2 = _camera.unproject_position(tok.get_world_center())
		var dist: float = sp.distance_to(screen_pos)
		if dist < best_dist:
			best_dist = dist
			best_tok = tok
	return best_tok

func _build_occupancy_sets(mover: PvttTacticalToken) -> Dictionary:
	var enemy_blocked: Dictionary = {}
	var ally_occupied: Dictionary = {}
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		if tid == mover.instance_id:
			continue
		var ot: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
		if ot.current_hp <= 0:
			continue
		if ot.team == mover.team:
			ally_occupied[ot.grid_pos] = true
		else:
			enemy_blocked[ot.grid_pos] = true
	return {"enemy": enemy_blocked, "ally": ally_occupied}

func _update_hover(screen_pos: Vector2) -> void:
	var res: Dictionary = _screen_to_world_grid(screen_pos)
	if not bool(res.get("hit", false)):
		_hover_grid = Vector2i(-1, -1)
		_hover_cursor_mesh.visible = false
		if not _hover_path_preview.is_empty():
			_hover_path_preview.clear()
			_rebuild_aoe_overlay()
		return
	var gp: Vector2i = res["grid"] as Vector2i
	if gp != _hover_grid:
		_hover_grid = gp
		_hover_cursor_mesh.visible = true
		_hover_cursor_mesh.position = Vector3(float(gp.x) + 0.5, map_data.get_walkable_height_at(gp) + 0.032, float(gp.y) + 0.5)
		if tool_mode == ToolMode.SPELL_TARGET:
			var caster: PvttTacticalToken = get_token(selected_token_id)
			var is_melee: bool = str(_pending_spell.get("name", "")).contains("挥砍") or str(_pending_spell.get("vfx_id", "")) == "divine_smite"
			_hover_los_blocked = (caster != null and not is_melee and not map_data.has_line_of_sight(caster.grid_pos, gp))
			_rebuild_aoe_overlay()
		elif tool_mode == ToolMode.SELECT_MOVE and _active_path_preview.is_empty():
			var active_tok: PvttTacticalToken = get_token(selected_token_id)
			if active_tok != null and active_tok.current_hp > 0 and gp != active_tok.grid_pos:
				var occ: Dictionary = _build_occupancy_sets(active_tok)
				var pr: Dictionary = map_data.find_path_3d(active_tok.grid_pos, gp, occ["enemy"] as Dictionary, occ["ally"] as Dictionary)
				if bool(pr.get("ok", false)):
					_hover_path_preview = pr["path"] as Array[Vector2i]
					_hover_path_over_budget = int(pr.get("cost_ft", 0)) > active_tok.remaining_speed_ft
				else:
					_hover_path_preview.clear()
			else:
				_hover_path_preview.clear()
			_rebuild_aoe_overlay()

func _handle_left_click(screen_pos: Vector2, shift_pressed: bool) -> void:
	# 1. 法术瞄准确认
	if tool_mode == ToolMode.SPELL_TARGET:
		var hit_s: Dictionary = _screen_to_world_grid(screen_pos)
		if not bool(hit_s.get("hit", false)):
			return
		var target_gp: Vector2i = hit_s["grid"] as Vector2i
		var caster_tok: PvttTacticalToken = get_token(selected_token_id)
		var is_melee_act: bool = str(_pending_spell.get("name", "")).contains("挥砍") or str(_pending_spell.get("vfx_id", "")) == "divine_smite"
		if caster_tok != null and not is_melee_act and not map_data.has_line_of_sight(caster_tok.grid_pos, target_gp):
			_emit_log("⛔ 视线被实墙、关闭的门或浓雾阻挡，无法施放 %s！" % str(_pending_spell.get("name", "法术")))
			return
		if caster_tok != null:
			caster_tok.play_attack_anim(hit_s["point"] as Vector3)
		var aoe_cells: Array[Vector2i] = _get_aoe_cells(target_gp, _pending_spell)
		var affected: Array[String] = []
		for tid_var in tokens_by_id.keys():
			var tid: String = str(tid_var)
			var t: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
			if aoe_cells.has(t.grid_pos):
				affected.append(tid)
				t.play_hit_flash()
		var reactions: Array[String] = []
		var sname: String = str(_pending_spell.get("name", "")).to_lower()
		var vfx_id: String = str(_pending_spell.get("vfx_id", "")).to_lower()
		if sname.contains("火") or vfx_id.contains("fire") or vfx_id == "burning_hands":
			var fire_rad: int = maxi(1, int(_pending_spell.get("aoe_radius_tiles", 1)))
			reactions = map_data.apply_fire_reaction(target_gp, mini(fire_rad, 2))
			if not reactions.is_empty():
				_build_surfaces()
		elif vfx_id == "entangle" or str(_pending_spell.get("aoe_shape", "")) == "zone":
			map_data.apply_vine_zone(aoe_cells)
			_build_surfaces()
		# 攻击或 AoE 技能同样可破坏范围内的木栅/裂纹石墙
		var wall_changed := false
		var dmg_spec_w: Array = _pending_spell.get("dmg", [1, 8, 2]) as Array
		var wall_dmg: int = maxi(6, int(dmg_spec_w[0]) * 4 + int(dmg_spec_w[2])) if dmg_spec_w.size() >= 3 else 8
		for ac in aoe_cells:
			var dw_idx: int = map_data.find_destructible_wall_near(ac, 0)
			if dw_idx >= 0:
				var dres: Dictionary = map_data.damage_destructible_wall(dw_idx, wall_dmg)
				if bool(dres.get("ok", false)):
					wall_changed = true
					if bool(dres.get("destroyed", false)):
						_emit_log("💥 %s 摧毁了%s！通道与视线已打通！" % [str(_pending_spell.get("name", "攻击")), str(dres["name"])])
					else:
						_emit_log("🧱 %s 击中%s（-%d，剩余 %d/%d HP）" % [str(_pending_spell.get("name", "攻击")), str(dres["name"]), wall_dmg, int(dres["hp"]), int(dres["max_hp"])])
		if wall_changed:
			_build_walls()
			_recompute_fog()
		var caster_screen: Vector2 = get_caster_screen_pos()
		var target_screen: Vector2 = _camera.unproject_position(Vector3(float(target_gp.x) + 0.5, map_data.get_walkable_height_at(target_gp) + 0.4, float(target_gp.y) + 0.5))
		var act_copy: Dictionary = _pending_spell.duplicate(true)
		tool_mode = ToolMode.SELECT_MOVE
		_pending_spell.clear()
		_rebuild_aoe_overlay()
		spell_target_confirmed.emit(act_copy, caster_screen, target_screen, target_gp, affected, reactions)
		return

	# 2. 优先检测点击门（或 Shift+点击附近门）
	var door_idx: int = _pick_door_at_screen(screen_pos)
	if door_idx >= 0 and door_idx < map_data.walls.size():
		var w: Dictionary = map_data.walls[door_idx]
		var now_open: bool = not bool(w.get("doorOpen", false))
		w["doorOpen"] = now_open
		map_data.walls[door_idx] = w
		_recompute_fog()
		_emit_log("🚪 %s（寻路与视线已更新）" % ("已推开门" if now_open else "已关上门"))
		return

	# 2B. 检测点击拉杆机关
	var lever_idx: int = _pick_mechanism_at_screen(screen_pos)
	if lever_idx >= 0 and lever_idx < map_data.mechanisms.size():
		var mcell := Vector2i(int(map_data.mechanisms[lever_idx].get("gx", 0)), int(map_data.mechanisms[lever_idx].get("gz", 0)))
		var mres: Dictionary = map_data.trigger_mechanism_at(mcell, true)
		if bool(mres.get("triggered", false)):
			_recompute_fog()
			_emit_log("⚙️ 已扳动拉杆机关（%s），联动门闸已%s！" % [str(mres.get("link_id", "")), "开启" if bool(mres.get("activated", false)) else "关闭"])
		return

	# 2C. 检测直接点击可破坏木栅/裂石墙进行砸击
	var dwall_idx: int = _pick_destructible_at_screen(screen_pos)
	if dwall_idx >= 0:
		var act_tok: PvttTacticalToken = get_token(selected_token_id)
		var smash_dmg: int = randi_range(6, 12)
		if act_tok != null:
			act_tok.play_attack_anim()
		var dres2: Dictionary = map_data.damage_destructible_wall(dwall_idx, smash_dmg)
		if bool(dres2.get("ok", false)):
			_build_walls()
			_recompute_fog()
			if bool(dres2.get("destroyed", false)):
				_emit_log("💥 %s 砸碎了%s！通道与视线已打通！" % [act_tok.display_name if act_tok else "冒险者", str(dres2["name"])])
			else:
				_emit_log("🧱 砸击%s造成 %d 点伤害（剩余 %d/%d HP）" % [str(dres2["name"]), smash_dmg, int(dres2["hp"]), int(dres2["max_hp"])])
		return

	# 3. 检测点击 Token 选中
	var clicked_tok: PvttTacticalToken = _pick_token_at_screen(screen_pos)
	if clicked_tok != null and not shift_pressed:
		selected_token_id = clicked_tok.instance_id
		_active_path_preview.clear()
		_rebuild_aoe_overlay()
		_refresh_token_selection()
		token_selected.emit(selected_token_id)
		return

	# 4. 点击地板：执行 3D 多层 A* 寻路移动
	var hit: Dictionary = _screen_to_world_grid(screen_pos)
	if not bool(hit.get("hit", false)):
		return
	var target_cell: Vector2i = hit["grid"] as Vector2i

	if shift_pressed:
		var toggled: Dictionary = map_data.toggle_door_near(target_cell)
		if bool(toggled.get("toggled", false)):
			_emit_log("🚪 %s" % ("已推开门" if bool(toggled.get("open", false)) else "已关上门"))
		return

	var active_tok: PvttTacticalToken = get_token(selected_token_id)
	if active_tok == null or active_tok.current_hp <= 0:
		return

	var occ: Dictionary = _build_occupancy_sets(active_tok)
	var path_res: Dictionary = map_data.find_path_3d(active_tok.grid_pos, target_cell, occ["enemy"] as Dictionary, occ["ally"] as Dictionary)
	if not bool(path_res.get("ok", false)):
		_emit_log("⛔ 无法抵达 (%d,%d)：被墙体、关闭的门、深水或单位阻挡，或需要走楼梯/爬梯。" % [target_cell.x, target_cell.y])
		return

	var path: Array[Vector2i] = path_res["path"] as Array[Vector2i]
	var cost_ft: int = int(path_res.get("cost_ft", 0))
	if cost_ft > active_tok.remaining_speed_ft:
		_emit_log("⛔ %s 剩余移动力仅 %d ft，抵达 (%d,%d) 需要 %d ft（可点击「疾走 Dash」或结束回合）。" % [active_tok.display_name, active_tok.remaining_speed_ft, target_cell.x, target_cell.y, cost_ft])
		return

	# 离开敌方 5ft 威胁范围触发借机攻击
	_check_opportunity_attacks(active_tok, path)

	active_tok.spend_movement(cost_ft)
	_hover_path_preview.clear()
	_active_path_preview = path.duplicate()
	_rebuild_aoe_overlay()
	active_tok.start_path_walk(path)
	token_selected.emit(active_tok.instance_id)
	_emit_log("👣 %s 移动至 (%d,%d) · 消耗 %d ft（剩余 %d ft）" % [active_tok.display_name, target_cell.x, target_cell.y, cost_ft, active_tok.remaining_speed_ft])

func _check_opportunity_attacks(mover: PvttTacticalToken, path: Array[Vector2i]) -> void:
	if path.is_empty() or mover.is_disengaged:
		return
	var gs: Node = get_node_or_null("/root/GameState")
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		var enemy: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
		if enemy.team == mover.team or enemy.current_hp <= 0 or not enemy.reaction_available or enemy.has_condition("unconscious"):
			continue
		var triggered_oa: bool = false
		var prev_cell: Vector2i = mover.grid_pos
		for step_cell in path:
			if step_cell == prev_cell:
				continue
			var was_adj: bool = maxi(absi(prev_cell.x - enemy.grid_pos.x), absi(prev_cell.y - enemy.grid_pos.y)) <= 1
			var still_adj: bool = maxi(absi(step_cell.x - enemy.grid_pos.x), absi(step_cell.y - enemy.grid_pos.y)) <= 1
			if was_adj and not still_adj:
				triggered_oa = true
				break
			prev_cell = step_cell
		if triggered_oa:
			enemy.reaction_available = false
			enemy.play_attack_anim(mover.position)
			var r1: int = randi_range(1, 20)
			var r2: int = randi_range(1, 20)
			var has_disadv: bool = mover.is_dodging or enemy.has_condition("restrained") or enemy.has_condition("poisoned")
			var d20: int = mini(r1, r2) if has_disadv else r1
			var eff_ac: int = mover.get_effective_ac()
			var atk_total: int = d20 + 4
			if d20 == 20 or (d20 != 1 and atk_total >= eff_ac):
				var dmg: int = randi_range(1, 6) + 2
				if d20 == 20:
					dmg += randi_range(1, 6)
				mover.play_hit_flash()
				mover.spawn_floating_text("借机 -%d" % dmg, Color("#FF5A5A"), 1.05)
				if gs != null and gs.has_method("apply_damage"):
					gs.call("apply_damage", mover.instance_id, dmg)
				var cres: Dictionary = mover.check_concentration_on_damage(dmg)
				var cnote := ""
				if bool(cres.get("checked", false)):
					cnote = " | 专注%s（%d vs DC %d）" % ["维持" if bool(cres["passed"]) else "中断！", int(cres["total"]), int(cres["dc"])]
					if not bool(cres["passed"]) and str(cres["spell"]) == "纠缠术":
						clear_entangle_vines()
				_emit_log("⚡ 借机攻击（消耗反应）！%s 趁 %s 离开挥击（%d vs AC %d），命中造成 %d 伤害！%s" % [enemy.display_name, mover.display_name, atk_total, eff_ac, dmg, cnote])
			else:
				mover.spawn_floating_text("借机 MISS", Color("#B8B2A6"), 0.9)
				_emit_log("⚡ 借机攻击（消耗反应）！%s 挥击 %s（%d vs AC %d），未命中。" % [enemy.display_name, mover.display_name, atk_total, eff_ac])

func _on_token_step_reached(tok: PvttTacticalToken, cell: Vector2i) -> void:
	if not _active_path_preview.is_empty() and _active_path_preview[0] == cell:
		_active_path_preview.remove_at(0)
		_rebuild_aoe_overlay()
	if map_data == null:
		return
	var gs: Node = get_node_or_null("/root/GameState")
	# 踩入燃烧火焰格造成 1d6 火焰灼烧
	if str(map_data.surfaces.get(cell, "")) == "fire":
		var burn: int = randi_range(1, 6)
		tok.play_hit_flash()
		tok.spawn_floating_text("🔥 -%d" % burn, Color("#FF7B29"), 1.0)
		if gs != null and gs.has_method("apply_damage"):
			gs.call("apply_damage", tok.instance_id, burn)
		_emit_log("🔥 %s 踏入燃烧地面，受到 %d 点火焰伤害！" % [tok.display_name, burn])
	# 踩入触发区
	for i in range(map_data.triggers.size()):
		var tr: Dictionary = map_data.triggers[i]
		if int(tr.get("gx", -99)) == cell.x and int(tr.get("gz", -99)) == cell.y and not bool(tr.get("triggered", false)):
			tr["triggered"] = true
			map_data.triggers[i] = tr
			var ttype: String = str(tr.get("type", "trap"))
			if ttype == "trap":
				var tdmg: int = randi_range(1, 6)
				tok.play_hit_flash()
				tok.spawn_floating_text("陷阱 -%d" % tdmg, Color("#F43F5E"), 1.05)
				if gs != null and gs.has_method("apply_damage"):
					gs.call("apply_damage", tok.instance_id, tdmg)
				_emit_log("⚠️ %s 触发陷阱，受到 %d 点穿刺伤害！" % [tok.display_name, tdmg])
			else:
				_emit_log("⚔️ %s 踏入触发区域（%s）！" % [tok.display_name, ttype])
	# 踩中压力板机关
	var pres: Dictionary = map_data.trigger_mechanism_at(cell, false)
	if bool(pres.get("triggered", false)):
		_emit_log("🔘 %s 踩下压力板机关，联动门闸已%s！" % [tok.display_name, "开启" if bool(pres.get("activated", false)) else "关闭"])
	_recompute_fog()

func _on_token_path_finished(tok: PvttTacticalToken, final_cell: Vector2i) -> void:
	_active_path_preview.clear()
	_rebuild_aoe_overlay()
	var bus: Node = get_node_or_null("/root/ActionBus")
	if bus != null and bus.has_method("dispatch"):
		bus.call("dispatch", {
			"type": "move_token",
			"instance_id": tok.instance_id,
			"to_grid": final_cell,
			"skip_undo": true,
		})

func _emit_log(msg: String) -> void:
	var bus: Node = get_node_or_null("/root/ActionBus")
	if bus != null and bus.has_signal("combat_log_emitted"):
		bus.emit_signal("combat_log_emitted", msg)

# =========================================================================
# 9. PUBLIC API CONTRACT (PlaytableHUD / ActionBus / CampaignSaveManager)
# =========================================================================
func set_tool_mode(mode: ToolMode) -> void:
	tool_mode = mode
	if mode != ToolMode.SPELL_TARGET:
		_pending_spell.clear()
	_rebuild_aoe_overlay()

func toggle_grid() -> bool:
	show_grid = not show_grid
	_rebuild_grid_overlay()
	return show_grid

func toggle_fog() -> bool:
	show_fog = not show_fog
	_recompute_fog()
	return show_fog

func toggle_cutaway() -> bool:
	auto_cutaway = not auto_cutaway
	_build_walls()
	return auto_cutaway

func begin_spell_targeting(action: Dictionary) -> void:
	_pending_spell = action.duplicate(true)
	tool_mode = ToolMode.SPELL_TARGET
	_rebuild_aoe_overlay()

func cancel_spell_targeting() -> void:
	_pending_spell.clear()
	tool_mode = ToolMode.SELECT_MOVE
	_rebuild_aoe_overlay()
	spell_target_cancelled.emit()

func get_token(token_id: String) -> PvttTacticalToken:
	if tokens_by_id.has(token_id):
		return tokens_by_id[token_id] as PvttTacticalToken
	return null

func get_token_screen_pos(token_id: String) -> Vector2:
	var tok: PvttTacticalToken = get_token(token_id)
	if tok != null and _camera != null:
		return _camera.unproject_position(tok.get_world_center())
	return size * 0.5

func get_caster_screen_pos() -> Vector2:
	return get_token_screen_pos(selected_token_id)

func has_token_line_of_sight(attacker_id: String, target_id: String) -> bool:
	var a: PvttTacticalToken = get_token(attacker_id)
	var b: PvttTacticalToken = get_token(target_id)
	if a == null or b == null or map_data == null:
		return true
	return map_data.has_line_of_sight(a.grid_pos, b.grid_pos)

func get_token_distance_ft(attacker_id: String, target_id: String) -> int:
	var a: PvttTacticalToken = get_token(attacker_id)
	var b: PvttTacticalToken = get_token(target_id)
	if a == null or b == null:
		return 0
	var dx: int = absi(a.grid_pos.x - b.grid_pos.x)
	var dz: int = absi(a.grid_pos.y - b.grid_pos.y)
	return maxi(dx, dz) * 5

func compute_auto_cover(attacker_id: String, target_id: String) -> String:
	var a: PvttTacticalToken = get_token(attacker_id)
	var b: PvttTacticalToken = get_token(target_id)
	if a == null or b == null or map_data == null:
		return "none"
	return "half" if map_data.has_half_cover_between(a.grid_pos, b.grid_pos) else "none"

func select_token_by_id(token_id: String) -> void:
	if not tokens_by_id.has(token_id):
		return
	selected_token_id = token_id
	_hover_path_preview.clear()
	_rebuild_aoe_overlay()
	_refresh_token_selection()
	token_selected.emit(token_id)

func _is_cell_walkable(gp: Vector2i) -> bool:
	if map_data == null or not map_data.is_in_bounds(gp):
		return false
	return not map_data.is_deep_water_at(float(gp.x) + 0.5, float(gp.y) + 0.5)

func _is_cell_occupied_by_other(gp: Vector2i, ignore_id: String) -> bool:
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		if tid == ignore_id:
			continue
		var tok: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
		if tok.current_hp > 0 and tok.grid_pos == gp:
			return true
	return false

func interact_component(_comp_id: String, _actor_id: String) -> Dictionary:
	return {"ok": false}

func trigger_map_portal(_portal_id: String) -> Dictionary:
	return {"ok": false}

func clear_entangle_vines() -> void:
	if map_data != null and map_data.clear_surface_type("vines") > 0:
		_build_surfaces()
	for tok_var in tokens_by_id.values():
		var tok: PvttTacticalToken = tok_var as PvttTacticalToken
		if tok.has_condition("restrained"):
			tok.remove_condition("restrained")

func _get_aoe_cells(center: Vector2i, action: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var rad_tiles: int = int(action.get("aoe_radius_tiles", int(action.get("aoe_radius_ft", 0)) / 5))
	var shape: String = str(action.get("aoe_shape", "single"))
	var caster_tok: PvttTacticalToken = get_token(selected_token_id)

	if shape == "cone" and caster_tok != null:
		var orig: Vector2i = caster_tok.grid_pos
		var aim := Vector2(float(center.x - orig.x), float(center.y - orig.y))
		if aim.length_squared() < 0.01:
			aim = Vector2(1.0, 0.0)
		aim = aim.normalized()
		var length_t: int = maxi(2, rad_tiles)
		for dz in range(-length_t, length_t + 1):
			for dx in range(-length_t, length_t + 1):
				if dx == 0 and dz == 0:
					continue
				var dvec := Vector2(float(dx), float(dz))
				if dvec.length() > float(length_t) + 0.35:
					continue
				if dvec.normalized().dot(aim) >= 0.84: # ~65度标准扇形锥
					var gp := Vector2i(orig.x + dx, orig.y + dz)
					if map_data.is_in_bounds(gp):
						cells.append(gp)
		return cells

	if shape == "line" and caster_tok != null:
		var orig: Vector2i = caster_tok.grid_pos
		var aim := Vector2(float(center.x - orig.x), float(center.y - orig.y))
		if aim.length_squared() < 0.01:
			aim = Vector2(1.0, 0.0)
		aim = aim.normalized()
		var length_t: int = maxi(4, rad_tiles)
		var seen := {}
		var prev_gp := orig
		for step_i in range(1, length_t * 2 + 1):
			var dist_f: float = float(step_i) * 0.5
			var gp := Vector2i(int(round(float(orig.x) + aim.x * dist_f)), int(round(float(orig.y) + aim.y * dist_f)))
			if gp == orig or not map_data.is_in_bounds(gp):
				continue
			if gp != prev_gp and map_data.is_edge_blocked(prev_gp, gp, true):
				break
			prev_gp = gp
			if not seen.has(gp):
				seen[gp] = true
				cells.append(gp)
		return cells

	if rad_tiles <= 0:
		if map_data.is_in_bounds(center):
			cells.append(center)
		return cells
	for dz in range(-rad_tiles, rad_tiles + 1):
		for dx in range(-rad_tiles, rad_tiles + 1):
			if shape == "cube" or shape == "zone" or (dx * dx + dz * dz <= rad_tiles * rad_tiles):
				var gp := Vector2i(center.x + dx, center.y + dz)
				if map_data.is_in_bounds(gp):
					cells.append(gp)
	return cells

func _on_bus_hp_changed(instance_id: String, new_hp: int, max_hp_val: int) -> void:
	var tok: PvttTacticalToken = get_token(instance_id)
	if tok != null:
		tok.set_hp(new_hp, max_hp_val)

func _on_bus_conditions_changed(instance_id: String, conds: Array, _exh: int) -> void:
	var tok: PvttTacticalToken = get_token(instance_id)
	if tok != null:
		tok.set_conditions(conds)

func _on_gs_turn_changed(_round_num: int, _active_index: int) -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	var active_id: String = ""
	if gs != null and gs.has_method("get_active_combatant"):
		var ac: Dictionary = gs.call("get_active_combatant") as Dictionary
		active_id = str(ac.get("id", ""))
	for tid_var in tokens_by_id.keys():
		var tid: String = str(tid_var)
		var tok: PvttTacticalToken = tokens_by_id[tid] as PvttTacticalToken
		var is_cur: bool = (tid == active_id)
		tok.is_active_turn = is_cur
		if is_cur:
			tok.reset_turn_movement()
	if tokens_by_id.has(active_id):
		selected_token_id = active_id
		_hover_path_preview.clear()
		_rebuild_aoe_overlay()
		_refresh_token_selection()
		token_selected.emit(active_id)
