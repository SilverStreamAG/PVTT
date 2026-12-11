extends Control
class_name PvttTacticalMap
## PVTT 2D 45° 等距像素战棋视口（精准对齐 HD-2D 四生态正交等距渲染图）
## - 使用与 hd2d-map-toolkit 完全一致的 45° 正交投影公式，让 5ft 菱形网格、门窗墙体、高台、元素地表与底图严丝合缝
## - 绑定 ActionBus.bind_battle_map(self)，支持全身动画像素 Token 移动、Shift+左键开关门、测距尺、LOS 动态迷雾与 AoE 瞄准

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

# Exact orthographic camera basis matching hd2d-map-toolkit (1280x760, angle=PI/4, elev=PI/4.8, frustum=11.4, target=(7,0.4,7))
const ISO_ORIGIN_N := Vector2(640.0 / 1280.0, -0.6 / 760.0)
const ISO_STEP_X_N := Vector2((1300.0 - 640.0) / 14.0 / 1280.0, (401.2 + 0.6) / 14.0 / 760.0)
const ISO_STEP_Z_N := Vector2((-20.0 - 640.0) / 14.0 / 1280.0, (401.2 + 0.6) / 14.0 / 760.0)

var tile_size_px: int = 54
var show_grid: bool = true
var show_fog: bool = false
var cutaway_layers: bool = false
var tool_mode: int = ToolMode.SELECT_MOVE

var tokens_by_id: Dictionary = {} # instance_id -> PvttTacticalToken (ActionBus / CampaignSaveManager 契约)
var current_map_path: String = ""
var view_mode: String = "dm"

var _loader: PvttMapV4Loader
var _backdrop_tex: Texture2D
var _biome_tint: Color = Color(1, 1, 1, 0.04)
var _selected_token_id: String = ""
var _hover_grid: Vector2i = Vector2i(-1, -1)
var _measure_origin: Vector2i = Vector2i(-1, -1)
var _reachable_cells: Dictionary = {} # Vector2i -> int (cost in ft)
var _pending_spell_action: Dictionary = {}
var _pending_aoe_cells: Array[Vector2i] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false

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
	call_deferred("_layout_all_tokens")
	call_deferred("queue_redraw")

func load_biome(biome_key: String) -> void:
	_loader = PvttMapV4Loader.create_biome_preset(biome_key)
	current_map_path = ""
	if PvttTokens.BIOMES.has(biome_key):
		var info: Dictionary = PvttTokens.BIOMES[biome_key]
		if ResourceLoader.exists(str(info["preview"])):
			_backdrop_tex = load(str(info["preview"]))
		_biome_tint = info["tint"]
	_recompute_reachable()
	_layout_all_tokens()
	queue_redraw()

func load_v4_json_file(path: String) -> bool:
	var loaded := PvttMapV4Loader.load_from_file(path)
	if loaded == null:
		return false
	_loader = loaded
	current_map_path = path
	if PvttTokens.BIOMES.has(_loader.biome):
		var info: Dictionary = PvttTokens.BIOMES[_loader.biome]
		if ResourceLoader.exists(str(info["preview"])):
			_backdrop_tex = load(str(info["preview"]))
		_biome_tint = info["tint"]
	_recompute_reachable()
	_layout_all_tokens()
	queue_redraw()
	return true

func set_tool_mode(mode: int) -> void:
	if tool_mode == ToolMode.SPELL_TARGET and mode != ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
		_pending_aoe_cells.clear()
	tool_mode = mode
	if mode == ToolMode.MEASURE:
		var sel := get_token(_selected_token_id)
		_measure_origin = sel.grid_pos if sel != null else Vector2i(4, 9)
	queue_redraw()

func toggle_grid() -> bool:
	show_grid = not show_grid
	queue_redraw()
	return show_grid

func toggle_fog() -> bool:
	show_fog = not show_fog
	queue_redraw()
	return show_fog

func toggle_cutaway() -> bool:
	cutaway_layers = not cutaway_layers
	queue_redraw()
	return cutaway_layers

func begin_spell_targeting(action_data: Dictionary) -> void:
	_pending_spell_action = action_data.duplicate(true)
	tool_mode = ToolMode.SPELL_TARGET
	_update_aoe_preview()
	queue_redraw()

func cancel_spell_targeting() -> void:
	if tool_mode == ToolMode.SPELL_TARGET:
		_pending_spell_action.clear()
		_pending_aoe_cells.clear()
		tool_mode = ToolMode.SELECT_MOVE
		_update_token_highlights()
		spell_target_cancelled.emit()
		queue_redraw()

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
	queue_redraw()

func get_caster_screen_pos(actor_id: String = "") -> Vector2:
	var id := actor_id if not actor_id.is_empty() else str(GameState.get_active_combatant().get("id", GameState.player_id))
	var tok := get_token(id)
	if tok != null:
		return grid_to_screen_center(tok.grid_pos)
	return size * 0.5

# --- 45° 等距投影坐标换算（严丝合缝贴合 1280x760 HD-2D 底图） ---

func _get_backdrop_rect() -> Rect2:
	var tex_sz := _backdrop_tex.get_size() if _backdrop_tex != null else Vector2(1280.0, 760.0)
	var scale_f := minf(maxf(1.0, size.x) / maxf(1.0, tex_sz.x), maxf(1.0, size.y) / maxf(1.0, tex_sz.y))
	var draw_sz := tex_sz * scale_f
	var draw_pos := (size - draw_sz) * 0.5
	return Rect2(draw_pos, draw_sz)

func _iso_corner(gx: float, gz: float) -> Vector2:
	var br := _get_backdrop_rect()
	var n := ISO_ORIGIN_N + ISO_STEP_X_N * gx + ISO_STEP_Z_N * gz
	return br.position + Vector2(n.x * br.size.x, n.y * br.size.y)

func _iso_diamond(gx: int, gz: int, inset: float = 0.0) -> PackedVector2Array:
	return PackedVector2Array([
		_iso_corner(float(gx) + inset, float(gz) + inset),
		_iso_corner(float(gx + 1) - inset, float(gz) + inset),
		_iso_corner(float(gx + 1) - inset, float(gz + 1) - inset),
		_iso_corner(float(gx) + inset, float(gz + 1) - inset),
	])

func grid_to_screen_center(gp: Vector2i) -> Vector2:
	return _iso_corner(float(gp.x) + 0.5, float(gp.y) + 0.5)

func screen_to_grid(pos: Vector2) -> Vector2i:
	if _loader == null:
		return Vector2i(-1, -1)
	var br := _get_backdrop_rect()
	if br.size.x <= 1.0 or br.size.y <= 1.0:
		return Vector2i(-1, -1)
	var rel := Vector2((pos.x - br.position.x) / br.size.x, (pos.y - br.position.y) / br.size.y) - ISO_ORIGIN_N
	var det := ISO_STEP_X_N.x * ISO_STEP_Z_N.y - ISO_STEP_X_N.y * ISO_STEP_Z_N.x
	if absf(det) < 0.0000001:
		return Vector2i(-1, -1)
	var gx_f := (rel.x * ISO_STEP_Z_N.y - rel.y * ISO_STEP_Z_N.x) / det
	var gz_f := (ISO_STEP_X_N.x * rel.y - ISO_STEP_X_N.y * rel.x) / det
	var gp := Vector2i(int(floor(gx_f)), int(floor(gz_f)))
	if not _loader.is_in_bounds(gp):
		return Vector2i(-1, -1)
	return gp

# --- 内部同步与布局 ---

func _spawn_combatant_tokens() -> void:
	for ch in get_children():
		if ch is PvttTacticalToken:
			remove_child(ch)
			ch.queue_free()
	tokens_by_id.clear()

	for c in GameState.combatants:
		var cid := str(c["id"])
		var spawn_gp: Vector2i = DEFAULT_SPAWNS.get(cid, Vector2i(6, 7))
		var tok := PvttTacticalToken.new()
		tok.setup_from_combatant(c, spawn_gp, float(tile_size_px))
		tok.clicked.connect(_on_token_clicked)
		add_child(tok)
		tokens_by_id[cid] = tok
	_layout_all_tokens()
	_update_token_highlights()

func _layout_all_tokens() -> void:
	var cell_px := _iso_corner(1.0, 0.0).distance_to(_iso_corner(0.0, 0.0))
	tile_size_px = maxi(32, int(round(cell_px * 1.15)))
	for tok in tokens_by_id.values():
		if tok is PvttTacticalToken:
			var t := tok as PvttTacticalToken
			var dim := float(tile_size_px) * 1.15
			t.custom_minimum_size = Vector2(dim, dim)
			t.size = Vector2(dim, dim)
			t._layout_sprite()
			var cpos := grid_to_screen_center(t.grid_pos)
			t.position = cpos - Vector2(dim * 0.5, dim * 0.74)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_all_tokens()
		queue_redraw()

func _on_token_clicked(token_id: String) -> void:
	if tool_mode == ToolMode.SPELL_TARGET:
		var tok := get_token(token_id)
		if tok != null:
			_hover_grid = tok.grid_pos
			_update_aoe_preview()
			_confirm_spell_target()
		return
	_select_token(token_id)

func _select_token(token_id: String) -> void:
	if not tokens_by_id.has(token_id):
		return
	_selected_token_id = token_id
	var tok := get_token(token_id)
	if tok != null and tool_mode == ToolMode.MEASURE:
		_measure_origin = tok.grid_pos
	_recompute_reachable()
	_update_token_highlights()
	token_selected.emit(token_id)
	queue_redraw()

func _update_token_highlights() -> void:
	var active_id := str(GameState.get_active_combatant().get("id", ""))
	var target_set: Dictionary = {}
	if tool_mode == ToolMode.SPELL_TARGET:
		for cell in _pending_aoe_cells:
			target_set[cell] = true
	for cid in tokens_by_id.keys():
		var tok: PvttTacticalToken = tokens_by_id[cid]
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
		var tok: PvttTacticalToken = tokens_by_id[cid]
		if cell_set.has(tok.grid_pos):
			hit_ids.append(str(cid))

	var reactions: Array[String] = []
	if str(act.get("dmg_type", "")) == "火焰":
		var r := maxi(1, int(act.get("aoe_radius_tiles", 1)))
		reactions = _loader.apply_fire_reaction(target_grid, r)

	var caster_screen := get_caster_screen_pos()
	var target_screen := grid_to_screen_center(target_grid)

	var active_tok := get_token(str(GameState.get_active_combatant().get("id", GameState.player_id)))
	if active_tok != null:
		active_tok.play_anim("attack", target_screen.x - caster_screen.x)

	_pending_spell_action.clear()
	_pending_aoe_cells.clear()
	tool_mode = ToolMode.SELECT_MOVE
	_update_token_highlights()
	queue_redraw()
	spell_target_confirmed.emit(act, caster_screen, target_screen, target_grid, hit_ids, reactions)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var gp := screen_to_grid((event as InputEventMouseMotion).position)
		if gp != _hover_grid:
			_hover_grid = gp
			if tool_mode == ToolMode.SPELL_TARGET:
				_update_aoe_preview()
			queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if tool_mode == ToolMode.SPELL_TARGET:
				cancel_spell_targeting()
				accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var gp := screen_to_grid(mb.position)
		if _loader == null or not _loader.is_in_bounds(gp):
			return

		if tool_mode == ToolMode.SPELL_TARGET:
			_hover_grid = gp
			_update_aoe_preview()
			_confirm_spell_target()
			accept_event()
			return

		if tool_mode == ToolMode.MEASURE:
			_measure_origin = gp
			queue_redraw()
			accept_event()
			return

		if mb.shift_pressed:
			var door := _loader.toggle_door_near(gp)
			if not door.is_empty():
				var is_open := bool(door.get("doorOpen", false))
				if ActionBus != null:
					ActionBus.dispatch({
						"type": "TOGGLE_DOOR",
						"prop_id": "door_%d_%d" % [int(door["x"]), int(door["z"])],
						"is_open": is_open,
					})
				_recompute_reachable()
				queue_redraw()
				accept_event()
				return

		var sel := get_token(_selected_token_id)
		if sel != null and _reachable_cells.has(gp) and gp != sel.grid_pos:
			if not _is_cell_occupied_by_other(gp, sel.instance_id):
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
				accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if tool_mode == ToolMode.SPELL_TARGET and event.is_action_pressed("ui_cancel"):
		cancel_spell_targeting()
		get_viewport().set_input_as_handled()

func _on_bus_token_moved(instance_id: String, to_grid: Vector2i) -> void:
	_move_token_visual(instance_id, to_grid)

func _move_token_visual(instance_id: String, to_grid: Vector2i) -> void:
	var tok := get_token(instance_id)
	if tok == null:
		return
	var old_screen := grid_to_screen_center(tok.grid_pos)
	var new_screen := grid_to_screen_center(to_grid)
	tok.play_anim("walk", new_screen.x - old_screen.x)
	tok.set_grid_pos(to_grid, float(tile_size_px))
	var target_pos := new_screen - Vector2(tok.size.x * 0.5, tok.size.y * 0.74)
	var tw := create_tween()
	tw.tween_property(tok, "position", target_pos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.finished.connect(func(): tok.play_anim("idle"))
	_recompute_reachable()
	queue_redraw()

func _on_bus_door_toggled(_prop_id: String, _is_open: bool) -> void:
	_recompute_reachable()
	queue_redraw()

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
		queue_redraw()

func _on_conditions_changed(actor_id: String, conditions: Array, exhaustion_level: int) -> void:
	var tok := get_token(actor_id)
	if tok != null:
		tok.update_conditions(conditions, exhaustion_level)

# --- 等距绘制：HD-2D 底图 + 45° 菱形网格 / 地表 / 门窗 / 迷雾 / AoE ---

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PvttTokens.COL_OBSIDIAN, true)
	if _backdrop_tex != null:
		draw_texture_rect(_backdrop_tex, _get_backdrop_rect(), false)
	draw_rect(Rect2(Vector2.ZERO, size), _biome_tint, true)

	if _loader == null:
		return

	var cols := _loader.map_size.x
	var rows := _loader.map_size.y

	# 1. Elemental Surfaces (isometric diamonds)
	for gp_var in _loader.surfaces.keys():
		var gp: Vector2i = gp_var
		var stype := str(_loader.surfaces[gp_var])
		var scol := Color(0.12, 0.10, 0.09, 0.42)
		match stype:
			"fire": scol = Color(0.95, 0.35, 0.10, 0.48)
			"water": scol = Color(0.18, 0.52, 0.78, 0.40)
			"ice": scol = Color(0.62, 0.88, 0.98, 0.40)
			"steam": scol = Color(0.85, 0.88, 0.92, 0.35)
		draw_colored_polygon(_iso_diamond(gp.x, gp.y, 0.06), scol)

	# 2. Reachable 5ft Movement Cells (isometric emerald diamonds)
	if tool_mode == ToolMode.SELECT_MOVE and not _reachable_cells.is_empty():
		for gp_var in _reachable_cells.keys():
			var gp: Vector2i = gp_var
			draw_colored_polygon(_iso_diamond(gp.x, gp.y, 0.06), Color(0.31, 0.55, 0.38, 0.22))

	# 3. 5ft Isometric Grid Lines
	if show_grid:
		var gcol := Color(0.85, 0.65, 0.34, 0.22)
		for gx in range(cols + 1):
			draw_line(_iso_corner(float(gx), 0.0), _iso_corner(float(gx), float(rows)), gcol, 1.0, true)
		for gz in range(rows + 1):
			draw_line(_iso_corner(0.0, float(gz)), _iso_corner(float(cols), float(gz)), gcol, 1.0, true)

	# 4. Interactive Doors & Windows (drawn along isometric tile edges)
	for w in _loader.walls:
		var wx := int(w.get("x", 0))
		var wz := int(w.get("z", 0))
		var dir := str(w.get("dir", "n")).to_lower()
		var opening := str(w.get("opening", "none")).to_lower()
		if opening == "none":
			continue
		var door_open := bool(w.get("doorOpen", false))
		var a := _iso_corner(float(wx), float(wz))
		var b := _iso_corner(float(wx + 1), float(wz))
		match dir:
			"s":
				a = _iso_corner(float(wx), float(wz + 1))
				b = _iso_corner(float(wx + 1), float(wz + 1))
			"w":
				a = _iso_corner(float(wx), float(wz))
				b = _iso_corner(float(wx), float(wz + 1))
			"e":
				a = _iso_corner(float(wx + 1), float(wz))
				b = _iso_corner(float(wx + 1), float(wz + 1))
		if opening == "door":
			var dcol := PvttTokens.COL_EMERALD if door_open else PvttTokens.COL_BRASS_BRIGHT
			draw_line(a, b, dcol, 2.5 if door_open else 4.5, true)
		elif opening == "window":
			draw_line(a, b, PvttTokens.COL_ARCANE, 3.0, true)

	# 5. Fog of War (LOS-blocked isometric diamonds)
	if show_fog:
		var origin_tok := get_token(_selected_token_id)
		var origin_gp := origin_tok.grid_pos if origin_tok != null else Vector2i(4, 9)
		for gx in range(cols):
			for gz in range(rows):
				var gp := Vector2i(gx, gz)
				if not _loader.has_line_of_sight(origin_gp, gp):
					draw_colored_polygon(_iso_diamond(gx, gz, 0.0), Color(0.05, 0.04, 0.03, 0.72))

	# 6. Spell AoE Targeting Preview (isometric diamonds)
	if tool_mode == ToolMode.SPELL_TARGET and not _pending_aoe_cells.is_empty():
		var is_harm := str(_pending_spell_action.get("kind", "")) in ["save", "attack", "auto"]
		var fill_col := Color(0.72, 0.23, 0.23, 0.36) if is_harm else Color(0.34, 0.71, 0.83, 0.36)
		var border_col := PvttTokens.COL_CRIMSON if is_harm else PvttTokens.COL_ARCANE
		for gp in _pending_aoe_cells:
			var pts := _iso_diamond(gp.x, gp.y, 0.04)
			draw_colored_polygon(pts, fill_col)
			pts.append(pts[0])
			draw_polyline(pts, border_col, 1.5, true)

	# 7. Hover Isometric Diamond & 5ft Measure Line
	if _loader.is_in_bounds(_hover_grid):
		var hpts := _iso_diamond(_hover_grid.x, _hover_grid.y, 0.02)
		hpts.append(hpts[0])
		draw_polyline(hpts, PvttTokens.COL_BRASS_BRIGHT, 2.0, true)
		if tool_mode == ToolMode.MEASURE and _loader.is_in_bounds(_measure_origin):
			var p_from := grid_to_screen_center(_measure_origin)
			var p_to := grid_to_screen_center(_hover_grid)
			draw_line(p_from, p_to, PvttTokens.COL_BRASS_BRIGHT, 2.5, true)
			var dist_tiles := maxi(absi(_hover_grid.x - _measure_origin.x), absi(_hover_grid.y - _measure_origin.y))
			var dist_ft := dist_tiles * _loader.grid_unit_ft
			var mid := (p_from + p_to) * 0.5 + Vector2(8, -8)
			var font := ThemeDB.fallback_font
			if font != null:
				draw_string(font, mid, "%d ft" % dist_ft, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PvttTokens.COL_BRASS_BRIGHT)
