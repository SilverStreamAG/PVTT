extends SceneTree

var _failures: Array[String] = []


func _find_seed_for_d20(target: int) -> int:
	var probe: RandomNumberGenerator = RandomNumberGenerator.new()
	for s: int in range(1, 20000):
		probe.seed = s
		if probe.randi_range(1, 20) == target:
			return s
	return 1


func _init() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: %s" % msg)


func _run() -> void:
	var rules: Node = root.get_node("Rules5r")
	var dice: Node = root.get_node("DiceEngine")
	var bus: Node = root.get_node("ActionBus")
	_assert(rules != null, "Rules5r autoload exists")
	_assert(dice != null, "DiceEngine autoload exists")
	_assert(bus != null, "ActionBus autoload exists")

	# 1. Rules5r 成功加载 feats.json / features.json / spells.json
	var all_feats: Array = rules.call("get_all_feats") as Array
	var all_features: Array = rules.call("get_all_features") as Array
	var all_spells: Array = rules.call("get_all_spells") as Array
	_assert(all_feats.size() >= 10, "Loaded >= 10 feats (got %d)" % all_feats.size())
	_assert(all_features.size() >= 8, "Loaded >= 8 features (got %d)" % all_features.size())
	_assert(all_spells.size() >= 13, "Loaded >= 13 spells (got %d)" % all_spells.size())
	_assert(not (rules.call("get_feat", "alert") as Dictionary).is_empty(), "get_feat('alert') found")
	_assert(not (rules.call("get_feature", "second_wind") as Dictionary).is_empty(), "get_feature('second_wind') found")
	_assert(not (rules.call("get_spell", "fireball") as Dictionary).is_empty(), "get_spell('fireball') found")

	# 2. CharacterData 技能专精(2*PB)、半熟练(floor(PB/2))、被动察觉与 alert 先攻加值
	var fighter: CharacterData = CharacterData.load_from_file("res://data/characters/fighter_lv3.json")
	_assert(fighter != null, "fighter_lv3.json loaded")
	if fighter != null:
		# wis=11 (+0), PB=2, expertise_skills=["survival"] -> +0 + 2*2 = +4
		_assert(fighter.get_skill_proficiency_level("survival") == 2, "Survival is expertise (2)")
		_assert(fighter.get_skill_modifier("survival") == 4, "Survival expertise mod == 4 (got %d)" % fighter.get_skill_modifier("survival"))
		# wis=11 (+0), perception proficient (+2) -> mod 2, passive 12
		_assert(fighter.get_passive_score("perception") == 12, "Passive perception == 12 (got %d)" % fighter.get_passive_score("perception"))
		# dex=12 (+1), alert feat (+PB 2) -> initiative +3
		_assert(fighter.get_initiative_bonus() == 3, "Alert initiative bonus == 3 (got %d)" % fighter.get_initiative_bonus())
		# Jack of All Trades: acrobatics (unproficient, dex +1) + floor(2/2)=1 -> +2
		fighter.jack_of_all_trades = true
		_assert(fighter.get_skill_modifier("acrobatics") == 2, "Jack of All Trades acrobatics == 2 (got %d)" % fighter.get_skill_modifier("acrobatics"))
		# Cycle skill proficiency
		var lvl1: int = fighter.cycle_skill_proficiency("stealth")
		_assert(lvl1 == 1, "Cycle stealth 0 -> 1")
		var lvl2: int = fighter.cycle_skill_proficiency("stealth")
		_assert(lvl2 == 2, "Cycle stealth 1 -> 2")
		var lvl0: int = fighter.cycle_skill_proficiency("stealth")
		_assert(lvl0 == 0, "Cycle stealth 2 -> 0")

	# 3. sharpshooter 远程无视半/四分之三掩护 & war_caster 专注优势提示
	var seed_12: int = _find_seed_for_d20(12)
	var rng_12: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_12.seed = seed_12
	dice.call("set_rng", rng_12)
	var sharp_attacker: Dictionary = {
		"name": "游侠",
		"conditions": [],
		"exhaustion_level": 0,
		"feats": ["sharpshooter"],
		"proficiency_bonus": 2,
	}
	var covered_caster: Dictionary = {
		"name": "艾莉娅",
		"ac": 14,
		"conditions": ["concentrating"],
		"feats": ["war_caster"],
	}
	var bow_action: Dictionary = {
		"label": "长弓",
		"roll": "1d20+3",
		"damage": "1d8+2",
		"damage_type": "piercing",
		"range_ft": 150,
	}
	# Roll 12 + 3 = 15 vs AC 14 (three_quarters cover would be 19, ignored by sharpshooter!)
	var atk_res: Dictionary = rules.call("resolve_attack", sharp_attacker, covered_caster, bow_action, {
		"cover": "three_quarters",
		"manual_mode": "normal",
	}) as Dictionary
	_assert(bool(atk_res.get("hit", false)), "Sharpshooter ignores three_quarters cover and hits AC 14 with 15")
	_assert(int(atk_res.get("target_ac", 0)) == 14, "Sharpshooter effective target_ac == 14 (got %d)" % int(atk_res.get("target_ac", 0)))
	_assert(bool(atk_res.get("war_caster_adv", false)), "War Caster sets war_caster_adv = true")
	_assert(str(atk_res.get("summary_bbcode", "")).contains("战地施法者：专注豁免优势"), "Summary mentions War Caster concentration advantage")

	# 4. use_feature("second_wind") & use_feature("action_surge") + 短休恢复
	if fighter != null:
		var sw_res: Dictionary = rules.call("use_feature", fighter, "second_wind") as Dictionary
		_assert(bool(sw_res.get("ok", false)), "second_wind ok")
		var sw_heal: int = int(sw_res.get("heal_amount", 0))
		_assert(sw_heal >= 4 and sw_heal <= 13, "second_wind 1d10+3 heal in [4, 13] (got %d)" % sw_heal)
		_assert(int(fighter.features[0]["uses_current"]) == 1, "second_wind uses decremented to 1")

		var as_res: Dictionary = rules.call("use_feature", fighter, "action_surge") as Dictionary
		_assert(bool(as_res.get("ok", false)), "action_surge ok")
		_assert(bool(as_res.get("restore_action", false)), "action_surge sets restore_action = true")
		_assert(int(fighter.features[1]["uses_current"]) == 0, "action_surge uses decremented to 0")

		# Second action_surge should fail (0 uses left)
		var as_fail: Dictionary = rules.call("use_feature", fighter, "action_surge") as Dictionary
		_assert(not bool(as_fail.get("ok", true)), "action_surge fails when 0 uses left")

		# Short rest restores short-recharge features
		rules.call("apply_short_rest", fighter, 0)
		_assert(int(fighter.features[0]["uses_current"]) == 2, "short rest restores second_wind to 2")
		_assert(int(fighter.features[1]["uses_current"]) == 1, "short rest restores action_surge to 1")

	# 5. cast_spell 验证：fire_bolt / cure_wounds / magic_missile / bless + 长休恢复法术位
	var wizard: CharacterData = CharacterData.load_from_file("res://data/characters/wizard_lv3.json")
	_assert(wizard != null, "wizard_lv3.json loaded")
	if wizard != null:
		# int=16 (+3), PB=2 -> spell save DC = 13, spell attack = +5
		_assert(wizard.get_spell_save_dc() == 13, "Wizard spell save DC == 13 (got %d)" % wizard.get_spell_save_dc())
		_assert(wizard.get_spell_attack_bonus() == 5, "Wizard spell attack == +5 (got %d)" % wizard.get_spell_attack_bonus())

		var slots_before: int = wizard.get_slot_remaining(1)
		_assert(slots_before == 4, "Wizard starts with 4 level-1 slots")

		# fire_bolt (0-level cantrip) does not consume slot
		var fb_res: Dictionary = rules.call("cast_spell", wizard, "fire_bolt", -1, { "ac": 10 }) as Dictionary
		_assert(bool(fb_res.get("ok", false)), "fire_bolt ok")
		_assert(wizard.get_slot_remaining(1) == 4, "fire_bolt does not consume level-1 slot")

		# cure_wounds (2024 2d8+mod, consumes level-1 slot)
		var cw_res: Dictionary = rules.call("cast_spell", wizard, "cure_wounds", 1, {}) as Dictionary
		_assert(bool(cw_res.get("ok", false)), "cure_wounds ok")
		var cw_heal: int = int(cw_res.get("heal_amount", 0))
		_assert(cw_heal >= 5 and cw_heal <= 19, "cure_wounds 2d8+3 in [5, 19] (got %d)" % cw_heal)
		_assert(wizard.get_slot_remaining(1) == 3, "cure_wounds consumed 1 level-1 slot (rem 3)")

		# magic_missile (auto_hit 3d4+3, consumes level-1 slot)
		var mm_res: Dictionary = rules.call("cast_spell", wizard, "magic_missile", 1, { "ac": 25 }) as Dictionary
		_assert(bool(mm_res.get("ok", false)), "magic_missile ok")
		_assert(bool(mm_res.get("hit", false)), "magic_missile auto_hit == true")
		var mm_dmg: int = int(mm_res.get("final_damage", 0))
		_assert(mm_dmg >= 6 and mm_dmg <= 15, "magic_missile 3d4+3 in [6, 15] (got %d)" % mm_dmg)
		_assert(wizard.get_slot_remaining(1) == 2, "magic_missile consumed 1 level-1 slot (rem 2)")

		# bless (concentration = true, consumes level-1 slot)
		var bl_res: Dictionary = rules.call("cast_spell", wizard, "bless", 1, {}) as Dictionary
		_assert(bool(bl_res.get("ok", false)), "bless ok")
		_assert(bool(bl_res.get("apply_concentration", false)), "bless marks apply_concentration = true")
		_assert(wizard.get_slot_remaining(1) == 1, "bless consumed 1 level-1 slot (rem 1)")

		# Long rest restores all spell slots
		rules.call("apply_long_rest", wizard)
		_assert(wizard.get_slot_remaining(1) == 4, "long rest restores level-1 slots to 4 (got %d)" % wizard.get_slot_remaining(1))
		_assert(wizard.get_slot_remaining(2) == 2, "long rest restores level-2 slots to 2 (got %d)" % wizard.get_slot_remaining(2))

		# ActionBus dispatch CAST_SPELL & USE_FEATURE smoke test
		bus.call("register_token_hp", "wiz_1", 10, 20)
		bus.call("register_token_conditions", "wiz_1", [], 0)
		var ok_cast: bool = bool(bus.call("dispatch", {
			"type": "CAST_SPELL",
			"instance_id": "wiz_1",
			"character_data": wizard,
			"spell_id": "bless",
			"slot_level": 1,
		}))
		_assert(ok_cast, "ActionBus CAST_SPELL succeeded")

	if _failures.is_empty():
		print("TEST_FEATURES_FEATS_SPELLS_PASS")
		quit(0)
	else:
		print("TEST_FEATURES_FEATS_SPELLS_FAIL: %d failures" % _failures.size())
		quit(1)
