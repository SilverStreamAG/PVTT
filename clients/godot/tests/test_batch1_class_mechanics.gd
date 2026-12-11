extends SceneTree

var _failures: Array[String] = []
var _conditions_by_id: Dictionary = {}
var _resource_requests: Array[String] = []
var _combat_logs: Array[String] = []
var _last_spell_result: Dictionary = {}
var _last_attack_result: Dictionary = {}


func _init() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: %s" % msg)


func _find_seed_for_d20(target: int) -> int:
	var probe: RandomNumberGenerator = RandomNumberGenerator.new()
	for s: int in range(1, 50000):
		probe.seed = s
		if probe.randi_range(1, 20) == target:
			return s
	return 1


func _set_d20_seed(dice: Node, target: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _find_seed_for_d20(target)
	dice.call("set_rng", rng)


func _set_rng_seed(dice: Node, seed_val: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	dice.call("set_rng", rng)


func _run() -> void:
	var bus: Node = root.get_node_or_null("ActionBus")
	var rules: Node = root.get_node_or_null("Rules5r")
	var spell_engine: Node = root.get_node_or_null("SpellEngine5r")
	var effects: Node = root.get_node_or_null("EffectManager")
	var reactions: Node = root.get_node_or_null("ReactionManager")
	var dice: Node = root.get_node_or_null("DiceEngine")
	var cpr: Node = root.get_node_or_null("CombatWorkflowCPR")
	_assert(bus != null, "ActionBus autoload exists")
	_assert(rules != null, "Rules5r autoload exists")
	_assert(spell_engine != null, "SpellEngine5r autoload exists")
	_assert(effects != null, "EffectManager autoload exists")
	_assert(reactions != null, "ReactionManager autoload exists")
	_assert(dice != null, "DiceEngine autoload exists")
	_assert(cpr != null, "CombatWorkflowCPR autoload exists")
	if bus == null or rules == null or spell_engine == null or effects == null or reactions == null or dice == null or cpr == null:
		_finish()
		return

	bus.connect("token_conditions_changed", func(instance_id: String, conds: Array, _exh: int) -> void:
		var lowered: Array[String] = []
		for cond_var: Variant in conds:
			lowered.append(str(cond_var).strip_edges().to_lower())
		_conditions_by_id[instance_id] = lowered
	)
	bus.connect("turn_resource_requested", func(instance_id: String, resource: String) -> void:
		_resource_requests.append("%s:%s" % [instance_id, resource])
	)
	bus.connect("combat_log_emitted", func(bbcode: String) -> void:
		_combat_logs.append(bbcode)
	)
	bus.connect("spell_cast_resolved", func(res: Dictionary) -> void:
		_last_spell_result = res.duplicate(true)
	)
	bus.connect("attack_resolved", func(res: Dictionary) -> void:
		_last_attack_result = res.duplicate(true)
	)

	reactions.call("clear_pending")
	reactions.call("clear_auto_responder")
	spell_engine.call("clear_all_zones_and_auras")

	_test_cunning_strike(bus)
	_test_brutal_strike(bus, effects)
	_test_metamagic_and_sorcery_points(bus, reactions, dice)
	_test_stunning_and_flurry(bus, effects, dice)
	_test_offhand_and_nick(bus, dice)
	_test_divine_smite(bus)
	_test_bardic_reversal(bus)

	_finish()


func _test_cunning_strike(bus: Node) -> void:
	bus.call("register_token_hp", "cs_rogue", 30, 30)
	bus.call("register_token_hp", "cs_target", 30, 30)
	bus.call("register_token_conditions", "cs_rogue", [], 0)
	bus.call("register_token_conditions", "cs_target", [], 0)
	var ok: bool = bool(bus.call("dispatch", {
		"type": "RESOLVE_CUNNING_STRIKE",
		"attacker_id": "cs_rogue",
		"target_id": "cs_target",
		"attacker_data": {
			"instance_id": "cs_rogue",
			"name": "Cunning Rogue",
			"abilities": { "dex": 20 },
			"proficiency_bonus": 4,
		},
		"target_data": {
			"instance_id": "cs_target",
			"name": "Cunning Target",
			"abilities": { "con": 1, "dex": 1 },
		},
		"base_sneak_dice": 2,
		"chosen_effects": ["poison", "trip"],
	}))
	_assert(ok, "RESOLVE_CUNNING_STRIKE dispatch succeeds")
	var conds: Array[String] = _conditions_by_id.get("cs_target", []) as Array[String]
	_assert(conds.has("poisoned"), "Cunning Strike poison applies poisoned")
	_assert(conds.has("prone"), "Cunning Strike trip applies prone")


func _test_brutal_strike(bus: Node, effects: Node) -> void:
	bus.call("register_token_hp", "bs_barb", 60, 60)
	bus.call("register_token_hp", "bs_target", 50, 50)
	bus.call("register_token_conditions", "bs_barb", [], 0)
	bus.call("register_token_conditions", "bs_target", [], 0)
	effects.call("clear_token_effects", "bs_target")
	var forceful_ok: bool = bool(bus.call("dispatch", {
		"type": "RESOLVE_BRUTAL_STRIKE",
		"attacker_id": "bs_barb",
		"target_id": "bs_target",
		"attacker_grid": Vector2i(0, 0),
		"target_grid": Vector2i(1, 0),
		"option_id": "forceful_blow",
		"attacker_data": {
			"instance_id": "bs_barb",
			"name": "Brutal Barbarian",
			"level": 10,
		},
		"target_data": {
			"instance_id": "bs_target",
			"name": "Brutal Target",
		},
	}))
	_assert(forceful_ok, "RESOLVE_BRUTAL_STRIKE forceful dispatch succeeds")
	_assert(int(bus.call("get_token_hp", "bs_target")) < 50, "Brutal Strike forceful applies extra damage")

	bus.call("register_token_hp", "bs_target", 50, 50)
	var hamstring_ok: bool = bool(bus.call("dispatch", {
		"type": "RESOLVE_BRUTAL_STRIKE",
		"attacker_id": "bs_barb",
		"target_id": "bs_target",
		"attacker_grid": Vector2i(0, 0),
		"target_grid": Vector2i(1, 0),
		"option_id": "hamstring_blow",
		"attacker_data": {
			"instance_id": "bs_barb",
			"name": "Brutal Barbarian",
			"level": 10,
		},
		"target_data": {
			"instance_id": "bs_target",
			"name": "Brutal Target",
		},
	}))
	_assert(hamstring_ok, "RESOLVE_BRUTAL_STRIKE hamstring dispatch succeeds")
	_assert(bool(effects.call("has_effect", "bs_target", "brutal_hamstring")), "Hamstring applies brutal_hamstring effect")
	_assert(int(effects.call("get_speed_delta_ft", "bs_target")) <= -15, "Hamstring applies at least -15 ft speed")


func _test_metamagic_and_sorcery_points(bus: Node, reactions: Node, dice: Node) -> void:
	_resource_requests.clear()
	_last_spell_result = {}

	var quick_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_quick",
		"spell_id": "fire_bolt",
		"caster_data": {
			"instance_id": "mm_quick",
			"name": "Quick Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"spell_attack_bonus": 10,
			"abilities": { "cha": 18, "con": 14 },
			"sorcery_points_current": 6,
			"conditions": [],
			"known_spells": ["fire_bolt"],
			"spell_slots": {},
		},
		"targets": [{
			"instance_id": "mm_quick_target",
			"name": "Quick Dummy",
			"ac": 5,
			"conditions": [],
		}],
		"context": {
			"metamagic": "quickened",
		},
	}))
	_assert(quick_ok, "Quickened CAST_SPELL succeeds")
	_assert(str(_last_spell_result.get("metamagic", "")) == "quickened", "Quickened metamagic recorded in spell result")
	_assert(int(_last_spell_result.get("sorcery_points_remaining", -1)) == 4, "Quickened spends 2 sorcery points")
	_assert(_resource_requests.has("mm_quick:bonus_action"), "Quickened consumes bonus action through ActionBus")

	reactions.call("clear_pending")
	reactions.call("set_auto_responder", func(prompt: Dictionary) -> Dictionary:
		if str(prompt.get("trigger_type", "")) == "counterspell":
			return { "trigger": true, "option_id": "counterspell:mm_counter_enemy" }
		return { "trigger": false }
	)
	_last_spell_result = {}
	var subtle_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_subtle",
		"spell_id": "fireball",
		"slot_level": 3,
		"caster_data": {
			"instance_id": "mm_subtle",
			"name": "Subtle Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"abilities": { "cha": 18, "con": 14 },
			"sorcery_points_current": 5,
			"conditions": ["silenced"],
			"known_spells": ["fireball"],
			"spell_slots": { "3": { "max": 3, "remaining": 2 } },
		},
		"targets": [{
			"instance_id": "mm_subtle_target",
			"name": "Counter Target",
			"abilities": { "dex": 10 },
			"conditions": [],
		}],
		"context": {
			"metamagic": "subtle",
			"enable_counterspell": true,
		},
		"enemies_data": [{
			"instance_id": "mm_counter_enemy",
			"name": "Counter Mage",
			"faction": "enemy",
			"grid_pos": Vector2i(1, 0),
			"conditions": [],
			"turn_resources": { "reaction": true },
			"known_spells": ["counterspell"],
			"spell_slots": { "3": { "max": 2, "remaining": 2 } },
		}],
	}))
	_assert(subtle_ok, "Subtle CAST_SPELL succeeds even when silenced and threatened by counterspell")
	_assert(not bool(_last_spell_result.get("countered", false)), "Subtle spell is immune to counterspell")
	_assert(int(_last_spell_result.get("sorcery_points_remaining", -1)) == 4, "Subtle spends 1 sorcery point")
	reactions.call("clear_auto_responder")

	bus.call("register_token_hp", "mm_ally", 35, 35)
	bus.call("register_token_hp", "mm_enemy", 35, 35)
	_last_spell_result = {}
	var careful_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_careful",
		"spell_id": "fireball",
		"slot_level": 3,
		"caster_data": {
			"instance_id": "mm_careful",
			"name": "Careful Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"spell_save_dc": 17,
			"abilities": { "cha": 18, "con": 14 },
			"sorcery_points_current": 5,
			"conditions": [],
			"spell_slots": { "3": { "max": 3, "remaining": 3 } },
		},
		"targets": [
			{
				"instance_id": "mm_ally",
				"name": "Protected Ally",
				"faction": "pc",
				"abilities": { "dex": 1 },
				"conditions": [],
				"damage_resistances": [],
				"damage_immunities": [],
				"damage_vulnerabilities": [],
			},
			{
				"instance_id": "mm_enemy",
				"name": "Unsafe Enemy",
				"faction": "enemy",
				"abilities": { "dex": 1 },
				"conditions": [],
				"damage_resistances": [],
				"damage_immunities": [],
				"damage_vulnerabilities": [],
			},
		],
		"context": {
			"metamagic": "careful",
			"careful_ally_ids": ["mm_ally"],
		},
	}))
	_assert(careful_ok, "Careful CAST_SPELL succeeds")
	_assert(int(bus.call("get_token_hp", "mm_ally")) == 35, "Careful allies take 0 damage")
	_assert(int(bus.call("get_token_hp", "mm_enemy")) < 35, "Careful does not protect enemies")

	bus.call("register_token_hp", "mm_emp_target", 120, 120)
	_set_rng_seed(dice, 7777)
	_last_spell_result = {}
	var base_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_emp_base",
		"spell_id": "magic_missile",
		"slot_level": 1,
		"caster_data": {
			"instance_id": "mm_emp_base",
			"name": "Base Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"abilities": { "cha": 18 },
			"sorcery_points_current": 6,
			"conditions": [],
			"spell_slots": { "1": { "max": 4, "remaining": 4 } },
		},
		"target_id": "mm_emp_target",
		"target_data": {
			"instance_id": "mm_emp_target",
			"name": "Empowered Dummy",
			"conditions": [],
			"damage_resistances": [],
			"damage_immunities": [],
			"damage_vulnerabilities": [],
		},
		"context": {},
	}))
	_assert(base_ok, "Base magic missile cast succeeds")
	var base_damage: int = 120 - int(bus.call("get_token_hp", "mm_emp_target"))
	bus.call("register_token_hp", "mm_emp_target", 120, 120)

	_set_rng_seed(dice, 7777)
	_last_spell_result = {}
	var empowered_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_empowered",
		"spell_id": "magic_missile",
		"slot_level": 1,
		"caster_data": {
			"instance_id": "mm_empowered",
			"name": "Empowered Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"abilities": { "cha": 18 },
			"sorcery_points_current": 6,
			"conditions": [],
			"spell_slots": { "1": { "max": 4, "remaining": 4 } },
		},
		"target_id": "mm_emp_target",
		"target_data": {
			"instance_id": "mm_emp_target",
			"name": "Empowered Dummy",
			"conditions": [],
			"damage_resistances": [],
			"damage_immunities": [],
			"damage_vulnerabilities": [],
		},
		"context": {
			"metamagic": "empowered",
		},
	}))
	_assert(empowered_ok, "Empowered cast succeeds")
	var empowered_damage: int = 120 - int(bus.call("get_token_hp", "mm_emp_target"))
	_assert(empowered_damage == base_damage + 8, "Empowered adds CHA*2 bonus damage with same seed")

	_last_spell_result = {}
	var distant_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_distant",
		"spell_id": "fire_bolt",
		"caster_data": {
			"instance_id": "mm_distant",
			"name": "Distant Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "cha",
			"abilities": { "cha": 18 },
			"sorcery_points_current": 4,
			"conditions": [],
			"known_spells": ["fire_bolt"],
			"spell_slots": {},
		},
		"target_data": {
			"instance_id": "mm_dist_target",
			"name": "Far Target",
			"ac": 10,
			"conditions": [],
		},
		"context": {
			"metamagic": "distant",
		},
	}))
	_assert(distant_ok, "Distant CAST_SPELL succeeds")
	var spell_data: Dictionary = _last_spell_result.get("spell_data", {}) as Dictionary
	_assert(int(spell_data.get("range_ft", 0)) == 240, "Distant doubles Fire Bolt range to 240 ft")

	bus.call("register_token_hp", "mm_twin_a", 40, 40)
	bus.call("register_token_hp", "mm_twin_b", 40, 40)
	_last_spell_result = {}
	var twin_ok: bool = bool(bus.call("dispatch", {
		"type": "CAST_SPELL",
		"instance_id": "mm_twinned",
		"spell_id": "sacred_flame",
		"caster_data": {
			"instance_id": "mm_twinned",
			"name": "Twinned Sorcerer",
			"class": "sorcerer",
			"level": 10,
			"proficiency_bonus": 4,
			"spellcasting_ability": "wis",
			"spell_save_dc": 17,
			"abilities": { "wis": 18, "cha": 16 },
			"sorcery_points_current": 4,
			"conditions": [],
			"known_spells": ["sacred_flame"],
			"spell_slots": {},
		},
		"targets": [
			{
				"instance_id": "mm_twin_a",
				"name": "Twin A",
				"abilities": { "dex": 1 },
				"conditions": [],
				"damage_resistances": [],
				"damage_immunities": [],
				"damage_vulnerabilities": [],
			},
			{
				"instance_id": "mm_twin_b",
				"name": "Twin B",
				"abilities": { "dex": 1 },
				"conditions": [],
				"damage_resistances": [],
				"damage_immunities": [],
				"damage_vulnerabilities": [],
			},
		],
		"context": {
			"metamagic": "twinned",
		},
	}))
	_assert(twin_ok, "Twinned CAST_SPELL succeeds")
	_assert(int(bus.call("get_token_hp", "mm_twin_a")) < 40, "Twinned damages first target")
	_assert(int(bus.call("get_token_hp", "mm_twin_b")) < 40, "Twinned damages second target")
	_assert((_last_spell_result.get("per_target_results", []) as Array).size() >= 2, "Twinned spell reports per_target_results")


func _test_stunning_and_flurry(bus: Node, effects: Node, dice: Node) -> void:
	bus.call("register_token_hp", "monk_target", 40, 40)
	bus.call("register_token_conditions", "monk_target", [], 0)
	effects.call("clear_token_effects", "monk_target")
	var stunning_fail_ok: bool = bool(bus.call("dispatch", {
		"type": "STUNNING_STRIKE",
		"attacker_id": "monk_attacker",
		"target_id": "monk_target",
		"monk_data": {
			"instance_id": "monk_attacker",
			"name": "Stunning Monk",
			"abilities": { "wis": 18 },
			"proficiency_bonus": 4,
			"focus_points_current": 2,
		},
		"target_data": {
			"instance_id": "monk_target",
			"name": "Stun Dummy",
			"abilities": { "con": 1 },
			"conditions": [],
		},
	}))
	_assert(stunning_fail_ok, "STUNNING_STRIKE fail-path dispatch succeeds")
	var conds: Array[String] = _conditions_by_id.get("monk_target", []) as Array[String]
	_assert(conds.has("stunned"), "Failed CON save applies stunned condition")

	bus.call("register_token_conditions", "monk_target", [], 0)
	effects.call("clear_token_effects", "monk_target")
	var stunning_pass_ok: bool = bool(bus.call("dispatch", {
		"type": "STUNNING_STRIKE",
		"attacker_id": "monk_attacker",
		"target_id": "monk_target",
		"monk_data": {
			"instance_id": "monk_attacker",
			"name": "Stunning Monk",
			"abilities": { "wis": 18 },
			"proficiency_bonus": 4,
			"focus_points_current": 2,
		},
		"target_data": {
			"instance_id": "monk_target",
			"name": "Stun Dummy",
			"abilities": { "con": 40 },
			"conditions": [],
		},
	}))
	_assert(stunning_pass_ok, "STUNNING_STRIKE pass-path dispatch succeeds")
	_assert(bool(effects.call("has_effect", "monk_target", "stunning_strike_glancing")), "Successful save applies 2024 glancing effect")

	bus.call("register_token_hp", "flurry_target", 30, 30)
	bus.call("register_token_conditions", "flurry_target", [], 0)
	_set_d20_seed(dice, 15)
	_last_attack_result = {}
	var flurry_ok: bool = bool(bus.call("dispatch", {
		"type": "FLURRY_OF_BLOWS",
		"attacker_id": "flurry_monk",
		"target_id": "flurry_target",
		"monk_data": {
			"instance_id": "flurry_monk",
			"name": "Flurry Monk",
			"class": "monk",
			"level": 10,
			"proficiency_bonus": 4,
			"abilities": { "str": 18, "dex": 18, "wis": 16 },
			"focus_points_current": 2,
			"martial_arts_die": "1d6",
			"conditions": [],
		},
		"target_data": {
			"instance_id": "flurry_target",
			"name": "Flurry Dummy",
			"ac": 5,
			"abilities": { "str": 10, "dex": 10 },
			"conditions": [],
		},
		"context": {},
	}))
	_assert(flurry_ok, "FLURRY_OF_BLOWS dispatch succeeds")
	_assert(int(bus.call("get_token_hp", "flurry_target")) < 30, "Flurry applies damage from unarmed strikes")
	_assert(int(_last_attack_result.get("focus_remaining", -1)) == 1, "Flurry spends exactly 1 focus point")
	_assert((_last_attack_result.get("strikes", []) as Array).size() == 2, "Flurry executes two unarmed strikes")


func _test_offhand_and_nick(bus: Node, dice: Node) -> void:
	bus.call("register_token_hp", "off_target", 40, 40)
	_resource_requests.clear()
	_set_d20_seed(dice, 12)
	var offhand_ok: bool = bool(bus.call("dispatch", {
		"type": "OFFHAND_ATTACK",
		"attacker_id": "off_attacker",
		"target_id": "off_target",
		"attacker_data": {
			"instance_id": "off_attacker",
			"name": "Offhand Fighter",
			"proficiency_bonus": 4,
			"abilities": { "str": 18, "dex": 18 },
			"features": [],
			"conditions": [],
		},
		"target_data": {
			"instance_id": "off_target",
			"name": "Offhand Dummy",
			"ac": 10,
			"conditions": [],
			"abilities": { "str": 10, "dex": 10 },
		},
		"offhand_weapon": {
			"label": "Offhand Dagger",
			"roll": "1d20+9",
			"damage": "1d6+4",
			"damage_type": "piercing",
			"range_ft": 5,
			"mastery": "",
			"ability_mod": 4,
		},
		"options": {},
	}))
	_assert(offhand_ok, "OFFHAND_ATTACK normal dispatch succeeds")
	_assert(_resource_requests.has("off_attacker:bonus_action"), "Offhand attack consumes bonus action without Nick")

	_resource_requests.clear()
	_set_d20_seed(dice, 14)
	var nick_ok: bool = bool(bus.call("dispatch", {
		"type": "OFFHAND_ATTACK",
		"attacker_id": "off_nick",
		"target_id": "off_target",
		"attacker_data": {
			"instance_id": "off_nick",
			"name": "Nick Rogue",
			"proficiency_bonus": 4,
			"abilities": { "str": 16, "dex": 18 },
			"features": [],
			"conditions": [],
		},
		"target_data": {
			"instance_id": "off_target",
			"name": "Offhand Dummy",
			"ac": 10,
			"conditions": [],
			"abilities": { "str": 10, "dex": 10 },
		},
		"offhand_weapon": {
			"label": "Nick Dagger",
			"roll": "1d20+9",
			"damage": "1d4+4",
			"damage_type": "piercing",
			"range_ft": 5,
			"mastery": "nick",
			"ability_mod": 4,
		},
		"options": {},
	}))
	_assert(nick_ok, "OFFHAND_ATTACK nick dispatch succeeds")
	_assert(not _resource_requests.has("off_nick:bonus_action"), "Nick offhand attack does not consume bonus action")
	_assert(_resource_requests.has("off_nick:nick"), "Nick offhand attack marks nick resource usage")


func _test_divine_smite(bus: Node) -> void:
	bus.call("register_token_hp", "smite_target", 80, 80)
	_last_attack_result = {}
	var smite_ok: bool = bool(bus.call("dispatch", {
		"type": "RESOLVE_DIVINE_SMITE",
		"attacker_id": "smite_paladin",
		"target_id": "smite_target",
		"slot_level": 1,
		"attacker_data": {
			"instance_id": "smite_paladin",
			"name": "Smite Paladin",
		},
		"target_data": {
			"instance_id": "smite_target",
			"name": "Undead Target",
			"creature_type": "undead",
			"conditions": [],
			"damage_resistances": [],
			"damage_immunities": [],
			"damage_vulnerabilities": [],
		},
	}))
	_assert(smite_ok, "RESOLVE_DIVINE_SMITE dispatch succeeds")
	_assert(int(bus.call("get_token_hp", "smite_target")) < 80, "Divine Smite applies radiant damage")
	_assert(str(_last_attack_result.get("type", "")) == "divine_smite", "Divine Smite emits attack_resolved payload")
	_assert(str(_last_attack_result.get("formula", "")).contains("3d8"), "Divine Smite formula includes +1d8 vs undead")


func _test_bardic_reversal(bus: Node) -> void:
	_last_attack_result = {}
	var bard_ok: bool = bool(bus.call("dispatch", {
		"type": "USE_BARDIC_INSPIRATION_REVERSAL",
		"failed_total": 12,
		"target_dc": 15,
		"bard_level": 10,
	}))
	_assert(bard_ok, "USE_BARDIC_INSPIRATION_REVERSAL dispatch succeeds")
	_assert(str(_last_attack_result.get("type", "")) == "bardic_inspiration_reversal", "Bardic reversal emits structured result")
	var rev: Dictionary = _last_attack_result.get("result", {}) as Dictionary
	_assert(str(rev.get("die", "")) == "1d10", "Bard level 10 uses d10 inspiration die")
	_assert(int(rev.get("new_total", 0)) == 12 + int(rev.get("bonus", 0)), "Bardic reversal total equals old total + bonus")


func _finish() -> void:
	if _failures.is_empty():
		print("TEST_BATCH1_CLASS_MECHANICS_PASS")
		quit(0)
	else:
		print("TEST_BATCH1_CLASS_MECHANICS_FAIL: %d failures" % _failures.size())
		quit(1)
