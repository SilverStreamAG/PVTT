extends Control
class_name CampaignHall
## PVTT 战役大厅（Campaign Hall）：顶栏导航 + 左侧像素工具栏 + 四生态实景战役书架

signal enter_tabletop_requested(biome_key: String)
signal open_grimoire_requested()

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	# 1. Warm obsidian full background
	var bg := ColorRect.new()
	bg.color = PvttTokens.COL_OBSIDIAN
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	# 2. Top Navigation Bar
	root_vbox.add_child(_build_top_bar())

	# 3. Body: Left Pixel Rail + Main Campaign Grid
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 0)
	root_vbox.add_child(body_hbox)

	body_hbox.add_child(_build_left_rail())
	body_hbox.add_child(_build_main_content())

func _build_top_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.custom_minimum_size = Vector2(0, 68)
	var sb := PvttTokens.make_brass_box(PvttTokens.COL_WALNUT, PvttTokens.COL_BRASS_DIM, 0, 0, 12)
	sb.border_width_bottom = 2
	bar.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	bar.add_child(hbox)

	# Brand Emblem
	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 10)
	brand.add_child(PvttTokens.make_pixel_icon("res://assets/ui/badges/logo_pvtt.png", Vector2(40, 40)))
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	var lbl_logo := Label.new()
	lbl_logo.text = "PVTT"
	lbl_logo.add_theme_font_size_override("font_size", 22)
	lbl_logo.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	title_box.add_child(lbl_logo)
	var lbl_sub := Label.new()
	lbl_sub.text = "D&D 5r 虚拟桌面"
	lbl_sub.add_theme_font_size_override("font_size", 11)
	lbl_sub.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	title_box.add_child(lbl_sub)
	brand.add_child(title_box)
	hbox.add_child(brand)

	# Nav Tabs
	var nav_items := [
		["战役大厅", true, Callable()],
		["跑团桌面", false, func(): enter_tabletop_requested.emit("tavern")],
		["角色魔典", false, func(): open_grimoire_requested.emit()],
		["规则图鉴", false, Callable()],
		["素材宝库", false, Callable()],
	]
	for item in nav_items:
		var btn := Button.new()
		btn.text = item[0]
		btn.flat = true
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT if item[1] else PvttTokens.COL_TEXT_MUTED)
		if item[2].is_valid():
			btn.pressed.connect(item[2])
		hbox.add_child(btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Search Box
	var search := LineEdit.new()
	search.placeholder_text = "搜索战役、法术、规则..."
	search.custom_minimum_size = Vector2(280, 36)
	hbox.add_child(search)

	# Live Session Pill
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(PvttTokens.COL_WALNUT_ELEV, PvttTokens.COL_BRASS_DIM, 1, 4, 8))
	var pill_h := HBoxContainer.new()
	pill_h.add_theme_constant_override("separation", 6)
	var dot := ColorRect.new()
	dot.color = PvttTokens.COL_EMERALD
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill_h.add_child(dot)
	var pill_lbl := Label.new()
	pill_lbl.text = "联机中 · 5 位冒险者"
	pill_lbl.add_theme_font_size_override("font_size", 13)
	pill_lbl.add_theme_color_override("font_color", PvttTokens.COL_TEXT)
	pill_h.add_child(pill_lbl)
	pill.add_child(pill_h)
	hbox.add_child(pill)

	# DM Avatar
	var dm_box := HBoxContainer.new()
	dm_box.add_theme_constant_override("separation", 8)
	dm_box.add_child(PvttTokens.make_pixel_icon("res://assets/ui/portraits/portrait_wizard.png", Vector2(40, 40)))
	var dm_lbl := Label.new()
	dm_lbl.text = "DM · 银泽"
	dm_lbl.add_theme_font_size_override("font_size", 14)
	dm_lbl.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	dm_box.add_child(dm_lbl)
	hbox.add_child(dm_box)

	return bar

func _build_left_rail() -> PanelContainer:
	var rail := PanelContainer.new()
	rail.custom_minimum_size = Vector2(76, 0)
	var sb := PvttTokens.make_brass_box(PvttTokens.COL_WALNUT, PvttTokens.COL_BRASS_DIM, 0, 0, 10)
	sb.border_width_right = 2
	rail.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	rail.add_child(vbox)

	var rail_specs := [
		["res://assets/ui/nav/nav_campaigns.png", "战役大厅", true, Callable()],
		["res://assets/ui/nav/nav_tabletop.png", "进入跑团桌面", false, func(): enter_tabletop_requested.emit("tavern")],
		["res://assets/ui/nav/nav_map_studio.png", "HD-2D 地编工坊", false, func(): enter_tabletop_requested.emit("forest")],
		["res://assets/ui/nav/nav_grimoire.png", "翻开角色魔法书 (C)", false, func(): open_grimoire_requested.emit()],
		["res://assets/ui/nav/nav_bestiary.png", "怪物图鉴", false, Callable()],
		["res://assets/ui/nav/nav_vault.png", "像素素材宝库", false, Callable()],
		["res://assets/ui/nav/nav_chat.png", "跑团通讯录", false, Callable()],
		["res://assets/ui/nav/nav_settings.png", "平台设置", false, Callable()],
	]
	for spec in rail_specs:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(54, 54)
		btn.tooltip_text = spec[1]
		if spec[2]:
			btn.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(Color("#2D2418"), PvttTokens.COL_BRASS, 2, 4, 6))
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(PvttTokens.make_pixel_icon(spec[0], Vector2(36, 36)))
		btn.add_child(center)
		if spec[3].is_valid():
			btn.pressed.connect(spec[3])
		vbox.add_child(btn)

	return rail

func _build_main_content() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 32)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 22)
	margin.add_child(vbox)

	# Header Row
	var header := HBoxContainer.new()
	var h_left := VBoxContainer.new()
	var title := Label.new()
	title.text = "战役书架 · CAMPAIGN HALL"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	h_left.add_child(title)
	var sub := Label.new()
	sub.text = "4 个活跃 HD-2D 战术战役 · 点击任意场景进入跑团桌，或翻开角色魔法书"
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	h_left.add_child(sub)
	header.add_child(h_left)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	var btn_grimoire := Button.new()
	btn_grimoire.text = "  翻开角色魔法书 (C)"
	btn_grimoire.icon = load("res://assets/ui/nav/nav_grimoire.png")
	btn_grimoire.expand_icon = true
	btn_grimoire.custom_minimum_size = Vector2(210, 44)
	btn_grimoire.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(Color("#322618"), PvttTokens.COL_BRASS, 2, 4, 8))
	btn_grimoire.pressed.connect(func(): open_grimoire_requested.emit())
	header.add_child(btn_grimoire)
	vbox.add_child(header)

	# 2x2 Biome Campaign Cards Grid
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	vbox.add_child(grid)

	for biome_key in ["tavern", "dungeon", "forest", "desert", "forge_town", "snow_polar", "arcane_temple", "volcano_planar"]:
		grid.add_child(_build_campaign_card(biome_key))

	return scroll

func _build_campaign_card(biome_key: String) -> PanelContainer:
	var info: Dictionary = PvttTokens.BIOMES[biome_key]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(PvttTokens.COL_WALNUT, PvttTokens.COL_BRASS_DIM, 2, 5, 14))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	# HD-2D Preview Banner
	var img_wrap := PanelContainer.new()
	img_wrap.add_theme_stylebox_override("panel", PvttTokens.make_brass_box(PvttTokens.COL_OBSIDIAN, PvttTokens.COL_BRASS_DIM, 1, 3, 2))
	var preview := TextureRect.new()
	preview.texture = load(info["preview"])
	preview.custom_minimum_size = Vector2(0, 270)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img_wrap.add_child(preview)
	vbox.add_child(img_wrap)

	# Bottom Info Row
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(PvttTokens.make_pixel_icon(info["badge"], Vector2(46, 46)))

	var text_v := VBoxContainer.new()
	text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl_t := Label.new()
	lbl_t.text = info["title"]
	lbl_t.add_theme_font_size_override("font_size", 20)
	lbl_t.add_theme_color_override("font_color", PvttTokens.COL_BRASS_BRIGHT)
	text_v.add_child(lbl_t)
	var lbl_s := Label.new()
	lbl_s.text = info["subtitle"]
	lbl_s.add_theme_font_size_override("font_size", 13)
	lbl_s.add_theme_color_override("font_color", PvttTokens.COL_TEXT_MUTED)
	text_v.add_child(lbl_s)
	row.add_child(text_v)

	var btn_enter := Button.new()
	btn_enter.text = "进入跑团桌"
	btn_enter.custom_minimum_size = Vector2(138, 42)
	btn_enter.add_theme_stylebox_override("normal", PvttTokens.make_brass_box(Color("#382A19"), PvttTokens.COL_BRASS, 2, 4, 8))
	btn_enter.pressed.connect(func(): enter_tabletop_requested.emit(biome_key))
	row.add_child(btn_enter)

	vbox.add_child(row)
	return card
