extends Node
## PVTT 全局统一状态中心与 5r 引擎单一真源桥接层（Autoload: GameState）
## 职责：
## 1. 作为 PVTT UI（PlaytableHUD / GrimoireSheet / SpellVFXPlayer）与 D&D 5r 底层引擎（ActionBus / Compendium5r / EffectManager）的双向桥接。
## 2. 所有战斗状态变更（HP、临时 HP、先攻推进、长休）统一经由 ActionBus.dispatch() 驱动，避免 UI 与规则引擎双源分裂（Split-Brain）。

signal biome_changed(biome_key: String)
signal turn_changed(round_num: int, active_index: int)
signal adv_mode_changed(mode: int)
signal vitals_changed(actor_id: String)
signal spell_slots_changed(actor_id: String)
signal action_economy_changed(actor_id: String)
signal conditions_changed(actor_id: String, conditions: Array, exhaustion_level: int)
signal combatants_changed()
signal spell_vfx_requested(vfx_id: String, meta: Dictionary)

const SUPPORTED_VFX_SPELLS := {
	"fireball": true,
	"fire_bolt": true,
	"magic_missile": true,
	"thunderwave": true,
	"cure_wounds": true,
	"divine_smite": true,
	"bless": true,
	"shield": true,
}

var current_biome: String = "tavern"
var round_num: int = 1
var active_turn_index: int = 0
var adv_mode: int = 0 # 0=普通, 1=优势, -1=劣势
var player_id: String = "aldrich"
var _bootstrapping_bus: bool = false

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
		"conditions": [],
		"exhaustion_level": 0,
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
		"conditions": [],
		"exhaustion_level": 0,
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
		"conditions": [],
		"exhaustion_level": 0,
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
		"conditions": [],
		"exhaustion_level": 0,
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
		"conditions": [],
		"exhaustion_level": 0,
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
		"conditions": [],
		"exhaustion_level": 0,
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

func _ready() -> void:
	_connect_action_bus()
	_bootstrap_action_bus_state()

func _connect_action_bus() -> void:
	if ActionBus == null:
		return
	if not ActionBus.token_hp_changed.is_connected(_on_bus_hp_changed):
		ActionBus.token_hp_changed.connect(_on_bus_hp_changed)
	if not ActionBus.token_temp_hp_changed.is_connected(_on_bus_temp_hp_changed):
		ActionBus.token_temp_hp_changed.connect(_on_bus_temp_hp_changed)
	if not ActionBus.turn_advanced.is_connected(_on_bus_turn_advanced):
		ActionBus.turn_advanced.connect(_on_bus_turn_advanced)
	if not ActionBus.turn_resources_changed.is_connected(_on_bus_turn_resources_changed):
		ActionBus.turn_resources_changed.connect(_on_bus_turn_resources_changed)
	if not ActionBus.token_conditions_changed.is_connected(_on_bus_conditions_changed):
		ActionBus.token_conditions_changed.connect(_on_bus_conditions_changed)
	if not ActionBus.spell_cast_resolved.is_connected(_on_bus_spell_resolved):
		ActionBus.spell_cast_resolved.connect(_on_bus_spell_resolved)
	if not ActionBus.aoe_resolved.is_connected(_on_bus_spell_resolved):
		ActionBus.aoe_resolved.connect(_on_bus_spell_resolved)
	if not ActionBus.combat_log_emitted.is_connected(_on_bus_combat_log):
		ActionBus.combat_log_emitted.connect(_on_bus_combat_log)
	if not ActionBus.dice_rolled.is_connected(_on_bus_dice_rolled):
		ActionBus.dice_rolled.connect(_on_bus_dice_rolled)

func _bootstrap_action_bus_state() -> void:
	if ActionBus == null:
		return
	_bootstrapping_bus = true
	var init_order: Array[Dictionary] = []
	for c in combatants:
		ActionBus.register_token_hp(
			str(c["id"]),
			int(c["hp"]),
			int(c["max_hp"]),
			int(c.get("temp_hp", 0))
		)
		init_order.append({
			"instance_id": str(c["id"]),
			"name": str(c["name"]),
			"initiative": int(c.get("init", 10)),
		})
	ActionBus.dispatch({
		"type": "ADVANCE_TURN",
		"action_cmd": "start",
		"initiative_order": init_order,
		"skip_undo": true,
	})
	_bootstrapping_bus = false

func _on_bus_hp_changed(instance_id: String, new_hp: int, max_hp: int) -> void:
	var target := get_combatant(instance_id)
	if target.is_empty():
		return
	target["hp"] = new_hp
	if max_hp > 0:
		target["max_hp"] = max_hp
	vitals_changed.emit(instance_id)

func _on_bus_temp_hp_changed(instance_id: String, temp_hp: int) -> void:
	var target := get_combatant(instance_id)
	if target.is_empty():
		return
	target["temp_hp"] = maxi(0, temp_hp)
	vitals_changed.emit(instance_id)

func _on_bus_turn_advanced(combat_state: Dictionary) -> void:
	if _bootstrapping_bus or combatants.is_empty():
		return
	var count := combatants.size()
	var raw_idx := int(combat_state.get("current_index", active_turn_index))
	var base_round := maxi(1, int(combat_state.get("round", round_num)))

	# ActionBus.ADVANCE_TURN("next") 持续递增 current_index，此处按参战人数折叠并同步轮次
	var wrapped_rounds := int(raw_idx / count) if raw_idx >= 0 else 0
	var next_idx := posmod(raw_idx, count)
	round_num = base_round + wrapped_rounds
	active_turn_index = next_idx

	# 若 initiative_order 携带明确 instance_id，优先按 ID 对齐
	var order: Variant = combat_state.get("initiative_order", [])
	if order is Array and not (order as Array).is_empty():
		var order_arr: Array = order as Array
		var entry: Variant = order_arr[posmod(raw_idx, order_arr.size())]
		var entry_id := ""
		if entry is Dictionary:
			entry_id = str((entry as Dictionary).get("instance_id", (entry as Dictionary).get("id", "")))
		elif entry is String:
			entry_id = str(entry)
		if not entry_id.is_empty():
			for i in range(combatants.size()):
				if combatants[i]["id"] == entry_id:
					active_turn_index = i
					break

	var active := combatants[active_turn_index]
	active["action_economy"] = {"action": true, "bonus": true, "reaction": true}
	action_economy_changed.emit(str(active["id"]))
	turn_changed.emit(round_num, active_turn_index)

func _on_bus_turn_resources_changed(instance_id: String, resources: Dictionary) -> void:
	var target := get_combatant(instance_id)
	if target.is_empty():
		return
	var econ: Dictionary = target.get("action_economy", {"action": true, "bonus": true, "reaction": true})
	if resources.has("action"):
		econ["action"] = bool(resources["action"])
	if resources.has("bonus_action"):
		econ["bonus"] = bool(resources["bonus_action"])
	elif resources.has("bonus"):
		econ["bonus"] = bool(resources["bonus"])
	if resources.has("reaction"):
		econ["reaction"] = bool(resources["reaction"])
	target["action_economy"] = econ
	action_economy_changed.emit(instance_id)

func _on_bus_conditions_changed(instance_id: String, conditions: Array, exhaustion_level: int) -> void:
	var target := get_combatant(instance_id)
	if target.is_empty():
		return
	target["conditions"] = conditions.duplicate()
	target["exhaustion_level"] = exhaustion_level
	conditions_changed.emit(instance_id, conditions, exhaustion_level)

func _on_bus_spell_resolved(result: Dictionary) -> void:
	var raw_id := str(result.get("spell_id", result.get("id", ""))).strip_edges().to_lower()
	if SUPPORTED_VFX_SPELLS.has(raw_id):
		spell_vfx_requested.emit(raw_id, result)

func _on_bus_combat_log(bbcode: String) -> void:
	if _bootstrapping_bus or bbcode.strip_edges().is_empty():
		return
	PvttTokens.log_roll_requested.emit("5r 规则引擎", "战斗裁决", bbcode, "#56B4D3")

func _on_bus_dice_rolled(result: Dictionary) -> void:
	if _bootstrapping_bus or result.is_empty():
		return
	var roller := str(result.get("roller", "5r 规则引擎"))
	var label := str(result.get("label", result.get("formula", "规则掷骰")))
	var total := int(result.get("total", 0))
	var breakdown := str(result.get("breakdown", result.get("formula", "")))
	var detail := "结果：[b]%d[/b]（%s）" % [total, breakdown]
	PvttTokens.log_roll_requested.emit(roller, label, detail, "#D8A657")

# --- Compendium5r & CharacterData 便捷桥接 ---

func get_compendium_stats() -> Dictionary:
	if Compendium5r == null:
		return {"spells": 0, "monsters": 0, "classes": 0, "weapons": 0, "armors": 0}
	return {
		"spells": Compendium5r.search_spells().size(),
		"monsters": Compendium5r.search_monsters().size(),
		"classes": Compendium5r.get_all_classes().size(),
		"weapons": Compendium5r.get_all_weapons().size(),
		"armors": Compendium5r.get_all_armors().size(),
	}

func get_spell_data(spell_id: String) -> Dictionary:
	if Compendium5r == null:
		return {}
	return Compendium5r.get_spell(spell_id)

func get_monster_data(monster_id: String) -> Dictionary:
	if Compendium5r == null:
		return {}
	return Compendium5r.get_monster(monster_id)

func load_character_sheet(json_path: String) -> CharacterData:
	return CharacterData.load_from_file(json_path)

# --- 核心状态读写 API（统一经由 ActionBus 驱动） ---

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
	var prev_actor := get_active_combatant()
	if ActionBus != null:
		if not prev_actor.is_empty():
			ActionBus.dispatch({
				"type": "END_TURN",
				"instance_id": str(prev_actor["id"]),
				"skip_undo": true,
			})
		ActionBus.dispatch({
			"type": "ADVANCE_TURN",
			"action_cmd": "next",
			"skip_undo": true,
		})
		var next_actor := get_active_combatant()
		if not next_actor.is_empty():
			ActionBus.dispatch({
				"type": "START_TURN",
				"instance_id": str(next_actor["id"]),
				"skip_undo": true,
			})
		return next_actor

	# Fallback（无 ActionBus 时）
	active_turn_index += 1
	if active_turn_index >= combatants.size():
		active_turn_index = 0
		round_num += 1
	var active := combatants[active_turn_index]
	active["action_economy"] = {"action": true, "bonus": true, "reaction": true}
	action_economy_changed.emit(str(active["id"]))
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
	spell_slots_changed.emit(str(target["id"]))
	return true

func consume_action(kind: String, actor_id: String = "") -> bool:
	var target := get_active_combatant() if actor_id.is_empty() else get_combatant(actor_id)
	if target.is_empty():
		return false
	var econ: Dictionary = target.get("action_economy", {})
	if not bool(econ.get(kind, false)):
		return false
	econ[kind] = false
	action_economy_changed.emit(str(target["id"]))
	return true

func apply_damage(actor_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var target := get_combatant(actor_id)
	if target.is_empty():
		return
	if ActionBus != null:
		ActionBus.dispatch({
			"type": "CHANGE_HP",
			"instance_id": actor_id,
			"delta": -amount,
		})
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
	if ActionBus != null:
		ActionBus.dispatch({
			"type": "CHANGE_HP",
			"instance_id": actor_id,
			"delta": amount,
		})
		return
	target["hp"] = mini(int(target["max_hp"]), int(target["hp"]) + amount)
	vitals_changed.emit(actor_id)

func set_temp_hp(actor_id: String, amount: int) -> void:
	var target := get_combatant(actor_id)
	if target.is_empty():
		return
	if ActionBus != null:
		ActionBus.dispatch({
			"type": "SET_TEMP_HP",
			"instance_id": actor_id,
			"amount": maxi(0, amount),
		})
		return
	target["temp_hp"] = maxi(int(target.get("temp_hp", 0)), maxi(0, amount))
	vitals_changed.emit(actor_id)

func long_rest(allies_only: bool = true) -> void:
	for c in combatants:
		if allies_only and not bool(c.get("ally", false)):
			continue
		var cid := str(c["id"])
		var max_hp := int(c["max_hp"])
		var missing := max_hp - int(c["hp"])
		if ActionBus != null and missing > 0:
			ActionBus.dispatch({
				"type": "CHANGE_HP",
				"instance_id": cid,
				"delta": missing,
				"skip_undo": true,
			})
		else:
			c["hp"] = max_hp
			vitals_changed.emit(cid)
		var max_slots: Dictionary = c.get("max_spell_slots", {})
		var cur_slots: Dictionary = c.get("spell_slots", {})
		for lvl in max_slots.keys():
			cur_slots[lvl] = int(max_slots[lvl])
		c["action_economy"] = {"action": true, "bonus": true, "reaction": true}
		spell_slots_changed.emit(cid)
		action_economy_changed.emit(cid)

func short_rest(allies_only: bool = true) -> void:
	for c in combatants:
		if allies_only and not bool(c.get("ally", false)):
			continue
		var cid := str(c["id"])
		var cur_hp := int(c["hp"])
		var max_hp := int(c["max_hp"])
		if cur_hp > 0 and cur_hp < max_hp:
			var heal_amt := mini(max_hp - cur_hp, randi_range(1, 8) + 2)
			if ActionBus != null:
				ActionBus.dispatch({
					"type": "CHANGE_HP",
					"instance_id": cid,
					"delta": heal_amt,
					"skip_undo": true,
				})
			else:
				c["hp"] = mini(max_hp, cur_hp + heal_amt)
				vitals_changed.emit(cid)
		var max_slots: Dictionary = c.get("max_spell_slots", {})
		var cur_slots: Dictionary = c.get("spell_slots", {})
		if max_slots.has(1):
			cur_slots[1] = mini(int(max_slots[1]), int(cur_slots.get(1, 0)) + 1)
		c["action_economy"] = {"action": true, "bonus": true, "reaction": true}
		spell_slots_changed.emit(cid)
		action_economy_changed.emit(cid)
