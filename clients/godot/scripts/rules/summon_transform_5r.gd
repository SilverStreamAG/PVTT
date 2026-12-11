class_name SummonTransform5r
extends RefCounted

# 2024 D&D 5r (SRD 5.2) Summon, Familiar, Wild Shape & Polymorph Stat Blocks
# Uses existing registered token assets as clean visual placeholders.

const SUMMON_TEMPLATES: Dictionary = {
	"familiar_owl": {
		"id": "familiar_owl",
		"name": "魔宠·猫头鹰",
		"asset_id": "monster_goblin",
		"hp": 1,
		"ac": 11,
		"speed_ft": 60,
		"size_tiles": 1,
		"is_familiar": true,
		"can_help": true,
		"deliver_touch_spells": true,
		"quick_actions": [
			{"label": "协助 (Help)", "roll": "1d20+3", "damage": "0", "damage_type": "none", "range_ft": 5},
		],
	},
	"familiar_raven": {
		"id": "familiar_raven",
		"name": "魔宠·渡鸦",
		"asset_id": "monster_goblin",
		"hp": 2,
		"ac": 12,
		"speed_ft": 50,
		"size_tiles": 1,
		"is_familiar": true,
		"can_help": true,
		"deliver_touch_spells": true,
		"quick_actions": [
			{"label": "协助 (Help)", "roll": "1d20+2", "damage": "0", "damage_type": "none", "range_ft": 5},
		],
	},
	"steed_warhorse": {
		"id": "steed_warhorse",
		"name": "异界战马 (Find Steed)",
		"asset_id": "hero_knight",
		"hp_base": 5,
		"hp_per_slot": 10,
		"ac_base": 10,
		"ac_per_slot": 1,
		"speed_ft": 60,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "异界铁蹄", "roll": "1d20+7", "damage": "1d8+4", "damage_type": "radiant", "range_ft": 5},
		],
	},
	"spiritual_weapon": {
		"id": "spiritual_weapon",
		"name": "灵体武器",
		"asset_id": "hero_knight",
		"hp": 1,
		"ac": 20,
		"speed_ft": 20,
		"size_tiles": 1,
		"invulnerable": true,
		"quick_actions": [
			{"label": "力场斩击", "roll": "1d20+8", "damage": "1d8+4", "damage_type": "force", "range_ft": 5},
		],
	},
	"undead_skeleton": {
		"id": "undead_skeleton",
		"name": "召唤骷髅",
		"asset_id": "monster_goblin",
		"hp": 13,
		"ac": 13,
		"speed_ft": 30,
		"size_tiles": 1,
		"quick_actions": [
			{"label": "短剑", "roll": "1d20+4", "damage": "1d6+2", "damage_type": "piercing", "range_ft": 5},
			{"label": "短弓", "roll": "1d20+4", "damage": "1d6+2", "damage_type": "piercing", "range_ft": 80},
		],
	},
	"elemental_spirit": {
		"id": "elemental_spirit",
		"name": "召唤元素灵",
		"asset_id": "monster_goblin",
		"hp_base": 50,
		"hp_per_slot": 10,
		"ac_base": 11,
		"ac_per_slot": 1,
		"speed_ft": 40,
		"size_tiles": 1,
		"quick_actions": [
			{"label": "元素猛击", "roll": "1d20+8", "damage": "1d10+4", "damage_type": "fire", "range_ft": 5},
		],
	},
	"fey_spirit": {
		"id": "fey_spirit",
		"name": "召唤妖精灵",
		"asset_id": "monster_goblin",
		"hp_base": 30,
		"hp_per_slot": 10,
		"ac_base": 12,
		"ac_per_slot": 1,
		"speed_ft": 40,
		"size_tiles": 1,
		"quick_actions": [
			{"label": "妖精短剑", "roll": "1d20+8", "damage": "2d6+4", "damage_type": "force", "range_ft": 5},
		],
	},
	"draconic_spirit": {
		"id": "draconic_spirit",
		"name": "召唤龙灵 (Summon Dragon)",
		"asset_id": "monster_goblin",
		"hp_base": 50,
		"hp_per_slot": 10,
		"ac_base": 14,
		"ac_per_slot": 1,
		"speed_ft": 60,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "撕裂龙爪", "roll": "1d20+9", "damage": "1d6+9", "damage_type": "piercing", "range_ft": 5},
		],
	},
	"unseen_servant": {
		"id": "unseen_servant",
		"name": "隐形仆役",
		"asset_id": "monster_goblin",
		"hp": 1,
		"ac": 10,
		"speed_ft": 15,
		"size_tiles": 1,
		"quick_actions": [],
	},
}

const BEAST_FORMS: Dictionary = {
	"wolf": {
		"id": "wolf",
		"name": "荒野狼",
		"asset_id": "monster_goblin",
		"ac": 13,
		"temp_hp": 11,
		"speed_ft": 40,
		"size_tiles": 1,
		"quick_actions": [
			{"label": "狼吻啮咬", "roll": "1d20+5", "damage": "2d4+2", "damage_type": "piercing", "range_ft": 5, "mastery": "topple"},
		],
	},
	"brown_bear": {
		"id": "brown_bear",
		"name": "棕熊",
		"asset_id": "monster_goblin",
		"ac": 13,
		"temp_hp": 22,
		"speed_ft": 40,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "熊掌猛拍", "roll": "1d20+6", "damage": "2d6+4", "damage_type": "slashing", "range_ft": 5},
			{"label": "撕咬", "roll": "1d20+6", "damage": "1d8+4", "damage_type": "piercing", "range_ft": 5},
		],
	},
	"dire_wolf": {
		"id": "dire_wolf",
		"name": "恐狼",
		"asset_id": "monster_goblin",
		"ac": 14,
		"temp_hp": 37,
		"speed_ft": 50,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "恐狼撕咬", "roll": "1d20+6", "damage": "2d6+3", "damage_type": "piercing", "range_ft": 5, "mastery": "topple"},
		],
	},
	"giant_eagle": {
		"id": "giant_eagle",
		"name": "巨鹰",
		"asset_id": "monster_goblin",
		"ac": 13,
		"temp_hp": 26,
		"speed_ft": 60,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "锐利鹰爪", "roll": "1d20+6", "damage": "2d6+3", "damage_type": "slashing", "range_ft": 5},
		],
	},
	"giant_ape": {
		"id": "giant_ape",
		"name": "巨猿",
		"asset_id": "monster_goblin",
		"ac": 12,
		"temp_hp": 157,
		"speed_ft": 40,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "巨拳重击", "roll": "1d20+9", "damage": "3d10+6", "damage_type": "bludgeoning", "range_ft": 10},
		],
	},
	"t_rex": {
		"id": "t_rex",
		"name": "霸王龙",
		"asset_id": "monster_goblin",
		"ac": 13,
		"temp_hp": 136,
		"speed_ft": 50,
		"size_tiles": 2,
		"quick_actions": [
			{"label": "暴龙咬碎", "roll": "1d20+10", "damage": "4d12+7", "damage_type": "piercing", "range_ft": 10},
		],
	},
	"sheep": {
		"id": "sheep",
		"name": "绵羊",
		"asset_id": "monster_goblin",
		"ac": 10,
		"temp_hp": 1,
		"speed_ft": 20,
		"size_tiles": 1,
		"harmless": true,
		"quick_actions": [],
	},
}

const SPELL_TO_SUMMON_TEMPLATE: Dictionary = {
	"find_familiar": "familiar_owl",
	"find_steed": "steed_warhorse",
	"spiritual_weapon": "spiritual_weapon",
	"animate_dead": "undead_skeleton",
	"create_undead": "undead_skeleton",
	"conjure_minor_elementals": "elemental_spirit",
	"conjure_elemental": "elemental_spirit",
	"conjure_fey": "fey_spirit",
	"summon_dragon": "draconic_spirit",
	"unseen_servant": "unseen_servant",
}


static func get_summon_template(template_id: String, slot_level: int = 1) -> Dictionary:
	var key: String = template_id.strip_edges().to_lower()
	if not SUMMON_TEMPLATES.has(key):
		return {}
	var base: Dictionary = (SUMMON_TEMPLATES[key] as Dictionary).duplicate(true)
	var eff_slot: int = maxi(1, slot_level)
	if base.has("hp_base"):
		base["hp"] = int(base["hp_base"]) + int(base.get("hp_per_slot", 0)) * eff_slot
	if base.has("ac_base"):
		base["ac"] = int(base["ac_base"]) + int(base.get("ac_per_slot", 0)) * eff_slot
	return base


static func get_beast_form(form_id: String) -> Dictionary:
	var key: String = form_id.strip_edges().to_lower()
	if not BEAST_FORMS.has(key):
		return {}
	return (BEAST_FORMS[key] as Dictionary).duplicate(true)


static func get_summon_template_for_spell(spell_id: String) -> String:
	return str(SPELL_TO_SUMMON_TEMPLATE.get(spell_id.strip_edges().to_lower(), ""))
