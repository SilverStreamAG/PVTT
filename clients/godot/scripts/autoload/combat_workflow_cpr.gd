extends Node

const SPATIAL_RULES_SCRIPT: Script = preload("res://scripts/rules/spatial_rules_5r.gd")
const CLASS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/class_mechanics_5r.gd")
const INCAPACITATED_CONDITIONS: Array[String] = [
	"incapacitated",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
	"dead",
]
const COVER_VALUES: Array[String] = ["none", "half", "three_quarters", "total"]

signal workflow_completed(card: Dictionary)
signal concentration_check_resolved(result: Dictionary)

var _sneak_attack_used: Dictionary = {}
var _runtime_spell_slots: Dictionary = {}
var _confirm_dialog_enabled: bool = false


func set_confirm_dialog_enabled(enabled: bool) -> void:
	_confirm_dialog_enabled = enabled


func is_confirm_dialog_enabled() -> bool:
	return _confirm_dialog_enabled


func reset_turn_cpr_state(instance_id: String) -> void:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return
	_sneak_attack_used.erase(clean_id)


func has_used_sneak_attack(instance_id: String) -> bool:
	return bool(_sneak_attack_used.get(instance_id.strip_edges(), false))


func get_runtime_spell_slots(instance_id: String) -> Dictionary:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return {}
	return (_runtime_spell_slots.get(clean_id, {}) as Dictionary).duplicate(true)


func execute_attack_workflow(request: Dictionary) -> Dictionary:
	var attacker: Dictionary = (request.get("attacker", {}) as Dictionary).duplicate(true)
	var target: Dictionary = (request.get("target", {}) as Dictionary).duplicate(true)
	var attack: Dictionary = (request.get("attack", {}) as Dictionary).duplicate(true)
	var context: Dictionary = (request.get("context", {}) as Dictionary).duplicate(true)
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	# Keep runtime spell slots synchronized even when no rider consumes them.
	if attacker.has("spell_slots") and not attacker_id.is_empty():
		_get_spell_slots_for_actor(attacker)
	var card: Dictionary = {
		"ok": true,
		"reason": "",
		"attacker_id": attacker_id,
		"target_id": target_id,
		"stages": [],
		"riders": [],
		"mastery": [],
		"distance_ft": 0,
		"cover": "none",
		"attack_result": {},
		"damage_before_reaction": 0,
		"damage_after_reaction": 0,
		"final_damage": 0,
		"concentration_result": {},
		"workflow_bbcode": "",
	}

	var pre_target: Dictionary = _evaluate_pre_target(attacker, target, attack, context)
	_append_stage(card, "PRE_TARGET", pre_target)
	card["distance_ft"] = int(pre_target.get("distance_ft", 0))
	card["cover"] = str(pre_target.get("cover", "none"))
	if not bool(pre_target.get("ok", false)):
		card["ok"] = false
		card["reason"] = str(pre_target.get("reason", "pre_target_failed"))
		card["workflow_bbcode"] = _build_workflow_bbcode(card)
		_emit_workflow_log(card)
		workflow_completed.emit(card.duplicate(true))
		return card

	var pre_roll: Dictionary = _evaluate_pre_roll(context, pre_target)
	_append_stage(card, "PRE_ROLL", pre_roll)

	var attack_stage: Dictionary = _resolve_attack_stage(attacker, target, attack, context, pre_target, pre_roll)
	_append_stage(card, "ATTACK_ROLL", attack_stage)
	var attack_result: Dictionary = (attack_stage.get("attack_result", {}) as Dictionary).duplicate(true)
	card["attack_result"] = attack_result.duplicate(true)

	var rider_stage: Dictionary = _apply_on_hit_riders(attacker, target, attack, context, attack_result)
	_append_stage(card, "ON_HIT_RIDERS", rider_stage)
	card["riders"] = (rider_stage.get("riders", []) as Array).duplicate(true)
	card["mastery"] = (rider_stage.get("mastery", []) as Array).duplicate(true)
	attack_result = (rider_stage.get("attack_result", attack_result) as Dictionary).duplicate(true)
	card["attack_result"] = attack_result.duplicate(true)

	var damage_stage: Dictionary = _apply_damage_and_concentration(attacker, target, context, attack_result)
	_append_stage(card, "DAMAGE_APPLICATION", damage_stage)
	card["damage_before_reaction"] = int(damage_stage.get("damage_before_reaction", 0))
	card["damage_after_reaction"] = int(damage_stage.get("damage_after_reaction", 0))
	card["final_damage"] = int(damage_stage.get("damage_after_reaction", 0))
	card["concentration_result"] = (damage_stage.get("concentration_result", {}) as Dictionary).duplicate(true)

	card["workflow_bbcode"] = _build_workflow_bbcode(card)
	_append_stage(card, "WORKFLOW_CARD", { "bbcode": card["workflow_bbcode"] })
	_emit_workflow_log(card)
	workflow_completed.emit(card.duplicate(true))
	return card


func resolve_concentration_check(target: Dictionary, damage_taken: int, context: Dictionary = {}) -> Dictionary:
	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	if target_id.is_empty() or damage_taken <= 0:
		return {
			"triggered": false,
			"target_id": target_id,
			"damage_taken": damage_taken,
		}
	var enriched_target: Dictionary = _enrich_actor_for_runtime(target.duplicate(true))
	if not _is_actor_concentrating(target_id, enriched_target):
		return {
			"triggered": false,
			"target_id": target_id,
			"damage_taken": damage_taken,
		}

	var dc: int = maxi(10, int(floor(float(damage_taken) / 2.0)))
	var war_caster: bool = _has_feat(enriched_target, "war_caster")
	var rules: Node = _rules()
	var save_result: Dictionary = {}
	if rules != null:
		save_result = rules.call("roll_saving_throw", enriched_target, "con", dc, {
			"advantage": war_caster,
			"target_id": target_id,
			"target_grid": _extract_grid(enriched_target, null),
			"target_faction": str(enriched_target.get("faction", "")).strip_edges().to_lower(),
		}) as Dictionary
	var saved: bool = bool(save_result.get("saved", false))
	var cleared: bool = false
	if not saved:
		var effects: Node = _effects()
		if effects != null:
			effects.call("clear_concentration", target_id)
		var bus: Node = _action_bus()
		if bus != null:
			bus.call("remove_condition", target_id, "concentrating")
		cleared = true

	var result: Dictionary = {
		"triggered": true,
		"target_id": target_id,
		"damage_taken": damage_taken,
		"dc": dc,
		"war_caster": war_caster,
		"save_result": save_result.duplicate(true),
		"saved": saved,
		"cleared_concentration": cleared,
	}
	var bus_for_log: Node = _action_bus()
	if bus_for_log != null:
		var target_name: String = str(enriched_target.get("name", target_id))
		var summary: String = ""
		if saved:
			summary = "[color=#58D68D][专注检定] %s 体质豁免成功（DC %d），维持专注。[/color]" % [target_name, dc]
		else:
			summary = "[color=#E74C3C][专注检定] %s 体质豁免失败（DC %d），专注中断。[/color]" % [target_name, dc]
		bus_for_log.call("dispatch", {
			"type": "EMIT_COMBAT_LOG",
			"bbcode": summary,
		})
	concentration_check_resolved.emit(result.duplicate(true))
	return result


func export_state() -> Dictionary:
	return {
		"sneak_attack_used": _sneak_attack_used.duplicate(true),
		"runtime_spell_slots": _runtime_spell_slots.duplicate(true),
		"confirm_dialog_enabled": _confirm_dialog_enabled,
	}


func import_state(state: Dictionary) -> void:
	_sneak_attack_used = (state.get("sneak_attack_used", {}) as Dictionary).duplicate(true)
	_runtime_spell_slots = (state.get("runtime_spell_slots", {}) as Dictionary).duplicate(true)
	_confirm_dialog_enabled = bool(state.get("confirm_dialog_enabled", _confirm_dialog_enabled))


func _evaluate_pre_target(attacker: Dictionary, target: Dictionary, attack: Dictionary, context: Dictionary) -> Dictionary:
	var attacker_grid: Vector2i = _extract_grid(attacker, context.get("attacker_grid", null))
	var target_grid: Vector2i = _extract_grid(target, context.get("target_grid", null))
	var attacker_size: int = _extract_size_tiles(attacker)
	var target_size: int = _extract_size_tiles(target)
	var distance_ft: int = int(attack.get("range_ft", 5))
	if attacker_grid != Vector2i(-9999, -9999) and target_grid != Vector2i(-9999, -9999):
		distance_ft = int(SPATIAL_RULES_SCRIPT.call(
			"get_distance_ft_between_footprints",
			attacker_grid,
			attacker_size,
			target_grid,
			target_size
		))

	var cover: String = "none"
	var obstacle_cells: Dictionary = (context.get("obstacle_cells", {}) as Dictionary).duplicate(true)
	var creature_cells: Dictionary = (context.get("creature_cells", {}) as Dictionary).duplicate(true)
	if attacker_grid != Vector2i(-9999, -9999) and target_grid != Vector2i(-9999, -9999) and (not obstacle_cells.is_empty() or not creature_cells.is_empty()):
		cover = str(SPATIAL_RULES_SCRIPT.call(
			"compute_auto_cover",
			attacker_grid,
			target_grid,
			obstacle_cells,
			creature_cells
		)).strip_edges().to_lower()
	if not COVER_VALUES.has(cover):
		cover = "none"

	if cover == "total":
		return {
			"ok": false,
			"reason": "total_cover",
			"distance_ft": distance_ft,
			"cover": cover,
			"adv_sources": [],
			"disadv_sources": [],
		}

	var is_ranged: bool = _is_ranged_attack(attack)
	var reach_ft: int = int(attack.get("reach_ft", attack.get("range_ft", 5)))
	var normal_range_ft: int = int(attack.get("normal_range_ft", attack.get("range_ft", reach_ft)))
	var long_range_ft: int = int(attack.get("long_range_ft", attack.get("max_range_ft", normal_range_ft)))
	var disadv_sources: Array[String] = []

	if not is_ranged:
		reach_ft = maxi(5, reach_ft)
		if distance_ft > reach_ft:
			return {
				"ok": false,
				"reason": "out_of_range",
				"distance_ft": distance_ft,
				"cover": cover,
				"adv_sources": [],
				"disadv_sources": [],
			}
	else:
		if long_range_ft <= 0:
			long_range_ft = normal_range_ft
		if distance_ft > long_range_ft:
			return {
				"ok": false,
				"reason": "out_of_range",
				"distance_ft": distance_ft,
				"cover": cover,
				"adv_sources": [],
				"disadv_sources": [],
			}
		if distance_ft > normal_range_ft and not _has_feat(attacker, "sharpshooter"):
			disadv_sources.append("超常射程劣势")
		if distance_ft <= 5 and not _has_feat(attacker, "crossbow_expert"):
			var all_actors: Array[Dictionary] = _to_dictionary_array(context.get("all_actors", []) as Array)
			if _has_adjacent_hostile(attacker, all_actors):
				disadv_sources.append("近身远程劣势")

	return {
		"ok": true,
		"reason": "",
		"distance_ft": distance_ft,
		"cover": cover,
		"attacker_grid": attacker_grid,
		"target_grid": target_grid,
		"adv_sources": [],
		"disadv_sources": disadv_sources,
	}


func _evaluate_pre_roll(context: Dictionary, pre_target: Dictionary) -> Dictionary:
	var adv_sources: Array[String] = _extract_string_array(pre_target.get("adv_sources", []))
	var disadv_sources: Array[String] = _extract_string_array(pre_target.get("disadv_sources", []))
	var override_mode: String = str(context.get("roll_mode_override", "normal")).strip_edges().to_lower()
	if override_mode == "advantage":
		adv_sources.append("手动优势")
	elif override_mode == "disadvantage":
		disadv_sources.append("手动劣势")

	var roll_mode: String = "normal"
	if not adv_sources.is_empty() and disadv_sources.is_empty():
		roll_mode = "advantage"
	elif adv_sources.is_empty() and not disadv_sources.is_empty():
		roll_mode = "disadvantage"

	var bonus_dice: String = str(context.get("bonus_dice", "")).strip_edges().to_lower()
	if bonus_dice.begins_with("+"):
		bonus_dice = bonus_dice.substr(1)
	return {
		"roll_mode": roll_mode,
		"override_mode": override_mode,
		"adv_sources": adv_sources,
		"disadv_sources": disadv_sources,
		"bonus_dice": bonus_dice,
	}


func _resolve_attack_stage(
	attacker: Dictionary,
	target: Dictionary,
	attack: Dictionary,
	context: Dictionary,
	pre_target: Dictionary,
	pre_roll: Dictionary
) -> Dictionary:
	var rules: Node = _rules()
	if rules == null:
		return {
			"attack_result": {},
			"reaction_result": {},
			"ok": false,
		}

	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	var options: Dictionary = {
		"attacker_id": attacker_id,
		"target_id": target_id,
		"manual_mode": str(pre_roll.get("roll_mode", "normal")),
		"cover": str(pre_target.get("cover", "none")),
		"distance_ft": int(pre_target.get("distance_ft", 0)),
		"attacker_grid": pre_target.get("attacker_grid", Vector2i(-9999, -9999)),
		"target_grid": pre_target.get("target_grid", Vector2i(-9999, -9999)),
	}
	var bonus_dice: String = str(pre_roll.get("bonus_dice", "")).strip_edges().to_lower()
	if not bonus_dice.is_empty():
		_attach_bonus_dice_effect(attacker_id, bonus_dice)

	var attack_result: Dictionary = rules.call("resolve_attack", attacker, target, attack, options) as Dictionary
	var reaction_result: Dictionary = {}
	if bool(context.get("enable_reactions", false)):
		var reaction_manager: Node = _reactions()
		if reaction_manager != null:
			reaction_result = reaction_manager.call(
				"evaluate_attack_hit_reactions",
				attack_result.duplicate(true),
				attacker,
				target,
				context
			) as Dictionary
			if reaction_result.has("attack_result"):
				attack_result = (reaction_result.get("attack_result", {}) as Dictionary).duplicate(true)

	return {
		"ok": true,
		"attack_result": attack_result,
		"reaction_result": reaction_result,
	}


func _apply_on_hit_riders(
	attacker: Dictionary,
	target: Dictionary,
	attack: Dictionary,
	context: Dictionary,
	attack_result: Dictionary
) -> Dictionary:
	var out_attack: Dictionary = attack_result.duplicate(true)
	var riders: Array[Dictionary] = []
	var mastery: Array[String] = _collect_mastery_summary(out_attack)
	if not bool(out_attack.get("hit", false)):
		return {
			"attack_result": out_attack,
			"riders": riders,
			"mastery": mastery,
		}

	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	var base_damage_type: String = str(out_attack.get("damage_type", attack.get("damage_type", "slashing"))).strip_edges().to_lower()
	var rider_total: int = 0

	var sneak_try: Dictionary = _try_apply_sneak_attack(attacker, target, attack, context, out_attack, base_damage_type)
	if bool(sneak_try.get("applied", false)):
		rider_total += int(sneak_try.get("final_damage", 0))
		riders.append((sneak_try.get("rider", {}) as Dictionary).duplicate(true))

	var smite_try: Dictionary = _try_apply_divine_smite(attacker, target, attack, context, out_attack)
	if bool(smite_try.get("applied", false)):
		rider_total += int(smite_try.get("final_damage", 0))
		riders.append((smite_try.get("rider", {}) as Dictionary).duplicate(true))

	out_attack["rider_damage"] = rider_total
	out_attack["final_damage"] = int(out_attack.get("final_damage", 0)) + rider_total
	out_attack["total_damage"] = int(out_attack.get("total_damage", 0)) + rider_total
	out_attack["target_id"] = target_id

	return {
		"attack_result": out_attack,
		"riders": riders,
		"mastery": mastery,
	}


func _apply_damage_and_concentration(
	attacker: Dictionary,
	target: Dictionary,
	context: Dictionary,
	attack_result: Dictionary
) -> Dictionary:
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	var apply_damage: bool = bool(context.get("apply_damage", true))
	var enable_reactions: bool = bool(context.get("enable_reactions", false))
	var damage_before_reaction: int = maxi(0, int(attack_result.get("final_damage", 0)))
	var damage_after_reaction: int = damage_before_reaction
	var damage_reaction_result: Dictionary = {}

	if enable_reactions and bool(attack_result.get("hit", false)) and damage_before_reaction > 0:
		var reaction_manager: Node = _reactions()
		if reaction_manager != null:
			var allies: Array[Dictionary] = _collect_target_allies(target, context)
			damage_reaction_result = reaction_manager.call(
				"evaluate_damage_reactions",
				{
					"damage": damage_before_reaction,
					"damage_type": str(attack_result.get("damage_type", "")),
					"attack_result": attack_result.duplicate(true),
				},
				attacker,
				target,
				allies,
				context
			) as Dictionary
			if damage_reaction_result.has("damage_after_reaction"):
				damage_after_reaction = maxi(0, int(damage_reaction_result.get("damage_after_reaction", damage_before_reaction)))
			var retaliation: Dictionary = damage_reaction_result.get("retaliation_damage", {}) as Dictionary
			if not retaliation.is_empty() and not attacker_id.is_empty():
				var retaliation_damage: int = maxi(0, int(retaliation.get("final_damage", retaliation.get("damage", 0))))
				if retaliation_damage > 0:
					var bus_for_retaliation: Node = _action_bus()
					if bus_for_retaliation != null:
						bus_for_retaliation.call("dispatch", {
							"type": "CHANGE_HP",
							"instance_id": attacker_id,
							"delta": -retaliation_damage,
							"skip_undo": true,
							"check_concentration": true,
							"concentration_context": context.duplicate(true),
						})

	var hp_applied: bool = false
	if apply_damage and damage_after_reaction > 0 and not target_id.is_empty():
		var bus: Node = _action_bus()
		if bus != null:
			hp_applied = bool(bus.call("dispatch", {
				"type": "CHANGE_HP",
				"instance_id": target_id,
				"delta": -damage_after_reaction,
				"skip_undo": true,
			}))

	var concentration_result: Dictionary = {}
	if apply_damage and damage_after_reaction > 0 and hp_applied:
		concentration_result = resolve_concentration_check(target, damage_after_reaction, context)

	return {
		"damage_before_reaction": damage_before_reaction,
		"damage_after_reaction": damage_after_reaction,
		"damage_reaction_result": damage_reaction_result,
		"hp_applied": hp_applied,
		"concentration_result": concentration_result,
	}


func _try_apply_sneak_attack(
	attacker: Dictionary,
	target: Dictionary,
	attack: Dictionary,
	context: Dictionary,
	attack_result: Dictionary,
	damage_type: String
) -> Dictionary:
	if not bool(context.get("auto_sneak_attack", true)):
		return { "applied": false }
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	if attacker_id.is_empty():
		return { "applied": false }
	if has_used_sneak_attack(attacker_id):
		return { "applied": false, "reason": "already_used" }
	if not _is_rogue(attacker):
		return { "applied": false, "reason": "not_rogue" }
	if not _is_finesse_or_ranged_attack(attack):
		return { "applied": false, "reason": "weapon_not_qualified" }
	var has_advantage: bool = str(attack_result.get("roll_mode", "normal")) == "advantage"
	var has_disadvantage: bool = str(attack_result.get("roll_mode", "normal")) == "disadvantage"
	var ally_near_target: bool = _has_adjacent_ally_to_target(attacker, target, context)
	if not has_advantage and (has_disadvantage or (not ally_near_target)):
		return { "applied": false, "reason": "trigger_not_met" }

	var rogue_level: int = _get_rogue_level(attacker)
	if rogue_level <= 0:
		return { "applied": false, "reason": "rogue_level_zero" }
	var dice_count: int = maxi(1, int(ceili(float(rogue_level) / 2.0)))
	if bool(attack_result.get("is_crit", false)):
		dice_count *= 2
	var formula: String = "%dd6" % dice_count
	var raw_damage: int = _roll_formula(formula, str(attacker.get("name", "攻击者")), "偷袭")
	var final_damage: int = _apply_damage_modifiers_to_target(raw_damage, damage_type, target)
	_sneak_attack_used[attacker_id] = true
	return {
		"applied": true,
		"final_damage": final_damage,
		"rider": {
			"type": "sneak_attack",
			"name": "偷袭",
			"formula": formula,
			"raw_damage": raw_damage,
			"final_damage": final_damage,
			"damage_type": damage_type,
		},
	}


func _try_apply_divine_smite(
	attacker: Dictionary,
	target: Dictionary,
	attack: Dictionary,
	context: Dictionary,
	attack_result: Dictionary
) -> Dictionary:
	var slot_level: int = int(context.get("smite_slot_level", 0))
	if slot_level < 1:
		return { "applied": false }
	if not _is_melee_attack(attack):
		return { "applied": false, "reason": "not_melee" }
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	if attacker_id.is_empty():
		return { "applied": false, "reason": "missing_attacker_id" }
	if not _has_spell_slot(attacker, slot_level):
		return { "applied": false, "reason": "slot_unavailable" }
	var rules: Node = _rules()
	var base_formula: String = ""
	if rules != null and rules.has_method("compute_divine_smite_formula"):
		base_formula = str(rules.call("compute_divine_smite_formula", slot_level, target))
	else:
		base_formula = str(CLASS_MECHANICS_SCRIPT.call("compute_divine_smite_formula", slot_level, target))
	var formula: String = base_formula
	if bool(attack_result.get("is_crit", false)) and rules != null:
		formula = str(rules.call("double_dice_formula", base_formula))
	var raw_damage: int = _roll_formula(formula, str(attacker.get("name", "攻击者")), "至圣斩")
	var final_damage: int = _apply_damage_modifiers_to_target(raw_damage, "radiant", target)
	_consume_spell_slot(attacker, slot_level)
	return {
		"applied": true,
		"final_damage": final_damage,
		"rider": {
			"type": "divine_smite",
			"name": "至圣斩",
			"slot_level": slot_level,
			"formula": formula,
			"base_formula": base_formula,
			"raw_damage": raw_damage,
			"final_damage": final_damage,
			"damage_type": "radiant",
		},
	}


func _collect_mastery_summary(attack_result: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var mastery_triggered: String = str(attack_result.get("mastery_triggered", "")).strip_edges().to_lower()
	if not mastery_triggered.is_empty() and not out.has(mastery_triggered):
		out.append(mastery_triggered)
	var mastery_name: String = str(attack_result.get("mastery", "")).strip_edges().to_lower()
	if not mastery_name.is_empty() and not out.has(mastery_name):
		out.append(mastery_name)
	return out


func _emit_workflow_log(card: Dictionary) -> void:
	var bus: Node = _action_bus()
	if bus == null:
		return
	var bbcode: String = str(card.get("workflow_bbcode", "")).strip_edges()
	if bbcode.is_empty():
		return
	bus.call("dispatch", {
		"type": "EMIT_COMBAT_LOG",
		"bbcode": bbcode,
	})


func _build_workflow_bbcode(card: Dictionary) -> String:
	var attack_result: Dictionary = card.get("attack_result", {}) as Dictionary
	var attacker_name: String = _resolve_actor_name(card.get("attacker_id", ""), attack_result.get("attacker_name", "攻击者"))
	var target_name: String = _resolve_actor_name(card.get("target_id", ""), attack_result.get("target_name", "目标"))
	var distance_ft: int = int(card.get("distance_ft", 0))
	var cover: String = str(card.get("cover", "none"))
	var hit: bool = bool(attack_result.get("hit", false))
	var attack_breakdown: String = str((attack_result.get("attack_roll", {}) as Dictionary).get("breakdown", ""))
	var target_ac: int = int(attack_result.get("target_ac", 10))
	var total_damage: int = int(card.get("damage_after_reaction", attack_result.get("final_damage", 0)))
	var riders: Array = card.get("riders", []) as Array
	var rider_labels: PackedStringArray = PackedStringArray()
	for rider_var: Variant in riders:
		if typeof(rider_var) != TYPE_DICTIONARY:
			continue
		var rider: Dictionary = rider_var as Dictionary
		rider_labels.append("%s:%d" % [
			str(rider.get("name", "追加")),
			int(rider.get("final_damage", 0))
		])
	var mastery: Array = card.get("mastery", []) as Array
	var mastery_text: String = ""
	if not mastery.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for item_var: Variant in mastery:
			var item: String = str(item_var).strip_edges().to_lower()
			if not item.is_empty():
				parts.append(item)
		mastery_text = ", ".join(parts)
	var conc: Dictionary = card.get("concentration_result", {}) as Dictionary
	var conc_text: String = "无"
	if bool(conc.get("triggered", false)):
		conc_text = "成功" if bool(conc.get("saved", false)) else "失败(中断)"
	var result_text: String = "命中" if hit else "失手"
	if not bool(card.get("ok", true)):
		result_text = "中止(%s)" % str(card.get("reason", ""))
	return "[color=#7FB3D5][CPR战报][/color] %s -> %s | 距离 %dft / 掩护 %s | 命中检定 %s vs AC %d => %s | 追加特效 %s | 精通 %s | 最终伤害 %d | 专注检定 %s" % [
		attacker_name,
		target_name,
		distance_ft,
		cover,
		attack_breakdown,
		target_ac,
		result_text,
		", ".join(rider_labels) if not rider_labels.is_empty() else "无",
		mastery_text if not mastery_text.is_empty() else "无",
		total_damage,
		conc_text,
	]


func _append_stage(card: Dictionary, stage_name: String, payload: Dictionary) -> void:
	var stages: Array = card.get("stages", []) as Array
	stages.append({
		"stage": stage_name,
		"payload": payload.duplicate(true),
	})
	card["stages"] = stages


func _collect_target_allies(target: Dictionary, context: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var target_id: String = str(target.get("instance_id", "")).strip_edges()
	var target_faction: String = str(target.get("faction", "")).strip_edges().to_lower()
	var actors: Array[Dictionary] = _to_dictionary_array(context.get("all_actors", []) as Array)
	for actor: Dictionary in actors:
		var actor_id: String = str(actor.get("instance_id", "")).strip_edges()
		if actor_id.is_empty() or actor_id == target_id:
			continue
		if str(actor.get("faction", "")).strip_edges().to_lower() != target_faction:
			continue
		out.append(actor.duplicate(true))
	return out


func _attach_bonus_dice_effect(attacker_id: String, bonus_dice: String) -> void:
	var clean_id: String = attacker_id.strip_edges()
	var formula: String = bonus_dice.strip_edges().to_lower()
	if clean_id.is_empty() or formula.is_empty():
		return
	var effects: Node = _effects()
	if effects == null:
		return
	effects.call("add_effect", clean_id, {
		"name": "CPR Bonus Dice",
		"source_id": clean_id,
		"target_id": clean_id,
		"duration_type": "until_consumed",
		"owner_turn_id": clean_id,
		"modifiers": {
			"attack_bonus_dice": formula,
			"consume_on_attack": true,
			"stack_key": "cpr_bonus_%s" % clean_id,
		},
	})


func _apply_damage_modifiers_to_target(raw_damage: int, damage_type: String, target: Dictionary) -> int:
	var rules: Node = _rules()
	if rules == null:
		return maxi(0, raw_damage)
	var target_copy: Dictionary = _enrich_actor_for_runtime(target.duplicate(true))
	var res: Dictionary = rules.call(
		"apply_damage_modifiers",
		maxi(0, raw_damage),
		damage_type,
		_extract_string_array(target_copy.get("damage_resistances", [])),
		_extract_string_array(target_copy.get("damage_immunities", [])),
		_extract_string_array(target_copy.get("damage_vulnerabilities", [])),
		_extract_string_array(target_copy.get("conditions", []))
	) as Dictionary
	return maxi(0, int(res.get("final_damage", raw_damage)))


func _is_actor_concentrating(target_id: String, target: Dictionary) -> bool:
	var conds: Array[String] = _extract_string_array(target.get("conditions", []))
	if conds.has("concentrating"):
		return true
	var effects: Node = _effects()
	if effects != null:
		var names: Array = effects.call("get_concentration_effect_names", target_id) as Array
		if not names.is_empty():
			return true
	var spell_engine: Node = _spell_engine()
	if spell_engine != null:
		var zones: Array = spell_engine.call("get_persistent_zones") as Array
		for zone_var: Variant in zones:
			if typeof(zone_var) != TYPE_DICTIONARY:
				continue
			var zone: Dictionary = zone_var as Dictionary
			if bool(zone.get("concentration", false)) and str(zone.get("source_id", "")).strip_edges() == target_id:
				return true
		var auras: Array = spell_engine.call("get_registered_auras") as Array
		for aura_var: Variant in auras:
			if typeof(aura_var) != TYPE_DICTIONARY:
				continue
			var aura: Dictionary = aura_var as Dictionary
			if bool(aura.get("concentration", false)) and str(aura.get("source_id", "")).strip_edges() == target_id:
				return true
	return false


func _consume_spell_slot(attacker: Dictionary, slot_level: int) -> bool:
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	if attacker_id.is_empty() or slot_level <= 0:
		return false
	var slots: Dictionary = _get_spell_slots_for_actor(attacker)
	var key: String = str(slot_level)
	if not slots.has(key):
		return false
	var entry: Dictionary = (slots.get(key, {}) as Dictionary).duplicate(true)
	var remaining: int = maxi(0, int(entry.get("remaining", 0)))
	if remaining <= 0:
		return false
	entry["remaining"] = remaining - 1
	slots[key] = entry
	_runtime_spell_slots[attacker_id] = slots.duplicate(true)
	attacker["spell_slots"] = slots.duplicate(true)
	return true


func _has_spell_slot(attacker: Dictionary, slot_level: int) -> bool:
	if slot_level <= 0:
		return false
	var slots: Dictionary = _get_spell_slots_for_actor(attacker)
	var key: String = str(slot_level)
	if not slots.has(key):
		return false
	var entry: Dictionary = slots.get(key, {}) as Dictionary
	return int(entry.get("remaining", 0)) > 0


func _get_spell_slots_for_actor(attacker: Dictionary) -> Dictionary:
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	if attacker_id.is_empty():
		return _normalize_spell_slots(attacker.get("spell_slots", {}))
	if _runtime_spell_slots.has(attacker_id):
		return (_runtime_spell_slots[attacker_id] as Dictionary).duplicate(true)
	var normalized: Dictionary = _normalize_spell_slots(attacker.get("spell_slots", {}))
	_runtime_spell_slots[attacker_id] = normalized.duplicate(true)
	return normalized


func _normalize_spell_slots(raw_slots: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw_slots) != TYPE_DICTIONARY:
		return out
	var slots: Dictionary = raw_slots as Dictionary
	for key_var: Variant in slots.keys():
		var level: int = int(str(key_var))
		if level <= 0:
			continue
		var raw_entry: Variant = slots[key_var]
		var max_value: int = 0
		var remaining_value: int = 0
		if typeof(raw_entry) == TYPE_DICTIONARY:
			var entry_dict: Dictionary = raw_entry as Dictionary
			max_value = maxi(0, int(entry_dict.get("max", entry_dict.get("remaining", 0))))
			remaining_value = clampi(int(entry_dict.get("remaining", max_value)), 0, max_value)
		elif typeof(raw_entry) == TYPE_INT or typeof(raw_entry) == TYPE_FLOAT:
			max_value = maxi(0, int(raw_entry))
			remaining_value = max_value
		out[str(level)] = {
			"max": max_value,
			"remaining": remaining_value,
		}
	return out


func _has_adjacent_hostile(attacker: Dictionary, actors: Array[Dictionary]) -> bool:
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	var attacker_faction: String = str(attacker.get("faction", "")).strip_edges().to_lower()
	for actor: Dictionary in actors:
		var actor_id: String = str(actor.get("instance_id", "")).strip_edges()
		if actor_id.is_empty() or actor_id == attacker_id:
			continue
		if _is_actor_incapacitated(actor):
			continue
		var faction: String = str(actor.get("faction", "")).strip_edges().to_lower()
		if not attacker_faction.is_empty() and faction == attacker_faction:
			continue
		if _distance_ft_between(attacker, actor) <= 5:
			return true
	return false


func _has_adjacent_ally_to_target(attacker: Dictionary, target: Dictionary, context: Dictionary) -> bool:
	var attacker_id: String = str(attacker.get("instance_id", "")).strip_edges()
	var attacker_faction: String = str(attacker.get("faction", "")).strip_edges().to_lower()
	var actors: Array[Dictionary] = _to_dictionary_array(context.get("all_actors", []) as Array)
	for actor: Dictionary in actors:
		var actor_id: String = str(actor.get("instance_id", "")).strip_edges()
		if actor_id.is_empty() or actor_id == attacker_id:
			continue
		if _is_actor_incapacitated(actor):
			continue
		var faction: String = str(actor.get("faction", "")).strip_edges().to_lower()
		if faction != attacker_faction:
			continue
		if _distance_ft_between(actor, target) <= 5:
			return true
	return false


func _is_actor_incapacitated(actor: Dictionary) -> bool:
	if int(actor.get("hp", actor.get("hp_current", 1))) <= 0:
		return true
	var conds: Array[String] = _extract_string_array(actor.get("conditions", []))
	for cond: String in conds:
		if INCAPACITATED_CONDITIONS.has(cond):
			return true
	return false


func _distance_ft_between(a: Dictionary, b: Dictionary) -> int:
	var a_grid: Vector2i = _extract_grid(a, null)
	var b_grid: Vector2i = _extract_grid(b, null)
	if a_grid == Vector2i(-9999, -9999) or b_grid == Vector2i(-9999, -9999):
		return 9999
	var a_size: int = _extract_size_tiles(a)
	var b_size: int = _extract_size_tiles(b)
	return int(SPATIAL_RULES_SCRIPT.call("get_distance_ft_between_footprints", a_grid, a_size, b_grid, b_size))


func _extract_grid(actor: Dictionary, fallback: Variant) -> Vector2i:
	if fallback is Vector2i:
		return fallback as Vector2i
	if actor.has("grid_pos") and actor["grid_pos"] is Vector2i:
		return actor["grid_pos"] as Vector2i
	if actor.has("grid_x") and actor.has("grid_y"):
		return Vector2i(int(actor.get("grid_x", 0)), int(actor.get("grid_y", 0)))
	return Vector2i(-9999, -9999)


func _extract_size_tiles(actor: Dictionary) -> int:
	if actor.has("size_tiles"):
		return maxi(1, int(actor.get("size_tiles", 1)))
	if actor.has("size"):
		return int(SPATIAL_RULES_SCRIPT.call("get_size_tiles", str(actor.get("size", "medium"))))
	return 1


func _is_ranged_attack(attack: Dictionary) -> bool:
	if bool(attack.get("is_ranged", false)):
		return true
	if int(attack.get("normal_range_ft", 0)) > 0:
		return true
	if int(attack.get("long_range_ft", 0)) > 0:
		return true
	var traits: Array[String] = _extract_string_array(attack.get("traits", []))
	return traits.has("ranged")


func _is_melee_attack(attack: Dictionary) -> bool:
	if bool(attack.get("is_melee", false)):
		return true
	if _is_ranged_attack(attack):
		return false
	return true


func _is_finesse_or_ranged_attack(attack: Dictionary) -> bool:
	if _is_ranged_attack(attack):
		return true
	if bool(attack.get("finesse", false)):
		return true
	var traits: Array[String] = _extract_string_array(attack.get("traits", []))
	return traits.has("finesse")


func _is_rogue(attacker: Dictionary) -> bool:
	var class_key: String = str(attacker.get("class", attacker.get("char_class", ""))).strip_edges().to_lower()
	if class_key == "rogue" or class_key == "游荡者":
		return true
	return int(attacker.get("rogue_level", 0)) >= 1


func _get_rogue_level(attacker: Dictionary) -> int:
	var explicit_level: int = int(attacker.get("rogue_level", 0))
	if explicit_level > 0:
		return explicit_level
	if _is_rogue(attacker):
		return maxi(1, int(attacker.get("level", 1)))
	return 0


func _has_feat(actor: Dictionary, feat_id: String) -> bool:
	var clean_id: String = feat_id.strip_edges().to_lower()
	var feats: Array[String] = _extract_string_array(actor.get("feats", []))
	return feats.has(clean_id)


func _roll_formula(formula: String, roller: String, label: String) -> int:
	var dice: Node = _dice()
	if dice == null:
		return 0
	var res: Dictionary = dice.call("roll", formula, "normal", roller, label) as Dictionary
	return maxi(0, int(res.get("total", 0)))


func _enrich_actor_for_runtime(actor: Dictionary) -> Dictionary:
	var out: Dictionary = actor.duplicate(true)
	var actor_id: String = str(out.get("instance_id", "")).strip_edges()
	var token: Node = _find_token(actor_id)
	if token != null:
		var token_data: Dictionary = token.call("to_token_data") as Dictionary if token.has_method("to_token_data") else {}
		for key_var: Variant in token_data.keys():
			var key: String = str(key_var)
			if not out.has(key):
				out[key] = token_data[key_var]
		if not out.has("name"):
			out["name"] = str(token.get("token_name"))
		if not out.has("faction"):
			out["faction"] = str(token.get("faction"))
		if not out.has("conditions"):
			var tok_conds: Variant = token.get("conditions")
			out["conditions"] = (tok_conds as Array).duplicate() if tok_conds is Array else []
		if not out.has("exhaustion_level"):
			out["exhaustion_level"] = int(token.get("exhaustion_level"))
		if not out.has("hp"):
			out["hp"] = int(token.get("hp"))
	if actor_id.is_empty():
		return out
	if not out.has("feats") or not out.has("abilities") or not out.has("spell_slots"):
		var char_ref: String = str(out.get("character_ref", ""))
		if char_ref.is_empty() and token != null:
			char_ref = str(token.get("character_ref"))
		if not char_ref.is_empty():
			var path: String = "res://data/characters/%s.json" % char_ref
			if FileAccess.file_exists(path):
				var char_data: CharacterData = CharacterData.load_from_file(path)
				if char_data != null:
					if not out.has("feats"):
						out["feats"] = char_data.feats.duplicate()
					if not out.has("abilities"):
						out["abilities"] = char_data.abilities.duplicate(true)
					if not out.has("spell_slots"):
						out["spell_slots"] = char_data.spell_slots.duplicate(true)
					if not out.has("class"):
						out["class"] = char_data.char_class
					if not out.has("level"):
						out["level"] = char_data.level
					if not out.has("proficiency_bonus"):
						out["proficiency_bonus"] = char_data.proficiency_bonus
	return out


func _resolve_actor_name(actor_id: Variant, fallback: Variant) -> String:
	var id_str: String = str(actor_id).strip_edges()
	var token: Node = _find_token(id_str)
	if token != null:
		return str(token.get("token_name"))
	var fallback_text: String = str(fallback).strip_edges()
	if fallback_text.is_empty():
		return id_str if not id_str.is_empty() else "单位"
	return fallback_text


func _find_token(instance_id: String) -> Node:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return null
	var action_bus: Node = _action_bus()
	if action_bus != null:
		var bound_map: Node = action_bus.get("_bound_battle_map") as Node
		if bound_map != null and bound_map.has_method("get_token"):
			return bound_map.call("get_token", clean_id) as Node
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var main_node: Node = tree.root.get_node_or_null("Main")
	if main_node != null:
		var battle_map: Node = main_node.get_node_or_null("BattleMap")
		if battle_map != null and battle_map.has_method("get_token"):
			return battle_map.call("get_token", clean_id) as Node
	return null


func _to_dictionary_array(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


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


func _action_bus() -> Node:
	return get_node_or_null("/root/ActionBus")


func _rules() -> Node:
	return get_node_or_null("/root/Rules5r")


func _effects() -> Node:
	return get_node_or_null("/root/EffectManager")


func _reactions() -> Node:
	return get_node_or_null("/root/ReactionManager")


func _spell_engine() -> Node:
	return get_node_or_null("/root/SpellEngine5r")


func _dice() -> Node:
	return get_node_or_null("/root/DiceEngine")
