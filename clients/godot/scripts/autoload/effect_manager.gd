extends Node

signal effect_added(target_id: String, effect: Dictionary)
signal effect_removed(target_id: String, effect: Dictionary)
signal effects_changed(target_id: String, effects: Array)

var _effects_by_target: Dictionary = {}
var _id_counter: int = 0


func add_effect(target_id: String, effect: Dictionary) -> Dictionary:
	var clean_target_id: String = target_id.strip_edges()
	if clean_target_id.is_empty():
		return {}
	var normalized: Dictionary = _normalize_effect(clean_target_id, effect)
	if normalized.is_empty():
		return {}

	var source_id: String = str(normalized.get("source_id", "")).strip_edges()
	var skip_concentration_clear: bool = bool(normalized.get("skip_concentration_clear", false))
	if bool(normalized.get("concentration", false)) and not source_id.is_empty() and not skip_concentration_clear:
		clear_concentration(source_id)

	var effects: Array[Dictionary] = _get_effects_internal(clean_target_id)
	var stack_key: String = _get_stack_key(normalized)
	if not stack_key.is_empty():
		for i: int in range(effects.size()):
			var existing: Dictionary = effects[i]
			if _get_stack_key(existing) != stack_key:
				continue
			var refreshed: Dictionary = existing.duplicate(true)
			for key_var: Variant in normalized.keys():
				var key: String = str(key_var)
				refreshed[key] = normalized[key_var]
			refreshed["id"] = str(existing.get("id", refreshed.get("id", _next_effect_id())))
			effects[i] = refreshed
			_effects_by_target[clean_target_id] = _duplicate_effect_array(effects)
			_apply_granted_condition(clean_target_id, refreshed, true)
			_emit_effects_changed(clean_target_id)
			return refreshed.duplicate(true)

	effects.append(normalized)
	_effects_by_target[clean_target_id] = _duplicate_effect_array(effects)
	_apply_granted_condition(clean_target_id, normalized, true)
	effect_added.emit(clean_target_id, normalized.duplicate(true))
	_emit_effects_changed(clean_target_id)
	return normalized.duplicate(true)


func remove_effect(target_id: String, effect_id: String) -> bool:
	var clean_target_id: String = target_id.strip_edges()
	var clean_effect_id: String = effect_id.strip_edges()
	if clean_target_id.is_empty() or clean_effect_id.is_empty():
		return false
	var effects: Array[Dictionary] = _get_effects_internal(clean_target_id)
	var keep: Array[Dictionary] = []
	var removed: Dictionary = {}
	for effect: Dictionary in effects:
		if str(effect.get("id", "")) == clean_effect_id and removed.is_empty():
			removed = effect
		else:
			keep.append(effect)
	if removed.is_empty():
		return false

	if keep.is_empty():
		_effects_by_target.erase(clean_target_id)
	else:
		_effects_by_target[clean_target_id] = _duplicate_effect_array(keep)
	_apply_granted_condition(clean_target_id, removed, false)
	effect_removed.emit(clean_target_id, removed.duplicate(true))
	_emit_effects_changed(clean_target_id)
	return true


func clear_concentration(source_id: String) -> int:
	var clean_source_id: String = source_id.strip_edges()
	if clean_source_id.is_empty():
		return 0
	var removed_count: int = 0
	var target_ids: Array[String] = []
	for target_id_var: Variant in _effects_by_target.keys():
		target_ids.append(str(target_id_var))

	for target_id: String in target_ids:
		var effects: Array[Dictionary] = _get_effects_internal(target_id)
		var keep: Array[Dictionary] = []
		var removed_effects: Array[Dictionary] = []
		for effect: Dictionary in effects:
			if bool(effect.get("concentration", false)) and str(effect.get("source_id", "")).strip_edges() == clean_source_id:
				removed_count += 1
				removed_effects.append(effect)
			else:
				keep.append(effect)
		if removed_effects.is_empty():
			continue
		if keep.is_empty():
			_effects_by_target.erase(target_id)
		else:
			_effects_by_target[target_id] = _duplicate_effect_array(keep)
		for removed: Dictionary in removed_effects:
			_apply_granted_condition(target_id, removed, false)
			effect_removed.emit(target_id, removed.duplicate(true))
		_emit_effects_changed(target_id)
	var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
	if spell_engine != null:
		spell_engine.call("unregister_persistent_zones_by_source", clean_source_id, true)
		spell_engine.call("unregister_auras_by_source", clean_source_id, true)
	var bus: Node = get_node_or_null("/root/ActionBus")
	if bus != null and bus.has_method("on_concentration_cleared"):
		bus.call("on_concentration_cleared", clean_source_id)
	return removed_count


func get_concentration_effect_names(source_id: String) -> Array[String]:
	var clean_source_id: String = source_id.strip_edges()
	var out: Array[String] = []
	if clean_source_id.is_empty():
		return out
	for target_id_var: Variant in _effects_by_target.keys():
		var target_id: String = str(target_id_var)
		for effect: Dictionary in _get_effects_internal(target_id):
			if not bool(effect.get("concentration", false)):
				continue
			if str(effect.get("source_id", "")).strip_edges() != clean_source_id:
				continue
			var effect_name: String = str(effect.get("name", "")).strip_edges()
			if effect_name.is_empty() or out.has(effect_name):
				continue
			out.append(effect_name)
	return out


func clear_token_effects(target_id: String) -> void:
	var clean_target_id: String = target_id.strip_edges()
	if clean_target_id.is_empty() or not _effects_by_target.has(clean_target_id):
		return
	var effects: Array[Dictionary] = _get_effects_internal(clean_target_id)
	_effects_by_target.erase(clean_target_id)
	for effect: Dictionary in effects:
		_apply_granted_condition(clean_target_id, effect, false)
		effect_removed.emit(clean_target_id, effect.duplicate(true))
	_emit_effects_changed(clean_target_id)


func get_effects(target_id: String) -> Array[Dictionary]:
	return _get_effects_internal(target_id.strip_edges())


func has_effect(target_id: String, name_or_id: String) -> bool:
	var key: String = name_or_id.strip_edges().to_lower()
	if key.is_empty():
		return false
	for effect: Dictionary in _get_effects_internal(target_id.strip_edges()):
		var eid: String = str(effect.get("id", "")).to_lower()
		var ename: String = str(effect.get("name", "")).to_lower()
		if key == eid or key == ename:
			return true
	return false


func get_ac_bonus(target_id: String) -> int:
	var total: int = 0
	for effect: Dictionary in _get_effects_internal(target_id.strip_edges()):
		var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
		total += int(mods.get("ac_bonus", 0))
	return total


func get_speed_delta_ft(target_id: String) -> int:
	var total: int = 0
	for effect: Dictionary in _get_effects_internal(target_id.strip_edges()):
		var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
		total += int(mods.get("speed_delta_ft", 0))
	return total


func get_damage_resistances(target_id: String) -> Array[String]:
	var out: Array[String] = []
	for effect: Dictionary in _get_effects_internal(target_id.strip_edges()):
		var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
		var raw_arr: Array = mods.get("damage_resistance", []) as Array
		for item: Variant in raw_arr:
			var dtype: String = str(item).strip_edges().to_lower()
			if dtype.is_empty() or out.has(dtype):
				continue
			out.append(dtype)
	return out


func consume_attack_modifiers(attacker_id: String, target_id: String) -> Dictionary:
	var clean_attacker_id: String = attacker_id.strip_edges()
	var clean_target_id: String = target_id.strip_edges()
	var bonus_dice: Array[String] = []
	var consumed_ids: Array[String] = []
	var has_adv: bool = false
	var has_disadv: bool = false
	if clean_attacker_id.is_empty():
		return {
			"has_adv": false,
			"has_disadv": false,
			"bonus_dice": bonus_dice,
			"consumed_ids": consumed_ids,
		}

	for effect: Dictionary in _get_effects_internal(clean_attacker_id):
		var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
		var matched: bool = false
		if bool(mods.get("next_attack_disadv", false)):
			has_disadv = true
			matched = true
		if bool(mods.get("next_attack_adv", false)):
			has_adv = true
			matched = true
		var adv_vs: String = str(mods.get("next_attack_adv_vs", "")).strip_edges()
		if not adv_vs.is_empty() and adv_vs == clean_target_id:
			has_adv = true
			matched = true
		var bonus_die: String = str(mods.get("attack_bonus_dice", "")).strip_edges()
		if not bonus_die.is_empty():
			bonus_dice.append(bonus_die)
			matched = true
		if not matched:
			continue
		var should_consume: bool = bool(mods.get("consume_on_attack", false)) \
			or str(effect.get("duration_type", "")).strip_edges().to_lower() == "until_consumed"
		if should_consume:
			var eid: String = str(effect.get("id", ""))
			if not eid.is_empty() and not consumed_ids.has(eid):
				consumed_ids.append(eid)
	for effect_id: String in consumed_ids:
		remove_effect(clean_attacker_id, effect_id)
	return {
		"has_adv": has_adv,
		"has_disadv": has_disadv,
		"bonus_dice": bonus_dice,
		"consumed_ids": consumed_ids,
	}


func consume_check_modifiers(actor_id: String) -> Dictionary:
	var clean_actor_id: String = actor_id.strip_edges()
	var consumed_ids: Array[String] = []
	var has_adv: bool = false
	var has_disadv: bool = false
	if clean_actor_id.is_empty():
		return {
			"has_adv": false,
			"has_disadv": false,
			"consumed_ids": consumed_ids,
		}

	for effect: Dictionary in _get_effects_internal(clean_actor_id):
		var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
		if bool(mods.get("next_check_adv", false)):
			has_adv = true
			var eid: String = str(effect.get("id", ""))
			if not eid.is_empty() and not consumed_ids.has(eid):
				consumed_ids.append(eid)
	for effect_id: String in consumed_ids:
		remove_effect(clean_actor_id, effect_id)
	return {
		"has_adv": has_adv,
		"has_disadv": has_disadv,
		"consumed_ids": consumed_ids,
	}


func on_turn_start(token_id: String) -> Array[Dictionary]:
	return _advance_timed_effects(token_id.strip_edges(), true)


func on_turn_end(token_id: String, token_data: Dictionary = {}) -> Array[Dictionary]:
	var clean_token_id: String = token_id.strip_edges()
	var removed: Array[Dictionary] = _advance_timed_effects(clean_token_id, false)
	if clean_token_id.is_empty() or token_data.is_empty():
		return removed

	var effects: Array[Dictionary] = _get_effects_internal(clean_token_id)
	if effects.is_empty():
		return removed
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return removed
	var to_remove: Array[String] = []
	for effect: Dictionary in effects:
		var save_cfg: Dictionary = effect.get("save_ends_each_turn", {}) as Dictionary
		if save_cfg.is_empty():
			continue
		var ability: String = str(save_cfg.get("ability", "wis")).strip_edges().to_lower()
		var dc: int = int(save_cfg.get("dc", 10))
		var save_res: Dictionary = rules.call("roll_saving_throw", token_data, ability, dc, {}) as Dictionary
		if bool(save_res.get("saved", false)):
			var eid: String = str(effect.get("id", ""))
			if not eid.is_empty():
				to_remove.append(eid)
				var removed_item: Dictionary = effect.duplicate(true)
				removed_item["save_result"] = save_res
				removed.append(removed_item)
	for effect_id: String in to_remove:
		remove_effect(clean_token_id, effect_id)
	return removed


func export_state() -> Dictionary:
	return {
		"effects_by_target": _effects_by_target.duplicate(true),
		"id_counter": _id_counter,
	}


func import_state(state: Dictionary) -> void:
	var previous_targets: Array[String] = []
	for target_id_var: Variant in _effects_by_target.keys():
		previous_targets.append(str(target_id_var))
	for target_id: String in previous_targets:
		clear_token_effects(target_id)

	_effects_by_target = (state.get("effects_by_target", {}) as Dictionary).duplicate(true)
	_id_counter = maxi(0, int(state.get("id_counter", _id_counter)))

	for target_id_var: Variant in _effects_by_target.keys():
		var target_id: String = str(target_id_var)
		var effects: Array = _effects_by_target[target_id_var] as Array
		for effect_var: Variant in effects:
			if typeof(effect_var) != TYPE_DICTIONARY:
				continue
			_apply_granted_condition(target_id, effect_var as Dictionary, true)
		_emit_effects_changed(target_id)


func _advance_timed_effects(token_id: String, is_turn_start: bool) -> Array[Dictionary]:
	var removed_total: Array[Dictionary] = []
	if token_id.is_empty():
		return removed_total
	var target_ids: Array[String] = []
	for target_id_var: Variant in _effects_by_target.keys():
		target_ids.append(str(target_id_var))

	for target_id: String in target_ids:
		var effects: Array[Dictionary] = _get_effects_internal(target_id)
		if effects.is_empty():
			continue
		var keep: Array[Dictionary] = []
		var removed_local: Array[Dictionary] = []
		var changed: bool = false
		for effect: Dictionary in effects:
			var duration_type: String = str(effect.get("duration_type", "rounds")).strip_edges().to_lower()
			var owner_turn_id: String = str(effect.get("owner_turn_id", "")).strip_edges()
			if duration_type == "until_start_of_next_turn" and is_turn_start and owner_turn_id == token_id:
				removed_local.append(effect)
				changed = true
				continue
			if duration_type == "until_end_of_next_turn" and (not is_turn_start) and owner_turn_id == token_id:
				removed_local.append(effect)
				changed = true
				continue
			if duration_type == "rounds" and is_turn_start and owner_turn_id == token_id:
				var left: int = maxi(0, int(effect.get("remaining_rounds", 1)))
				if left <= 1:
					removed_local.append(effect)
					changed = true
					continue
				var updated: Dictionary = effect.duplicate(true)
				updated["remaining_rounds"] = left - 1
				keep.append(updated)
				changed = true
				continue
			keep.append(effect)

		if not changed:
			continue
		if keep.is_empty():
			_effects_by_target.erase(target_id)
		else:
			_effects_by_target[target_id] = _duplicate_effect_array(keep)
		for removed_item: Dictionary in removed_local:
			_apply_granted_condition(target_id, removed_item, false)
			effect_removed.emit(target_id, removed_item.duplicate(true))
			removed_total.append(removed_item.duplicate(true))
		_emit_effects_changed(target_id)
	return removed_total


func _normalize_effect(target_id: String, effect: Dictionary) -> Dictionary:
	var src: Dictionary = effect.duplicate(true)
	var out: Dictionary = {}
	var eid: String = str(src.get("id", "")).strip_edges()
	if eid.is_empty():
		eid = _next_effect_id()
	var source_id: String = str(src.get("source_id", "")).strip_edges()
	var owner_turn_id: String = str(src.get("owner_turn_id", "")).strip_edges()
	if owner_turn_id.is_empty():
		owner_turn_id = source_id if not source_id.is_empty() else target_id
	var duration_type: String = str(src.get("duration_type", "rounds")).strip_edges().to_lower()
	var mods: Dictionary = src.get("modifiers", {}) as Dictionary
	var normalized_mods: Dictionary = mods.duplicate(true)
	if normalized_mods.has("damage_resistance"):
		var lower_arr: Array[String] = []
		var raw_arr: Array = normalized_mods.get("damage_resistance", []) as Array
		for item: Variant in raw_arr:
			var dtype: String = str(item).strip_edges().to_lower()
			if not dtype.is_empty() and not lower_arr.has(dtype):
				lower_arr.append(dtype)
		normalized_mods["damage_resistance"] = lower_arr

	out["id"] = eid
	out["name"] = str(src.get("name", eid))
	out["source_id"] = source_id
	out["target_id"] = target_id
	out["duration_type"] = duration_type
	out["remaining_rounds"] = maxi(1, int(src.get("remaining_rounds", 1)))
	out["owner_turn_id"] = owner_turn_id
	out["concentration"] = bool(src.get("concentration", false))
	out["skip_concentration_clear"] = bool(src.get("skip_concentration_clear", false))
	out["save_ends_each_turn"] = (src.get("save_ends_each_turn", {}) as Dictionary).duplicate(true)
	out["modifiers"] = normalized_mods
	return out


func _apply_granted_condition(target_id: String, effect: Dictionary, adding: bool) -> void:
	var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
	var cond: String = str(mods.get("grant_condition", "")).strip_edges().to_lower()
	if cond.is_empty():
		return
	var bus: Node = get_node_or_null("/root/ActionBus")
	if bus == null:
		return
	if adding:
		bus.call("add_condition", target_id, cond)
		return
	for other: Dictionary in _get_effects_internal(target_id):
		var other_mods: Dictionary = other.get("modifiers", {}) as Dictionary
		var other_cond: String = str(other_mods.get("grant_condition", "")).strip_edges().to_lower()
		if other_cond == cond:
			return
	bus.call("remove_condition", target_id, cond)


func _get_stack_key(effect: Dictionary) -> String:
	var mods: Dictionary = effect.get("modifiers", {}) as Dictionary
	return str(mods.get("stack_key", "")).strip_edges().to_lower()


func _get_effects_internal(target_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if target_id.is_empty() or not _effects_by_target.has(target_id):
		return out
	var raw: Array = _effects_by_target[target_id] as Array
	for item: Variant in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func _duplicate_effect_array(source: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for effect: Dictionary in source:
		out.append(effect.duplicate(true))
	return out


func _emit_effects_changed(target_id: String) -> void:
	var effects: Array[Dictionary] = get_effects(target_id)
	effects_changed.emit(target_id, effects)


func _next_effect_id() -> String:
	_id_counter += 1
	return "effect_%d" % _id_counter
