extends Control
## PVTT Godot 4 主应用外壳：协调战役大厅、跑团主桌面、全局魔法书角色卡与 Dice So Nice 3D 掷骰层

@onready var campaign_hall: CampaignHall = $CampaignHall
@onready var playtable_hud: PlaytableHUD = $PlaytableHUD
@onready var grimoire_sheet: GrimoireSheet = $GrimoireSheet
@onready var dice_layer: DiceSoNiceLayer = $DiceSoNiceLayer

func _ready() -> void:
	campaign_hall.enter_tabletop_requested.connect(_on_enter_tabletop)
	campaign_hall.open_grimoire_requested.connect(_on_open_grimoire)
	playtable_hud.back_to_hall_requested.connect(_on_back_to_hall)
	playtable_hud.open_grimoire_requested.connect(_on_open_grimoire)
	playtable_hud.dice_theme_cycle_requested.connect(_on_cycle_dice_theme)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			if grimoire_sheet.visible:
				grimoire_sheet.close_grimoire()
			else:
				grimoire_sheet.open_grimoire()
			get_viewport().set_input_as_handled()

func _on_enter_tabletop(biome_key: String) -> void:
	campaign_hall.visible = false
	playtable_hud.visible = true
	playtable_hud.set_biome(biome_key)

func _on_back_to_hall() -> void:
	playtable_hud.visible = false
	campaign_hall.visible = true

func _on_open_grimoire() -> void:
	grimoire_sheet.open_grimoire()

func _on_cycle_dice_theme() -> void:
	var theme_name := dice_layer.cycle_theme()
	playtable_hud.set_dice_theme_label(theme_name)
