extends Node

const CLASS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/class_mechanics_5r.gd")
const INCAPACITATED_CONDITIONS: Array[String] = [
	"incapacitated",
	"paralyzed",
	"petrified",
	"stunned",
	"unconscious",
	"dead",
]
const FEET_PER_TILE: int = 5
const PERSISTENT_ZONE_SPELL_IDS: Array[String] = [
	"wall_of_fire",
	"moonbeam",
	"spike_growth",
	"web",
	"silence",
	"darkness",
]

var _slot_spent_this_turn: Dictionary = {}
var _persistent_zones: Array[Dictionary] = []
var _auras: Array[Dictionary] = []
var _aura_source_state: Dictionary = {}
var _zone_counter: int = 0
var _aura_counter: int = 0
var _dice_term_regex: RegEx = RegEx.new()


func _ready() -> void:
	_dice_term_regex.compile("(\\d*)d(\\d+)")


func reset_turn_spell_state(instance_id: String) -> void:
	var caster_id: String = instance_id.strip_edges()
	if caster_id.is_empty():
		return
	_slot_spent_this_turn.erase(caster_id)


func has_spent_spell_slot_this_turn(instance_id: String) -> bool:
	var caster_id: String = instance_id.strip_edges()
	if caster_id.is_empty():
		return false
	return bool(_slot_spent_this_turn.get(caster_id, false))


func can_cast_spell(
	caster: Dictionary,
	spell: Dictionary,
	slot_level: int = -1,
	context: Dictionary = {}
) -> Dictionary:
	var caster_id: String = _extract_caster_id(caster)
	var spell_level: int = maxi(0, int(spell.get("level", 0)))
	var effective_slot_level: int = spell_level if slot_level < 0 else slot_level
	var free_cast: bool = bool(context.get("free_cast", false))
	var ritual: bool = bool(context.get("ritual", false))
	var consumes_slot: bool = spell_level > 0 and not free_cast and not ritual

	if _is_caster_incapacitated(caster):
		return {
			"ok": false,
			"reason": "caster_incapacitated",
			"effective_slot_level": effective_slot_level,
			"consumes_slot": false,
		}

	var ignore_silence: bool = bool(context.get("ignore_silence", false))
	var subtle_spell: bool = bool(context.get("subtle_spell", false))
	var spell_requires_verbal: bool = _spell_has_verbal_component(spell)
	if spell_requires_verbal and not ignore_silence and not subtle_spell:
		if _is_caster_silenced(caster) or _is_caster_in_silence_zone(caster, context):
			return {
				"ok": false,
				"reason": "caster_silenced",
				"effective_slot_level": effective_slot_level,
				"consumes_slot": false,
			}

	if not consumes_slot:
		if spell_level == 0:
			effective_slot_level = 0
		return {
			"ok": true,
			"reason": "",
			"effective_slot_level": effective_slot_level,
			"consumes_slot": false,
		}

	if consumes_slot and slot_level < 0:
		# Auto-select lowest available slot >= spell_level (supports Warlock Pact Magic Lv.5 slots & auto-upcast!)
		var found_slot: int = -1
		for lvl: int in range(spell_level, 10):
			if _get_slot_remaining(caster, lvl) > 0:
				found_slot = lvl
				break
		if found_slot > 0:
			effective_slot_level = found_slot

	if effective_slot_level < spell_level:
		return {
			"ok": false,
			"reason": "slot_below_spell_level",
			"effective_slot_level": effective_slot_level,
			"consumes_slot": true,
		}

	if has_spent_spell_slot_this_turn(caster_id):
		return {
			"ok": false,
			"reason": "already_spent_spell_slot_this_turn",
			"effective_slot_level": effective_slot_level,
			"consumes_slot": true,
		}

	var slot_remaining: int = _get_slot_remaining(caster, effective_slot_level)
	if slot_remaining <= 0:
		return {
			"ok": false,
			"reason": "no_spell_slot_available",
			"effective_slot_level": effective_slot_level,
			"consumes_slot": true,
		}

	return {
		"ok": true,
		"reason": "",
		"effective_slot_level": effective_slot_level,
		"consumes_slot": true,
	}


func compute_upcast_scaling(spell: Dictionary, slot_level: int, caster_level: int = 1) -> Dictionary:
	var spell_level: int = maxi(0, int(spell.get("level", 0)))
	var effective_slot_level: int = spell_level if slot_level < 0 else slot_level
	var spell_id: String = str(spell.get("id", "")).strip_edges().to_lower()
	var base_formula: String = str(spell.get("damage_formula", "")).strip_edges().to_lower()
	var out: Dictionary = {
		"spell_level": spell_level,
		"slot_level": effective_slot_level,
		"levels_above": maxi(effective_slot_level - spell_level, 0),
		"scaled_dice": base_formula,
		"max_targets": int(spell.get("max_targets", 0)),
		"projectile_count": int(spell.get("projectile_count", 0)),
		"cantrip_multiplier": 1,
	}

	if spell_level == 0:
		var cantrip_mult: int = _get_cantrip_damage_multiplier(caster_level)
		out["cantrip_multiplier"] = cantrip_mult
		# Eldritch Blast scales by extra beams, not by multiplying the damage dice.
		if spell_id == "eldritch_blast":
			out["projectile_count"] = cantrip_mult
			out["max_targets"] = cantrip_mult
			out["scaled_dice"] = "1d10"
		else:
			out["scaled_dice"] = _scale_formula_first_dice(base_formula, cantrip_mult)
		return out

	var levels_above: int = int(out.get("levels_above", 0))
	if levels_above > 0:
		var upcast_dice: String = str(spell.get("upcast_dice_per_level", "")).strip_edges().to_lower()
		if upcast_dice.is_empty():
			match spell_id:
				"fireball":
					upcast_dice = "1d6"
				"cure_wounds":
					upcast_dice = "2d8"
				"healing_word":
					upcast_dice = "2d4"
				"spirit_guardians":
					upcast_dice = "1d8"
				_:
					upcast_dice = ""
		if not upcast_dice.is_empty() and not base_formula.is_empty():
			var merged_formula: String = _merge_upcast_into_base(base_formula, upcast_dice, levels_above)
			if not merged_formula.is_empty():
				out["scaled_dice"] = merged_formula
			else:
				var extra_formula: String = _multiply_dice_formula(upcast_dice, levels_above)
				out["scaled_dice"] = _append_formula(base_formula, extra_formula)

	if spell_id == "bless" or spell_id == "bane":
		out["max_targets"] = 3 + levels_above
	elif spell_id == "magic_missile":
		var missiles: int = 3 + levels_above
		out["projectile_count"] = missiles
		out["scaled_dice"] = "%dd4+%d" % [missiles, missiles]
	elif spell_id == "scorching_ray":
		var rays: int = 3 + levels_above
		out["projectile_count"] = rays
		out["max_targets"] = rays
	elif spell_id == "hold_person":
		out["max_targets"] = 1 + levels_above
	elif spell_id == "mass_healing_word" or spell_id == "mass_cure_wounds":
		out["max_targets"] = 6

	return out


func get_spell_targeting_spec(spell_id: String, caster: Dictionary, slot_level: int = -1) -> Dictionary:
	var clean_id: String = spell_id.strip_edges().to_lower()
	var spell: Dictionary = _resolve_spell(clean_id)
	var effect_type: String = str(spell.get("effect_type", "")).strip_edges().to_lower()
	var spell_level: int = maxi(0, int(spell.get("level", 0)))
	var eff_slot: int = spell_level if slot_level < 0 else slot_level
	if spell_level == 0:
		eff_slot = 0
	elif slot_level < 0:
		# Mirror can_cast_spell auto-slot selection for targeting counts.
		for lvl: int in range(spell_level, 10):
			if _get_slot_remaining(caster, lvl) > 0:
				eff_slot = lvl
				break
	var caster_level: int = maxi(1, int(caster.get("level", 1)))
	var out: Dictionary = {
		"mode": "single",
		"max_targets": 1,
		"allow_repeat_target": false,
		"aoe_shape": str(spell.get("aoe_shape", "")),
		"aoe_size_ft": int(spell.get("aoe_size_ft", 0)),
	}
	if spell.is_empty():
		return out

	if clean_id == "magic_missile":
		out["mode"] = "multi_split"
		out["max_targets"] = 3 + maxi(0, eff_slot - 1)
		out["allow_repeat_target"] = true
		return out
	if clean_id == "scorching_ray":
		out["mode"] = "multi_split"
		out["max_targets"] = 3 + maxi(0, eff_slot - 2)
		out["allow_repeat_target"] = true
		return out
	if clean_id == "eldritch_blast":
		var beams: int = 1
		if caster_level >= 17:
			beams = 4
		elif caster_level >= 11:
			beams = 3
		elif caster_level >= 5:
			beams = 2
		out["mode"] = "multi_split"
		out["max_targets"] = beams
		out["allow_repeat_target"] = true
		return out

	if clean_id == "bless" or clean_id == "bane":
		out["mode"] = "multi_distinct"
		out["max_targets"] = 3 + maxi(0, eff_slot - 1)
		out["allow_repeat_target"] = false
		return out
	if clean_id == "mass_healing_word" or clean_id == "mass_cure_wounds":
		out["mode"] = "multi_distinct"
		out["max_targets"] = 6
		out["allow_repeat_target"] = false
		return out
	if clean_id == "hold_person":
		var hold_targets: int = 1 + maxi(0, eff_slot - 2)
		if hold_targets > 1:
			out["mode"] = "multi_distinct"
			out["max_targets"] = hold_targets
			out["allow_repeat_target"] = false
		else:
			out["mode"] = "single"
			out["max_targets"] = 1
		return out

	if effect_type == "save_aoe":
		out["mode"] = "aoe"
		out["max_targets"] = 0
		out["allow_repeat_target"] = false
		if str(out.get("aoe_shape", "")).is_empty():
			out["aoe_shape"] = "sphere"
		if int(out.get("aoe_size_ft", 0)) <= 0:
			out["aoe_size_ft"] = 20
		return out

	var twinned_requested: bool = bool(caster.get("twinned", false)) \
			or str(caster.get("metamagic", "")).strip_edges().to_lower() == "twinned"
	if twinned_requested and (effect_type == "attack" or effect_type == "save_single" or effect_type == "heal" or effect_type == "auto_hit"):
		out["mode"] = "multi_distinct"
		out["max_targets"] = 2
		out["allow_repeat_target"] = false
		return out

	var range_ft: int = int(spell.get("range_ft", 0))
	if effect_type == "buff" or effect_type == "temp_hp":
		if range_ft <= 0 and clean_id != "bless":
			out["mode"] = "self"
			out["max_targets"] = 0
			return out

	if effect_type == "attack" or effect_type == "save_single" or effect_type == "heal" or effect_type == "auto_hit":
		out["mode"] = "single"
		out["max_targets"] = 1
		return out

	if effect_type == "buff" and range_ft > 0:
		out["mode"] = "single"
		out["max_targets"] = 1
		return out

	out["mode"] = "self"
	out["max_targets"] = 0
	return out


func cast_spell(
	caster: Dictionary,
	spell_id_or_dict: Variant,
	slot_level: int = -1,
	targets: Array = [],
	context: Dictionary = {}
) -> Dictionary:
	var spell: Dictionary = _resolve_spell(spell_id_or_dict)
	if spell.is_empty():
		return {
			"ok": false,
			"reason": "spell_not_found",
		}
	var cast_context: Dictionary = context.duplicate(true)
	var caster_id: String = _extract_caster_id(caster)
	var caster_name: String = _extract_actor_name(caster)
	var metamagic_id: String = str(cast_context.get("metamagic", "")).strip_edges().to_lower()
	if not metamagic_id.is_empty() and not bool(cast_context.get("_metamagic_applied", false)):
		var mm_res: Dictionary = CLASS_MECHANICS_SCRIPT.call(
			"apply_metamagic",
			caster,
			spell.duplicate(true),
			metamagic_id,
			cast_context.duplicate(true)
		) as Dictionary
		if not bool(mm_res.get("ok", false)):
			var mm_reason: String = str(mm_res.get("reason", "metamagic_failed")).strip_edges()
			var mm_name: String = str(spell.get("name", str(spell.get("id", ""))))
			return {
				"ok": false,
				"reason": mm_reason,
				"metamagic": metamagic_id,
				"spell_id": str(spell.get("id", "")),
				"summary_bbcode": "[color=#E74C3C][%s] 超魔 %s 施放失败 (%s)[/color]" % [caster_name, mm_name, mm_reason],
			}
		var mm_spell_var: Variant = mm_res.get("spell", {})
		if typeof(mm_spell_var) == TYPE_DICTIONARY:
			var mm_spell: Dictionary = mm_spell_var as Dictionary
			if not mm_spell.is_empty():
				spell = mm_spell.duplicate(true)
		var mm_ctx_var: Variant = mm_res.get("context", {})
		if typeof(mm_ctx_var) == TYPE_DICTIONARY:
			cast_context = (mm_ctx_var as Dictionary).duplicate(true)
		cast_context["_metamagic_applied"] = true
		metamagic_id = str(mm_res.get("metamagic", metamagic_id)).strip_edges().to_lower()

	var can_res: Dictionary = can_cast_spell(caster, spell, slot_level, cast_context)
	if not bool(can_res.get("ok", false)):
		var fail_reason: String = str(can_res.get("reason", "cannot_cast"))
		var sname: String = str(spell.get("name", str(spell.get("id", ""))))
		return {
			"ok": false,
			"reason": fail_reason,
			"spell_id": str(spell.get("id", "")),
			"effective_slot_level": int(can_res.get("effective_slot_level", 0)),
			"consumes_slot": bool(can_res.get("consumes_slot", false)),
			"summary_bbcode": "[color=#E74C3C][%s] 无法施放 %s (%s)[/color]" % [caster_name, sname, fail_reason],
		}

	var effective_slot_level: int = int(can_res.get("effective_slot_level", 0))
	var consumes_slot: bool = bool(can_res.get("consumes_slot", false))
	var scaling: Dictionary = compute_upcast_scaling(spell, effective_slot_level, int(caster.get("level", 1)))
	var targets_typed: Array[Dictionary] = _to_dictionary_array(targets)
	if targets_typed.is_empty() and cast_context.has("targets") and typeof(cast_context["targets"]) == TYPE_ARRAY:
		targets_typed = _to_dictionary_array(cast_context["targets"] as Array)

	var reaction_result: Dictionary = {}
	var countered: bool = false
	var slot_consumed: bool = consumes_slot
	if bool(cast_context.get("enable_counterspell", false)) \
			and cast_context.has("enemies") \
			and not bool(cast_context.get("immune_counterspell", false)):
		var enemies_raw: Array = cast_context.get("enemies", []) as Array
		var reaction_manager: Node = get_node_or_null("/root/ReactionManager")
		if reaction_manager != null and not enemies_raw.is_empty():
			reaction_result = reaction_manager.call(
				"evaluate_counterspell",
				caster.duplicate(true),
				spell.duplicate(true),
				enemies_raw,
				cast_context.duplicate(true)
			) as Dictionary
			countered = bool(reaction_result.get("countered", false))
			slot_consumed = bool(reaction_result.get("caster_slot_consumed", consumes_slot))
			if countered:
				return {
					"ok": true,
					"spell_id": str(spell.get("id", "")),
					"spell_name": str(spell.get("name", str(spell.get("id", "")))),
					"countered": true,
					"counterspell": reaction_result.duplicate(true),
					"slot_consumed": false,
					"effective_slot_level": effective_slot_level,
					"consumes_slot": consumes_slot,
					"summary_bbcode": str(reaction_result.get("summary_bbcode", "")),
					"dropped_concentration": [],
				}

	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var dropped_concentration: Array[String] = []
	var is_concentration_spell: bool = bool(spell.get("concentration", false))
	if is_concentration_spell and not caster_id.is_empty():
		dropped_concentration = _replace_concentration(caster_id, effect_manager)

	if consumes_slot and slot_consumed:
		if not _consume_spell_slot(caster, effective_slot_level):
			return {
				"ok": false,
				"reason": "failed_to_consume_spell_slot",
				"spell_id": str(spell.get("id", "")),
				"effective_slot_level": effective_slot_level,
			}
		if not caster_id.is_empty():
			_slot_spent_this_turn[caster_id] = true

	var spell_id: String = str(spell.get("id", "")).strip_edges().to_lower()
	var spell_name: String = str(spell.get("name", spell_id))
	var effect_type: String = str(spell.get("effect_type", "buff")).strip_edges().to_lower()
	var result: Dictionary = {
		"ok": true,
		"reason": "",
		"spell_id": spell_id,
		"spell_name": spell_name,
		"caster_id": caster_id,
		"countered": false,
		"effective_slot_level": effective_slot_level,
		"consumes_slot": consumes_slot,
		"slot_consumed": consumes_slot and slot_consumed,
		"dropped_concentration": dropped_concentration.duplicate(),
		"apply_concentration": is_concentration_spell,
		"scaling": scaling.duplicate(true),
		"spell_data": spell.duplicate(true),
		"summary_bbcode": "",
	}
	if not metamagic_id.is_empty():
		result["metamagic"] = metamagic_id
		result["sorcery_points_remaining"] = int(caster.get("sorcery_points_current", caster.get("sorcery_points", 0)))

	match spell_id:
		"bless":
			_resolve_bless(caster, targets_typed, spell, scaling, result)
		"spirit_guardians":
			_resolve_spirit_guardians(caster, spell, scaling, cast_context, result)
		"shield_of_faith":
			_resolve_shield_of_faith(caster, targets_typed, spell, result)
		"magic_missile":
			_resolve_magic_missile(caster, targets_typed, spell, scaling, result, cast_context)
		"scorching_ray":
			_resolve_scorching_ray(caster, targets_typed, spell, scaling, result, cast_context)
		"eldritch_blast":
			_resolve_eldritch_blast(caster, targets_typed, spell, scaling, result, cast_context)
		_:
			_resolve_generic_spell(caster, targets_typed, spell, scaling, effect_type, result, cast_context)

	# 2024 D&D 5r Summon / Familiar / Polymorph triggers
	const SUMMON_HELPER: Script = preload("res://scripts/rules/summon_transform_5r.gd")
	var summon_tpl: String = str(SUMMON_HELPER.call("get_summon_template_for_spell", spell_id))
	if not summon_tpl.is_empty():
		result["summon_template"] = summon_tpl
	if spell_id == "polymorph" or spell_id == "true_polymorph" or spell_id == "shapechange":
		var tf_tgt: Dictionary = targets_typed[0] if not targets_typed.is_empty() else caster
		var caster_fac: String = str(caster.get("faction", "pc")).strip_edges().to_lower()
		var tgt_fac: String = str(tf_tgt.get("faction", caster_fac)).strip_edges().to_lower()
		var is_hostile: bool = (tgt_fac != caster_fac)
		var tf_applied: bool = (not is_hostile) or bool(result.get("hit", false))
		if tf_applied:
			var req_form: String = str(cast_context.get("form_id", "")).strip_edges().to_lower()
			if req_form.is_empty():
				req_form = "sheep" if is_hostile else ("t_rex" if spell_id != "polymorph" else "giant_ape")
			result["transform_form"] = req_form
			result["transform_mode"] = "polymorph"

	var registered_zone: Dictionary = _register_batch2_persistent_zone_if_needed(
		spell_id,
		caster,
		spell,
		scaling,
		cast_context,
		targets_typed
	)
	if not registered_zone.is_empty():
		result["persistent_zone"] = registered_zone.duplicate(true)

	var slot_tag: String = "戏法" if int(result.get("effective_slot_level", 0)) == 0 else "%d环" % int(result.get("effective_slot_level", 0))
	var conc_tag: String = " [专注]" if is_concentration_spell else ""
	if str(result.get("summary_bbcode", "")).is_empty():
		result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s (%s)%s[/color]" % [
			caster_name,
			spell_name,
			slot_tag,
			conc_tag,
		]
	if not metamagic_id.is_empty():
		result["summary_bbcode"] += " [color=#AF7AC5](超魔:%s)[/color]" % metamagic_id

	return result


func trigger_persistent_zones_for_actor(
	actor: Dictionary,
	actor_grid: Vector2i,
	reason: String,
	round_number: int = 1
) -> Array[Dictionary]:
	var trigger_reason: String = reason.strip_edges().to_lower()
	if trigger_reason != "enter" and trigger_reason != "turn_start":
		return []
	var actor_id: String = _extract_caster_id(actor)
	var actor_faction: String = str(actor.get("faction", "")).strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for i: int in range(_persistent_zones.size()):
		var zone: Dictionary = _persistent_zones[i]
		if not bool(zone.get("active", true)):
			continue
		var zone_type: String = str(zone.get("zone_type", "")).strip_edges().to_lower()
		if zone_type == "silence" or zone_type == "magical_darkness" or zone_type == "spike_growth":
			continue
		if not _is_actor_hostile_to_zone(actor_faction, zone):
			continue
		if not _is_grid_inside_zone(zone, actor_grid):
			continue
		if _zone_already_triggered(zone, actor_id, round_number):
			continue

		var save_ability: String = str(zone.get("save_ability", "wis")).strip_edges().to_lower()
		var save_dc: int = int(zone.get("save_dc", 10))
		var rules: Node = get_node_or_null("/root/Rules5r")
		var save_res: Dictionary = {}
		if rules != null and not save_ability.is_empty():
			save_res = rules.call("roll_saving_throw", actor, save_ability, save_dc, {
				"target_id": actor_id,
				"target_grid": actor_grid,
				"target_faction": actor_faction,
			}) as Dictionary
		var saved: bool = bool(save_res.get("saved", false)) if not save_ability.is_empty() else false
		var damage_dice: String = str(zone.get("damage_dice", "0")).strip_edges().to_lower()
		var raw_damage: int = 0
		if not damage_dice.is_empty():
			raw_damage = _roll_formula_total(damage_dice, _extract_actor_name(actor), str(zone.get("name", "持续区域伤害")))
		var post_save_damage: int = raw_damage
		if not save_ability.is_empty() and saved:
			post_save_damage = floori(float(raw_damage) / 2.0) if bool(zone.get("half_on_save", false)) else 0
		var final_damage: int = post_save_damage
		if rules != null:
			var mod_res: Dictionary = rules.call(
				"apply_damage_modifiers",
				post_save_damage,
				str(zone.get("damage_type", "radiant")),
				_extract_string_array(actor.get("damage_resistances", [])),
				_extract_string_array(actor.get("damage_immunities", [])),
				_extract_string_array(actor.get("damage_vulnerabilities", [])),
				_extract_string_array(actor.get("conditions", []))
			) as Dictionary
			final_damage = int(mod_res.get("final_damage", post_save_damage))
		_mark_zone_trigger(zone, i, actor_id, round_number)
		var apply_condition: String = ""
		var zone_condition: String = str(zone.get("apply_condition", "")).strip_edges().to_lower()
		if not zone_condition.is_empty() and (save_ability.is_empty() or not saved):
			apply_condition = zone_condition

		out.append({
			"zone_id": str(zone.get("id", "")),
			"zone_name": str(zone.get("name", "")),
			"source_id": str(zone.get("source_id", "")),
			"target_id": actor_id,
			"target_name": _extract_actor_name(actor),
			"reason": trigger_reason,
			"round_number": round_number,
			"save_result": save_res.duplicate(true),
			"saved": saved,
			"raw_damage": raw_damage,
			"final_damage": final_damage,
			"damage_type": str(zone.get("damage_type", "radiant")),
			"apply_condition": apply_condition,
			"hostile_speed_multiplier": float(zone.get("hostile_speed_multiplier", 1.0)),
		})
	return out


func register_aura(aura: Dictionary) -> Dictionary:
	var normalized: Dictionary = aura.duplicate(true)
	var aura_id: String = str(normalized.get("id", "")).strip_edges()
	if aura_id.is_empty():
		_aura_counter += 1
		aura_id = "aura_%d" % _aura_counter
	normalized["id"] = aura_id
	normalized["name"] = str(normalized.get("name", aura_id))
	normalized["source_id"] = str(normalized.get("source_id", "")).strip_edges()
	normalized["source_faction"] = str(normalized.get("source_faction", "")).strip_edges().to_lower()
	normalized["radius_ft"] = maxi(0, int(normalized.get("radius_ft", 0)))
	normalized["aura_type"] = str(normalized.get("aura_type", "")).strip_edges().to_lower()
	normalized["bonus"] = int(normalized.get("bonus", 0))
	normalized["requires_conscious"] = bool(normalized.get("requires_conscious", false))
	normalized["concentration"] = bool(normalized.get("concentration", false))
	if not normalized.has("source_grid") or not (normalized["source_grid"] is Vector2i):
		normalized["source_grid"] = Vector2i.ZERO
	if not normalized.has("active"):
		normalized["active"] = true

	for i: int in range(_auras.size()):
		var existing: Dictionary = _auras[i]
		if str(existing.get("id", "")) == aura_id:
			_auras[i] = normalized.duplicate(true)
			_register_aura_source_state(normalized)
			return normalized.duplicate(true)
	_auras.append(normalized.duplicate(true))
	_register_aura_source_state(normalized)
	return normalized.duplicate(true)


func unregister_auras_by_source(source_id: String, only_concentration: bool = false) -> int:
	var clean_source_id: String = source_id.strip_edges()
	if clean_source_id.is_empty():
		return 0
	var removed: int = 0
	var keep: Array[Dictionary] = []
	for aura: Dictionary in _auras:
		var same_source: bool = str(aura.get("source_id", "")).strip_edges() == clean_source_id
		if not same_source:
			keep.append(aura)
			continue
		if only_concentration and not bool(aura.get("concentration", false)):
			keep.append(aura)
			continue
		removed += 1
	_auras = _clone_dictionary_array(keep)
	return removed


func update_aura_source_state(source_id: String, grid: Vector2i, active: bool = true) -> void:
	var clean_source_id: String = source_id.strip_edges()
	if clean_source_id.is_empty():
		return
	_aura_source_state[clean_source_id] = {
		"grid": grid,
		"active": active,
	}
	for i: int in range(_auras.size()):
		var aura: Dictionary = _auras[i]
		if str(aura.get("source_id", "")).strip_edges() != clean_source_id:
			continue
		aura["source_grid"] = grid
		aura["active"] = active
		_auras[i] = aura


func get_saving_throw_aura_bonus(target_id: String, target_grid: Vector2i, target_faction: String) -> int:
	var clean_target_faction: String = target_faction.strip_edges().to_lower()
	var best_bonus_by_type: Dictionary = {}
	for aura: Dictionary in _auras:
		if not _is_aura_applicable(aura, target_id, target_grid, clean_target_faction):
			continue
		var aura_type: String = str(aura.get("aura_type", "")).strip_edges().to_lower()
		if aura_type.is_empty():
			aura_type = "generic"
		var bonus: int = int(aura.get("bonus", 0))
		if bonus <= 0:
			continue
		var current_best: int = int(best_bonus_by_type.get(aura_type, 0))
		if bonus > current_best:
			best_bonus_by_type[aura_type] = bonus
	var total_bonus: int = 0
	for key_var: Variant in best_bonus_by_type.keys():
		total_bonus += int(best_bonus_by_type[key_var])
	return total_bonus


func clear_all_zones_and_auras() -> void:
	_persistent_zones.clear()
	_auras.clear()
	_aura_source_state.clear()
	_slot_spent_this_turn.clear()


func get_persistent_zones() -> Array[Dictionary]:
	return _clone_dictionary_array(_persistent_zones)


func is_grid_in_silence_zone(grid: Vector2i) -> bool:
	for zone: Dictionary in _persistent_zones:
		if not bool(zone.get("active", true)):
			continue
		if str(zone.get("zone_type", "")).strip_edges().to_lower() != "silence":
			continue
		if _is_grid_inside_zone(zone, grid):
			return true
	return false


func is_grid_in_darkness_zone(grid: Vector2i) -> bool:
	for zone: Dictionary in _persistent_zones:
		if not bool(zone.get("active", true)):
			continue
		if str(zone.get("zone_type", "")).strip_edges().to_lower() != "magical_darkness":
			continue
		if _is_grid_inside_zone(zone, grid):
			return true
	return false


func trigger_spike_growth_movement(actor: Dictionary, tiles_moved: int, grid: Vector2i) -> Dictionary:
	var moved_tiles: int = maxi(tiles_moved, 0)
	if moved_tiles <= 0:
		return {
			"triggered": false,
			"final_damage": 0,
		}
	var actor_faction: String = str(actor.get("faction", "")).strip_edges().to_lower()
	var actor_name: String = _extract_actor_name(actor)
	var rules: Node = get_node_or_null("/root/Rules5r")
	for zone: Dictionary in _persistent_zones:
		if not bool(zone.get("active", true)):
			continue
		if str(zone.get("zone_type", "")).strip_edges().to_lower() != "spike_growth":
			continue
		if not _is_actor_hostile_to_zone(actor_faction, zone):
			continue
		if not _is_grid_inside_zone(zone, grid):
			continue
		var per_tile_formula: String = str(zone.get("damage_dice", "2d4")).strip_edges().to_lower()
		var total_formula: String = _multiply_dice_formula(per_tile_formula, moved_tiles)
		var raw_damage: int = _roll_formula_total(total_formula, actor_name, "荆棘丛生")
		var final_damage: int = raw_damage
		if rules != null:
			var mod_res: Dictionary = rules.call(
				"apply_damage_modifiers",
				raw_damage,
				str(zone.get("damage_type", "piercing")),
				_extract_string_array(actor.get("damage_resistances", [])),
				_extract_string_array(actor.get("damage_immunities", [])),
				_extract_string_array(actor.get("damage_vulnerabilities", [])),
				_extract_string_array(actor.get("conditions", []))
			) as Dictionary
			final_damage = int(mod_res.get("final_damage", raw_damage))
		return {
			"triggered": true,
			"zone_id": str(zone.get("id", "")),
			"zone_name": str(zone.get("name", "Spike Growth")),
			"source_id": str(zone.get("source_id", "")),
			"tiles_moved": moved_tiles,
			"raw_damage": raw_damage,
			"final_damage": final_damage,
			"damage_type": str(zone.get("damage_type", "piercing")),
			"formula": total_formula,
		}
	return {
		"triggered": false,
		"final_damage": 0,
	}


func get_registered_auras() -> Array[Dictionary]:
	return _clone_dictionary_array(_auras)


func export_state() -> Dictionary:
	return {
		"slot_spent_this_turn": _slot_spent_this_turn.duplicate(true),
		"persistent_zones": _clone_dictionary_array(_persistent_zones),
		"auras": _clone_dictionary_array(_auras),
		"aura_source_state": _aura_source_state.duplicate(true),
		"zone_counter": _zone_counter,
		"aura_counter": _aura_counter,
	}


func import_state(state: Dictionary) -> void:
	_slot_spent_this_turn = (state.get("slot_spent_this_turn", {}) as Dictionary).duplicate(true)
	_persistent_zones = _to_dictionary_array(state.get("persistent_zones", []) as Array)
	_auras = _to_dictionary_array(state.get("auras", []) as Array)
	_aura_source_state = (state.get("aura_source_state", {}) as Dictionary).duplicate(true)
	_zone_counter = maxi(0, int(state.get("zone_counter", _persistent_zones.size())))
	_aura_counter = maxi(0, int(state.get("aura_counter", _auras.size())))


func unregister_persistent_zones_by_source(source_id: String, only_concentration: bool = false) -> int:
	var clean_source_id: String = source_id.strip_edges()
	if clean_source_id.is_empty():
		return 0
	var removed: int = 0
	var keep: Array[Dictionary] = []
	for zone: Dictionary in _persistent_zones:
		var same_source: bool = str(zone.get("source_id", "")).strip_edges() == clean_source_id
		if not same_source:
			keep.append(zone)
			continue
		if only_concentration and not bool(zone.get("concentration", false)):
			keep.append(zone)
			continue
		removed += 1
	_persistent_zones = _clone_dictionary_array(keep)
	return removed


func _register_batch2_persistent_zone_if_needed(
	spell_id: String,
	caster: Dictionary,
	spell: Dictionary,
	scaling: Dictionary,
	context: Dictionary,
	targets: Array[Dictionary]
) -> Dictionary:
	if not PERSISTENT_ZONE_SPELL_IDS.has(spell_id):
		return {}
	var zone: Dictionary = _build_batch2_zone(spell_id, caster, spell, scaling, context, targets)
	if zone.is_empty():
		return {}
	_persistent_zones.append(zone.duplicate(true))
	return zone.duplicate(true)


func _build_batch2_zone(
	spell_id: String,
	caster: Dictionary,
	spell: Dictionary,
	scaling: Dictionary,
	context: Dictionary,
	_targets: Array[Dictionary]
) -> Dictionary:
	var caster_id: String = _extract_caster_id(caster)
	var caster_grid: Vector2i = _extract_grid_from_context_or_actor(context, caster)
	var center_grid: Vector2i = caster_grid
	if context.has("zone_center_grid") and context["zone_center_grid"] is Vector2i:
		center_grid = context["zone_center_grid"] as Vector2i
	elif context.has("target_grid") and context["target_grid"] is Vector2i:
		center_grid = context["target_grid"] as Vector2i
	var zone_cells: Array[Vector2i] = _extract_zone_cells_from_context(context)
	var radius_ft: int = maxi(0, int(spell.get("aoe_size_ft", 0)))
	var zone_type: String = spell_id
	var zone_name: String = str(spell.get("name", spell_id))
	var damage_dice: String = str(scaling.get("scaled_dice", spell.get("damage_formula", ""))).strip_edges().to_lower()
	var damage_type: String = str(spell.get("damage_type", "")).strip_edges().to_lower()
	var save_ability: String = str(spell.get("save_ability", "")).strip_edges().to_lower()
	var half_on_save: bool = bool(spell.get("half_on_save", false))
	var apply_condition: String = ""
	var difficult_terrain: bool = false
	var magical_darkness: bool = false

	match spell_id:
		"wall_of_fire":
			zone_type = "wall_of_fire"
			if radius_ft <= 0:
				radius_ft = 5
			if damage_dice.is_empty():
				damage_dice = "5d8"
			damage_type = "fire"
			save_ability = "dex"
			half_on_save = true
		"moonbeam":
			zone_type = "moonbeam"
			if radius_ft <= 0:
				radius_ft = 5
			if damage_dice.is_empty():
				damage_dice = "2d10"
			damage_type = "radiant"
			save_ability = "con"
			half_on_save = true
		"spike_growth":
			zone_type = "spike_growth"
			if radius_ft <= 0:
				radius_ft = 20
			damage_dice = "2d4"
			damage_type = "piercing"
			difficult_terrain = true
			save_ability = ""
			half_on_save = false
		"web":
			zone_type = "web"
			if radius_ft <= 0:
				radius_ft = 20
			apply_condition = "restrained"
			save_ability = "dex"
			half_on_save = false
			damage_dice = ""
			damage_type = ""
		"silence":
			zone_type = "silence"
			radius_ft = 20
			save_ability = ""
			half_on_save = false
			damage_dice = ""
			damage_type = ""
		"darkness":
			zone_type = "magical_darkness"
			radius_ft = 15
			magical_darkness = true
			save_ability = ""
			half_on_save = false
			damage_dice = ""
			damage_type = ""
		_:
			pass

	_zone_counter += 1
	var zone: Dictionary = {
		"id": "zone_%d" % _zone_counter,
		"name": zone_name,
		"spell_id": spell_id,
		"zone_type": zone_type,
		"source_id": caster_id,
		"source_name": _extract_actor_name(caster),
		"source_faction": str(caster.get("faction", "")).strip_edges().to_lower(),
		"center_grid": center_grid,
		"radius_ft": radius_ft,
		"concentration": bool(spell.get("concentration", false)),
		"save_ability": save_ability,
		"save_dc": _get_spell_save_dc(caster),
		"damage_dice": damage_dice,
		"damage_type": damage_type,
		"half_on_save": half_on_save,
		"difficult_terrain": difficult_terrain,
		"magical_darkness": magical_darkness,
		"active": true,
		"triggered_round_targets": {},
	}
	if not zone_cells.is_empty():
		zone["cells"] = zone_cells.duplicate()
	if not apply_condition.is_empty():
		zone["apply_condition"] = apply_condition
	return zone


func _resolve_magic_missile(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	scaling: Dictionary,
	result: Dictionary,
	context: Dictionary = {}
) -> void:
	var caster_name: String = _extract_actor_name(caster)
	var spell_name: String = str(spell.get("name", "Magic Missile"))
	var dart_count: int = maxi(1, int(scaling.get("projectile_count", 3)))
	var allocated: Array[Dictionary] = _allocate_projectiles(dart_count, targets)
	var rules: Node = get_node_or_null("/root/Rules5r")
	var empowered_bonus: int = maxi(0, int(context.get("empowered_bonus_damage", 0)))
	var damage_type: String = str(spell.get("damage_type", "force")).strip_edges().to_lower()
	if damage_type.is_empty():
		damage_type = "force"
	var per_dart_results: Array[Dictionary] = []
	var aggregate_raw: Array[Dictionary] = []
	var total_damage: int = 0
	for i: int in range(dart_count):
		var target: Dictionary = allocated[i] if i < allocated.size() else {}
		var raw_damage: int = _roll_formula_total("1d4+1", caster_name, "%s 飞弹#%d" % [spell_name, i + 1])
		var final_damage: int = _apply_damage_modifiers(rules, raw_damage, damage_type, target)
		total_damage += final_damage
		var dart_entry: Dictionary = {
			"dart_index": i,
			"target_id": _extract_caster_id(target),
			"hit": true,
			"raw_damage": raw_damage,
			"final_damage": final_damage,
			"damage_type": damage_type,
		}
		per_dart_results.append(dart_entry)
		aggregate_raw.append({
			"target_id": str(dart_entry.get("target_id", "")),
			"final_damage": final_damage,
			"hit": true,
		})
	var per_target_results: Array[Dictionary] = _aggregate_projectile_damage(aggregate_raw)
	if empowered_bonus > 0 and not per_target_results.is_empty():
		var first_pt: Dictionary = per_target_results[0]
		first_pt["final_damage"] = int(first_pt.get("final_damage", 0)) + empowered_bonus
		total_damage += empowered_bonus
	result["hit"] = true
	result["projectile_count"] = dart_count
	result["per_dart_results"] = per_dart_results
	result["per_target_results"] = per_target_results
	result["final_damage"] = total_damage
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%d 枚飞弹，总伤害 [b]%d[/b] %s[/color]" % [
		caster_name,
		spell_name,
		dart_count,
		total_damage,
		damage_type,
	]


func _resolve_scorching_ray(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	scaling: Dictionary,
	result: Dictionary,
	context: Dictionary = {}
) -> void:
	var caster_name: String = _extract_actor_name(caster)
	var spell_name: String = str(spell.get("name", "Scorching Ray"))
	var ray_count: int = maxi(1, int(scaling.get("projectile_count", 3)))
	var allocated: Array[Dictionary] = _allocate_projectiles(ray_count, targets)
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var rules: Node = get_node_or_null("/root/Rules5r")
	var empowered_bonus: int = maxi(0, int(context.get("empowered_bonus_damage", 0)))
	var damage_type: String = str(spell.get("damage_type", "fire")).strip_edges().to_lower()
	if damage_type.is_empty():
		damage_type = "fire"
	var spell_attack_bonus: int = _get_spell_attack_bonus(caster)
	var atk_formula: String = _build_attack_formula(1, spell_attack_bonus)
	var per_ray_results: Array[Dictionary] = []
	var aggregate_raw: Array[Dictionary] = []
	var total_damage: int = 0
	var any_hit: bool = false
	for i: int in range(ray_count):
		var target: Dictionary = allocated[i] if i < allocated.size() else {}
		var target_ac: int = int(target.get("ac", 10))
		var atk_roll: Dictionary = {}
		if dice != null:
			atk_roll = dice.call("roll", atk_formula, "normal", caster_name, "%s 射线#%d" % [spell_name, i + 1]) as Dictionary
		var atk_total: int = int(atk_roll.get("total", 0))
		var hit: bool = bool(atk_roll.get("is_crit", false)) or atk_total >= target_ac
		if bool(atk_roll.get("is_fumble", false)):
			hit = false
		var final_damage: int = 0
		var dmg_formula: String = "2d6"
		if hit:
			if bool(atk_roll.get("is_crit", false)):
				dmg_formula = str(rules.call("double_dice_formula", "2d6")) if rules != null else "4d6"
			var raw_damage: int = _roll_formula_total(dmg_formula, caster_name, "%s 伤害#%d" % [spell_name, i + 1])
			final_damage = _apply_damage_modifiers(rules, raw_damage, damage_type, target)
			any_hit = true
		total_damage += final_damage
		var ray_entry: Dictionary = {
			"ray_index": i,
			"target_id": _extract_caster_id(target),
			"hit": hit,
			"attack_roll": atk_roll.duplicate(true),
			"target_ac": target_ac,
			"final_damage": final_damage,
			"damage_type": damage_type,
		}
		per_ray_results.append(ray_entry)
		aggregate_raw.append({
			"target_id": str(ray_entry.get("target_id", "")),
			"final_damage": final_damage,
			"hit": hit,
		})
	var per_target_results: Array[Dictionary] = _aggregate_projectile_damage(aggregate_raw)
	if empowered_bonus > 0 and any_hit and not per_target_results.is_empty():
		var first_pt: Dictionary = per_target_results[0]
		first_pt["final_damage"] = int(first_pt.get("final_damage", 0)) + empowered_bonus
		total_damage += empowered_bonus
	result["hit"] = any_hit
	result["projectile_count"] = ray_count
	result["per_ray_results"] = per_ray_results
	result["per_target_results"] = per_target_results
	result["final_damage"] = total_damage
	if not per_ray_results.is_empty():
		result["attack_roll"] = (per_ray_results[0] as Dictionary).get("attack_roll", {})
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%d 道射线，总伤害 [b]%d[/b] %s[/color]" % [
		caster_name,
		spell_name,
		ray_count,
		total_damage,
		damage_type,
	]


func _resolve_eldritch_blast(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	scaling: Dictionary,
	result: Dictionary,
	context: Dictionary = {}
) -> void:
	var caster_name: String = _extract_actor_name(caster)
	var spell_name: String = str(spell.get("name", "Eldritch Blast"))
	var caster_level: int = maxi(1, int(caster.get("level", 1)))
	var beam_count: int = maxi(1, int(scaling.get("projectile_count", _get_cantrip_damage_multiplier(caster_level))))
	var allocated: Array[Dictionary] = _allocate_projectiles(beam_count, targets)
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var rules: Node = get_node_or_null("/root/Rules5r")
	var empowered_bonus: int = maxi(0, int(context.get("empowered_bonus_damage", 0)))
	var damage_type: String = str(spell.get("damage_type", "force")).strip_edges().to_lower()
	if damage_type.is_empty():
		damage_type = "force"
	var spell_attack_bonus: int = _get_spell_attack_bonus(caster)
	var atk_formula: String = _build_attack_formula(1, spell_attack_bonus)
	var per_beam_results: Array[Dictionary] = []
	var aggregate_raw: Array[Dictionary] = []
	var total_damage: int = 0
	var any_hit: bool = false
	for i: int in range(beam_count):
		var target: Dictionary = allocated[i] if i < allocated.size() else {}
		var target_ac: int = int(target.get("ac", 10))
		var atk_roll: Dictionary = {}
		if dice != null:
			atk_roll = dice.call("roll", atk_formula, "normal", caster_name, "%s 魔能束#%d" % [spell_name, i + 1]) as Dictionary
		var atk_total: int = int(atk_roll.get("total", 0))
		var hit: bool = bool(atk_roll.get("is_crit", false)) or atk_total >= target_ac
		if bool(atk_roll.get("is_fumble", false)):
			hit = false
		var final_damage: int = 0
		var dmg_formula: String = "1d10"
		if hit:
			if bool(atk_roll.get("is_crit", false)):
				dmg_formula = str(rules.call("double_dice_formula", "1d10")) if rules != null else "2d10"
			var raw_damage: int = _roll_formula_total(dmg_formula, caster_name, "%s 伤害#%d" % [spell_name, i + 1])
			final_damage = _apply_damage_modifiers(rules, raw_damage, damage_type, target)
			any_hit = true
		total_damage += final_damage
		var beam_entry: Dictionary = {
			"beam_index": i,
			"target_id": _extract_caster_id(target),
			"hit": hit,
			"attack_roll": atk_roll.duplicate(true),
			"target_ac": target_ac,
			"final_damage": final_damage,
			"damage_type": damage_type,
		}
		per_beam_results.append(beam_entry)
		aggregate_raw.append({
			"target_id": str(beam_entry.get("target_id", "")),
			"final_damage": final_damage,
			"hit": hit,
		})
	var per_target_results: Array[Dictionary] = _aggregate_projectile_damage(aggregate_raw)
	if empowered_bonus > 0 and any_hit and not per_target_results.is_empty():
		var first_pt: Dictionary = per_target_results[0]
		first_pt["final_damage"] = int(first_pt.get("final_damage", 0)) + empowered_bonus
		total_damage += empowered_bonus
	result["hit"] = any_hit
	result["projectile_count"] = beam_count
	result["per_beam_results"] = per_beam_results
	result["per_target_results"] = per_target_results
	result["final_damage"] = total_damage
	if not per_beam_results.is_empty():
		result["attack_roll"] = (per_beam_results[0] as Dictionary).get("attack_roll", {})
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%d 道魔能束，总伤害 [b]%d[/b] %s[/color]" % [
		caster_name,
		spell_name,
		beam_count,
		total_damage,
		damage_type,
	]


func _allocate_projectiles(count: int, targets: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var projectile_count: int = maxi(0, count)
	if projectile_count <= 0:
		return out
	if targets.is_empty():
		for _i: int in range(projectile_count):
			out.append({})
		return out
	if targets.size() >= projectile_count:
		for i: int in range(projectile_count):
			out.append(targets[i].duplicate(true))
		return out
	for i: int in range(projectile_count):
		out.append(targets[i % targets.size()].duplicate(true))
	return out


func _aggregate_projectile_damage(raw_hits: Array[Dictionary]) -> Array[Dictionary]:
	var order: Array[String] = []
	var by_id: Dictionary = {}
	for entry: Dictionary in raw_hits:
		var tid: String = str(entry.get("target_id", "")).strip_edges()
		if tid.is_empty():
			tid = "_none"
		if not by_id.has(tid):
			order.append(tid)
			by_id[tid] = {
				"target_id": "" if tid == "_none" else tid,
				"final_damage": 0,
				"hits": 0,
			}
		var agg: Dictionary = by_id[tid] as Dictionary
		agg["final_damage"] = int(agg.get("final_damage", 0)) + int(entry.get("final_damage", 0))
		if bool(entry.get("hit", false)):
			agg["hits"] = int(agg.get("hits", 0)) + 1
	var out: Array[Dictionary] = []
	for tid_key: String in order:
		if tid_key == "_none":
			continue
		out.append((by_id[tid_key] as Dictionary).duplicate(true))
	return out


func _resolve_bless(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	scaling: Dictionary,
	result: Dictionary
) -> void:
	var caster_id: String = _extract_caster_id(caster)
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var max_targets: int = maxi(1, int(scaling.get("max_targets", 3)))
	var affected: Array[String] = []
	var fallback_target: Dictionary = caster.duplicate(true)
	var candidate_targets: Array[Dictionary] = targets
	if candidate_targets.is_empty():
		var fallback_arr: Array[Dictionary] = []
		fallback_arr.append(fallback_target)
		candidate_targets = fallback_arr
	for i: int in range(mini(max_targets, candidate_targets.size())):
		var target: Dictionary = candidate_targets[i]
		var target_id: String = _extract_caster_id(target)
		if target_id.is_empty():
			continue
		affected.append(target_id)
		if effect_manager != null:
			effect_manager.call("add_effect", target_id, {
				"name": "Bless",
				"source_id": caster_id,
				"target_id": target_id,
				"duration_type": "concentration",
				"owner_turn_id": caster_id,
				"concentration": true,
				"skip_concentration_clear": true,
				"modifiers": {
					"attack_bonus_dice": "1d4",
					"save_bonus_dice": "1d4",
					"stack_key": "bless_%s" % caster_id,
				},
			})
	result["max_targets"] = max_targets
	result["affected_targets"] = affected
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：最多影响 %d 个目标（已附加 %d）[/color]" % [
		_extract_actor_name(caster),
		str(spell.get("name", "Bless")),
		max_targets,
		affected.size(),
	]


func _resolve_shield_of_faith(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	result: Dictionary
) -> void:
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var caster_id: String = _extract_caster_id(caster)
	var target: Dictionary = caster
	if not targets.is_empty():
		target = targets[0]
	var target_id: String = _extract_caster_id(target)
	if effect_manager != null and not target_id.is_empty():
		effect_manager.call("add_effect", target_id, {
			"name": "Shield of Faith",
			"source_id": caster_id,
			"target_id": target_id,
			"duration_type": "concentration",
			"owner_turn_id": caster_id,
			"concentration": true,
			"skip_concentration_clear": true,
			"modifiers": {
				"ac_bonus": 2,
				"stack_key": "shield_of_faith_%s" % caster_id,
			},
		})
	result["affected_targets"] = [target_id]
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%s 获得 +2 AC（专注）[/color]" % [
		_extract_actor_name(caster),
		str(spell.get("name", "Shield of Faith")),
		_extract_actor_name(target),
	]


func _resolve_spirit_guardians(
	caster: Dictionary,
	spell: Dictionary,
	scaling: Dictionary,
	context: Dictionary,
	result: Dictionary
) -> void:
	var caster_id: String = _extract_caster_id(caster)
	var caster_grid: Vector2i = _extract_grid_from_context_or_actor(context, caster)
	var zone_id: String = "zone_%d" % (_zone_counter + 1)
	_zone_counter += 1
	var damage_type: String = str(context.get("damage_type", "radiant")).strip_edges().to_lower()
	if damage_type.is_empty():
		damage_type = "radiant"
	var zone: Dictionary = {
		"id": zone_id,
		"name": str(spell.get("name", "Spirit Guardians")),
		"spell_id": "spirit_guardians",
		"source_id": caster_id,
		"source_name": _extract_actor_name(caster),
		"source_faction": str(caster.get("faction", "")).strip_edges().to_lower(),
		"center_grid": caster_grid,
		"radius_ft": 15,
		"concentration": true,
		"save_ability": "wis",
		"save_dc": _get_spell_save_dc(caster),
		"damage_dice": str(scaling.get("scaled_dice", "3d8")),
		"damage_type": damage_type,
		"half_on_save": true,
		"hostile_speed_multiplier": 0.5,
		"active": true,
		"triggered_round_targets": {},
	}
	_persistent_zones.append(zone.duplicate(true))
	result["persistent_zone"] = zone.duplicate(true)
	result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：在 %s 建立 15ft 持续灵体区域（%s）[/color]" % [
		_extract_actor_name(caster),
		str(spell.get("name", "Spirit Guardians")),
		str(caster_grid),
		str(zone.get("damage_dice", "3d8")),
	]


func _resolve_generic_spell(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	scaling: Dictionary,
	effect_type: String,
	result: Dictionary,
	context: Dictionary = {}
) -> void:
	var caster_name: String = _extract_actor_name(caster)
	var spell_name: String = str(spell.get("name", str(spell.get("id", "法术"))))
	var scaled_dice: String = str(scaling.get("scaled_dice", str(spell.get("damage_formula", "")))).strip_edges().to_lower()
	var damage_type: String = str(spell.get("damage_type", "")).strip_edges().to_lower()
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var rules: Node = get_node_or_null("/root/Rules5r")
	var twinned_enabled: bool = bool(context.get("twinned", false))
	var empowered_bonus: int = maxi(0, int(context.get("empowered_bonus_damage", 0)))

	match effect_type:
		"heal":
			var heal_formula: String = _inject_spellcasting_mod(scaled_dice, caster)
			var heal_targets: Array[Dictionary] = []
			if targets.is_empty():
				heal_targets.append(caster.duplicate(true))
			elif targets.size() == 1:
				heal_targets.append(targets[0])
			elif twinned_enabled:
				heal_targets.append(targets[0])
				heal_targets.append(targets[1])
			else:
				for heal_t: Dictionary in targets:
					heal_targets.append(heal_t)
			var per_heal_results: Array[Dictionary] = []
			var total_heal: int = 0
			for heal_target: Dictionary in heal_targets:
				var heal_roll: Dictionary = {}
				var heal_amount_single: int = 0
				if heal_formula.is_valid_int():
					heal_amount_single = maxi(1, int(heal_formula))
				elif not heal_formula.is_empty() and dice != null:
					heal_roll = dice.call("roll", heal_formula, "normal", caster_name, "%s 治疗" % spell_name) as Dictionary
					heal_amount_single = maxi(1, int(heal_roll.get("total", 0)))
				total_heal += heal_amount_single
				per_heal_results.append({
					"target_id": _extract_caster_id(heal_target),
					"heal_amount": heal_amount_single,
					"roll": heal_roll.duplicate(true),
				})
			result["heal_amount"] = total_heal
			if per_heal_results.size() > 1:
				result["per_target_results"] = per_heal_results
			result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：治疗 [b]%d[/b] HP%s[/color]" % [
				caster_name,
				spell_name,
				total_heal,
				" (多目标)" if per_heal_results.size() > 1 else "",
			]

		"temp_hp":
			var temp_formula: String = str(spell.get("temp_hp_formula", scaled_dice)).strip_edges().to_lower()
			var temp_targets: Array[Dictionary] = []
			if targets.is_empty():
				temp_targets.append(caster.duplicate(true))
			else:
				temp_targets.append(targets[0])
				if twinned_enabled and targets.size() > 1:
					temp_targets.append(targets[1])
			var per_temp_results: Array[Dictionary] = []
			var temp_amount_total: int = 0
			for temp_target: Dictionary in temp_targets:
				var temp_amount_single: int = 0
				if temp_formula.is_valid_int():
					temp_amount_single = maxi(1, int(temp_formula))
				elif not temp_formula.is_empty():
					temp_amount_single = maxi(1, _roll_formula_total(temp_formula, caster_name, "%s 临时生命" % spell_name))
				temp_amount_total += temp_amount_single
				per_temp_results.append({
					"target_id": _extract_caster_id(temp_target),
					"temp_hp_amount": temp_amount_single,
				})
			result["temp_hp_amount"] = temp_amount_total
			if per_temp_results.size() > 1:
				result["per_target_results"] = per_temp_results
			var eff_mods_thp: Variant = spell.get("effect_modifiers", {})
			if typeof(eff_mods_thp) == TYPE_DICTIONARY and not (eff_mods_thp as Dictionary).is_empty():
				_apply_spell_effect_modifiers(caster, targets, spell, eff_mods_thp as Dictionary, result)
			result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：获得 [b]%d[/b] 点临时生命%s[/color]" % [
				caster_name,
				spell_name,
				temp_amount_total,
				" (双生)" if per_temp_results.size() > 1 else "",
			]

		"auto_hit":
			var auto_targets: Array[Dictionary] = []
			if targets.is_empty():
				auto_targets.append({})
			else:
				auto_targets.append(targets[0])
				if twinned_enabled and targets.size() > 1:
					auto_targets.append(targets[1])
			var auto_total_damage: int = 0
			var auto_per_target: Array[Dictionary] = []
			for auto_target: Dictionary in auto_targets:
				var auto_raw: int = int(scaled_dice) if scaled_dice.is_valid_int() else _roll_formula_total(scaled_dice, caster_name, "%s 伤害" % spell_name)
				var auto_final: int = _apply_damage_modifiers(rules, auto_raw, damage_type, auto_target)
				auto_final = _apply_empowered_bonus(auto_final, empowered_bonus)
				auto_total_damage += auto_final
				auto_per_target.append({
					"target_id": _extract_caster_id(auto_target),
					"final_damage": auto_final,
				})
			result["hit"] = true
			result["final_damage"] = auto_total_damage
			if auto_per_target.size() > 1:
				result["per_target_results"] = auto_per_target
			result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：必中造成 [b]%d[/b] %s 伤害%s[/color]" % [
				caster_name,
				spell_name,
				auto_total_damage,
				damage_type,
				" (双生)" if auto_per_target.size() > 1 else "",
			]

		"attack":
			var attack_targets: Array[Dictionary] = []
			if targets.is_empty():
				attack_targets.append({})
			else:
				attack_targets.append(targets[0])
				if twinned_enabled and targets.size() > 1:
					attack_targets.append(targets[1])
			var spell_attack_bonus: int = _get_spell_attack_bonus(caster)
			var atk_formula: String = _build_attack_formula(1, spell_attack_bonus)
			var attack_per_target: Array[Dictionary] = []
			var first_attack_roll: Dictionary = {}
			var first_hit: bool = false
			var first_final_damage: int = 0
			var total_attack_damage: int = 0
			for i: int in range(attack_targets.size()):
				var target: Dictionary = attack_targets[i]
				var atk_roll: Dictionary = dice.call("roll", atk_formula, "normal", caster_name, "%s 攻击" % spell_name) as Dictionary if dice != null else {}
				var atk_total: int = int(atk_roll.get("total", 0))
				var target_ac: int = int(target.get("ac", 10))
				var hit: bool = bool(atk_roll.get("is_crit", false)) or atk_total >= target_ac
				if bool(atk_roll.get("is_fumble", false)):
					hit = false
				var final_damage: int = 0
				if hit:
					var dmg_formula: String = scaled_dice
					if bool(atk_roll.get("is_crit", false)):
						dmg_formula = str(rules.call("double_dice_formula", scaled_dice)) if rules != null else scaled_dice
					var raw_damage: int = int(dmg_formula) if dmg_formula.is_valid_int() else _roll_formula_total(dmg_formula, caster_name, "%s 伤害" % spell_name)
					final_damage = _apply_damage_modifiers(rules, raw_damage, damage_type, target)
					final_damage = _apply_empowered_bonus(final_damage, empowered_bonus)
				total_attack_damage += final_damage
				attack_per_target.append({
					"target_id": _extract_caster_id(target),
					"hit": hit,
					"attack_roll": atk_roll.duplicate(true),
					"target_ac": target_ac,
					"final_damage": final_damage,
				})
				if i == 0:
					first_attack_roll = atk_roll.duplicate(true)
					first_hit = hit
					first_final_damage = final_damage
			var atk_cond: String = str(spell.get("apply_condition", "")).strip_edges().to_lower()
			if not atk_cond.is_empty() and first_hit:
				result["apply_condition"] = atk_cond
			var atk_mods: Variant = spell.get("effect_modifiers", {})
			if typeof(atk_mods) == TYPE_DICTIONARY and not (atk_mods as Dictionary).is_empty() and first_hit:
				_apply_spell_effect_modifiers(caster, targets, spell, atk_mods as Dictionary, result)
			result["hit"] = first_hit
			result["attack_roll"] = first_attack_roll
			result["final_damage"] = total_attack_damage if attack_per_target.size() > 1 else first_final_damage
			if attack_per_target.size() > 1:
				result["per_target_results"] = attack_per_target
			var first_target_ac: int = int((attack_per_target[0] as Dictionary).get("target_ac", 10))
			var first_total: int = int((first_attack_roll.get("total", 0)))
			result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：攻击 %d vs AC %d -> %s%s[/color]" % [
				caster_name,
				spell_name,
				first_total,
				first_target_ac,
				"命中 %d 点伤害" % first_final_damage if first_hit else "失手",
				" (双生总伤害 %d)" % total_attack_damage if attack_per_target.size() > 1 else "",
			]

		"save_single":
			var save_ability: String = str(spell.get("save_ability", "wis")).strip_edges().to_lower()
			var save_dc: int = _get_spell_save_dc(caster)
			var save_targets: Array[Dictionary] = []
			if targets.is_empty():
				save_targets.append({})
			elif targets.size() == 1:
				save_targets.append(targets[0])
			elif twinned_enabled:
				save_targets.append(targets[0])
				save_targets.append(targets[1])
			else:
				for save_t: Dictionary in targets:
					save_targets.append(save_t)
			var per_single_results: Array[Dictionary] = []
			var total_single_damage: int = 0
			var first_save_res: Dictionary = {}
			var first_saved: bool = true
			var first_final_damage: int = 0
			for i: int in range(save_targets.size()):
				var single_target: Dictionary = save_targets[i]
				var save_res: Dictionary = {}
				if rules != null and not single_target.is_empty():
					save_res = rules.call("roll_saving_throw", single_target, save_ability, save_dc, {
						"target_id": _extract_caster_id(single_target),
						"target_grid": _extract_grid(single_target),
						"target_faction": str(single_target.get("faction", "")),
					}) as Dictionary
				var saved: bool = bool(save_res.get("saved", false))
				var raw_damage_single: int = 0
				if not scaled_dice.is_empty():
					raw_damage_single = int(scaled_dice) if scaled_dice.is_valid_int() else _roll_formula_total(scaled_dice, caster_name, "%s 伤害" % spell_name)
				var post_save_damage: int = raw_damage_single
				var half_single: bool = bool(spell.get("half_on_save", false))
				var has_ev_single: bool = (save_ability == "dex") and half_single and rules != null and bool(rules.call("actor_has_evasion", single_target))
				if has_ev_single:
					post_save_damage = 0 if saved else floori(float(raw_damage_single) / 2.0)
				elif saved:
					post_save_damage = floori(float(raw_damage_single) / 2.0) if half_single else 0
				var final_damage_single: int = _apply_damage_modifiers(rules, post_save_damage, damage_type, single_target)
				# Empowered bonus once for the whole cast (first damaging target), not per twin/multi target.
				if i == 0:
					final_damage_single = _apply_empowered_bonus(final_damage_single, empowered_bonus)
				total_single_damage += final_damage_single
				var entry: Dictionary = {
					"target_id": _extract_caster_id(single_target),
					"saved": saved,
					"save_result": save_res.duplicate(true),
					"final_damage": final_damage_single,
				}
				var single_cond: String = str(spell.get("apply_condition", "")).strip_edges().to_lower()
				if (not saved) and not single_cond.is_empty():
					entry["apply_condition"] = single_cond
				per_single_results.append(entry)
				if i == 0:
					first_save_res = save_res.duplicate(true)
					first_saved = saved
					first_final_damage = final_damage_single

			if per_single_results.size() > 1:
				result["per_target_results"] = per_single_results
			var first_cond: String = str((per_single_results[0] as Dictionary).get("apply_condition", "")).strip_edges().to_lower()
			if (not first_saved) and not first_cond.is_empty() and per_single_results.size() <= 1:
				result["apply_condition"] = first_cond
			result["save_result"] = first_save_res
			result["final_damage"] = total_single_damage if per_single_results.size() > 1 else first_final_damage
			result["hit"] = not first_saved
			if not first_cond.is_empty() and first_final_damage == 0:
				result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%s 豁免 -> %s%s[/color]" % [
					caster_name,
					spell_name,
					save_ability.to_upper(),
					"豁免成功" if first_saved else ("施加状态 [%s]" % first_cond),
					" (多目标)" if per_single_results.size() > 1 else "",
				]
			else:
				result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：%s 豁免 -> %d 点%s伤害%s[/color]" % [
					caster_name,
					spell_name,
					save_ability.to_upper(),
					first_final_damage,
					damage_type,
					" (多目标总伤害 %d)" % total_single_damage if per_single_results.size() > 1 else "",
				]

		"save_aoe":
			var save_ability_aoe: String = str(spell.get("save_ability", "dex")).strip_edges().to_lower()
			var save_dc_aoe: int = _get_spell_save_dc(caster)
			if targets.is_empty():
				result["trigger_aoe"] = true
				result["aoe_preset"] = {
					"shape": str(spell.get("aoe_shape", "sphere")),
					"size_ft": int(spell.get("aoe_size_ft", 20)),
					"spell_name": spell_name,
					"save_ability": save_ability_aoe,
					"save_dc": save_dc_aoe,
					"damage_formula": scaled_dice,
					"damage_type": damage_type,
					"half_on_save": bool(spell.get("half_on_save", true)),
				}
				if bool(context.get("careful_spell", false)):
					result["aoe_preset"]["careful_ally_ids"] = (context.get("careful_ally_ids", []) as Array).duplicate(true)
				result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：进入 AoE 预览[/color]" % [caster_name, spell_name]
			else:
				var per_target_results: Array[Dictionary] = []
				var total_damage: int = 0
				var aoe_cond: String = str(spell.get("apply_condition", "")).strip_edges().to_lower()
				var careful_allies: Dictionary = {}
				if bool(context.get("careful_spell", false)) and typeof(context.get("careful_ally_ids", [])) == TYPE_ARRAY:
					for ally_id_var: Variant in context.get("careful_ally_ids", []) as Array:
						var ally_id: String = str(ally_id_var).strip_edges()
						if not ally_id.is_empty():
							careful_allies[ally_id] = true
				for target_entry: Dictionary in targets:
					var target_entry_id: String = _extract_caster_id(target_entry)
					var careful_protected: bool = careful_allies.has(target_entry_id)
					var save_res_aoe: Dictionary = rules.call("roll_saving_throw", target_entry, save_ability_aoe, save_dc_aoe, {
						"target_id": target_entry_id,
						"target_grid": _extract_grid(target_entry),
						"target_faction": str(target_entry.get("faction", "")),
					}) as Dictionary if rules != null else {}
					var saved_aoe: bool = bool(save_res_aoe.get("saved", false))
					var raw_damage_aoe: int = int(scaled_dice) if scaled_dice.is_valid_int() else _roll_formula_total(scaled_dice, caster_name, "%s 范围伤害" % spell_name)
					var post_save_aoe: int = raw_damage_aoe
					var half_aoe: bool = bool(spell.get("half_on_save", true))
					var has_ev_aoe: bool = (save_ability_aoe == "dex") and half_aoe and rules != null and bool(rules.call("actor_has_evasion", target_entry))
					if careful_protected:
						post_save_aoe = 0
						saved_aoe = true
					elif has_ev_aoe:
						post_save_aoe = 0 if saved_aoe else floori(float(raw_damage_aoe) / 2.0)
					elif saved_aoe:
						post_save_aoe = floori(float(raw_damage_aoe) / 2.0) if half_aoe else 0
					var final_damage_aoe: int = _apply_damage_modifiers(rules, post_save_aoe, damage_type, target_entry)
					final_damage_aoe = _apply_empowered_bonus(final_damage_aoe, empowered_bonus)
					total_damage += final_damage_aoe
					var entry_res: Dictionary = {
						"target_id": target_entry_id,
						"saved": saved_aoe,
						"save_result": save_res_aoe.duplicate(true),
						"final_damage": final_damage_aoe,
					}
					if careful_protected:
						entry_res["careful_protected"] = true
					if (not saved_aoe) and not aoe_cond.is_empty():
						entry_res["apply_condition"] = aoe_cond
					per_target_results.append(entry_res)
				result["per_target_results"] = per_target_results
				result["final_damage"] = total_damage
				if not aoe_cond.is_empty() and total_damage == 0:
					result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：范围内 %d 个目标检定 [%s][/color]" % [
						caster_name,
						spell_name,
						per_target_results.size(),
						aoe_cond,
					]
				else:
					result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：范围内总伤害 %d[/color]" % [
						caster_name,
						spell_name,
						total_damage,
					]

		_:
			var eff_mods: Variant = spell.get("effect_modifiers", {})
			var applied_any: bool = false
			if typeof(eff_mods) == TYPE_DICTIONARY and not (eff_mods as Dictionary).is_empty():
				_apply_spell_effect_modifiers(caster, targets, spell, eff_mods as Dictionary, result)
				applied_any = true
			var aura_cfg: Variant = spell.get("aura_config", {})
			if typeof(aura_cfg) == TYPE_DICTIONARY and not (aura_cfg as Dictionary).is_empty():
				var acfg: Dictionary = (aura_cfg as Dictionary).duplicate(true)
				var cid: String = _extract_caster_id(caster)
				acfg["id"] = "%s_%s" % [str(spell.get("id", "aura")), cid]
				acfg["name"] = spell_name
				acfg["source_id"] = cid
				acfg["source_faction"] = str(caster.get("faction", "pc")).strip_edges().to_lower()
				acfg["source_grid"] = _extract_grid(caster)
				acfg["active"] = true
				var reg_aura: Dictionary = register_aura(acfg)
				result["aura"] = reg_aura.duplicate(true)
				applied_any = true
			if applied_any:
				result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s：已施加增益/光环效果[/color]" % [caster_name, spell_name]
			else:
				result["summary_bbcode"] = "[color=#BB8FCE][%s] 施放 %s[/color]" % [caster_name, spell_name]


func _apply_spell_effect_modifiers(
	caster: Dictionary,
	targets: Array[Dictionary],
	spell: Dictionary,
	modifiers: Dictionary,
	result: Dictionary
) -> void:
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	if effect_manager == null:
		return
	var caster_id: String = _extract_caster_id(caster)
	var target: Dictionary = targets[0] if not targets.is_empty() else caster
	var target_id: String = _extract_caster_id(target)
	if target_id.is_empty():
		target_id = caster_id
	if target_id.is_empty():
		return
	var mods_copy: Dictionary = modifiers.duplicate(true)
	var spell_id: String = str(spell.get("id", "spell")).strip_edges().to_lower()
	if not mods_copy.has("stack_key"):
		mods_copy["stack_key"] = "%s_%s" % [spell_id, caster_id]
	var is_conc: bool = bool(spell.get("concentration", false))
	effect_manager.call("add_effect", target_id, {
		"name": str(spell.get("name", spell_id)),
		"source_id": caster_id,
		"target_id": target_id,
		"duration_type": "concentration" if is_conc else "rounds",
		"rounds_remaining": 10,
		"owner_turn_id": caster_id,
		"concentration": is_conc,
		"skip_concentration_clear": true,
		"modifiers": mods_copy,
	})
	result["affected_targets"] = [target_id]


func _replace_concentration(source_id: String, effect_manager: Node) -> Array[String]:
	var clean_source: String = source_id.strip_edges()
	var dropped: Array[String] = []
	if clean_source.is_empty():
		return dropped

	if effect_manager != null:
		var effect_names: Array = effect_manager.call("get_concentration_effect_names", clean_source) as Array
		for name_var: Variant in effect_names:
			var effect_name: String = str(name_var).strip_edges()
			if effect_name.is_empty() or dropped.has(effect_name):
				continue
			dropped.append(effect_name)
		effect_manager.call("clear_concentration", clean_source)

	for zone: Dictionary in _persistent_zones:
		if str(zone.get("source_id", "")).strip_edges() != clean_source:
			continue
		if bool(zone.get("concentration", false)):
			var zone_name: String = str(zone.get("name", "Persistent Zone"))
			if not zone_name.is_empty() and not dropped.has(zone_name):
				dropped.append(zone_name)
	unregister_persistent_zones_by_source(clean_source, true)

	for aura: Dictionary in _auras:
		if str(aura.get("source_id", "")).strip_edges() != clean_source:
			continue
		if bool(aura.get("concentration", false)):
			var aura_name: String = str(aura.get("name", "Aura"))
			if not aura_name.is_empty() and not dropped.has(aura_name):
				dropped.append(aura_name)
	unregister_auras_by_source(clean_source, true)
	return dropped


func _extract_caster_id(caster: Dictionary) -> String:
	var val: String = str(caster.get("instance_id", caster.get("id", ""))).strip_edges()
	return val


func _extract_actor_name(actor: Dictionary) -> String:
	var fallback: String = _extract_caster_id(actor)
	if fallback.is_empty():
		fallback = "单位"
	return str(actor.get("name", fallback))


func _is_caster_incapacitated(caster: Dictionary) -> bool:
	var hp_val: int = int(caster.get("hp", caster.get("hp_current", 1)))
	if hp_val <= 0:
		return true
	var conditions: Array[String] = _extract_string_array(caster.get("conditions", []))
	for cond: String in conditions:
		if INCAPACITATED_CONDITIONS.has(cond):
			return true
	return false


func _is_caster_silenced(caster: Dictionary) -> bool:
	var conditions: Array[String] = _extract_string_array(caster.get("conditions", []))
	return conditions.has("silenced") or conditions.has("silence")


func _is_caster_in_silence_zone(caster: Dictionary, context: Dictionary = {}) -> bool:
	var caster_grid: Vector2i = _extract_grid_from_context_or_actor(context, caster)
	return is_grid_in_silence_zone(caster_grid)


func _spell_has_verbal_component(spell: Dictionary) -> bool:
	if not spell.has("components") or typeof(spell["components"]) != TYPE_ARRAY:
		return true
	var components: Array = spell["components"] as Array
	if components.is_empty():
		return true
	for comp_var: Variant in components:
		if str(comp_var).strip_edges().to_upper() == "V":
			return true
	return false


func _apply_empowered_bonus(base_damage: int, bonus: int) -> int:
	var dmg: int = maxi(0, base_damage)
	var extra: int = maxi(0, bonus)
	if dmg <= 0 or extra <= 0:
		return dmg
	return dmg + extra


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


func _get_slot_remaining(caster: Dictionary, slot_level: int) -> int:
	var slots: Dictionary = caster.get("spell_slots", {}) as Dictionary
	if slots.is_empty():
		return 0
	for key_var: Variant in slots.keys():
		if int(str(key_var)) != slot_level:
			continue
		var slot_variant: Variant = slots[key_var]
		return _slot_variant_remaining(slot_variant)
	return 0


func _consume_spell_slot(caster: Dictionary, slot_level: int) -> bool:
	var slots: Dictionary = (caster.get("spell_slots", {}) as Dictionary).duplicate(true)
	if slots.is_empty():
		return false
	for key_var: Variant in slots.keys():
		if int(str(key_var)) != slot_level:
			continue
		var slot_variant: Variant = slots[key_var]
		var rem: int = _slot_variant_remaining(slot_variant)
		if rem <= 0:
			return false
		var max_v: int = _slot_variant_max(slot_variant)
		var updated_slot: Dictionary = {
			"max": max_v,
			"remaining": rem - 1,
		}
		if typeof(slot_variant) == TYPE_DICTIONARY and (slot_variant as Dictionary).has("current"):
			updated_slot["current"] = rem - 1
		slots[key_var] = updated_slot
		caster["spell_slots"] = slots
		return true
	return false


func _slot_variant_remaining(slot_variant: Variant) -> int:
	if typeof(slot_variant) == TYPE_DICTIONARY:
		var d: Dictionary = slot_variant as Dictionary
		if d.has("current"):
			return maxi(0, int(d["current"]))
		if d.has("remaining"):
			return maxi(0, int(d["remaining"]))
		return maxi(0, int(d.get("max", 0)))
	if typeof(slot_variant) == TYPE_INT or typeof(slot_variant) == TYPE_FLOAT:
		return maxi(0, int(slot_variant))
	if typeof(slot_variant) == TYPE_STRING:
		var parts: PackedStringArray = str(slot_variant).split("/")
		if parts.size() == 2:
			return maxi(0, int(parts[0]))
		return maxi(0, int(slot_variant))
	return 0


func _slot_variant_max(slot_variant: Variant) -> int:
	if typeof(slot_variant) == TYPE_DICTIONARY:
		var d: Dictionary = slot_variant as Dictionary
		if d.has("max"):
			return maxi(0, int(d["max"]))
		if d.has("current"):
			return maxi(0, int(d["current"]))
		return maxi(0, int(d.get("remaining", 0)))
	if typeof(slot_variant) == TYPE_INT or typeof(slot_variant) == TYPE_FLOAT:
		return maxi(0, int(slot_variant))
	if typeof(slot_variant) == TYPE_STRING:
		var parts: PackedStringArray = str(slot_variant).split("/")
		if parts.size() == 2:
			return maxi(0, int(parts[1]))
		return maxi(0, int(slot_variant))
	return 0


func _resolve_spell(spell_id_or_dict: Variant) -> Dictionary:
	if typeof(spell_id_or_dict) == TYPE_DICTIONARY:
		return (spell_id_or_dict as Dictionary).duplicate(true)
	if typeof(spell_id_or_dict) != TYPE_STRING:
		return {}
	var spell_id: String = str(spell_id_or_dict).strip_edges().to_lower()
	if spell_id.is_empty():
		return {}
	var compendium: Node = get_node_or_null("/root/Compendium5r")
	if compendium != null:
		var from_compendium: Dictionary = compendium.call("get_spell", spell_id) as Dictionary
		if not from_compendium.is_empty():
			return from_compendium
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules != null:
		return rules.call("get_spell", spell_id) as Dictionary
	return {}


func _to_dictionary_array(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func _get_cantrip_damage_multiplier(caster_level: int) -> int:
	var lv: int = maxi(1, caster_level)
	if lv >= 17:
		return 4
	if lv >= 11:
		return 3
	if lv >= 5:
		return 2
	return 1


func _scale_formula_first_dice(formula: String, multiplier: int) -> String:
	var clean: String = formula.replace(" ", "").to_lower()
	if multiplier <= 1:
		return clean
	var m: RegExMatch = _dice_term_regex.search(clean)
	if m == null:
		return clean
	var count_str: String = m.get_string(1)
	var sides_str: String = m.get_string(2)
	var count: int = 1 if count_str.is_empty() else int(count_str)
	var start_idx: int = m.get_start()
	var end_idx: int = m.get_end()
	var scaled_term: String = "%dd%s" % [count * multiplier, sides_str]
	return clean.substr(0, start_idx) + scaled_term + clean.substr(end_idx)


func _multiply_dice_formula(formula: String, multiplier: int) -> String:
	var clean: String = formula.replace(" ", "").to_lower()
	if multiplier <= 0 or clean.is_empty():
		return ""
	if multiplier == 1:
		return clean
	var matches: Array[RegExMatch] = _dice_term_regex.search_all(clean)
	if matches.is_empty():
		return clean
	var out: String = ""
	var cursor: int = 0
	for m: RegExMatch in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		out += clean.substr(cursor, start_idx - cursor)
		var count_str: String = m.get_string(1)
		var sides_str: String = m.get_string(2)
		var count: int = 1 if count_str.is_empty() else int(count_str)
		out += "%dd%s" % [count * multiplier, sides_str]
		cursor = end_idx
	out += clean.substr(cursor)
	return out


func _merge_upcast_into_base(base_formula: String, upcast_dice: String, levels_above: int) -> String:
	var base_clean: String = base_formula.replace(" ", "").to_lower()
	var upcast_clean: String = upcast_dice.replace(" ", "").to_lower()
	if levels_above <= 0 or base_clean.is_empty() or upcast_clean.is_empty():
		return ""
	var base_match: RegExMatch = _dice_term_regex.search(base_clean)
	var upcast_match: RegExMatch = _dice_term_regex.search(upcast_clean)
	if base_match == null or upcast_match == null:
		return ""
	if base_match.get_start() != 0:
		return ""
	if upcast_match.get_start() != 0 or upcast_match.get_end() != upcast_clean.length():
		return ""
	var base_count_str: String = base_match.get_string(1)
	var base_sides: String = base_match.get_string(2)
	var base_suffix: String = base_clean.substr(base_match.get_end())
	var upcast_count_str: String = upcast_match.get_string(1)
	var upcast_sides: String = upcast_match.get_string(2)
	if base_sides != upcast_sides:
		return ""
	var base_count: int = 1 if base_count_str.is_empty() else int(base_count_str)
	var upcast_count: int = 1 if upcast_count_str.is_empty() else int(upcast_count_str)
	var merged_count: int = base_count + upcast_count * levels_above
	return "%dd%s%s" % [merged_count, base_sides, base_suffix]


func _append_formula(base: String, extra: String) -> String:
	var clean_base: String = base.strip_edges().to_lower()
	var clean_extra: String = extra.strip_edges().to_lower()
	if clean_base.is_empty():
		return clean_extra
	if clean_extra.is_empty():
		return clean_base
	if clean_extra.begins_with("-"):
		return clean_base + clean_extra
	return clean_base + "+" + clean_extra


func _inject_spellcasting_mod(formula: String, caster: Dictionary) -> String:
	var clean: String = formula.strip_edges().to_lower()
	var mod: int = _get_spellcasting_modifier(caster)
	clean = clean.replace("+mod", "+%d" % mod if mod >= 0 else str(mod))
	clean = clean.replace("mod", str(mod))
	return clean


func _get_spellcasting_modifier(caster: Dictionary) -> int:
	if caster.has("spellcasting_mod"):
		return int(caster.get("spellcasting_mod", 0))
	var ability_key: String = str(caster.get("spellcasting_ability", "int")).strip_edges().to_lower()
	var abilities: Dictionary = caster.get("abilities", {}) as Dictionary
	var score: int = int(abilities.get(ability_key, 10))
	return CharacterData.get_ability_modifier(score)


func _get_spell_save_dc(caster: Dictionary) -> int:
	if caster.has("spell_save_dc"):
		return int(caster.get("spell_save_dc", 10))
	return 8 + int(caster.get("proficiency_bonus", 2)) + _get_spellcasting_modifier(caster)


func _get_spell_attack_bonus(caster: Dictionary) -> int:
	if caster.has("spell_attack_bonus"):
		return int(caster.get("spell_attack_bonus", 0))
	return int(caster.get("proficiency_bonus", 2)) + _get_spellcasting_modifier(caster)


func _build_attack_formula(d20_count: int, modifier: int) -> String:
	var out: String = "%dd20" % maxi(1, d20_count)
	if modifier > 0:
		out += "+%d" % modifier
	elif modifier < 0:
		out += "%d" % modifier
	return out


func _roll_formula_total(formula: String, roller: String, label: String) -> int:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	if dice == null:
		return 0
	var roll_res: Dictionary = dice.call("roll", formula, "normal", roller, label) as Dictionary
	return maxi(0, int(roll_res.get("total", 0)))


func _apply_damage_modifiers(rules: Node, raw_damage: int, damage_type: String, target: Dictionary) -> int:
	if rules == null:
		return maxi(0, raw_damage)
	var res: Dictionary = rules.call(
		"apply_damage_modifiers",
		raw_damage,
		damage_type,
		_extract_string_array(target.get("damage_resistances", [])),
		_extract_string_array(target.get("damage_immunities", [])),
		_extract_string_array(target.get("damage_vulnerabilities", [])),
		_extract_string_array(target.get("conditions", []))
	) as Dictionary
	return maxi(0, int(res.get("final_damage", raw_damage)))


func _extract_grid(actor: Dictionary) -> Vector2i:
	if actor.has("grid_pos") and actor["grid_pos"] is Vector2i:
		return actor["grid_pos"] as Vector2i
	if actor.has("grid_x") and actor.has("grid_y"):
		return Vector2i(int(actor.get("grid_x", 0)), int(actor.get("grid_y", 0)))
	return Vector2i.ZERO


func _extract_grid_from_context_or_actor(context: Dictionary, actor: Dictionary) -> Vector2i:
	if context.has("caster_grid") and context["caster_grid"] is Vector2i:
		return context["caster_grid"] as Vector2i
	return _extract_grid(actor)


func _extract_zone_cells_from_context(context: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not context.has("zone_cells") or typeof(context["zone_cells"]) != TYPE_ARRAY:
		return out
	for cell_var: Variant in context["zone_cells"] as Array:
		if cell_var is Vector2i:
			out.append(cell_var as Vector2i)
	return out


func _is_grid_inside_zone(zone: Dictionary, grid: Vector2i) -> bool:
	if zone.has("cells") and typeof(zone["cells"]) == TYPE_ARRAY:
		for cell_var: Variant in zone["cells"] as Array:
			if cell_var is Vector2i and (cell_var as Vector2i) == grid:
				return true
	var center_grid: Vector2i = zone.get("center_grid", Vector2i.ZERO) as Vector2i
	var radius_ft: int = maxi(0, int(zone.get("radius_ft", 0)))
	if radius_ft <= 0:
		return grid == center_grid
	return _distance_ft(center_grid, grid) <= radius_ft


func _distance_ft(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) * FEET_PER_TILE


func _zone_trigger_key(actor_id: String, round_number: int) -> String:
	return "%d|%s" % [round_number, actor_id]


func _zone_already_triggered(zone: Dictionary, actor_id: String, round_number: int) -> bool:
	var key: String = _zone_trigger_key(actor_id, round_number)
	var triggered: Dictionary = zone.get("triggered_round_targets", {}) as Dictionary
	return bool(triggered.get(key, false))


func _mark_zone_trigger(zone: Dictionary, zone_index: int, actor_id: String, round_number: int) -> void:
	var key: String = _zone_trigger_key(actor_id, round_number)
	var triggered: Dictionary = (zone.get("triggered_round_targets", {}) as Dictionary).duplicate(true)
	triggered[key] = true
	zone["triggered_round_targets"] = triggered
	_persistent_zones[zone_index] = zone


func _is_actor_hostile_to_zone(actor_faction: String, zone: Dictionary) -> bool:
	var source_faction: String = str(zone.get("source_faction", "")).strip_edges().to_lower()
	if actor_faction.is_empty() or source_faction.is_empty():
		return true
	return actor_faction != source_faction


func _is_aura_applicable(aura: Dictionary, target_id: String, target_grid: Vector2i, target_faction: String) -> bool:
	var source_id: String = str(aura.get("source_id", "")).strip_edges()
	var source_faction: String = str(aura.get("source_faction", "")).strip_edges().to_lower()
	if not source_faction.is_empty() and not target_faction.is_empty() and source_faction != target_faction:
		return false
	var radius_ft: int = int(aura.get("radius_ft", 0))
	var source_grid: Vector2i = aura.get("source_grid", Vector2i.ZERO) as Vector2i
	var active: bool = bool(aura.get("active", true))
	if _aura_source_state.has(source_id):
		var state: Dictionary = _aura_source_state[source_id] as Dictionary
		if state.has("grid") and state["grid"] is Vector2i:
			source_grid = state["grid"] as Vector2i
		active = bool(state.get("active", active))
	if bool(aura.get("requires_conscious", false)) and not active:
		return false
	if radius_ft > 0 and _distance_ft(source_grid, target_grid) > radius_ft:
		return false
	if str(aura.get("aura_type", "")).strip_edges().to_lower() == "aura_of_protection":
		return true
	return true


func _register_aura_source_state(aura: Dictionary) -> void:
	var source_id: String = str(aura.get("source_id", "")).strip_edges()
	if source_id.is_empty():
		return
	_aura_source_state[source_id] = {
		"grid": aura.get("source_grid", Vector2i.ZERO),
		"active": bool(aura.get("active", true)),
	}


func _clone_dictionary_array(raw: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in raw:
		out.append(item.duplicate(true))
	return out
