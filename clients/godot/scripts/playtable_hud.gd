extends Control
class_name PlaytableHUD
## PVTT 跑团主桌面 HUD（BG3 × HD-2D 鎏金微缩沙盘 + 交互式 5ft 战棋视口 + Dice So Nice 3D 物理掷骰联动）
## 所有角色生命值、法术位、先攻回合、优劣势与生态状态均由 GameState Autoload 统一管理并双向同步。

signal back_to_hall_requested()
signal open_grimoire_requested()
signal dice_theme_cycle_requested()

var _tactical_map: PvttTacticalMap
var _map_file_dialog: FileDialog
var _vfx_player: SpellVFXPlayer
var _scene_title_lbl: Label
var _round_lbl: Label
var _init_cards: Array[PanelContainer] = []
var _init_hp_bars: Dictionary = {}
var _log_vbox: VBoxContainer
var _log_scroll: ScrollContainer
var _log_drawer: PanelContainer
var _btn_toggle_drawer: Button
var _adv_btn: Button
var _dice_theme_btn: Button
var _hp_lbl: Label
var _move_lbl: Label
var _ac_lbl: Label
var _spell_gem_row: HBoxContainer
var _tool_buttons: Array[Button] = []
var _ai_toggle_btn: Button
var _biome_opt: OptionButton
var _sprite_opt: OptionButton
var _econ_action_lbl: Label
var _econ_bonus_lbl: Label
var _econ_react_lbl: Label

var _drawer_open: bool = true
var ai_enemy_turns_enabled: bool = true
var _ai_turn_in_progress: bool = false

const HOTBAR_ACTIONS := [
	{"name": "巨剑挥砍", "icon": "res://assets/ui/combat/act_slash.png", "econ": "action", "kind": "attack", "hit": 6, "dmg": [2, 6, 3], "dmg_type": "挥砍", "slot": 0, "targeted": true, "aoe_shape": "single", "aoe_radius_tiles": 0},
	{"name": "回避格挡", "icon": "res://assets/ui/combat/act_shield.png", "econ": "action", "kind": "buff", "buff_id": "dodge", "desc": "采取回避动作，直至下回合开始前针对你的攻击具有劣势", "slot": 0},
	{"name": "疾走 Dash", "icon": "res://assets/ui/combat/act_dash.png", "econ": "action", "kind": "buff", "buff_id": "dash", "desc": "本回合额外获得 30 ft 移动力", "slot": 0},
	{"name": "撤离", "icon": "res://assets/ui/combat/act_disengage.png", "econ": "action", "kind": "buff", "buff_id": "disengage", "desc": "本回合移动不会引发借机攻击", "slot": 0},
	{"name": "治疗药水", "icon": "res://assets/ui/combat/act_potion.png", "econ": "bonus", "kind": "heal", "dmg": [2, 4, 2], "slot": 0},
	{"name": "火球术", "vfx_id": "fireball", "icon": "res://assets/ui/combat/spell_fireball.png", "econ": "action", "kind": "save", "save_stat": "DEX", "dc": 15, "dmg": [8, 6, 0], "dmg_type": "火焰", "slot": 2, "targeted": true, "aoe_shape": "sphere", "aoe_radius_tiles": 4},
	{"name": "魔法飞弹", "vfx_id": "magic_missile", "icon": "res://assets/ui/combat/spell_magic_missile.png", "econ": "action", "kind": "auto", "dmg": [3, 4, 3], "dmg_type": "力场", "slot": 1, "targeted": true, "aoe_shape": "single", "aoe_radius_tiles": 0},
	{"name": "护盾术", "vfx_id": "shield", "icon": "res://assets/ui/combat/spell_shield.png", "econ": "reaction", "kind": "buff", "buff_id": "shield", "desc": "反应施法：直至下回合开始前 AC +5", "slot": 1},
	{"name": "治愈真言", "vfx_id": "healing_word", "icon": "res://assets/ui/combat/spell_cure_wounds.png", "econ": "bonus", "kind": "heal", "dmg": [1, 4, 3], "slot": 1, "targeted": true, "aoe_shape": "single", "aoe_radius_tiles": 0},
	{"name": "至圣斩", "vfx_id": "divine_smite", "icon": "res://assets/ui/combat/spell_divine_smite.png", "econ": "bonus", "kind": "auto", "dmg": [2, 8, 0], "dmg_type": "光耀", "slot": 1, "targeted": true, "aoe_shape": "single", "aoe_radius_tiles": 0},
	{"name": "祝福术", "vfx_id": "bless", "icon": "res://assets/ui/combat/spell_bless.png", "econ": "action", "kind": "buff", "buff_id": "bless", "concentration": true, "desc": "所有友方攻击检定与豁免 +1d4（专注）", "slot": 1},
	{"name": "燃烧之手", "vfx_id": "burning_hands", "icon": "res://assets/ui/combat/act_scroll.png", "econ": "action", "kind": "save", "save_stat": "DEX", "dc": 14, "dmg": [3, 6, 0], "dmg_type": "火焰", "slot": 1, "targeted": true, "aoe_shape": "cone", "aoe_radius_tiles": 3},
	{"name": "火焰箭", "vfx_id": "fire_bolt", "icon": "res://assets/ui/combat/spell_fire_bolt.png", "econ": "action", "kind": "attack", "hit": 6, "dmg": [1, 10, 0], "dmg_type": "火焰", "slot": 0, "targeted": true, "aoe_shape": "single", "aoe_radius_tiles": 0},
	{"name": "闪电束", "vfx_id": "lightning_bolt", "icon": "res://assets/ui/combat/spell_thunderwave.png", "econ": "action", "kind": "save", "save_stat": "DEX", "dc": 15, "dmg": [6, 6, 0], "dmg_type": "闪电", "slot": 2, "targeted": true, "aoe_shape": "line", "aoe_radius_tiles": 8},
	{"name": "雷鸣波", "vfx_id": "thunderwave", "icon": "res://assets/ui/combat/act_search.png", "econ": "action", "kind": "save", "save_stat": "CON", "dc": 14, "dmg": [2, 8, 0], "dmg_type": "雷鸣", "slot": 1, "targeted": true, "aoe_shape": "cube", "aoe_radius_tiles": 1},
	{"name": "纠缠术", "vfx_id": "entangle", "icon": "res://assets/ui/combat/act_stealth.png", "econ": "action", "kind": "save", "save_stat": "STR", "dc": 14, "dmg": [0, 0, 0], "dmg_type": "控制", "apply_cond": "restrained", "concentration": true, "slot": 1, "targeted": true, "aoe_shape": "zone", "aoe_radius_tiles": 1},
]

func _ready() -> void:
	_build_ui()
	_apply_biome_visuals(GameState.current_biome)
	_refresh_initiative_highlight()
	_refresh_player_vitals()
	_refresh_spell_gems()
	_refresh_adv_button()

	PvttTokens.log_roll_requested.connect(_append_log_card)
	GameState.biome_changed.connect(_apply_biome_visuals)
	GameState.turn_changed.connect(_on_turn_changed)
	GameState.adv_mode_changed.connect(_on_adv_mode_changed)
	GameState.vitals_changed.connect(_on_vitals_changed)
	GameState.spell_slots_changed.connect(_on_spell_slots_changed)
	GameState.action_economy_changed.connect(_on_action_economy_changed)
	GameState.spell_vfx_requested.connect(_on_spell_vfx_requested)

	if ActionBus != null and not ActionBus.token_moved.is_connected(_on_bus_token_moved):
		ActionBus.token_moved.connect(_on_bus_token_moved)

	var cstats := GameState.get_compendium_stats()
	_append_log_card(
		"系统",
		"D&D 5r 战棋桌面与 3D 骰盘已就绪",
		"已载入 [b]%d[/b] 法术、[b]%d[/b] 怪物、[b]%d[/b] 职业。左键选中/移动 Token，[b]Shift+左键[/b] 开关门，点击技能可在 5ft 网格瞄准释放 AoE 法术。" % [
			int(cstats.get("spells", 0)),
			int(cstats.get("monsters", 0)),
			int(cstats.get("classes", 0)),
		],
		"#D8A657",
	)

func set_biome(biome_key: String) -> void:
	GameState.set_biome(biome_key)

func _apply_biome_visuals(biome_key: String) -> void:
	if not PvttTokens.BIOMES.has(biome_key):
		return
	var info: Dictionary = PvttTokens.BIOMES[biome_key]
	if _tactical_map != null:
		_tactical_map.load_biome(biome_key)
	if _scene_title_lbl:
		_scene_title_lbl.text = str(info["title"])
	if _biome_opt != null:
		var keys: Array[String] = ["tavern", "dungeon", "forest", "desert", "forge_town", "snow_polar", "arcane_temple", "volcano_planar"]
		var idx := keys.find(biome_key)
		if idx >= 0 and _biome_opt.selected != idx:
			_biome_opt.select(idx)

func set_dice_theme_label(theme_name: String) -> void:
	if _dice_theme_btn:
		_dice_theme_btn.text = "骰肤：" + theme_name

func _build_ui() -> void:
	_tactical_map = PvttTacticalMap.new()
	_tactical_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tactical_map.spell_target_confirmed.connect(_on_spell_target_confirmed)
	_tactical_map.spell_target_cancelled.connect(_on_spell_target_cancelled)
	_tactical_map.token_selected.connect(_on_token_selected)
	add_child(_tactical_map)

	_vfx_player = SpellVFXPlayer.new()
	_vfx_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vfx_player.bind_shake_target(_tactical_map)
	add_child(_vfx_player)

	_map_file_dialog = FileDialog.new()
	_map_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_map_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_map_file_dialog.title = "载入 dnd5r-bg3-hd2d-godot4-v4 地图 JSON"
	_map_file_dialog.filters = PackedStringArray(["*.json ; HD-2D v4 Tactical Map JSON"])
	_map_file_dialog.file_selected.connect(_on_v4_map_file_selected)
	add_child(_map_file_dialog)

	_build_responsive_top_bar()
	_build_left_tool_rail()
	_build_right_log_drawer()
	_build_bottom_hotbar()

func _build_responsive_top_bar() -> void:
	# 响应式顶部安全区容器：无论 1280x720 / 1600x900 / 1920x1080 / 2560x1440 均自适应不重叠
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_theme_constant_override("margin_left", 12)
	top_margin.add_theme_constant_override("margin_right", 12)
	top_margin.add_theme_constant_override("margin_top", 10)
	add_child(top_margin)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	top_margin.add_child(top_row)

	# --- TOP LEFT: 紧凑场景与轮次胶囊 ---
	var tl_panel := PanelContainer.new()
	tl_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tl_panel.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.92), PvttTokens.COL_BRASS_DIM, 2, 4, 8))
	top_row.add_child(tl_panel)

	var tl_h := HBoxContainer.new()
	tl_h.add_theme_constant_override("separation", 8)
	tl_panel.add_child(tl_h)
	tl_h.add_child(PvttTokens.make_pixel_icon("res://assets/ui/badges/logo_pvtt.png", Vector2(30, 30)))

	var tl_v := VBoxContainer.new()
	tl_v.add_theme_constant_override("separation", 0)
	_scene_title_lbl = Label.new()
	_scene_title_lbl.text = "咆哮壁炉酒馆"
	_scene_title_lbl.add_theme_font_size_override("font_size", 13)
	_scene_title_lbl.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	tl_v.add_child(_scene_title_lbl)
	_round_lbl = Label.new()
	_round_lbl.text = "第 1 轮 · 奥德里克"
	_round_lbl.add_theme_font_size_override("font_size", 11)
	_round_lbl.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	tl_v.add_child(_round_lbl)
	tl_h.add_child(tl_v)

	var btn_hall := Button.new()
	btn_hall.text = "大厅"
	btn_hall.custom_minimum_size = Vector2(46, 28)
	btn_hall.add_theme_font_size_override("font_size", 11)
	btn_hall.pressed.connect(func(): back_to_hall_requested.emit())
	tl_h.add_child(btn_hall)

	# --- TOP CENTER: 弹性居中紧凑先攻条 ---
	var center_wrap := CenterContainer.new()
	center_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_wrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	center_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(center_wrap)

	var init_panel := PanelContainer.new()
	init_panel.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.94), PvttTokens.COL_BRASS, 2, 5, 6))
	center_wrap.add_child(init_panel)

	var init_h := HBoxContainer.new()
	init_h.alignment = BoxContainer.ALIGNMENT_CENTER
	init_h.add_theme_constant_override("separation", 6)
	init_panel.add_child(init_h)

	for c in GameState.combatants:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(66, 62)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		card.add_child(v)

		var p_icon := PvttTokens.make_pixel_icon(c["portrait"], Vector2(34, 34))
		p_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(p_icon)

		var n_lbl := Label.new()
		n_lbl.text = str(c["name"]).left(4)
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n_lbl.add_theme_font_size_override("font_size", 10)
		v.add_child(n_lbl)

		var hp_bar := ProgressBar.new()
		hp_bar.value = float(c["hp"]) / float(c["max_hp"]) * 100.0
		hp_bar.show_percentage = false
		hp_bar.custom_minimum_size = Vector2(54, 4)
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = PvttTokens.COL_EMERALD if c["ally"] else PvttTokens.COL_CRIMSON
		hp_bar.add_theme_stylebox_override("fill", fsb)
		v.add_child(hp_bar)
		_init_hp_bars[c["id"]] = hp_bar

		var cid_click: String = str(c["id"])
		card.tooltip_text = "%s（先攻 %d · HP %d/%d）" % [str(c["name"]), int(c["init"]), int(c["hp"]), int(c["max_hp"])]
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				if _tactical_map != null:
					_tactical_map.select_token_by_id(cid_click)
		)
		init_h.add_child(card)
		_init_cards.append(card)

	# --- TOP RIGHT: 紧凑系统与场景工具胶囊 ---
	var tr_panel := PanelContainer.new()
	tr_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tr_panel.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.92), PvttTokens.COL_BRASS_DIM, 2, 4, 6))
	top_row.add_child(tr_panel)

	var tr_h := HBoxContainer.new()
	tr_h.add_theme_constant_override("separation", 5)
	tr_panel.add_child(tr_h)

	_biome_opt = OptionButton.new()
	_biome_opt.custom_minimum_size = Vector2(82, 32)
	_biome_opt.add_theme_font_size_override("font_size", 11)
	_biome_opt.tooltip_text = "切换内置生态战棋场景"
	var biome_keys: Array[String] = ["tavern", "dungeon", "forest", "desert", "forge_town", "snow_polar", "arcane_temple", "volcano_planar"]
	var biome_names: Array[String] = ["酒馆", "地牢", "森林", "沙漠", "锻造镇", "极地雪原", "奥术圣殿", "熔岩星界"]
	for i in range(biome_keys.size()):
		_biome_opt.add_item(biome_names[i], i)
	_biome_opt.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < biome_keys.size():
			set_biome(biome_keys[idx])
	)
	tr_h.add_child(_biome_opt)

	_sprite_opt = OptionButton.new()
	_sprite_opt.custom_minimum_size = Vector2(96, 32)
	_sprite_opt.add_theme_font_size_override("font_size", 11)
	_sprite_opt.tooltip_text = "切换当前选中角色的 HD-2D 职业男女模型"
	for i in range(PvttTacticalToken.CLASS_SPRITE_CATALOG.size()):
		_sprite_opt.add_item(str(PvttTacticalToken.CLASS_SPRITE_CATALOG[i]["label"]), i)
	_sprite_opt.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < PvttTacticalToken.CLASS_SPRITE_CATALOG.size():
			var entry: Dictionary = PvttTacticalToken.CLASS_SPRITE_CATALOG[idx]
			var tok := _get_acting_token()
			if tok != null and tok.set_sprite_sheet(str(entry["path"])):
				tok.play_attack_anim()
				_append_log_card(tok.display_name, "切换模型", "已切换为 [b]%s[/b]（8帧 HD-2D 像素模型）。" % str(entry["label"]), "#D8A657")
	)
	tr_h.add_child(_sprite_opt)

	var btn_import := Button.new()
	btn_import.text = "v4地图"
	btn_import.tooltip_text = "导入 HD-2D 地编导出的 v4 地图 JSON"
	btn_import.custom_minimum_size = Vector2(58, 32)
	btn_import.add_theme_font_size_override("font_size", 11)
	btn_import.pressed.connect(func():
		if _map_file_dialog != null:
			_map_file_dialog.popup_centered_ratio(0.6)
	)
	tr_h.add_child(btn_import)

	_ai_toggle_btn = Button.new()
	_ai_toggle_btn.text = "AI:开"
	_ai_toggle_btn.tooltip_text = "开启/关闭敌方 AI 自动寻路与攻击回合"
	_ai_toggle_btn.custom_minimum_size = Vector2(54, 32)
	_ai_toggle_btn.add_theme_font_size_override("font_size", 11)
	_ai_toggle_btn.pressed.connect(_toggle_ai_enemy_turns)
	tr_h.add_child(_ai_toggle_btn)

	_btn_toggle_drawer = Button.new()
	_btn_toggle_drawer.text = "日志▸"
	_btn_toggle_drawer.custom_minimum_size = Vector2(56, 32)
	_btn_toggle_drawer.add_theme_font_size_override("font_size", 11)
	_btn_toggle_drawer.pressed.connect(_toggle_log_drawer)
	tr_h.add_child(_btn_toggle_drawer)

func _build_left_tool_rail() -> void:
	var rail := PanelContainer.new()
	rail.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	rail.offset_left = 12
	rail.offset_top = -158
	rail.offset_bottom = 158
	rail.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.92), PvttTokens.COL_BRASS_DIM, 2, 4, 6))
	add_child(rail)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	rail.add_child(v)

	var tools := [
		["res://assets/ui/nav/tool_select.png", "选择与移动 (V)"],
		["res://assets/ui/nav/tool_measure.png", "5ft 战术测距尺 (M)"],
		["res://assets/ui/nav/tool_draw.png", "标记与画笔 (P)"],
		["res://assets/ui/nav/tool_fog.png", "战争迷雾 / 视野开关"],
		["res://assets/ui/nav/tool_grid.png", "5ft 网格开关"],
		["res://assets/ui/nav/tool_layers.png", "建筑楼层切墙开关"],
		["res://assets/ui/nav/nav_grimoire.png", "翻开角色魔法书 (C)"],
	]
	for i in range(tools.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(38, 38)
		btn.tooltip_text = tools[i][1]
		var c := CenterContainer.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(PvttTokens.make_pixel_icon(tools[i][0], Vector2(24, 24)))
		btn.add_child(c)
		var tool_idx := i
		btn.pressed.connect(func(): _on_tool_rail_pressed(tool_idx))
		v.add_child(btn)
		_tool_buttons.append(btn)
	_select_tool(0)
	_set_toggle_btn_visual(4, false) # 5ft grid defaults to OFF

func _build_right_log_drawer() -> void:
	# 严格锚定在顶栏（88px）与底栏（-160px）之间，任何分辨率高度下绝不重叠
	_log_drawer = PanelContainer.new()
	_log_drawer.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_log_drawer.offset_right = -12
	_log_drawer.offset_left = -304
	_log_drawer.offset_top = 88
	_log_drawer.offset_bottom = -160
	_log_drawer.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.90), PvttTokens.COL_BRASS_DIM, 2, 5, 10))
	add_child(_log_drawer)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_log_drawer.add_child(v)

	var title := Label.new()
	title.text = "战斗与 3D 掷骰日志"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	v.add_child(title)

	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override("separation", 6)
	_log_scroll.add_child(_log_vbox)

	var chat_input := LineEdit.new()
	chat_input.placeholder_text = "发言或 /r 2d6+3 掷 3D 骰..."
	chat_input.add_theme_font_size_override("font_size", 12)
	chat_input.text_submitted.connect(func(txt: String):
		var clean := txt.strip_edges()
		if clean.is_empty():
			return
		var actor_name := str(GameState.get_active_combatant().get("name", "冒险者"))
		var parsed := PvttTokens.parse_roll_command(clean)
		if not parsed.is_empty():
			PvttTokens.dice_roll_requested.emit({
				"actor": actor_name,
				"label": "指令掷骰 " + parsed["formula"],
				"dice": parsed["dice"],
				"modifier": parsed["modifier"],
				"adv_mode": 0,
				"accent_hex": "#D8A657",
			})
		else:
			_append_log_card(actor_name, "队伍发言", clean, "#A89A84")
		chat_input.clear()
	)
	v.add_child(chat_input)

func _build_bottom_hotbar() -> void:
	# 响应式底部居中 Dock（总宽约 1050px，1280x720 与 2560x1440 均居中留白不裁切）
	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_margin.offset_top = -148
	bot_margin.offset_bottom = 0
	bot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_margin.add_theme_constant_override("margin_left", 12)
	bot_margin.add_theme_constant_override("margin_right", 12)
	bot_margin.add_theme_constant_override("margin_bottom", 10)
	add_child(bot_margin)

	var center_box := HBoxContainer.new()
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_margin.add_child(center_box)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(Color(0.105, 0.094, 0.082, 0.95), PvttTokens.COL_BRASS, 2, 6, 10))
	center_box.add_child(bar)

	var main_h := HBoxContainer.new()
	main_h.add_theme_constant_override("separation", 12)
	bar.add_child(main_h)

	# --- LEFT: 紧凑角色立绘 + 血球 + AC/移动/短长休 ---
	var player := GameState.get_player()
	var char_h := HBoxContainer.new()
	char_h.add_theme_constant_override("separation", 8)
	main_h.add_child(char_h)

	var p_btn := Button.new()
	p_btn.custom_minimum_size = Vector2(78, 114)
	p_btn.tooltip_text = "点击翻开魔法书角色卡 (C)"
	p_btn.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(PvttTokens.COL_WALNUT_ELEV, PvttTokens.COL_BRASS, 2, 4, 3))
	var pv := VBoxContainer.new()
	pv.set_anchors_preset(Control.PRESET_FULL_RECT)
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(PvttTokens.make_pixel_icon(str(player.get("portrait", "res://assets/ui/portraits/portrait_paladin.png")), Vector2(64, 64)))
	var plbl := Label.new()
	plbl.text = "%s Lv.%d" % [str(player.get("name", "奥德里克")).left(4), int(player.get("level", 5))]
	plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plbl.add_theme_font_size_override("font_size", 10)
	plbl.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	pv.add_child(plbl)
	p_btn.add_child(pv)
	p_btn.pressed.connect(func(): open_grimoire_requested.emit())
	char_h.add_child(p_btn)

	var hp_wrap := Control.new()
	hp_wrap.custom_minimum_size = Vector2(68, 114)
	var orb := PvttTokens.make_pixel_icon("res://assets/ui/badges/orb_hp_crimson.png", Vector2(62, 62))
	orb.position = Vector2(3, 12)
	hp_wrap.add_child(orb)
	_hp_lbl = Label.new()
	_hp_lbl.text = "%d/%d" % [int(player.get("hp", 44)), int(player.get("max_hp", 44))]
	_hp_lbl.position = Vector2(0, 32)
	_hp_lbl.size = Vector2(68, 22)
	_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_lbl.add_theme_font_size_override("font_size", 13)
	_hp_lbl.add_theme_color_override("font_color", Color.WHITE)
	hp_wrap.add_child(_hp_lbl)
	_move_lbl = Label.new()
	_move_lbl.text = "移动 %dft" % int(player.get("speed_ft", 30))
	_move_lbl.position = Vector2(0, 82)
	_move_lbl.size = Vector2(68, 20)
	_move_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_move_lbl.add_theme_font_size_override("font_size", 11)
	_move_lbl.add_theme_color_override("font_color", PvttTokens.COL_EMERALD)
	hp_wrap.add_child(_move_lbl)
	char_h.add_child(hp_wrap)

	var ac_col := VBoxContainer.new()
	ac_col.alignment = BoxContainer.ALIGNMENT_CENTER
	ac_col.add_theme_constant_override("separation", 4)
	var ac_icon := PvttTokens.make_pixel_icon("res://assets/ui/badges/badge_ac_shield.png", Vector2(38, 42))
	ac_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ac_col.add_child(ac_icon)
	_ac_lbl = Label.new()
	_ac_lbl.text = "AC %d" % int(player.get("ac", 18))
	_ac_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ac_lbl.add_theme_font_size_override("font_size", 12)
	_ac_lbl.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	ac_col.add_child(_ac_lbl)

	var rest_row := HBoxContainer.new()
	rest_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rest_row.add_theme_constant_override("separation", 3)
	var short_btn := Button.new()
	short_btn.text = "短休"
	short_btn.custom_minimum_size = Vector2(34, 22)
	short_btn.add_theme_font_size_override("font_size", 10)
	short_btn.add_theme_color_override("font_color", PvttTokens.COL_EMERALD)
	short_btn.pressed.connect(func():
		GameState.short_rest(true)
		if _tactical_map != null:
			for tid in _tactical_map.tokens_by_id.keys():
				var t: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
				if t.team == "player":
					t.reset_turn_movement()
		_refresh_action_economy()
		_append_log_card("队伍", "完成短休", "友方角色消耗生命骰恢复生命值，并恢复 1 个一环法术位。", "#4E8C62")
	)
	rest_row.add_child(short_btn)

	var long_btn := Button.new()
	long_btn.text = "长休"
	long_btn.custom_minimum_size = Vector2(34, 22)
	long_btn.add_theme_font_size_override("font_size", 10)
	long_btn.add_theme_color_override("font_color", PvttTokens.COL_ARCANE)
	long_btn.pressed.connect(func():
		GameState.long_rest(true)
		if _tactical_map != null:
			_tactical_map.clear_entangle_vines()
			for tid in _tactical_map.tokens_by_id.keys():
				var t: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
				if t.team == "player":
					t.conditions.clear()
					t.clear_concentration()
					t.reset_turn_movement()
		_refresh_action_economy()
		_append_log_card("队伍", "完成长休", "所有友方角色生命值、法术位与负面状态已完全恢复。", "#4E8C62")
	)
	rest_row.add_child(long_btn)
	ac_col.add_child(rest_row)
	char_h.add_child(ac_col)

	# --- CENTER: 动作经济光珠 + 法术位宝石 + 紧凑 2x8 技能格 ---
	var mid_v := VBoxContainer.new()
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_v.add_theme_constant_override("separation", 5)
	main_h.add_child(mid_v)

	_spell_gem_row = HBoxContainer.new()
	_spell_gem_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_spell_gem_row.add_theme_constant_override("separation", 5)
	mid_v.add_child(_spell_gem_row)

	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid_v.add_child(grid)

	for act in HOTBAR_ACTIONS:
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(44, 44)
		var econ_str := str(act.get("econ", "action"))
		var econ_zh := "动作" if econ_str == "action" else ("附赠" if econ_str == "bonus" else "反应")
		var tip := "%s [%s]" % [str(act["name"]), econ_zh]
		if int(act["slot"]) > 0:
			tip += "（%d环）" % int(act["slot"])
		if bool(act.get("concentration", false)):
			tip += " · 专注"
		if bool(act.get("targeted", false)):
			tip += " · 点击后在网格瞄准"
		slot_btn.tooltip_text = tip
		slot_btn.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(PvttTokens.COL_WALNUT_ELEV, PvttTokens.COL_BRASS_DIM, 1, 3, 2))
		slot_btn.add_theme_stylebox_override("hover", PvttTokens.make_brass_box(Color("#2D251B"), PvttTokens.COL_BRASS_BRIGHT, 2, 3, 2))
		var ic := CenterContainer.new()
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.add_child(PvttTokens.make_pixel_icon(act["icon"], Vector2(38, 38)))
		slot_btn.add_child(ic)
		var action_data: Dictionary = act
		slot_btn.pressed.connect(func(): _trigger_hotbar_action(action_data))
		grid.add_child(slot_btn)

	# --- RIGHT: 紧凑 3D 骰盘 + 鎏金结束回合键 ---
	var right_h := HBoxContainer.new()
	right_h.add_theme_constant_override("separation", 8)
	main_h.add_child(right_h)

	var dice_v := VBoxContainer.new()
	dice_v.alignment = BoxContainer.ALIGNMENT_CENTER
	dice_v.add_theme_constant_override("separation", 4)
	right_h.add_child(dice_v)

	var top_btns := HBoxContainer.new()
	top_btns.add_theme_constant_override("separation", 4)
	_adv_btn = Button.new()
	_adv_btn.text = "普通"
	_adv_btn.custom_minimum_size = Vector2(54, 24)
	_adv_btn.add_theme_font_size_override("font_size", 10)
	_adv_btn.tooltip_text = "切换普通 / 优势 / 劣势"
	_adv_btn.pressed.connect(func(): GameState.cycle_adv_mode())
	top_btns.add_child(_adv_btn)

	_dice_theme_btn = Button.new()
	_dice_theme_btn.text = "骰肤：鎏金"
	_dice_theme_btn.custom_minimum_size = Vector2(88, 24)
	_dice_theme_btn.add_theme_font_size_override("font_size", 10)
	_dice_theme_btn.tooltip_text = "切换 Dice So Nice 3D 骰子材质"
	_dice_theme_btn.pressed.connect(func(): dice_theme_cycle_requested.emit())
	top_btns.add_child(_dice_theme_btn)
	dice_v.add_child(top_btns)

	var dice_grid := GridContainer.new()
	dice_grid.columns = 3
	dice_grid.add_theme_constant_override("h_separation", 4)
	dice_grid.add_theme_constant_override("v_separation", 4)
	dice_v.add_child(dice_grid)

	for sides in [4, 6, 8, 10, 12, 20]:
		var dbtn := Button.new()
		dbtn.custom_minimum_size = Vector2(44, 38)
		dbtn.tooltip_text = "3D 投掷 d%d" % sides
		var dc := CenterContainer.new()
		dc.set_anchors_preset(Control.PRESET_FULL_RECT)
		dc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dc.add_child(PvttTokens.make_pixel_icon("res://assets/ui/dice/d%d.png" % sides, Vector2(28, 28)))
		dbtn.add_child(dc)
		var s: int = sides
		dbtn.pressed.connect(func(): _roll_tray_die(s))
		dice_grid.add_child(dbtn)

	var end_btn := Button.new()
	end_btn.text = "结束
回合"
	end_btn.custom_minimum_size = Vector2(72, 108)
	end_btn.add_theme_font_size_override("font_size", 16)
	end_btn.add_theme_color_override("font_color", PvttTokens.COL_OBSIDIAN)
	end_btn.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(PvttTokens.COL_BRASS, PvttTokens.COL_BRASS_BRIGHT, 2, 5, 6))
	end_btn.add_theme_stylebox_override("hover", PvttTokens.make_brass_box(PvttTokens.COL_BRASS_BRIGHT, Color.WHITE, 2, 5, 6))
	end_btn.pressed.connect(_advance_turn)
	right_h.add_child(end_btn)

func _unhandled_input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_V and _tactical_map != null:
			_select_tool(0)
			_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.SELECT_MOVE)
		elif kc == KEY_M and _tactical_map != null:
			_select_tool(1)
			_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.MEASURE)

func _on_v4_map_file_selected(path: String) -> void:
	if _tactical_map == null:
		return
	if _tactical_map.load_v4_json_file(path):
		var fname := path.get_file()
		if _scene_title_lbl:
			_scene_title_lbl.text = "自定义地图 · " + fname
		_append_log_card("地图", "已载入 v4 战棋地图", "成功解析并挂载 [b]%s[/b]。" % fname, "#4E8C62")
	else:
		_append_log_card("地图", "地图载入失败", "[color=#E05A5A]无法解析所选 JSON（需符合 dnd5r-bg3-hd2d-godot4-v4 格式）。[/color]", "#B83B3B")

func _toggle_ai_enemy_turns() -> void:
	ai_enemy_turns_enabled = not ai_enemy_turns_enabled
	if _ai_toggle_btn:
		_ai_toggle_btn.text = "AI:开" if ai_enemy_turns_enabled else "AI:关"
	_append_log_card("系统", "敌方 AI 回合", "敌方自动寻路与攻击回合已%s。" % ("开启" if ai_enemy_turns_enabled else "关闭"), "#D8A657")

func _on_action_economy_changed(_actor_id: String) -> void:
	_refresh_action_economy()

func _on_turn_changed(_round_num: int, _active_idx: int) -> void:
	_refresh_initiative_highlight()
	_refresh_player_vitals()
	_refresh_action_economy()
	var active := GameState.get_active_combatant()
	if active.is_empty():
		return
	var aid := str(active.get("id", ""))
	var hp := int(active.get("hp", 0))
	var is_ally := bool(active.get("ally", true))
	if hp <= 0:
		_append_log_card(str(active.get("name", aid)), "昏迷跳过", "生命值为 0，自动跳过本回合。", "#888078")
		call_deferred("_deferred_skip_turn")
		return
	if not is_ally and ai_enemy_turns_enabled and not _ai_turn_in_progress:
		_ai_turn_in_progress = true
		call_deferred("run_enemy_ai_step", aid, true)

func _deferred_skip_turn() -> void:
	if is_inside_tree():
		await get_tree().create_timer(0.25).timeout
		_advance_turn()

func _on_adv_mode_changed(_mode: int) -> void:
	_refresh_adv_button()

func _on_vitals_changed(actor_id: String) -> void:
	if _init_hp_bars.has(actor_id):
		var c := GameState.get_combatant(actor_id)
		if not c.is_empty():
			var bar: ProgressBar = _init_hp_bars[actor_id]
			bar.value = float(c["hp"]) / maxf(1.0, float(c["max_hp"])) * 100.0
	if actor_id == GameState.player_id:
		_refresh_player_vitals()

func _on_spell_slots_changed(actor_id: String) -> void:
	if actor_id == GameState.player_id:
		_refresh_spell_gems()

func _on_spell_vfx_requested(vfx_id: String, _meta: Dictionary) -> void:
	if _vfx_player:
		if _tactical_map != null:
			var cpos := _tactical_map.get_caster_screen_pos()
			_vfx_player.play_spell(vfx_id, cpos, cpos)
		else:
			_vfx_player.play_spell(vfx_id)

func _on_token_selected(token_id: String) -> void:
	_refresh_move_label(token_id)
	_refresh_action_economy()
	_refresh_player_vitals()

func _on_bus_token_moved(instance_id: String, _to_grid: Vector2i) -> void:
	_refresh_move_label(instance_id)

func _refresh_move_label(token_id: String = "") -> void:
	if _move_lbl == null:
		return
	var target_id := token_id if not token_id.is_empty() else GameState.player_id
	if _tactical_map != null:
		var tok := _tactical_map.get_token(target_id)
		if tok != null:
			_move_lbl.text = "移动 %d ft" % tok.remaining_speed_ft
			return
	var p := GameState.get_player()
	if not p.is_empty():
		_move_lbl.text = "移动 %d ft" % int(p["speed_ft"])

func _refresh_player_vitals() -> void:
	var p := GameState.get_player()
	if p.is_empty():
		return
	if _hp_lbl:
		_hp_lbl.text = "%d/%d" % [int(p["hp"]), int(p["max_hp"])]
	_refresh_move_label(GameState.player_id)
	if _ac_lbl:
		var ac_val: int = int(p["ac"])
		if _tactical_map != null:
			var ptok := _tactical_map.get_token(GameState.player_id)
			if ptok != null:
				ac_val = ptok.get_effective_ac()
		_ac_lbl.text = "AC %d" % ac_val

func _refresh_initiative_highlight() -> void:
	var active_idx := GameState.active_turn_index
	for i in range(_init_cards.size()):
		var is_active := (i == active_idx)
		var border_col := PvttTokens.COL_BRASS_BRIGHT if is_active else PvttTokens.COL_BRASS_DIM
		var bg_col := Color("#2F2517") if is_active else PvttTokens.COL_WALNUT_ELEV
		_init_cards[i].add_theme_stylebox_override("panel", PvttTokens.make_brass_box(bg_col, border_col, 3 if is_active else 1, 4, 5))
	var actor := str(GameState.get_active_combatant().get("name", "冒险者"))
	if _round_lbl:
		_round_lbl.text = "第 %d 轮 · %s" % [GameState.round_num, actor]

func _refresh_spell_gems() -> void:
	for c in _spell_gem_row.get_children():
		_spell_gem_row.remove_child(c)
		c.queue_free()

	var lvl1_cur := GameState.get_spell_slots(1)
	var lvl1_max := GameState.get_max_spell_slots(1)
	var lvl2_cur := GameState.get_spell_slots(2)
	var lvl2_max := GameState.get_max_spell_slots(2)

	var l1 := Label.new()
	l1.text = "一环法术位"
	l1.add_theme_font_size_override("font_size", 12)
	l1.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	_spell_gem_row.add_child(l1)
	for i in range(lvl1_max):
		var path := "res://assets/ui/badges/gem_spell_full.png" if i < lvl1_cur else "res://assets/ui/badges/gem_spell_empty.png"
		_spell_gem_row.add_child(PvttTokens.make_pixel_icon(path, Vector2(20, 20)))

	var sep := Label.new()
	sep.text = "   二环"
	sep.add_theme_font_size_override("font_size", 12)
	sep.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	_spell_gem_row.add_child(sep)
	for i in range(lvl2_max):
		var path := "res://assets/ui/badges/gem_spell_full.png" if i < lvl2_cur else "res://assets/ui/badges/gem_spell_empty.png"
		_spell_gem_row.add_child(PvttTokens.make_pixel_icon(path, Vector2(20, 20)))

	var econ_sep := Label.new()
	econ_sep.text = "  |"
	econ_sep.add_theme_font_size_override("font_size", 12)
	econ_sep.add_theme_color_override("font_color", PvttTokens.COL_BRASS_DIM)
	_spell_gem_row.add_child(econ_sep)

	_econ_action_lbl = Label.new()
	_econ_action_lbl.add_theme_font_size_override("font_size", 11)
	_spell_gem_row.add_child(_econ_action_lbl)

	_econ_bonus_lbl = Label.new()
	_econ_bonus_lbl.add_theme_font_size_override("font_size", 11)
	_spell_gem_row.add_child(_econ_bonus_lbl)

	_econ_react_lbl = Label.new()
	_econ_react_lbl.add_theme_font_size_override("font_size", 11)
	_spell_gem_row.add_child(_econ_react_lbl)
	_refresh_action_economy()



func _get_acting_token() -> PvttTacticalToken:
	if _tactical_map == null:
		return null
	var sel_id: String = _tactical_map.selected_token_id
	if not sel_id.is_empty():
		var sel_tok := _tactical_map.get_token(sel_id)
		if sel_tok != null:
			return sel_tok
	var aid := str(GameState.get_active_combatant().get("id", GameState.player_id))
	return _tactical_map.get_token(aid)

func _refresh_action_economy() -> void:
	if _econ_action_lbl == null or _econ_bonus_lbl == null or _econ_react_lbl == null:
		return
	var act_ok: bool = true
	var bon_ok: bool = true
	var rea_ok: bool = true
	var tok := _get_acting_token()
	if tok != null:
		act_ok = tok.action_available
		bon_ok = tok.bonus_available
		rea_ok = tok.reaction_available
	_econ_action_lbl.text = "●动作" if act_ok else "○动作"
	_econ_action_lbl.add_theme_color_override("font_color", Color("#56D682") if act_ok else Color("#6A6258"))
	_econ_bonus_lbl.text = "●附赠" if bon_ok else "○附赠"
	_econ_bonus_lbl.add_theme_color_override("font_color", Color("#F0A848") if bon_ok else Color("#6A6258"))
	_econ_react_lbl.text = "●反应" if rea_ok else "○反应"
	_econ_react_lbl.add_theme_color_override("font_color", Color("#56B4D3") if rea_ok else Color("#6A6258"))

func _advance_turn() -> void:
	if _tactical_map != null:
		_tactical_map.cancel_spell_targeting()
	var active := GameState.advance_turn()
	_append_log_card(str(active.get("name", "冒险者")), "回合开始", "进入第 %d 轮行动阶段。" % GameState.round_num, "#D8A657")

func _refresh_adv_button() -> void:
	if not _adv_btn:
		return
	match GameState.adv_mode:
		0: _adv_btn.text = "普通"
		1: _adv_btn.text = "优势 ▲"
		-1: _adv_btn.text = "劣势 ▼"

func _roll_tray_die(sides: int) -> void:
	var actor := str(GameState.get_active_combatant().get("name", "冒险者"))
	var adv := GameState.adv_mode
	var cnt := 2 if (sides == 20 and adv != 0) else 1
	PvttTokens.dice_roll_requested.emit({
		"actor": actor,
		"label": "投掷 %dd%d" % [cnt, sides],
		"dice": [{"sides": sides, "count": cnt}],
		"modifier": 0,
		"adv_mode": adv if sides == 20 else 0,
		"accent_hex": "#D8A657",
	})

func _check_action_economy_available(tok: PvttTacticalToken, econ_kind: String) -> bool:
	if tok == null:
		return true
	match econ_kind:
		"action": return tok.action_available
		"bonus": return tok.bonus_available
		"reaction": return tok.reaction_available
	return true

func _spend_action_economy(tok: PvttTacticalToken, econ_kind: String) -> void:
	if tok == null:
		return
	match econ_kind:
		"action": tok.action_available = false
		"bonus": tok.bonus_available = false
		"reaction": tok.reaction_available = false
	GameState.consume_action(econ_kind, tok.instance_id)
	_refresh_action_economy()

func _trigger_hotbar_action(act: Dictionary) -> void:
	var actor_tok := _get_acting_token()
	var actor := actor_tok.display_name if actor_tok != null else str(GameState.get_active_combatant().get("name", "冒险者"))
	var econ_kind := str(act.get("econ", "action"))
	if not _check_action_economy_available(actor_tok, econ_kind):
		var econ_zh := "标准动作" if econ_kind == "action" else ("附赠动作" if econ_kind == "bonus" else "反应")
		_append_log_card(actor, str(act["name"]), "[color=#E05A5A]本回合%s已消耗，请结束回合或使用其他动作。[/color]" % econ_zh, "#B83B3B")
		return
	var slot_cost: int = int(act.get("slot", 0))
	if slot_cost > 0 and GameState.get_spell_slots(slot_cost) <= 0:
		_append_log_card(actor, str(act["name"]), "[color=#E05A5A]%d 环法术位已耗尽，请先短休或长休恢复。[/color]" % slot_cost, "#B83B3B")
		return

	if bool(act.get("targeted", false)) and _tactical_map != null:
		_tactical_map.begin_spell_targeting(act)
		var shape := str(act.get("aoe_shape", "single"))
		var shape_zh := "单体格点"
		match shape:
			"sphere": shape_zh = "20ft 球形 AoE"
			"cube": shape_zh = "15ft 立方 AoE"
			"cone": shape_zh = "15ft 锥形 AoE"
			"line": shape_zh = "40ft 直线 AoE"
			"zone": shape_zh = "15ft 蔓藤控制区（专注）"
		_append_log_card(actor, "瞄准 · " + str(act["name"]), "请在战棋网格左键点击落点（%s），右键或 Esc 取消。" % shape_zh, "#56B4D3")
		return

	var cpos := _tactical_map.get_caster_screen_pos() if _tactical_map != null else size * 0.5
	var empty_ids: Array[String] = []
	var empty_rx: Array[String] = []
	_execute_action_resolution(act, cpos, cpos, Vector2i(-1, -1), empty_ids, empty_rx)

func _on_spell_target_confirmed(act: Dictionary, caster_screen: Vector2, target_screen: Vector2, target_grid: Vector2i, hit_token_ids: Array[String], reactions: Array[String]) -> void:
	_execute_action_resolution(act, caster_screen, target_screen, target_grid, hit_token_ids, reactions)

func _on_spell_target_cancelled() -> void:
	_select_tool(0)

func _clear_previous_concentration_effects(tok: PvttTacticalToken) -> void:
	if tok == null or tok.concentrating_spell.is_empty():
		return
	var prev: String = tok.clear_concentration()
	if prev == "纠缠术" and _tactical_map != null:
		_tactical_map.clear_entangle_vines()
	elif prev == "祝福术" and _tactical_map != null:
		for tid in _tactical_map.tokens_by_id.keys():
			var t: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
			if t.team == "player":
				t.remove_condition("blessed")

func _execute_action_resolution(act: Dictionary, caster_screen: Vector2, target_screen: Vector2, target_grid: Vector2i, hit_token_ids: Array[String], reactions: Array[String]) -> void:
	var actor_tok := _get_acting_token()
	var actor := actor_tok.display_name if actor_tok != null else str(GameState.get_active_combatant().get("name", "冒险者"))
	var econ_kind := str(act.get("econ", "action"))
	if not _check_action_economy_available(actor_tok, econ_kind):
		_append_log_card(actor, str(act["name"]), "[color=#E05A5A]本回合对应动作资源已耗尽。[/color]", "#B83B3B")
		return
	var slot_cost: int = int(act.get("slot", 0))
	if slot_cost > 0:
		if not GameState.consume_spell_slot(slot_cost):
			_append_log_card(actor, str(act["name"]), "[color=#E05A5A]%d 环法术位已耗尽，请先短休或长休恢复。[/color]" % slot_cost, "#B83B3B")
			return

	_spend_action_economy(actor_tok, econ_kind)

	if bool(act.get("concentration", false)) and actor_tok != null:
		_clear_previous_concentration_effects(actor_tok)
		actor_tok.set_concentration(str(act["name"]))

	if actor_tok != null and (str(act.get("kind", "")) in ["attack", "save", "auto", "heal"] or act.has("vfx_id")):
		var aim_world: Vector3 = Vector3.ZERO
		if target_grid.x >= 0 and target_grid.y >= 0:
			aim_world = Vector3(float(target_grid.x) + 0.5, actor_tok.position.y, float(target_grid.y) + 0.5)
		actor_tok.play_attack_anim(aim_world)

	if _vfx_player and act.has("vfx_id"):
		_vfx_player.play_spell(str(act["vfx_id"]), caster_screen, target_screen)

	# Self-heal fallback for non-targeted healing (e.g. 治疗药水)
	var eff_hits: Array[String] = hit_token_ids.duplicate()
	if str(act.get("kind", "")) == "heal" and eff_hits.is_empty() and actor_tok != null:
		eff_hits.append(actor_tok.instance_id)

	_apply_combat_resolution_to_tokens(act, eff_hits)

	var buff_id := str(act.get("buff_id", ""))
	if actor_tok != null and not buff_id.is_empty():
		match buff_id:
			"dodge":
				actor_tok.is_dodging = true
				actor_tok.spawn_floating_text("回避!", Color("#56B4D3"), 1.05)
			"dash":
				actor_tok.remaining_speed_ft += actor_tok.base_speed_ft
				actor_tok.remaining_move_ft = actor_tok.remaining_speed_ft
				actor_tok.spawn_floating_text("+%dft 疾走" % actor_tok.base_speed_ft, Color("#56D682"), 1.05)
				if _tactical_map != null:
					_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.SELECT_MOVE)
				_refresh_move_label(actor_tok.instance_id)
			"disengage":
				actor_tok.is_disengaged = true
				actor_tok.spawn_floating_text("撤离!", Color("#D8A657"), 1.05)
			"shield":
				actor_tok.shield_ac_bonus = 5
				actor_tok.spawn_floating_text("AC +5!", Color("#56B4D3"), 1.1)
				_refresh_player_vitals()
			"bless":
				if _tactical_map != null:
					for tid in _tactical_map.tokens_by_id.keys():
						var t: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
						if t.team == "player" and t.current_hp > 0:
							t.add_condition("blessed")
							t.spawn_floating_text("祝福 +1d4", Color("#F6C95E"), 0.95)

	var tactical_notes: PackedStringArray = PackedStringArray()
	if target_grid.x >= 0 and target_grid.y >= 0:
		tactical_notes.append("落点 (%d,%d)" % [target_grid.x, target_grid.y])
	if not hit_token_ids.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for tid in hit_token_ids:
			var c := GameState.get_combatant(tid)
			names.append(str(c.get("name", tid)))
		tactical_notes.append("覆盖目标：" + "、".join(names))
	if not reactions.is_empty():
		var rx_labels: PackedStringArray = PackedStringArray()
		for r in reactions:
			if r == "oil_ignite":
				rx_labels.append("油面引燃为火焰")
			elif r == "steam_evap":
				rx_labels.append("水/冰面蒸发为蒸汽")
		if not rx_labels.is_empty():
			tactical_notes.append("元素反应：" + "、".join(rx_labels))
	var note_str := (" | " + " · ".join(tactical_notes)) if not tactical_notes.is_empty() else ""

	var adv := GameState.adv_mode
	match act["kind"]:
		"attack":
			var cnt := 2 if adv != 0 else 1
			var d: Array = act["dmg"]
			PvttTokens.dice_roll_requested.emit({
				"actor": actor,
				"label": act["name"] + "（命中检定）",
				"dice": [{"sides": 20, "count": cnt}],
				"modifier": act["hit"],
				"adv_mode": adv,
				"accent_hex": "#D8A657",
				"suffix": "伤害参考：%dd%d+%d [%s]%s" % [d[0], d[1], d[2], act["dmg_type"], note_str],
			})
		"save":
			var d: Array = act["dmg"]
			PvttTokens.dice_roll_requested.emit({
				"actor": actor,
				"label": "%s（豁免 DC %d）" % [act["name"], act["dc"]],
				"dice": [{"sides": d[1], "count": d[0]}],
				"modifier": d[2],
				"adv_mode": 0,
				"accent_hex": "#56B4D3",
				"suffix": "伤害类型：[%s]%s" % [act["dmg_type"], note_str],
			})
		"auto":
			var d: Array = act["dmg"]
			PvttTokens.dice_roll_requested.emit({
				"actor": actor,
				"label": act["name"],
				"dice": [{"sides": d[1], "count": d[0]}],
				"modifier": d[2],
				"adv_mode": 0,
				"accent_hex": "#56B4D3",
				"suffix": "必中伤害：[%s]%s" % [act["dmg_type"], note_str],
			})
		"heal":
			var d: Array = act["dmg"]
			PvttTokens.dice_roll_requested.emit({
				"actor": actor,
				"label": act["name"] + "（治疗）",
				"dice": [{"sides": d[1], "count": d[0]}],
				"modifier": d[2],
				"adv_mode": 0,
				"accent_hex": "#4E8C62",
				"suffix": "恢复生命值 (HP)%s" % note_str,
			})
		"check":
			var cnt := 2 if adv != 0 else 1
			PvttTokens.dice_roll_requested.emit({
				"actor": actor,
				"label": act["name"],
				"dice": [{"sides": 20, "count": cnt}],
				"modifier": act["mod"],
				"adv_mode": adv,
				"accent_hex": "#D8A657",
			})
		_:
			_append_log_card(actor, act["name"], str(act.get("desc", "已执行动作")) + note_str, "#56B4D3")

func _append_log_card(actor: String, label: String, detail: String, accent_hex: String) -> void:
	var card := PanelContainer.new()
	var sb := PvttTokens.make_brass_box(PvttTokens.COL_WALNUT_ELEV, Color(accent_hex), 1, 4, 8)
	sb.border_width_left = 3
	card.add_theme_stylebox_override("panel", sb)

	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.text = "[color=%s][b]%s[/b][/color] · %s\n%s" % [accent_hex, actor, label, detail]
	rtl.add_theme_font_size_override("normal_font_size", 13)
	card.add_child(rtl)
	_log_vbox.add_child(card)
	call_deferred("_scroll_log_bottom")

func _scroll_log_bottom() -> void:
	if _log_scroll:
		_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)

func _toggle_log_drawer() -> void:
	_drawer_open = not _drawer_open
	_log_drawer.visible = _drawer_open
	_btn_toggle_drawer.text = "日志▸" if _drawer_open else "◂日志"

func _select_tool(idx: int) -> void:
	for i in range(3):
		if i < _tool_buttons.size():
			if i == idx:
				_tool_buttons[i].add_theme_stylebox_override("normal", PvttTokens.make_brass_box(Color("#322618"), PvttTokens.COL_BRASS_BRIGHT, 2, 4, 4))
			else:
				_tool_buttons[i].remove_theme_stylebox_override("normal")

func _set_toggle_btn_visual(idx: int, active: bool) -> void:
	if idx < 0 or idx >= _tool_buttons.size():
		return
	if active:
		_tool_buttons[idx].add_theme_stylebox_override("normal", PvttTokens.make_brass_box(Color("#223029"), PvttTokens.COL_ARCANE, 2, 4, 4))
	else:
		_tool_buttons[idx].remove_theme_stylebox_override("normal")

func _on_tool_rail_pressed(idx: int) -> void:
	match idx:
		0:
			_select_tool(0)
			if _tactical_map != null:
				_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.SELECT_MOVE)
		1:
			_select_tool(1)
			if _tactical_map != null:
				_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.MEASURE)
		2:
			_select_tool(2)
			if _tactical_map != null:
				_tactical_map.set_tool_mode(PvttTacticalMap.ToolMode.DRAW)
		3:
			if _tactical_map != null:
				var on: bool = _tactical_map.toggle_fog()
				_set_toggle_btn_visual(3, on)
				_append_log_card("地图", "战争迷雾", "已%s动态视线迷雾（基于当前选中 Token）。" % ("开启" if on else "关闭"), "#56B4D3")
		4:
			if _tactical_map != null:
				var on: bool = _tactical_map.toggle_grid()
				_set_toggle_btn_visual(4, on)
		5:
			if _tactical_map != null:
				var on: bool = _tactical_map.toggle_cutaway()
				_set_toggle_btn_visual(5, on)
				_append_log_card("地图", "楼层切墙", "高台/二层切墙已%s。" % ("开启" if on else "关闭"), "#D8A657")
		6:
			open_grimoire_requested.emit()


func _roll_dice_sum(count: int, sides: int, bonus: int = 0) -> int:
	var total: int = bonus
	for _i in range(maxi(1, count)):
		total += randi_range(1, maxi(2, sides))
	return maxi(1, total)

func _handle_concentration_check(tok: PvttTacticalToken, dmg: int, lines: PackedStringArray) -> void:
	if tok == null or dmg <= 0 or tok.concentrating_spell.is_empty():
		return
	var res: Dictionary = tok.check_concentration_on_damage(dmg, 2)
	if not bool(res.get("checked", false)):
		return
	var roll_v: int = int(res.get("total", res.get("roll", 0)))
	var dc_v: int = int(res.get("dc", 10))
	if bool(res.get("passed", true)):
		lines.append("🧘 [b]%s[/b] 维持专注 [%s]（体质豁免 %d vs DC %d）" % [tok.display_name, tok.concentrating_spell, roll_v, dc_v])
	else:
		var broken: String = str(res.get("spell", ""))
		lines.append("💔 [b]%s[/b] 专注中断！[%s] 消散（%d vs DC %d）" % [tok.display_name, broken, roll_v, dc_v])
		if broken == "纠缠术" and _tactical_map != null:
			_tactical_map.clear_entangle_vines()
		elif broken == "祝福术" and _tactical_map != null:
			for tid in _tactical_map.tokens_by_id.keys():
				var t: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
				if t.team == "player":
					t.remove_condition("blessed")

func _apply_combat_resolution_to_tokens(act: Dictionary, hit_token_ids: Array[String]) -> void:
	if _tactical_map == null or hit_token_ids.is_empty():
		return
	var kind: String = str(act.get("kind", ""))
	if not (kind in ["attack", "save", "auto", "heal"]):
		return
	var caster_tok: PvttTacticalToken = _get_acting_token()
	var caster_id: String = caster_tok.instance_id if caster_tok != null else _tactical_map.selected_token_id
	var caster_name: String = caster_tok.display_name if caster_tok != null else str(GameState.get_active_combatant().get("name", "冒险者"))
	var dmg_spec: Array = act.get("dmg", [1, 6, 0]) as Array
	var d_cnt: int = int(dmg_spec[0]) if dmg_spec.size() > 0 else 0
	var d_sides: int = int(dmg_spec[1]) if dmg_spec.size() > 1 else 6
	var d_mod: int = int(dmg_spec[2]) if dmg_spec.size() > 2 else 0
	var dmg_type: String = str(act.get("dmg_type", "伤害"))
	var apply_cond: String = str(act.get("apply_cond", ""))
	var save_stat: String = str(act.get("save_stat", "DEX"))
	var adv_base: int = GameState.adv_mode
	var lines: PackedStringArray = PackedStringArray()

	match kind:
		"attack":
			var hit_bonus: int = int(act.get("hit", 5))
			for tid in hit_token_ids:
				if tid == caster_id:
					continue
				var tok: PvttTacticalToken = _tactical_map.get_token(tid)
				if tok == null or tok.current_hp <= 0:
					continue
				if caster_tok != null:
					caster_tok.play_attack_anim(tok.get_world_center())
				var cover: String = _tactical_map.compute_auto_cover(caster_id, tid)
				var cover_ac: int = 2 if cover == "half" else 0
				var eff_ac: int = tok.get_effective_ac() + cover_ac
				var dist_ft: int = _tactical_map.get_token_distance_ft(caster_id, tid)

				var adv_cnt: int = 1 if adv_base == 1 else 0
				var dis_cnt: int = 1 if adv_base == -1 else 0
				var mod_notes: PackedStringArray = PackedStringArray()
				if cover_ac > 0:
					mod_notes.append("半掩体+2AC")
				if tok.shield_ac_bonus > 0:
					mod_notes.append("护盾+%dAC" % tok.shield_ac_bonus)
				if tok.is_dodging:
					dis_cnt += 1
					mod_notes.append("回避劣势")
				if caster_tok != null and (caster_tok.has_condition("restrained") or caster_tok.has_condition("poisoned")):
					dis_cnt += 1
					mod_notes.append("受限劣势")
				if tok.has_condition("restrained"):
					adv_cnt += 1
					mod_notes.append("受缚优势")
				if tok.has_condition("prone"):
					if dist_ft <= 5:
						adv_cnt += 1
						mod_notes.append("倒地近战优势")
					else:
						dis_cnt += 1
						mod_notes.append("倒地远程劣势")

				var eff_adv: int = 1 if (adv_cnt > 0 and dis_cnt == 0) else (-1 if (dis_cnt > 0 and adv_cnt == 0) else 0)
				var r1: int = randi_range(1, 20)
				var r2: int = randi_range(1, 20)
				var d20: int = maxi(r1, r2) if eff_adv == 1 else (mini(r1, r2) if eff_adv == -1 else r1)
				var bless_bonus: int = randi_range(1, 4) if (caster_tok != null and caster_tok.has_condition("blessed")) else 0
				if bless_bonus > 0:
					mod_notes.append("祝福+%d" % bless_bonus)
				var total_atk: int = d20 + hit_bonus + bless_bonus
				var note_str: String = ("（%s）" % "、".join(mod_notes)) if not mod_notes.is_empty() else ""

				if d20 == 20:
					var dmg: int = _roll_dice_sum(d_cnt * 2, d_sides, d_mod)
					GameState.apply_damage(tid, dmg)
					tok.play_hit_flash()
					tok.spawn_floating_text("暴击 -%d!" % dmg, Color("#F6C95E"), 1.2)
					lines.append("★ [b]%s[/b] 大成功命中！造成 [b]%d[/b] %s伤害（剩余 %d/%d）%s" % [tok.display_name, dmg, dmg_type, tok.current_hp, tok.max_hp, note_str])
					_handle_concentration_check(tok, dmg, lines)
					if tok.current_hp <= 0:
						tok.add_condition("unconscious")
				elif d20 != 1 and total_atk >= eff_ac:
					var dmg: int = _roll_dice_sum(d_cnt, d_sides, d_mod)
					GameState.apply_damage(tid, dmg)
					tok.play_hit_flash()
					tok.spawn_floating_text("-%d" % dmg, Color("#FF5A5A"), 1.05)
					lines.append("⚔️ [b]%s[/b] 命中（%d vs AC %d%s），造成 [b]%d[/b] %s伤害（剩余 %d/%d）" % [tok.display_name, total_atk, eff_ac, note_str, dmg, dmg_type, tok.current_hp, tok.max_hp])
					_handle_concentration_check(tok, dmg, lines)
					if tok.current_hp <= 0:
						tok.add_condition("unconscious")
				else:
					tok.spawn_floating_text("MISS", Color("#B8B2A6"), 0.95)
					lines.append("🛡️ [b]%s[/b] 未命中（%d vs AC %d%s）" % [tok.display_name, total_atk, eff_ac, note_str])
		"save":
			var dc: int = int(act.get("dc", 14))
			var base_dmg: int = _roll_dice_sum(d_cnt, d_sides, d_mod) if d_cnt > 0 else 0
			for tid in hit_token_ids:
				var tok: PvttTacticalToken = _tactical_map.get_token(tid)
				if tok == null or tok.current_hp <= 0:
					continue
				var sr1: int = randi_range(1, 20)
				var sr2: int = randi_range(1, 20)
				var raw_d20: int = mini(sr1, sr2) if (save_stat == "DEX" and tok.has_condition("restrained")) else sr1
				var bless_s: int = randi_range(1, 4) if tok.has_condition("blessed") else 0
				var save_roll: int = raw_d20 + 2 + bless_s
				var passed: bool = save_roll >= dc
				if base_dmg > 0:
					var dmg: int = maxi(1, base_dmg / 2) if passed else base_dmg
					GameState.apply_damage(tid, dmg)
					tok.play_hit_flash()
					tok.spawn_floating_text("%s -%d" % ["半伤" if passed else "重创", dmg], Color("#FF9E44") if passed else Color("#FF4A4A"), 1.05)
					lines.append("💥 [b]%s[/b] %s豁免 %d vs DC %d（%s），受到 [b]%d[/b] %s伤害（剩余 %d/%d）" % [tok.display_name, save_stat, save_roll, dc, "成功半伤" if passed else "失败全伤", dmg, dmg_type, tok.current_hp, tok.max_hp])
					_handle_concentration_check(tok, dmg, lines)
					if tok.current_hp <= 0:
						tok.add_condition("unconscious")
				if not apply_cond.is_empty():
					if not passed:
						tok.add_condition(apply_cond)
						tok.spawn_floating_text("受缚!" if apply_cond == "restrained" else apply_cond, Color("#4E8C62"), 1.1)
						lines.append("🌿 [b]%s[/b] %s豁免失败（%d vs DC %d），陷入 [b]%s[/b] 状态！" % [tok.display_name, save_stat, save_roll, dc, "受缚" if apply_cond == "restrained" else apply_cond])
					else:
						lines.append("🌿 [b]%s[/b] %s豁免成功（%d vs DC %d），挣脱了蔓藤。" % [tok.display_name, save_stat, save_roll, dc])
		"auto":
			for tid in hit_token_ids:
				if tid == caster_id:
					continue
				var tok: PvttTacticalToken = _tactical_map.get_token(tid)
				if tok == null or tok.current_hp <= 0:
					continue
				var dmg: int = _roll_dice_sum(d_cnt, d_sides, d_mod)
				GameState.apply_damage(tid, dmg)
				tok.play_hit_flash()
				tok.spawn_floating_text("-%d" % dmg, Color("#7CE0FF"), 1.1)
				lines.append("✨ [b]%s[/b] 必中受到 [b]%d[/b] %s伤害（剩余 %d/%d）" % [tok.display_name, dmg, dmg_type, tok.current_hp, tok.max_hp])
				_handle_concentration_check(tok, dmg, lines)
				if tok.current_hp <= 0:
					tok.add_condition("unconscious")
		"heal":
			for tid in hit_token_ids:
				var tok: PvttTacticalToken = _tactical_map.get_token(tid)
				if tok == null:
					continue
				var heal_amt: int = _roll_dice_sum(d_cnt, d_sides, d_mod)
				GameState.apply_heal(tid, heal_amt)
				if tok.current_hp > 0 and tok.has_condition("unconscious"):
					tok.remove_condition("unconscious")
				tok.spawn_floating_text("+%d" % heal_amt, Color("#56D682"), 1.15)
				lines.append("💚 [b]%s[/b] 恢复 [b]%d[/b] 点生命值（当前 %d/%d）" % [tok.display_name, heal_amt, tok.current_hp, tok.max_hp])

	if not lines.is_empty():
		_append_log_card(caster_name, str(act["name"]) + " · 实战结算", "
".join(lines), "#D8A657")

# --- 敌方 AI 自动回合系统 ---

func _get_enemy_attack_profile(enemy_id: String) -> Dictionary:
	match enemy_id:
		"goblin_archer":
			return {"name": "短弓射击", "ranged": true, "range_tiles": 7, "hit": 4, "dmg": [1, 6, 2], "dmg_type": "穿刺"}
		"orc_berserker":
			return {"name": "巨斧劈砍", "ranged": false, "range_tiles": 1, "hit": 5, "dmg": [1, 12, 3], "dmg_type": "挥砍"}
		"warg":
			return {"name": "座狼撕咬", "ranged": false, "range_tiles": 1, "hit": 5, "dmg": [2, 6, 2], "dmg_type": "穿刺"}
		_:
			return {"name": "武器攻击", "ranged": false, "range_tiles": 1, "hit": 4, "dmg": [1, 8, 2], "dmg_type": "钝击"}

func run_enemy_ai_step(actor_id: String, auto_advance: bool = true) -> Dictionary:
	var summary := {"actor_id": actor_id, "moved": false, "attacked": false, "target_id": "", "hit": false, "dmg": 0}
	if _tactical_map == null or _tactical_map.map_data == null:
		_ai_turn_in_progress = false
		return summary
	var enemy_tok := _tactical_map.get_token(actor_id)
	if enemy_tok == null or enemy_tok.current_hp <= 0:
		_ai_turn_in_progress = false
		if auto_advance:
			call_deferred("_advance_turn")
		return summary

	_tactical_map.select_token_by_id(actor_id)
	var profile: Dictionary = _get_enemy_attack_profile(actor_id)
	var is_ranged: bool = bool(profile.get("ranged", false))
	var max_range: int = int(profile.get("range_tiles", 1))

	# 1. 查找最近的存活玩家 Token
	var best_target: PvttTacticalToken = null
	var best_dist: int = 9999
	for tid in _tactical_map.tokens_by_id.keys():
		var cand: PvttTacticalToken = _tactical_map.tokens_by_id[tid]
		if cand.team == "player" and cand.current_hp > 0:
			var d: int = maxi(absi(cand.grid_pos.x - enemy_tok.grid_pos.x), absi(cand.grid_pos.y - enemy_tok.grid_pos.y))
			if d < best_dist:
				best_dist = d
				best_target = cand

	if best_target == null:
		_append_log_card(enemy_tok.display_name, "AI 回合", "战场上已无存活的冒险者目标。", "#B83B3B")
		_ai_turn_in_progress = false
		if auto_advance:
			_schedule_ai_advance()
		return summary

	summary["target_id"] = best_target.instance_id
	var occ: Dictionary = _tactical_map._build_occupancy_sets(enemy_tok)
	var enemies_set: Dictionary = occ["enemy"]
	var allies_set: Dictionary = occ["ally"]

	# 2. 寻路移动阶段
	var has_los: bool = _tactical_map.has_token_line_of_sight(actor_id, best_target.instance_id)
	var need_move: bool = (best_dist > max_range) or (is_ranged and not has_los)
	if need_move and not enemy_tok.has_condition("restrained") and enemy_tok.remaining_speed_ft >= 5:
		var candidate_goals: Array[Vector2i] = []
		if not is_ranged:
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var g := best_target.grid_pos + Vector2i(dx, dy)
					if _tactical_map._is_cell_walkable(g) and not _tactical_map._is_cell_occupied_by_other(g, actor_id):
						candidate_goals.append(g)
		else:
			for dx in range(-4, 5):
				for dy in range(-4, 5):
					var dist_t := maxi(absi(dx), absi(dy))
					if dist_t < 2 or dist_t > 5:
						continue
					var g := best_target.grid_pos + Vector2i(dx, dy)
					if _tactical_map._is_cell_walkable(g) and not _tactical_map._is_cell_occupied_by_other(g, actor_id):
						if _tactical_map.map_data.has_line_of_sight(g, best_target.grid_pos):
							candidate_goals.append(g)

		var best_path: Array[Vector2i] = []
		var best_path_cost: int = 99999
		for g in candidate_goals:
			var res: Dictionary = _tactical_map.map_data.find_path_3d(enemy_tok.grid_pos, g, enemies_set, allies_set)
			if bool(res.get("ok", false)):
				var p: Array[Vector2i] = res["path"] as Array[Vector2i]
				var c_ft: int = int(res.get("cost_ft", 9999))
				if p.size() >= 2 and c_ft < best_path_cost:
					best_path_cost = c_ft
					best_path = p

		if best_path.size() >= 2:
			var walk_slice: Array[Vector2i] = [best_path[0]]
			var spent_ft: int = 0
			for i in range(1, best_path.size()):
				var step_cost: int = _tactical_map.map_data.can_walk_to(best_path[i - 1], best_path[i])
				if step_cost <= 0:
					break
				if spent_ft + step_cost > enemy_tok.remaining_speed_ft:
					break
				if _tactical_map._is_cell_occupied_by_other(best_path[i], actor_id):
					break
				spent_ft += step_cost
				walk_slice.append(best_path[i])
			if walk_slice.size() >= 2:
				_tactical_map._check_opportunity_attacks(enemy_tok, walk_slice)
				if enemy_tok.current_hp > 0:
					enemy_tok.spend_movement(spent_ft)
					if auto_advance and is_inside_tree():
						enemy_tok.start_path_walk(walk_slice)
						await enemy_tok.path_finished
					else:
						enemy_tok.snap_to_grid(walk_slice[walk_slice.size() - 1])
					_tactical_map._recompute_fog()
					summary["moved"] = true

	# 3. 攻击阶段
	var final_dist: int = maxi(absi(best_target.grid_pos.x - enemy_tok.grid_pos.x), absi(best_target.grid_pos.y - enemy_tok.grid_pos.y))
	var final_los: bool = _tactical_map.has_token_line_of_sight(actor_id, best_target.instance_id)
	if enemy_tok.current_hp > 0 and enemy_tok.action_available and final_dist <= max_range and (not is_ranged or final_los):
		enemy_tok.action_available = false
		enemy_tok.play_attack_anim(best_target.get_world_center())
		var cover: String = _tactical_map.compute_auto_cover(actor_id, best_target.instance_id)
		var cover_ac: int = 2 if cover == "half" else 0
		var eff_ac: int = best_target.get_effective_ac() + cover_ac

		var adv_cnt: int = 0
		var dis_cnt: int = 0
		var notes: PackedStringArray = PackedStringArray()
		if cover_ac > 0:
			notes.append("半掩体+2AC")
		if best_target.shield_ac_bonus > 0:
			notes.append("护盾+%dAC" % best_target.shield_ac_bonus)
		if best_target.is_dodging:
			dis_cnt += 1
			notes.append("回避劣势")
		if enemy_tok.has_condition("restrained") or enemy_tok.has_condition("poisoned"):
			dis_cnt += 1
			notes.append("受限劣势")
		if best_target.has_condition("restrained"):
			adv_cnt += 1
			notes.append("受缚优势")
		var eff_adv: int = 1 if (adv_cnt > 0 and dis_cnt == 0) else (-1 if (dis_cnt > 0 and adv_cnt == 0) else 0)
		var r1: int = randi_range(1, 20)
		var r2: int = randi_range(1, 20)
		var d20: int = maxi(r1, r2) if eff_adv == 1 else (mini(r1, r2) if eff_adv == -1 else r1)
		var total_atk: int = d20 + int(profile["hit"])
		var note_str: String = ("（%s）" % "、".join(notes)) if not notes.is_empty() else ""

		summary["attacked"] = true
		var lines: PackedStringArray = PackedStringArray()
		if d20 == 20 or (d20 != 1 and total_atk >= eff_ac):
			var dspec: Array = profile["dmg"] as Array
			var dmg_cnt: int = int(dspec[0]) * (2 if d20 == 20 else 1)
			var dmg: int = _roll_dice_sum(dmg_cnt, int(dspec[1]), int(dspec[2]))
			summary["hit"] = true
			summary["dmg"] = dmg
			GameState.apply_damage(best_target.instance_id, dmg)
			best_target.play_hit_flash()
			best_target.spawn_floating_text(("暴击 -%d!" if d20 == 20 else "-%d") % dmg, Color("#FF4A4A"), 1.1)
			lines.append("👹 [b]%s[/b] 对 [b]%s[/b] 发动 %s（%d vs AC %d%s），造成 [b]%d[/b] %s伤害（剩余 %d/%d）" % [
				enemy_tok.display_name, best_target.display_name, str(profile["name"]), total_atk, eff_ac, note_str, dmg, str(profile["dmg_type"]), best_target.current_hp, best_target.max_hp
			])
			_handle_concentration_check(best_target, dmg, lines)
			if best_target.current_hp <= 0:
				best_target.add_condition("unconscious")
		else:
			best_target.spawn_floating_text("MISS", Color("#B8B2A6"), 0.95)
			lines.append("🛡️ [b]%s[/b] 对 [b]%s[/b] 发动 %s 未命中（%d vs AC %d%s）" % [
				enemy_tok.display_name, best_target.display_name, str(profile["name"]), total_atk, eff_ac, note_str
			])
		_append_log_card(enemy_tok.display_name, "AI 回合 · " + str(profile["name"]), "
".join(lines), "#B83B3B")
	else:
		_append_log_card(enemy_tok.display_name, "AI 回合", "向 [b]%s[/b] 移动逼近，暂未进入攻击范围。" % best_target.display_name, "#B83B3B")

	_ai_turn_in_progress = false
	if auto_advance:
		_schedule_ai_advance()
	return summary

func _schedule_ai_advance() -> void:
	if is_inside_tree():
		await get_tree().create_timer(0.85).timeout
		_advance_turn()
