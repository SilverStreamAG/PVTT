extends SceneTree

var _failures: Array[String] = []
var _combat_logs: Array[String] = []
var _last_attack_result: Dictionary = {}


func _init() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: %s" % msg)


func _find_seed_for_die(sides: int, target: int) -> int:
	var probe: RandomNumberGenerator = RandomNumberGenerator.new()
	for s: int in range(1, 50000):
		probe.seed = s
		if probe.randi_range(1, sides) == target:
			return s
	return 1


func _set_die_seed(dice: Node, sides: int, target: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _find_seed_for_die(sides, target)
	dice.call("set_rng", rng)


func _find_seed_for_d20(target: int) -> int:
	return _find_seed_for_die(20, target)


func _set_d20_seed(dice: Node, target: int) -> void:
	_set_die_seed(dice, 20, target)


func _log_has(fragment: String) -> bool:
	for line: String in _combat_logs:
		if line.contains(fragment):
			return true
	return false


func _run() -> void:
	var bus: Node = root.get_node_or_null("ActionBus")
	var rules: Node = root.get_node_or_null("Rules5r")
	var dice: Node = root.get_node_or_null("DiceEngine")
	_assert(bus != null, "ActionBus autoload exists")
	_assert(rules != null, "Rules5r autoload exists")
	_assert(dice != null, "DiceEngine autoload exists")
	if bus == null or rules == null or dice == null:
		_finish()
		return

	bus.connect("combat_log_emitted", func(bbcode: String) -> void:
		_combat_logs.append(bbcode)
	)
	bus.connect("attack_resolved", func(res: Dictionary) -> void:
		_last_attack_result = res.duplicate(true)
	)

	_test_register_boss_traits(bus)
	_test_legendary_resistance(bus, rules, dice)
	_test_legendary_actions(bus)
	_test_lair_actions(bus)
	_test_recharge(bus, dice)
	_test_regeneration(bus)

	_finish()


func _test_register_boss_traits(bus: Node) -> void:
	_combat_logs.clear()
	var ok: bool = bool(bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_registry",
		"traits": {
			"legendary_resistance_max": 3,
			"legendary_actions_max": 3,
			"recharge_abilities": {
				"fire_breath": {"recharge_min": 5, "available": true},
			},
			"regeneration": {
				"hp": 10,
				"blocked_by_types": ["fire", "acid"],
				"suppressed": false,
			},
			"lair_actions": [{"id": "quake"}, {"id": "gas"}],
		},
	}))
	_assert(ok, "REGISTER_BOSS_TRAITS succeeds")
	var traits: Dictionary = bus.call("get_boss_traits", "boss_registry") as Dictionary
	_assert(int(traits.get("legendary_resistance_max", 0)) == 3, "LR max stored")
	_assert(int(traits.get("legendary_resistance_current", 0)) == 3, "LR current defaults to max")
	_assert(int(traits.get("legendary_actions_max", 0)) == 3, "LA max stored")
	_assert(int(traits.get("legendary_actions_current", 0)) == 3, "LA current defaults to max")
	var recharge: Dictionary = traits.get("recharge_abilities", {}) as Dictionary
	_assert(recharge.has("fire_breath"), "recharge ability stored")
	_assert(bool((recharge.get("fire_breath", {}) as Dictionary).get("available", false)), "recharge starts available")
	var regen: Dictionary = traits.get("regeneration", {}) as Dictionary
	_assert(int(regen.get("hp", 0)) == 10, "regeneration hp stored")
	_assert((traits.get("lair_actions", []) as Array).size() == 2, "lair actions stored")


func _test_legendary_resistance(bus: Node, rules: Node, dice: Node) -> void:
	_combat_logs.clear()
	bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_lr",
		"traits": {
			"legendary_resistance_max": 2,
			"legendary_resistance_current": 2,
			"legendary_actions_max": 0,
		},
	})
	_set_d20_seed(dice, 2)
	var fail_then_lr: Dictionary = rules.call("roll_saving_throw", {
		"instance_id": "boss_lr",
		"name": "Ancient Dragon",
		"abilities": {"wis": 10},
	}, "wis", 20, {"use_legendary_resistance": true}) as Dictionary
	_assert(bool(fail_then_lr.get("saved", false)), "legendary resistance overrides failed save")
	_assert(bool(fail_then_lr.get("used_legendary_resistance", false)), "used_legendary_resistance flag set")
	_assert(_log_has("[传奇抗性]"), "legendary resistance combat log emitted")
	var after: Dictionary = bus.call("get_boss_traits", "boss_lr") as Dictionary
	_assert(int(after.get("legendary_resistance_current", -1)) == 1, "legendary resistance spent once")

	_combat_logs.clear()
	_set_d20_seed(dice, 1)
	var target_only: Dictionary = {
		"instance_id": "solo_lr",
		"name": "Solo Boss",
		"legendary_resistance_current": 1,
		"auto_legendary_resistance": true,
		"abilities": {"dex": 10},
	}
	var target_lr: Dictionary = rules.call("roll_saving_throw", target_only, "dex", 30, {}) as Dictionary
	_assert(bool(target_lr.get("saved", false)), "target-dict legendary resistance works")
	_assert(bool(target_lr.get("used_legendary_resistance", false)), "target-dict LR flag set")
	_assert(int(target_only.get("legendary_resistance_current", -1)) == 0, "target-dict LR spent")


func _test_legendary_actions(bus: Node) -> void:
	_combat_logs.clear()
	bus.call("register_token_hp", "boss_la", 100, 100)
	bus.call("register_token_hp", "la_victim", 40, 40)
	bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_la",
		"traits": {
			"legendary_actions_max": 3,
			"legendary_actions_current": 3,
		},
	})
	var use_ok: bool = bool(bus.call("dispatch", {
		"type": "USE_LEGENDARY_ACTION",
		"instance_id": "boss_la",
		"name": "Boss LA",
		"cost": 2,
		"label": "爪击",
		"payload": {
			"type": "CHANGE_HP",
			"instance_id": "la_victim",
			"delta": -7,
			"skip_undo": true,
		},
	}))
	_assert(use_ok, "USE_LEGENDARY_ACTION succeeds")
	_assert(int(bus.call("get_token_hp", "la_victim")) == 33, "legendary action payload executed")
	_assert(_log_has("[传奇动作]"), "legendary action combat log emitted")
	var mid: Dictionary = bus.call("get_boss_traits", "boss_la") as Dictionary
	_assert(int(mid.get("legendary_actions_current", -1)) == 1, "legendary action cost deducted")

	var overspend: bool = bool(bus.call("dispatch", {
		"type": "USE_LEGENDARY_ACTION",
		"instance_id": "boss_la",
		"cost": 2,
		"payload": {"type": "CHANGE_HP", "instance_id": "la_victim", "delta": -1, "skip_undo": true},
	}))
	_assert(not overspend, "USE_LEGENDARY_ACTION rejects insufficient cost")

	bus.call("dispatch", {
		"type": "USE_LEGENDARY_ACTION",
		"instance_id": "boss_la",
		"cost": 1,
		"payload": {"type": "CHANGE_HP", "instance_id": "la_victim", "delta": -1, "skip_undo": true},
	})
	var empty: Dictionary = bus.call("get_boss_traits", "boss_la") as Dictionary
	_assert(int(empty.get("legendary_actions_current", -1)) == 0, "legendary actions depleted")

	bus.call("dispatch", {"type": "START_TURN", "instance_id": "boss_la", "skip_undo": true})
	var reset: Dictionary = bus.call("get_boss_traits", "boss_la") as Dictionary
	_assert(int(reset.get("legendary_actions_current", -1)) == 3, "START_TURN resets legendary actions")


func _test_lair_actions(bus: Node) -> void:
	_combat_logs.clear()
	bus.call("register_token_hp", "lair_victim", 50, 50)
	bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_lair",
		"traits": {
			"lair_actions": [{"id": "quake"}, {"id": "gas"}],
		},
	})
	var bad_init: bool = bool(bus.call("dispatch", {
		"type": "TRIGGER_LAIR_ACTION",
		"instance_id": "boss_lair",
		"lair_action_id": "quake",
		"initiative": 15,
		"payload": {"type": "CHANGE_HP", "instance_id": "lair_victim", "delta": -3, "skip_undo": true},
	}))
	_assert(not bad_init, "TRIGGER_LAIR_ACTION rejects non-20 initiative")

	var first: bool = bool(bus.call("dispatch", {
		"type": "TRIGGER_LAIR_ACTION",
		"instance_id": "boss_lair",
		"name": "Lair Boss",
		"lair_action_id": "quake",
		"initiative": 20,
		"payload": {"type": "CHANGE_HP", "instance_id": "lair_victim", "delta": -5, "skip_undo": true},
	}))
	_assert(first, "TRIGGER_LAIR_ACTION succeeds at initiative 20")
	_assert(int(bus.call("get_token_hp", "lair_victim")) == 45, "lair action payload executed")
	_assert(_log_has("[巢穴动作]"), "lair action combat log emitted")

	var repeat: bool = bool(bus.call("dispatch", {
		"type": "TRIGGER_LAIR_ACTION",
		"instance_id": "boss_lair",
		"lair_action_id": "quake",
		"initiative": 20,
		"payload": {"type": "CHANGE_HP", "instance_id": "lair_victim", "delta": -5, "skip_undo": true},
	}))
	_assert(not repeat, "TRIGGER_LAIR_ACTION rejects same id two rounds in a row")

	var other: bool = bool(bus.call("dispatch", {
		"type": "TRIGGER_LAIR_ACTION",
		"instance_id": "boss_lair",
		"lair_action_id": "gas",
		"initiative": 20,
		"payload": {"type": "CHANGE_HP", "instance_id": "lair_victim", "delta": -2, "skip_undo": true},
	}))
	_assert(other, "different lair_action_id allowed next round")
	_assert(int(bus.call("get_token_hp", "lair_victim")) == 43, "alternate lair action payload executed")


func _test_recharge(bus: Node, dice: Node) -> void:
	_combat_logs.clear()
	bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_recharge",
		"traits": {
			"recharge_abilities": {
				"fire_breath": {"recharge_min": 5, "available": true},
			},
		},
	})
	var consume_ok: bool = bool(bus.call("dispatch", {
		"type": "CONSUME_RECHARGE_ABILITY",
		"instance_id": "boss_recharge",
		"ability_id": "fire_breath",
	}))
	_assert(consume_ok, "CONSUME_RECHARGE_ABILITY succeeds")
	var spent: Dictionary = bus.call("get_boss_traits", "boss_recharge") as Dictionary
	var breath: Dictionary = (spent.get("recharge_abilities", {}) as Dictionary).get("fire_breath", {}) as Dictionary
	_assert(not bool(breath.get("available", true)), "recharge ability marked unavailable")

	_set_die_seed(dice, 6, 4)
	_combat_logs.clear()
	var fail_roll: bool = bool(bus.call("dispatch", {
		"type": "ROLL_RECHARGE",
		"instance_id": "boss_recharge",
		"ability_id": "fire_breath",
		"name": "Recharge Boss",
	}))
	_assert(fail_roll, "ROLL_RECHARGE dispatch succeeds on low roll")
	var still: Dictionary = bus.call("get_boss_traits", "boss_recharge") as Dictionary
	var breath2: Dictionary = (still.get("recharge_abilities", {}) as Dictionary).get("fire_breath", {}) as Dictionary
	_assert(not bool(breath2.get("available", true)), "roll < recharge_min keeps unavailable")
	_assert(_log_has("[充能]"), "recharge combat log emitted")

	_set_die_seed(dice, 6, 6)
	var ok_roll: bool = bool(bus.call("dispatch", {
		"type": "ROLL_RECHARGE",
		"instance_id": "boss_recharge",
		"ability_id": "fire_breath",
		"name": "Recharge Boss",
	}))
	_assert(ok_roll, "ROLL_RECHARGE succeeds")
	var recharged: Dictionary = bus.call("get_boss_traits", "boss_recharge") as Dictionary
	var breath3: Dictionary = (recharged.get("recharge_abilities", {}) as Dictionary).get("fire_breath", {}) as Dictionary
	_assert(bool(breath3.get("available", false)), "roll >= recharge_min restores ability")

	# Auto-roll on START_TURN for expended abilities
	bus.call("dispatch", {
		"type": "CONSUME_RECHARGE_ABILITY",
		"instance_id": "boss_recharge",
		"ability_id": "fire_breath",
	})
	_set_die_seed(dice, 6, 5)
	bus.call("dispatch", {"type": "START_TURN", "instance_id": "boss_recharge", "skip_undo": true})
	var auto: Dictionary = bus.call("get_boss_traits", "boss_recharge") as Dictionary
	var breath4: Dictionary = (auto.get("recharge_abilities", {}) as Dictionary).get("fire_breath", {}) as Dictionary
	_assert(bool(breath4.get("available", false)), "START_TURN auto-rolls recharge for expended abilities")


func _test_regeneration(bus: Node) -> void:
	_combat_logs.clear()
	bus.call("register_token_hp", "boss_regen", 40, 60)
	bus.call("dispatch", {
		"type": "REGISTER_BOSS_TRAITS",
		"instance_id": "boss_regen",
		"traits": {
			"regeneration": {
				"hp": 10,
				"blocked_by_types": ["fire", "acid"],
				"suppressed": false,
			},
		},
	})

	var heal_ok: bool = bool(bus.call("dispatch", {
		"type": "APPLY_REGENERATION",
		"instance_id": "boss_regen",
		"name": "Troll",
	}))
	_assert(heal_ok, "APPLY_REGENERATION succeeds")
	_assert(int(bus.call("get_token_hp", "boss_regen")) == 50, "regeneration heals configured hp")
	_assert(_log_has("[再生]"), "regeneration combat log emitted")

	bus.call("dispatch", {
		"type": "CHANGE_HP",
		"instance_id": "boss_regen",
		"delta": -8,
		"damage_type": "fire",
		"skip_undo": true,
	})
	var suppressed: Dictionary = bus.call("get_boss_traits", "boss_regen") as Dictionary
	var regen: Dictionary = suppressed.get("regeneration", {}) as Dictionary
	_assert(bool(regen.get("suppressed", false)), "fire damage suppresses regeneration")

	var hp_before: int = int(bus.call("get_token_hp", "boss_regen"))
	_combat_logs.clear()
	bus.call("dispatch", {
		"type": "APPLY_REGENERATION",
		"instance_id": "boss_regen",
		"name": "Troll",
	})
	_assert(int(bus.call("get_token_hp", "boss_regen")) == hp_before, "suppressed regeneration skips heal")
	_assert(not _log_has("[再生]"), "suppressed regeneration does not emit heal log")
	var cleared: Dictionary = bus.call("get_boss_traits", "boss_regen") as Dictionary
	_assert(not bool((cleared.get("regeneration", {}) as Dictionary).get("suppressed", true)), "suppression cleared after skipped tick")

	# START_TURN auto-applies regeneration after suppression clear
	bus.call("dispatch", {
		"type": "CHANGE_HP",
		"instance_id": "boss_regen",
		"delta": -5,
		"damage_type": "slashing",
		"skip_undo": true,
	})
	var hp_mid: int = int(bus.call("get_token_hp", "boss_regen"))
	bus.call("dispatch", {"type": "START_TURN", "instance_id": "boss_regen", "skip_undo": true})
	_assert(int(bus.call("get_token_hp", "boss_regen")) == hp_mid + 10, "START_TURN auto-triggers regeneration")


func _finish() -> void:
	if _failures.is_empty():
		print("TEST_BATCH3_BOSS_MECHANICS_PASS")
		quit(0)
	else:
		print("TEST_BATCH3_BOSS_MECHANICS_FAIL: %d failures" % _failures.size())
		for msg: String in _failures:
			print(" - %s" % msg)
		quit(1)
