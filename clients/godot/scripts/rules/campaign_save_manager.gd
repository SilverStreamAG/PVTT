class_name CampaignSaveManager
extends RefCounted

const SAVE_SCHEMA_VERSION: int = 2
const CHARACTER_DATA_SCRIPT: Script = preload("res://scripts/models/character_data.gd")


static func capture_battlefield_state(battle_map: Node = null, extra_meta: Dictionary = {}) -> Dictionary:
	var map_node: Node = _resolve_battle_map_node(battle_map)
	var action_bus: Node = _root_autoload("ActionBus")
	var effect_manager: Node = _root_autoload("EffectManager")
	var spell_engine: Node = _root_autoload("SpellEngine5r")
	var cpr_workflow: Node = _root_autoload("CombatWorkflowCPR")

	var bus_state: Dictionary = action_bus.call("export_state") as Dictionary if action_bus != null and action_bus.has_method("export_state") else {}
	var effect_state: Dictionary = effect_manager.call("export_state") as Dictionary if effect_manager != null and effect_manager.has_method("export_state") else {}
	var spell_state: Dictionary = spell_engine.call("export_state") as Dictionary if spell_engine != null and spell_engine.has_method("export_state") else {}
	var cpr_state: Dictionary = cpr_workflow.call("export_state") as Dictionary if cpr_workflow != null and cpr_workflow.has_method("export_state") else {}

	var token_snapshots: Array[Dictionary] = []
	if map_node != null:
		var raw_tokens_by_id: Variant = map_node.get("tokens_by_id")
		var tokens_by_id: Dictionary = raw_tokens_by_id as Dictionary if raw_tokens_by_id is Dictionary else {}
		for tok_var: Variant in tokens_by_id.values():
			var tok: Node = tok_var as Node
			if tok == null:
				continue
			var char_data_snapshot: Dictionary = _load_character_data_for_token(tok)
			var tok_gp: Vector2i = _node_prop(tok, "grid_pos", Vector2i.ZERO) as Vector2i
			var tok_conds_var: Variant = _node_prop(tok, "conditions", [])
			var tok_res_var: Variant = _node_prop(tok, "turn_resources", {})
			token_snapshots.append({
				"instance_id": str(_node_prop(tok, "instance_id", "")),
				"asset_id": str(_node_prop(tok, "asset_id", "")),
				"character_ref": str(_node_prop(tok, "character_ref", "")),
				"name": str(_node_prop(tok, "token_name", "")),
				"faction": str(_node_prop(tok, "faction", "neutral")),
				"grid_pos": [tok_gp.x, tok_gp.y],
				"size_tiles": int(_node_prop(tok, "size_tiles", 1)),
				"hp": int(_node_prop(tok, "hp", 1)),
				"max_hp": int(_node_prop(tok, "max_hp", 1)),
				"temp_hp": int(_node_prop(tok, "temp_hp", 0)),
				"conditions": (tok_conds_var as Array).duplicate() if tok_conds_var is Array else [],
				"exhaustion_level": int(_node_prop(tok, "exhaustion_level", 0)),
				"turn_resources": (tok_res_var as Dictionary).duplicate(true) if tok_res_var is Dictionary else {},
				"character_data": char_data_snapshot,
			})

	var map_path: String = ""
	var view_mode: String = "dm"
	var global_light_level: String = "bright"
	if map_node != null:
		map_path = str(_node_prop(map_node, "current_map_path", ""))
		view_mode = str(_node_prop(map_node, "view_mode", "dm"))
		var fog_manager: Node = _node_prop(map_node, "fog_manager", null) as Node
		if fog_manager != null:
			global_light_level = "bright" if bool(_node_prop(fog_manager, "global_lighting_enabled", true)) else "darkness"

	var snapshot: Dictionary = {
		"schema_version": SAVE_SCHEMA_VERSION,
		"map_path": map_path,
		"view_mode": view_mode,
		"global_light_level": global_light_level,
		"combat_state": (bus_state.get("combat_state", {}) as Dictionary).duplicate(true),
		"door_states": (bus_state.get("door_states", {}) as Dictionary).duplicate(true),
		"tokens": token_snapshots,
		"active_effects": (effect_state.get("effects_by_target", {}) as Dictionary).duplicate(true),
		"active_effects_id_counter": int(effect_state.get("id_counter", 0)),
		"persistent_zones": _to_json_variant(spell_state.get("persistent_zones", [])),
		"auras": _to_json_variant(spell_state.get("auras", [])),
		"spell_slot_spent_this_turn": (spell_state.get("slot_spent_this_turn", {}) as Dictionary).duplicate(true),
		"aura_source_state": _to_json_variant(spell_state.get("aura_source_state", {})),
		"spell_zone_counter": int(spell_state.get("zone_counter", 0)),
		"spell_aura_counter": int(spell_state.get("aura_counter", 0)),
		"combat_workflow_cpr_state": cpr_state.duplicate(true),
		"meta": extra_meta.duplicate(true),
	}
	return _to_json_variant(snapshot) as Dictionary


static func save_to_file(state: Dictionary, file_path: String) -> bool:
	var open_path: String = _resolve_open_path(file_path)
	if open_path.is_empty():
		return false
	var abs_path: String = ProjectSettings.globalize_path(open_path)
	var base_dir: String = abs_path.get_base_dir()
	if not base_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(base_dir)
	var file: FileAccess = FileAccess.open(open_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_to_json_variant(state), "\t") + "\n")
	file.close()
	return true


static func load_from_file(file_path: String) -> Dictionary:
	var open_path: String = _resolve_open_path(file_path)
	if open_path.is_empty() or not FileAccess.file_exists(open_path):
		return {}
	var text: String = FileAccess.get_file_as_string(open_path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var loaded: Dictionary = parsed as Dictionary
	if int(loaded.get("schema_version", -1)) != SAVE_SCHEMA_VERSION:
		return {}
	return loaded.duplicate(true)


static func restore_battlefield_state(state: Dictionary, battle_map: Node = null) -> bool:
	if int(state.get("schema_version", -1)) != SAVE_SCHEMA_VERSION:
		return false

	var action_bus: Node = _root_autoload("ActionBus")
	var effect_manager: Node = _root_autoload("EffectManager")
	var spell_engine: Node = _root_autoload("SpellEngine5r")
	var cpr_workflow: Node = _root_autoload("CombatWorkflowCPR")
	if action_bus == null:
		return false

	var token_hp_states: Dictionary = {}
	var token_condition_states: Dictionary = {}
	var token_turn_resources: Dictionary = {}
	var token_states_by_id: Dictionary = {}
	var token_snapshots: Array = state.get("tokens", []) as Array
	for token_var: Variant in token_snapshots:
		if typeof(token_var) != TYPE_DICTIONARY:
			continue
		var token_entry: Dictionary = token_var as Dictionary
		var tid: String = str(token_entry.get("instance_id", "")).strip_edges()
		if tid.is_empty():
			continue
		token_states_by_id[tid] = token_entry.duplicate(true)
		token_hp_states[tid] = {
			"hp": int(token_entry.get("hp", 0)),
			"max_hp": maxi(1, int(token_entry.get("max_hp", 1))),
			"temp_hp": maxi(0, int(token_entry.get("temp_hp", 0))),
		}
		token_condition_states[tid] = {
			"conditions": _extract_string_array(token_entry.get("conditions", [])),
			"exhaustion_level": clampi(int(token_entry.get("exhaustion_level", 0)), 0, 6),
		}
		token_turn_resources[tid] = (token_entry.get("turn_resources", {}) as Dictionary).duplicate(true)

	action_bus.call("import_state", {
		"token_hp_states": token_hp_states,
		"token_condition_states": token_condition_states,
		"door_states": (state.get("door_states", {}) as Dictionary).duplicate(true),
		"combat_state": (state.get("combat_state", {}) as Dictionary).duplicate(true),
	})

	if effect_manager != null and effect_manager.has_method("import_state"):
		effect_manager.call("import_state", {
			"effects_by_target": (state.get("active_effects", {}) as Dictionary).duplicate(true),
			"id_counter": int(state.get("active_effects_id_counter", 0)),
		})

	if spell_engine != null and spell_engine.has_method("import_state"):
		spell_engine.call("import_state", {
			"slot_spent_this_turn": (state.get("spell_slot_spent_this_turn", {}) as Dictionary).duplicate(true),
			"persistent_zones": _decode_spell_array(state.get("persistent_zones", [])),
			"auras": _decode_spell_array(state.get("auras", [])),
			"aura_source_state": _decode_aura_source_state(state.get("aura_source_state", {})),
			"zone_counter": int(state.get("spell_zone_counter", 0)),
			"aura_counter": int(state.get("spell_aura_counter", 0)),
		})

	if cpr_workflow != null and cpr_workflow.has_method("import_state"):
		cpr_workflow.call("import_state", (state.get("combat_workflow_cpr_state", {}) as Dictionary).duplicate(true))

	var map_node: Node = _resolve_battle_map_node(battle_map)
	if map_node != null:
		var map_path: String = str(state.get("map_path", "")).strip_edges()
		if not map_path.is_empty() and map_node.has_method("load_map"):
			var current_map_path: String = str(_node_prop(map_node, "current_map_path", ""))
			if current_map_path != map_path:
				map_node.call("load_map", map_path)

		var view_mode: String = str(state.get("view_mode", "dm")).strip_edges().to_lower()
		if view_mode == "dm" or view_mode == "player":
			action_bus.call("dispatch", {
				"type": "SET_VIEW_MODE",
				"mode": view_mode,
			})

		var global_light_level: String = str(state.get("global_light_level", "bright")).strip_edges().to_lower()
		if map_node.has_method("toggle_global_lighting"):
			map_node.call("toggle_global_lighting", global_light_level != "darkness")

		var raw_tokens_by_id: Variant = map_node.get("tokens_by_id")
		var tokens_by_id: Dictionary = raw_tokens_by_id as Dictionary if raw_tokens_by_id is Dictionary else {}
		var wanted_ids: Dictionary = {}
		for tid_var: Variant in token_states_by_id.keys():
			wanted_ids[str(tid_var)] = true

		for existing_id_var: Variant in tokens_by_id.keys():
			var existing_id: String = str(existing_id_var)
			if wanted_ids.has(existing_id):
				continue
			action_bus.call("dispatch", {
				"type": "DELETE_TOKEN",
				"instance_id": existing_id,
			})

		for tid_var: Variant in token_states_by_id.keys():
			var tid: String = str(tid_var)
			var token_state: Dictionary = token_states_by_id[tid] as Dictionary
			var tok: Node = map_node.call("get_token", tid) as Node
			if tok == null:
				var spawn_payload: Dictionary = {
					"type": "SPAWN_TOKEN",
					"instance_id": tid,
					"asset_id": str(token_state.get("asset_id", "")),
					"name": str(token_state.get("name", tid)),
					"faction": str(token_state.get("faction", "neutral")),
					"grid_pos": _array_to_vec2i(token_state.get("grid_pos", [0, 0])),
					"size_tiles": int(token_state.get("size_tiles", 1)),
					"hp": int(token_state.get("hp", 1)),
					"max_hp": int(token_state.get("max_hp", 1)),
					"temp_hp": int(token_state.get("temp_hp", 0)),
					"character_ref": str(token_state.get("character_ref", "")),
				}
				action_bus.call("dispatch", spawn_payload)
				tok = map_node.call("get_token", tid) as Node
			if tok == null:
				continue

			var cur_gp: Vector2i = _node_prop(tok, "grid_pos", Vector2i.ZERO) as Vector2i
			var grid_pos: Vector2i = _array_to_vec2i(token_state.get("grid_pos", [cur_gp.x, cur_gp.y]))
			tok.set("size_tiles", maxi(1, int(token_state.get("size_tiles", int(_node_prop(tok, "size_tiles", 1))))))
			if tok.has_method("set_grid_pos"):
				tok.call("set_grid_pos", grid_pos, int(_node_prop(map_node, "tile_size_px", 16)))
			if tok.has_method("update_hp"):
				tok.call("update_hp", int(token_state.get("hp", int(_node_prop(tok, "hp", 1)))), maxi(1, int(token_state.get("max_hp", int(_node_prop(tok, "max_hp", 1))))))
			if tok.has_method("update_temp_hp"):
				tok.call("update_temp_hp", int(token_state.get("temp_hp", int(_node_prop(tok, "temp_hp", 0)))))
			if tok.has_method("update_conditions"):
				tok.call(
					"update_conditions",
					_extract_string_array(token_state.get("conditions", _node_prop(tok, "conditions", []))),
					clampi(int(token_state.get("exhaustion_level", int(_node_prop(tok, "exhaustion_level", 0)))), 0, 6)
				)
			var fallback_res: Variant = _node_prop(tok, "turn_resources", {})
			tok.set("turn_resources", (token_turn_resources.get(tid, fallback_res) as Dictionary).duplicate(true))

		var door_states: Dictionary = state.get("door_states", {}) as Dictionary
		for door_id_var: Variant in door_states.keys():
			action_bus.call("dispatch", {
				"type": "TOGGLE_DOOR",
				"prop_id": str(door_id_var),
				"is_open": bool(door_states[door_id_var]),
			})

		if map_node.has_method("refresh_visibility"):
			map_node.call("refresh_visibility")

	return true


static func _resolve_battle_map_node(battle_map: Node) -> Node:
	if battle_map != null:
		return battle_map
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var main_node: Node = tree.root.get_node_or_null("Main")
	if main_node != null:
		var from_main: Node = main_node.get_node_or_null("BattleMap")
		if from_main != null:
			return from_main
	return tree.root.get_node_or_null("BattleMap")


static func _root_autoload(name: String) -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(name)


static func _load_character_data_for_token(tok: Node) -> Dictionary:
	var ref: String = str(_node_prop(tok, "character_ref", "")).strip_edges()
	if ref.is_empty():
		return {}
	var path: String = "res://data/characters/%s.json" % ref
	if not FileAccess.file_exists(path):
		return {}
	var char_data: RefCounted = CHARACTER_DATA_SCRIPT.call("load_from_file", path) as RefCounted
	if char_data == null:
		return {}
	return char_data.to_dict()


static func _resolve_open_path(file_path: String) -> String:
	var path: String = file_path.strip_edges()
	if path.is_empty():
		return ""
	if path.begins_with("user://"):
		return path
	return ProjectSettings.globalize_path(path)


static func _extract_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw as Array:
		var clean: String = str(item).strip_edges().to_lower()
		if clean.is_empty():
			continue
		out.append(clean)
	return out


static func _array_to_vec2i(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw as Vector2i
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw as Array
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		if d.has("x") and d.has("y"):
			return Vector2i(int(d.get("x", 0)), int(d.get("y", 0)))
	return Vector2i.ZERO


static func _decode_spell_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item_var: Variant in raw as Array:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = (item_var as Dictionary).duplicate(true)
		if item.has("center_grid"):
			item["center_grid"] = _array_to_vec2i(item["center_grid"])
		if item.has("source_grid"):
			item["source_grid"] = _array_to_vec2i(item["source_grid"])
		out.append(item)
	return out


static func _decode_aura_source_state(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var src: Dictionary = raw as Dictionary
	var out: Dictionary = {}
	for key_var: Variant in src.keys():
		var key: String = str(key_var)
		if typeof(src[key_var]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = (src[key_var] as Dictionary).duplicate(true)
		if entry.has("grid"):
			entry["grid"] = _array_to_vec2i(entry["grid"])
		out[key] = entry
	return out


static func _to_json_variant(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2I:
			var v: Vector2i = value as Vector2i
			return [v.x, v.y]
		TYPE_DICTIONARY:
			var src: Dictionary = value as Dictionary
			var out: Dictionary = {}
			for key_var: Variant in src.keys():
				var key: String = str(key_var)
				out[key] = _to_json_variant(src[key_var])
			return out
		TYPE_ARRAY:
			var src_arr: Array = value as Array
			var out_arr: Array = []
			for item: Variant in src_arr:
				out_arr.append(_to_json_variant(item))
			return out_arr
		_:
			return value


static func _node_prop(node: Node, prop: String, fallback: Variant) -> Variant:
	if node == null:
		return fallback
	var value: Variant = node.get(prop)
	if value == null:
		return fallback
	return value
