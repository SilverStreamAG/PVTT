extends Node

const SPATIAL_RULES_SCRIPT: Script = preload("res://scripts/rules/spatial_rules_5r.gd")
const CLASS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/class_mechanics_5r.gd")
const BOSS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/boss_mechanics_5r.gd")

const CONDITIONS: Dictionary = {
	"blinded": {
		"name_en": "Blinded",
		"name_zh": "目盲",
		"short": "盲",
		"summary": "无法视物；攻击检定劣势，针对你的攻击检定优势。",
	},
	"charmed": {
		"name_en": "Charmed",
		"name_zh": "魅惑",
		"short": "魅",
		"summary": "无法攻击魅惑源，魅惑源对你的社交检定具有优势。",
	},
	"deafened": {
		"name_en": "Deafened",
		"name_zh": "耳聋",
		"short": "聋",
		"summary": "无法听见，依赖听觉的检定自动失败。",
	},
	"frightened": {
		"name_en": "Frightened",
		"name_zh": "恐慌",
		"short": "恐",
		"summary": "恐惧源在视线内时属性检定与攻击检定劣势，且无法主动靠近恐惧源。",
	},
	"grappled": {
		"name_en": "Grappled",
		"name_zh": "受擒",
		"short": "擒",
		"summary": "速度降为 0；对擒抱者以外的目标攻击检定劣势。",
	},
	"incapacitated": {
		"name_en": "Incapacitated",
		"name_zh": "失能",
		"short": "失",
		"summary": "无法执行动作、附赠动作或反应，且失去专注。",
	},
	"invisible": {
		"name_en": "Invisible",
		"name_zh": "隐形",
		"short": "隐",
		"summary": "攻击检定优势，针对你的攻击检定劣势，先攻检定优势。",
	},
	"paralyzed": {
		"name_en": "Paralyzed",
		"name_zh": "麻痹",
		"short": "痹",
		"summary": "失能且速度为 0；受攻优势，5 ft 内命中自动重击。",
	},
	"petrified": {
		"name_en": "Petrified",
		"name_zh": "石化",
		"short": "石",
		"summary": "失能且速度为 0；对所有伤害具有抗性，受攻优势。",
	},
	"poisoned": {
		"name_en": "Poisoned",
		"name_zh": "中毒",
		"short": "毒",
		"summary": "攻击检定与属性检定具有劣势。",
	},
	"prone": {
		"name_en": "Prone",
		"name_zh": "倒地",
		"short": "倒",
		"summary": "自身攻击劣势；5 ft 内受攻优势，5 ft 外受攻劣势。",
	},
	"restrained": {
		"name_en": "Restrained",
		"name_zh": "束缚",
		"short": "束",
		"summary": "速度为 0；攻击劣势，受攻优势，敏捷豁免劣势。",
	},
	"stunned": {
		"name_en": "Stunned",
		"name_zh": "震慑",
		"short": "震",
		"summary": "失能且速度为 0；受攻优势，力量与敏捷豁免自动失败。",
	},
	"unconscious": {
		"name_en": "Unconscious",
		"name_zh": "昏迷",
		"short": "昏",
		"summary": "失能、倒地且速度为 0；受攻优势，5 ft 内命中自动重击。",
	},
	"concentrating": {
		"name_en": "Concentrating",
		"name_zh": "专注",
		"short": "专",
		"summary": "受伤时需过体质豁免（DC = max(10, 伤害/2)）以维持法术。",
	},
}

const ZERO_SPEED_CONDITIONS: Array[String] = [
	"grappled",
	"restrained",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
]

const NO_REACTION_CONDITIONS: Array[String] = [
	"incapacitated",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
]

const AUTO_FAIL_STR_DEX_CONDITIONS: Array[String] = [
	"paralyzed",
	"stunned",
	"unconscious",
]

const MASTERY_NOTES: Dictionary = {
	"sap": "Sap(削弱): 目标下次攻击检定具有劣势",
	"vex": "Vex(扰乱): 你下次对该目标的攻击检定具有优势",
	"topple": "Topple(击倒): 目标需过体质豁免否则陷入倒地",
	"push": "Push(推击): 可将大型或更小的目标直线推离至多 10 ft",
	"graze": "Graze(擦伤): 即使失手仍造成等同于属性调整值的伤害",
	"nick": "Nick(轻击): 轻型武器的额外攻击可并入攻击动作，不消耗附赠动作",
	"cleave": "Cleave(顺劈): 可对 5 ft 内另一名敌对生物发动一次额外近战攻击",
	"slow": "Slow(缓速): 目标速度降低 10 ft 直至你的下回合开始",
}

const FEATS_PATH: String = "res://data/rules_5r/feats.json"
const FEATURES_PATH: String = "res://data/rules_5r/features.json"
const SPELLS_PATH: String = "res://data/rules_5r/spells.json"

var _dice_term_regex: RegEx = RegEx.new()
var _feats_by_id: Dictionary = {}
var _feats_list: Array[Dictionary] = []
var _features_by_id: Dictionary = {}
var _features_list: Array[Dictionary] = []
var _spells_by_id: Dictionary = {}
var _spells_list: Array[Dictionary] = []


func _ready() -> void:
	_dice_term_regex.compile("(\\d*)d(\\d+)")
	_load_compendium()


func resolve_cunning_strike(
	attacker: Dictionary,
	target: Dictionary,
	base_sneak_dice: int,
	chosen_effects: Array
) -> Dictionary:
	return CLASS_MECHANICS_SCRIPT.call(
		"resolve_cunning_strike",
		attacker,
		target,
		base_sneak_dice,
		chosen_effects,
		self
	) as Dictionary


func resolve_brutal_strike(
	attacker: Dictionary,
	target: Dictionary,
	option_id: String,
	attacker_grid: Vector2i,
	target_grid: Vector2i
) -> Dictionary:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	return CLASS_MECHANICS_SCRIPT.call(
		"resolve_brutal_strike",
		attacker,
		target,
		option_id,
		attacker_grid,
		target_grid,
		dice,
		self
	) as Dictionary


func apply_metamagic(
	caster: Dictionary,
	spell: Dictionary,
	metamagic_id: String,
	context: Dictionary = {}
) -> Dictionary:
	return CLASS_MECHANICS_SCRIPT.call(
		"apply_metamagic",
		caster,
		spell,
		metamagic_id,
		context
	) as Dictionary


func compute_divine_smite_formula(slot_level: int, target: Dictionary) -> String:
	return str(CLASS_MECHANICS_SCRIPT.call("compute_divine_smite_formula", slot_level, target))


func resolve_bardic_inspiration_reversal(
	failed_total: int,
	target_dc: int,
	bard_level: int
) -> Dictionary:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	return CLASS_MECHANICS_SCRIPT.call(
		"resolve_bardic_inspiration_reversal",
		failed_total,
		target_dc,
		bard_level,
		dice
	) as Dictionary


func _load_compendium() -> void:
	_feats_by_id.clear()
	_feats_list.clear()
	for item: Dictionary in _load_json_array(FEATS_PATH):
		var fid: String = str(item.get("id", "")).strip_edges().to_lower()
		if not fid.is_empty():
			_feats_by_id[fid] = item
			_feats_list.append(item)

	_features_by_id.clear()
	_features_list.clear()
	for item: Dictionary in _load_json_array(FEATURES_PATH):
		var fid: String = str(item.get("id", "")).strip_edges().to_lower()
		if not fid.is_empty():
			_features_by_id[fid] = item
			_features_list.append(item)

	_spells_by_id.clear()
	_spells_list.clear()
	for item: Dictionary in _load_json_array(SPELLS_PATH):
		var sid: String = str(item.get("id", "")).strip_edges().to_lower()
		if not sid.is_empty():
			_spells_by_id[sid] = item
			_spells_list.append(item)


func _load_json_array(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		push_warning("Rules5r: compendium file not found: %s" % path)
		return out
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_warning("Rules5r: invalid JSON array in %s" % path)
		return out
	for item: Variant in parsed as Array:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func get_feat(feat_id: String) -> Dictionary:
	var key: String = feat_id.strip_edges().to_lower()
	if _feats_by_id.has(key):
		return (_feats_by_id[key] as Dictionary).duplicate(true)
	return {}


func get_all_feats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _feats_list:
		out.append(item.duplicate(true))
	return out


func get_feature(feature_id: String) -> Dictionary:
	var key: String = feature_id.strip_edges().to_lower()
	if _features_by_id.has(key):
		return (_features_by_id[key] as Dictionary).duplicate(true)
	return {}


func get_all_features() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _features_list:
		out.append(item.duplicate(true))
	return out


func get_spell(spell_id: String) -> Dictionary:
	var key: String = spell_id.strip_edges().to_lower()
	if _spells_by_id.has(key):
		return (_spells_by_id[key] as Dictionary).duplicate(true)
	return {}


func get_all_spells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _spells_list:
		out.append(item.duplicate(true))
	return out


func resolve_roll_mode(adv_sources: Array[String], disadv_sources: Array[String]) -> String:
	var has_adv: bool = not adv_sources.is_empty()
	var has_disadv: bool = not disadv_sources.is_empty()
	if has_adv and has_disadv:
		return "normal"
	if has_adv:
		return "advantage"
	if has_disadv:
		return "disadvantage"
	return "normal"


func get_exhaustion_d20_penalty(exhaustion_level: int) -> int:
	return -2 * clampi(exhaustion_level, 0, 6)


func get_effective_speed_ft(
	base_speed_ft: int,
	conditions: Array[String],
	exhaustion_level: int,
	dashed: bool = false,
	token_id: String = ""
) -> int:
	for cond: String in conditions:
		if ZERO_SPEED_CONDITIONS.has(cond.to_lower()):
			return 0
	var clamped_exh: int = clampi(exhaustion_level, 0, 6)
	var speed: int = maxi(0, base_speed_ft - 5 * clamped_exh)
	if not token_id.is_empty():
		var effect_manager: Node = get_node_or_null("/root/EffectManager")
		if effect_manager != null:
			speed = maxi(0, speed + int(effect_manager.call("get_speed_delta_ft", token_id)))
	if dashed:
		speed *= 2
	return speed


func get_cover_ac_bonus(cover: String) -> int:
	match cover.strip_edges().to_lower():
		"half":
			return 2
		"three_quarters":
			return 5
		_:
			return 0


func calc_concentration_dc(damage: int) -> int:
	return maxi(10, floori(float(damage) / 2.0))


func apply_damage_modifiers(
	raw_damage: int,
	damage_type: String,
	resistances: Array[String],
	immunities: Array[String],
	vulnerabilities: Array[String],
	target_conditions: Array[String] = []
) -> Dictionary:
	if raw_damage <= 0:
		return { "final_damage": 0, "modifier_tag": "" }

	var dtype: String = damage_type.strip_edges().to_lower()
	var lower_imm: Array[String] = _to_lower_array(immunities)
	var lower_res: Array[String] = _to_lower_array(resistances)
	var lower_vul: Array[String] = _to_lower_array(vulnerabilities)
	var lower_cond: Array[String] = _to_lower_array(target_conditions)

	if lower_imm.has(dtype) or lower_imm.has("all"):
		return { "final_damage": 0, "modifier_tag": "免疫" }

	var dmg: int = raw_damage
	var tags: PackedStringArray = PackedStringArray()

	var has_resistance: bool = lower_res.has(dtype) or lower_res.has("all") or lower_cond.has("petrified")
	var has_vulnerability: bool = lower_vul.has(dtype) or lower_vul.has("all")

	if has_resistance:
		dmg = floori(float(dmg) / 2.0)
		tags.append("抗性")
	if has_vulnerability:
		dmg *= 2
		tags.append("易伤")

	return {
		"final_damage": dmg,
		"modifier_tag": "/".join(tags),
	}


func double_dice_formula(formula: String) -> String:
	if _dice_term_regex.get_pattern().is_empty():
		_dice_term_regex.compile("(\\d*)d(\\d+)")
	var clean: String = formula.replace(" ", "").to_lower()
	var matches: Array[RegExMatch] = _dice_term_regex.search_all(clean)
	if matches.is_empty():
		return clean

	var result: String = ""
	var cursor: int = 0
	for m: RegExMatch in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		result += clean.substr(cursor, start_idx - cursor)
		var count_str: String = m.get_string(1)
		var sides_str: String = m.get_string(2)
		var count: int = 1 if count_str.is_empty() else int(count_str)
		result += "%dd%s" % [count * 2, sides_str]
		cursor = end_idx
	result += clean.substr(cursor)
	return result


func resolve_attack(
	attacker: Dictionary,
	target: Dictionary,
	weapon_action: Dictionary,
	options: Dictionary = {}
) -> Dictionary:
	var attacker_name: String = str(attacker.get("name", "攻击者"))
	var target_name: String = str(target.get("name", "目标"))
	var label_str: String = str(weapon_action.get("label", "攻击"))
	var roll_formula: String = str(weapon_action.get("roll", "1d20"))
	var damage_formula: String = str(weapon_action.get("damage", ""))
	var damage_type: String = str(weapon_action.get("damage_type", "slashing"))
	var range_ft: int = int(weapon_action.get("range_ft", 5))
	var raw_mastery: String = str(weapon_action.get("mastery", "")).strip_edges().to_lower()
	var mastery: String = raw_mastery if _is_mastery_enabled(attacker, weapon_action, raw_mastery, options) else ""
	var ability_mod: int = int(weapon_action.get("ability_mod", 0))
	var attacker_id: String = str(options.get("attacker_id", "")).strip_edges()
	var target_id: String = str(options.get("target_id", "")).strip_edges()
	if attacker_id.is_empty():
		attacker_id = str(attacker.get("instance_id", "")).strip_edges()
	if target_id.is_empty():
		target_id = str(target.get("instance_id", "")).strip_edges()

	var cover: String = str(options.get("cover", "none")).strip_edges().to_lower()
	var auto_cover_enabled: bool = bool(options.get("auto_cover", false))
	if auto_cover_enabled \
			and options.get("attacker_grid") is Vector2i \
			and options.get("target_grid") is Vector2i \
			and typeof(options.get("obstacle_cells")) == TYPE_DICTIONARY:
		var auto_cover_val: String = str(SPATIAL_RULES_SCRIPT.call(
			"compute_auto_cover",
			options.get("attacker_grid") as Vector2i,
			options.get("target_grid") as Vector2i,
			options.get("obstacle_cells", {}) as Dictionary,
			options.get("creature_cells", {}) as Dictionary
		))
		if auto_cover_val == "none" or auto_cover_val == "half" or auto_cover_val == "three_quarters" or auto_cover_val == "total":
			cover = auto_cover_val
	var manual_mode: String = str(options.get("manual_mode", "normal")).strip_edges().to_lower()
	var distance_ft: int = int(options.get("distance_ft", range_ft))
	var is_melee: bool = (range_ft <= 5 and distance_ft <= 5)

	var atk_feats: Array[String] = _extract_string_array(attacker.get("feats", []))
	var tgt_feats: Array[String] = _extract_string_array(target.get("feats", []))
	var atk_pb: int = int(attacker.get("proficiency_bonus", 2))
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var consumed_attack_mods: Dictionary = {
		"has_adv": false,
		"has_disadv": false,
		"bonus_dice": [],
		"consumed_ids": [],
	}
	if effect_manager != null and not attacker_id.is_empty():
		consumed_attack_mods = effect_manager.call("consume_attack_modifiers", attacker_id, target_id) as Dictionary

	var base_ac: int = int(target.get("ac", 10))
	var cover_bonus: int = get_cover_ac_bonus(cover)
	var sharpshooter_ignored_cover: bool = false
	var spell_sniper_ignored_cover: bool = false
	if atk_feats.has("sharpshooter") and range_ft > 5 and (cover == "half" or cover == "three_quarters"):
		cover_bonus = 0
		sharpshooter_ignored_cover = true
	if atk_feats.has("spell_sniper") and (cover == "half" or cover == "three_quarters"):
		cover_bonus = 0
		spell_sniper_ignored_cover = true
	var target_ac: int = base_ac + cover_bonus
	if effect_manager != null and not target_id.is_empty():
		target_ac += int(effect_manager.call("get_ac_bonus", target_id))

	if cover == "total":
		var blocked_bb: String = "[color=#C0392B][%s] %s -> %s: 目标处于全掩护，无法直接攻击[/color]" % [
			attacker_name, label_str, target_name
		]
		return {
			"hit": false,
			"is_crit": false,
			"is_fumble": false,
			"attack_roll": {},
			"target_ac": target_ac,
			"final_damage": 0,
			"damage_type": damage_type,
			"damage_breakdown": "",
			"mastery": mastery,
			"mastery_note": "",
			"concentration_dc": 0,
			"roll_mode": "normal",
			"summary_bbcode": blocked_bb,
		}

	var atk_conds: Array[String] = _extract_string_array(attacker.get("conditions", []))
	var tgt_conds: Array[String] = _extract_string_array(target.get("conditions", []))
	var atk_exhaustion: int = int(attacker.get("exhaustion_level", 0))

	var adv_sources: Array[String] = []
	var disadv_sources: Array[String] = []

	if manual_mode == "advantage":
		adv_sources.append("手动优势")
	elif manual_mode == "disadvantage":
		disadv_sources.append("手动劣势")
	if bool(consumed_attack_mods.get("has_adv", false)):
		adv_sources.append("效果优势")
	if bool(consumed_attack_mods.get("has_disadv", false)):
		disadv_sources.append("效果劣势")

	if atk_conds.has("invisible"):
		adv_sources.append("攻击者隐形")
	for c: String in ["blinded", "poisoned", "frightened", "prone", "restrained"]:
		if atk_conds.has(c):
			disadv_sources.append("攻击者%s" % _cond_zh(c))

	for c: String in ["paralyzed", "stunned", "restrained", "unconscious", "blinded", "petrified"]:
		if tgt_conds.has(c):
			adv_sources.append("目标%s" % _cond_zh(c))
	if tgt_conds.has("invisible"):
		disadv_sources.append("目标隐形")
	if tgt_conds.has("prone"):
		if is_melee:
			adv_sources.append("目标倒地(近战)")
		else:
			disadv_sources.append("目标倒地(远程)")
	if effect_manager != null and not target_id.is_empty():
		for target_eff_var: Variant in effect_manager.call("get_effects", target_id) as Array:
			if typeof(target_eff_var) != TYPE_DICTIONARY:
				continue
			var target_eff: Dictionary = target_eff_var as Dictionary
			var target_mods: Dictionary = target_eff.get("modifiers", {}) as Dictionary
			if bool(target_mods.get("incoming_attack_disadv", false)):
				disadv_sources.append("目标回避")
				break

	var final_mode: String = resolve_roll_mode(adv_sources, disadv_sources)
	var exh_penalty: int = get_exhaustion_d20_penalty(atk_exhaustion)
	var effective_roll_formula: String = roll_formula
	if exh_penalty != 0:
		effective_roll_formula = "%s%d" % [roll_formula, exh_penalty]

	var dice: Node = get_node_or_null("/root/DiceEngine")
	var attack_roll: Dictionary = dice.call("roll", effective_roll_formula, final_mode, attacker_name, label_str) as Dictionary if dice != null else {}
	var atk_total: int = int(attack_roll.get("total", 0))
	var bonus_attack_total: int = 0
	var bonus_attack_parts: PackedStringArray = PackedStringArray()
	var bonus_dice: Array = consumed_attack_mods.get("bonus_dice", []) as Array
	for bonus_var: Variant in bonus_dice:
		var bonus_formula: String = str(bonus_var).strip_edges().to_lower()
		if bonus_formula.is_empty():
			continue
		var bonus_roll: Dictionary = dice.call(
			"roll",
			bonus_formula,
			"normal",
			attacker_name,
			"%s 攻击增益" % label_str
		) as Dictionary if dice != null else {}
		var bonus_val: int = int(bonus_roll.get("total", 0))
		bonus_attack_total += bonus_val
		bonus_attack_parts.append("%s(%s)" % [bonus_formula, str(bonus_roll.get("breakdown", bonus_formula))])
	atk_total += bonus_attack_total
	var is_fumble: bool = bool(attack_roll.get("is_fumble", false))
	var is_crit: bool = bool(attack_roll.get("is_crit", false))

	var hit: bool = false
	if is_fumble:
		hit = false
		is_crit = false
	elif is_crit:
		hit = true
	else:
		hit = (atk_total >= target_ac)

	# 麻痹/昏迷目标在 5 ft 近战命中自动升级为重击
	if hit and is_melee and (tgt_conds.has("paralyzed") or tgt_conds.has("unconscious")):
		is_crit = true

	var resistances: Array[String] = _extract_string_array(target.get("damage_resistances", []))
	var immunities: Array[String] = _extract_string_array(target.get("damage_immunities", []))
	var vulnerabilities: Array[String] = _extract_string_array(target.get("damage_vulnerabilities", []))
	if effect_manager != null and not target_id.is_empty():
		var extra_res: Array[String] = effect_manager.call("get_damage_resistances", target_id) as Array[String]
		resistances = _merge_unique_strings(resistances, extra_res)

	var final_damage: int = 0
	var damage_breakdown: String = ""
	var modifier_tag: String = ""
	var mastery_note: String = ""
	var graze_damage: int = 0
	var mastery_triggered: String = ""
	var mastery_save: Dictionary = {}
	var mastery_condition: String = ""
	var mastery_effects: Array[Dictionary] = []
	var pushed_to: Vector2i = Vector2i.ZERO
	var has_pushed_to: bool = false
	var cleave_available: bool = false
	var cleave_result: Dictionary = {}
	var nick_granted: bool = false

	if hit:
		if not damage_formula.is_empty():
			var eff_dmg_formula: String = double_dice_formula(damage_formula) if is_crit else damage_formula
			var dmg_roll: Dictionary = dice.call("roll", eff_dmg_formula, "normal", attacker_name, "%s 伤害" % label_str) as Dictionary if dice != null else {}
			var raw_dmg: int = maxi(0, int(dmg_roll.get("total", 0)))
			var gwm_bonus: int = 0
			if atk_feats.has("great_weapon_master") and bool(weapon_action.get("heavy", false)):
				gwm_bonus = atk_pb
				raw_dmg += gwm_bonus
			var mod_res: Dictionary = apply_damage_modifiers(
				raw_dmg, damage_type, resistances, immunities, vulnerabilities, tgt_conds
			)
			final_damage = int(mod_res.get("final_damage", 0))
			modifier_tag = str(mod_res.get("modifier_tag", ""))
			damage_breakdown = "%s" % str(dmg_roll.get("breakdown", ""))
			if gwm_bonus > 0:
				damage_breakdown += " + GWM(%d)" % gwm_bonus
			damage_breakdown += " = %d" % raw_dmg
			if not modifier_tag.is_empty():
				damage_breakdown += " (%s -> %d)" % [modifier_tag, final_damage]

		match mastery:
			"sap":
				if not target_id.is_empty():
					mastery_triggered = "sap"
					mastery_effects.append({
						"target_id": target_id,
						"effect": {
							"name": "Sap",
							"source_id": attacker_id,
							"target_id": target_id,
							"duration_type": "until_start_of_next_turn",
							"owner_turn_id": attacker_id,
							"modifiers": {
								"next_attack_disadv": true,
								"consume_on_attack": true,
							},
						},
					})
			"vex":
				if not attacker_id.is_empty():
					mastery_triggered = "vex"
					mastery_effects.append({
						"target_id": attacker_id,
						"effect": {
							"name": "Vex",
							"source_id": attacker_id,
							"target_id": attacker_id,
							"duration_type": "until_end_of_next_turn",
							"owner_turn_id": attacker_id,
							"modifiers": {
								"next_attack_adv_vs": target_id,
								"consume_on_attack": true,
							},
						},
					})
			"topple":
				mastery_triggered = "topple"
				var topple_dc: int = 8 + atk_pb + ability_mod
				mastery_save = roll_saving_throw(target, "con", topple_dc, {})
				if not bool(mastery_save.get("saved", false)):
					mastery_condition = "prone"
			"push":
				mastery_triggered = "push"
				if _get_size_rank(target) <= 4:
					var attacker_grid: Vector2i = _extract_grid_for_combat(options.get("attacker_grid", null), attacker)
					var target_grid: Vector2i = _extract_grid_for_combat(options.get("target_grid", null), target)
					if attacker_grid != Vector2i(-9999, -9999) and target_grid != Vector2i(-9999, -9999):
						var is_blocked: Callable = Callable()
						if options.has("is_blocked") and options["is_blocked"] is Callable:
							is_blocked = options["is_blocked"] as Callable
						if not is_blocked.is_valid():
							is_blocked = func(_grid: Vector2i) -> bool:
								return false
						var push_dest: Vector2i = compute_push_destination(attacker_grid, target_grid, 2, is_blocked)
						if push_dest != target_grid:
							pushed_to = push_dest
							has_pushed_to = true
			"slow":
				if not target_id.is_empty():
					mastery_triggered = "slow"
					mastery_effects.append({
						"target_id": target_id,
						"effect": {
							"name": "Slow",
							"source_id": attacker_id,
							"target_id": target_id,
							"duration_type": "until_start_of_next_turn",
							"owner_turn_id": attacker_id,
							"modifiers": {
								"speed_delta_ft": -10,
								"stack_key": "mastery_slow",
							},
						},
					})
			"cleave":
				var turn_resources: Dictionary = attacker.get("turn_resources", {}) as Dictionary
				if not bool(turn_resources.get("cleave_used", false)):
					var cleave_target: Dictionary = {}
					if options.has("cleave_target") and typeof(options["cleave_target"]) == TYPE_DICTIONARY:
						cleave_target = (options["cleave_target"] as Dictionary).duplicate(true)
					elif options.has("adjacent_enemies") and typeof(options["adjacent_enemies"]) == TYPE_ARRAY:
						var adjacent: Array = options["adjacent_enemies"] as Array
						if not adjacent.is_empty() and typeof(adjacent[0]) == TYPE_DICTIONARY:
							cleave_target = (adjacent[0] as Dictionary).duplicate(true)
					cleave_available = not cleave_target.is_empty()
					if cleave_available:
						mastery_triggered = "cleave"
						var cleave_weapon: Dictionary = weapon_action.duplicate(true)
						cleave_weapon["mastery"] = ""
						cleave_weapon["mastery_enabled"] = false
						cleave_weapon["damage"] = _remove_ability_modifier_from_damage_formula(damage_formula, ability_mod)
						var cleave_options: Dictionary = options.duplicate(true)
						cleave_options["disable_mastery"] = true
						cleave_result = resolve_attack(attacker, cleave_target, cleave_weapon, cleave_options)
						if not cleave_result.has("target_id"):
							cleave_result["target_id"] = str(cleave_target.get("instance_id", ""))
			"nick":
				mastery_triggered = "nick"
				nick_granted = true
			_:
				pass

		if not mastery.is_empty() and mastery != "graze":
			mastery_note = str(MASTERY_NOTES.get(mastery, "精通: %s" % mastery))
	else:
		if mastery == "graze":
			var graze_raw: int = maxi(0, ability_mod)
			var mod_res: Dictionary = apply_damage_modifiers(
				graze_raw, damage_type, resistances, immunities, vulnerabilities, tgt_conds
			)
			final_damage = int(mod_res.get("final_damage", 0))
			graze_damage = final_damage
			mastery_triggered = "graze"
			modifier_tag = str(mod_res.get("modifier_tag", ""))
			damage_breakdown = "擦伤 %d" % graze_raw
			if not modifier_tag.is_empty():
				damage_breakdown += " (%s -> %d)" % [modifier_tag, final_damage]
			mastery_note = "Graze(擦伤): 失手仍造成 %d 点%s伤害" % [final_damage, damage_type]

	var concentration_dc: int = 0
	if tgt_conds.has("concentrating") and final_damage > 0:
		concentration_dc = calc_concentration_dc(final_damage)

	var mode_tag: String = ""
	if final_mode == "advantage":
		mode_tag = " [优势]"
	elif final_mode == "disadvantage":
		mode_tag = " [劣势]"

	var hit_text: String = ""
	if is_crit:
		hit_text = "[color=#F5B041]★ 重击命中![/color]"
	elif hit:
		hit_text = "[color=#4CAF50]✔ 命中[/color]"
	elif is_fumble:
		hit_text = "[color=#C0392B]✖ 大失败失手[/color]"
	else:
		hit_text = "[color=#95A5A6]✘ 失手[/color]"

	var summary: String = "[%s] %s -> %s%s | 攻击 %s = [b]%d[/b] vs AC %d | %s" % [
		attacker_name,
		label_str,
		target_name,
		mode_tag,
		str(attack_roll.get("breakdown", "")),
		atk_total,
		target_ac,
		hit_text,
	]
	if bonus_attack_total > 0:
		summary += " | 命中加值 +%d (%s)" % [bonus_attack_total, ", ".join(bonus_attack_parts)]
	if final_damage > 0 or (hit and not damage_formula.is_empty()):
		summary += " | 伤害 [b]%d[/b] (%s, %s)" % [final_damage, damage_type, damage_breakdown]
	if sharpshooter_ignored_cover:
		summary += " | [color=#58D68D]神射手：无视掩护[/color]"
	if spell_sniper_ignored_cover:
		summary += " | [color=#58D68D]法术狙击手：无视掩护[/color]"
	if not mastery_note.is_empty():
		summary += " | [color=#5DADE2]%s[/color]" % mastery_note
	if mastery_triggered == "topple" and not mastery_save.is_empty():
		var topple_saved: bool = bool(mastery_save.get("saved", false))
		var topple_total: int = int(mastery_save.get("total", 0))
		var topple_dc: int = int(mastery_save.get("dc", 0))
		summary += " | [color=#5DADE2]Topple 豁免: %d vs DC %d -> %s[/color]" % [
			topple_total,
			topple_dc,
			"成功" if topple_saved else "失败(倒地)",
		]
	if mastery_triggered == "push" and has_pushed_to:
		summary += " | [color=#5DADE2]Push 推离至 %s[/color]" % str(pushed_to)
	if mastery_triggered == "cleave":
		summary += " | [color=#5DADE2]Cleave: %s[/color]" % ("可顺劈" if cleave_available else "无可顺劈目标")
	if mastery_triggered == "nick":
		summary += " | [color=#5DADE2]Nick: 本回合副手轻型攻击不消耗附赠动作[/color]"
	if concentration_dc > 0:
		if tgt_feats.has("war_caster"):
			summary += " | [color=#E67E22]专注检定 DC %d（战地施法者：专注豁免优势）[/color]" % concentration_dc
		else:
			summary += " | [color=#E67E22]专注检定 DC %d[/color]" % concentration_dc

	var out: Dictionary = {
		"hit": hit,
		"is_crit": is_crit,
		"is_fumble": is_fumble,
		"attack_roll": attack_roll,
		"target_ac": target_ac,
		"final_damage": final_damage,
		"damage_type": damage_type,
		"damage_breakdown": damage_breakdown,
		"mastery": mastery,
		"mastery_note": mastery_note,
		"mastery_triggered": mastery_triggered,
		"mastery_save": mastery_save,
		"mastery_condition": mastery_condition,
		"mastery_effects": mastery_effects,
		"graze_damage": graze_damage,
		"total_damage": final_damage,
		"cleave_available": cleave_available,
		"cleave_result": cleave_result,
		"nick_granted": nick_granted,
		"concentration_dc": concentration_dc,
		"war_caster_adv": (concentration_dc > 0 and tgt_feats.has("war_caster")),
		"roll_mode": final_mode,
		"summary_bbcode": summary,
	}
	if has_pushed_to:
		out["pushed_to"] = pushed_to
	return out


func roll_saving_throw(
	target: Dictionary,
	ability: String,
	dc: int,
	options: Dictionary = {}
) -> Dictionary:
	var ability_key: String = ability.strip_edges().to_lower()
	if ability_key.is_empty():
		ability_key = "con"
	var save_mod: int = 0
	if options.has("override_mod"):
		save_mod = int(options.get("override_mod", 0))
	elif target.has("save_mod"):
		save_mod = int(target.get("save_mod", 0))
	elif target.has("saving_throws") and typeof(target["saving_throws"]) == TYPE_DICTIONARY:
		var saves: Dictionary = target["saving_throws"] as Dictionary
		save_mod = int(saves.get(ability_key, 0))
	elif target.has("abilities") and typeof(target["abilities"]) == TYPE_DICTIONARY:
		var abilities: Dictionary = target["abilities"] as Dictionary
		save_mod = CharacterData.get_ability_modifier(int(abilities.get(ability_key, 10)))

	var tgt_conds: Array[String] = _extract_string_array(target.get("conditions", []))
	var auto_fail: bool = false
	if ability_key == "str" or ability_key == "dex":
		for cond: String in tgt_conds:
			if AUTO_FAIL_STR_DEX_CONDITIONS.has(cond):
				auto_fail = true
				break
	var has_advantage: bool = bool(options.get("advantage", false))
	var has_disadvantage: bool = bool(options.get("disadvantage", false))
	var target_id: String = str(options.get("target_id", target.get("instance_id", ""))).strip_edges()
	if ability_key == "dex" and not target_id.is_empty():
		var effect_manager: Node = get_node_or_null("/root/EffectManager")
		if effect_manager != null:
			for effect_var: Variant in effect_manager.call("get_effects", target_id) as Array:
				if typeof(effect_var) != TYPE_DICTIONARY:
					continue
				var effect_item: Dictionary = effect_var as Dictionary
				var mods: Dictionary = effect_item.get("modifiers", {}) as Dictionary
				if bool(mods.get("dex_save_adv", false)):
					has_advantage = true
					break
	var save_adv_sources: Array[String] = []
	var save_disadv_sources: Array[String] = []
	if has_advantage:
		save_adv_sources.append("advantage")
	if has_disadvantage:
		save_disadv_sources.append("disadvantage")
	var roll_mode: String = resolve_roll_mode(save_adv_sources, save_disadv_sources)
	var exh_penalty: int = get_exhaustion_d20_penalty(int(target.get("exhaustion_level", 0)))
	var total_mod: int = save_mod + exh_penalty
	var formula: String = "1d20"
	if total_mod > 0:
		formula = "1d20+%d" % total_mod
	elif total_mod < 0:
		formula = "1d20%d" % total_mod

	var dice: Node = get_node_or_null("/root/DiceEngine")
	var roll: Dictionary = {}
	var total: int = 0
	if auto_fail:
		roll = { "total": 0, "breakdown": "auto_fail", "mode": roll_mode }
		total = 0
	else:
		roll = dice.call("roll", formula, roll_mode, str(target.get("name", "目标")), "%s 豁免" % ability_key.to_upper()) as Dictionary if dice != null else {}
		total = int(roll.get("total", 0))
	var target_grid: Vector2i = _extract_grid_for_combat(options.get("target_grid", null), target)
	var target_faction: String = str(options.get("target_faction", target.get("faction", ""))).strip_edges().to_lower()

	var bonus_dice_rolls: Array[Dictionary] = []
	var bonus_dice_total: int = 0
	if not auto_fail and not target_id.is_empty():
		var effect_manager: Node = get_node_or_null("/root/EffectManager")
		if effect_manager != null:
			var active_effects: Array = effect_manager.call("get_effects", target_id) as Array
			for item_var: Variant in active_effects:
				if typeof(item_var) != TYPE_DICTIONARY:
					continue
				var item: Dictionary = item_var as Dictionary
				var mods: Dictionary = item.get("modifiers", {}) as Dictionary
				var bonus_formula: String = str(mods.get("save_bonus_dice", "")).strip_edges().to_lower()
				if bonus_formula.is_empty():
					continue
				var bonus_roll: Dictionary = dice.call(
					"roll",
					bonus_formula,
					"normal",
					str(target.get("name", "目标")),
					"%s 豁免加值" % ability_key.to_upper()
				) as Dictionary if dice != null else {}
				var bonus_val: int = int(bonus_roll.get("total", 0))
				bonus_dice_total += bonus_val
				bonus_dice_rolls.append({
					"formula": bonus_formula,
					"total": bonus_val,
					"breakdown": str(bonus_roll.get("breakdown", bonus_formula)),
					"source": str(item.get("name", "effect")),
				})

	var aura_bonus: int = 0
	if not auto_fail:
		var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
		if spell_engine != null:
			aura_bonus = int(spell_engine.call("get_saving_throw_aura_bonus", target_id, target_grid, target_faction))

	total += bonus_dice_total + aura_bonus
	var saved: bool = (not auto_fail) and total >= dc
	var used_legendary_resistance: bool = false
	if not saved and bool(BOSS_MECHANICS_SCRIPT.call("should_attempt_legendary_resistance", options, target)):
		var bus: Node = get_node_or_null("/root/ActionBus")
		var boss_traits: Dictionary = {}
		if bus != null and bus.has_method("get_boss_traits") and not target_id.is_empty():
			boss_traits = bus.call("get_boss_traits", target_id) as Dictionary
		var lr_current: int = int(BOSS_MECHANICS_SCRIPT.call(
			"get_legendary_resistance_current",
			target,
			boss_traits
		))
		if lr_current > 0:
			var spent: bool = false
			if bus != null and bus.has_method("try_spend_legendary_resistance") and not target_id.is_empty():
				spent = bool(bus.call("try_spend_legendary_resistance", target_id))
			if not spent:
				spent = bool(BOSS_MECHANICS_SCRIPT.call("spend_legendary_resistance_on_target", target))
			if spent:
				saved = true
				used_legendary_resistance = true
				var remaining: int = lr_current - 1
				if bus != null and bus.has_method("get_boss_traits") and not target_id.is_empty():
					var updated_traits: Dictionary = bus.call("get_boss_traits", target_id) as Dictionary
					if updated_traits.has("legendary_resistance_current"):
						remaining = int(updated_traits.get("legendary_resistance_current", remaining))
				elif target.has("legendary_resistance_current"):
					remaining = int(target.get("legendary_resistance_current", remaining))
				var display_name: String = str(target.get("name", target_id)).strip_edges()
				if display_name.is_empty():
					display_name = target_id if not target_id.is_empty() else "目标"
				var lr_log: String = str(BOSS_MECHANICS_SCRIPT.call(
					"format_legendary_resistance_log",
					display_name,
					remaining
				))
				if bus != null:
					bus.call("dispatch", {"type": "EMIT_COMBAT_LOG", "bbcode": lr_log, "skip_undo": true})
	return {
		"ability": ability_key,
		"dc": dc,
		"mod": save_mod,
		"roll": roll,
		"total": total,
		"saved": saved,
		"auto_fail": auto_fail,
		"bonus_dice_rolls": bonus_dice_rolls,
		"bonus_dice_total": bonus_dice_total,
		"aura_bonus": aura_bonus,
		"used_legendary_resistance": used_legendary_resistance,
	}


func compute_push_destination(
	attacker_grid: Vector2i,
	target_grid: Vector2i,
	max_tiles: int,
	is_blocked: Callable
) -> Vector2i:
	if max_tiles <= 0:
		return target_grid
	var delta: Vector2i = target_grid - attacker_grid
	var step: Vector2i = Vector2i(
		signi(delta.x),
		signi(delta.y)
	)
	if step == Vector2i.ZERO:
		return target_grid
	var current: Vector2i = target_grid
	for _i: int in range(max_tiles):
		var candidate: Vector2i = current + step
		if is_blocked.is_valid() and bool(is_blocked.call(candidate)):
			break
		current = candidate
	return current


func resolve_unarmed_strike(
	attacker: Dictionary,
	target: Dictionary,
	mode: String,
	context: Dictionary = {}
) -> Dictionary:
	var clean_mode: String = mode.strip_edges().to_lower()
	var attacker_name: String = str(attacker.get("name", "攻击者"))
	var target_name: String = str(target.get("name", "目标"))
	var attacker_id: String = str(context.get("attacker_id", attacker.get("instance_id", ""))).strip_edges()
	var target_id: String = str(context.get("target_id", target.get("instance_id", ""))).strip_edges()
	var str_mod: int = CharacterData.get_ability_modifier(int((attacker.get("abilities", {}) as Dictionary).get("str", 10)))
	var dex_mod: int = CharacterData.get_ability_modifier(int((attacker.get("abilities", {}) as Dictionary).get("dex", 10)))
	var proficiency_bonus: int = int(attacker.get("proficiency_bonus", 2))

	if clean_mode == "damage":
		var is_monk: bool = _is_monk_attacker(attacker)
		var atk_mod: int = maxi(str_mod, dex_mod) if is_monk else str_mod
		var damage_formula: String = ""
		if is_monk:
			var martial_die: String = str(context.get("martial_arts_die", attacker.get("martial_arts_die", "1d4"))).strip_edges().to_lower()
			damage_formula = martial_die
			if atk_mod > 0:
				damage_formula += "+%d" % atk_mod
			elif atk_mod < 0:
				damage_formula += "%d" % atk_mod
		else:
			damage_formula = str(maxi(0, 1 + str_mod))
		var weapon_action: Dictionary = {
			"label": "徒手打击",
			"roll": _build_attack_formula(1, proficiency_bonus + atk_mod),
			"damage": damage_formula,
			"damage_type": "bludgeoning",
			"range_ft": 5,
			"mastery": "",
			"ability_mod": atk_mod,
		}
		var options: Dictionary = context.duplicate(true)
		options["attacker_id"] = attacker_id
		options["target_id"] = target_id
		options["mastery_enabled"] = false
		var atk_result: Dictionary = resolve_attack(attacker, target, weapon_action, options)
		atk_result["mode"] = "damage"
		return atk_result

	var save_dc: int = 8 + str_mod + proficiency_bonus
	var target_str_mod: int = CharacterData.get_ability_modifier(int((target.get("abilities", {}) as Dictionary).get("str", 10)))
	var target_dex_mod: int = CharacterData.get_ability_modifier(int((target.get("abilities", {}) as Dictionary).get("dex", 10)))
	var best_mod: int = maxi(target_str_mod, target_dex_mod)
	var save_res: Dictionary = roll_saving_throw(target, "str", save_dc, { "override_mod": best_mod })
	var success: bool = bool(save_res.get("saved", false))
	var condition: String = ""
	var pushed_to: Vector2i = Vector2i.ZERO
	var has_push: bool = false
	var shove_option: String = str(context.get("shove_option", "prone")).strip_edges().to_lower()

	if not success:
		if clean_mode == "grapple":
			condition = "grappled"
		elif clean_mode == "shove":
			if shove_option == "push":
				var attacker_grid: Vector2i = _extract_grid_for_combat(context.get("attacker_grid", null), attacker)
				var target_grid: Vector2i = _extract_grid_for_combat(context.get("target_grid", null), target)
				if attacker_grid != Vector2i(-9999, -9999) and target_grid != Vector2i(-9999, -9999):
					var is_blocked: Callable = Callable()
					if context.has("is_blocked") and context["is_blocked"] is Callable:
						is_blocked = context["is_blocked"] as Callable
					if not is_blocked.is_valid():
						is_blocked = func(_grid: Vector2i) -> bool:
							return false
					pushed_to = compute_push_destination(attacker_grid, target_grid, 1, is_blocked)
					has_push = pushed_to != target_grid
			else:
				condition = "prone"

	var summary: String = "[%s] 徒手%s -> %s | 豁免 %d vs DC %d -> %s" % [
		attacker_name,
		"擒抱" if clean_mode == "grapple" else "推撞",
		target_name,
		int(save_res.get("total", 0)),
		save_dc,
		"成功" if success else "失败",
	]
	if not condition.is_empty() and not success:
		summary += " | 附加状态 %s" % condition
	if has_push:
		summary += " | 推离至 %s" % str(pushed_to)

	var out: Dictionary = {
		"mode": clean_mode,
		"hit": not success,
		"final_damage": 0,
		"save_result": save_res,
		"condition_applied": (not condition.is_empty() and not success),
		"condition": condition,
		"summary_bbcode": summary,
	}
	if has_push:
		out["pushed_to"] = pushed_to
	return out


func resolve_hide(actor: Dictionary, context: Dictionary = {}) -> Dictionary:
	var actor_name: String = str(actor.get("name", "角色"))
	var actor_id: String = str(context.get("actor_id", actor.get("instance_id", ""))).strip_edges()
	var stealth_mod: int = _estimate_skill_modifier(actor, "stealth")
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var check_effect: Dictionary = { "has_adv": false, "has_disadv": false }
	if effect_manager != null and not actor_id.is_empty():
		check_effect = effect_manager.call("consume_check_modifiers", actor_id) as Dictionary
	var roll_mode: String = "normal"
	if bool(check_effect.get("has_adv", false)) and bool(check_effect.get("has_disadv", false)):
		roll_mode = "normal"
	elif bool(check_effect.get("has_adv", false)):
		roll_mode = "advantage"
	elif bool(check_effect.get("has_disadv", false)):
		roll_mode = "disadvantage"
	var formula: String = _build_attack_formula(1, stealth_mod)
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var roll_res: Dictionary = dice.call("roll", formula, roll_mode, actor_name, "隐匿检定") as Dictionary if dice != null else {}
	var total: int = int(roll_res.get("total", 0))
	var dc: int = 15
	var success: bool = total >= dc
	var summary: String = "[%s] 隐匿检定 %s = [b]%d[/b] vs DC %d -> %s" % [
		actor_name,
		str(roll_res.get("breakdown", "")),
		total,
		dc,
		"成功(获得隐形)" if success else "失败",
	]
	return {
		"success": success,
		"dc": dc,
		"roll": roll_res,
		"total": total,
		"apply_condition": "invisible" if success else "",
		"summary_bbcode": summary,
	}


func _is_mastery_enabled(attacker: Dictionary, weapon_action: Dictionary, mastery: String, options: Dictionary) -> bool:
	if mastery.is_empty():
		return false
	if bool(options.get("disable_mastery", false)):
		return false
	if weapon_action.has("mastery_enabled"):
		return bool(weapon_action.get("mastery_enabled", true))
	var known: Array[String] = _extract_string_array(attacker.get("weapon_masteries", []))
	if known.has(mastery):
		return true
	return true


func _build_attack_formula(d20_count: int, modifier: int) -> String:
	var formula: String = "%dd20" % maxi(1, d20_count)
	if modifier > 0:
		formula += "+%d" % modifier
	elif modifier < 0:
		formula += "%d" % modifier
	return formula


func _merge_unique_strings(a: Array[String], b: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for item: String in a:
		var clean_a: String = item.strip_edges().to_lower()
		if not clean_a.is_empty() and not out.has(clean_a):
			out.append(clean_a)
	for item: String in b:
		var clean_b: String = item.strip_edges().to_lower()
		if not clean_b.is_empty() and not out.has(clean_b):
			out.append(clean_b)
	return out


func _extract_grid_for_combat(from_context: Variant, fallback_dict: Dictionary) -> Vector2i:
	if from_context is Vector2i:
		return from_context as Vector2i
	if typeof(from_context) == TYPE_DICTIONARY:
		var d: Dictionary = from_context as Dictionary
		if d.has("grid_pos") and d["grid_pos"] is Vector2i:
			return d["grid_pos"] as Vector2i
		if d.has("grid_x") and d.has("grid_y"):
			return Vector2i(int(d.get("grid_x", 0)), int(d.get("grid_y", 0)))
	if fallback_dict.has("grid_pos") and fallback_dict["grid_pos"] is Vector2i:
		return fallback_dict["grid_pos"] as Vector2i
	if fallback_dict.has("grid_x") and fallback_dict.has("grid_y"):
		return Vector2i(int(fallback_dict.get("grid_x", 0)), int(fallback_dict.get("grid_y", 0)))
	return Vector2i(-9999, -9999)


func _get_size_rank(target: Dictionary) -> int:
	if target.has("size_rank"):
		return int(target.get("size_rank", 3))
	var size_key: String = str(target.get("size", target.get("size_category", "medium"))).strip_edges().to_lower()
	match size_key:
		"tiny", "微型":
			return 1
		"small", "小型":
			return 2
		"medium", "中型":
			return 3
		"large", "大型":
			return 4
		"huge", "巨型":
			return 5
		"gargantuan", "超巨型":
			return 6
		_:
			return 3


func _remove_ability_modifier_from_damage_formula(formula: String, ability_mod: int) -> String:
	var clean: String = formula.replace(" ", "").to_lower()
	if ability_mod == 0:
		return clean
	var suffix: String = "+%d" % ability_mod if ability_mod > 0 else "%d" % ability_mod
	if clean.ends_with(suffix):
		var trimmed: String = clean.substr(0, clean.length() - suffix.length())
		return trimmed if not trimmed.is_empty() else "0"
	return clean


func _is_monk_attacker(attacker: Dictionary) -> bool:
	if bool(attacker.get("is_monk", false)):
		return true
	var cls: String = str(attacker.get("class", attacker.get("char_class", ""))).strip_edges().to_lower()
	return cls == "monk" or cls == "武僧"


func _estimate_skill_modifier(actor: Dictionary, skill_id: String) -> int:
	var key: String = skill_id.strip_edges().to_lower()
	if actor.has("skill_mods") and typeof(actor["skill_mods"]) == TYPE_DICTIONARY:
		var skill_mods: Dictionary = actor["skill_mods"] as Dictionary
		if skill_mods.has(key):
			return int(skill_mods[key])
	if key == "stealth":
		if actor.has("stealth_mod"):
			return int(actor.get("stealth_mod", 0))
		var abilities: Dictionary = actor.get("abilities", {}) as Dictionary
		var dex_mod: int = CharacterData.get_ability_modifier(int(abilities.get("dex", 10)))
		var pb: int = int(actor.get("proficiency_bonus", 2))
		var prof_skills: Array[String] = _extract_string_array(actor.get("proficient_skills", []))
		var exp_skills: Array[String] = _extract_string_array(actor.get("expertise_skills", []))
		if exp_skills.has("stealth"):
			return dex_mod + pb * 2
		if prof_skills.has("stealth"):
			return dex_mod + pb
		return dex_mod
	return 0


func roll_death_save(
	current_successes: int,
	current_failures: int,
	exhaustion_level: int = 0
) -> Dictionary:
	var exh_pen: int = get_exhaustion_d20_penalty(exhaustion_level)
	var formula: String = "1d20" if exh_pen == 0 else "1d20%d" % exh_pen
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var roll_res: Dictionary = dice.call("roll", formula, "normal", "", "死亡豁免") as Dictionary if dice != null else {}
	var total: int = int(roll_res.get("total", 0))
	var is_nat20: bool = bool(roll_res.get("is_crit", false))
	var is_nat1: bool = bool(roll_res.get("is_fumble", false))

	var successes: int = clampi(current_successes, 0, 3)
	var failures: int = clampi(current_failures, 0, 3)
	var hp_restored: int = 0
	var status: String = "ongoing"
	var note: String = ""

	if is_nat20:
		successes = 0
		failures = 0
		hp_restored = 1
		status = "revived"
		note = "Nat 20! 恢复 1 HP 并苏醒"
	elif is_nat1:
		failures = mini(3, failures + 2)
		status = "dead" if failures >= 3 else "ongoing"
		note = "Nat 1! 计 2 次失败 (%d/%d)" % [successes, failures]
	elif total >= 10:
		successes = mini(3, successes + 1)
		status = "stable" if successes >= 3 else "ongoing"
		note = "成功 (%d/3 成功, %d/3 失败)" % [successes, failures]
	else:
		failures = mini(3, failures + 1)
		status = "dead" if failures >= 3 else "ongoing"
		note = "失败 (%d/3 成功, %d/3 失败)" % [successes, failures]

	return {
		"roll": roll_res,
		"total": total,
		"is_nat20": is_nat20,
		"is_nat1": is_nat1,
		"successes": successes,
		"failures": failures,
		"hp_restored": hp_restored,
		"status": status,
		"note": note,
	}


func apply_short_rest(char_data: CharacterData, hit_dice_to_spend: int = 1) -> Dictionary:
	if char_data == null:
		return { "healed": 0, "dice_spent": 0, "hp_current": 0, "summary_bbcode": "" }

	var to_spend: int = mini(maxi(hit_dice_to_spend, 0), maxi(char_data.hit_dice_remaining, 0))
	var con_mod: int = CharacterData.get_ability_modifier(int(char_data.abilities.get("con", 10)))
	var total_healed: int = 0

	var dice: Node = get_node_or_null("/root/DiceEngine")
	for i: int in range(to_spend):
		var roll_res: Dictionary = dice.call("roll", char_data.hit_die, "normal", char_data.name, "短休生命骰") as Dictionary if dice != null else {}
		var gain: int = maxi(1, int(roll_res.get("total", 1)) + con_mod)
		total_healed += gain

	char_data.hit_dice_remaining = maxi(0, char_data.hit_dice_remaining - to_spend)
	var prev_hp: int = char_data.hp_current
	char_data.hp_current = clampi(char_data.hp_current + total_healed, 0, char_data.hp_max)
	var actual_healed: int = char_data.hp_current - prev_hp
	if char_data.hp_current > 0:
		char_data.death_saves = { "successes": 0, "failures": 0 }

	var recharged_features: int = 0
	for i: int in range(char_data.features.size()):
		var f: Dictionary = char_data.features[i]
		if str(f.get("recharge", "")).strip_edges().to_lower() == "short":
			var umax: int = maxi(0, int(f.get("uses_max", 0)))
			f["uses_current"] = umax
			char_data.features[i] = f
			recharged_features += 1

	var summary: String = "[color=#58D68D][%s] 短休: 消耗 %d 枚生命骰(%s)，恢复 %d HP (当前 %d/%d，剩余生命骰 %d)[/color]" % [
		char_data.name,
		to_spend,
		char_data.hit_die,
		actual_healed,
		char_data.hp_current,
		char_data.hp_max,
		char_data.hit_dice_remaining,
	]
	if recharged_features > 0:
		summary += " | 短休特性次数已恢复"
	return {
		"healed": actual_healed,
		"dice_spent": to_spend,
		"hp_current": char_data.hp_current,
		"hit_dice_remaining": char_data.hit_dice_remaining,
		"recharged_features": recharged_features,
		"summary_bbcode": summary,
	}


func apply_long_rest(char_data: CharacterData) -> Dictionary:
	if char_data == null:
		return { "hp_current": 0, "exhaustion_level": 0, "summary_bbcode": "" }

	char_data.hp_current = char_data.hp_max
	char_data.exhaustion_level = maxi(0, char_data.exhaustion_level - 1)
	char_data.death_saves = { "successes": 0, "failures": 0 }

	var max_hit_dice: int = maxi(1, char_data.level)
	var recover_dice: int = maxi(1, floori(float(max_hit_dice) / 2.0))
	char_data.hit_dice_remaining = mini(max_hit_dice, char_data.hit_dice_remaining + recover_dice)

	for i: int in range(char_data.features.size()):
		var f: Dictionary = char_data.features[i]
		var rec: String = str(f.get("recharge", "")).strip_edges().to_lower()
		if rec == "short" or rec == "long":
			f["uses_current"] = maxi(0, int(f.get("uses_max", 0)))
			char_data.features[i] = f

	char_data.restore_all_spell_slots()

	var summary: String = "[color=#5DADE2][%s] 长休: HP 回满 (%d/%d)，力竭降至 %d 级，生命骰恢复至 %d/%d，特性与法术位已回复[/color]" % [
		char_data.name,
		char_data.hp_current,
		char_data.hp_max,
		char_data.exhaustion_level,
		char_data.hit_dice_remaining,
		max_hit_dice,
	]
	return {
		"hp_current": char_data.hp_current,
		"hp_max": char_data.hp_max,
		"exhaustion_level": char_data.exhaustion_level,
		"hit_dice_remaining": char_data.hit_dice_remaining,
		"summary_bbcode": summary,
	}


func use_feature(char_data: CharacterData, feature_id: String) -> Dictionary:
	var fid: String = feature_id.strip_edges().to_lower()
	if char_data == null or fid.is_empty():
		return { "ok": false, "feature_id": fid, "heal_amount": 0, "restore_action": false, "apply_condition": "", "summary_bbcode": "" }

	var fdef: Dictionary = get_feature(fid)
	if fdef.is_empty():
		return {
			"ok": false,
			"feature_id": fid,
			"heal_amount": 0,
			"restore_action": false,
			"apply_condition": "",
			"summary_bbcode": "[color=#E74C3C]未知特性: %s[/color]" % fid,
		}

	var fname: String = str(fdef.get("name", fid))
	var f_idx: int = -1
	for i: int in range(char_data.features.size()):
		if str(char_data.features[i].get("id", "")).strip_edges().to_lower() == fid:
			f_idx = i
			break

	if f_idx >= 0:
		var entry: Dictionary = char_data.features[f_idx]
		var umax: int = maxi(0, int(entry.get("uses_max", 0)))
		var ucur: int = int(entry.get("uses_current", 0))
		if umax > 0:
			if ucur <= 0:
				return {
					"ok": false,
					"feature_id": fid,
					"heal_amount": 0,
					"restore_action": false,
					"apply_condition": "",
					"summary_bbcode": "[color=#E74C3C][%s] %s 剩余次数不足 (0/%d)[/color]" % [char_data.name, fname, umax],
				}
			entry["uses_current"] = ucur - 1
			char_data.features[f_idx] = entry

	var effect_type: String = str(fdef.get("effect_type", "")).strip_edges().to_lower()
	var raw_formula: String = str(fdef.get("formula", "")).strip_edges()
	var heal_amount: int = 0
	var temp_hp_amount: int = 0
	var restore_action: bool = false
	var apply_condition: String = ""
	var apply_effect: Dictionary = {}
	var bonus_damage: int = 0
	var detail: String = str(fdef.get("summary", ""))
	var dice: Node = get_node_or_null("/root/DiceEngine")

	match effect_type:
		"heal":
			if raw_formula.contains("*level"):
				var mult: int = int(raw_formula.replace("*level", "").strip_edges())
				heal_amount = maxi(1, mult * maxi(1, char_data.level))
				detail = "恢复 %d HP" % heal_amount
			else:
				var f_str: String = raw_formula.replace("level", str(maxi(1, char_data.level)))
				if f_str.contains("d") and dice != null:
					var r: Dictionary = dice.call("roll", f_str, "normal", char_data.name, fname) as Dictionary
					heal_amount = maxi(1, int(r.get("total", 1)))
					detail = "恢复 [b]%d[/b] HP (%s)" % [heal_amount, str(r.get("breakdown", f_str))]
				else:
					heal_amount = maxi(1, int(f_str))
					detail = "恢复 %d HP" % heal_amount
		"restore_action":
			restore_action = true
			detail = "本回合立即额外获得一个动作！"
		"apply_condition":
			apply_condition = raw_formula if not raw_formula.is_empty() else fid
			detail = "附加状态 [%s]" % apply_condition
		"bonus_damage":
			if raw_formula.contains("d") and dice != null:
				var r: Dictionary = dice.call("roll", raw_formula, "normal", char_data.name, fname) as Dictionary
				bonus_damage = maxi(0, int(r.get("total", 0)))
				detail = "附加伤害 [b]%d[/b] (%s)" % [bonus_damage, str(r.get("breakdown", raw_formula))]
			apply_effect = {"id": fid, "name": fname, "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"attack_bonus_dice": raw_formula if not raw_formula.is_empty() else "2d8"}}
		_:
			# Mechanical handlers for ALL D&D 5r active / triggered class features
			match fid:
				"indomitable", "indomitable_2", "indomitable_3":
					apply_effect = {"id": "indomitable_ready", "name": "不屈", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"save_bonus_dice": "1d4"}}
					detail = "激发不屈意志：下次豁免重掷并附加 +%d 加值" % maxi(1, char_data.level)
				"channel_divinity":
					heal_amount = maxi(5, 5 * maxi(1, char_data.level))
					detail = "引导神力·生命护佑：恢复 [b]%d[/b] HP" % heal_amount
				"channel_divinity_paladin":
					var cha_mod: int = maxi(1, CharacterData.get_ability_modifier(int(char_data.abilities.get("cha", 10))))
					apply_effect = {"id": "sacred_weapon", "name": "圣武附魔", "duration_type": "rounds", "rounds_remaining": 10, "modifiers": {"attack_bonus_dice": "1d4", "next_attack_adv": true}}
					detail = "引导神力·圣武附魔：攻击检定 +%d（持续 10 轮）" % cha_mod
				"disciplined_focus":
					apply_effect = {"id": "monk_focus_surge", "name": "气劲凝神", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"ac_bonus": 2}}
					detail = "消耗 1 点气劲：AC +2 并进入疾风连击强化姿态"
				"innate_sorcery":
					apply_effect = {"id": "innate_sorcery", "name": "先天术法", "duration_type": "rounds", "rounds_remaining": 10, "modifiers": {"next_attack_adv": true}}
					detail = "激发先天术法：法术豁免 DC +1 且法术攻击获得优势（持续 10 轮）"
				"divine_intervention":
					heal_amount = maxi(10, 4 * maxi(1, char_data.level))
					char_data.restore_all_spell_slots()
					detail = "神圣干预降临！恢复 [b]%d[/b] HP 并回复全部法术位" % heal_amount
				"channel_nature":
					heal_amount = maxi(4, 2 * maxi(1, char_data.level))
					temp_hp_amount = 10
					detail = "自然引导：恢复 [b]%d[/b] HP 并获得 %d 临时生命值" % [heal_amount, temp_hp_amount]
				"wild_shape":
					temp_hp_amount = maxi(5, 3 * maxi(1, char_data.level))
					apply_effect = {"id": "wild_shape", "name": "荒野形态", "duration_type": "rounds", "rounds_remaining": 10, "modifiers": {"speed_delta_ft": 10}}
					detail = "化为荒野形态（棕熊）：获得 [b]%d[/b] 临时生命值，速度 +10ft" % temp_hp_amount
				"tireless":
					var wis_mod: int = maxi(1, CharacterData.get_ability_modifier(int(char_data.abilities.get("wis", 10))))
					temp_hp_amount = 5 + wis_mod
					detail = "不倦精力：获得 [b]%d[/b] 临时生命值" % temp_hp_amount
				"bardic_inspiration":
					var insp_die: String = "1d10" if char_data.level >= 10 else "1d8"
					apply_effect = {"id": "bardic_inspiration", "name": "诗人激励", "duration_type": "rounds", "rounds_remaining": 10, "modifiers": {"attack_bonus_dice": insp_die, "save_bonus_dice": insp_die}}
					detail = "奏响诗人激励：获得 1 枚激励骰（%s）" % insp_die
				"arcane_recovery", "magical_cunning", "pact_magic", "sorcerous_restoration", "eldritch_master", "memorize_spell":
					var recovered_lvl: int = 0
					for k: Variant in char_data.spell_slots.keys():
						var slot_d: Dictionary = char_data.spell_slots[k] as Dictionary
						var smax: int = int(slot_d.get("max", 0))
						var scur: int = int(slot_d.get("current", 0))
						if scur < smax:
							slot_d["current"] = mini(smax, scur + 1)
							if slot_d.has("remaining"):
								slot_d["remaining"] = slot_d["current"]
							char_data.spell_slots[k] = slot_d
							recovered_lvl = int(k)
							break
					detail = "回复 1 个 %d 环法术位" % recovered_lvl if recovered_lvl > 0 else "法术位已满，蓄势待发（回复法术能量）"
				"font_of_magic", "overchannel":
					apply_effect = {"id": "metamagic_ready", "name": "魔力强化", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"attack_bonus_dice": "1d6"}}
					detail = "激发魔力强化：下次施法获得额外威能"
				"favored_enemy":
					apply_effect = {"id": "hunters_mark", "name": "猎人印记", "duration_type": "rounds", "rounds_remaining": 10, "modifiers": {"attack_bonus_dice": "1d6"}}
					detail = "标记宿敌：武器命中附加 1d6 伤害"
				"reckless_attack":
					apply_effect = {"id": "reckless_attack", "name": "鲁莽攻击", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"next_attack_adv": true}}
					detail = "鲁莽攻击：本回合近战攻击获得优势"
				"relentless_rage":
					heal_amount = maxi(10, 2 * maxi(1, char_data.level))
					detail = "不屈狂暴：避免倒地并恢复 [b]%d[/b] HP" % heal_amount
				"countercharm":
					apply_effect = {"id": "countercharm", "name": "反制魅惑", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"save_bonus_dice": "1d4"}}
					detail = "反制魅惑：抵御魅惑与恐慌豁免强化"
				"sear_undead":
					apply_effect = {"id": "sear_undead", "name": "灼烧不死", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"attack_bonus_dice": "1d8"}}
					detail = "引导圣光灼烧不死生物"
				"restoring_touch":
					heal_amount = 10
					detail = "复原之触：净化异常状态并恢复 [b]%d[/b] HP" % heal_amount
				"tactical_mind":
					apply_effect = {"id": "tactical_mind", "name": "战术思维", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"next_check_adv": true}}
					detail = "战术思维：下一次属性检定获得 +1d10 强化"
				"tactical_shift", "step_of_the_wind", "cunning_action", "nimble_escape":
					apply_effect = {"id": fid, "name": fname, "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"speed_delta_ft": 15}}
					detail = "机动加速：本回合移动速度 +15ft 并脱离/疾走"
				"patient_defense":
					apply_effect = {"id": "patient_defense", "name": "忍耐防御", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"ac_bonus": 2}}
					detail = "忍耐防御：进入闪避姿态（AC +2）"
				"deflect_attacks":
					temp_hp_amount = maxi(6, 5 + maxi(1, char_data.level))
					detail = "拨挡攻击：架开来袭攻击（折合 %d 点伤害减免）" % temp_hp_amount
				"uncanny_dodge":
					apply_effect = {"id": "uncanny_dodge", "name": "直觉闪避", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"damage_resistance": ["bludgeoning", "piercing", "slashing"]}}
					detail = "直觉闪避：获得物理伤害减半"
				"stunning_strike":
					apply_effect = {"id": "stunning_strike", "name": "震慑拳", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"next_attack_adv": true}}
					detail = "震慑拳蓄势：下次徒手命中迫使目标体质豁免"
				"empty_body", "natures_veil":
					apply_effect = {"id": fid, "name": fname, "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"grants_condition": "invisible", "damage_resistance": ["bludgeoning", "piercing", "slashing"]}}
					detail = "隐形且获得伤害抗性"
				"stroke_of_luck":
					apply_effect = {"id": "stroke_of_luck", "name": "幸运一击", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"next_attack_adv": true, "next_check_adv": true}}
					detail = "幸运一击：下次检定/攻击视为必定成功"
				"divine_smite":
					bonus_damage = 9
					apply_effect = {"id": "divine_smite_charged", "name": "至圣斩", "duration_type": "rounds", "rounds_remaining": 1, "modifiers": {"attack_bonus_dice": "2d8"}}
					detail = "注入圣光：武器命中附加 2d8 光耀伤害"
				_:
					pass

	var summary: String = "[color=#58D68D][%s] 使用特性 %s: %s[/color]" % [char_data.name, fname, detail]
	var out_feat: Dictionary = {
		"ok": true,
		"feature_id": fid,
		"heal_amount": heal_amount,
		"temp_hp_amount": temp_hp_amount,
		"bonus_damage": bonus_damage,
		"restore_action": restore_action,
		"apply_condition": apply_condition,
		"apply_effect": apply_effect,
		"summary_bbcode": summary,
	}
	if fid == "wild_shape":
		out_feat["transform_form"] = "brown_bear"
		out_feat["transform_mode"] = "wild_shape"
	return out_feat


func cast_spell(
	caster_data: CharacterData,
	spell_id: String,
	slot_level: int = -1,
	target_data: Dictionary = {}
) -> Dictionary:
	var sid: String = spell_id.strip_edges().to_lower()
	if caster_data == null or sid.is_empty():
		return { "ok": false, "spell_id": sid, "summary_bbcode": "" }

	var sdef: Dictionary = get_spell(sid)
	if sdef.is_empty():
		return {
			"ok": false,
			"spell_id": sid,
			"summary_bbcode": "[color=#E74C3C]未知法术: %s[/color]" % sid,
		}

	var sname: String = str(sdef.get("name", sid))
	var base_level: int = int(sdef.get("level", 0))
	var eff_slot: int = base_level if slot_level < 0 else slot_level
	if base_level > 0:
		if eff_slot < base_level or not caster_data.consume_spell_slot(eff_slot):
			return {
				"ok": false,
				"spell_id": sid,
				"slot_used": 0,
				"summary_bbcode": "[color=#E74C3C][%s] 施放 %s 失败：缺少 %d 环法术位[/color]" % [caster_data.name, sname, maxi(base_level, eff_slot)],
			}
	else:
		eff_slot = 0

	var effect_type: String = str(sdef.get("effect_type", "")).strip_edges().to_lower()
	var dmg_formula: String = str(sdef.get("damage_formula", "")).strip_edges()
	var dmg_type: String = str(sdef.get("damage_type", "")).strip_edges().to_lower()
	var apply_conc: bool = bool(sdef.get("concentration", false))
	var spell_mod: int = caster_data.get_spellcasting_modifier()
	var spell_atk: int = caster_data.get_spell_attack_bonus()
	var spell_dc: int = caster_data.get_spell_save_dc()
	var dice: Node = get_node_or_null("/root/DiceEngine")

	var hit: bool = false
	var final_damage: int = 0
	var heal_amount: int = 0
	var trigger_aoe: bool = false
	var aoe_preset: Dictionary = {}
	var detail: String = str(sdef.get("summary", ""))

	match effect_type:
		"heal":
			var f_str: String = dmg_formula.replace("+mod", "+%d" % spell_mod if spell_mod >= 0 else "%d" % spell_mod)
			f_str = f_str.replace("mod", str(spell_mod))
			if dice != null and f_str.contains("d"):
				var r: Dictionary = dice.call("roll", f_str, "normal", caster_data.name, sname) as Dictionary
				heal_amount = maxi(1, int(r.get("total", 1)))
				detail = "治疗 [b]%d[/b] HP (%s)" % [heal_amount, str(r.get("breakdown", f_str))]
			else:
				heal_amount = maxi(1, spell_mod)
				detail = "治疗 %d HP" % heal_amount

		"auto_hit":
			hit = true
			if dice != null and not dmg_formula.is_empty():
				var r: Dictionary = dice.call("roll", dmg_formula, "normal", caster_data.name, sname) as Dictionary
				var raw_dmg: int = maxi(0, int(r.get("total", 0)))
				var resistances: Array[String] = _extract_string_array(target_data.get("damage_resistances", []))
				var immunities: Array[String] = _extract_string_array(target_data.get("damage_immunities", []))
				var vulnerabilities: Array[String] = _extract_string_array(target_data.get("damage_vulnerabilities", []))
				var tgt_conds: Array[String] = _extract_string_array(target_data.get("conditions", []))
				var mod_res: Dictionary = apply_damage_modifiers(raw_dmg, dmg_type, resistances, immunities, vulnerabilities, tgt_conds)
				final_damage = int(mod_res.get("final_damage", 0))
				detail = "必中！造成 [b]%d[/b] %s 伤害 (%s)" % [final_damage, dmg_type, str(r.get("breakdown", dmg_formula))]

		"attack":
			var atk_formula: String = "1d20+%d" % spell_atk if spell_atk >= 0 else "1d20%d" % spell_atk
			var atk_roll: Dictionary = dice.call("roll", atk_formula, "normal", caster_data.name, "%s 攻击" % sname) as Dictionary if dice != null else {}
			var atk_total: int = int(atk_roll.get("total", 0))
			var is_crit: bool = bool(atk_roll.get("is_crit", false))
			var is_fumble: bool = bool(atk_roll.get("is_fumble", false))
			var has_target: bool = not target_data.is_empty()
			var tgt_ac: int = int(target_data.get("ac", 10))
			if not has_target:
				hit = not is_fumble
			elif is_fumble:
				hit = false
			elif is_crit:
				hit = true
			else:
				hit = (atk_total >= tgt_ac)

			if hit and dice != null and not dmg_formula.is_empty():
				var eff_f: String = double_dice_formula(dmg_formula) if is_crit else dmg_formula
				var dmg_roll: Dictionary = dice.call("roll", eff_f, "normal", caster_data.name, "%s 伤害" % sname) as Dictionary
				var raw_dmg: int = maxi(0, int(dmg_roll.get("total", 0)))
				var resistances: Array[String] = _extract_string_array(target_data.get("damage_resistances", []))
				var immunities: Array[String] = _extract_string_array(target_data.get("damage_immunities", []))
				var vulnerabilities: Array[String] = _extract_string_array(target_data.get("damage_vulnerabilities", []))
				var tgt_conds: Array[String] = _extract_string_array(target_data.get("conditions", []))
				var mod_res: Dictionary = apply_damage_modifiers(raw_dmg, dmg_type, resistances, immunities, vulnerabilities, tgt_conds)
				final_damage = int(mod_res.get("final_damage", 0))
				var ac_str: String = " vs AC %d" % tgt_ac if has_target else ""
				detail = "攻击 %d%s 命中 -> [b]%d[/b] %s 伤害 (%s)" % [atk_total, ac_str, final_damage, dmg_type, str(dmg_roll.get("breakdown", eff_f))]
			else:
				detail = "攻击 %d vs AC %d 失手" % [atk_total, tgt_ac]

		"save_single":
			var save_ab: String = str(sdef.get("save_ability", "dex")).strip_edges().to_lower()
			var half_on_save: bool = bool(sdef.get("half_on_save", false))
			if not target_data.is_empty():
				var targets_arr: Array[Dictionary] = [target_data]
				var aoe_like: Dictionary = resolve_aoe_save(
					caster_data.name, sname, save_ab, spell_dc, dmg_formula, dmg_type, half_on_save, targets_arr
				)
				var res_arr: Array = aoe_like.get("results", []) as Array
				if not res_arr.is_empty():
					var first_r: Dictionary = res_arr[0] as Dictionary
					final_damage = int(first_r.get("final_damage", 0))
					hit = not bool(first_r.get("saved", false))
				detail = "%s 豁免 DC %d -> 伤害 [b]%d[/b] %s" % [save_ab.to_upper(), spell_dc, final_damage, dmg_type]
			else:
				var dmg_roll: Dictionary = dice.call("roll", dmg_formula, "normal", caster_data.name, sname) as Dictionary if dice != null else {}
				final_damage = maxi(0, int(dmg_roll.get("total", 0)))
				detail = "%s 豁免 DC %d | 伤害 [b]%d[/b] %s" % [save_ab.to_upper(), spell_dc, final_damage, dmg_type]

		"save_aoe":
			trigger_aoe = true
			aoe_preset = {
				"shape": str(sdef.get("aoe_shape", "sphere")),
				"size_ft": int(sdef.get("aoe_size_ft", 20)),
				"spell_name": sname,
				"save_ability": str(sdef.get("save_ability", "dex")),
				"save_dc": spell_dc,
				"damage_formula": dmg_formula,
				"damage_type": dmg_type,
				"half_on_save": bool(sdef.get("half_on_save", true)),
			}
			detail = "进入 AoE 模板预览 (%s %dft, %s DC %d)" % [
				str(aoe_preset["shape"]),
				int(aoe_preset["size_ft"]),
				str(aoe_preset["save_ability"]).to_upper(),
				spell_dc,
			]

		_:
			detail = str(sdef.get("summary", "增益生效"))

	var slot_tag: String = "戏法" if eff_slot == 0 else "%d环" % eff_slot
	var conc_tag: String = " [专注]" if apply_conc else ""
	var summary: String = "[color=#BB8FCE][%s] 施放 %s (%s)%s | %s[/color]" % [
		caster_data.name,
		sname,
		slot_tag,
		conc_tag,
		detail,
	]
	return {
		"ok": true,
		"spell_id": sid,
		"slot_used": eff_slot,
		"effect_type": effect_type,
		"hit": hit,
		"final_damage": final_damage,
		"heal_amount": heal_amount,
		"apply_concentration": apply_conc,
		"trigger_aoe": trigger_aoe,
		"aoe_preset": aoe_preset,
		"summary_bbcode": summary,
	}


func detect_opportunity_attacks(
	mover: Dictionary,
	from_grid: Vector2i,
	to_grid: Vector2i,
	all_tokens: Array[Dictionary]
) -> Array[Dictionary]:
	var triggered: Array[Dictionary] = []
	var mover_resources: Dictionary = mover.get("turn_resources", {}) as Dictionary
	if bool(mover.get("disengaged", false)) or bool(mover_resources.get("disengaged", false)):
		return triggered

	var mover_id: String = str(mover.get("instance_id", ""))
	var mover_faction: String = str(mover.get("faction", "")).strip_edges().to_lower()
	if mover_faction.is_empty():
		return triggered

	for tok: Dictionary in all_tokens:
		var tok_id: String = str(tok.get("instance_id", ""))
		if not mover_id.is_empty() and tok_id == mover_id:
			continue
		var tok_faction: String = str(tok.get("faction", "")).strip_edges().to_lower()
		if tok_faction.is_empty() or tok_faction == mover_faction:
			continue
		if int(tok.get("hp", 0)) <= 0:
			continue

		var tok_conds: Array[String] = _extract_string_array(tok.get("conditions", []))
		var blocked_by_cond: bool = false
		for c: String in tok_conds:
			if NO_REACTION_CONDITIONS.has(c):
				blocked_by_cond = true
				break
		if blocked_by_cond:
			continue

		var tok_res: Dictionary = tok.get("turn_resources", {}) as Dictionary
		var reaction_available: bool = bool(tok.get("reaction_available", tok_res.get("reaction", true)))
		if not reaction_available:
			continue

		var tok_grid: Vector2i = Vector2i(int(tok.get("grid_x", 0)), int(tok.get("grid_y", 0)))
		if tok.has("grid_pos") and tok["grid_pos"] is Vector2i:
			tok_grid = tok["grid_pos"] as Vector2i

		var dist_before: int = maxi(absi(from_grid.x - tok_grid.x), absi(from_grid.y - tok_grid.y))
		var dist_after: int = maxi(absi(to_grid.x - tok_grid.x), absi(to_grid.y - tok_grid.y))
		if dist_before <= 1 and dist_after > 1:
			triggered.append(tok.duplicate(true))

	return triggered


func get_aoe_cells(
	shape: String,
	origin_grid: Vector2i,
	target_grid: Vector2i,
	size_ft: int,
	feet_per_tile: int = 5
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var fpt: int = maxi(feet_per_tile, 1)
	var span: int = maxi(1, floori(float(size_ft) / float(fpt)))
	var shape_key: String = shape.strip_edges().to_lower()

	match shape_key:
		"sphere":
			for dy: int in range(-span, span + 1):
				for dx: int in range(-span, span + 1):
					if dx * dx + dy * dy <= span * span:
						cells.append(Vector2i(target_grid.x + dx, target_grid.y + dy))

		"cube":
			var half_low: int = floori(float(span - 1) / 2.0)
			var start_x: int = target_grid.x - half_low
			var start_y: int = target_grid.y - half_low
			for dy: int in range(span):
				for dx: int in range(span):
					cells.append(Vector2i(start_x + dx, start_y + dy))

		"cone":
			var dir_vec: Vector2 = Vector2(target_grid - origin_grid)
			if dir_vec.length_squared() < 0.0001:
				dir_vec = Vector2(1.0, 0.0)
			else:
				dir_vec = dir_vec.normalized()
			var cos_half_angle: float = 0.70710678 # cos(45 deg) -> 90 deg cone
			for dy: int in range(-span, span + 1):
				for dx: int in range(-span, span + 1):
					if dx == 0 and dy == 0:
						continue
					var v: Vector2 = Vector2(float(dx), float(dy))
					var dist: float = v.length()
					if dist <= float(span) + 0.001 and v.normalized().dot(dir_vec) >= cos_half_angle - 0.001:
						cells.append(Vector2i(origin_grid.x + dx, origin_grid.y + dy))

		"line":
			var dir_vec: Vector2 = Vector2(target_grid - origin_grid)
			if dir_vec.length_squared() < 0.0001:
				dir_vec = Vector2(1.0, 0.0)
			else:
				dir_vec = dir_vec.normalized()
			var seen: Dictionary = {}
			for step: int in range(1, span + 1):
				var cell: Vector2i = origin_grid + Vector2i(
					roundi(dir_vec.x * float(step)),
					roundi(dir_vec.y * float(step))
				)
				if cell != origin_grid and not seen.has(cell):
					seen[cell] = true
					cells.append(cell)

		_:
			cells.append(target_grid)

	return cells


func actor_has_evasion(actor: Dictionary) -> bool:
	var raw_feats: Variant = actor.get("features", [])
	if typeof(raw_feats) == TYPE_ARRAY:
		for f_var: Variant in raw_feats as Array:
			if typeof(f_var) == TYPE_DICTIONARY and str((f_var as Dictionary).get("id", "")).strip_edges().to_lower() == "evasion":
				return true
			elif typeof(f_var) == TYPE_STRING and str(f_var).strip_edges().to_lower() == "evasion":
				return true
	var cls: String = str(actor.get("class", actor.get("char_class", ""))).strip_edges().to_lower()
	var lvl: int = int(actor.get("level", 0))
	if (cls == "rogue" or cls == "monk") and lvl >= 7:
		return true
	return false


func resolve_aoe_save(
	caster_name: String,
	spell_name: String,
	save_ability: String,
	save_dc: int,
	damage_formula: String,
	damage_type: String,
	half_on_save: bool,
	targets: Array[Dictionary]
) -> Dictionary:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var dmg_roll: Dictionary = dice.call("roll", damage_formula, "normal", caster_name, "%s 伤害" % spell_name) as Dictionary if dice != null else {}
	var raw_damage: int = maxi(0, int(dmg_roll.get("total", 0)))
	var damage_breakdown: String = str(dmg_roll.get("breakdown", ""))
	var ability_key: String = save_ability.strip_edges().to_lower()

	var results: Array[Dictionary] = []
	var detail_parts: PackedStringArray = PackedStringArray()

	for tgt: Dictionary in targets:
		var tid: String = str(tgt.get("instance_id", ""))
		var tname: String = str(tgt.get("name", tid if not tid.is_empty() else "目标"))
		var tgt_conds: Array[String] = _extract_string_array(tgt.get("conditions", []))
		var exh_lvl: int = int(tgt.get("exhaustion_level", 0))
		var exh_pen: int = get_exhaustion_d20_penalty(exh_lvl)

		var save_mod: int = 0
		if tgt.has("save_mod"):
			save_mod = int(tgt.get("save_mod", 0))
		elif tgt.has("saving_throws") and typeof(tgt["saving_throws"]) == TYPE_DICTIONARY:
			var st_dict: Dictionary = tgt["saving_throws"] as Dictionary
			save_mod = int(st_dict.get(ability_key, 0))
		elif tgt.has("abilities") and typeof(tgt["abilities"]) == TYPE_DICTIONARY:
			var ab_dict: Dictionary = tgt["abilities"] as Dictionary
			save_mod = CharacterData.get_ability_modifier(int(ab_dict.get(ability_key, 10)))

		var auto_fail: bool = false
		if ability_key == "str" or ability_key == "dex":
			for c: String in tgt_conds:
				if AUTO_FAIL_STR_DEX_CONDITIONS.has(c):
					auto_fail = true
					break

		var saved: bool = false
		var save_total: int = 0
		if not auto_fail:
			var total_mod: int = save_mod + exh_pen
			var save_formula: String = "1d20"
			if total_mod > 0:
				save_formula = "1d20+%d" % total_mod
			elif total_mod < 0:
				save_formula = "1d20%d" % total_mod
			var save_roll: Dictionary = dice.call("roll", save_formula, "normal", tname, "%s 豁免" % ability_key.to_upper()) as Dictionary if dice != null else {}
			save_total = int(save_roll.get("total", 0))
			saved = (save_total >= save_dc)

		var post_save_dmg: int = raw_damage
		var has_evasion: bool = (ability_key == "dex") and half_on_save and actor_has_evasion(tgt)
		if has_evasion:
			post_save_dmg = 0 if saved else floori(float(raw_damage) / 2.0)
		elif saved:
			post_save_dmg = floori(float(raw_damage) / 2.0) if half_on_save else 0

		var resistances: Array[String] = _extract_string_array(tgt.get("damage_resistances", []))
		var immunities: Array[String] = _extract_string_array(tgt.get("damage_immunities", []))
		var vulnerabilities: Array[String] = _extract_string_array(tgt.get("damage_vulnerabilities", []))
		var mod_res: Dictionary = apply_damage_modifiers(
			post_save_dmg, damage_type, resistances, immunities, vulnerabilities, tgt_conds
		)
		var final_dmg: int = int(mod_res.get("final_damage", 0))
		var modifier_tag: String = str(mod_res.get("modifier_tag", ""))

		results.append({
			"instance_id": tid,
			"name": tname,
			"saved": saved,
			"auto_fail": auto_fail,
			"save_total": save_total,
			"save_dc": save_dc,
			"final_damage": final_dmg,
			"modifier_tag": modifier_tag,
		})

		var save_tag: String = "自动失败" if auto_fail else ("成功(%d)" % save_total if saved else "失败(%d)" % save_total)
		var mod_suffix: String = " [%s]" % modifier_tag if not modifier_tag.is_empty() else ""
		detail_parts.append("%s: %s -> -%d%s" % [tname, save_tag, final_dmg, mod_suffix])

	var summary: String = "[color=#BB8FCE][%s] 施放 %s (%s DC %d, 原始伤害 %d %s)[/color]" % [
		caster_name,
		spell_name,
		ability_key.to_upper(),
		save_dc,
		raw_damage,
		damage_type,
	]
	if not detail_parts.is_empty():
		summary += " | " + "; ".join(detail_parts)
	else:
		summary += " | 范围内无目标"

	return {
		"raw_damage": raw_damage,
		"damage_breakdown": damage_breakdown,
		"results": results,
		"summary_bbcode": summary,
	}


func _cond_zh(cond_id: String) -> String:
	if CONDITIONS.has(cond_id):
		var info: Dictionary = CONDITIONS[cond_id] as Dictionary
		return str(info.get("name_zh", cond_id))
	return cond_id


func _extract_string_array(val: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(val) == TYPE_ARRAY:
		for item: Variant in val as Array:
			out.append(str(item).strip_edges().to_lower())
	return out


func _to_lower_array(arr: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for s: String in arr:
		out.append(s.strip_edges().to_lower())
	return out
