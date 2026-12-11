extends Control
class_name PvttTacticalMap
## PVTT 交互式 HD-2D 战术战棋视口（替换 PlaytableHUD 静态底图）
## - 解析并渲染 dnd5r-bg3-hd2d-godot4-v4 JSON（墙体、可点击开关门、窗户、高台、楼梯、元素地表）
## - 绑定 ActionBus.bind_battle_map(self)，实现 5ft 网格移动、测距尺、战争迷雾、LOS 校验
## - 支持 D&D 5r 法术 AoE 范围瞄准预览，并将施法者/目标真实格点坐标回传给 SpellVFXPlayer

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

var _loader: PvttMapV4Loader
var _backdrop_tex: Texture2D
var _biome_tint: Color = Color(1, 1, 1, 0.06)
var tokens_by_id: Dictionary = {} # instance_id -> PvttTacticalToken (ActionBus / CampaignSaveManager 契约)
var current_map_path: String = ""
var view_mode: String = "dm"
var _selected_token_id: String = ""
var _hover_grid: Vector2i = Vector2i(-1, -1)
var _measure_origin: Vector2i = Vector2i(-1, -1)
var _reachable_cells: Dictionary = {} # Vector2i -> int (cost in ft)

# Pending spell targeting state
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
	_spawn_combatanttokens_by_id()
	_select_token(GameState.player_id)
	call_deferred("_layout_alltokens_by_id")
	call_deferred("queue_redraw")

func load_biome(biome_key: String) -> void:
	_loader = PvttMapV4Loader.create_biome_preset(biome_key)
	if PvttTokens.BIOMES.has(biome_key):
		var info: Dictionary = PvttTokens.BIOMES[biome_key]
		if ResourceLoader.exists(str(info["preview"])):
			_backdrop_tex = load(str(info["preview"]))
		_biome_tint = info["tint"]
	_recompute_reachable()
	_layout_alltokens_by_id()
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
	_layout_alltokens_by_id()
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

func get_alltokens_by_id() -> Array[PvttTacticalToken]:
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

# --- 坐标换算 ---

func _get_board_rect() -> Rect2:
	var cols := _loader.map_size.x if _loader != null else 14
	var rows := _loader.map_size.y if _loader != null else 14
	var usable_w := maxf(320.0, size.x - 160.0)
	var usable_h := maxf(240.0, size.y - 310.0)
	var cell := floorf(minf(usable_w / float(cols), usable_h / float(rows)))
	cell = clampf(cell, 28.0, 62.0)
	tile_size_px = int(cell)
	var bw := cell * float(cols)
	var bh := cell * float(rows)
	var ox := (size.x - bw) * 0.5
	var oy := 132.0 + (usable_h - bh) * 0.5
	return Rect2(Vector2(ox, oy), Vector2(bw, bh))

func grid_to_screen_center(gp: Vector2i) -> Vector2:
	var br := _get_board_rect()
	var cell := float(tile_size_px)
	return br.position + Vector2((float(gp.x) + 0.5) * cell, (float(gp.y) + 0.5) * cell)

func screen_to_grid(pos: Vector2) -> Vector2i:
	var br := _get_board_rect()
	if not br.has_point(pos):
		return Vector2i(-1, -1)
	var cell := float(tile_size_px)
	var gx := int(floor((pos.x - br.position.x) / cell))
	var gz := int(floor((pos.y - br.position.y) / cell))
	if _loader != null and not _loader.is_in_bounds(Vector2i(gx, gz)):
		return Vector2i(-1, -1)
	return Vector2i(gx, gz)

# --- 内部同步与布局 ---

func _spawn_combatanttokens_by_id() -> void:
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
	_layout_alltokens_by_id()
	_update_token_highlights()

func _layout_alltokens_by_id() -> void:
	var br := _get_board_rect()
	var cell := float(tile_size_px)
	for tok in tokens_by_id.values():
		if tok is PvttTacticalToken:
			var t := tok as PvttTacticalToken
			var dim := cell * float(t.size_tiles)
			t.custom_minimum_size = Vector2(dim, dim)
			t.size = Vector2(dim, dim)
			t.position = br.position + Vector2(float(t.grid_pos.x) * cell, float(t.grid_pos.y) * cell)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_alltokens_by_id()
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
			cid == _selected_token_id,
			cid == active_id,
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
			hit_ids.append(cid)

	var reactions: Array[String] = []
	if str(act.get("dmg_type", "")) == "火焰":
		var r := maxi(1, int(act.get("aoe_radius_tiles", 1)))
		reactions = _loader.apply_fire_reaction(target_grid, r)

	var caster_screen := get_caster_screen_pos()
	var target_screen := grid_to_screen_center(target_grid)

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

		# SELECT_MOVE: check if clicking near a door with Shift or clicking reachable empty cell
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

		# Move selected token if cell is reachable & unoccupied
		var sel := get_token(_selected_token_id)
		if sel != null and _reachable_cells.has(gp) and gp != sel.grid_pos:
			var occupied := false
			for t in tokens_by_id.values():
				if t is PvttTacticalToken and (t as PvttTacticalToken).grid_pos == gp:
					occupied = true
					break
			if not occupied:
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
	tok.set_grid_pos(to_grid, float(tile_size_px))
	var br := _get_board_rect()
	var target_pos := br.position + Vector2(float(to_grid.x) * float(tile_size_px), float(to_grid.y) * float(tile_size_px))
	create_tween().tween_property(tok, "position", target_pos, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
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

# --- 绘制 HD-2D 底图、v4 建筑/地表/网格/迷雾/AoE 预览 ---

func _draw() -> void:
	# 1. Obsidian void + HD-2D biome backdrop
	draw_rect(Rect2(Vector2.ZERO, size), PvttTokens.COL_OBSIDIAN, true)
	if _backdrop_tex != null:
		var tex_sz := _backdrop_tex.get_size()
		var scale_f := minf(size.x / maxf(1.0, tex_sz.x), size.y / maxf(1.0, tex_sz.y))
		var draw_sz := tex_sz * scale_f
		var draw_pos := (size - draw_sz) * 0.5
		draw_texture_rect(_backdrop_tex, Rect2(draw_pos, draw_sz), false)
	draw_rect(Rect2(Vector2.ZERO, size), _biome_tint, true)

	if _loader == null:
		return

	var br := _get_board_rect()
	var cell := float(tile_size_px)
	var cols := _loader.map_size.x
	var rows := _loader.map_size.y

	# 2. Tactical board frame (subtle walnut vignette + brass trim)
	draw_rect(br, Color(0.07, 0.06, 0.05, 0.28), true)
	draw_rect(br, PvttTokens.COL_BRASS_DIM, false, 2.0)

	# 3. Elevated Decks (v4 decks)
	for deck in _loader.decks:
		var layer := int(deck.get("layer", 1))
		if cutaway_layers and layer > 1:
			continue
		var r := Rect2(
			br.position + Vector2(float(deck.get("x0", 0.0)) * cell, float(deck.get("z0", 0.0)) * cell),
			Vector2((float(deck.get("x1", 1.0)) - float(deck.get("x0", 0.0))) * cell, (float(deck.get("z1", 1.0)) - float(deck.get("z0", 0.0))) * cell)
		)
		var deck_col := Color(0.32, 0.24, 0.16, 0.30) if layer == 1 else Color(0.55, 0.48, 0.36, 0.36)
		draw_rect(r, deck_col, true)
		draw_rect(r, Color(0.85, 0.65, 0.34, 0.55), false, 1.5)

	# 4. Elemental Surfaces (oil / fire / ice / water / steam)
	for gp_var in _loader.surfaces.keys():
		var gp: Vector2i = gp_var
		var stype := str(_loader.surfaces[gp_var])
		var rect := Rect2(br.position + Vector2(float(gp.x) * cell + 2.0, float(gp.y) * cell + 2.0), Vector2(cell - 4.0, cell - 4.0))
		var scol := Color(0.12, 0.10, 0.09, 0.55)
		match stype:
			"fire": scol = Color(0.95, 0.35, 0.10, 0.52)
			"water": scol = Color(0.18, 0.52, 0.78, 0.45)
			"ice": scol = Color(0.62, 0.88, 0.98, 0.45)
			"steam": scol = Color(0.85, 0.88, 0.92, 0.38)
		draw_rect(rect, scol, true)

	# 5. Connectors / Stairs
	for st in _loader.connectors:
		var sx := br.position.x + float(st.get("x", 0.0)) * cell
		var sz := br.position.y + float(st.get("z", 0.0)) * cell
		var sr := Rect2(Vector2(sx - cell * 0.4, sz - cell * 0.4), Vector2(cell * 0.8, cell * 0.8))
		draw_rect(sr, Color(0.55, 0.42, 0.25, 0.55), true)
		for step_i in range(3):
			var ly := sr.position.y + (float(step_i) + 0.5) * (sr.size.y / 3.0)
			draw_line(Vector2(sr.position.x + 3, ly), Vector2(sr.end.x - 3, ly), PvttTokens.COL_BRASS_BRIGHT, 1.5)

	# 6. Reachable movement cells (in SELECT_MOVE mode)
	if tool_mode == ToolMode.SELECT_MOVE and not _reachable_cells.is_empty():
		for gp_var in _reachable_cells.keys():
			var gp: Vector2i = gp_var
			var rect := Rect2(br.position + Vector2(float(gp.x) * cell + 1.5, float(gp.y) * cell + 1.5), Vector2(cell - 3.0, cell - 3.0))
			draw_rect(rect, Color(0.31, 0.55, 0.38, 0.18), true)

	# 7. 5ft Grid Lines
	if show_grid:
		var gcol := Color(0.85, 0.65, 0.34, 0.20)
		for gx in range(cols + 1):
			var x := br.position.x + float(gx) * cell
			draw_line(Vector2(x, br.position.y), Vector2(x, br.end.y), gcol, 1.0)
		for gz in range(rows + 1):
			var y := br.position.y + float(gz) * cell
			draw_line(Vector2(br.position.x, y), Vector2(br.end.x, y), gcol, 1.0)

	# 8. Walls, Doors & Windows (v4 edge geometry)
	for w in _loader.walls:
		var wx := int(w.get("x", 0))
		var wz := int(w.get("z", 0))
		var dir := str(w.get("dir", "n")).to_lower()
		var opening := str(w.get("opening", "none")).to_lower()
		var door_open := bool(w.get("doorOpen", false))
		var p0 := br.position + Vector2(float(wx) * cell, float(wz) * cell)
		var a := p0
		var b := p0
		match dir:
			"n":
				a = p0
				b = p0 + Vector2(cell, 0)
			"s":
				a = p0 + Vector2(0, cell)
				b = p0 + Vector2(cell, cell)
			"w":
				a = p0
				b = p0 + Vector2(0, cell)
			"e":
				a = p0 + Vector2(cell, 0)
				b = p0 + Vector2(cell, cell)
		if opening == "door":
			var dcol := PvttTokens.COL_EMERALD if door_open else PvttTokens.COL_BRASS_BRIGHT
			draw_line(a, b, dcol, 3.0 if door_open else 5.5)
		elif opening == "window":
			draw_line(a, b, PvttTokens.COL_ARCANE, 3.5)
		else:
			draw_line(a, b, Color(0.16, 0.13, 0.10, 0.95), 6.0)
			draw_line(a, b, PvttTokens.COL_BRASS_DIM, 2.0)

	# 9. Fog of War (LOS from selected ally token)
	if show_fog:
		var origin_tok := get_token(_selected_token_id)
		var origin_gp := origin_tok.grid_pos if origin_tok != null else Vector2i(4, 9)
		for gx in range(cols):
			for gz in range(rows):
				var gp := Vector2i(gx, gz)
				if not _loader.has_line_of_sight(origin_gp, gp):
					var frect := Rect2(br.position + Vector2(float(gx) * cell, float(gz) * cell), Vector2(cell, cell))
					draw_rect(frect, Color(0.05, 0.04, 0.03, 0.72), true)

	# 10. Spell AoE Targeting Preview
	if tool_mode == ToolMode.SPELL_TARGET and not _pending_aoe_cells.is_empty():
		var is_harm := str(_pending_spell_action.get("kind", "")) in ["save", "attack", "auto"]
		var fill_col := Color(0.72, 0.23, 0.23, 0.34) if is_harm else Color(0.34, 0.71, 0.83, 0.34)
		var border_col := PvttTokens.COL_CRIMSON if is_harm else PvttTokens.COL_ARCANE
		for gp in _pending_aoe_cells:
			var arect := Rect2(br.position + Vector2(float(gp.x) * cell + 1.0, float(gp.y) * cell + 1.0), Vector2(cell - 2.0, cell - 2.0))
			draw_rect(arect, fill_col, true)
			draw_rect(arect, border_col, false, 1.5)

	# 11. Hover Cell Highlight & 5ft Measure Line
	if _loader.is_in_bounds(_hover_grid):
		var hrect := Rect2(br.position + Vector2(float(_hover_grid.x) * cell, float(_hover_grid.y) * cell), Vector2(cell, cell))
		draw_rect(hrect, PvttTokens.COL_BRASS_BRIGHT, false, 2.0)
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
