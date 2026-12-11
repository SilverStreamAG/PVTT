extends Control
class_name GrimoireSheet
## 翻开的精装魔法书角色卡（严格左右双页避开书脊中缝 + 右侧 5 枚书签索引翻页 + 点击检定掷骰）

signal closed()

var _book_root: Control
var _right_page_content: VBoxContainer
var _tab_buttons: Array[Button] = []
var _toast_label: Label
var _current_tab: int = 0

const TAB_LABELS := ["总览", "技能", "法术", "装备", "笔记"]

const ABILITIES := [
	["力量 STR", 16, 3, true],
	["敏捷 DEX", 12, 1, false],
	["体质 CON", 15, 2, false],
	["智力 INT", 10, 0, false],
	["感知 WIS", 13, 1, true],
	["魅力 CHA", 14, 2, true],
]

const SKILLS := [
	["运动 Athletics", 6, true],
	["体操 Acrobatics", 1, false],
	["奥秘 Arcana", 0, false],
	["历史 History", 3, true],
	["洞悉 Insight", 4, true],
	["威吓 Intimidation", 2, false],
	["调查 Investigation", 0, false],
	["医药 Medicine", 1, false],
	["察觉 Perception", 4, true],
	["游说 Persuasion", 5, true],
	["宗教 Religion", 3, true],
	["隐匿 Stealth", 1, false],
]

func _ready() -> void:
	_build_ui()
	_select_tab(0)

func open_grimoire() -> void:
	visible = true
	if _book_root:
		_book_root.scale = Vector2(0.94, 0.94)
		_book_root.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_book_root, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_book_root, "modulate:a", 1.0, 0.18)

func close_grimoire() -> void:
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_grimoire()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	# Dimmed Obsidian Backdrop
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.03, 0.80)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close_grimoire()
	)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	# Fixed-proportion Open Spellbook Canvas (1360 x 765 matches 16:9 grimoire_spread.png)
	_book_root = Control.new()
	_book_root.custom_minimum_size = Vector2(1360, 765)
	_book_root.pivot_offset = Vector2(680, 382)
	center.add_child(_book_root)

	var book_tex := TextureRect.new()
	book_tex.texture = load("res://assets/ui/frames/grimoire_spread.png")
	book_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	book_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_book_root.add_child(book_tex)

	# --- LEFT PAGE (Strictly left of center spine: x=145..640, y=68..685) ---
	var left_page := MarginContainer.new()
	left_page.position = Vector2(145, 68)
	left_page.size = Vector2(495, 615)
	_book_root.add_child(left_page)
	left_page.add_child(_build_left_page())

	# --- RIGHT PAGE (Strictly right of center spine: x=712..1185, y=68..660) ---
	var right_scroll := ScrollContainer.new()
	right_scroll.position = Vector2(712, 68)
	right_scroll.size = Vector2(475, 590)
	_book_root.add_child(right_scroll)

	_right_page_content = VBoxContainer.new()
	_right_page_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_page_content.add_theme_constant_override("separation", 10)
	right_scroll.add_child(_right_page_content)

	# --- 5 STAGGERED RIGHT-EDGE INDEX TABS (aligned over grimoire_spread.png tabs) ---
	var tab_y_positions := [162, 256, 350, 444, 538]
	for i in range(TAB_LABELS.size()):
		var tbtn := Button.new()
		tbtn.text = TAB_LABELS[i]
		tbtn.position = Vector2(1248, tab_y_positions[i])
		tbtn.size = Vector2(88, 66)
		tbtn.add_theme_font_size_override("font_size", 15)
		tbtn.add_theme_color_override("font_color", PvttTokens.COL_INK)
		tbtn.add_theme_color_override("font_hover_color", Color("#5C2B0C"))
		var empty_sb := StyleBoxEmpty.new()
		tbtn.add_theme_stylebox_override("normal", empty_sb)
		tbtn.add_theme_stylebox_override("hover", PvttTokens.make_parchment_card(Color(0.95, 0.85, 0.62, 0.45), PvttTokens.COL_BRASS, 3, 2))
		tbtn.add_theme_stylebox_override("pressed", PvttTokens.make_parchment_card(Color(0.85, 0.65, 0.34, 0.55), PvttTokens.COL_BRASS, 3, 2))
		var idx := i
		tbtn.pressed.connect(func(): _select_tab(idx))
		_book_root.add_child(tbtn)
		_tab_buttons.append(tbtn)

	# --- Bottom-Right Curled Corner Page-Flip Hotspot ---
	var btn_next := Button.new()
	btn_next.text = "翻页 →"
	btn_next.position = Vector2(1110, 650)
	btn_next.size = Vector2(86, 34)
	btn_next.add_theme_font_size_override("font_size", 13)
	btn_next.add_theme_color_override("font_color", PvttTokens.COL_INK_MUTED)
	btn_next.add_theme_stylebox_override("normal", PvttTokens.make_parchment_card(Color(0.92, 0.87, 0.76, 0.7), Color(0.55, 0.42, 0.25, 0.5), 3, 4))
	btn_next.pressed.connect(func(): _select_tab((_current_tab + 1) % TAB_LABELS.size()))
	_book_root.add_child(btn_next)

	# --- Close Brass Clasp Button ---
	var btn_close := Button.new()
	btn_close.text = "✕"
	btn_close.position = Vector2(1210, 38)
	btn_close.size = Vector2(40, 40)
	btn_close.add_theme_font_size_override("font_size", 18)
	btn_close.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(PvttTokens.COL_WALNUT, PvttTokens.COL_BRASS, 2, 4, 4))
	btn_close.pressed.connect(close_grimoire)
	_book_root.add_child(btn_close)

	# --- Floating Roll Toast inside Book ---
	_toast_label = Label.new()
	_toast_label.position = Vector2(440, 718)
	_toast_label.size = Vector2(480, 32)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	_toast_label.visible = false
	_book_root.add_child(_toast_label)

func _build_left_page() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)

	# Identity Header: Portrait + Name + Vitals
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	top.add_child(PvttTokens.make_pixel_icon("res://assets/ui/portraits/portrait_paladin.png", Vector2(96, 96)))

	var id_v := VBoxContainer.new()
	id_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_v.add_theme_constant_override("separation", 4)
	var lbl_name := _ink_label("奥德里克爵士", 22, true)
	id_v.add_child(lbl_name)
	id_v.add_child(_ink_label("Lv.5 圣武士 · 奉献之誓 · 人类", 13, false, PvttTokens.COL_INK_MUTED))

	# HP Bar
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	hp_row.add_child(_ink_label("HP 44 / 44", 14, true, Color("#8B2323")))
	hp_row.add_child(_ink_label("(+10 临时)", 12, false, PvttTokens.COL_INK_MUTED))
	id_v.add_child(hp_row)

	var hp_bar := ProgressBar.new()
	hp_bar.value = 100
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(0, 12)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = PvttTokens.COL_CRIMSON
	fill_sb.set_corner_radius_all(3)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.25, 0.18, 0.14, 0.35)
	bg_sb.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("fill", fill_sb)
	hp_bar.add_theme_stylebox_override("background", bg_sb)
	id_v.add_child(hp_bar)
	top.add_child(id_v)
	vbox.add_child(top)

	# Combat Vitals Strip: AC / Initiative / Speed / Passive Perception
	var vitals := HBoxContainer.new()
	vitals.add_theme_constant_override("separation", 10)
	for v_spec in [["护甲 AC", "18"], ["先攻", "+1"], ["速度", "30 ft"], ["被动察觉", "14"]]:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", PvttTokens.make_parchment_card())
		var pv := VBoxContainer.new()
		pv.alignment = BoxContainer.ALIGNMENT_CENTER
		var vl := _ink_label(v_spec[1], 19, true)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var vk := _ink_label(v_spec[0], 11, false, PvttTokens.COL_INK_MUTED)
		vk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_child(vl)
		pv.add_child(vk)
		pc.add_child(pv)
		vitals.add_child(pc)
	vbox.add_child(vitals)

	# Six Ability Score Shields (3x2 Grid, clickable to roll check!)
	vbox.add_child(_ink_label("六维属性（点击直接掷属性检定）", 13, true, PvttTokens.COL_INK_MUTED))
	var ab_grid := GridContainer.new()
	ab_grid.columns = 3
	ab_grid.add_theme_constant_override("h_separation", 10)
	ab_grid.add_theme_constant_override("v_separation", 10)
	for ab in ABILITIES:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 82)
		btn.add_theme_stylebox_override("normal", PvttTokens.make_parchment_card())
		btn.add_theme_stylebox_override("hover", PvttTokens.make_parchment_card(Color(0.95, 0.89, 0.74, 0.95), PvttTokens.COL_BRASS, 4, 8))
		var av := VBoxContainer.new()
		av.set_anchors_preset(Control.PRESET_FULL_RECT)
		av.alignment = BoxContainer.ALIGNMENT_CENTER
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l_name := _ink_label(ab[0], 11, true, PvttTokens.COL_INK_MUTED)
		l_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var l_score := _ink_label(str(ab[1]), 22, true)
		l_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var mod_str := "+%d" % ab[2] if ab[2] >= 0 else str(ab[2])
		var l_mod := _ink_label(mod_str, 13, true, Color("#7A5218"))
		l_mod.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		av.add_child(l_name)
		av.add_child(l_score)
		av.add_child(l_mod)
		btn.add_child(av)
		var ab_label: String = ab[0]
		var ab_mod: int = ab[2]
		btn.pressed.connect(func(): _roll_check(ab_label + " 检定", ab_mod))
		ab_grid.add_child(btn)
	vbox.add_child(ab_grid)

	# Saving Throws Card
	var st_panel := PanelContainer.new()
	st_panel.add_theme_stylebox_override("panel", PvttTokens.make_parchment_card())
	var st_v := VBoxContainer.new()
	st_v.add_theme_constant_override("separation", 6)
	st_v.add_child(_ink_label("豁免检定（★ 为熟练，熟练加值 +3）", 13, true))
	var st_grid := GridContainer.new()
	st_grid.columns = 2
	st_grid.add_theme_constant_override("h_separation", 16)
	st_grid.add_theme_constant_override("v_separation", 4)
	for ab in ABILITIES:
		var bonus: int = ab[2] + (3 if ab[3] else 0)
		var mark := "★ " if ab[3] else "○ "
		var st_btn := Button.new()
		st_btn.text = "%s%s  %+d" % [mark, ab[0], bonus]
		st_btn.flat = true
		st_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		st_btn.add_theme_font_size_override("font_size", 13)
		st_btn.add_theme_color_override("font_color", PvttTokens.COL_INK)
		st_btn.add_theme_color_override("font_hover_color", Color("#8B2323"))
		var st_name: String = ab[0] + " 豁免"
		st_btn.pressed.connect(func(): _roll_check(st_name, bonus))
		st_grid.add_child(st_btn)
	st_v.add_child(st_grid)
	st_panel.add_child(st_v)
	vbox.add_child(st_panel)

	# Footer: Inspiration & Hit Dice
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.add_child(PvttTokens.make_pixel_icon("res://assets/ui/badges/badge_inspiration.png", Vector2(26, 26)))
	foot.add_child(_ink_label("英雄激励：1   |   生命骰：5d10   |   熟练加值：+3", 13, true, PvttTokens.COL_INK_MUTED))
	vbox.add_child(foot)

	return vbox

func _select_tab(idx: int) -> void:
	_current_tab = idx
	for i in range(_tab_buttons.size()):
		var is_sel := (i == idx)
		_tab_buttons[i].add_theme_color_override("font_color", Color("#7A3E0A") if is_sel else PvttTokens.COL_INK_MUTED)

	for ch in _right_page_content.get_children():
		_right_page_content.remove_child(ch)
		ch.queue_free()

	# Subtle page-turn fade
	_right_page_content.modulate.a = 0.0
	create_tween().tween_property(_right_page_content, "modulate:a", 1.0, 0.16)

	match idx:
		0: _populate_overview_page()
		1: _populate_skills_page()
		2: _populate_spellbook_page()
		3: _populate_gear_page()
		4: _populate_notes_page()

func _populate_overview_page() -> void:
	_right_page_content.add_child(_ink_label("武器攻击与核心特性", 19, true))
	var attacks := [
		["巨剑 Greatsword", 6, "2d6+3 挥砍（重型、双手）"],
		["标枪 Javelin", 6, "1d6+3 穿刺（投掷 30/120）"],
		["至圣斩 Divine Smite", 6, "额外 +2d8 光耀伤害（1环法术位）"],
	]
	for atk in attacks:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("normal", PvttTokens.make_parchment_card())
		btn.add_theme_stylebox_override("hover", PvttTokens.make_parchment_card(Color(0.95, 0.89, 0.74, 0.95), PvttTokens.COL_BRASS, 4, 8))
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		row.offset_right = -10
		row.offset_top = 4
		row.offset_bottom = -4
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var left_v := VBoxContainer.new()
		left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_v.add_child(_ink_label(atk[0], 15, true))
		left_v.add_child(_ink_label(atk[2], 12, false, PvttTokens.COL_INK_MUTED))
		row.add_child(left_v)
		row.add_child(_ink_label("命中 +%d" % atk[1], 15, true, Color("#8B2323")))
		btn.add_child(row)
		btn.custom_minimum_size = Vector2(0, 56)
		var atk_name: String = atk[0]
		var atk_hit: int = atk[1]
		btn.pressed.connect(func(): _roll_check(atk_name + " 攻击", atk_hit))
		_right_page_content.add_child(btn)

	_right_page_content.add_child(_ink_label("职业特性", 17, true))
	for feat in [
		"• 圣疗术 (Lay on Hands)：25 HP 治疗池，可消耗 5 点解除疾病或毒素。",
		"• 神圣感知 (Divine Sense)：60 尺内感知天界生物、邪魔与不死生物。",
		"• 额外攻击 (Extra Attack)：执行攻击动作时可发动两次武器攻击。",
		"• 引导神力 · 圣化武器：1 分钟内武器命中附加魅力调整值（+2）并散发亮光。",
	]:
		var lbl := _ink_label(feat, 13, false)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_page_content.add_child(lbl)

func _populate_skills_page() -> void:
	_right_page_content.add_child(_ink_label("技能熟练项（点击行掷 d20 检定）", 19, true))
	for sk in SKILLS:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34)
		btn.add_theme_stylebox_override("normal", PvttTokens.make_parchment_card(Color(0.92, 0.87, 0.77, 0.55), Color(0.54, 0.42, 0.25, 0.35), 3, 6))
		btn.add_theme_stylebox_override("hover", PvttTokens.make_parchment_card(Color(0.96, 0.90, 0.75, 0.95), PvttTokens.COL_BRASS, 3, 6))
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 8
		h.offset_right = -8
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mark := "★ " if sk[2] else "○ "
		var l_name := _ink_label(mark + sk[0], 14, sk[2])
		l_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l_mod := _ink_label("%+d" % sk[1], 14, true, Color("#7A5218") if sk[2] else PvttTokens.COL_INK_MUTED)
		h.add_child(l_name)
		h.add_child(l_mod)
		btn.add_child(h)
		var sk_name: String = sk[0]
		var sk_mod: int = sk[1]
		btn.pressed.connect(func(): _roll_check(sk_name, sk_mod))
		_right_page_content.add_child(btn)

func _populate_spellbook_page() -> void:
	_right_page_content.add_child(_ink_label("秘法与神术书 · SPELLBOOK", 19, true))
	_right_page_content.add_child(_ink_label("法术豁免 DC 13   |   法术攻击加值 +5", 13, true, Color("#1E6A85")))

	# Spell Slot Gems Row
	for lvl_spec in [["一环法术位", 4, 4], ["二环法术位", 2, 2]]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", PvttTokens.make_parchment_card())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl := _ink_label(lvl_spec[0], 14, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		for g in range(lvl_spec[2]):
			var path := "res://assets/ui/badges/gem_spell_full.png" if g < lvl_spec[1] else "res://assets/ui/badges/gem_spell_empty.png"
			row.add_child(PvttTokens.make_pixel_icon(path, Vector2(26, 26)))
		card.add_child(row)
		_right_page_content.add_child(card)

	_right_page_content.add_child(_ink_label("已准备法术", 16, true))
	for sp in [
		"• 【1环】祝福术 (Bless) — 3 名盟友攻击与豁免 +1d4（专注）",
		"• 【1环】疗伤术 (Cure Wounds) — 触碰恢复 1d8+2 HP",
		"• 【1环】至圣斩 (Divine Smite) — 命中附带 +2d8 光耀伤害",
		"• 【1环】虔诚护盾 (Shield of Faith) — 目标 AC +2（专注）",
		"• 【2环】次级复原术 (Lesser Restoration) — 解除目盲/耳聋/麻痹/中毒",
		"• 【2环】诚实之域 (Zone of Truth) — 15 尺半径内无法说谎",
	]:
		var lbl := _ink_label(sp, 13, false)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_page_content.add_child(lbl)

func _populate_gear_page() -> void:
	_right_page_content.add_child(_ink_label("行囊与装备 · INVENTORY", 19, true))
	_right_page_content.add_child(_ink_label("金币：142 GP   |   银币：35 SP   |   负重：78 / 240 lb", 13, true, Color("#7A5218")))
	for item in [
		"• 板甲 (Plate Armor) — AC 18，力量需求 15",
		"• 锻铁巨剑 (Greatsword) — 2d6 挥砍",
		"• 银质圣徽护符 (Holy Symbol) — 施法法器",
		"• 治疗药水 × 2 — 恢复 2d4+2 HP",
		"• 探索者行囊（火把×10、麻绳 50ft、干粮 10 日份）",
	]:
		var lbl := _ink_label(item, 14, false)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_page_content.add_child(lbl)

func _populate_notes_page() -> void:
	_right_page_content.add_child(_ink_label("冒险手账 · SESSION NOTES", 19, true))
	var note := _ink_label(
		"第 12 团 · 咆哮壁炉酒馆\n\n" +
		"1. 酒馆老板透露地下苔藓地窖近期传出低沉号角声，商队失踪与哥布林斥候有关。\n" +
		"2. 队伍约定次日黎明前由法师艾尔德林侦测魔法，确认地下密门机关。\n" +
		"3. 线索：沙漠太阳神殿遗迹中的方尖碑拓片仍留在行囊夹层。",
		14, false
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_page_content.add_child(note)

func _roll_check(check_name: String, modifier: int) -> void:
	PvttTokens.dice_roll_requested.emit({
		"actor": "奥德里克爵士",
		"label": check_name,
		"dice": [{"sides": 20, "count": 1}],
		"modifier": modifier,
		"adv_mode": 0,
		"accent_hex": "#D8A657",
	})
	_toast_label.text = "正在投掷 3D 物理骰：%s（修正 %+d）..." % [check_name, modifier]
	_toast_label.visible = true

func _ink_label(text: String, font_size: int = 14, is_bold: bool = false, color: Color = PvttTokens.COL_INK) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if is_bold:
		lbl.add_theme_constant_override("outline_size", 0)
	return lbl
