class_name CharacterBuilder5r
extends RefCounted

const _ABILITY_KEYS: Array[String] = ["str", "dex", "con", "int", "wis", "cha"]
const _POINT_BUY_COST: Dictionary = {
	8: 0,
	9: 1,
	10: 2,
	11: 3,
	12: 4,
	13: 5,
	14: 7,
	15: 9,
}


static func get_standard_array() -> Array[int]:
	return [15, 14, 13, 12, 10, 8]


static func validate_point_buy(base_scores: Dictionary, budget: int = 27) -> Dictionary:
	var points_spent: int = 0
	for key: String in _ABILITY_KEYS:
		if not base_scores.has(key):
			return {
				"valid": false,
				"points_spent": 0,
				"remaining": budget,
				"reason": "missing_ability_%s" % key,
			}
		var score: int = int(base_scores.get(key, 0))
		if score < 8 or score > 15:
			return {
				"valid": false,
				"points_spent": 0,
				"remaining": budget,
				"reason": "score_out_of_range_%s" % key,
			}
		points_spent += int(_POINT_BUY_COST.get(score, 999))
	var remaining: int = budget - points_spent
	return {
		"valid": (points_spent <= budget),
		"points_spent": points_spent,
		"remaining": remaining,
		"reason": "" if points_spent <= budget else "budget_exceeded",
	}


static func build_character(spec: Dictionary) -> Dictionary:
	var compendium: Node = _get_compendium()
	if compendium == null:
		return {}

	var class_id: String = str(spec.get("class_id", "")).strip_edges().to_lower()
	var species_id: String = str(spec.get("species_id", "")).strip_edges().to_lower()
	var background_id: String = str(spec.get("background_id", "")).strip_edges().to_lower()
	if class_id.is_empty() or species_id.is_empty() or background_id.is_empty():
		return {}

	var class_data: Dictionary = compendium.call("get_class_data", class_id) as Dictionary
	var species_data: Dictionary = compendium.call("get_species", species_id) as Dictionary
	var background_data: Dictionary = compendium.call("get_background", background_id) as Dictionary
	if class_data.is_empty() or species_data.is_empty() or background_data.is_empty():
		return {}

	var base_abilities: Dictionary = _normalize_ability_scores(spec.get("ability_scores", {}))
	if base_abilities.is_empty():
		return {}

	var ability_method: String = str(spec.get("ability_method", "manual")).strip_edges().to_lower()
	if ability_method == "point_buy":
		var pb_res: Dictionary = validate_point_buy(base_abilities, 27)
		if not bool(pb_res.get("valid", false)):
			return {}
	elif ability_method == "standard_array":
		var scores: Array[int] = []
		for key: String in _ABILITY_KEYS:
			scores.append(int(base_abilities.get(key, 0)))
		scores.sort()
		var standard: Array[int] = get_standard_array().duplicate()
		standard.sort()
		if scores != standard:
			return {}

	var final_abilities: Dictionary = base_abilities.duplicate(true)
	var background_bonuses: Dictionary = spec.get("background_bonuses", {}) as Dictionary
	for key: String in _ABILITY_KEYS:
		if background_bonuses.has(key):
			final_abilities[key] = int(final_abilities.get(key, 10)) + int(background_bonuses.get(key, 0))

	var class_display_name: String = str(class_data.get("name", class_id))
	var hit_die_text: String = _normalize_hit_die(str(class_data.get("hit_die", "d8")))
	var hit_die_sides: int = _hit_die_sides(hit_die_text)
	var con_mod: int = CharacterData.get_ability_modifier(int(final_abilities.get("con", 10)))
	var dex_mod: int = CharacterData.get_ability_modifier(int(final_abilities.get("dex", 10)))
	var wis_mod: int = CharacterData.get_ability_modifier(int(final_abilities.get("wis", 10)))
	var pb: int = int(compendium.call("get_proficiency_bonus", 1))

	var feats: Array[String] = _extract_string_array(spec.get("feats", []))
	var origin_feat: String = str(background_data.get("origin_feat", "")).strip_edges().to_lower()
	if not origin_feat.is_empty() and not feats.has(origin_feat):
		feats.append(origin_feat)

	var hp_level_1: int = hit_die_sides + con_mod
	if feats.has("tough"):
		hp_level_1 += 2
	hp_level_1 = maxi(1, hp_level_1)

	var proficient_saves: Array[String] = _extract_string_array(class_data.get("saving_throws", []))
	var proficient_skills: Array[String] = _extract_string_array(spec.get("skill_proficiencies", []))
	for bg_skill: String in _extract_string_array(background_data.get("skills", [])):
		if not proficient_skills.has(bg_skill):
			proficient_skills.append(bg_skill)

	var known_spells: Array[String] = _extract_string_array(spec.get("spells_known", []))
	for innate_spell: String in _extract_string_array(species_data.get("innate_spells", [])):
		if not known_spells.has(innate_spell):
			known_spells.append(innate_spell)

	var weapon_ids: Array[String] = _extract_string_array(spec.get("weapon_ids", []))
	var weapon_masteries: Array[String] = _extract_string_array(spec.get("weapon_masteries", []))
	var quick_actions: Array[Dictionary] = _build_weapon_actions(weapon_ids, final_abilities, pb, compendium)
	var armor_id: String = str(spec.get("armor_id", "unarmored")).strip_edges().to_lower()
	var has_shield: bool = bool(spec.get("shield", false))
	var ac: int = int(compendium.call(
		"compute_armor_ac",
		armor_id,
		has_shield,
		dex_mod,
		con_mod,
		wis_mod,
		class_id,
		feats
	))

	var speed_ft: int = int(species_data.get("speed_ft", 30))
	var spellcasting_ability: String = str(class_data.get("spellcasting_ability", "int")).strip_edges().to_lower()
	if spellcasting_ability.is_empty():
		spellcasting_ability = "int"
	var spell_slots: Dictionary = _normalize_spell_slots(
		compendium.call("get_spell_slots_for_class_level", class_id, 1) as Dictionary
	)
	var features: Array[Dictionary] = []
	for feat_id: String in _collect_class_features_at_level(class_data, 1):
		features.append(_feature_entry(feat_id, compendium))

	var out: Dictionary = {
		"name": str(spec.get("name", "Unnamed")),
		"level": 1,
		"class": class_display_name,
		"class_id": class_id,
		"subclass_id": "",
		"species_id": species_id,
		"background_id": background_id,
		"size": str(species_data.get("size", "Medium")),
		"speed_ft": speed_ft,
		"darkvision_ft": int(species_data.get("darkvision_ft", 0)),
		"resistances": _extract_string_array(species_data.get("resistances", [])),
		"origin_feat": origin_feat,
		"proficiency_bonus": pb,
		"ac": ac,
		"hp_max": hp_level_1,
		"hp_current": hp_level_1,
		"hp": hp_level_1,
		"max_hp": hp_level_1,
		"temp_hp": 0,
		"abilities": final_abilities,
		"proficient_saves": proficient_saves,
		"proficient_skills": proficient_skills,
		"expertise_skills": [],
		"jack_of_all_trades": false,
		"feats": feats,
		"features": features,
		"known_spells": known_spells,
		"spells_known": known_spells.duplicate(),
		"spellcasting_ability": spellcasting_ability,
		"quick_actions": quick_actions,
		"spell_slots": spell_slots,
		"inventory": weapon_ids.duplicate(),
		"currency": {
			"gp": int(background_data.get("starting_gold", 0)),
			"sp": 0,
			"cp": 0,
		},
		"notes": "",
		"hit_die": hit_die_text,
		"hit_dice_remaining": 1,
		"exhaustion_level": 0,
		"conditions": [],
		"death_saves": {"successes": 0, "failures": 0},
		"damage_resistances": _extract_string_array(species_data.get("resistances", [])),
		"damage_immunities": [],
		"damage_vulnerabilities": [],
		"weapon_masteries": weapon_masteries,
		"weapon_ids": weapon_ids,
		"armor_id": armor_id,
		"shield": has_shield,
	}
	return out


static func level_up(character_data: Dictionary, choices: Dictionary = {}) -> Dictionary:
	var out: Dictionary = character_data.duplicate(true)
	var current_level: int = int(out.get("level", 1))
	if current_level >= 20:
		out["at_max_level"] = true
		return out

	var new_level: int = current_level + 1
	var class_id: String = str(out.get("class_id", out.get("class", ""))).strip_edges().to_lower()
	var compendium: Node = _get_compendium()
	var class_data: Dictionary = compendium.call("get_class_data", class_id) as Dictionary if compendium != null else {}

	var abilities: Dictionary = _normalize_ability_scores(out.get("abilities", {}))
	if abilities.is_empty():
		abilities = {
			"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10,
		}
	out["abilities"] = abilities

	var feats: Array[String] = _extract_string_array(out.get("feats", []))
	var has_tough_before: bool = feats.has("tough")
	var hit_die: String = _normalize_hit_die(str(out.get("hit_die", class_data.get("hit_die", "d8"))))
	out["hit_die"] = hit_die
	var hit_die_sides: int = _hit_die_sides(hit_die)
	var con_mod: int = CharacterData.get_ability_modifier(int(abilities.get("con", 10)))

	var hp_gain: int = int(floor(float(hit_die_sides) / 2.0)) + 1 + con_mod
	if choices.has("hp_roll"):
		hp_gain = int(choices.get("hp_roll", 1)) + con_mod
	hp_gain = maxi(1, hp_gain)
	if has_tough_before:
		hp_gain += 2

	var hp_max: int = maxi(1, int(out.get("hp_max", out.get("max_hp", 1))))
	var hp_current: int = maxi(0, int(out.get("hp_current", out.get("hp", hp_max))))
	hp_max += hp_gain
	hp_current += hp_gain
	out["hp_max"] = hp_max
	out["max_hp"] = hp_max
	out["hp_current"] = hp_current
	out["hp"] = hp_current

	out["level"] = new_level
	out["hit_dice_remaining"] = maxi(new_level, int(out.get("hit_dice_remaining", new_level)))
	if compendium != null:
		out["proficiency_bonus"] = int(compendium.call("get_proficiency_bonus", new_level))
		var slots_raw: Dictionary = compendium.call("get_spell_slots_for_class_level", class_id, new_level) as Dictionary
		out["spell_slots"] = _normalize_spell_slots(slots_raw)

	if new_level == 3:
		var subclass_id: String = str(choices.get("subclass_id", out.get("subclass_id", ""))).strip_edges().to_lower()
		if not subclass_id.is_empty():
			out["subclass_id"] = subclass_id

	var asi_levels: Array[int] = _asi_levels_for_class(class_id)
	var feat_added: String = ""
	if asi_levels.has(new_level):
		if choices.has("feat_id"):
			feat_added = str(choices.get("feat_id", "")).strip_edges().to_lower()
			if not feat_added.is_empty() and not feats.has(feat_added):
				feats.append(feat_added)
		elif choices.has("asi") and typeof(choices["asi"]) == TYPE_DICTIONARY:
			var cap: int = 30 if new_level >= 19 else 20
			var asi_dict: Dictionary = choices["asi"] as Dictionary
			for key: String in _ABILITY_KEYS:
				if not asi_dict.has(key):
					continue
				var next_score: int = int(abilities.get(key, 10)) + int(asi_dict.get(key, 0))
				abilities[key] = clampi(next_score, 1, cap)
			out["abilities"] = abilities

	if not feat_added.is_empty() and feat_added == "tough" and (not has_tough_before):
		var retro_bonus: int = 2 * new_level
		hp_max = int(out.get("hp_max", hp_max)) + retro_bonus
		hp_current = int(out.get("hp_current", hp_current)) + retro_bonus
		out["hp_max"] = hp_max
		out["max_hp"] = hp_max
		out["hp_current"] = hp_current
		out["hp"] = hp_current

	out["feats"] = feats

	var features: Array[Dictionary] = _extract_feature_entries(out.get("features", []))
	var known_feature_ids: Array[String] = []
	for feature_entry: Dictionary in features:
		var fid: String = str(feature_entry.get("id", "")).strip_edges().to_lower()
		if not fid.is_empty() and not known_feature_ids.has(fid):
			known_feature_ids.append(fid)

	if not class_data.is_empty():
		for feat_id: String in _collect_class_features_at_level(class_data, new_level):
			if not known_feature_ids.has(feat_id):
				features.append(_feature_entry(feat_id, compendium))
				known_feature_ids.append(feat_id)

	var subclass_id_final: String = str(out.get("subclass_id", "")).strip_edges().to_lower()
	if compendium != null and not subclass_id_final.is_empty():
		var subclass_data: Dictionary = compendium.call("get_subclass_data", subclass_id_final) as Dictionary
		var sub_feats_map: Dictionary = subclass_data.get("features_by_level", {}) as Dictionary
		var sub_new: Array[String] = _extract_feature_ids_for_level(sub_feats_map, new_level)
		for feat_id: String in sub_new:
			if not known_feature_ids.has(feat_id):
				features.append(_feature_entry(feat_id, compendium))
				known_feature_ids.append(feat_id)

	out["features"] = features

	var known_spells: Array[String] = _extract_string_array(out.get("known_spells", out.get("spells_known", [])))
	if choices.has("new_spells") and typeof(choices["new_spells"]) == TYPE_ARRAY:
		for item: Variant in choices["new_spells"] as Array:
			var sid: String = str(item).strip_edges().to_lower()
			if not sid.is_empty() and not known_spells.has(sid):
				known_spells.append(sid)
	out["known_spells"] = known_spells
	out["spells_known"] = known_spells.duplicate()
	return out


static func _build_weapon_actions(
	weapon_ids: Array[String],
	abilities: Dictionary,
	pb: int,
	compendium: Node
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var str_mod: int = CharacterData.get_ability_modifier(int(abilities.get("str", 10)))
	var dex_mod: int = CharacterData.get_ability_modifier(int(abilities.get("dex", 10)))
	for wid: String in weapon_ids:
		var weapon: Dictionary = compendium.call("get_weapon", wid) as Dictionary
		if weapon.is_empty():
			continue
		var props: Array[String] = _extract_string_array(weapon.get("properties", []))
		var category: String = str(weapon.get("category", "")).strip_edges().to_lower()
		var ranged: bool = category.contains("ranged")
		var ability_mod: int = dex_mod if ranged else str_mod
		if props.has("finesse"):
			ability_mod = maxi(str_mod, dex_mod)
		var attack_mod: int = pb + ability_mod
		var roll_formula: String = _d20_formula(attack_mod)
		var damage_formula: String = str(weapon.get("damage_dice", "1"))
		if ability_mod > 0:
			damage_formula += "+%d" % ability_mod
		elif ability_mod < 0:
			damage_formula += "%d" % ability_mod
		var range_ft: int = int(weapon.get("range_ft", 0))
		out.append({
			"id": wid,
			"label": str(weapon.get("name_zh", weapon.get("name", wid))),
			"roll": roll_formula,
			"damage": damage_formula,
			"damage_type": str(weapon.get("damage_type", "bludgeoning")),
			"range_ft": 5 if range_ft <= 0 else range_ft,
			"mastery": str(weapon.get("mastery", "")).strip_edges().to_lower(),
			"ability_mod": ability_mod,
			"heavy": props.has("heavy"),
		})
	return out


static func _feature_entry(feature_id: String, compendium: Node) -> Dictionary:
	var clean_id: String = feature_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return {}
	var fdef: Dictionary = compendium.call("get_feature", clean_id) as Dictionary if compendium != null else {}
	var uses_max: int = maxi(0, int(fdef.get("default_uses", 0)))
	return {
		"id": clean_id,
		"uses_max": uses_max,
		"uses_current": uses_max,
		"recharge": str(fdef.get("recharge", "passive")).strip_edges().to_lower(),
	}


static func _collect_class_features_at_level(class_data: Dictionary, level: int) -> Array[String]:
	var features_map: Dictionary = class_data.get("features_by_level", {}) as Dictionary
	return _extract_feature_ids_for_level(features_map, level)


static func _extract_feature_ids_for_level(features_map: Dictionary, level: int) -> Array[String]:
	var out: Array[String] = []
	var key: String = str(level)
	var arr: Array = features_map.get(key, []) as Array
	for item: Variant in arr:
		var fid: String = str(item).strip_edges().to_lower()
		if not fid.is_empty() and not out.has(fid):
			out.append(fid)
	return out


static func _normalize_spell_slots(raw_slots: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key_var: Variant in raw_slots.keys():
		var key: String = str(key_var)
		var val: Variant = raw_slots[key_var]
		if key == "pact_slots" or key == "pact_slot_level":
			out[key] = int(val)
			continue
		if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
			var count: int = maxi(0, int(val))
			out[key] = {"max": count, "remaining": count}
		elif typeof(val) == TYPE_DICTIONARY:
			var d: Dictionary = val as Dictionary
			var max_v: int = maxi(0, int(d.get("max", d.get("remaining", 0))))
			var rem_v: int = clampi(int(d.get("remaining", max_v)), 0, max_v)
			out[key] = {"max": max_v, "remaining": rem_v}
	return out


static func _normalize_ability_scores(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var src: Dictionary = raw as Dictionary
	var out: Dictionary = {}
	for key: String in _ABILITY_KEYS:
		if not src.has(key):
			return {}
		out[key] = int(src.get(key, 10))
	return out


static func _extract_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw as Array:
		var clean: String = str(item).strip_edges().to_lower()
		if not clean.is_empty() and not out.has(clean):
			out.append(clean)
	return out


static func _extract_feature_entries(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw as Array:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


static func _normalize_hit_die(raw: String) -> String:
	var clean: String = raw.strip_edges().to_lower()
	if clean.is_empty():
		return "1d8"
	if clean.begins_with("d"):
		return "1%s" % clean
	return clean


static func _hit_die_sides(hit_die: String) -> int:
	var clean: String = _normalize_hit_die(hit_die)
	var parts: PackedStringArray = clean.split("d")
	if parts.size() != 2:
		return 8
	return maxi(1, int(parts[1]))


static func _asi_levels_for_class(class_id: String) -> Array[int]:
	var out: Array[int] = [4, 8, 12, 16, 19]
	if class_id == "fighter":
		out.append(6)
		out.append(14)
	elif class_id == "rogue":
		out.append(10)
	out.sort()
	return out


static func _d20_formula(mod: int) -> String:
	if mod > 0:
		return "1d20+%d" % mod
	if mod < 0:
		return "1d20%d" % mod
	return "1d20"


static func _get_compendium() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Compendium5r")
