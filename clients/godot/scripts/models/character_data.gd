class_name CharacterData
extends RefCounted

const SKILL_TO_ABILITY: Dictionary = {
	"acrobatics": "dex",
	"animal_handling": "wis",
	"arcana": "int",
	"athletics": "str",
	"deception": "cha",
	"history": "int",
	"insight": "wis",
	"intimidation": "cha",
	"investigation": "int",
	"medicine": "wis",
	"nature": "int",
	"perception": "wis",
	"performance": "cha",
	"persuasion": "cha",
	"religion": "int",
	"sleight_of_hand": "dex",
	"stealth": "dex",
	"survival": "wis",
}

var name: String = ""
var level: int = 1
var char_class: String = ""
var proficiency_bonus: int = 2
var ac: int = 10
var hp_max: int = 10
var hp_current: int = 10
var speed_ft: int = 30
## Alternate schema aliases used by capture tooling / external binders.
var character_name: String:
	get:
		return name
	set(value):
		name = value
var current_hp: int:
	get:
		return hp_current
	set(value):
		hp_current = value
var max_hp: int:
	get:
		return hp_max
	set(value):
		hp_max = value
var armor_class: int:
	get:
		return ac
	set(value):
		ac = value
var temp_hp: int = 0
var abilities: Dictionary = {
	"str": 10,
	"dex": 10,
	"con": 10,
	"int": 10,
	"wis": 10,
	"cha": 10,
}
var proficient_saves: Array[String] = []
var proficient_skills: Array[String] = []
var expertise_skills: Array[String] = []
var jack_of_all_trades: bool = false
var feats: Array[String] = []
var features: Array[Dictionary] = []
var known_spells: Array[String] = []
var spellcasting_ability: String = "int"
var quick_actions: Array[Dictionary] = []
var spell_slots: Dictionary = {}
var inventory: Array[String] = []
var currency: Dictionary = { "gp": 0, "sp": 0, "cp": 0 }
var notes: String = ""
var hit_die: String = "1d8"
var hit_dice_remaining: int = 1
var exhaustion_level: int = 0
var conditions: Array[String] = []
var death_saves: Dictionary = { "successes": 0, "failures": 0 }
var damage_resistances: Array[String] = []
var damage_immunities: Array[String] = []
var damage_vulnerabilities: Array[String] = []
## Multiclass / grimoire sheet extensions (Batch B). Absent in legacy JSON → empty defaults.
var class_id: String = ""
var subclass_id: String = ""
var classes: Array[Dictionary] = []
var hit_dice_pools: Dictionary = {}
var pact_slots: Dictionary = {}
var prepared_spells: Array[String] = []
var metamagic_options: Array[String] = []
var eldritch_invocations: Array[String] = []
var attunement_slots: int = 3
var attuned_items: Array[Dictionary] = []


static func load_from_file(path: String) -> CharacterData:
	if not FileAccess.file_exists(path):
		push_error("CharacterData: file not found at %s" % path)
		return null
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("CharacterData: invalid JSON in %s" % path)
		return null
	return from_dict(parsed as Dictionary)


func save_to_file(path: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "  ") + "\n")
	file.close()
	return OK


static func from_dict(data: Dictionary) -> CharacterData:
	var c: CharacterData = CharacterData.new()
	c.name = str(data.get("name", data.get("character_name", "")))
	c.level = int(data.get("level", 1))
	c.char_class = str(data.get("class", data.get("class_id", "")))
	c.proficiency_bonus = int(data.get("proficiency_bonus", 2))
	c.ac = int(data.get("ac", data.get("armor_class", 10)))
	c.hp_max = int(data.get("hp_max", data.get("max_hp", 10)))
	c.hp_current = int(data.get("hp_current", data.get("current_hp", data.get("hp", c.hp_max))))
	c.speed_ft = int(data.get("speed_ft", data.get("base_speed_ft", 30)))

	if data.has("abilities") and typeof(data["abilities"]) == TYPE_DICTIONARY:
		var ab: Dictionary = data["abilities"] as Dictionary
		for key: String in ["str", "dex", "con", "int", "wis", "cha"]:
			c.abilities[key] = int(ab.get(key, 10))

	c.proficient_saves.clear()
	if data.has("proficient_saves") and typeof(data["proficient_saves"]) == TYPE_ARRAY:
		for item: Variant in data["proficient_saves"] as Array:
			c.proficient_saves.append(str(item))

	c.proficient_skills.clear()
	if data.has("proficient_skills") and typeof(data["proficient_skills"]) == TYPE_ARRAY:
		for item: Variant in data["proficient_skills"] as Array:
			c.proficient_skills.append(str(item))

	c.expertise_skills.clear()
	if data.has("expertise_skills") and typeof(data["expertise_skills"]) == TYPE_ARRAY:
		for item: Variant in data["expertise_skills"] as Array:
			var sid: String = str(item)
			if not c.expertise_skills.has(sid):
				c.expertise_skills.append(sid)

	c.jack_of_all_trades = bool(data.get("jack_of_all_trades", false))

	c.feats.clear()
	if data.has("feats") and typeof(data["feats"]) == TYPE_ARRAY:
		for item: Variant in data["feats"] as Array:
			var fid: String = str(item).strip_edges().to_lower()
			if not fid.is_empty() and not c.feats.has(fid):
				c.feats.append(fid)

	c.features.clear()
	if data.has("features") and typeof(data["features"]) == TYPE_ARRAY:
		for item: Variant in data["features"] as Array:
			if typeof(item) == TYPE_DICTIONARY:
				var fd: Dictionary = item as Dictionary
				var uses_max: int = maxi(0, int(fd.get("uses_max", 0)))
				var uses_cur: int = clampi(int(fd.get("uses_current", uses_max)), 0, uses_max)
				c.features.append({
					"id": str(fd.get("id", "")).strip_edges().to_lower(),
					"uses_max": uses_max,
					"uses_current": uses_cur,
					"recharge": str(fd.get("recharge", "passive")).strip_edges().to_lower(),
				})

	c.known_spells.clear()
	if data.has("known_spells") and typeof(data["known_spells"]) == TYPE_ARRAY:
		for item: Variant in data["known_spells"] as Array:
			var spid: String = str(item).strip_edges().to_lower()
			if not spid.is_empty() and not c.known_spells.has(spid):
				c.known_spells.append(spid)

	c.spellcasting_ability = str(data.get("spellcasting_ability", "int")).strip_edges().to_lower()
	if not ["str", "dex", "con", "int", "wis", "cha"].has(c.spellcasting_ability):
		c.spellcasting_ability = "int"

	c.quick_actions.clear()
	if data.has("quick_actions") and typeof(data["quick_actions"]) == TYPE_ARRAY:
		for item: Variant in data["quick_actions"] as Array:
			if typeof(item) == TYPE_DICTIONARY:
				c.quick_actions.append((item as Dictionary).duplicate(true))

	if data.has("spell_slots") and typeof(data["spell_slots"]) == TYPE_DICTIONARY:
		c.spell_slots = (data["spell_slots"] as Dictionary).duplicate(true)

	c.inventory.clear()
	if data.has("inventory") and typeof(data["inventory"]) == TYPE_ARRAY:
		for item: Variant in data["inventory"] as Array:
			c.inventory.append(str(item))

	if data.has("currency") and typeof(data["currency"]) == TYPE_DICTIONARY:
		var cur: Dictionary = data["currency"] as Dictionary
		c.currency = {
			"gp": int(cur.get("gp", 0)),
			"sp": int(cur.get("sp", 0)),
			"cp": int(cur.get("cp", 0)),
		}

	c.notes = str(data.get("notes", ""))
	c.hit_die = str(data.get("hit_die", "1d8"))
	c.hit_dice_remaining = int(data.get("hit_dice_remaining", maxi(1, c.level)))
	c.exhaustion_level = clampi(int(data.get("exhaustion_level", 0)), 0, 6)

	c.conditions.clear()
	if data.has("conditions") and typeof(data["conditions"]) == TYPE_ARRAY:
		for item: Variant in data["conditions"] as Array:
			c.conditions.append(str(item))

	if data.has("death_saves") and typeof(data["death_saves"]) == TYPE_DICTIONARY:
		var ds: Dictionary = data["death_saves"] as Dictionary
		c.death_saves = {
			"successes": clampi(int(ds.get("successes", 0)), 0, 3),
			"failures": clampi(int(ds.get("failures", 0)), 0, 3),
		}
	else:
		c.death_saves = { "successes": 0, "failures": 0 }

	c.damage_resistances.clear()
	if data.has("damage_resistances") and typeof(data["damage_resistances"]) == TYPE_ARRAY:
		for item: Variant in data["damage_resistances"] as Array:
			c.damage_resistances.append(str(item))

	c.damage_immunities.clear()
	if data.has("damage_immunities") and typeof(data["damage_immunities"]) == TYPE_ARRAY:
		for item: Variant in data["damage_immunities"] as Array:
			c.damage_immunities.append(str(item))

	c.damage_vulnerabilities.clear()
	if data.has("damage_vulnerabilities") and typeof(data["damage_vulnerabilities"]) == TYPE_ARRAY:
		for item: Variant in data["damage_vulnerabilities"] as Array:
			c.damage_vulnerabilities.append(str(item))

	c.class_id = str(data.get("class_id", "")).strip_edges().to_lower()
	c.subclass_id = str(data.get("subclass_id", "")).strip_edges().to_lower()

	c.classes.clear()
	if data.has("classes") and typeof(data["classes"]) == TYPE_ARRAY:
		for item: Variant in data["classes"] as Array:
			if typeof(item) == TYPE_DICTIONARY:
				c.classes.append((item as Dictionary).duplicate(true))

	if data.has("hit_dice_pools") and typeof(data["hit_dice_pools"]) == TYPE_DICTIONARY:
		c.hit_dice_pools = (data["hit_dice_pools"] as Dictionary).duplicate(true)

	if data.has("pact_slots") and typeof(data["pact_slots"]) == TYPE_DICTIONARY:
		c.pact_slots = (data["pact_slots"] as Dictionary).duplicate(true)

	c.prepared_spells.clear()
	if data.has("prepared_spells") and typeof(data["prepared_spells"]) == TYPE_ARRAY:
		for item: Variant in data["prepared_spells"] as Array:
			var spid: String = str(item).strip_edges().to_lower()
			if not spid.is_empty() and not c.prepared_spells.has(spid):
				c.prepared_spells.append(spid)

	c.metamagic_options.clear()
	if data.has("metamagic_options") and typeof(data["metamagic_options"]) == TYPE_ARRAY:
		for item: Variant in data["metamagic_options"] as Array:
			var mid: String = str(item).strip_edges().to_lower()
			if not mid.is_empty() and not c.metamagic_options.has(mid):
				c.metamagic_options.append(mid)

	c.eldritch_invocations.clear()
	if data.has("eldritch_invocations") and typeof(data["eldritch_invocations"]) == TYPE_ARRAY:
		for item: Variant in data["eldritch_invocations"] as Array:
			var iid: String = str(item).strip_edges().to_lower()
			if not iid.is_empty() and not c.eldritch_invocations.has(iid):
				c.eldritch_invocations.append(iid)

	c.attunement_slots = clampi(int(data.get("attunement_slots", 3)), 0, 3)
	c.attuned_items.clear()
	if data.has("attuned_items") and typeof(data["attuned_items"]) == TYPE_ARRAY:
		for item: Variant in data["attuned_items"] as Array:
			if typeof(item) == TYPE_DICTIONARY:
				c.attuned_items.append((item as Dictionary).duplicate(true))

	return c


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"name": name,
		"level": level,
		"class": char_class,
		"proficiency_bonus": proficiency_bonus,
		"ac": ac,
		"hp_max": hp_max,
		"hp_current": hp_current,
		"speed_ft": speed_ft,
		"abilities": abilities.duplicate(true),
		"proficient_saves": proficient_saves.duplicate(),
		"proficient_skills": proficient_skills.duplicate(),
		"expertise_skills": expertise_skills.duplicate(),
		"jack_of_all_trades": jack_of_all_trades,
		"feats": feats.duplicate(),
		"features": features.duplicate(true),
		"known_spells": known_spells.duplicate(),
		"spellcasting_ability": spellcasting_ability,
		"quick_actions": quick_actions.duplicate(true),
		"spell_slots": spell_slots.duplicate(true),
		"inventory": inventory.duplicate(),
		"currency": currency.duplicate(true),
		"notes": notes,
		"hit_die": hit_die,
		"hit_dice_remaining": hit_dice_remaining,
		"exhaustion_level": exhaustion_level,
		"conditions": conditions.duplicate(),
		"death_saves": death_saves.duplicate(true),
		"damage_resistances": damage_resistances.duplicate(),
		"damage_immunities": damage_immunities.duplicate(),
		"damage_vulnerabilities": damage_vulnerabilities.duplicate(),
	}
	if not class_id.is_empty():
		out["class_id"] = class_id
	if not subclass_id.is_empty():
		out["subclass_id"] = subclass_id
	if not classes.is_empty():
		out["classes"] = classes.duplicate(true)
	if not hit_dice_pools.is_empty():
		out["hit_dice_pools"] = hit_dice_pools.duplicate(true)
	if not pact_slots.is_empty():
		out["pact_slots"] = pact_slots.duplicate(true)
	if not prepared_spells.is_empty():
		out["prepared_spells"] = prepared_spells.duplicate()
	if not metamagic_options.is_empty():
		out["metamagic_options"] = metamagic_options.duplicate()
	if not eldritch_invocations.is_empty():
		out["eldritch_invocations"] = eldritch_invocations.duplicate()
	out["attunement_slots"] = attunement_slots
	if not attuned_items.is_empty():
		out["attuned_items"] = attuned_items.duplicate(true)
	return out


static func get_ability_modifier(score: int) -> int:
	return floori((score - 10) / 2.0)


func get_save_modifier(ability_id: String) -> int:
	var score: int = int(abilities.get(ability_id, 10))
	var mod: int = get_ability_modifier(score)
	if proficient_saves.has(ability_id):
		mod += proficiency_bonus
	return mod


func get_skill_proficiency_level(skill_id: String) -> int:
	if expertise_skills.has(skill_id):
		return 2
	if proficient_skills.has(skill_id):
		return 1
	return 0


func cycle_skill_proficiency(skill_id: String) -> int:
	var cur_lvl: int = get_skill_proficiency_level(skill_id)
	var next_lvl: int = (cur_lvl + 1) % 3
	proficient_skills.erase(skill_id)
	expertise_skills.erase(skill_id)
	if next_lvl == 1:
		proficient_skills.append(skill_id)
	elif next_lvl == 2:
		proficient_skills.append(skill_id)
		expertise_skills.append(skill_id)
	return next_lvl


func get_skill_modifier(skill_id: String) -> int:
	if not SKILL_TO_ABILITY.has(skill_id):
		return 0
	var ability_id: String = str(SKILL_TO_ABILITY[skill_id])
	var score: int = int(abilities.get(ability_id, 10))
	var mod: int = get_ability_modifier(score)
	var prof_lvl: int = get_skill_proficiency_level(skill_id)
	if prof_lvl == 2:
		mod += 2 * proficiency_bonus
	elif prof_lvl == 1:
		mod += proficiency_bonus
	elif jack_of_all_trades:
		mod += floori(float(proficiency_bonus) / 2.0)
	return mod


func get_passive_score(skill_id: String) -> int:
	return 10 + get_skill_modifier(skill_id)


func has_feat(feat_id: String) -> bool:
	var key: String = feat_id.strip_edges().to_lower()
	for f: String in feats:
		if f.strip_edges().to_lower() == key:
			return true
	return false


func get_initiative_bonus() -> int:
	var dex_mod: int = get_ability_modifier(int(abilities.get("dex", 10)))
	if has_feat("alert"):
		return dex_mod + proficiency_bonus
	return dex_mod


func get_spellcasting_modifier() -> int:
	var score: int = int(abilities.get(spellcasting_ability, 10))
	return get_ability_modifier(score)


func get_spell_save_dc() -> int:
	return 8 + proficiency_bonus + get_spellcasting_modifier()


func get_spell_attack_bonus() -> int:
	return proficiency_bonus + get_spellcasting_modifier()


func get_slot_max(slot_level: int) -> int:
	var key: String = str(slot_level)
	if not spell_slots.has(key):
		return 0
	var val: Variant = spell_slots[key]
	if typeof(val) == TYPE_DICTIONARY:
		return maxi(0, int((val as Dictionary).get("max", 0)))
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return maxi(0, int(val))
	if typeof(val) == TYPE_STRING:
		var parts: PackedStringArray = str(val).split("/")
		if parts.size() == 2:
			return maxi(0, int(parts[1]))
		return maxi(0, int(val))
	return 0


func get_slot_remaining(slot_level: int) -> int:
	var key: String = str(slot_level)
	if not spell_slots.has(key):
		return 0
	var val: Variant = spell_slots[key]
	if typeof(val) == TYPE_DICTIONARY:
		var d: Dictionary = val as Dictionary
		var rem: int = int(d.get("remaining", d.get("current", d.get("max", 0))))
		return clampi(rem, 0, maxi(0, int(d.get("max", 0))))
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return maxi(0, int(val))
	if typeof(val) == TYPE_STRING:
		var parts: PackedStringArray = str(val).split("/")
		return maxi(0, int(parts[0]))
	return 0


func consume_spell_slot(slot_level: int) -> bool:
	if slot_level <= 0:
		return true
	var rem: int = get_slot_remaining(slot_level)
	if rem <= 0:
		return false
	var max_v: int = get_slot_max(slot_level)
	spell_slots[str(slot_level)] = {
		"max": max_v,
		"remaining": rem - 1,
	}
	return true


func restore_all_spell_slots() -> void:
	for k_var: Variant in spell_slots.keys():
		var lvl: int = int(str(k_var))
		var max_v: int = get_slot_max(lvl)
		spell_slots[str(k_var)] = {
			"max": max_v,
			"remaining": max_v,
			"current": max_v,
		}


func get_class_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not classes.is_empty():
		for entry: Dictionary in classes:
			out.append(entry.duplicate(true))
		return out
	var fallback_id: String = class_id
	if fallback_id.is_empty():
		fallback_id = char_class.strip_edges().to_lower()
	if fallback_id.is_empty():
		return out
	out.append({
		"id": fallback_id,
		"name_zh": char_class,
		"level": level,
		"subclass_id": subclass_id,
	})
	return out


func get_multiclass_banner_text() -> String:
	var entries: Array[Dictionary] = get_class_entries()
	if entries.is_empty():
		return char_class if not char_class.is_empty() else "冒险者"
	var parts: PackedStringArray = PackedStringArray()
	for entry: Dictionary in entries:
		var label: String = str(entry.get("name_zh", entry.get("id", "?")))
		var lv: int = int(entry.get("level", 0))
		parts.append("%s%d" % [label, lv])
	return " / ".join(parts)


func get_hit_dice_pool_lines() -> Array[String]:
	var lines: Array[String] = []
	if hit_dice_pools.is_empty():
		lines.append("%dd%s  (%d 剩余)" % [
			maxi(1, level),
			hit_die.trim_prefix("1"),
			hit_dice_remaining,
		])
		return lines
	var keys: Array = hit_dice_pools.keys()
	keys.sort()
	for key_var: Variant in keys:
		var die_key: String = str(key_var)
		var pool_val: Variant = hit_dice_pools[key_var]
		var cur: int = 0
		var mx: int = 0
		if typeof(pool_val) == TYPE_DICTIONARY:
			var d: Dictionary = pool_val as Dictionary
			mx = int(d.get("max", 0))
			cur = int(d.get("current", d.get("remaining", mx)))
		else:
			mx = int(pool_val)
			cur = mx
		lines.append("%d%s (%d/%d)" % [mx, die_key, cur, mx])
	return lines


func is_spell_prepared(spell_id: String) -> bool:
	var key: String = spell_id.strip_edges().to_lower()
	if prepared_spells.is_empty():
		return known_spells.has(key)
	return prepared_spells.has(key)


func get_pact_slot_remaining() -> int:
	if pact_slots.is_empty():
		return 0
	return int(pact_slots.get("remaining", pact_slots.get("current", pact_slots.get("max", 0))))


func get_pact_slot_max() -> int:
	if pact_slots.is_empty():
		return 0
	return int(pact_slots.get("max", 0))


func get_pact_slot_level() -> int:
	if pact_slots.is_empty():
		return 0
	return int(pact_slots.get("level", 1))


func get_attuned_count() -> int:
	var count: int = 0
	for item: Dictionary in attuned_items:
		if bool(item.get("attuned", false)) and not str(item.get("id", "")).is_empty():
			count += 1
	return count
