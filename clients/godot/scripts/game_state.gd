extends Node
## PVTT 全局统一状态中心（Autoload: GameState）
## 集中管理生态、先攻回合、动作经济、角色生命值/法术位与检定优劣势，供 PlaytableHUD、GrimoireSheet 等场景双向同步。

signal biome_changed(biome_key: String)
signal turn_changed(round_num: int, active_index: int)
signal adv_mode_changed(mode: int)
signal vitals_changed(actor_id: String)
signal spell_slots_changed(actor_id: String)
signal action_economy_changed(actor_id: String)
signal combatants_changed()

var current_biome: String = "tavern"
var round_num: int = 1
var active_turn_index: int = 0
var adv_mode: int = 0 # 0=普通, 1=优势, -1=劣势
var player_id: String = "aldrich"

var combatants: Array[Dictionary] = [
	{
		"id": "aldrich",
		"name": "奥德里克",
		"full_name": "奥德里克爵士",
		"level": 5,
		"class_desc": "Lv.5 圣武士 · 奉献之誓 · 人类",
		"init": 21,
		"init_mod": 1,
		"hp": 44,
		"max_hp": 44,
		"temp_hp": 10,
		"ac": 18,
		"speed_ft": 30,
		"passive_perception": 14,
		"portrait": "res://assets/ui/portraits/portrait_paladin.png",
		"ally": true,
		"inspiration": 1,
		"hit_dice": "5d10",
		"prof_bonus": 3,
		"spell_dc": 13,
		"spell_atk": 5,
		"spell_slots": {1: 4, 2: 2},
		"max_spell_slots": {1: 4, 2: 2},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
	{
		"id": "eldrin",
		"name": "艾尔德林",
		"full_name": "艾尔德林",
		"level": 5,
		"class_desc": "Lv.5 法师 · 塑能学派 · 高等精灵",
		"init": 18,
		"init_mod": 3,
		"hp": 32,
		"max_hp": 32,
		"temp_hp": 0,
		"ac": 15,
		"speed_ft": 30,
		"passive_perception": 13,
		"portrait": "res://assets/ui/portraits/portrait_wizard.png",
		"ally": true,
		"inspiration": 0,
		"hit_dice": "5d6",
		"prof_bonus": 3,
		"spell_dc": 15,
		"spell_atk": 7,
		"spell_slots": {1: 4, 2: 3, 3: 2},
		"max_spell_slots": {1: 4, 2: 3, 3: 2},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
	{
		"id": "sylvia",
		"name": "西尔维娅",
		"full_name": "西尔维娅",
		"level": 5,
		"class_desc": "Lv.5 游侠 · 幽域追踪者 · 木精灵",
		"init": 16,
		"init_mod": 4,
		"hp": 38,
		"max_hp": 38,
		"temp_hp": 0,
		"ac": 16,
		"speed_ft": 35,
		"passive_perception": 16,
		"portrait": "res://assets/ui/portraits/portrait_ranger.png",
		"ally": true,
		"inspiration": 1,
		"hit_dice": "5d10",
		"prof_bonus": 3,
		"spell_dc": 13,
		"spell_atk": 5,
		"spell_slots": {1: 4, 2: 2},
		"max_spell_slots": {1: 4, 2: 2},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
	{
		"id": "goblin_archer",
		"name": "哥布林弓手",
		"full_name": "哥布林弓手",
		"level": 1,
		"class_desc": "小型类人生物 · 中立邪恶",
		"init": 14,
		"init_mod": 2,
		"hp": 11,
		"max_hp": 14,
		"temp_hp": 0,
		"ac": 13,
		"speed_ft": 30,
		"passive_perception": 9,
		"portrait": "res://assets/ui/portraits/portrait_goblin.png",
		"ally": false,
		"inspiration": 0,
		"hit_dice": "2d6",
		"prof_bonus": 2,
		"spell_slots": {},
		"max_spell_slots": {},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
	{
		"id": "orc_berserker",
		"name": "兽人狂战",
		"full_name": "兽人狂战",
		"level": 2,
		"class_desc": "中型类人生物 · 混乱邪恶",
		"init": 11,
		"init_mod": 1,
		"hp": 24,
		"max_hp": 30,
		"temp_hp": 0,
		"ac": 14,
		"speed_ft": 30,
		"passive_perception": 10,
		"portrait": "res://assets/ui/portraits/portrait_orc.png",
		"ally": false,
		"inspiration": 0,
		"hit_dice": "4d8",
		"prof_bonus": 2,
		"spell_slots": {},
		"max_spell_slots": {},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
	{
		"id": "warg",
		"name": "座狼",
		"full_name": "座狼",
		"level": 1,
		"class_desc": "大型怪兽 · 中立邪恶",
		"init": 8,
		"init_mod": 1,
		"hp": 26,
		"max_hp": 26,
		"temp_hp": 0,
		"ac": 13,
		"speed_ft": 50,
		"passive_perception": 14,
		"portrait": "res://assets/ui/portraits/portrait_warg.png",
		"ally": false,
		"inspiration": 0,
		"hit_dice": "4d10",
		"prof_bonus": 2,
		"spell_slots": {},
		"max_spell_slots": {},
		"action_economy": {"action": true, "bonus": true, "reaction": true},
	},
]

const PLAYER_ABILITIES := [
	["力量 STR", 16, 3, true],
	["敏捷 DEX", 12, 1, false],
	["体质 CON", 15, 2, false],
	["智力 INT", 10, 0, false],
	["感知 WIS", 13, 1, true],
	["魅力 CHA", 14, 2, true],
]

const PLAYER_SKILLS := [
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

func get_combatant(actor_id: String) -> Dictionary:
	for c in combatants:
		if c["id"] == actor_id:
			return c
	return {}

func get_player() -> Dictionary:
	var p := get_combatant(player_id)
	if not p.is_empty():
		return p
	return combatants[0] if not combatants.is_empty() else {}

func get_active_combatant() -> Dictionary:
	if combatants.is_empty():
		return {}
	return combatants[clampi(active_turn_index, 0, combatants.size() - 1)]

func set_biome(biome_key: String) -> void:
	if not PvttTokens.BIOMES.has(biome_key):
		return
	if current_biome == biome_key:
		return
	current_biome = biome_key
	biome_changed.emit(biome_key)

func cycle_adv_mode() -> int:
	adv_mode = 1 if adv_mode == 0 else (-1 if adv_mode == 1 else 0)
	adv_mode_changed.emit(adv_mode)
	return adv_mode

func advance_turn() -> Dictionary:
	if combatants.is_empty():
		return {}
	active_turn_index += 1
	if active_turn_index >= combatants.size():
		active_turn_index = 0
		round_num += 1
	var active := combatants[active_turn_index]
	active["action_economy"] = {"action": true, "bonus": true, "reaction": true}
	action_economy_changed.emit(active["id"])
	turn_changed.emit(round_num, active_turn_index)
	return active

func get_spell_slots(level: int, actor_id: String = "") -> int:
	var target := get_player() if actor_id.is_empty() else get_combatant(actor_id)
	if target.is_empty():
		return 0
	var slots: Dictionary = target.get("spell_slots", {})
	return int(slots.get(level, 0))

func get_max_spell_slots(level: int, actor_id: String = "") -> int:
	var target := get_player() if actor_id.is_empty() else get_combatant(actor_id)
	if target.is_empty():
		return 0
	var slots: Dictionary = target.get("max_spell_slots", {})
	return int(slots.get(level, 0))

func consume_spell_slot(level: int, actor_id: String = "") -> bool:
	if level <= 0:
		return true
	var target := get_player() if actor_id.is_empty() else get_combatant(actor_id)
	if target.is_empty():
		return false
	var slots: Dictionary = target.get("spell_slots", {})
	var cur := int(slots.get(level, 0))
	if cur <= 0:
		return false
	slots[level] = cur - 1
	spell_slots_changed.emit(target["id"])
	return true

func consume_action(kind: String, actor_id: String = "") -> bool:
	var target := get_active_combatant() if actor_id.is_empty() else get_combatant(actor_id)
	if target.is_empty():
		return false
	var econ: Dictionary = target.get("action_economy", {})
	if not bool(econ.get(kind, false)):
		return false
	econ[kind] = false
	action_economy_changed.emit(target["id"])
	return true

func apply_damage(actor_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var target := get_combatant(actor_id)
	if target.is_empty():
		return
	var remaining := amount
	var temp_hp := int(target.get("temp_hp", 0))
	if temp_hp > 0:
		var absorbed := mini(temp_hp, remaining)
		target["temp_hp"] = temp_hp - absorbed
		remaining -= absorbed
	if remaining > 0:
		target["hp"] = maxi(0, int(target["hp"]) - remaining)
	vitals_changed.emit(actor_id)

func apply_heal(actor_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var target := get_combatant(actor_id)
	if target.is_empty():
		return
	target["hp"] = mini(int(target["max_hp"]), int(target["hp"]) + amount)
	vitals_changed.emit(actor_id)

func long_rest(allies_only: bool = true) -> void:
	for c in combatants:
		if allies_only and not bool(c.get("ally", false)):
			continue
		c["hp"] = int(c["max_hp"])
		var max_slots: Dictionary = c.get("max_spell_slots", {})
		var cur_slots: Dictionary = c.get("spell_slots", {})
		for lvl in max_slots.keys():
			cur_slots[lvl] = int(max_slots[lvl])
		c["action_economy"] = {"action": true, "bonus": true, "reaction": true}
		vitals_changed.emit(c["id"])
		spell_slots_changed.emit(c["id"])
		action_economy_changed.emit(c["id"])
