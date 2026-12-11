class_name BossMechanics5r
extends RefCounted

# 2024 D&D 5r (SRD 5.2) Boss / Monster Exclusive Combat Mechanics:
# - Legendary Resistance
# - Legendary Actions (reset on START_TURN)
# - Lair Actions (initiative 20, no same-id two rounds in a row)
# - Recharge 5-6 abilities (auto-roll expended on START_TURN)
# - Regeneration (suppressed by fire/acid damage until next turn)


static func normalize_traits(raw: Dictionary) -> Dictionary:
	var lr_max: int = maxi(0, int(raw.get("legendary_resistance_max", raw.get("legendary_resistance", 0))))
	var lr_cur: int = int(raw.get("legendary_resistance_current", lr_max))
	lr_cur = clampi(lr_cur, 0, maxi(lr_max, lr_cur))

	var la_max: int = maxi(0, int(raw.get("legendary_actions_max", raw.get("legendary_actions", 0))))
	var la_cur: int = int(raw.get("legendary_actions_current", la_max))
	la_cur = clampi(la_cur, 0, maxi(la_max, la_cur))

	var recharge_abilities: Dictionary = {}
	var raw_recharge: Variant = raw.get("recharge_abilities", {})
	if typeof(raw_recharge) == TYPE_DICTIONARY:
		for ability_id_var: Variant in (raw_recharge as Dictionary).keys():
			var ability_id: String = str(ability_id_var).strip_edges()
			if ability_id.is_empty():
				continue
			var entry_var: Variant = (raw_recharge as Dictionary)[ability_id_var]
			var entry: Dictionary = entry_var as Dictionary if typeof(entry_var) == TYPE_DICTIONARY else {}
			recharge_abilities[ability_id] = {
				"recharge_min": clampi(int(entry.get("recharge_min", 5)), 1, 6),
				"available": bool(entry.get("available", true)),
			}

	var regen_raw: Variant = raw.get("regeneration", {})
	var regeneration: Dictionary = {}
	if typeof(regen_raw) == TYPE_DICTIONARY and not (regen_raw as Dictionary).is_empty():
		var blocked: Array[String] = []
		var blocked_raw: Variant = (regen_raw as Dictionary).get("blocked_by_types", ["fire", "acid"])
		if typeof(blocked_raw) == TYPE_ARRAY:
			for t_var: Variant in blocked_raw as Array:
				var t: String = str(t_var).strip_edges().to_lower()
				if not t.is_empty() and not blocked.has(t):
					blocked.append(t)
		regeneration = {
			"hp": maxi(0, int((regen_raw as Dictionary).get("hp", 0))),
			"blocked_by_types": blocked,
			"suppressed": bool((regen_raw as Dictionary).get("suppressed", false)),
		}

	var lair_actions: Array = []
	var lair_raw: Variant = raw.get("lair_actions", [])
	if typeof(lair_raw) == TYPE_ARRAY:
		for item_var: Variant in lair_raw as Array:
			if typeof(item_var) == TYPE_DICTIONARY:
				lair_actions.append((item_var as Dictionary).duplicate(true))
			elif typeof(item_var) == TYPE_STRING:
				var lid: String = str(item_var).strip_edges()
				if not lid.is_empty():
					lair_actions.append({"id": lid})

	return {
		"legendary_resistance_max": lr_max,
		"legendary_resistance_current": lr_cur,
		"legendary_actions_max": la_max,
		"legendary_actions_current": la_cur,
		"recharge_abilities": recharge_abilities,
		"regeneration": regeneration,
		"lair_actions": lair_actions,
		"last_lair_action_id": str(raw.get("last_lair_action_id", "")).strip_edges(),
	}


static func get_legendary_resistance_current(target: Dictionary, boss_traits: Dictionary) -> int:
	var from_traits: int = 0
	if not boss_traits.is_empty() and boss_traits.has("legendary_resistance_current"):
		from_traits = maxi(0, int(boss_traits.get("legendary_resistance_current", 0)))
	var from_target: int = 0
	if target.has("legendary_resistance_current"):
		from_target = maxi(0, int(target.get("legendary_resistance_current", 0)))
	elif target.has("legendary_resistance"):
		from_target = maxi(0, int(target.get("legendary_resistance", 0)))
	if from_traits > 0:
		return from_traits
	return from_target


static func should_attempt_legendary_resistance(options: Dictionary, target: Dictionary) -> bool:
	return bool(options.get("use_legendary_resistance", false)) \
			or bool(target.get("auto_legendary_resistance", false))


static func spend_legendary_resistance_on_traits(traits: Dictionary) -> bool:
	var current: int = maxi(0, int(traits.get("legendary_resistance_current", 0)))
	if current <= 0:
		return false
	traits["legendary_resistance_current"] = current - 1
	return true


static func spend_legendary_resistance_on_target(target: Dictionary) -> bool:
	var current: int = 0
	if target.has("legendary_resistance_current"):
		current = maxi(0, int(target.get("legendary_resistance_current", 0)))
	elif target.has("legendary_resistance"):
		current = maxi(0, int(target.get("legendary_resistance", 0)))
	if current <= 0:
		return false
	target["legendary_resistance_current"] = current - 1
	return true


static func can_afford_legendary_action(traits: Dictionary, cost: int) -> bool:
	var clean_cost: int = maxi(1, cost)
	return maxi(0, int(traits.get("legendary_actions_current", 0))) >= clean_cost


static func spend_legendary_action(traits: Dictionary, cost: int) -> bool:
	var clean_cost: int = maxi(1, cost)
	var current: int = maxi(0, int(traits.get("legendary_actions_current", 0)))
	if current < clean_cost:
		return false
	traits["legendary_actions_current"] = current - clean_cost
	return true


static func reset_legendary_actions(traits: Dictionary) -> void:
	traits["legendary_actions_current"] = maxi(0, int(traits.get("legendary_actions_max", 0)))


static func validate_lair_action(traits: Dictionary, lair_action_id: String, initiative: int) -> Dictionary:
	var clean_id: String = lair_action_id.strip_edges()
	if clean_id.is_empty():
		return {"ok": false, "reason": "missing_lair_action_id"}
	if initiative != 20:
		return {"ok": false, "reason": "initiative_not_20"}
	var last_id: String = str(traits.get("last_lair_action_id", "")).strip_edges()
	if not last_id.is_empty() and last_id == clean_id:
		return {"ok": false, "reason": "repeated_lair_action"}
	return {"ok": true, "reason": ""}


static func mark_lair_action_used(traits: Dictionary, lair_action_id: String) -> void:
	traits["last_lair_action_id"] = lair_action_id.strip_edges()


static func consume_recharge_ability(traits: Dictionary, ability_id: String) -> bool:
	var clean_id: String = ability_id.strip_edges()
	if clean_id.is_empty():
		return false
	var abilities: Dictionary = traits.get("recharge_abilities", {}) as Dictionary
	if not abilities.has(clean_id):
		return false
	var entry: Dictionary = (abilities[clean_id] as Dictionary).duplicate(true)
	if not bool(entry.get("available", false)):
		return false
	entry["available"] = false
	abilities[clean_id] = entry
	traits["recharge_abilities"] = abilities
	return true


static func apply_recharge_roll(traits: Dictionary, ability_id: String, roll: int) -> Dictionary:
	var clean_id: String = ability_id.strip_edges()
	var abilities: Dictionary = traits.get("recharge_abilities", {}) as Dictionary
	if clean_id.is_empty() or not abilities.has(clean_id):
		return {"ok": false, "recharged": false, "roll": roll, "recharge_min": 0}
	var entry: Dictionary = (abilities[clean_id] as Dictionary).duplicate(true)
	var recharge_min: int = clampi(int(entry.get("recharge_min", 5)), 1, 6)
	var recharged: bool = roll >= recharge_min
	if recharged:
		entry["available"] = true
		abilities[clean_id] = entry
		traits["recharge_abilities"] = abilities
	return {
		"ok": true,
		"recharged": recharged,
		"roll": roll,
		"recharge_min": recharge_min,
		"ability_id": clean_id,
	}


static func list_expended_recharge_abilities(traits: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var abilities: Dictionary = traits.get("recharge_abilities", {}) as Dictionary
	for ability_id_var: Variant in abilities.keys():
		var ability_id: String = str(ability_id_var).strip_edges()
		var entry: Dictionary = abilities[ability_id_var] as Dictionary
		if not bool(entry.get("available", true)):
			result.append(ability_id)
	return result


static func should_suppress_regeneration(regen: Dictionary, damage_type: String) -> bool:
	if regen.is_empty():
		return false
	var clean_type: String = damage_type.strip_edges().to_lower()
	if clean_type.is_empty():
		return false
	var blocked: Variant = regen.get("blocked_by_types", [])
	if typeof(blocked) != TYPE_ARRAY:
		return false
	for t_var: Variant in blocked as Array:
		if str(t_var).strip_edges().to_lower() == clean_type:
			return true
	return false


static func resolve_regeneration_tick(regen: Dictionary, current_hp: int) -> Dictionary:
	if regen.is_empty():
		return {"ok": false, "healed": false, "heal_amount": 0, "cleared_suppression": false}
	if bool(regen.get("suppressed", false)):
		regen["suppressed"] = false
		return {"ok": true, "healed": false, "heal_amount": 0, "cleared_suppression": true}
	if current_hp <= 0:
		return {"ok": true, "healed": false, "heal_amount": 0, "cleared_suppression": false}
	var heal_amount: int = maxi(0, int(regen.get("hp", 0)))
	if heal_amount <= 0:
		return {"ok": true, "healed": false, "heal_amount": 0, "cleared_suppression": false}
	return {"ok": true, "healed": true, "heal_amount": heal_amount, "cleared_suppression": false}


static func format_legendary_resistance_log(name: String, remaining: int) -> String:
	return "[color=#F4D03F][传奇抗性] %s 消耗 1 次传奇抗性成功豁免（剩余 %d）！[/color]" % [name, remaining]


static func format_legendary_action_log(name: String, action_label: String, cost: int, remaining: int) -> String:
	return "[color=#AF7AC5][传奇动作] %s 使用传奇动作（消耗 %d，剩余 %d）：%s[/color]" % [
		name, cost, remaining, action_label,
	]


static func format_lair_action_log(name: String, lair_action_id: String) -> String:
	return "[color=#5DADE2][巢穴动作] %s 触发巢穴动作：%s[/color]" % [name, lair_action_id]


static func format_recharge_log(name: String, ability_id: String, roll: int, recharge_min: int, recharged: bool) -> String:
	if recharged:
		return "[color=#58D68D][充能] %s 的 %s 掷出 %d（需 ≥%d），已充能！[/color]" % [
			name, ability_id, roll, recharge_min,
		]
	return "[color=#F5B041][充能] %s 的 %s 掷出 %d（需 ≥%d），尚未充能。[/color]" % [
		name, ability_id, roll, recharge_min,
	]


static func format_regeneration_log(name: String, heal_amount: int) -> String:
	return "[color=#58D68D][再生] %s 恢复 [b]%d[/b] 点生命值。[/color]" % [name, heal_amount]
