extends SceneTree

var _failures: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: %s" % msg)


func _run() -> void:
	var compendium: Node = root.get_node_or_null("Compendium5r")
	_assert(compendium != null, "Compendium5r autoload exists")
	if compendium == null:
		_finish()
		return

	_test_json_counts(compendium)
	_test_proficiency_bonus(compendium)
	_test_spell_slots(compendium)
	_test_compute_armor_ac(compendium)
	_test_search(compendium)

	_finish()


func _test_json_counts(compendium: Node) -> void:
	var expected: Dictionary = {
		"res://data/rules_5r/classes.json": 12,
		"res://data/rules_5r/subclasses.json": 12,
		"res://data/rules_5r/species.json": 9,
		"res://data/rules_5r/backgrounds.json": 16,
		"res://data/rules_5r/feats.json": 35,
		"res://data/rules_5r/features.json": 60,
		"res://data/rules_5r/weapons.json": 38,
		"res://data/rules_5r/armors.json": 13,
		"res://data/rules_5r/spells.json": 250,
		"res://data/rules_5r/monsters.json": 100,
	}
	for path_var: Variant in expected.keys():
		var path: String = str(path_var)
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		_assert(typeof(parsed) == TYPE_ARRAY, "%s parses as array" % path)
		if typeof(parsed) != TYPE_ARRAY:
			continue
		var count: int = (parsed as Array).size()
		var min_expected: int = int(expected[path_var])
		if path.ends_with("classes.json") or path.ends_with("subclasses.json") or path.ends_with("species.json") or path.ends_with("backgrounds.json") or path.ends_with("armors.json"):
			_assert(count == min_expected, "%s count == %d (got %d)" % [path.get_file(), min_expected, count])
		else:
			_assert(count >= min_expected, "%s count >= %d (got %d)" % [path.get_file(), min_expected, count])

	_assert((compendium.call("get_all_classes") as Array).size() == 12, "get_all_classes() returns 12 classes")
	_assert(not (compendium.call("get_class_data", "fighter") as Dictionary).is_empty(), "fighter class data exists")
	_assert((compendium.call("get_subclasses_for_class", "fighter") as Array).size() >= 1, "fighter has at least one subclass")
	_assert(not (compendium.call("get_species", "human") as Dictionary).is_empty(), "human species exists")
	_assert(not (compendium.call("get_background", "soldier") as Dictionary).is_empty(), "soldier background exists")
	_assert((compendium.call("get_feats_by_category", "epic_boon") as Array).size() >= 4, "epic boons available")
	_assert(not (compendium.call("get_weapon", "longsword") as Dictionary).is_empty(), "longsword exists")
	_assert(not (compendium.call("get_armor", "plate") as Dictionary).is_empty(), "plate exists")
	_assert(not (compendium.call("get_spell", "fireball") as Dictionary).is_empty(), "fireball exists")
	_assert(not (compendium.call("get_monster", "goblin") as Dictionary).is_empty(), "goblin exists")
	_assert(not (compendium.call("get_monster", "lich") as Dictionary).is_empty(), "lich exists")


func _test_proficiency_bonus(compendium: Node) -> void:
	_assert(int(compendium.call("get_proficiency_bonus", 1)) == 2, "PB level 1 is +2")
	_assert(int(compendium.call("get_proficiency_bonus", 5)) == 3, "PB level 5 is +3")
	_assert(int(compendium.call("get_proficiency_bonus", 9)) == 4, "PB level 9 is +4")
	_assert(int(compendium.call("get_proficiency_bonus", 13)) == 5, "PB level 13 is +5")
	_assert(int(compendium.call("get_proficiency_bonus", 17)) == 6, "PB level 17 is +6")


func _test_spell_slots(compendium: Node) -> void:
	var wiz5: Dictionary = compendium.call("get_spell_slots_for_class_level", "wizard", 5) as Dictionary
	_assert(int(wiz5.get("1", 0)) == 4 and int(wiz5.get("2", 0)) == 3 and int(wiz5.get("3", 0)) == 2, "wizard lv5 slots = 4/3/2")

	var pal5: Dictionary = compendium.call("get_spell_slots_for_class_level", "paladin", 5) as Dictionary
	_assert(int(pal5.get("1", 0)) == 4 and int(pal5.get("2", 0)) == 2, "paladin lv5 slots = 4/2")

	var war5: Dictionary = compendium.call("get_spell_slots_for_class_level", "warlock", 5) as Dictionary
	_assert(int(war5.get("pact_slots", 0)) == 2 and int(war5.get("pact_slot_level", 0)) == 3, "warlock lv5 pact slots = 2@3rd")


func _test_compute_armor_ac(compendium: Node) -> void:
	var feats: Array[String] = ["fighting_style_defense"]
	var no_feats: Array[String] = []
	var plate_with_shield: int = int(compendium.call("compute_armor_ac", "plate", true, 0, 0, 0, "fighter", feats))
	_assert(plate_with_shield == 21, "plate + shield + defense style = 21 (got %d)" % plate_with_shield)

	var barb_unarmored: int = int(compendium.call("compute_armor_ac", "", false, 2, 3, 0, "barbarian", no_feats))
	_assert(barb_unarmored == 15, "barbarian unarmored 10+dex+con = 15 (got %d)" % barb_unarmored)

	var monk_unarmored: int = int(compendium.call("compute_armor_ac", "unarmored", false, 3, 0, 4, "monk", no_feats))
	_assert(monk_unarmored == 17, "monk unarmored 10+dex+wis = 17 (got %d)" % monk_unarmored)

	var half_plate_capped: int = int(compendium.call("compute_armor_ac", "half_plate", false, 4, 0, 0, "fighter", no_feats))
	_assert(half_plate_capped == 17, "half plate dex cap +2 applies (got %d)" % half_plate_capped)


func _test_search(compendium: Node) -> void:
	var wizard_level3: Array = compendium.call("search_spells", 3, "wizard", "", "") as Array
	_assert(wizard_level3.size() > 0, "search_spells level=3 class=wizard has results")
	_assert(_contains_id(wizard_level3, "fireball"), "search_spells includes fireball")

	var fire_query: Array = compendium.call("search_spells", -1, "", "", "fire") as Array
	_assert(fire_query.size() > 0, "search_spells query=fire has results")

	var undead_low_cr: Array = compendium.call("search_monsters", 1.0, "undead", "") as Array
	_assert(undead_low_cr.size() > 0, "search_monsters CR<=1 undead has results")
	_assert(_contains_id(undead_low_cr, "skeleton") or _contains_id(undead_low_cr, "zombie"), "undead search includes skeleton or zombie")

	var dragon_query: Array = compendium.call("search_monsters", 30.0, "", "young red dragon") as Array
	_assert(_contains_id(dragon_query, "young_red_dragon"), "query finds young_red_dragon")


func _contains_id(items: Array, expected_id: String) -> bool:
	var key: String = expected_id.strip_edges().to_lower()
	for item: Variant in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		if str(d.get("id", "")).strip_edges().to_lower() == key:
			return true
	return false


func _finish() -> void:
	if _failures.is_empty():
		print("TEST_BATCH1_COMPENDIUM_PASS")
		quit(0)
	else:
		print("TEST_BATCH1_COMPENDIUM_FAIL: %d failures" % _failures.size())
		quit(1)
