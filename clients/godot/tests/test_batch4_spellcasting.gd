extends SceneTree

var _failures: Array[String] = []
var _last_spell_result: Dictionary = {}


func _init() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: %s" % msg)


func _set_auto_option(reactions: Node, option_id: String, trigger_type: String = "") -> void:
	reactions.call("set_auto_responder", func(prompt: Dictionary) -> Dictionary:
		if not trigger_type.is_empty() and str(prompt.get("trigger_type", "")) != trigger_type:
			return { "trigger": false }
		return {
			"trigger": true,
			"option_id": option_id,
		}
	)


func _run() -> void:
	var spell_engine: Node = root.get_node("SpellEngine5r")
	var rules: Node = root.get_node("Rules5r")
	var effects: Node = root.get_node("EffectManager")
	var reactions: Node = root.get_node("ReactionManager")
	var bus: Node = root.get_node("ActionBus")
	_assert(spell_engine != null, "SpellEngine5r autoload exists")
	_assert(rules != null, "Rules5r autoload exists")
	_assert(effects != null, "EffectManager autoload exists")
	_assert(reactions != null, "ReactionManager autoload exists")
	_assert(bus != null, "ActionBus autoload exists")
	if spell_engine == null or rules == null or effects == null or reactions == null or bus == null:
		_finish()
		return

	spell_engine.call("clear_all_zones_and_auras")
	reactions.call("clear_pending")
	reactions.call("clear_auto_responder")
	bus.connect("spell_cast_resolved", func(res: Dictionary) -> void:
		_last_spell_result = res.duplicate(true)
	)

	_test_one_slot_per_turn(spell_engine, effects)
	_test_upcast_and_cantrip_scaling(spell_engine, rules)
	_test_concentration_replacement(spell_engine, effects)
	_test_bless_injection(spell_engine, rules, effects)
	_test_spirit_guardians_zone(spell_engine, effects)
	_test_aura_of_protection(spell_engine, rules)
	_test_action_bus_counterspell_2024(spell_engine, reactions, bus)

	_finish()


func _test_one_slot_per_turn(spell_engine: Node, effects: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	effects.call("clear_token_effects", "slot_ally")
	spell_engine.call("reset_turn_spell_state", "slot_caster")
	var caster: Dictionary = {
		"instance_id": "slot_caster",
		"name": "Slot Caster",
		"faction": "pc",
		"level": 7,
		"proficiency_bonus": 3,
		"spellcasting_ability": "wis",
		"abilities": { "wis": 16, "con": 14 },
		"conditions": [],
		"hp": 20,
		"spell_slots": {
			"1": { "max": 4, "remaining": 2 },
			"3": { "max": 3, "remaining": 2 },
		},
	}
	var bless_first: Dictionary = spell_engine.call("cast_spell", caster, "bless", 1, [{
		"instance_id": "slot_ally",
		"name": "Slot Ally",
		"faction": "pc",
	}], {}) as Dictionary
	_assert(bool(bless_first.get("ok", false)), "first slot spell cast succeeds")
	_assert(bool(bless_first.get("slot_consumed", false)), "first slot spell consumes slot")
	_assert(int(((caster.get("spell_slots", {}) as Dictionary).get("1", {}) as Dictionary).get("remaining", -1)) == 1, "slot remaining reduced after cast")
	_assert(bool(spell_engine.call("has_spent_spell_slot_this_turn", "slot_caster")), "slot spent state set for caster")

	var bless_second: Dictionary = spell_engine.call("can_cast_spell", caster, {
		"id": "bless",
		"level": 1,
	}, 1, {}) as Dictionary
	_assert(not bool(bless_second.get("ok", true)), "second slot cast in same turn rejected")
	_assert(str(bless_second.get("reason", "")) == "already_spent_spell_slot_this_turn", "second slot cast rejected by one-slot-per-turn reason")

	var cantrip_ok: Dictionary = spell_engine.call("can_cast_spell", caster, {
		"id": "fire_bolt",
		"level": 0,
	}, 0, {}) as Dictionary
	_assert(bool(cantrip_ok.get("ok", false)), "cantrip still allowed after spending slot this turn")
	_assert(not bool(cantrip_ok.get("consumes_slot", true)), "cantrip does not consume slot")

	var free_cast_ok: Dictionary = spell_engine.call("can_cast_spell", caster, {
		"id": "fireball",
		"level": 3,
	}, 3, { "free_cast": true }) as Dictionary
	_assert(bool(free_cast_ok.get("ok", false)), "free cast is allowed after spending slot this turn")
	_assert(not bool(free_cast_ok.get("consumes_slot", true)), "free cast does not consume slot")

	spell_engine.call("reset_turn_spell_state", "slot_caster")
	_assert(not bool(spell_engine.call("has_spent_spell_slot_this_turn", "slot_caster")), "turn reset clears slot-spent state")
	var bless_new_turn: Dictionary = spell_engine.call("can_cast_spell", caster, {
		"id": "bless",
		"level": 1,
	}, 1, {}) as Dictionary
	_assert(bool(bless_new_turn.get("ok", false)), "new turn allows slot spell again")


func _test_upcast_and_cantrip_scaling(spell_engine: Node, rules: Node) -> void:
	var fireball: Dictionary = rules.call("get_spell", "fireball") as Dictionary
	var cure_wounds: Dictionary = rules.call("get_spell", "cure_wounds") as Dictionary
	var bless: Dictionary = rules.call("get_spell", "bless") as Dictionary
	var fire_bolt: Dictionary = rules.call("get_spell", "fire_bolt") as Dictionary

	var fireball_scale: Dictionary = spell_engine.call("compute_upcast_scaling", fireball, 5, 10) as Dictionary
	_assert(str(fireball_scale.get("scaled_dice", "")) == "10d6", "fireball upcast 3->5 scales to 10d6")

	var cure_scale: Dictionary = spell_engine.call("compute_upcast_scaling", cure_wounds, 2, 10) as Dictionary
	_assert(str(cure_scale.get("scaled_dice", "")).contains("4d8"), "cure_wounds upcast 1->2 adds 2d8 (total includes 4d8)")

	var bless_scale: Dictionary = spell_engine.call("compute_upcast_scaling", bless, 3, 10) as Dictionary
	_assert(int(bless_scale.get("max_targets", 0)) == 5, "bless upcast to 3rd level supports 5 targets")

	var fire_bolt_lv1: Dictionary = spell_engine.call("compute_upcast_scaling", fire_bolt, 0, 1) as Dictionary
	var fire_bolt_lv5: Dictionary = spell_engine.call("compute_upcast_scaling", fire_bolt, 0, 5) as Dictionary
	var fire_bolt_lv11: Dictionary = spell_engine.call("compute_upcast_scaling", fire_bolt, 0, 11) as Dictionary
	var fire_bolt_lv17: Dictionary = spell_engine.call("compute_upcast_scaling", fire_bolt, 0, 17) as Dictionary
	_assert(str(fire_bolt_lv1.get("scaled_dice", "")) == "1d10", "fire_bolt level 1 scales to 1d10")
	_assert(str(fire_bolt_lv5.get("scaled_dice", "")) == "2d10", "fire_bolt level 5 scales to 2d10")
	_assert(str(fire_bolt_lv11.get("scaled_dice", "")) == "3d10", "fire_bolt level 11 scales to 3d10")
	_assert(str(fire_bolt_lv17.get("scaled_dice", "")) == "4d10", "fire_bolt level 17 scales to 4d10")


func _test_concentration_replacement(spell_engine: Node, effects: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	effects.call("clear_token_effects", "conc_ally")
	effects.call("clear_token_effects", "conc_ally2")
	spell_engine.call("reset_turn_spell_state", "conc_caster")
	var caster: Dictionary = {
		"instance_id": "conc_caster",
		"name": "Concentration Caster",
		"faction": "pc",
		"level": 9,
		"spellcasting_ability": "wis",
		"proficiency_bonus": 4,
		"abilities": { "wis": 18, "con": 14 },
		"conditions": [],
		"hp": 40,
		"grid_pos": Vector2i(0, 0),
		"spell_slots": {
			"1": { "max": 4, "remaining": 4 },
			"3": { "max": 3, "remaining": 3 },
		},
	}
	var bless_res: Dictionary = spell_engine.call("cast_spell", caster, "bless", 1, [{
		"instance_id": "conc_ally",
		"name": "Conc Ally",
		"faction": "pc",
	}], {}) as Dictionary
	_assert(bool(bless_res.get("ok", false)), "bless cast succeeds before concentration replacement")
	_assert(bool(effects.call("has_effect", "conc_ally", "bless")), "bless effect exists before replacement")

	spell_engine.call("reset_turn_spell_state", "conc_caster")
	var sg_res: Dictionary = spell_engine.call("cast_spell", caster, "spirit_guardians", 3, [], {
		"caster_grid": Vector2i(0, 0),
		"damage_type": "radiant",
	}) as Dictionary
	_assert(bool(sg_res.get("ok", false)), "spirit_guardians cast succeeds for concentration replacement")
	_assert(not bool(effects.call("has_effect", "conc_ally", "bless")), "new concentration spell clears previous bless effect")
	var dropped_1: Array = sg_res.get("dropped_concentration", []) as Array
	var dropped_has_bless: bool = false
	for item: Variant in dropped_1:
		if str(item).to_lower().contains("bless"):
			dropped_has_bless = true
			break
	_assert(dropped_has_bless, "replacement result includes dropped bless concentration name")
	_assert((spell_engine.call("get_persistent_zones") as Array).size() == 1, "spirit_guardians registers one persistent zone")

	spell_engine.call("reset_turn_spell_state", "conc_caster")
	var sof_res: Dictionary = spell_engine.call("cast_spell", caster, "shield_of_faith", 1, [{
		"instance_id": "conc_ally2",
		"name": "Conc Ally2",
		"faction": "pc",
	}], {}) as Dictionary
	_assert(bool(sof_res.get("ok", false)), "shield_of_faith cast succeeds after spirit_guardians")
	_assert((spell_engine.call("get_persistent_zones") as Array).is_empty(), "concentration replacement removes previous persistent zone")


func _test_bless_injection(spell_engine: Node, rules: Node, effects: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	effects.call("clear_token_effects", "bless_attacker")
	effects.call("clear_token_effects", "bless_saver")
	spell_engine.call("reset_turn_spell_state", "bless_caster")
	var caster: Dictionary = {
		"instance_id": "bless_caster",
		"name": "Bless Caster",
		"faction": "pc",
		"level": 5,
		"spellcasting_ability": "wis",
		"proficiency_bonus": 3,
		"abilities": { "wis": 16, "con": 12 },
		"conditions": [],
		"hp": 30,
		"spell_slots": { "1": { "max": 4, "remaining": 4 } },
	}
	var bless_targets: Array = [
		{ "instance_id": "bless_attacker", "name": "Bless Attacker", "faction": "pc" },
		{ "instance_id": "bless_saver", "name": "Bless Saver", "faction": "pc" },
	]
	var bless_res: Dictionary = spell_engine.call("cast_spell", caster, "bless", 1, bless_targets, {}) as Dictionary
	_assert(bool(bless_res.get("ok", false)), "bless cast succeeds for injection test")
	_assert(bool(effects.call("has_effect", "bless_attacker", "bless")), "bless attacker effect applied")
	_assert(bool(effects.call("has_effect", "bless_saver", "bless")), "bless saver effect applied")

	var attack_res: Dictionary = rules.call("resolve_attack", {
		"instance_id": "bless_attacker",
		"name": "Bless Attacker",
		"conditions": [],
		"abilities": { "str": 10, "dex": 10 },
		"proficiency_bonus": 2,
	}, {
		"instance_id": "bless_target",
		"name": "Bless Target",
		"ac": 18,
		"conditions": [],
	}, {
		"label": "Blessed Attack",
		"roll": "1d20+0",
		"damage": "1d4",
		"damage_type": "slashing",
		"range_ft": 5,
		"ability_mod": 0,
	}, {
		"attacker_id": "bless_attacker",
		"target_id": "bless_target",
		"distance_ft": 5,
	}) as Dictionary
	_assert(str(attack_res.get("summary_bbcode", "")).contains("命中加值"), "Bless injects +1d4 attack bonus into resolve_attack")

	var save_res: Dictionary = rules.call("roll_saving_throw", {
		"instance_id": "bless_saver",
		"name": "Bless Saver",
		"abilities": { "wis": 10 },
		"conditions": [],
		"faction": "pc",
	}, "wis", 20, {
		"target_id": "bless_saver",
		"target_grid": Vector2i.ZERO,
		"target_faction": "pc",
	}) as Dictionary
	_assert((save_res.get("bonus_dice_rolls", []) as Array).size() >= 1, "Bless injects +1d4 into saving throw rolls")
	_assert(int(save_res.get("bonus_dice_total", 0)) >= 1, "Bless saving throw bonus dice contributes to total")


func _test_spirit_guardians_zone(spell_engine: Node, effects: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	spell_engine.call("reset_turn_spell_state", "sg_caster")
	var caster: Dictionary = {
		"instance_id": "sg_caster",
		"name": "SG Caster",
		"faction": "pc",
		"level": 9,
		"spellcasting_ability": "wis",
		"proficiency_bonus": 4,
		"spell_save_dc": 15,
		"abilities": { "wis": 18, "con": 14 },
		"conditions": [],
		"hp": 32,
		"grid_pos": Vector2i(0, 0),
		"spell_slots": { "3": { "max": 3, "remaining": 3 } },
	}
	var sg_cast: Dictionary = spell_engine.call("cast_spell", caster, "spirit_guardians", 3, [], {
		"caster_grid": Vector2i(0, 0),
		"damage_type": "radiant",
	}) as Dictionary
	_assert(bool(sg_cast.get("ok", false)), "spirit_guardians cast succeeds")
	_assert((spell_engine.call("get_persistent_zones") as Array).size() == 1, "spirit_guardians persistent zone exists")

	var enemy: Dictionary = {
		"instance_id": "sg_enemy",
		"name": "SG Enemy",
		"faction": "enemy",
		"abilities": { "wis": 10 },
		"conditions": [],
		"damage_resistances": [],
		"damage_immunities": [],
		"damage_vulnerabilities": [],
	}
	var enter_hits: Array = spell_engine.call(
		"trigger_persistent_zones_for_actor",
		enemy,
		Vector2i(1, 0),
		"enter",
		1
	) as Array
	_assert(enter_hits.size() == 1, "spirit_guardians triggers on enter")
	var same_round_again: Array = spell_engine.call(
		"trigger_persistent_zones_for_actor",
		enemy,
		Vector2i(1, 0),
		"turn_start",
		1
	) as Array
	_assert(same_round_again.is_empty(), "spirit_guardians does not double trigger on same round for same target")
	var next_round_hits: Array = spell_engine.call(
		"trigger_persistent_zones_for_actor",
		enemy,
		Vector2i(1, 0),
		"turn_start",
		2
	) as Array
	_assert(next_round_hits.size() == 1, "spirit_guardians triggers again on next round turn_start")

	effects.call("clear_concentration", "sg_caster")
	_assert((spell_engine.call("get_persistent_zones") as Array).is_empty(), "breaking concentration removes spirit_guardians zone")


func _test_aura_of_protection(spell_engine: Node, rules: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	var paladin_1: Dictionary = spell_engine.call("register_aura", {
		"id": "aura_pal_1",
		"name": "Aura of Protection",
		"source_id": "pal_1",
		"source_faction": "pc",
		"source_grid": Vector2i(0, 0),
		"radius_ft": 10,
		"aura_type": "aura_of_protection",
		"bonus": 3,
		"requires_conscious": true,
		"concentration": false,
	}) as Dictionary
	_assert(not paladin_1.is_empty(), "register_aura returns aura payload")

	var near_bonus: int = int(spell_engine.call("get_saving_throw_aura_bonus", "ally_1", Vector2i(1, 0), "pc"))
	_assert(near_bonus == 3, "Aura of Protection grants +CHA bonus within 10 ft")
	var self_bonus: int = int(spell_engine.call("get_saving_throw_aura_bonus", "pal_1", Vector2i(0, 0), "pc"))
	_assert(self_bonus == 3, "Aura of Protection includes self")
	var far_bonus: int = int(spell_engine.call("get_saving_throw_aura_bonus", "ally_far", Vector2i(3, 0), "pc"))
	_assert(far_bonus == 0, "Aura of Protection does not apply outside 10 ft")

	spell_engine.call("update_aura_source_state", "pal_1", Vector2i(0, 0), false)
	var inactive_bonus: int = int(spell_engine.call("get_saving_throw_aura_bonus", "ally_1", Vector2i(1, 0), "pc"))
	_assert(inactive_bonus == 0, "incapacitated/inactive paladin aura does not apply")
	spell_engine.call("update_aura_source_state", "pal_1", Vector2i(0, 0), true)

	spell_engine.call("register_aura", {
		"id": "aura_pal_2",
		"name": "Aura of Protection",
		"source_id": "pal_2",
		"source_faction": "pc",
		"source_grid": Vector2i(1, 0),
		"radius_ft": 10,
		"aura_type": "aura_of_protection",
		"bonus": 2,
		"requires_conscious": true,
		"concentration": false,
	})
	var stacked_bonus: int = int(spell_engine.call("get_saving_throw_aura_bonus", "ally_1", Vector2i(1, 0), "pc"))
	_assert(stacked_bonus == 3, "multiple paladin auras do not stack; highest bonus applies")

	var save_with_aura: Dictionary = rules.call("roll_saving_throw", {
		"instance_id": "ally_1",
		"name": "Aura Ally",
		"abilities": { "wis": 10 },
		"conditions": [],
		"faction": "pc",
	}, "wis", 40, {
		"target_id": "ally_1",
		"target_grid": Vector2i(1, 0),
		"target_faction": "pc",
	}) as Dictionary
	_assert(int(save_with_aura.get("aura_bonus", 0)) == 3, "roll_saving_throw records aura bonus")


func _test_action_bus_counterspell_2024(spell_engine: Node, reactions: Node, bus: Node) -> void:
	spell_engine.call("clear_all_zones_and_auras")
	reactions.call("clear_pending")
	reactions.call("clear_auto_responder")
	_set_auto_option(reactions, "counterspell:counter_enemy", "counterspell")

	var caster_data: Dictionary = {
		"instance_id": "counter_caster",
		"name": "Counter Caster",
		"faction": "pc",
		"grid_pos": Vector2i(0, 0),
		"level": 9,
		"proficiency_bonus": 4,
		"spellcasting_ability": "int",
		"abilities": { "int": 18, "con": 8 },
		"conditions": [],
		"hp": 35,
		"spell_slots": { "3": { "max": 3, "remaining": 2 } },
		"known_spells": ["fireball"],
	}
	var enemies_data: Array = [{
		"instance_id": "counter_enemy",
		"name": "Counter Enemy",
		"faction": "enemy",
		"grid_pos": Vector2i(1, 0),
		"conditions": [],
		"turn_resources": { "reaction": true },
		"known_spells": ["counterspell"],
		"spell_slots": { "3": { "max": 2, "remaining": 2 } },
		"spell_save_dc": 16,
	}]

	spell_engine.call("reset_turn_spell_state", "counter_caster")
	_last_spell_result = {}
	var dispatch_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "counter_caster",
		"caster_data": caster_data,
		"spell_id": "fireball",
		"slot_level": 3,
		"targets": [],
		"context": {
			"enable_counterspell": true,
		},
		"enemies_data": enemies_data,
	}))
	_assert(dispatch_ok, "ActionBus CAST_SPELL dispatch returns success with counterspell path")
	_assert(bool(_last_spell_result.get("countered", false)), "CAST_SPELL result indicates spell was countered")
	_assert(bool(_last_spell_result.get("slot_consumed", true)) == false, "countered CAST_SPELL does not consume caster slot")
	_assert(int(((caster_data.get("spell_slots", {}) as Dictionary).get("3", {}) as Dictionary).get("remaining", -1)) == 2, "countered CAST_SPELL keeps caster slot unchanged")
	_assert(not bool(spell_engine.call("has_spent_spell_slot_this_turn", "counter_caster")), "countered CAST_SPELL does not mark one-slot-per-turn state")


func _finish() -> void:
	if _failures.is_empty():
		print("TEST_BATCH4_SPELLCASTING_PASS")
		quit(0)
	else:
		print("TEST_BATCH4_SPELLCASTING_FAIL: %d failures" % _failures.size())
		quit(1)
