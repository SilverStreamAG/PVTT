extends Control
class_name PvttTacticalMap
## PVTT 真实 3D 低 FOV HD-2D 战棋微缩沙盘视口（BG3 × 八方旅人透视微缩质感）
## - 使用 SubViewport + Node3D + 低 FOV Camera3D (26°) 实时构建 dnd5r-bg3-hd2d-godot4-v4 3D 场景
## - 实体 3D 地板/底座、3D 墙体、可真实旋转开关的 3D 门、发光窗户、抬升高台与阶梯、元素地表、暖光与阴影
## - 3D 射线拾取格点、3D 贴地 5ft 网格/可达范围/迷雾/AoE 预览，并通过 unproject_position() 联动 SpellVFXPlayer

signal spell_target_confirmed(action_data: Dictionary, caster_screen: Vector2, target_screen: Vector2, target_grid: Vector2i, hit_token_ids: Array[String], reactions: Array[String])
signal spell_target_cancelled()
signal token_selected(token_id: String)

enum ToolMode {
	SELECT_MOVE = 0,
	MEASURE = 1,
	DRAW = 2,
	SPELL_TARGET = 3,
}

const DEFAULT_SPAWNS := {
	"aldrich": Vector2i(4, 9),
	"eldrin": Vector2i(3, 10),
	"sylvia": Vector2i(5, 10),
	"goblin_archer": Vector2i(9, 4),
	"orc_berserker": Vector2i(8, 6),
	"warg": Vector2i(6, 5),
}

var tile_size_px: int = 54
var show_grid: bool = true
var show_fog: bool = false
var cutaway_layers: bool = false
var tool_mode: int = ToolMode.SELECT_MOVE

var tokens_by_id: Dictionary = {} # instance_id -> PvttTacticalToken (ActionBus / CampaignSaveManager 契约)
var current_map_path: String = ""
var view_mode: String = "dm"

var _loader: PvttMapV4Loader
var _selected_token_id: String = ""
var _hover_grid: Vector2i = Vector2i(-1, -1)
var _measure_origin: Vector2i = Vector2i(-1, -1)
var _reachable_cells: Dictionary = {} # Vector2i -> int (cost in ft)
var _pending_spell_action: Dictionary = {}
var _pending_aoe_cells: Array[Vector2i] = []

# 3D Scene hierarchy
var _vp_container: SubViewportContainer
var _viewport: SubViewport
var _world_root: Node3D
var _map_root: Node3D
var _surfaces_root: Node3D
var _tokens_root: Node3D
var _overlay_3d_root: Node3D
var _grid_mesh_inst: MeshInstance3D
var _measure_mesh_inst: MeshInstance3D
var _hover_mesh_inst: MeshInstance3D
var _camera: Camera3D
var _env_node: WorldEnvironment
var _sun_light: DirectionalLight3D
var _lights_root: Node3D
var _overlay_2d: Control

# 3D Camera orbit/pan state (Low-FOV HD-2D perspective)
var _cam_target: Vector3 = Vector3(7.0, 0.2, 7.0)
var _cam_yaw_target: float = deg_to_rad(45.0)
var _cam_yaw: float = deg_to_rad(45.0)
var _cam_pitch: float = deg_to_rad(36.0)
var _cam_dist_target: float = 24.5
var _cam_dist: float = 24.5
var _dragging_orbit: bool = false
var _dragging_pan: bool = false
var _last_drag_pos: Vector2 = Vector2.ZERO
var _door_pivots: Dictionary = {} # "x_z_dir" -> Node3D
var _flicker_lights: Array[OmniLight3D] = []
var _flicker_time: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false

	_build_3d_viewport()

	if ActionBus != null and ActionBus.has_method("bind_battle_map"):
		ActionBus.bind_battle_map(self)
	if ActionBus != null:
		if not ActionBus.token_moved.is_connected(_on_bus_token_moved):
			ActionBus.token_moved.connect(_on_bus_token_moved)
		if not ActionBus.door_toggled.is_connected(_on_bus_door_toggled):
			ActionBus.door_toggled.connect(_on_bus_door_toggled)

	GameState.vitals_changed.connect(_on_vitals_changed)
	GameState.turn_changed.connect(_on_turn_changed)
	GameState.conditions_changed.connect(_on_conditions_changed)

	load_biome(GameState.current_biome)
	_spawn_combatant_tokens()
	_select_token(GameState.player_id)
	call_deferred("_update_camera_transform", 1.0)
	call_deferred("_rebuild_tactical_overlays")

func _build_3d_viewport() -> void:
	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = false
	_vp_container.add_child(_viewport)

	_world_root = Node3D.new()
	_viewport.add_child(_world_root)

	# WorldEnvironment: Warm Obsidian Void + Soft HD-2D Bloom
	_env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = PvttTokens.COL_OBSIDIAN
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#46392E")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.25
	env.glow_hdr_threshold = 1.1
	_env_node.environment = env
	_world_root.add_child(_env_node)

	# Directional Key Light with Soft Shadows
	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	_sun_light.light_color = Color("#FFE3BD")
	_sun_light.light_energy = 1.15
	_sun_light.shadow_enabled = true
	_sun_light.shadow_blur = 1.6
	_world_root.add_child(_sun_light)

	# Low-FOV HD-2D Perspective Camera
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 26.0
	_camera.near = 0.2
	_camera.far = 140.0
	_camera.current = true
	_world_root.add_child(_camera)

	_lights_root = Node3D.new()
	_world_root.add_child(_lights_root)

	_map_root = Node3D.new()
	_world_root.add_child(_map_root)

	_surfaces_root = Node3D.new()
	_world_root.add_child(_surfaces_root)

	_overlay_3d_root = Node3D.new()
	_world_root.add_child(_overlay_3d_root)

	_tokens_root = Node3D.new()
	_world_root.add_child(_tokens_root)

	# Lightweight 2D HUD overlay for crisp projected distance labels & tooltips
	_overlay_2d = Control.new()
	_overlay_2d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_2d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_2d.draw.connect(_draw_2d_overlay)
	add_child(_overlay_2d)

func _process(delta: float) -> void:
	# Smooth camera orbit & zoom
	_cam_yaw = lerpf(_cam_yaw, _cam_yaw_target, minf(1.0, delta * 10.0))
	_cam_dist = lerpf(_cam_dist, _cam_dist_target, minf(1.0, delta * 10.0))

	# WASD smooth pan when no LineEdit has focus
	var focus_owner := get_viewport().gui_get_focus_owner()
	if not (focus_owner is LineEdit):
		var pan_input := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			pan_input.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			pan_input.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			pan_input.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			pan_input.x += 1.0
		if pan_input.length_squared() > 0.0:
			pan_input = pan_input.normalized()
			var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
			var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
			_cam_target += (right * pan_input.x - fwd * pan_input.y) * delta * 9.0
			_clamp_cam_target()

	_update_camera_transform(delta)

	# Subtle warm torch / hearth light flicker
	if not _flicker_lights.is_empty():
		_flicker_time += delta * 5.2
		for idx in range(_flicker_lights.size()):
			var lt := _flicker_lights[idx]
			if is_instance_valid(lt):
				lt.light_energy = 1.9 + sin(_flicker_time + float(idx) * 2.1) * 0.22

	if _overlay_2d != null and (tool_mode == ToolMode.MEASURE or _loader != null and _loader.is_in_bounds(_hover_grid)):
		_overlay_2d.queue_redraw()

func _clamp_cam_target() -> void:
	var cols := float(_loader.map_size.x) if _loader != null else 14.0
	var rows := float(_loader.map_size.y) if _loader != null else 14.0
	_cam_target.x = clampf(_cam_target.x, 1.0, cols - 1.0)
	_cam_target.z = clampf(_cam_target.z, 1.0, rows - 1.0)

func _update_camera_transform(_delta: float = 0.0) -> void:
	if _camera == null:
		return
	var h_dist := cos(_cam_pitch) * _cam_dist
	var v_dist := sin(_cam_pitch) * _cam_dist
	var offset := Vector3(sin(_cam_yaw) * h_dist, v_dist, cos(_cam_yaw) * h_dist)
	_camera.position = _cam_target + offset
	_camera.look_at(_cam_target, Vector3.UP)

# --- 公共 API（与 PlaytableHUD 保持完全兼容） ---

func load_biome(biome_key: String) -> void:
	_loader = PvttMapV4Loader.create_biome_preset(biome_key)
	current_map_path = ""
	_cam_target = Vector3(float(_loader.map_size.x) * 0.5, 0.2, float(_loader.map_size.y) * 0.5)
	_apply_biome_lighting(biome_key)
	_rebuild_3d_map()
	_rebuild_surfaces_3d()
	_recompute_reachable()
	_sync_all_token_positions()
	_rebuild_tactical_overlays()

func load_v4_json_file(path: String) -> bool:
	var loaded := PvttMapV4Loader.load_from_file(path)
	if loaded == null:
		return false
	_loader = loaded
	current_map_path = path
	_cam_target = Vector3(float(_loader.map_size.x) * 0.5, 0.2, float(_loader.map_size.y) * 0.5)
	_apply_biome_lighting(_loader.biome)
	_rebuild_3d_map()
	_rebuild_surfaces_3d()
	_recompute_reachable()
	_sync_all_token_positions()
	_rebuild_tactical_overlays()
	return true

func set_tool_mode(mode: int) -> void:
	if tool_mode == ToolMode.SPELL_TARGET and mode != ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
		_pending_aoe_cells.clear()
	tool_mode = mode
	if mode == ToolMode.MEASURE:
		var sel := get_token(_selected_token_id)
		_measure_origin = sel.grid_pos if sel != null else Vector2i(4, 9)
	_rebuild_tactical_overlays()

func toggle_grid() -> bool:
	show_grid = not show_grid
	if _grid_mesh_inst != null:
		_grid_mesh_inst.visible = show_grid
	return show_grid

func toggle_fog() -> bool:
	show_fog = not show_fog
	_rebuild_tactical_overlays()
	return show_fog

func toggle_cutaway() -> bool:
	cutaway_layers = not cutaway_layers
	_rebuild_3d_map()
	_rebuild_tactical_overlays()
	return cutaway_layers

func begin_spell_targeting(action_data: Dictionary) -> void:
	_pending_spell_action = action_data.duplicate(true)
	tool_mode = ToolMode.SPELL_TARGET
	_update_aoe_preview()

func cancel_spell_targeting() -> void:
	if tool_mode == ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
		_pending_aoe_cells.clear()
		tool_mode = ToolMode.SELECT_MOVE
		_update_token_highlights()
		_rebuild_tactical_overlays()
		spell_target_cancelled.emit()

# --- ActionBus / CampaignSaveManager 地图契约 ---

func get_token(instance_id: String) -> PvttTacticalToken:
	return tokens_by_id.get(instance_id, null) as PvttTacticalToken

func get_all_tokens() -> Array[PvttTacticalToken]:
	var out: Array[PvttTacticalToken] = []
	for t in tokens_by_id.values():
		if t is PvttTacticalToken:
			out.append(t as PvttTacticalToken)
	return out

func has_token_line_of_sight(caster_id: String, target_id: String) -> bool:
	if _loader == null:
		return true
	var a := get_token(caster_id)
	var b := get_token(target_id)
	if a == null or b == null:
		return true
	return _loader.has_line_of_sight(a.grid_pos, b.grid_pos)

func get_token_distance_ft(a_id: String, b_id: String) -> int:
	var a := get_token(a_id)
	var b := get_token(b_id)
	if a == null or b == null:
		return 0
	var unit_ft := _loader.grid_unit_ft if _loader != null else 5
	return maxi(absi(a.grid_pos.x - b.grid_pos.x), absi(a.grid_pos.y - b.grid_pos.y)) * unit_ft

func _is_cell_walkable(cell: Vector2i) -> bool:
	return _loader != null and _loader.is_in_bounds(cell)

func _is_cell_occupied_by_other(cell: Vector2i, ignore_id: String = "") -> bool:
	for cid in tokens_by_id.keys():
		if str(cid) == ignore_id:
			continue
		var tok := tokens_by_id[cid] as PvttTacticalToken
		if tok != null and tok.grid_pos == cell:
			return true
	return false

func refresh_visibility() -> void:
	_rebuild_tactical_overlays()

func get_caster_screen_pos(actor_id: String = "") -> Vector2:
	var id := actor_id if not actor_id.is_empty() else str(GameState.get_active_combatant().get("id", GameState.player_id))
	var tok := get_token(id)
	if tok != null:
		return grid_to_screen_center(tok.grid_pos)
	return size * 0.5

# --- 3D 坐标 <-> 屏幕投影 & 射线拾取 ---

func grid_to_world(gp: Vector2i) -> Vector3:
	var elev := _loader.get_cell_elevation(gp) if _loader != null else 0.0
	return Vector3(float(gp.x) + 0.5, elev, float(gp.y) + 0.5)

func grid_to_screen_center(gp: Vector2i) -> Vector2:
	if _camera == null:
		return size * 0.5
	var wpos := grid_to_world(gp) + Vector3(0.0, 0.45, 0.0)
	if _camera.is_position_behind(wpos):
		return size * 0.5
	return _camera.unproject_position(wpos)

func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	if _camera == null or _loader == null:
		return Vector2i(-1, -1)
	var ray_origin := _camera.project_ray_origin(screen_pos)
	var ray_dir := _camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return Vector2i(-1, -1)

	# Check elevated deck planes (layer 2 -> layer 1) before ground plane (y=0)
	var planes: Array[float] = [1.70, 0.85, 0.0]
	for py: float in planes:
		var t := (py - ray_origin.y) / ray_dir.y
		if t <= 0.0:
			continue
		var hit := ray_origin + ray_dir * t
		var gp := Vector2i(int(floor(hit.x)), int(floor(hit.z)))
		if not _loader.is_in_bounds(gp):
			continue
		if py == 0.0 or absf(_loader.get_cell_elevation(gp) - py) < 0.1:
			return gp
	return Vector2i(-1, -1)

# --- 3D 场景构建（生态光照、地板、墙体/门窗、高台、楼梯、微缩道具、元素地表） ---

func _apply_biome_lighting(biome_key: String) -> void:
	for ch in _lights_root.get_children():
		ch.queue_free()
	_flicker_lights.clear()

	if _env_node == null or _env_node.environment == null or _sun_light == null:
		return
	var env := _env_node.environment
	match biome_key:
		"dungeon":
			env.ambient_light_color = Color("#2C3448")
			env.ambient_light_energy = 0.58
			_sun_light.light_color = Color("#8EB4E6")
			_sun_light.light_energy = 0.72
			_add_point_light(Vector3(4.0, 2.2, 4.0), Color("#FF8633"), 1.9, 9.0, true)
			_add_point_light(Vector3(10.0, 2.2, 4.0), Color("#56B4D3"), 1.7, 9.0, false)
			_add_point_light(Vector3(7.0, 2.0, 10.0), Color("#FF7A28"), 1.8, 8.5, true)
		"forest":
			env.ambient_light_color = Color("#3D543B")
			env.ambient_light_energy = 0.78
			_sun_light.light_color = Color("#FFF0C8")
			_sun_light.light_energy = 1.35
			_add_point_light(Vector3(9.5, 2.2, 10.0), Color("#FFB45A"), 1.6, 8.0, true)
		"desert":
			env.ambient_light_color = Color("#6B5338")
			env.ambient_light_energy = 0.85
			_sun_light.light_color = Color("#FFE4AA")
			_sun_light.light_energy = 1.55
			_add_point_light(Vector3(8.5, 2.4, 3.0), Color("#FF9C40"), 1.6, 8.0, true)
		_: # tavern
			env.ambient_light_color = Color("#4D3A2A")
			env.ambient_light_energy = 0.65
			_sun_light.light_color = Color("#FFDCA8")
			_sun_light.light_energy = 0.95
			_add_point_light(Vector3(7.0, 1.4, 0.9), Color("#FF7C2B"), 2.1, 10.5, true) # Fireplace
			_add_point_light(Vector3(1.5, 2.1, 5.5), Color("#FFB258"), 1.7, 8.5, true) # Wall sconce
			_add_point_light(Vector3(11.5, 2.4, 7.0), Color("#FFB862"), 1.7, 9.0, true) # Balcony lantern

func _add_point_light(pos: Vector3, col: Color, energy: float, rng_dist: float, flicker: bool) -> void:
	var lt := OmniLight3D.new()
	lt.position = pos
	lt.light_color = col
	lt.light_energy = energy
	lt.omni_range = rng_dist
	lt.omni_attenuation = 1.35
	lt.shadow_enabled = false
	_lights_root.add_child(lt)
	if flicker:
		_flicker_lights.append(lt)

func _rebuild_3d_map() -> void:
	for ch in _map_root.get_children():
		ch.queue_free()
	_door_pivots.clear()
	if _loader == null:
		return

	var cols := float(_loader.map_size.x)
	var rows := float(_loader.map_size.y)
	var biome := _loader.biome

	# 1. Gilded Walnut & Brass Tabletop Diorama Plinth
	var plinth := _make_box(
		Vector3(cols + 0.7, 0.55, rows + 0.7),
		Vector3(cols * 0.5, -0.32, rows * 0.5),
		PvttHD2DTextures.get_material("walnut", Vector3(4, 1, 4), 0.8),
		false
	)
	_map_root.add_child(plinth)

	var brass_rim := _make_box(
		Vector3(cols + 0.42, 0.10, rows + 0.42),
		Vector3(cols * 0.5, -0.04, rows * 0.5),
		PvttHD2DTextures.get_material("brass", Vector3(6, 1, 6), 0.35),
		false
	)
	_map_root.add_child(brass_rim)

	# 2. Main 3D Floor
	var floor_kind := "floor_" + (biome if biome in ["tavern", "dungeon", "forest", "desert"] else "tavern")
	var floor_mesh := _make_box(
		Vector3(cols, 0.10, rows),
		Vector3(cols * 0.5, -0.05, rows * 0.5),
		PvttHD2DTextures.get_material(floor_kind, Vector3(cols * 0.5, rows * 0.5, 1.0), 0.88),
		false
	)
	_map_root.add_child(floor_mesh)

	# 3. Perimeter Diorama Back Walls (north z=0 & west x=0 for Tavern / Dungeon)
	if biome == "tavern" or biome == "dungeon":
		var p_wall_kind := "wall_wood" if biome == "tavern" else "wall_dungeon"
		var p_h := 0.55 if cutaway_layers else 2.25
		var n_wall := _make_box(
			Vector3(cols + 0.24, p_h, 0.22),
			Vector3(cols * 0.5, p_h * 0.5, -0.08),
			PvttHD2DTextures.get_material(p_wall_kind, Vector3(cols * 0.5, 1.0, 1.0), 0.85),
			true
		)
		_map_root.add_child(n_wall)
		var w_wall := _make_box(
			Vector3(0.22, p_h, rows + 0.24),
			Vector3(-0.08, p_h * 0.5, rows * 0.5),
			PvttHD2DTextures.get_material(p_wall_kind, Vector3(rows * 0.5, 1.0, 1.0), 0.85),
			true
		)
		_map_root.add_child(w_wall)

		# Glowing windows embedded on back walls for tavern
		if biome == "tavern" and not cutaway_layers:
			for wx_pos in [3.0, 10.5]:
				var win_n := _make_box(
					Vector3(1.1, 1.0, 0.28),
					Vector3(wx_pos, 1.25, -0.08),
					PvttHD2DTextures.get_material("window_glow", Vector3.ONE, 0.3),
					false
				)
				_map_root.add_child(win_n)
			for wz_pos in [4.5, 9.5]:
				var win_w := _make_box(
					Vector3(0.28, 1.0, 1.1),
					Vector3(-0.08, 1.25, wz_pos),
					PvttHD2DTextures.get_material("window_glow", Vector3.ONE, 0.3),
					false
				)
				_map_root.add_child(win_w)

	# 4. Elevated 3D Decks (v4 decks)
	for deck in _loader.decks:
		var layer := int(deck.get("layer", 1))
		if cutaway_layers and layer > 1:
			continue
		var x0 := float(deck.get("x0", 0.0))
		var z0 := float(deck.get("z0", 0.0))
		var x1 := float(deck.get("x1", 1.0))
		var z1 := float(deck.get("z1", 1.0))
		var dw := maxf(0.5, x1 - x0)
		var dd := maxf(0.5, z1 - z0)
		var top_y := float(layer) * 0.85
		var deck_style := str(deck.get("style", "wood"))
		var deck_mat_key := "deck_mahogany" if (deck_style == "mahogany" or deck_style == "wood") else ("wall_sandstone" if deck_style == "sandstone" else "floor_dungeon")
		var use_stilts := bool(deck.get("stilts", false))
		var slab_h := 0.16 if use_stilts else top_y
		var slab_y := top_y - slab_h * 0.5
		var slab := _make_box(
			Vector3(dw, slab_h, dd),
			Vector3((x0 + x1) * 0.5, slab_y, (z0 + z1) * 0.5),
			PvttHD2DTextures.get_material(deck_mat_key, Vector3(dw * 0.5, dd * 0.5, 1.0), 0.82),
			true
		)
		_map_root.add_child(slab)

		if use_stilts:
			var post_mat := PvttHD2DTextures.get_material("walnut", Vector3.ONE, 0.85)
			var corners: Array[Vector2] = [
				Vector2(x0 + 0.15, z0 + 0.15),
				Vector2(x1 - 0.15, z0 + 0.15),
				Vector2(x0 + 0.15, z1 - 0.15),
				Vector2(x1 - 0.15, z1 - 0.15),
			]
			for cp: Vector2 in corners:
				var post := _make_box(Vector3(0.16, top_y, 0.16), Vector3(cp.x, top_y * 0.5, cp.y), post_mat, true)
				_map_root.add_child(post)

	# 5. 3D Stepped Stairs (v4 connectors)
	for st in _loader.connectors:
		var sx := float(st.get("x", 0.0))
		var sz := float(st.get("z", 0.0))
		var layer := int(st.get("layer", 1))
		var total_h := float(layer) * 0.85
		var st_style := str(st.get("style", "stair_wood"))
		var smat := PvttHD2DTextures.get_material("deck_mahogany" if "wood" in st_style else "wall_dungeon", Vector3.ONE, 0.85)
		var dir_str := str(st.get("dir", "N")).to_upper()
		var steps := 5
		for si in range(steps):
			var frac := float(si + 1) / float(steps)
			var sh := total_h * frac
			var step_off := (float(si) / float(steps) - 0.4) * 0.9
			var spos := Vector3(sx, sh * 0.5, sz + step_off)
			var ssz := Vector3(0.95, sh, 0.22)
			if dir_str == "E" or dir_str == "W":
				var sign_x := 1.0 if dir_str == "E" else -1.0
				spos = Vector3(sx + step_off * sign_x, sh * 0.5, sz)
				ssz = Vector3(0.22, sh, 0.95)
			_map_root.add_child(_make_box(ssz, spos, smat, true))

	# 6. 3D Interior Walls, Swinging Doors & Windows (v4 walls)
	var wall_h := 0.48 if cutaway_layers else 1.95
	for w in _loader.walls:
		var wx := float(w.get("x", 0))
		var wz := float(w.get("z", 0))
		var dir := str(w.get("dir", "n")).to_lower()
		var opening := str(w.get("opening", "none")).to_lower()
		var door_open := bool(w.get("doorOpen", false))
		var wstyle := str(w.get("style", "wood"))
		var mat_key := "wall_wood" if wstyle == "wood" else ("wall_sandstone" if wstyle == "sandstone" else "wall_dungeon")
		var wmat := PvttHD2DTextures.get_material(mat_key, Vector3(1.0, 1.0, 1.0), 0.85)

		var horizontal := (dir == "n" or dir == "s")
		var center := Vector3(wx + 0.5, 0.0, wz)
		if dir == "s":
			center = Vector3(wx + 0.5, 0.0, wz + 1.0)
		elif dir == "w":
			center = Vector3(wx, 0.0, wz + 0.5)
		elif dir == "e":
			center = Vector3(wx + 1.0, 0.0, wz + 0.5)

		if opening == "door":
			var pivot := Node3D.new()
			var hinge_off := Vector3(-0.46, 0.0, 0.0) if horizontal else Vector3(0.0, 0.0, -0.46)
			pivot.position = center + hinge_off
			var dsz := Vector3(0.92, minf(wall_h, 1.75), 0.14) if horizontal else Vector3(0.14, minf(wall_h, 1.75), 0.92)
			var panel_pos := Vector3(0.46, dsz.y * 0.5, 0.0) if horizontal else Vector3(0.0, dsz.y * 0.5, 0.46)
			pivot.add_child(_make_box(dsz, panel_pos, PvttHD2DTextures.get_material("door_wood", Vector3.ONE, 0.78), true))
			pivot.rotation_degrees.y = 82.0 if door_open else 0.0
			_map_root.add_child(pivot)
			var dkey := "%d_%d_%s" % [int(wx), int(wz), dir]
			_door_pivots[dkey] = pivot
		elif opening == "window":
			var low_sz := Vector3(1.02, 0.55, 0.18) if horizontal else Vector3(0.18, 0.55, 1.02)
			_map_root.add_child(_make_box(low_sz, center + Vector3(0.0, 0.275, 0.0), wmat, true))
			if not cutaway_layers:
				var gl_sz := Vector3(0.86, 0.95, 0.10) if horizontal else Vector3(0.10, 0.95, 0.86)
				_map_root.add_child(_make_box(gl_sz, center + Vector3(0.0, 1.02, 0.0), PvttHD2DTextures.get_material("window_glow", Vector3.ONE, 0.3), false))
		else:
			var sz := Vector3(1.04, wall_h, 0.18) if horizontal else Vector3(0.18, wall_h, 1.04)
			_map_root.add_child(_make_box(sz, center + Vector3(0.0, wall_h * 0.5, 0.0), wmat, true))

	# 7. Biome Signature 3D Miniature Props (Tavern fireplace/rug/tables, Dungeon braziers, Forest trees, Desert pillars)
	_build_biome_props_3d(biome)

func _build_biome_props_3d(biome: String) -> void:
	var wood_mat := PvttHD2DTextures.get_material("deck_mahogany", Vector3.ONE, 0.8)
	var walnut_mat := PvttHD2DTextures.get_material("walnut", Vector3.ONE, 0.75)
	var stone_mat := PvttHD2DTextures.get_material("wall_dungeon", Vector3.ONE, 0.9)
	match biome:
		"tavern":
			# Glowing stone fireplace on north wall
			_map_root.add_child(_make_box(Vector3(1.8, 1.9, 0.7), Vector3(7.0, 0.95, 0.35), stone_mat, true))
			_map_root.add_child(_make_box(Vector3(1.0, 0.65, 0.35), Vector3(7.0, 0.35, 0.56), PvttHD2DTextures.get_material("hearth_fire", Vector3.ONE, 0.4), false))
			# Woven red tavern carpet
			_map_root.add_child(_make_box(Vector3(3.2, 0.025, 2.2), Vector3(4.5, 0.015, 7.2), PvttHD2DTextures.get_material("carpet_red", Vector3.ONE, 0.95), false))
			# Bar counter
			_map_root.add_child(_make_box(Vector3(2.6, 0.82, 0.7), Vector3(3.8, 0.41, 2.2), wood_mat, true))
			# Round wooden tables
			for tpos in [Vector3(4.5, 0.0, 7.2), Vector3(2.2, 0.0, 5.2), Vector3(11.4, 0.85, 3.0)]:
				var top := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.48
				cyl.bottom_radius = 0.48
				cyl.height = 0.09
				top.mesh = cyl
				top.position = tpos + Vector3(0.0, 0.58, 0.0)
				top.material_override = wood_mat
				top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_map_root.add_child(top)
				_map_root.add_child(_make_box(Vector3(0.16, 0.56, 0.16), tpos + Vector3(0.0, 0.28, 0.0), walnut_mat, true))
			# Barrels & crates
			for cpos in [Vector3(1.2, 0.0, 1.3), Vector3(1.9, 0.0, 1.2), Vector3(1.2, 0.0, 2.1)]:
				_map_root.add_child(_make_box(Vector3(0.56, 0.56, 0.56), cpos + Vector3(0.0, 0.28, 0.0), wood_mat, true))
		"dungeon":
			# Stone pillars + flaming braziers
			for ppos in [Vector3(3.5, 0.0, 8.5), Vector3(10.5, 0.0, 8.5), Vector3(3.5, 0.85, 2.5), Vector3(10.5, 0.85, 2.5)]:
				_map_root.add_child(_make_box(Vector3(0.65, 2.3, 0.65), ppos + Vector3(0.0, 1.15, 0.0), stone_mat, true))
			for bpos in [Vector3(4.2, 0.85, 4.2), Vector3(9.8, 0.85, 4.2)]:
				_map_root.add_child(_make_box(Vector3(0.42, 0.55, 0.42), bpos + Vector3(0.0, 0.28, 0.0), walnut_mat, true))
				_map_root.add_child(_make_box(Vector3(0.32, 0.28, 0.32), bpos + Vector3(0.0, 0.65, 0.0), PvttHD2DTextures.get_material("hearth_fire", Vector3.ONE, 0.4), false))
		"forest":
			var foliage_mat := PvttHD2DTextures.get_material("foliage", Vector3(2, 2, 2), 0.9)
			for tree_p in [Vector3(1.6, 0.0, 1.8), Vector3(12.2, 0.0, 2.2), Vector3(2.0, 0.0, 11.8), Vector3(11.8, 0.0, 6.2)]:
				_map_root.add_child(_make_box(Vector3(0.32, 1.0, 0.32), tree_p + Vector3(0.0, 0.5, 0.0), walnut_mat, true))
				var cone := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.08
				cm.bottom_radius = 0.95
				cm.height = 1.9
				cm.radial_segments = 8
				cone.mesh = cm
				cone.position = tree_p + Vector3(0.0, 1.85, 0.0)
				cone.material_override = foliage_mat
				cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_map_root.add_child(cone)
		"desert":
			var sand_mat := PvttHD2DTextures.get_material("wall_sandstone", Vector3.ONE, 0.88)
			for col_p in [Vector3(2.2, 0.0, 2.5), Vector3(2.2, 0.0, 11.2), Vector3(11.8, 0.0, 11.2)]:
				_map_root.add_child(_make_box(Vector3(0.75, 2.4, 0.75), col_p + Vector3(0.0, 1.2, 0.0), sand_mat, true))

func _rebuild_surfaces_3d() -> void:
	for ch in _surfaces_root.get_children():
		ch.queue_free()
	if _loader == null:
		return

	for gp_var in _loader.surfaces.keys():
		var gp: Vector2i = gp_var
		var stype := str(_loader.surfaces[gp_var])
		var elev := _loader.get_cell_elevation(gp)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		match stype:
			"fire":
				mat.albedo_color = Color(1.0, 0.42, 0.12, 0.78)
				mat.emission_enabled = true
				mat.emission = Color("#FF5A14")
				mat.emission_energy_multiplier = 2.0
			"water":
				mat.albedo_color = Color(0.18, 0.56, 0.82, 0.62)
				mat.roughness = 0.15
			"ice":
				mat.albedo_color = Color(0.68, 0.90, 1.0, 0.70)
				mat.roughness = 0.12
			"steam":
				mat.albedo_color = Color(0.88, 0.91, 0.95, 0.45)
			_: # oil
				mat.albedo_color = Color(0.08, 0.07, 0.09, 0.78)
				mat.roughness = 0.18
				mat.metallic = 0.35
		var quad := _make_box(Vector3(0.92, 0.025, 0.92), Vector3(float(gp.x) + 0.5, elev + 0.015, float(gp.y) + 0.5), mat, false)
		_surfaces_root.add_child(quad)

func _rebuild_tactical_overlays() -> void:
	for ch in _overlay_3d_root.get_children():
		ch.queue_free()
	_grid_mesh_inst = null
	_measure_mesh_inst = null
	_hover_mesh_inst = null
	if _loader == null:
		return

	var cols := _loader.map_size.x
	var rows := _loader.map_size.y

	# 1. 3D 5ft Brass Grid Lines resting flush on the 3D floor
	var im := ImmediateMesh.new()
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(0.85, 0.65, 0.34, 0.24)
	im.surface_begin(Mesh.PRIMITIVE_LINES, gmat)
	for gx in range(cols + 1):
		im.surface_add_vertex(Vector3(float(gx), 0.022, 0.0))
		im.surface_add_vertex(Vector3(float(gx), 0.022, float(rows)))
	for gz in range(rows + 1):
		im.surface_add_vertex(Vector3(0.0, 0.022, float(gz)))
		im.surface_add_vertex(Vector3(float(cols), 0.022, float(gz)))
	im.surface_end()
	_grid_mesh_inst = MeshInstance3D.new()
	_grid_mesh_inst.mesh = im
	_grid_mesh_inst.visible = show_grid
	_overlay_3d_root.add_child(_grid_mesh_inst)

	# 2. Reachable 5ft Movement Cells (Emerald translucent floor tiles)
	if tool_mode == ToolMode.SELECT_MOVE and not _reachable_cells.is_empty():
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.31, 0.65, 0.44, 0.24)
		for gp_var in _reachable_cells.keys():
			var gp: Vector2i = gp_var
			var elev := _loader.get_cell_elevation(gp)
			_overlay_3d_root.add_child(_make_box(Vector3(0.88, 0.015, 0.88), Vector3(float(gp.x) + 0.5, elev + 0.028, float(gp.y) + 0.5), rmat, false))

	# 3. Spell AoE 3D Floor Preview
	if tool_mode == ToolMode.SPELL_TARGET and not _pending_aoe_cells.is_empty():
		var is_harm := str(_pending_spell_action.get("kind", "")) in ["save", "attack", "auto"]
		var amat := StandardMaterial3D.new()
		amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		amat.albedo_color = Color(0.82, 0.24, 0.22, 0.46) if is_harm else Color(0.34, 0.76, 0.90, 0.46)
		for gp in _pending_aoe_cells:
			var elev := _loader.get_cell_elevation(gp)
			_overlay_3d_root.add_child(_make_box(Vector3(0.92, 0.025, 0.92), Vector3(float(gp.x) + 0.5, elev + 0.04, float(gp.y) + 0.5), amat, false))

	# 4. Fog of War (3D dark shroud tiles on LOS-blocked cells)
	if show_fog:
		var origin_tok := get_token(_selected_token_id)
		var origin_gp := origin_tok.grid_pos if origin_tok != null else Vector2i(4, 9)
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.albedo_color = Color(0.04, 0.03, 0.03, 0.78)
		for gx in range(cols):
			for gz in range(rows):
				var gp := Vector2i(gx, gz)
				if not _loader.has_line_of_sight(origin_gp, gp):
					var elev := _loader.get_cell_elevation(gp)
					_overlay_3d_root.add_child(_make_box(Vector3(1.0, 0.04, 1.0), Vector3(float(gx) + 0.5, elev + 0.08, float(gz) + 0.5), fmat, false))

	# 5. Hover Tile Highlight & 3D Measure Line
	_refresh_hover_and_measure_3d()

func _refresh_hover_and_measure_3d() -> void:
	if _hover_mesh_inst != null:
		_hover_mesh_inst.queue_free()
		_hover_mesh_inst = null
	if _measure_mesh_inst != null:
		_measure_mesh_inst.queue_free()
		_measure_mesh_inst = null
	if _loader == null:
		return

	if _loader.is_in_bounds(_hover_grid):
		var elev := _loader.get_cell_elevation(_hover_grid)
		var hmat := StandardMaterial3D.new()
		hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.albedo_color = Color(0.95, 0.81, 0.54, 0.42)
		_hover_mesh_inst = _make_box(Vector3(0.96, 0.03, 0.96), Vector3(float(_hover_grid.x) + 0.5, elev + 0.045, float(_hover_grid.y) + 0.5), hmat, false)
		_overlay_3d_root.add_child(_hover_mesh_inst)

		if tool_mode == ToolMode.MEASURE and _loader.is_in_bounds(_measure_origin):
			var p0 := grid_to_world(_measure_origin) + Vector3(0.0, 0.25, 0.0)
			var p1 := grid_to_world(_hover_grid) + Vector3(0.0, 0.25, 0.0)
			var lm := ImmediateMesh.new()
			var lmat := StandardMaterial3D.new()
			lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lmat.albedo_color = PvttTokens.COL_BRASS_BRIGHT
			lm.surface_begin(Mesh.PRIMITIVE_LINES, lmat)
			lm.surface_add_vertex(p0)
			lm.surface_add_vertex(p1)
			lm.surface_end()
			_measure_mesh_inst = MeshInstance3D.new()
			_measure_mesh_inst.mesh = lm
			_overlay_3d_root.add_child(_measure_mesh_inst)

	if _overlay_2d != null:
		_overlay_2d.queue_redraw()

func _make_box(sz: Vector3, pos: Vector3, mat: Material, cast_shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# --- Token 生成与移动同步 ---

func _spawn_combatant_tokens() -> void:
	for ch in _tokens_root.get_children():
		ch.queue_free()
	tokens_by_id.clear()

	for c in GameState.combatants:
		var cid := str(c["id"])
		var spawn_gp: Vector2i = DEFAULT_SPAWNS.get(cid, Vector2i(6, 7))
		var tok := PvttTacticalToken.new()
		tok.setup_from_combatant(c, spawn_gp, float(tile_size_px))
		tok.position = grid_to_world(spawn_gp)
		_tokens_root.add_child(tok)
		tokens_by_id[cid] = tok
	_update_token_highlights()

func _sync_all_token_positions() -> void:
	for tok in tokens_by_id.values():
		if tok is PvttTacticalToken:
			var t := tok as PvttTacticalToken
			t.position = grid_to_world(t.grid_pos)

func _select_token(token_id: String) -> void:
	if not tokens_by_id.has(token_id):
		return
	_selected_token_id = token_id
	var tok := get_token(token_id)
	if tok != null and tool_mode == ToolMode.MEASURE:
		_measure_origin = tok.grid_pos
	_recompute_reachable()
	_update_token_highlights()
	_rebuild_tactical_overlays()
	token_selected.emit(token_id)

func _update_token_highlights() -> void:
	var active_id := str(GameState.get_active_combatant().get("id", ""))
	var target_set: Dictionary = {}
	if tool_mode == ToolMode.SPELL_TARGET:
		for cell in _pending_aoe_cells:
			target_set[cell] = true
	for cid in tokens_by_id.keys():
		var tok := tokens_by_id[cid] as PvttTacticalToken
		if tok != null:
			tok.set_highlight_state(
				str(cid) == _selected_token_id,
				str(cid) == active_id,
				target_set.has(tok.grid_pos)
			)

func _recompute_reachable() -> void:
	_reachable_cells.clear()
	if _loader == null or _selected_token_id.is_empty():
		return
	var tok := get_token(_selected_token_id)
	if tok == null:
		return
	var max_ft := maxi(5, tok.remaining_speed_ft)
	var queue: Array[Vector2i] = [tok.grid_pos]
	_reachable_cells[tok.grid_pos] = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		var cur_cost: int = int(_reachable_cells[cur])
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if not _loader.is_in_bounds(nxt):
				continue
			if _loader.is_edge_blocked(cur, nxt, false):
				continue
			var surf := str(_loader.surfaces.get(nxt, ""))
			var step_cost := 10 if (surf == "oil" or surf == "water" or surf == "ice") else 5
			var new_cost := cur_cost + step_cost
			if new_cost <= max_ft and (not _reachable_cells.has(nxt) or new_cost < int(_reachable_cells[nxt])):
				_reachable_cells[nxt] = new_cost
				queue.append(nxt)

func _update_aoe_preview() -> void:
	_pending_aoe_cells.clear()
	if _loader == null or _pending_spell_action.is_empty():
		return
	var center := _hover_grid
	if not _loader.is_in_bounds(center):
		_update_token_highlights()
		_rebuild_tactical_overlays()
		return
	var shape := str(_pending_spell_action.get("aoe_shape", "single"))
	var radius_tiles := int(_pending_spell_action.get("aoe_radius_tiles", 0))
	match shape:
		"sphere":
			for gx in range(center.x - radius_tiles, center.x + radius_tiles + 1):
				for gz in range(center.y - radius_tiles, center.y + radius_tiles + 1):
					var gp := Vector2i(gx, gz)
					if _loader.is_in_bounds(gp) and Vector2(gx - center.x, gz - center.y).length() <= float(radius_tiles) + 0.35:
						_pending_aoe_cells.append(gp)
		"cube":
			var half := maxi(1, radius_tiles)
			for gx in range(center.x - half, center.x + half + 1):
				for gz in range(center.y - half, center.y + half + 1):
					var gp := Vector2i(gx, gz)
					if _loader.is_in_bounds(gp):
						_pending_aoe_cells.append(gp)
		_:
			_pending_aoe_cells.append(center)
	_update_token_highlights()
	_rebuild_tactical_overlays()

func _confirm_spell_target() -> void:
	if _pending_spell_action.is_empty() or _loader == null or not _loader.is_in_bounds(_hover_grid):
		return
	var act := _pending_spell_action.duplicate(true)
	var target_grid := _hover_grid
	var hit_ids: Array[String] = []
	var cell_set: Dictionary = {}
	for gp in _pending_aoe_cells:
		cell_set[gp] = true
	for cid in tokens_by_id.keys():
		var tok := tokens_by_id[cid] as PvttTacticalToken
		if tok != null and cell_set.has(tok.grid_pos):
			hit_ids.append(str(cid))

	var reactions: Array[String] = []
	if str(act.get("dmg_type", "")) == "火焰":
		var r := maxi(1, int(act.get("aoe_radius_tiles", 1)))
		reactions = _loader.apply_fire_reaction(target_grid, r)
		if not reactions.is_empty():
			_rebuild_surfaces_3d()

	var caster_screen := get_caster_screen_pos()
	var target_screen := grid_to_screen_center(target_grid)

	_pending_spell_action.clear()
	_pending_aoe_cells.clear()
	tool_mode = ToolMode.SELECT_MOVE
	_update_token_highlights()
	_rebuild_tactical_overlays()
	spell_target_confirmed.emit(act, caster_screen, target_screen, target_grid, hit_ids, reactions)

# --- 3D 相机操控与射线鼠标交互 ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_dist_target = clampf(_cam_dist_target - 2.2, 11.0, 38.0)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_dist_target = clampf(_cam_dist_target + 2.2, 11.0, 38.0)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_pan = mb.pressed
			_last_drag_pos = mb.position
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and tool_mode == ToolMode.SPELL_TARGET:
				cancel_spell_targeting()
				accept_event()
				return
			_dragging_orbit = mb.pressed
			_last_drag_pos = mb.position
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_handle_left_click(mb.position, mb.shift_pressed)
			accept_event()
			return

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			var delta_x := mm.position.x - _last_drag_pos.x
			_cam_yaw_target -= delta_x * 0.008
			_last_drag_pos = mm.position
			accept_event()
			return
		if _dragging_pan:
			var delta := mm.position - _last_drag_pos
			var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
			var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
			var pan_scale := _cam_dist * 0.0014
			_cam_target -= (right * delta.x - fwd * delta.y) * pan_scale
			_clamp_cam_target()
			_last_drag_pos = mm.position
			accept_event()
			return

		var gp := screen_to_grid(mm.position)
		if gp != _hover_grid:
			_hover_grid = gp
			if tool_mode == ToolMode.SPELL_TARGET:
				_update_aoe_preview()
			else:
				_refresh_hover_and_measure_3d()

func _handle_left_click(screen_pos: Vector2, shift_pressed: bool) -> void:
	var gp := screen_to_grid(screen_pos)
	if _loader == null or not _loader.is_in_bounds(gp):
		return

	if tool_mode == ToolMode.SPELL_TARGET:
		_hover_grid = gp
		_update_aoe_preview()
		_confirm_spell_target()
		return

	if tool_mode == ToolMode.MEASURE:
		_measure_origin = gp
		_refresh_hover_and_measure_3d()
		return

	# Shift + Left Click toggles nearest 3D hinged door
	if shift_pressed:
		var door := _loader.toggle_door_near(gp)
		if not door.is_empty():
			var is_open := bool(door.get("doorOpen", false))
			var dkey := "%d_%d_%s" % [int(door["x"]), int(door["z"]), str(door.get("dir", "n")).to_lower()]
			if _door_pivots.has(dkey):
				var pivot := _door_pivots[dkey] as Node3D
				if pivot != null:
					create_tween().tween_property(pivot, "rotation_degrees:y", 82.0 if is_open else 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			if ActionBus != null:
				ActionBus.dispatch({
					"type": "TOGGLE_DOOR",
					"prop_id": "door_%d_%d" % [int(door["x"]), int(door["z"])],
					"is_open": is_open,
				})
			_recompute_reachable()
			_rebuild_tactical_overlays()
			return

	# Check if clicking on a Token cell to select it
	for cid in tokens_by_id.keys():
		var tok := tokens_by_id[cid] as PvttTacticalToken
		if tok != null and tok.grid_pos == gp:
			_select_token(str(cid))
			return

	# Move selected token to reachable unoccupied cell
	var sel := get_token(_selected_token_id)
	if sel != null and _reachable_cells.has(gp) and gp != sel.grid_pos and not _is_cell_occupied_by_other(gp, sel.instance_id):
		var move_cost := int(_reachable_cells[gp])
		sel.remaining_speed_ft = maxi(0, sel.remaining_speed_ft - move_cost)
		if ActionBus != null:
			ActionBus.dispatch({
				"type": "MOVE_TOKEN",
				"instance_id": sel.instance_id,
				"to_grid": gp,
			})
		else:
			_move_token_visual(sel.instance_id, gp)

func _unhandled_input(event: InputEvent) -> void:
	if tool_mode == ToolMode.SPELL_TARGET and event.is_action_pressed("ui_cancel"):
		cancel_spell_targeting()
		get_viewport().set_input_as_handled()
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_Q:
			_cam_yaw_target -= deg_to_rad(45.0)
		elif kc == KEY_E:
			_cam_yaw_target += deg_to_rad(45.0)

func _on_bus_token_moved(instance_id: String, to_grid: Vector2i) -> void:
	_move_token_visual(instance_id, to_grid)

func _move_token_visual(instance_id: String, to_grid: Vector2i) -> void:
	var tok := get_token(instance_id)
	if tok == null:
		return
	tok.set_grid_pos(to_grid, float(tile_size_px))
	var target_wpos := grid_to_world(to_grid)
	create_tween().tween_property(tok, "position", target_wpos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recompute_reachable()
	_rebuild_tactical_overlays()

func _on_bus_door_toggled(_prop_id: String, _is_open: bool) -> void:
	_recompute_reachable()
	_rebuild_tactical_overlays()

func _on_vitals_changed(actor_id: String) -> void:
	var tok := get_token(actor_id)
	var c := GameState.get_combatant(actor_id)
	if tok != null and not c.is_empty():
		tok.update_hp(int(c["hp"]), int(c["max_hp"]))
		tok.update_temp_hp(int(c.get("temp_hp", 0)))

func _on_turn_changed(_round_num: int, _active_idx: int) -> void:
	var active_id := str(GameState.get_active_combatant().get("id", ""))
	var tok := get_token(active_id)
	if tok != null:
		tok.remaining_speed_ft = tok.base_speed_ft
		_select_token(active_id)
	else:
		_update_token_highlights()
		_rebuild_tactical_overlays()

func _on_conditions_changed(actor_id: String, conditions: Array, exhaustion_level: int) -> void:
	var tok := get_token(actor_id)
	if tok != null:
		tok.update_conditions(conditions, exhaustion_level)

# --- 轻量 2D 投影文字层（仅绘制测距 ft 与悬停角色名，不绘制任何平面棋盘） ---

func _draw_2d_overlay() -> void:
	if _overlay_2d == null or _loader == null or _camera == null:
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return

	if tool_mode == ToolMode.MEASURE and _loader.is_in_bounds(_measure_origin) and _loader.is_in_bounds(_hover_grid):
		var p_from := grid_to_screen_center(_measure_origin)
		var p_to := grid_to_screen_center(_hover_grid)
		var dist_tiles := maxi(absi(_hover_grid.x - _measure_origin.x), absi(_hover_grid.y - _measure_origin.y))
		var dist_ft := dist_tiles * _loader.grid_unit_ft
		var mid := (p_from + p_to) * 0.5 + Vector2(10, -10)
		_overlay_2d.draw_rect(Rect2(mid - Vector2(6, 16), Vector2(62, 22)), Color(0.08, 0.07, 0.06, 0.88), true)
		_overlay_2d.draw_string(font, mid, "%d ft" % dist_ft, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PvttTokens.COL_BRASS_BRIGHT)

	if _loader.is_in_bounds(_hover_grid):
		for tok in tokens_by_id.values():
			if tok is PvttTacticalToken and (tok as PvttTacticalToken).grid_pos == _hover_grid:
				var t := tok as PvttTacticalToken
				var sp := grid_to_screen_center(t.grid_pos) + Vector2(-48, -56)
				var txt := "%s  %d/%d" % [t.token_name, t.hp, t.max_hp]
				_overlay_2d.draw_rect(Rect2(sp - Vector2(6, 15), Vector2(118, 22)), Color(0.08, 0.07, 0.06, 0.88), true)
				_overlay_2d.draw_string(font, sp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PvttTokens.COL_BRASS_BRIGHT)
				break
