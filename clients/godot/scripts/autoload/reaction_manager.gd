extends Node

signal reaction_prompted(prompt: Dictionary)
signal reaction_resolved(prompt_id: String, resolution: Dictionary)

const NO_REACTION_CONDITIONS: Array[String] = [
	"incapacitated",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
	"dead",
]

const DEFLECT_DAMAGE_TYPES: Array[String] = [
	"bludgeoning",
	"piercing",
	"slashing",
]

const ABSORB_ELEMENT_TYPES: Array[String] = [
	"acid",
	"cold",
	"fire",
	"lightning",
	"thunder",
]

const INVALID_GRID: Vector2i = Vector2i(-99999, -99999)

var _pending_prompts: Dictionary = {}
var _pending_prompt_order: Array[String] = []
var _auto_responder: Callable = Callable()
var _prompt_counter: int = 0


func is_eligible_for_reaction(actor_data: Dictionary, turn_resources: Dictionary = {}) -> bool:
	var hp: int = int(actor_data.get("hp", actor_data.get("hp_current", 1)))
	if hp <= 0:
		return false

	var conds: Array[String] = _extract_string_array(actor_data.get("conditions", []))
	for cond: String in conds:
		if NO_REACTION_CONDITIONS.has(cond):
			return false

	var resources: Dictionary = turn_resources.duplicate(true) if not turn_resources.is_empty() else (
		actor_data.get("turn_resources", {}) as Dictionary
	).duplicate(true)
	if resources.is_empty():
		return true
	return bool(resources.get("reaction", true))


func set_auto_responder(callback: Callable) -> void:
	_auto_responder = callback


func clear_auto_responder() -> void:
	_auto_responder = Callable()


func get_pending_prompts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for prompt_id: String in _pending_prompt_order:
		if not _pending_prompts.has(prompt_id):
			continue
		out.append((_pending_prompts[prompt_id] as Dictionary).duplicate(true))
	return out


func respond_reaction(prompt_id: String, trigger: bool, option_id: String = "", extra: Dictionary = {}) -> Dictionary:
	var clean_id: String = prompt_id.strip_edges()
	if clean_id.is_empty() or not _pending_prompts.has(clean_id):
		return {
			"ok": false,
			"prompt_id": clean_id,
			"trigger": false,
		}

	var prompt: Dictionary = (_pending_prompts[clean_id] as Dictionary).duplicate(true)
	_pending_prompts.erase(clean_id)
	_pending_prompt_order.erase(clean_id)

	var clean_option_id: String = option_id.strip_edges().to_lower()
	if trigger and clean_option_id.is_empty():
		clean_option_id = _get_first_option_id(prompt)

	var selected_option: Dictionary = _find_option(prompt, clean_option_id)
	var effective_trigger: bool = trigger and (not selected_option.is_empty())
	var resolution: Dictionary = {
		"prompt_id": clean_id,
		"trigger": effective_trigger,
		"option_id": clean_option_id if effective_trigger else "",
		"reactor_id": str(selected_option.get("reactor_id", prompt.get("reactor_id", ""))),
		"selected_option": selected_option.duplicate(true),
		"extra": extra.duplicate(true),
	}
	reaction_resolved.emit(clean_id, resolution.duplicate(true))
	return {
		"ok": true,
		"prompt": prompt,
		"resolution": resolution,
	}


func clear_pending() -> void:
	_pending_prompts.clear()
	_pending_prompt_order.clear()


func evaluate_attack_hit_reactions(
	attack_result: Dictionary,
	attacker: Dictionary,
	defender: Dictionary,
	context: Dictionary = {}
) -> Dictionary:
	var out_attack: Dictionary = attack_result.duplicate(true)
	var defender_resources: Dictionary = (defender.get("turn_resources", {}) as Dictionary).duplicate(true)
	var result: Dictionary = {
		"triggered": false,
		"prompted": false,
		"prompt_id": "",
		"option_id": "",
		"reactor_id": "",
		"summary_bbcode": "",
		"attack_result": out_attack,
	}
	if not bool(out_attack.get("hit", false)):
		return result
	if not is_eligible_for_reaction(defender, defender_resources):
		return result

	var defender_id: String = _actor_id(defender)
	var options: Array[Dictionary] = []
	if _can_use_shield(defender):
		options.append({
			"id": "shield",
			"label": "Shield (+5 AC)",
			"reactor_id": defender_id,
		})
	if _can_use_defensive_duelist(defender, context, out_attack):
		options.append({
			"id": "defensive_duelist",
			"label": "Defensive Duelist (+PB AC)",
			"reactor_id": defender_id,
		})
	if _can_use_deflect_attacks(defender, out_attack):
		options.append({
			"id": "deflect_attacks",
			"label": "Deflect Attacks (Reduce damage)",
			"reactor_id": defender_id,
		})
	if options.is_empty():
		return result

	var prompt: Dictionary = _build_prompt(
		"attack_hit",
		defender_id,
		"%s 触发反应窗口" % _actor_name(defender),
		"攻击命中后可用反应：请选择触发方式或跳过。",
		options,
		{
			"attacker_id": _actor_id(attacker),
			"defender_id": defender_id,
		}
	)
	var response: Dictionary = _request_reaction(prompt)
	result["prompt_id"] = str(prompt.get("id", ""))
	if not bool(response.get("trigger", false)):
		result["prompted"] = true
		return result

	var option_id: String = str(response.get("option_id", "")).strip_edges().to_lower()
	result["triggered"] = true
	result["option_id"] = option_id
	result["reactor_id"] = defender_id
	match option_id:
		"shield":
			_apply_shield_reaction(out_attack, defender)
			result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 施放 Shield，获得 +5 AC。[/color]" % _actor_name(defender)
		"defensive_duelist":
			_apply_defensive_duelist_reaction(out_attack, defender)
			result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Defensive Duelist。[/color]" % _actor_name(defender)
		"deflect_attacks":
			var reduction: int = _apply_deflect_attacks_reaction(out_attack, defender)
			result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Deflect Attacks，减伤 %d。[/color]" % [
				_actor_name(defender),
				reduction,
			]
		_:
			result["triggered"] = false
			result["summary_bbcode"] = ""
	result["attack_result"] = out_attack
	return result


func evaluate_damage_reactions(
	damage_event: Dictionary,
	attacker: Dictionary,
	defender: Dictionary,
	allies: Array = [],
	context: Dictionary = {}
) -> Dictionary:
	var damage_type: String = str(damage_event.get("damage_type", "")).strip_edges().to_lower()
	var base_damage: int = _extract_damage_amount(damage_event)
	var result: Dictionary = {
		"triggered": false,
		"prompted": false,
		"prompt_id": "",
		"option_id": "",
		"reactor_id": "",
		"damage_before_reaction": base_damage,
		"damage_after_reaction": base_damage,
		"retaliation_damage": {},
		"summary_bbcode": "",
	}
	if base_damage <= 0:
		return result

	var options: Array[Dictionary] = []
	var defender_resources: Dictionary = (defender.get("turn_resources", {}) as Dictionary).duplicate(true)
	var defender_id: String = _actor_id(defender)
	if is_eligible_for_reaction(defender, defender_resources):
		if _can_use_uncanny_dodge(defender, attacker, context):
			options.append({
				"id": "uncanny_dodge",
				"label": "Uncanny Dodge (halve damage)",
				"reactor_id": defender_id,
			})
		if _can_use_absorb_elements(defender, damage_type):
			options.append({
				"id": "absorb_elements",
				"label": "Absorb Elements",
				"reactor_id": defender_id,
			})
		if _can_use_hellish_rebuke(defender, attacker, context):
			options.append({
				"id": "hellish_rebuke",
				"label": "Hellish Rebuke",
				"reactor_id": defender_id,
			})

	var ally_list: Array[Dictionary] = _to_dictionary_array(allies)
	for ally: Dictionary in ally_list:
		var ally_id: String = _actor_id(ally)
		if ally_id.is_empty() or ally_id == defender_id:
			continue
		var ally_resources: Dictionary = (ally.get("turn_resources", {}) as Dictionary).duplicate(true)
		if not is_eligible_for_reaction(ally, ally_resources):
			continue
		if not _has_interception(ally):
			continue
		if not _within_5ft(ally, defender):
			continue
		options.append({
			"id": "interception:%s" % ally_id,
			"label": "%s: Interception" % _actor_name(ally),
			"reactor_id": ally_id,
		})

	if options.is_empty():
		return result

	var prompt: Dictionary = _build_prompt(
		"damage_taken",
		defender_id,
		"%s 受到伤害" % _actor_name(defender),
		"伤害结算前可触发反应：请选择触发方式或跳过。",
		options,
		{
			"attacker_id": _actor_id(attacker),
			"defender_id": defender_id,
			"damage_type": damage_type,
			"damage": base_damage,
		}
	)
	var response: Dictionary = _request_reaction(prompt)
	result["prompt_id"] = str(prompt.get("id", ""))
	if not bool(response.get("trigger", false)):
		result["prompted"] = true
		return result

	var option_id: String = str(response.get("option_id", "")).strip_edges().to_lower()
	result["triggered"] = true
	result["option_id"] = option_id
	result["reactor_id"] = str(response.get("reactor_id", ""))
	if option_id == "uncanny_dodge":
		_consume_actor_reaction(defender)
		var halved: int = floori(float(base_damage) / 2.0)
		result["damage_after_reaction"] = halved
		result["reactor_id"] = defender_id
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Uncanny Dodge，伤害减半为 %d。[/color]" % [
			_actor_name(defender),
			halved,
		]
	elif option_id == "absorb_elements":
		_consume_actor_reaction(defender)
		_consume_actor_spell_slot(defender, 1)
		var absorbed: int = floori(float(base_damage) / 2.0)
		result["damage_after_reaction"] = absorbed
		result["reactor_id"] = defender_id
		_apply_absorb_elements_effect(defender, damage_type)
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Absorb Elements，本次 %s 伤害减半为 %d。[/color]" % [
			_actor_name(defender),
			damage_type,
			absorbed,
		]
	elif option_id == "hellish_rebuke":
		_consume_actor_reaction(defender)
		_consume_actor_spell_slot(defender, 1)
		result["reactor_id"] = defender_id
		result["retaliation_damage"] = _resolve_hellish_rebuke(defender, attacker)
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Hellish Rebuke。[/color]" % _actor_name(defender)
	elif option_id.begins_with("interception:"):
		var ally_id: String = option_id.trim_prefix("interception:")
		var ally_data: Dictionary = _find_actor_by_id(ally_id, ally_list)
		if not ally_data.is_empty():
			_consume_actor_reaction(ally_data)
			var reduction: int = _roll_1d10_plus_pb(ally_data)
			var reduced_damage: int = maxi(0, base_damage - reduction)
			result["damage_after_reaction"] = reduced_damage
			result["reactor_id"] = ally_id
			result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 触发 Interception，减伤 %d（剩余 %d）。[/color]" % [
				_actor_name(ally_data),
				reduction,
				reduced_damage,
			]
	else:
		result["triggered"] = false
	result["damage_after_reaction"] = maxi(0, int(result.get("damage_after_reaction", base_damage)))
	return result


func evaluate_opportunity_attacks(
	mover: Dictionary,
	from_grid: Vector2i,
	to_grid: Vector2i,
	enemies: Array,
	context: Dictionary = {}
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mover_resources: Dictionary = mover.get("turn_resources", {}) as Dictionary
	if bool(mover.get("disengaged", false)) or bool(mover_resources.get("disengaged", false)):
		return out
	if bool(context.get("forced_movement", mover.get("forced_movement", false))):
		return out

	var enemy_list: Array[Dictionary] = _to_dictionary_array(enemies)
	for enemy: Dictionary in enemy_list:
		if not _is_enemy(mover, enemy):
			continue
		var enemy_resources: Dictionary = (enemy.get("turn_resources", {}) as Dictionary).duplicate(true)
		if not is_eligible_for_reaction(enemy, enemy_resources):
			continue
		var enemy_grid: Vector2i = _extract_grid(enemy)
		if enemy_grid == INVALID_GRID:
			continue
		var reach_ft: int = _extract_reach_ft(enemy)
		var reach_tiles: int = 2 if reach_ft >= 10 else 1
		var dist_before: int = _chebyshev_distance(enemy_grid, from_grid)
		var dist_after: int = _chebyshev_distance(enemy_grid, to_grid)
		if not (dist_before <= reach_tiles and dist_after > reach_tiles):
			continue

		var enemy_id: String = _actor_id(enemy)
		var options: Array[Dictionary] = [
			{
				"id": "weapon_oa",
				"label": "Opportunity Attack (Weapon)",
				"reactor_id": enemy_id,
			}
		]
		if _can_use_war_caster(enemy):
			options.append({
				"id": "war_caster_spell",
				"label": "War Caster (single-target spell)",
				"reactor_id": enemy_id,
			})

		var prompt: Dictionary = _build_prompt(
			"opportunity_attack",
			enemy_id,
			"%s 触发借机攻击" % _actor_name(enemy),
			"目标离开触及范围：可触发借机攻击反应。",
			options,
			{
				"mover_id": _actor_id(mover),
				"enemy_id": enemy_id,
				"reach_ft": reach_ft,
			}
		)
		var response: Dictionary = _request_reaction(prompt)
		if not bool(response.get("trigger", false)):
			continue

		_consume_actor_reaction(enemy)
		var option_id: String = str(response.get("option_id", "weapon_oa")).strip_edges().to_lower()
		var oa_result: Dictionary = {}
		if option_id == "war_caster_spell":
			oa_result = _resolve_war_caster_spell(enemy, mover, response, context, reach_ft)
		else:
			oa_result = _resolve_weapon_opportunity_attack(enemy, mover, context, reach_ft)

		var hit: bool = bool(oa_result.get("hit", false))
		if hit and _has_feat(enemy, "sentinel"):
			oa_result["sentinel_stopped"] = true
			oa_result["mover_speed_zeroed"] = true
			mover["remaining_speed_ft"] = 0
			var tr: Dictionary = (mover.get("turn_resources", {}) as Dictionary).duplicate(true)
			if not tr.is_empty():
				tr["remaining_speed_ft"] = 0
				mover["turn_resources"] = tr

		oa_result["prompt_id"] = str(prompt.get("id", ""))
		oa_result["option_id"] = option_id
		oa_result["attacker_id"] = enemy_id
		oa_result["target_id"] = _actor_id(mover)
		out.append(oa_result)
	return out


func evaluate_counterspell(
	caster: Dictionary,
	spell: Dictionary,
	enemies: Array,
	context: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {
		"triggered": false,
		"countered": false,
		"reactor_id": "",
		"prompt_id": "",
		"caster_slot_consumed": true,
		"counterspell_slot_used": -1,
		"save_result": {},
		"summary_bbcode": "",
	}
	var enemy_list: Array[Dictionary] = _to_dictionary_array(enemies)
	var options: Array[Dictionary] = []
	var eligible_by_option: Dictionary = {}
	for enemy: Dictionary in enemy_list:
		if not _is_enemy(caster, enemy):
			continue
		var enemy_resources: Dictionary = (enemy.get("turn_resources", {}) as Dictionary).duplicate(true)
		if not is_eligible_for_reaction(enemy, enemy_resources):
			continue
		if not _has_spell(enemy, "counterspell"):
			continue
		if _find_available_slot_level(enemy, 3) < 3:
			continue
		var dist_ft: int = _distance_ft_between(caster, enemy, context)
		if dist_ft >= 0 and dist_ft > 60:
			continue
		var enemy_id: String = _actor_id(enemy)
		var option_id: String = "counterspell:%s" % enemy_id
		options.append({
			"id": option_id,
			"label": "%s: Counterspell" % _actor_name(enemy),
			"reactor_id": enemy_id,
		})
		eligible_by_option[option_id] = enemy.duplicate(true)
	if options.is_empty():
		return result

	var prompt: Dictionary = _build_prompt(
		"counterspell",
		_actor_id(caster),
		"Counterspell 窗口",
		"敌方施法中：可触发 Counterspell 反制。",
		options,
		{
			"caster_id": _actor_id(caster),
			"spell_id": str(spell.get("id", "")),
		}
	)
	var response: Dictionary = _request_reaction(prompt)
	result["prompt_id"] = str(prompt.get("id", ""))
	if not bool(response.get("trigger", false)):
		return result

	var option_id: String = str(response.get("option_id", "")).strip_edges().to_lower()
	if not eligible_by_option.has(option_id):
		return result
	var reactor: Dictionary = (eligible_by_option[option_id] as Dictionary).duplicate(true)
	var reactor_id: String = _actor_id(reactor)
	_consume_actor_reaction(reactor)
	var slot_used: int = _consume_actor_spell_slot(reactor, 3, 3)
	if slot_used < 3:
		slot_used = _consume_actor_spell_slot(reactor, 3)
	if slot_used < 3:
		return result

	var spell_level: int = int(spell.get("level", -1))
	if spell_level >= 0 and spell_level <= slot_used:
		result["triggered"] = true
		result["countered"] = true
		result["reactor_id"] = reactor_id
		result["counterspell_slot_used"] = slot_used
		result["save_result"] = {}
		result["caster_slot_consumed"] = false
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 使用 Counterspell（%d环），自动反制 %d环法术且不消耗施法者法术位。[/color]" % [
			_actor_name(reactor),
			slot_used,
			spell_level,
		]
		return result

	var save_dc: int = _get_spell_save_dc(reactor)
	var rules: Node = get_node_or_null("/root/Rules5r")
	var save_result: Dictionary = {}
	if rules != null:
		save_result = rules.call("roll_saving_throw", caster, "con", save_dc, {}) as Dictionary
	var saved: bool = bool(save_result.get("saved", false))
	var countered: bool = not saved
	result["triggered"] = true
	result["countered"] = countered
	result["reactor_id"] = reactor_id
	result["counterspell_slot_used"] = slot_used
	result["save_result"] = save_result
	result["caster_slot_consumed"] = not countered
	if countered:
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 使用 Counterspell，%s 体质豁免失败，法术被反制且不消耗施法位。[/color]" % [
			_actor_name(reactor),
			_actor_name(caster),
		]
	else:
		result["summary_bbcode"] = "[color=#AF7AC5][反应] %s 使用 Counterspell，但 %s 体质豁免成功，法术正常生效。[/color]" % [
			_actor_name(reactor),
			_actor_name(caster),
		]
	return result


func _request_reaction(prompt: Dictionary) -> Dictionary:
	var prompt_copy: Dictionary = prompt.duplicate(true)
	var prompt_id: String = str(prompt_copy.get("id", ""))
	if _auto_responder.is_valid():
		var raw: Variant = _auto_responder.call(prompt_copy.duplicate(true))
		var reply: Dictionary = raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}
		var trigger: bool = bool(reply.get("trigger", false))
		var option_id: String = str(reply.get("option_id", "")).strip_edges().to_lower()
		if trigger and option_id.is_empty():
			option_id = _get_first_option_id(prompt_copy)
		var selected_option: Dictionary = _find_option(prompt_copy, option_id)
		var effective_trigger: bool = trigger and not selected_option.is_empty()
		var extra: Dictionary = {}
		for key_var: Variant in reply.keys():
			var key: String = str(key_var)
			if key == "trigger" or key == "option_id":
				continue
			extra[key] = reply[key_var]
		var resolution: Dictionary = {
			"prompt_id": prompt_id,
			"trigger": effective_trigger,
			"option_id": option_id if effective_trigger else "",
			"reactor_id": str(selected_option.get("reactor_id", prompt_copy.get("reactor_id", ""))),
			"selected_option": selected_option.duplicate(true),
			"extra": extra.duplicate(true),
		}
		reaction_resolved.emit(prompt_id, resolution.duplicate(true))
		return resolution

	_pending_prompts[prompt_id] = prompt_copy.duplicate(true)
	if not _pending_prompt_order.has(prompt_id):
		_pending_prompt_order.append(prompt_id)
	reaction_prompted.emit(prompt_copy.duplicate(true))
	return {
		"prompt_id": prompt_id,
		"trigger": false,
		"option_id": "",
		"reactor_id": str(prompt_copy.get("reactor_id", "")),
		"selected_option": {},
		"extra": {},
	}


func _build_prompt(
	trigger_type: String,
	reactor_id: String,
	title: String,
	description: String,
	options: Array[Dictionary],
	context: Dictionary = {}
) -> Dictionary:
	_prompt_counter += 1
	return {
		"id": "%s_%d" % [trigger_type, _prompt_counter],
		"trigger_type": trigger_type,
		"reactor_id": reactor_id,
		"title": title,
		"description": description,
		"options": _clone_dictionary_array(options),
		"context": context.duplicate(true),
	}


func _apply_shield_reaction(out_attack: Dictionary, defender: Dictionary) -> void:
	_consume_actor_reaction(defender)
	_consume_actor_spell_slot(defender, 1)
	var defender_id: String = _actor_id(defender)
	var effects: Node = get_node_or_null("/root/EffectManager")
	if effects != null and not defender_id.is_empty():
		effects.call("add_effect", defender_id, {
			"name": "Shield",
			"source_id": defender_id,
			"target_id": defender_id,
			"duration_type": "until_start_of_next_turn",
			"owner_turn_id": defender_id,
			"modifiers": {
				"ac_bonus": 5,
				"stack_key": "shield_spell",
			},
		})
	var old_ac: int = int(out_attack.get("target_ac", defender.get("ac", 10)))
	var new_ac: int = old_ac + 5
	out_attack["target_ac"] = new_ac
	var attack_total: int = int((out_attack.get("attack_roll", {}) as Dictionary).get("total", 0))
	var is_crit: bool = bool(out_attack.get("is_crit", false))
	if (not is_crit) and attack_total < new_ac:
		out_attack["hit"] = false
		out_attack["final_damage"] = 0
		out_attack["total_damage"] = 0
		out_attack["damage"] = 0
		out_attack["reversed_by_reaction"] = "shield"


func _apply_defensive_duelist_reaction(out_attack: Dictionary, defender: Dictionary) -> void:
	_consume_actor_reaction(defender)
	var pb: int = maxi(1, int(defender.get("proficiency_bonus", 2)))
	var old_ac: int = int(out_attack.get("target_ac", defender.get("ac", 10)))
	var new_ac: int = old_ac + pb
	out_attack["target_ac"] = new_ac
	out_attack["defensive_duelist_bonus"] = pb
	var attack_total: int = int((out_attack.get("attack_roll", {}) as Dictionary).get("total", 0))
	var is_crit: bool = bool(out_attack.get("is_crit", false))
	if (not is_crit) and attack_total < new_ac:
		out_attack["hit"] = false
		out_attack["final_damage"] = 0
		out_attack["total_damage"] = 0
		out_attack["damage"] = 0
		out_attack["reversed_by_reaction"] = "defensive_duelist"


func _apply_deflect_attacks_reaction(out_attack: Dictionary, defender: Dictionary) -> int:
	_consume_actor_reaction(defender)
	var monk_level: int = maxi(0, int(defender.get("level", 0)))
	var dex_mod: int = _get_ability_modifier(defender, "dex")
	var reduction_roll: int = _roll_formula_total("1d10")
	var reduction: int = maxi(0, reduction_roll + dex_mod + monk_level)
	var incoming_damage: int = _extract_damage_amount(out_attack)
	var reduced_damage: int = maxi(0, incoming_damage - reduction)
	out_attack["final_damage"] = reduced_damage
	out_attack["total_damage"] = reduced_damage
	out_attack["damage"] = reduced_damage
	out_attack["deflect_reduction"] = reduction
	if reduced_damage <= 0:
		out_attack["deflect_redirect_available"] = true
	return reduction


func _apply_absorb_elements_effect(defender: Dictionary, damage_type: String) -> void:
	var defender_id: String = _actor_id(defender)
	var effects: Node = get_node_or_null("/root/EffectManager")
	if effects == null or defender_id.is_empty():
		return
	effects.call("add_effect", defender_id, {
		"name": "Absorb Elements",
		"source_id": defender_id,
		"target_id": defender_id,
		"duration_type": "until_start_of_next_turn",
		"owner_turn_id": defender_id,
		"modifiers": {
			"damage_resistance": [damage_type],
			"melee_bonus_damage_dice": "1d6",
			"melee_bonus_damage_type": damage_type,
			"consume_on_attack": true,
			"stack_key": "absorb_elements",
		},
	})


func _resolve_hellish_rebuke(defender: Dictionary, attacker: Dictionary) -> Dictionary:
	var spell_dc: int = _get_spell_save_dc(defender)
	var rules: Node = get_node_or_null("/root/Rules5r")
	var save_result: Dictionary = {}
	if rules != null:
		save_result = rules.call("roll_saving_throw", attacker, "dex", spell_dc, {}) as Dictionary
	var saved: bool = bool(save_result.get("saved", false))
	var raw_damage: int = _roll_formula_total("2d10")
	var post_save: int = floori(float(raw_damage) / 2.0) if saved else raw_damage
	var final_damage: int = post_save
	if rules != null:
		var mod_res: Dictionary = rules.call(
			"apply_damage_modifiers",
			post_save,
			"fire",
			_extract_string_array(attacker.get("damage_resistances", [])),
			_extract_string_array(attacker.get("damage_immunities", [])),
			_extract_string_array(attacker.get("damage_vulnerabilities", [])),
			_extract_string_array(attacker.get("conditions", []))
		) as Dictionary
		final_damage = int(mod_res.get("final_damage", post_save))
	return {
		"name": "Hellish Rebuke",
		"raw_damage": raw_damage,
		"post_save_damage": post_save,
		"final_damage": final_damage,
		"save_result": save_result,
		"saved": saved,
		"damage_type": "fire",
	}


func _resolve_weapon_opportunity_attack(
	enemy: Dictionary,
	mover: Dictionary,
	context: Dictionary,
	reach_ft: int
) -> Dictionary:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return {
			"hit": false,
			"final_damage": 0,
			"summary_bbcode": "",
		}
	var enemy_id: String = _actor_id(enemy)
	var mover_id: String = _actor_id(mover)
	var weapon_action: Dictionary = _extract_opportunity_weapon(enemy, context, reach_ft)
	var options: Dictionary = {
		"attacker_id": enemy_id,
		"target_id": mover_id,
		"distance_ft": reach_ft,
		"disable_mastery": true,
	}
	var res: Dictionary = rules.call("resolve_attack", enemy, mover, weapon_action, options) as Dictionary
	res["type"] = "opportunity_attack"
	res["attacker_id"] = enemy_id
	res["target_id"] = mover_id
	return res


func _resolve_war_caster_spell(
	enemy: Dictionary,
	mover: Dictionary,
	response: Dictionary,
	context: Dictionary,
	reach_ft: int
) -> Dictionary:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return {
			"type": "war_caster_spell",
			"war_caster_spell_used": true,
			"hit": false,
			"final_damage": 0,
		}
	var extra: Dictionary = response.get("extra", {}) as Dictionary
	var fallback_spell: String = str(context.get("war_caster_spell_id", "fire_bolt"))
	var spell_id: String = str(extra.get("spell_id", fallback_spell)).strip_edges().to_lower()
	if spell_id.is_empty():
		spell_id = "fire_bolt"
	var spell_def: Dictionary = rules.call("get_spell", spell_id) as Dictionary
	var spell_level: int = int(spell_def.get("level", 0))
	var slot_used: int = 0
	if spell_level > 0:
		slot_used = _consume_actor_spell_slot(enemy, spell_level, spell_level)
		if slot_used < spell_level:
			return {
				"type": "war_caster_spell",
				"war_caster_spell_used": true,
				"spell_id": spell_id,
				"slot_used": -1,
				"hit": false,
				"final_damage": 0,
				"summary_bbcode": "[color=#AF7AC5][反应] %s 想用 War Caster 施法，但法术位不足。[/color]" % _actor_name(enemy),
			}

	var enemy_id: String = _actor_id(enemy)
	var mover_id: String = _actor_id(mover)
	var effect_type: String = str(spell_def.get("effect_type", "attack")).strip_edges().to_lower()
	if effect_type == "save_single":
		var dc: int = _get_spell_save_dc(enemy)
		var save_ability: String = str(spell_def.get("save_ability", "wis")).strip_edges().to_lower()
		var save_result: Dictionary = rules.call("roll_saving_throw", mover, save_ability, dc, {}) as Dictionary
		var saved: bool = bool(save_result.get("saved", false))
		var raw_damage: int = 0
		var final_damage: int = 0
		var damage_formula: String = str(spell_def.get("damage_formula", "")).strip_edges().to_lower()
		var damage_type: String = str(spell_def.get("damage_type", "force")).strip_edges().to_lower()
		if not damage_formula.is_empty():
			raw_damage = _roll_formula_total(damage_formula)
			var post_save: int = floori(float(raw_damage) / 2.0) if (saved and bool(spell_def.get("half_on_save", false))) else (
				0 if saved else raw_damage
			)
			var mod_res: Dictionary = rules.call(
				"apply_damage_modifiers",
				post_save,
				damage_type,
				_extract_string_array(mover.get("damage_resistances", [])),
				_extract_string_array(mover.get("damage_immunities", [])),
				_extract_string_array(mover.get("damage_vulnerabilities", [])),
				_extract_string_array(mover.get("conditions", []))
			) as Dictionary
			final_damage = int(mod_res.get("final_damage", post_save))
		return {
			"type": "war_caster_spell",
			"war_caster_spell_used": true,
			"attacker_id": enemy_id,
			"target_id": mover_id,
			"spell_id": spell_id,
			"slot_used": slot_used,
			"save_result": save_result,
			"hit": not saved,
			"final_damage": final_damage,
			"summary_bbcode": "[color=#AF7AC5][反应] %s 以 War Caster 施放 %s。[/color]" % [_actor_name(enemy), spell_id],
		}

	var spell_attack_bonus: int = _get_spell_attack_bonus(enemy)
	var attack_formula: String = _build_attack_formula(1, spell_attack_bonus)
	var damage_formula_attack: String = str(spell_def.get("damage_formula", "1d10")).strip_edges().to_lower()
	var damage_type_attack: String = str(spell_def.get("damage_type", "force")).strip_edges().to_lower()
	var spell_weapon_action: Dictionary = {
		"label": "借机施法: %s" % spell_id,
		"roll": attack_formula,
		"damage": damage_formula_attack,
		"damage_type": damage_type_attack,
		"range_ft": maxi(5, int(spell_def.get("range_ft", 60))),
		"mastery": "",
		"ability_mod": maxi(0, _get_spellcasting_modifier(enemy)),
		"mastery_enabled": false,
	}
	var options: Dictionary = {
		"attacker_id": enemy_id,
		"target_id": mover_id,
		"distance_ft": reach_ft,
		"disable_mastery": true,
	}
	var attack_res: Dictionary = rules.call("resolve_attack", enemy, mover, spell_weapon_action, options) as Dictionary
	attack_res["type"] = "war_caster_spell"
	attack_res["war_caster_spell_used"] = true
	attack_res["spell_id"] = spell_id
	attack_res["slot_used"] = slot_used
	attack_res["attacker_id"] = enemy_id
	attack_res["target_id"] = mover_id
	return attack_res


func _consume_actor_reaction(actor: Dictionary) -> void:
	var tr: Dictionary = (actor.get("turn_resources", {}) as Dictionary).duplicate(true)
	if tr.is_empty():
		tr = { "reaction": true }
	if bool(tr.get("reaction", true)):
		var actor_id: String = _actor_id(actor)
		var bus: Node = get_node_or_null("/root/ActionBus")
		if bus != null and not actor_id.is_empty():
			bus.call("dispatch", {
				"type": "USE_TURN_RESOURCE",
				"instance_id": actor_id,
				"resource": "reaction",
			})
	tr["reaction"] = false
	actor["turn_resources"] = tr


func _consume_actor_spell_slot(actor: Dictionary, minimum_level: int, specific_level: int = -1) -> int:
	var slots: Dictionary = (actor.get("spell_slots", {}) as Dictionary).duplicate(true)
	if slots.is_empty():
		return -1

	var chosen_level: int = -1
	if specific_level > 0:
		var specific_variant: Variant = _get_slot_variant(slots, specific_level)
		if _get_slot_remaining_from_variant(specific_variant) > 0:
			chosen_level = specific_level
	else:
		var levels: Array[int] = []
		for key_var: Variant in slots.keys():
			var lvl: int = int(str(key_var))
			if lvl >= minimum_level:
				levels.append(lvl)
		levels.sort()
		for lvl: int in levels:
			var v: Variant = _get_slot_variant(slots, lvl)
			if _get_slot_remaining_from_variant(v) > 0:
				chosen_level = lvl
				break
	if chosen_level < minimum_level:
		return -1

	var slot_variant: Variant = _get_slot_variant(slots, chosen_level)
	var rem: int = _get_slot_remaining_from_variant(slot_variant)
	if rem <= 0:
		return -1
	var max_v: int = maxi(rem, _get_slot_max_from_variant(slot_variant))
	slots[str(chosen_level)] = {
		"max": max_v,
		"remaining": rem - 1,
	}
	actor["spell_slots"] = slots
	return chosen_level


func _can_use_shield(defender: Dictionary) -> bool:
	return _has_spell(defender, "shield") and _find_available_slot_level(defender, 1) >= 1


func _can_use_defensive_duelist(defender: Dictionary, context: Dictionary, attack_result: Dictionary) -> bool:
	if not _has_feat(defender, "defensive_duelist"):
		return false
	if not _has_finesse_weapon(defender, context):
		return false
	return _is_melee_attack(context, attack_result)


func _can_use_deflect_attacks(defender: Dictionary, attack_result: Dictionary) -> bool:
	if not _is_monk_level_at_least(defender, 3):
		return false
	var dmg_type: String = str(attack_result.get("damage_type", "")).strip_edges().to_lower()
	if not DEFLECT_DAMAGE_TYPES.has(dmg_type):
		return false
	var incoming_damage: int = _extract_damage_amount(attack_result)
	return incoming_damage > 0


func _can_use_uncanny_dodge(defender: Dictionary, _attacker: Dictionary, context: Dictionary) -> bool:
	if not (_has_feature(defender, "uncanny_dodge") or _is_class_level_at_least(defender, "rogue", 5)):
		return false
	if context.has("attacker_visible") and not bool(context.get("attacker_visible", true)):
		return false
	return true


func _can_use_absorb_elements(defender: Dictionary, damage_type: String) -> bool:
	if not ABSORB_ELEMENT_TYPES.has(damage_type):
		return false
	if not _has_spell(defender, "absorb_elements"):
		return false
	return _find_available_slot_level(defender, 1) >= 1


func _can_use_hellish_rebuke(defender: Dictionary, attacker: Dictionary, context: Dictionary) -> bool:
	if not _has_spell(defender, "hellish_rebuke"):
		return false
	if _find_available_slot_level(defender, 1) < 1:
		return false
	var dist_ft: int = _distance_ft_between(defender, attacker, context)
	return dist_ft < 0 or dist_ft <= 60


func _has_interception(actor: Dictionary) -> bool:
	return _has_feat(actor, "fighting_style_interception") or _has_feat(actor, "interception")


func _can_use_war_caster(actor: Dictionary) -> bool:
	if not _has_feat(actor, "war_caster"):
		return false
	return _has_spell(actor, "fire_bolt") or _has_spell(actor, "hold_person")


func _is_melee_attack(context: Dictionary, attack_result: Dictionary) -> bool:
	if bool(context.get("is_melee_attack", false)):
		return true
	var range_ft_ctx: int = int(context.get("range_ft", -1))
	if range_ft_ctx > 0:
		return range_ft_ctx <= 5
	var range_ft_res: int = int(attack_result.get("range_ft", -1))
	if range_ft_res > 0:
		return range_ft_res <= 5
	return true


func _has_finesse_weapon(defender: Dictionary, context: Dictionary) -> bool:
	if bool(defender.get("has_finesse_weapon", false)):
		return true
	if bool(context.get("defender_has_finesse_weapon", false)):
		return true
	var weapon: Dictionary = defender.get("equipped_weapon", {}) as Dictionary
	if bool(weapon.get("finesse", false)):
		return true
	var traits: Array[String] = _extract_string_array(weapon.get("traits", []))
	return traits.has("finesse")


func _is_monk_level_at_least(actor: Dictionary, min_level: int) -> bool:
	if _has_feature(actor, "deflect_attacks"):
		return int(actor.get("level", 0)) >= min_level
	var cls: String = str(actor.get("class", actor.get("char_class", ""))).strip_edges().to_lower()
	if cls != "monk" and cls != "武僧":
		return false
	return int(actor.get("level", 0)) >= min_level


func _is_class_level_at_least(actor: Dictionary, class_id: String, min_level: int) -> bool:
	var cls: String = str(actor.get("class", actor.get("char_class", ""))).strip_edges().to_lower()
	var key: String = class_id.strip_edges().to_lower()
	var aliases: Array[String] = [key]
	if key == "rogue":
		aliases.append("游荡者")
	if key == "monk":
		aliases.append("武僧")
	if not aliases.has(cls):
		return false
	return int(actor.get("level", 0)) >= min_level


func _has_feat(actor: Dictionary, feat_id: String) -> bool:
	var key: String = feat_id.strip_edges().to_lower()
	var feats: Array[String] = _extract_string_array(actor.get("feats", []))
	return feats.has(key)


func _has_feature(actor: Dictionary, feature_id: String) -> bool:
	var key: String = feature_id.strip_edges().to_lower()
	if key.is_empty():
		return false
	var features_raw: Array = actor.get("features", []) as Array
	for item: Variant in features_raw:
		if typeof(item) == TYPE_STRING:
			if str(item).strip_edges().to_lower() == key:
				return true
		elif typeof(item) == TYPE_DICTIONARY:
			var d: Dictionary = item as Dictionary
			if str(d.get("id", "")).strip_edges().to_lower() == key:
				return true
	return false


func _has_spell(actor: Dictionary, spell_id: String) -> bool:
	var key: String = spell_id.strip_edges().to_lower()
	if key.is_empty():
		return false
	var known: Array[String] = _extract_string_array(actor.get("known_spells", []))
	if known.has(key):
		return true
	var prepared: Array[String] = _extract_string_array(actor.get("prepared_spells", []))
	if prepared.has(key):
		return true
	var spells: Array[String] = _extract_string_array(actor.get("spells", []))
	return spells.has(key)


func _roll_1d10_plus_pb(actor: Dictionary) -> int:
	var pb: int = maxi(1, int(actor.get("proficiency_bonus", 2)))
	var d10_val: int = _roll_formula_total("1d10")
	return maxi(0, d10_val + pb)


func _roll_formula_total(formula: String) -> int:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	if dice == null:
		return 0
	var res: Dictionary = dice.call("roll", formula, "normal", "", "") as Dictionary
	return int(res.get("total", 0))


func _distance_ft_between(a: Dictionary, b: Dictionary, context: Dictionary = {}) -> int:
	if context.has("distance_ft"):
		return int(context.get("distance_ft", -1))
	var ga: Vector2i = _extract_grid(a)
	var gb: Vector2i = _extract_grid(b)
	if ga == INVALID_GRID or gb == INVALID_GRID:
		return -1
	var feet_per_tile: int = maxi(1, int(context.get("feet_per_tile", 5)))
	return _chebyshev_distance(ga, gb) * feet_per_tile


func _within_5ft(a: Dictionary, b: Dictionary) -> bool:
	var ga: Vector2i = _extract_grid(a)
	var gb: Vector2i = _extract_grid(b)
	if ga == INVALID_GRID or gb == INVALID_GRID:
		return false
	return _chebyshev_distance(ga, gb) <= 1


func _extract_reach_ft(enemy: Dictionary) -> int:
	if enemy.has("reach_ft"):
		return maxi(5, int(enemy.get("reach_ft", 5)))
	var oa_weapon: Dictionary = enemy.get("opportunity_attack", {}) as Dictionary
	if oa_weapon.has("reach_ft"):
		return maxi(5, int(oa_weapon.get("reach_ft", 5)))
	if oa_weapon.has("range_ft"):
		return maxi(5, int(oa_weapon.get("range_ft", 5)))
	return 5


func _extract_opportunity_weapon(enemy: Dictionary, context: Dictionary, reach_ft: int) -> Dictionary:
	if enemy.has("opportunity_attack") and typeof(enemy["opportunity_attack"]) == TYPE_DICTIONARY:
		var from_enemy: Dictionary = (enemy["opportunity_attack"] as Dictionary).duplicate(true)
		if not from_enemy.has("range_ft"):
			from_enemy["range_ft"] = reach_ft
		if not from_enemy.has("label"):
			from_enemy["label"] = "借机攻击"
		return from_enemy

	var by_id: Dictionary = context.get("opportunity_weapons_by_id", {}) as Dictionary
	var eid: String = _actor_id(enemy)
	if by_id.has(eid) and typeof(by_id[eid]) == TYPE_DICTIONARY:
		var from_ctx: Dictionary = (by_id[eid] as Dictionary).duplicate(true)
		if not from_ctx.has("range_ft"):
			from_ctx["range_ft"] = reach_ft
		if not from_ctx.has("label"):
			from_ctx["label"] = "借机攻击"
		return from_ctx

	var attack_bonus: int = int(enemy.get("attack_bonus", int(enemy.get("proficiency_bonus", 2)) + _best_weapon_modifier(enemy)))
	var ability_mod: int = _best_weapon_modifier(enemy)
	var roll_formula: String = _build_attack_formula(1, attack_bonus)
	var damage_formula: String = "1d8"
	if ability_mod > 0:
		damage_formula += "+%d" % ability_mod
	elif ability_mod < 0:
		damage_formula += "%d" % ability_mod
	return {
		"label": "借机攻击",
		"roll": roll_formula,
		"damage": damage_formula,
		"damage_type": str(enemy.get("damage_type", "slashing")),
		"range_ft": reach_ft,
		"ability_mod": ability_mod,
		"mastery": "",
		"mastery_enabled": false,
	}


func _best_weapon_modifier(actor: Dictionary) -> int:
	var str_mod: int = _get_ability_modifier(actor, "str")
	var dex_mod: int = _get_ability_modifier(actor, "dex")
	return maxi(str_mod, dex_mod)


func _get_spellcasting_modifier(actor: Dictionary) -> int:
	if actor.has("spellcasting_mod"):
		return int(actor.get("spellcasting_mod", 0))
	var ability_key: String = str(actor.get("spellcasting_ability", "int")).strip_edges().to_lower()
	return _get_ability_modifier(actor, ability_key)


func _get_spell_attack_bonus(actor: Dictionary) -> int:
	if actor.has("spell_attack_bonus"):
		return int(actor.get("spell_attack_bonus", 0))
	return int(actor.get("proficiency_bonus", 2)) + _get_spellcasting_modifier(actor)


func _get_spell_save_dc(actor: Dictionary) -> int:
	if actor.has("spell_save_dc"):
		return int(actor.get("spell_save_dc", 10))
	return 8 + int(actor.get("proficiency_bonus", 2)) + _get_spellcasting_modifier(actor)


func _get_ability_modifier(actor: Dictionary, ability_key: String) -> int:
	if actor.has("%s_mod" % ability_key):
		return int(actor.get("%s_mod" % ability_key, 0))
	var abilities: Dictionary = actor.get("abilities", {}) as Dictionary
	var score: int = int(abilities.get(ability_key, 10))
	return CharacterData.get_ability_modifier(score)


func _build_attack_formula(d20_count: int, modifier: int) -> String:
	var out: String = "%dd20" % maxi(1, d20_count)
	if modifier > 0:
		out += "+%d" % modifier
	elif modifier < 0:
		out += "%d" % modifier
	return out


func _extract_damage_amount(data: Dictionary) -> int:
	if data.has("damage"):
		return maxi(0, int(data.get("damage", 0)))
	if data.has("final_damage"):
		return maxi(0, int(data.get("final_damage", 0)))
	if data.has("total_damage"):
		return maxi(0, int(data.get("total_damage", 0)))
	if data.has("attack_result") and typeof(data["attack_result"]) == TYPE_DICTIONARY:
		return _extract_damage_amount(data["attack_result"] as Dictionary)
	return 0


func _find_available_slot_level(actor: Dictionary, minimum_level: int) -> int:
	var slots: Dictionary = actor.get("spell_slots", {}) as Dictionary
	if slots.is_empty():
		return -1
	var levels: Array[int] = []
	for key_var: Variant in slots.keys():
		var lvl: int = int(str(key_var))
		if lvl >= minimum_level:
			levels.append(lvl)
	levels.sort()
	for lvl: int in levels:
		var v: Variant = _get_slot_variant(slots, lvl)
		if _get_slot_remaining_from_variant(v) > 0:
			return lvl
	return -1


func _get_slot_variant(slots: Dictionary, level: int) -> Variant:
	for key_var: Variant in slots.keys():
		if int(str(key_var)) == level:
			return slots[key_var]
	return null


func _get_slot_remaining_from_variant(slot_variant: Variant) -> int:
	if typeof(slot_variant) == TYPE_DICTIONARY:
		var d: Dictionary = slot_variant as Dictionary
		return maxi(0, int(d.get("remaining", d.get("max", 0))))
	if typeof(slot_variant) == TYPE_INT or typeof(slot_variant) == TYPE_FLOAT:
		return maxi(0, int(slot_variant))
	if typeof(slot_variant) == TYPE_STRING:
		var parts: PackedStringArray = str(slot_variant).split("/")
		if parts.size() == 2:
			return maxi(0, int(parts[0]))
		return maxi(0, int(slot_variant))
	return 0


func _get_slot_max_from_variant(slot_variant: Variant) -> int:
	if typeof(slot_variant) == TYPE_DICTIONARY:
		var d: Dictionary = slot_variant as Dictionary
		return maxi(0, int(d.get("max", d.get("remaining", 0))))
	if typeof(slot_variant) == TYPE_INT or typeof(slot_variant) == TYPE_FLOAT:
		return maxi(0, int(slot_variant))
	if typeof(slot_variant) == TYPE_STRING:
		var parts: PackedStringArray = str(slot_variant).split("/")
		if parts.size() == 2:
			return maxi(0, int(parts[1]))
		return maxi(0, int(slot_variant))
	return 0


func _extract_grid(actor: Dictionary) -> Vector2i:
	if actor.has("grid_pos") and actor["grid_pos"] is Vector2i:
		return actor["grid_pos"] as Vector2i
	if actor.has("grid_x") and actor.has("grid_y"):
		return Vector2i(int(actor.get("grid_x", 0)), int(actor.get("grid_y", 0)))
	return INVALID_GRID


func _chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _is_enemy(a: Dictionary, b: Dictionary) -> bool:
	var a_faction: String = str(a.get("faction", "")).strip_edges().to_lower()
	var b_faction: String = str(b.get("faction", "")).strip_edges().to_lower()
	if a_faction.is_empty() or b_faction.is_empty():
		return true
	return a_faction != b_faction


func _find_actor_by_id(actor_id: String, actors: Array[Dictionary]) -> Dictionary:
	for actor: Dictionary in actors:
		if _actor_id(actor) == actor_id:
			return actor
	return {}


func _find_option(prompt: Dictionary, option_id: String) -> Dictionary:
	var key: String = option_id.strip_edges().to_lower()
	var options: Array = prompt.get("options", []) as Array
	for opt_var: Variant in options:
		if typeof(opt_var) != TYPE_DICTIONARY:
			continue
		var opt: Dictionary = opt_var as Dictionary
		if str(opt.get("id", "")).strip_edges().to_lower() == key:
			return opt.duplicate(true)
	return {}


func _get_first_option_id(prompt: Dictionary) -> String:
	var options: Array = prompt.get("options", []) as Array
	if options.is_empty():
		return ""
	if typeof(options[0]) != TYPE_DICTIONARY:
		return ""
	return str((options[0] as Dictionary).get("id", "")).strip_edges().to_lower()


func _actor_id(actor: Dictionary) -> String:
	return str(actor.get("instance_id", actor.get("id", ""))).strip_edges()


func _actor_name(actor: Dictionary) -> String:
	var fallback: String = _actor_id(actor)
	if fallback.is_empty():
		fallback = "单位"
	return str(actor.get("name", fallback))


func _extract_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw as Array:
		var clean: String = str(item).strip_edges().to_lower()
		if clean.is_empty():
			continue
		out.append(clean)
	return out


func _clone_dictionary_array(raw: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in raw:
		out.append(d.duplicate(true))
	return out


func _to_dictionary_array(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out
