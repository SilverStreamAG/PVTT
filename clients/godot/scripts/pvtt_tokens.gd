extends Node
## PVTT Design Tokens, StyleBox Builders & D&D 5r Dice Roller (Autoload: PvttTokens)

# --- Color Palette (Gilded Miniature Diorama: BG3 x HD-2D) ---
const COL_OBSIDIAN := Color("#12100E")       # Canvas void / deep frame
const COL_WALNUT := Color("#1B1815")         # Primary panel surface
const COL_WALNUT_ELEV := Color("#241F1B")    # Elevated card / slot
const COL_PARCHMENT := Color("#EDE3CE")      # Grimoire reading surface
const COL_INK := Color("#241B13")            # Sepia ink on parchment
const COL_INK_MUTED := Color("#5A4A3A")      # Secondary sepia ink
const COL_TEXT := Color("#EBE0CB")           # Warm ivory text on dark
const COL_TEXT_MUTED := Color("#A89A84")     # Muted sand text

const COL_BRASS := Color("#D8A657")          # Primary antique brass accent
const COL_BRASS_BRIGHT := Color("#F3CF8A")   # Highlight gold
const COL_BRASS_DIM := Color("#7E6135")      # Subtle border brass
const COL_ARCANE := Color("#56B4D3")         # Arcane cyan (spell slots / magic)
const COL_CRIMSON := Color("#B83B3B")        # HP / damage / danger
const COL_EMERALD := Color("#4E8C62")        # Success / heal / online

# --- Asset Paths ---
const BIOMES := {
	"tavern": {
		"title": "咆哮壁炉酒馆",
		"subtitle": "暖光酒馆 · 第 12 团",
		"badge": "res://assets/ui/badges/biome_tavern.png",
		"preview": "res://assets/biomes/preview_tavern.png",
		"tint": Color(1.0, 0.92, 0.78, 0.08),
	},
	"dungeon": {
		"title": "苔藓领主地窖",
		"subtitle": "幽暗地牢 · 地下二层",
		"badge": "res://assets/ui/badges/biome_dungeon.png",
		"preview": "res://assets/biomes/preview_dungeon.png",
		"tint": Color(0.55, 0.78, 0.92, 0.08),
	},
	"forest": {
		"title": "低语秋林溪谷",
		"subtitle": "林间溪谷 · 边境古道",
		"badge": "res://assets/ui/badges/biome_forest.png",
		"preview": "res://assets/biomes/preview_forest.png",
		"tint": Color(0.65, 0.90, 0.65, 0.08),
	},
	"desert": {
		"title": "沉没巨灵绿洲",
		"subtitle": "沙海绿洲 · 太阳神殿",
		"badge": "res://assets/ui/badges/biome_desert.png",
		"preview": "res://assets/biomes/preview_desert.png",
		"tint": Color(0.98, 0.85, 0.55, 0.08),
	},
	"forge_town": {
		"title": "铁砧巷 · 哥特锻造镇",
		"subtitle": "哥特石板 · 锻造炉工坊",
		"badge": "res://assets/ui/badges/biome_tavern.png",
		"preview": "res://assets/biomes/preview_forge_town.png",
		"tint": Color(1.0, 0.86, 0.68, 0.08),
	},
	"snow_polar": {
		"title": "霜狼前哨 · 极地雪原",
		"subtitle": "极地冰川 · 北欧原木哨屋",
		"badge": "res://assets/ui/badges/biome_forest.png",
		"preview": "res://assets/biomes/preview_snow_polar.png",
		"tint": Color(0.62, 0.86, 1.0, 0.08),
	},
	"arcane_temple": {
		"title": "星象大图书馆 · 奥术圣殿",
		"subtitle": "彩绘圣窗 · 橡木藏书阁",
		"badge": "res://assets/ui/badges/biome_desert.png",
		"preview": "res://assets/biomes/preview_arcane_temple.png",
		"tint": Color(0.76, 0.72, 1.0, 0.08),
	},
	"volcano_planar": {
		"title": "黑曜裂隙 · 熔岩星界圣所",
		"subtitle": "熔岩河 · 双界传送门",
		"badge": "res://assets/ui/badges/biome_dungeon.png",
		"preview": "res://assets/biomes/preview_volcano_planar.png",
		"tint": Color(0.96, 0.52, 0.42, 0.08),
	},
}

signal log_roll_requested(actor: String, label: String, detail: String, accent_hex: String)
signal dice_roll_requested(meta: Dictionary)

func make_brass_box(bg: Color = COL_WALNUT, border: Color = COL_BRASS_DIM, border_w: int = 2, radius: int = 4, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	return sb

func make_parchment_card(bg: Color = Color(0.91, 0.86, 0.76, 0.82), border: Color = Color(0.54, 0.42, 0.25, 0.65), radius: int = 4, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb

func make_pixel_icon(tex_path: String, size_px: Vector2 = Vector2(28, 28)) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load(tex_path)
	tr.custom_minimum_size = size_px
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func parse_roll_command(raw_text: String) -> Dictionary:
	# Parses "/r 2d6+3" or "/roll 8d6" or "/r 1d20-1"
	var s := raw_text.strip_edges().to_lower()
	if s.begins_with("/roll "):
		s = s.substr(6).strip_edges()
	elif s.begins_with("/r "):
		s = s.substr(3).strip_edges()
	else:
		return {}

	s = s.replace(" ", "")
	var re := RegEx.new()
	re.compile("^(\\d*)d(4|6|8|10|12|20)([+-]\\d+)?$")
	var m := re.search(s)
	if m == null:
		return {}
	var cnt := clampi(int(m.get_string(1)) if not m.get_string(1).is_empty() else 1, 1, 12)
	var sides := int(m.get_string(2))
	var mod := int(m.get_string(3)) if not m.get_string(3).is_empty() else 0
	return {
		"dice": [{"sides": sides, "count": cnt}],
		"modifier": mod,
		"formula": "%dd%d%s" % [cnt, sides, (m.get_string(3))],
	}

func roll_d20(modifier: int = 0, adv_mode: int = 0) -> Dictionary:
	var r1 := randi_range(1, 20)
	var r2 := randi_range(1, 20)
	var chosen := r1
	if adv_mode == 1:
		chosen = maxi(r1, r2)
	elif adv_mode == -1:
		chosen = mini(r1, r2)
	return {
		"r1": r1, "r2": r2, "chosen": chosen,
		"total": chosen + modifier, "mod": modifier, "adv_mode": adv_mode,
		"is_crit": chosen == 20, "is_fumble": chosen == 1,
	}

func roll_dice(count: int, sides: int, modifier: int = 0) -> Dictionary:
	var rolls: Array[int] = []
	var sum_val := 0
	for i in range(count):
		var v := randi_range(1, sides)
		rolls.append(v)
		sum_val += v
	return {
		"rolls": rolls,
		"total": sum_val + modifier,
		"formula": "%dd%d%s" % [count, sides, ("+%d" % modifier if modifier > 0 else (str(modifier) if modifier < 0 else ""))],
	}
