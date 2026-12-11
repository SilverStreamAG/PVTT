extends Node

const SPATIAL_RULES_SCRIPT: Script = preload("res://scripts/rules/spatial_rules_5r.gd")
const CAMPAIGN_SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/rules/campaign_save_manager.gd")
const SUMMON_TRANSFORM_SCRIPT: Script = preload("res://scripts/rules/summon_transform_5r.gd")
const CLASS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/class_mechanics_5r.gd")
const BOSS_MECHANICS_SCRIPT: Script = preload("res://scripts/rules/boss_mechanics_5r.gd")
const UNDO_STACK_LIMIT: int = 30
const UNDO_TRACKED_ACTIONS: Array[String] = [
	"MOVE_TOKEN",
	"CHANGE_HP",
	"SET_TEMP_HP",
	"SET_CONDITIONS",
	"RESOLVE_ATTACK",
	"RESOLVE_AOE",
	"CAST_SPELL",
	"USE_FEATURE",
	"SUMMON_CREATURE",
	"DISMISS_SUMMON",
	"TRANSFORM_TOKEN",
	"REVERT_TRANSFORM",
	"RESOLVE_UNARMED_STRIKE",
	"RESOLVE_HIDE",
	"RESOLVE_HELP",
	"STAND_UP",
	"TOGGLE_DOOR",
	"ADVANCE_TURN",
	"EXECUTE_CPR_WORKFLOW",
	"RESOLVE_CUNNING_STRIKE",
	"RESOLVE_BRUTAL_STRIKE",
	"STUNNING_STRIKE",
	"FLURRY_OF_BLOWS",
	"OFFHAND_ATTACK",
	"RESOLVE_DIVINE_SMITE",
	"USE_BARDIC_INSPIRATION_REVERSAL",
	"READY_ACTION",
	"DODGE_ACTION",
	"ESCAPE_GRAPPLE",
	"SET_ELEVATION",
	"RESOLVE_FALL_DAMAGE",
	"MOUNT_TOKEN",
	"DISMOUNT_TOKEN",
]

signal token_moved(instance_id: String, to_grid: Vector2i)
signal token_hp_changed(instance_id: String, new_hp: int, max_hp: int)
signal token_temp_hp_changed(instance_id: String, temp_hp: int)
signal door_toggled(prop_id: String, is_open: bool)
signal dice_rolled(result: Dictionary)
signal view_mode_changed(mode: String)
signal turn_advanced(combat_state: Dictionary)
signal token_spawned(token_data: Dictionary)
signal token_deleted(instance_id: String)
signal token_conditions_changed(instance_id: String, conditions: Array, exhaustion_level: int)
signal attack_resolved(result: Dictionary)
signal combat_log_emitted(bbcode: String)
signal turn_resources_changed(instance_id: String, resources: Dictionary)
signal turn_resource_requested(instance_id: String, resource: String)
signal aoe_resolved(result: Dictionary)
signal spell_cast_resolved(result: Dictionary)
signal undo_stack_changed(can_undo: bool, can_redo: bool, last_label: String)
signal summon_spawned(summon_info: Dictionary)
signal summon_dismissed(summon_id: String)
signal token_transformed(instance_id: String, form_info: Dictionary)
signal token_reverted(instance_id: String)

var _token_hp_states: Dictionary = {}
var _token_condition_states: Dictionary = {}
var _door_states: Dictionary = {}
var _last_instant_death: Dictionary = {}
var _active_summons: Dictionary = {}
var _transformed_tokens: Dictionary = {}
var _readied_actions: Dictionary = {}
var _grappled_pairs: Dictionary = {}
var _grappled_by_target: Dictionary = {}
var _mount_riders: Dictionary = {}
var _rider_mounts: Dictionary = {}
var _boss_traits: Dictionary = {}
var _summon_counter: int = 0
var _combat_state: Dictionary = {
	"active": false,
	"round": 0,
	"current_index": 0,
	"initiative_order": [],
}
var _bound_battle_map: Node = null
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _is_restoring_history: bool = false
var _is_dispatching: bool = false


func register_token_hp(instance_id: String, current_hp: int, max_hp: int, temp_hp: int = 0) -> void:
	_token_hp_states[instance_id] = {
		"hp": clampi(current_hp, 0, maxi(max_hp, 1)),
		"max_hp": maxi(max_hp, 1),
		"temp_hp": maxi(temp_hp, 0),
	}
	_last_instant_death[instance_id] = false


func register_token_conditions(instance_id: String, conditions: Array, exhaustion_level: int = 0) -> void:
	var cond_copy: Array[String] = []
	for c_var: Variant in conditions:
		cond_copy.append(str(c_var))
	_token_condition_states[instance_id] = {
		"conditions": cond_copy,
		"exhaustion_level": clampi(exhaustion_level, 0, 6),
	}


func register_door_state(prop_id: String, is_open: bool) -> void:
	_door_states[prop_id] = is_open


func notify_turn_resources_changed(instance_id: String, resources: Dictionary) -> void:
	turn_resources_changed.emit(instance_id, resources.duplicate(true))


func get_token_temp_hp(instance_id: String) -> int:
	var state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	return maxi(0, int(state.get("temp_hp", 0)))


func get_token_hp(instance_id: String) -> int:
	var state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	return maxi(0, int(state.get("hp", 0)))


func get_token_max_hp(instance_id: String) -> int:
	var state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	return maxi(1, int(state.get("max_hp", 1)))


func was_last_damage_instant_death(instance_id: String) -> bool:
	return bool(_last_instant_death.get(instance_id, false))


func add_condition(instance_id: String, condition: String) -> bool:
	return _set_condition_presence(instance_id, condition, true)


func remove_condition(instance_id: String, condition: String) -> bool:
	return _set_condition_presence(instance_id, condition, false)


func bind_battle_map(battle_map: Node) -> void:
	_bound_battle_map = battle_map
	clear_undo_history()


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func clear_undo_history() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	_emit_undo_stack_changed("")


func push_undo_snapshot(label: String) -> void:
	if _is_restoring_history:
		return
	var snap: Dictionary = CAMPAIGN_SAVE_MANAGER_SCRIPT.call("capture_battlefield_state", _bound_battle_map, {
		"label": label,
	}) as Dictionary
	if snap.is_empty():
		return
	_undo_stack.append({
		"label": label,
		"snapshot": snap,
	})
	while _undo_stack.size() > UNDO_STACK_LIMIT:
		_undo_stack.remove_at(0)
	_redo_stack.clear()
	_emit_undo_stack_changed(label)


func _perform_undo() -> bool:
	if _undo_stack.is_empty():
		_emit_undo_stack_changed("")
		return false
	var entry: Dictionary = _undo_stack.pop_back() as Dictionary
	var restore_label: String = str(entry.get("label", "未命名动作"))
	var restore_snapshot: Dictionary = (entry.get("snapshot", {}) as Dictionary).duplicate(true)
	if restore_snapshot.is_empty():
		_emit_undo_stack_changed(restore_label)
		return false
	var current_snapshot: Dictionary = CAMPAIGN_SAVE_MANAGER_SCRIPT.call("capture_battlefield_state", _bound_battle_map, {
		"label": "redo:%s" % restore_label,
	}) as Dictionary
	if not current_snapshot.is_empty():
		_redo_stack.append({
			"label": restore_label,
			"snapshot": current_snapshot,
		})
		while _redo_stack.size() > UNDO_STACK_LIMIT:
			_redo_stack.remove_at(0)
	_is_restoring_history = true
	var ok: bool = bool(CAMPAIGN_SAVE_MANAGER_SCRIPT.call("restore_battlefield_state", restore_snapshot, _bound_battle_map))
	_is_restoring_history = false
	if ok:
		combat_log_emitted.emit("[color=#F5B041][撤回] 已撤销: %s[/color]" % restore_label)
	_emit_undo_stack_changed(restore_label)
	return ok


func _perform_redo() -> bool:
	if _redo_stack.is_empty():
		_emit_undo_stack_changed("")
		return false
	var entry: Dictionary = _redo_stack.pop_back() as Dictionary
	var restore_label: String = str(entry.get("label", "未命名动作"))
	var restore_snapshot: Dictionary = (entry.get("snapshot", {}) as Dictionary).duplicate(true)
	if restore_snapshot.is_empty():
		_emit_undo_stack_changed(restore_label)
		return false
	var current_snapshot: Dictionary = CAMPAIGN_SAVE_MANAGER_SCRIPT.call("capture_battlefield_state", _bound_battle_map, {
		"label": "undo:%s" % restore_label,
	}) as Dictionary
	if not current_snapshot.is_empty():
		_undo_stack.append({
			"label": restore_label,
			"snapshot": current_snapshot,
		})
		while _undo_stack.size() > UNDO_STACK_LIMIT:
			_undo_stack.remove_at(0)
	_is_restoring_history = true
	var ok: bool = bool(CAMPAIGN_SAVE_MANAGER_SCRIPT.call("restore_battlefield_state", restore_snapshot, _bound_battle_map))
	_is_restoring_history = false
	if ok:
		combat_log_emitted.emit("[color=#58D68D][重做] 已重做: %s[/color]" % restore_label)
	_emit_undo_stack_changed(restore_label)
	return ok


func _should_snapshot_action(action_type: String, skip_undo: bool) -> bool:
	if skip_undo:
		return false
	if _is_restoring_history:
		return false
	if _is_dispatching:
		return false
	return UNDO_TRACKED_ACTIONS.has(action_type)


func _label_for_action(action_type: String, action: Dictionary) -> String:
	if action.has("label"):
		var custom_label: String = str(action.get("label", "")).strip_edges()
		if not custom_label.is_empty():
			return custom_label
	match action_type:
		"MOVE_TOKEN":
			return "移动单位"
		"CHANGE_HP":
			return "生命变化"
		"SET_TEMP_HP":
			return "临时生命变化"
		"SET_CONDITIONS":
			return "状态变化"
		"RESOLVE_ATTACK":
			return "武器攻击"
		"CAST_SPELL":
			return "施放法术"
		"RESOLVE_UNARMED_STRIKE":
			return "徒手打击"
		"RESOLVE_HIDE":
			return "隐匿动作"
		"RESOLVE_HELP":
			return "协助动作"
		"STAND_UP":
			return "起身"
		"RESOLVE_CUNNING_STRIKE":
			return "诡诈打击"
		"RESOLVE_BRUTAL_STRIKE":
			return "残暴打击"
		"STUNNING_STRIKE":
			return "震慑打击"
		"FLURRY_OF_BLOWS":
			return "连环拳"
		"OFFHAND_ATTACK":
			return "副手攻击"
		"RESOLVE_DIVINE_SMITE":
			return "至圣斩"
		"USE_BARDIC_INSPIRATION_REVERSAL":
			return "诗人激励逆转"
		"READY_ACTION":
			return "预备动作"
		"DODGE_ACTION":
			return "闪避动作"
		"ESCAPE_GRAPPLE":
			return "挣脱擒抱"
		"SET_ELEVATION":
			return "设置高度"
		"RESOLVE_FALL_DAMAGE":
			return "坠落伤害"
		"MOUNT_TOKEN":
			return "骑乘"
		"DISMOUNT_TOKEN":
			return "解除骑乘"
		"TOGGLE_DOOR":
			return "开关门"
		"ADVANCE_TURN":
			return "推进回合"
		"EXECUTE_CPR_WORKFLOW":
			var action_name: String = str(action.get("action_name", action.get("label", "攻击结算"))).strip_edges()
			return "CPR 战斗: %s" % action_name
		_:
			return action_type


func _emit_undo_stack_changed(last_label: String) -> void:
	undo_stack_changed.emit(can_undo(), can_redo(), last_label)


func dispatch(action: Dictionary) -> bool:
	if not action.has("type") or typeof(action["type"]) != TYPE_STRING:
		return false
	var action_type: String = str(action["type"]).strip_edges()
	if action_type.is_empty():
		return false
	if action_type == "UNDO_LAST_ACTION":
		return _perform_undo()
	if action_type == "REDO_LAST_ACTION":
		return _perform_redo()

	var skip_undo: bool = bool(action.get("skip_undo", false))
	var should_snapshot: bool = _should_snapshot_action(action_type, skip_undo)
	var is_top_level_dispatch: bool = not _is_dispatching
	if is_top_level_dispatch:
		_is_dispatching = true
	if should_snapshot:
		push_undo_snapshot(_label_for_action(action_type, action))
	var ok: bool = _dispatch_typed(action_type, action)
	if is_top_level_dispatch:
		_is_dispatching = false
	return ok


func _dispatch_typed(action_type: String, action: Dictionary) -> bool:
	match action_type:
		"MOVE_TOKEN":
			if not _has_string(action, "instance_id") or not (action.get("to_grid") is Vector2i):
				return false
			var instance_id: String = str(action["instance_id"])
			var to_grid: Vector2i = action["to_grid"] as Vector2i
			return _handle_move_token_action(instance_id, to_grid, action)

		"CHANGE_HP":
			return _handle_change_hp(action)

		"SET_TEMP_HP":
			return _handle_set_temp_hp(action)

		"TOGGLE_DOOR":
			if not _has_string(action, "prop_id"):
				return false
			var prop_id: String = str(action["prop_id"])
			var is_open: bool = false
			if action.has("is_open") and typeof(action["is_open"]) == TYPE_BOOL:
				is_open = bool(action["is_open"])
			else:
				is_open = not bool(_door_states.get(prop_id, false))
			_door_states[prop_id] = is_open
			door_toggled.emit(prop_id, is_open)
			return true

		"INTERACT_COMPONENT":
			if _bound_battle_map == null or not _bound_battle_map.has_method("interact_component"):
				return false
			if not _has_string(action, "comp_id"):
				return false
			var comp_id: String = str(action.get("comp_id", "")).strip_edges()
			var actor_id: String = str(action.get("actor_id", "")).strip_edges()
			var result: Dictionary = _bound_battle_map.call("interact_component", comp_id, actor_id) as Dictionary
			return bool(result.get("ok", false))

		"TRANSITION_MAP":
			if _bound_battle_map == null or not _bound_battle_map.has_method("trigger_map_portal"):
				return false
			if not _has_string(action, "comp_id"):
				return false
			var portal_id: String = str(action.get("comp_id", "")).strip_edges()
			var portal_result: Dictionary = _bound_battle_map.call("trigger_map_portal", portal_id) as Dictionary
			return bool(portal_result.get("ok", false))

		"ROLL_DICE":
			if not _has_string(action, "formula") \
					or not _has_string(action, "mode") \
					or typeof(action.get("roller")) != TYPE_STRING \
					or typeof(action.get("label")) != TYPE_STRING:
				return false
			var formula: String = str(action["formula"])
			var mode: String = str(action["mode"])
			var roller: String = str(action["roller"])
			var label: String = str(action["label"])
			var dice: Node = get_node_or_null("/root/DiceEngine")
			var result: Dictionary = dice.call("roll", formula, mode, roller, label) as Dictionary if dice != null else {}
			dice_rolled.emit(result)
			return true

		"SET_VIEW_MODE":
			if not _has_string(action, "mode"):
				return false
			var mode: String = str(action["mode"])
			if mode != "dm" and mode != "player":
				return false
			view_mode_changed.emit(mode)
			return true

		"ADVANCE_TURN":
			if not _has_string(action, "action_cmd"):
				return false
			var cmd: String = str(action["action_cmd"])
			if cmd != "start" and cmd != "next" and cmd != "end":
				return false
			if cmd == "start":
				_combat_state["active"] = true
				_combat_state["round"] = 1
				_combat_state["current_index"] = 0
			elif cmd == "next":
				if not bool(_combat_state["active"]):
					_combat_state["active"] = true
					_combat_state["round"] = 1
					_combat_state["current_index"] = 0
				else:
					_combat_state["current_index"] = int(_combat_state["current_index"]) + 1
			elif cmd == "end":
				_combat_state["active"] = false
				_combat_state["round"] = 0
				_combat_state["current_index"] = 0
			if action.has("initiative_order") and typeof(action["initiative_order"]) == TYPE_ARRAY:
				_combat_state["initiative_order"] = (action["initiative_order"] as Array).duplicate(true)
			var payload: Dictionary = _combat_state.duplicate(true)
			payload["action_cmd"] = cmd
			turn_advanced.emit(payload)
			return true

		"SPAWN_TOKEN":
			if not _has_string(action, "asset_id") \
					or not (action.get("grid_pos") is Vector2i) \
					or not _has_string(action, "faction"):
				return false
			var token_data: Dictionary = action.duplicate(true)
			token_data.erase("type")
			token_spawned.emit(token_data)
			return true

		"DELETE_TOKEN":
			if not _has_string(action, "instance_id"):
				return false
			var instance_id: String = str(action["instance_id"])
			_token_hp_states.erase(instance_id)
			_token_condition_states.erase(instance_id)
			_last_instant_death.erase(instance_id)
			_readied_actions.erase(instance_id)
			_clear_grapple_state_for_token(instance_id)
			_clear_mount_state_for_token(instance_id)
			token_deleted.emit(instance_id)
			return true

		"SET_CONDITIONS":
			if not _has_string(action, "instance_id") or typeof(action.get("conditions")) != TYPE_ARRAY:
				return false
			var set_instance_id: String = str(action.get("instance_id", ""))
			var set_conditions: Array[String] = _extract_string_array(action.get("conditions", []))
			var set_exhaustion: int = int(action.get("exhaustion_level", _get_exhaustion_level(set_instance_id)))
			_set_conditions(set_instance_id, set_conditions, clampi(set_exhaustion, 0, 6))
			if set_conditions.has("grappled") and _has_string(action, "grappler_id"):
				_register_grapple_pair(str(action.get("grappler_id", "")), set_instance_id)
			return true

		"TOGGLE_CONDITION":
			if not _has_string(action, "instance_id") or not _has_string(action, "condition"):
				return false
			var instance_id: String = str(action["instance_id"])
			var cond: String = str(action["condition"]).strip_edges().to_lower()
			if cond == "clear":
				_set_conditions(instance_id, [], _get_exhaustion_level(instance_id))
				return true
			var cstate: Dictionary = _get_condition_state(instance_id)
			var conds: Array[String] = _as_string_array(cstate.get("conditions", []) as Array)
			var should_add: bool = not conds.has(cond)
			_set_condition_presence(instance_id, cond, should_add)
			return true

		"SET_EXHAUSTION":
			if not _has_string(action, "instance_id") or typeof(action.get("level")) != TYPE_INT:
				return false
			var instance_id: String = str(action["instance_id"])
			var level: int = clampi(int(action["level"]), 0, 6)
			var conds: Array[String] = _as_string_array((_get_condition_state(instance_id).get("conditions", []) as Array))
			_set_conditions(instance_id, conds, level)
			return true

		"RESOLVE_ATTACK":
			return _handle_resolve_attack(action)

		"RESOLVE_CUNNING_STRIKE":
			return _handle_resolve_cunning_strike(action)

		"RESOLVE_BRUTAL_STRIKE":
			return _handle_resolve_brutal_strike(action)

		"STUNNING_STRIKE":
			return _handle_stunning_strike(action)

		"FLURRY_OF_BLOWS":
			return _handle_flurry_of_blows(action)

		"OFFHAND_ATTACK":
			return _handle_offhand_attack(action)

		"RESOLVE_DIVINE_SMITE":
			return _handle_resolve_divine_smite(action)

		"USE_BARDIC_INSPIRATION_REVERSAL":
			return _handle_bardic_inspiration_reversal(action)

		"EXECUTE_CPR_WORKFLOW":
			return _handle_execute_cpr_workflow(action)

		"RESPOND_REACTION":
			return _handle_respond_reaction(action)

		"TRIGGER_OPPORTUNITY_ATTACKS":
			return _handle_trigger_opportunity_attacks(action)

		"CHECK_COUNTERSPELL":
			return _handle_check_counterspell(action)

		"EMIT_COMBAT_LOG":
			if not _has_string(action, "bbcode"):
				return false
			combat_log_emitted.emit(str(action["bbcode"]))
			return true

		"USE_TURN_RESOURCE":
			if not _has_string(action, "instance_id") or not _has_string(action, "resource"):
				return false
			var res_instance_id: String = str(action["instance_id"])
			var resource: String = str(action["resource"]).strip_edges().to_lower()
			var valid_resources: Array[String] = [
				"action",
				"bonus_action",
				"reaction",
				"dash",
				"disengage",
				"dodge",
				"attack",
				"nick",
			]
			if not valid_resources.has(resource):
				return false
			turn_resource_requested.emit(res_instance_id, resource)
			return true

		"READY_ACTION":
			return _handle_ready_action(action)

		"TRIGGER_READY_ACTION":
			return _handle_trigger_ready_action(action)

		"DODGE_ACTION":
			return _handle_dodge_action(action)

		"ESCAPE_GRAPPLE":
			return _handle_escape_grapple(action)

		"SET_ELEVATION":
			return _handle_set_elevation(action)

		"RESOLVE_FALL_DAMAGE":
			return _handle_resolve_fall_damage(action)

		"MOUNT_TOKEN":
			return _handle_mount_token(action)

		"DISMOUNT_TOKEN":
			return _handle_dismount_token(action)

		"RESOLVE_UNARMED_STRIKE":
			return _handle_resolve_unarmed_strike(action)

		"RESOLVE_HIDE":
			return _handle_resolve_hide(action)

		"RESOLVE_HELP":
			return _handle_resolve_help(action)

		"STAND_UP":
			return _handle_stand_up(action)

		"REGISTER_BOSS_TRAITS":
			return _handle_register_boss_traits(action)

		"USE_LEGENDARY_ACTION":
			return _handle_use_legendary_action(action)

		"TRIGGER_LAIR_ACTION":
			return _handle_trigger_lair_action(action)

		"CONSUME_RECHARGE_ABILITY":
			return _handle_consume_recharge_ability(action)

		"ROLL_RECHARGE":
			return _handle_roll_recharge(action)

		"APPLY_REGENERATION":
			return _handle_apply_regeneration(action)

		"RESOLVE_AOE":
			if not _has_string(action, "caster_name") \
					or not _has_string(action, "spell_name") \
					or not _has_string(action, "save_ability") \
					or typeof(action.get("save_dc")) != TYPE_INT \
					or not _has_string(action, "damage_formula") \
					or not _has_string(action, "damage_type") \
					or typeof(action.get("half_on_save")) != TYPE_BOOL \
					or typeof(action.get("target_ids")) != TYPE_ARRAY \
					or typeof(action.get("targets_data")) != TYPE_ARRAY:
				return false
			var caster_name: String = str(action["caster_name"])
			var spell_name: String = str(action["spell_name"])
			var save_ability: String = str(action["save_ability"])
			var save_dc: int = int(action["save_dc"])
			var damage_formula: String = str(action["damage_formula"])
			var damage_type: String = str(action["damage_type"])
			var half_on_save: bool = bool(action["half_on_save"])
			var target_ids: Array = action["target_ids"] as Array
			var raw_targets: Array = action["targets_data"] as Array
			var targets_typed: Array[Dictionary] = []
			var aoe_caster_id: String = str(action.get("caster_id", "")).strip_edges()
			for i: int in range(raw_targets.size()):
				var td: Dictionary = (raw_targets[i] as Dictionary).duplicate(true) if typeof(raw_targets[i]) == TYPE_DICTIONARY else {}
				if not td.has("instance_id") and i < target_ids.size():
					td["instance_id"] = str(target_ids[i])
				var tid_aoe: String = str(td.get("instance_id", "")).strip_edges()
				if not aoe_caster_id.is_empty() and not tid_aoe.is_empty() and _bound_battle_map != null and _bound_battle_map.has_method("has_token_line_of_sight"):
					if not bool(_bound_battle_map.call("has_token_line_of_sight", aoe_caster_id, tid_aoe)):
						continue
				targets_typed.append(td)
			if targets_typed.is_empty() and not raw_targets.is_empty():
				combat_log_emitted.emit("[color=#E74C3C][阻挡] %s 失败：范围内所有目标均被墙体或关闭的门遮挡！[/color]" % spell_name)
				return false
			var rules: Node = get_node_or_null("/root/Rules5r")
			var aoe_res: Dictionary = rules.call(
				"resolve_aoe_save",
				caster_name,
				spell_name,
				save_ability,
				save_dc,
				damage_formula,
				damage_type,
				half_on_save,
				targets_typed
			) as Dictionary if rules != null else {}
			var per_results: Array = aoe_res.get("results", []) as Array
			for idx: int in range(per_results.size()):
				var item: Dictionary = per_results[idx] as Dictionary
				var dmg: int = int(item.get("final_damage", 0))
				var tid: String = str(item.get("instance_id", ""))
				if tid.is_empty() and idx < target_ids.size():
					tid = str(target_ids[idx])
				if dmg > 0 and not tid.is_empty():
					dispatch({
						"type": "CHANGE_HP",
						"instance_id": tid,
						"delta": -dmg,
					})
			aoe_resolved.emit(aoe_res)
			var aoe_summary: String = str(aoe_res.get("summary_bbcode", ""))
			if not aoe_summary.is_empty():
				combat_log_emitted.emit(aoe_summary)
			return true

		"START_TURN":
			if not _has_string(action, "instance_id"):
				return false
			var start_id: String = str(action["instance_id"]).strip_edges()
			_readied_actions.erase(start_id)
			var se_node: Node = get_node_or_null("/root/SpellEngine5r")
			if se_node != null and se_node.has_method("reset_turn_spell_state"):
				se_node.call("reset_turn_spell_state", start_id)
			var cpr_node: Node = get_node_or_null("/root/CombatWorkflowCPR")
			if cpr_node != null and cpr_node.has_method("reset_turn_cpr_state"):
				cpr_node.call("reset_turn_cpr_state", start_id)
			if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
				var t_node: Node = _bound_battle_map.call("get_token", start_id) as Node
				if t_node != null and t_node.has_method("reset_turn_resources"):
					t_node.call("reset_turn_resources")
				if t_node != null and se_node != null and se_node.has_method("trigger_persistent_zones_for_actor") and t_node.has_method("to_token_data"):
					var zone_hits: Array = se_node.call(
						"trigger_persistent_zones_for_actor",
						t_node.call("to_token_data") as Dictionary,
						t_node.get("grid_pos") as Vector2i,
						"turn_start",
						maxi(1, int(_combat_state.get("round", 1)))
					) as Array
					for hit_var: Variant in zone_hits:
						if typeof(hit_var) != TYPE_DICTIONARY:
							continue
						var hit: Dictionary = hit_var as Dictionary
						var zone_dmg: int = maxi(0, int(hit.get("final_damage", 0)))
						if zone_dmg > 0:
							dispatch({
								"type": "CHANGE_HP",
								"instance_id": start_id,
								"delta": -zone_dmg,
								"skip_undo": true,
							})
						var apply_cond: String = str(hit.get("apply_condition", "")).strip_edges().to_lower()
						if not apply_cond.is_empty():
							add_condition(start_id, apply_cond)
						combat_log_emitted.emit("[color=#BB8FCE][持续区域] %s 回合开始触发 %s，受到 [b]%d[/b] 点%s伤害%s。[/color]" % [
							start_id,
							str(hit.get("zone_name", "法术区域")),
							zone_dmg,
							str(hit.get("damage_type", "")),
							("，并附加状态 [%s]" % apply_cond) if not apply_cond.is_empty() else "",
						])
			_process_boss_start_turn(start_id)
			return true

		"USE_FEATURE":
			var char_data: CharacterData = action.get("character_data", null) as CharacterData
			if char_data == null or not _has_string(action, "feature_id"):
				return false
			var feature_id: String = str(action["feature_id"])
			var instance_id: String = str(action.get("instance_id", ""))
			var rules: Node = get_node_or_null("/root/Rules5r")
			var res: Dictionary = rules.call("use_feature", char_data, feature_id) as Dictionary if rules != null else {}
			var ok: bool = bool(res.get("ok", false))
			if ok and not instance_id.is_empty():
				var heal_amt: int = int(res.get("heal_amount", 0))
				if heal_amt > 0:
					dispatch({
						"type": "CHANGE_HP",
						"instance_id": instance_id,
						"delta": heal_amt,
					})
				var temp_hp_amt: int = int(res.get("temp_hp_amount", 0))
				if temp_hp_amt > 0:
					var cur_temp: int = get_token_temp_hp(instance_id)
					if temp_hp_amt > cur_temp:
						dispatch({
							"type": "SET_TEMP_HP",
							"instance_id": instance_id,
							"amount": temp_hp_amt,
						})
				if bool(res.get("restore_action", false)):
					if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
						var tok_node: Node = _bound_battle_map.call("get_token", instance_id) as Node
						if tok_node != null:
							tok_node.set("action_available", true)
							if tok_node.has_method("get_turn_resources_snapshot"):
								notify_turn_resources_changed(instance_id, tok_node.call("get_turn_resources_snapshot") as Dictionary)
				var apply_cond: String = str(res.get("apply_condition", ""))
				if not apply_cond.is_empty():
					add_condition(instance_id, apply_cond)
				var apply_eff: Variant = res.get("apply_effect", {})
				if typeof(apply_eff) == TYPE_DICTIONARY and not (apply_eff as Dictionary).is_empty():
					var eff_mgr: Node = get_node_or_null("/root/EffectManager")
					if eff_mgr != null and eff_mgr.has_method("add_effect"):
						eff_mgr.call("add_effect", instance_id, (apply_eff as Dictionary).duplicate(true))
				var feat_tf: String = str(res.get("transform_form", "")).strip_edges().to_lower()
				if not feat_tf.is_empty():
					_handle_transform_token({
						"instance_id": instance_id,
						"form_id": feat_tf,
						"mode": str(res.get("transform_mode", "wild_shape")),
						"caster_id": instance_id,
						"concentration": false,
						"druid_level": char_data.level,
					})
			var feat_summary: String = str(res.get("summary_bbcode", ""))
			if not feat_summary.is_empty():
				dispatch({ "type": "EMIT_COMBAT_LOG", "bbcode": feat_summary })
			return ok

		"CAST_SPELL":
			if not action.has("spell_id") and not action.has("spell"):
				return false
			var spell_payload: Variant = action.get("spell", action.get("spell_id", ""))
			var slot_level: int = int(action.get("slot_level", -1))
			var caster_id: String = str(action.get("instance_id", "")).strip_edges()
			var target_id: String = str(action.get("target_id", "")).strip_edges()
			var target_data: Dictionary = action.get("target_data", {}) as Dictionary
			var targets: Array = []
			if action.has("targets") and typeof(action["targets"]) == TYPE_ARRAY:
				targets = (action["targets"] as Array).duplicate(true)
			elif not target_data.is_empty():
				targets = [target_data.duplicate(true)]

			var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
			if action.has("enemies_data") and typeof(action["enemies_data"]) == TYPE_ARRAY:
				context["enemies"] = (action["enemies_data"] as Array).duplicate(true)
			elif action.has("enemies") and typeof(action["enemies"]) == TYPE_ARRAY:
				context["enemies"] = (action["enemies"] as Array).duplicate(true)
			if action.has("subtle_spell") and not context.has("subtle_spell"):
				context["subtle_spell"] = bool(action.get("subtle_spell", false))
			var has_enemy_casters: bool = context.has("enemies") and typeof(context.get("enemies", [])) == TYPE_ARRAY and not (context.get("enemies", []) as Array).is_empty()
			var subtle_spell: bool = bool(context.get("subtle_spell", false))
			if has_enemy_casters and not subtle_spell:
				context["enable_counterspell"] = true

			var caster_dict: Dictionary = {}
			if action.has("caster_data") and typeof(action["caster_data"]) == TYPE_DICTIONARY:
				caster_dict = (action["caster_data"] as Dictionary).duplicate(true)
			var caster_data: CharacterData = action.get("character_data", null) as CharacterData
			if caster_dict.is_empty() and caster_data != null:
				caster_dict = _build_caster_dict_from_character_data(caster_data, caster_id)
			if caster_dict.is_empty():
				return false
			if caster_id.is_empty():
				caster_id = str(caster_dict.get("instance_id", "")).strip_edges()
			if caster_dict.get("instance_id", "") == "" and not caster_id.is_empty():
				caster_dict["instance_id"] = caster_id
			var metamagic_context: Dictionary = _apply_metamagic_to_cast_spell(caster_dict, spell_payload, context)
			if not bool(metamagic_context.get("ok", false)):
				var mm_fail: Dictionary = {
					"ok": false,
					"reason": str(metamagic_context.get("reason", "metamagic_failed")),
					"spell_id": str(metamagic_context.get("spell_id", "")),
					"metamagic": str(metamagic_context.get("metamagic", "")),
					"summary_bbcode": str(metamagic_context.get("summary_bbcode", "")),
				}
				spell_cast_resolved.emit(mm_fail.duplicate(true))
				if not str(mm_fail.get("summary_bbcode", "")).is_empty():
					dispatch({ "type": "EMIT_COMBAT_LOG", "bbcode": str(mm_fail.get("summary_bbcode", "")) })
				return false
			spell_payload = metamagic_context.get("spell_payload", spell_payload)
			context = (metamagic_context.get("context", context) as Dictionary).duplicate(true)

			# Enforce Line-of-Sight against walls/closed doors for targeted spells on the active map!
			if _bound_battle_map != null and _bound_battle_map.has_method("has_token_line_of_sight") and not caster_id.is_empty():
				if not targets.is_empty():
					var visible_targets: Array = []
					for t_var: Variant in targets:
						if typeof(t_var) != TYPE_DICTIONARY:
							continue
						var td: Dictionary = t_var as Dictionary
						var tid_chk: String = str(td.get("instance_id", "")).strip_edges()
						if tid_chk.is_empty() or tid_chk == caster_id or bool(_bound_battle_map.call("has_token_line_of_sight", caster_id, tid_chk)):
							visible_targets.append(td)
					if visible_targets.is_empty():
						combat_log_emitted.emit("[color=#E74C3C][阻挡] 施法失败：目标视线被墙体或关闭的门阻挡！[/color]")
						return false
					targets = visible_targets
				elif not target_id.is_empty() and target_id != caster_id:
					if not bool(_bound_battle_map.call("has_token_line_of_sight", caster_id, target_id)):
						combat_log_emitted.emit("[color=#E74C3C][阻挡] 施法失败：目标视线被墙体或关闭的门阻挡！[/color]")
						return false

			var spell_engine: Node = get_node_or_null("/root/SpellEngine5r")
			var res: Dictionary = {}
			if spell_engine != null:
				res = spell_engine.call("cast_spell", caster_dict, spell_payload, slot_level, targets, context) as Dictionary
			else:
				var rules: Node = get_node_or_null("/root/Rules5r")
				if caster_data == null or rules == null or typeof(spell_payload) != TYPE_STRING:
					return false
				res = rules.call("cast_spell", caster_data, str(spell_payload), slot_level, target_data) as Dictionary

			if caster_data != null and caster_dict.has("spell_slots"):
				caster_data.spell_slots = (caster_dict.get("spell_slots", {}) as Dictionary).duplicate(true)

			spell_cast_resolved.emit(res.duplicate(true))
			var ok: bool = bool(res.get("ok", false))
			if not ok:
				var fail_msg: String = str(res.get("summary_bbcode", ""))
				if not fail_msg.is_empty():
					dispatch({ "type": "EMIT_COMBAT_LOG", "bbcode": fail_msg })
				return false

			var has_per_target: bool = res.has("per_target_results") and typeof(res["per_target_results"]) == TYPE_ARRAY and not (res["per_target_results"] as Array).is_empty()

			var heal_amt: int = int(res.get("heal_amount", 0))
			if heal_amt > 0 and not has_per_target:
				var heal_target: String = target_id if not target_id.is_empty() else caster_id
				if heal_target.is_empty() and not targets.is_empty() and typeof(targets[0]) == TYPE_DICTIONARY:
					heal_target = str((targets[0] as Dictionary).get("instance_id", "")).strip_edges()
				if not heal_target.is_empty():
					dispatch({
						"type": "CHANGE_HP",
						"instance_id": heal_target,
						"delta": heal_amt,
					})

			var temp_hp_amt: int = int(res.get("temp_hp_amount", 0))
			if temp_hp_amt > 0 and not has_per_target:
				var thp_target: String = target_id if not target_id.is_empty() else caster_id
				if thp_target.is_empty() and not targets.is_empty() and typeof(targets[0]) == TYPE_DICTIONARY:
					thp_target = str((targets[0] as Dictionary).get("instance_id", "")).strip_edges()
				if not thp_target.is_empty():
					var cur_thp: int = get_token_temp_hp(thp_target)
					if temp_hp_amt > cur_thp:
						dispatch({
							"type": "SET_TEMP_HP",
							"instance_id": thp_target,
							"amount": temp_hp_amt,
						})

			var final_dmg: int = int(res.get("final_damage", 0))
			if final_dmg > 0 and not has_per_target:
				var damage_target_id: String = target_id
				if damage_target_id.is_empty() and not targets.is_empty() and typeof(targets[0]) == TYPE_DICTIONARY:
					damage_target_id = str((targets[0] as Dictionary).get("instance_id", "")).strip_edges()
				if not damage_target_id.is_empty():
					dispatch({
						"type": "CHANGE_HP",
						"instance_id": damage_target_id,
						"delta": -final_dmg,
					})

			var spell_cond: String = str(res.get("apply_condition", "")).strip_edges().to_lower()
			if not spell_cond.is_empty() and not has_per_target:
				var cond_target_id: String = target_id
				if cond_target_id.is_empty() and not targets.is_empty() and typeof(targets[0]) == TYPE_DICTIONARY:
					cond_target_id = str((targets[0] as Dictionary).get("instance_id", "")).strip_edges()
				if not cond_target_id.is_empty():
					add_condition(cond_target_id, spell_cond)

			if bool(res.get("apply_concentration", false)) and not caster_id.is_empty():
				add_condition(caster_id, "concentrating")

			if res.has("per_target_results") and typeof(res["per_target_results"]) == TYPE_ARRAY:
				for item_var: Variant in res["per_target_results"] as Array:
					if typeof(item_var) != TYPE_DICTIONARY:
						continue
					var item: Dictionary = item_var as Dictionary
					var tid: String = str(item.get("target_id", "")).strip_edges()
					var heal_each: int = int(item.get("heal_amount", 0))
					if heal_each > 0 and not tid.is_empty():
						dispatch({
							"type": "CHANGE_HP",
							"instance_id": tid,
							"delta": heal_each,
						})
					var thp_each: int = int(item.get("temp_hp_amount", 0))
					if thp_each > 0 and not tid.is_empty():
						var cur_each: int = get_token_temp_hp(tid)
						if thp_each > cur_each:
							dispatch({
								"type": "SET_TEMP_HP",
								"instance_id": tid,
								"amount": thp_each,
							})
					var dmg: int = int(item.get("final_damage", 0))
					if dmg > 0 and not tid.is_empty():
						dispatch({
							"type": "CHANGE_HP",
							"instance_id": tid,
							"delta": -dmg,
						})
					var item_cond: String = str(item.get("apply_condition", "")).strip_edges().to_lower()
					if not item_cond.is_empty() and not tid.is_empty():
						add_condition(tid, item_cond)
			if str(res.get("metamagic", "")).strip_edges().to_lower() == "quickened" and not caster_id.is_empty():
				dispatch({
					"type": "USE_TURN_RESOURCE",
					"instance_id": caster_id,
					"resource": "bonus_action",
				})

			var summon_tpl: String = str(res.get("summon_template", "")).strip_edges().to_lower()
			if not summon_tpl.is_empty() and not caster_id.is_empty():
				_handle_summon_creature({
					"caster_id": caster_id,
					"template_id": summon_tpl,
					"slot_level": int(res.get("effective_slot_level", 1)),
					"concentration": bool(res.get("apply_concentration", false)),
					"spell_id": str(res.get("spell_id", "")),
				})

			var spell_tf: String = str(res.get("transform_form", "")).strip_edges().to_lower()
			if not spell_tf.is_empty():
				var tf_target_id: String = target_id
				if tf_target_id.is_empty() and not targets.is_empty() and typeof(targets[0]) == TYPE_DICTIONARY:
					tf_target_id = str((targets[0] as Dictionary).get("instance_id", "")).strip_edges()
				if tf_target_id.is_empty():
					tf_target_id = caster_id
				if not tf_target_id.is_empty():
					_handle_transform_token({
						"instance_id": tf_target_id,
						"form_id": spell_tf,
						"mode": str(res.get("transform_mode", "polymorph")),
						"caster_id": caster_id,
						"concentration": bool(res.get("apply_concentration", true)),
					})

			var spell_summary: String = str(res.get("summary_bbcode", ""))
			if not spell_summary.is_empty():
				dispatch({ "type": "EMIT_COMBAT_LOG", "bbcode": spell_summary })
			return true

		"SUMMON_CREATURE":
			return _handle_summon_creature(action)

		"DISMISS_SUMMON":
			return _handle_dismiss_summon(action)

		"TRANSFORM_TOKEN":
			return _handle_transform_token(action)

		"REVERT_TRANSFORM":
			return _handle_revert_transform(action)

		_:
			return false


func get_active_summons() -> Dictionary:
	return _active_summons.duplicate(true)


func is_summon_token(instance_id: String) -> bool:
	return _active_summons.has(instance_id.strip_edges())


func is_token_transformed(instance_id: String) -> bool:
	return _transformed_tokens.has(instance_id.strip_edges())


func get_transform_state(instance_id: String) -> Dictionary:
	return (_transformed_tokens.get(instance_id.strip_edges(), {}) as Dictionary).duplicate(true)


func get_mount_for_rider(rider_id: String) -> String:
	return str(_rider_mounts.get(rider_id.strip_edges(), ""))


func get_rider_for_mount(mount_id: String) -> String:
	return str(_mount_riders.get(mount_id.strip_edges(), ""))


func get_boss_traits(instance_id: String) -> Dictionary:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty() or not _boss_traits.has(clean_id):
		return {}
	return (_boss_traits[clean_id] as Dictionary).duplicate(true)


func try_spend_legendary_resistance(instance_id: String) -> bool:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty() or not _boss_traits.has(clean_id):
		return false
	var traits: Dictionary = _boss_traits[clean_id] as Dictionary
	if not bool(BOSS_MECHANICS_SCRIPT.call("spend_legendary_resistance_on_traits", traits)):
		return false
	_boss_traits[clean_id] = traits
	return true


func is_mounted_pair(token_a: String, token_b: String) -> bool:
	var a: String = token_a.strip_edges()
	var b: String = token_b.strip_edges()
	if a.is_empty() or b.is_empty():
		return false
	return str(_rider_mounts.get(a, "")) == b or str(_rider_mounts.get(b, "")) == a


func on_concentration_cleared(source_id: String) -> void:
	var clean_src: String = source_id.strip_edges()
	if clean_src.is_empty():
		return
	# Dismiss all concentration summons owned by source_id
	var dismiss_ids: Array[String] = []
	for sid_var: Variant in _active_summons.keys():
		var sid: String = str(sid_var)
		var info: Dictionary = _active_summons[sid] as Dictionary
		if str(info.get("owner_id", "")) == clean_src and bool(info.get("concentration", false)):
			dismiss_ids.append(sid)
	for sid: String in dismiss_ids:
		_handle_dismiss_summon({"summon_id": sid, "reason": "专注中断"})
	# Revert all concentration polymorphs cast by source_id
	var revert_ids: Array[String] = []
	for tid_var: Variant in _transformed_tokens.keys():
		var tid: String = str(tid_var)
		var tinfo: Dictionary = _transformed_tokens[tid] as Dictionary
		if str(tinfo.get("caster_id", "")) == clean_src and bool(tinfo.get("concentration", false)):
			revert_ids.append(tid)
	for tid: String in revert_ids:
		_handle_revert_transform({"instance_id": tid, "reason": "专注中断"})


func _pick_free_summon_grid(caster_id: String, requested: Variant) -> Vector2i:
	if requested is Vector2i:
		return requested as Vector2i
	if _bound_battle_map == null or not _bound_battle_map.has_method("get_token"):
		return Vector2i(1, 1)
	var caster_tok: Node = _bound_battle_map.call("get_token", caster_id) as Node
	if caster_tok == null:
		return Vector2i(1, 1)
	var base_grid: Vector2i = caster_tok.get("grid_pos") as Vector2i
	var offsets: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
		Vector2i(2, 0), Vector2i(0, 2),
	]
	for off: Vector2i in offsets:
		var cand: Vector2i = base_grid + off
		if _bound_battle_map.has_method("_is_cell_walkable") and not bool(_bound_battle_map.call("_is_cell_walkable", cand)):
			continue
		if _bound_battle_map.has_method("_is_cell_occupied_by_other") and bool(_bound_battle_map.call("_is_cell_occupied_by_other", cand, "")):
			continue
		return cand
	return base_grid + Vector2i(1, 0)


func _handle_summon_creature(action: Dictionary) -> bool:
	var caster_id: String = str(action.get("caster_id", action.get("instance_id", ""))).strip_edges()
	var template_id: String = str(action.get("template_id", "")).strip_edges().to_lower()
	var slot_level: int = maxi(1, int(action.get("slot_level", 1)))
	var tpl: Dictionary = SUMMON_TRANSFORM_SCRIPT.call("get_summon_template", template_id, slot_level) as Dictionary
	if tpl.is_empty():
		return false
	var caster_faction: String = str(action.get("faction", "pc")).strip_edges().to_lower()
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token") and not caster_id.is_empty():
		var ctok: Node = _bound_battle_map.call("get_token", caster_id) as Node
		if ctok != null:
			caster_faction = str(ctok.get("faction"))
	_summon_counter += 1
	var summon_id: String = str(action.get("summon_id", "summon_%s_%d" % [template_id, _summon_counter])).strip_edges()
	var spawn_grid: Vector2i = _pick_free_summon_grid(caster_id, action.get("grid_pos", null))
	var hp_val: int = maxi(1, int(tpl.get("hp", 10)))
	var ac_val: int = int(tpl.get("ac", 12))
	var spd_val: int = int(tpl.get("speed_ft", 30))
	var size_val: int = maxi(1, int(tpl.get("size_tiles", 1)))
	var is_conc: bool = bool(action.get("concentration", false))
	var summon_name: String = str(action.get("name", tpl.get("name", template_id)))

	var spawn_payload: Dictionary = {
		"type": "SPAWN_TOKEN",
		"instance_id": summon_id,
		"name": summon_name,
		"asset_id": str(tpl.get("asset_id", "monster_goblin")),
		"faction": caster_faction,
		"grid_pos": spawn_grid,
		"hp": hp_val,
		"max_hp": hp_val,
		"ac": ac_val,
		"speed_ft": spd_val,
		"size_tiles": size_val,
		"character_data": {
			"name": summon_name,
			"hp_current": hp_val,
			"hp_max": hp_val,
			"ac": ac_val,
			"quick_actions": (tpl.get("quick_actions", []) as Array).duplicate(true),
			"is_summon": true,
			"summon_owner_id": caster_id,
			"is_familiar": bool(tpl.get("is_familiar", false)),
		},
		"skip_undo": true,
	}
	var ok: bool = dispatch(spawn_payload)
	if not ok:
		return false
	register_token_hp(summon_id, hp_val, hp_val, 0)
	var sinfo: Dictionary = {
		"summon_id": summon_id,
		"owner_id": caster_id,
		"template_id": template_id,
		"name": summon_name,
		"concentration": is_conc,
		"invulnerable": bool(tpl.get("invulnerable", false)),
		"is_familiar": bool(tpl.get("is_familiar", false)),
		"grid_pos": spawn_grid,
		"spell_id": str(action.get("spell_id", "")),
	}
	_active_summons[summon_id] = sinfo
	summon_spawned.emit(sinfo.duplicate(true))
	combat_log_emitted.emit("[color=#76D7C4][召唤] %s 在 %s 现身（HP %d | AC %d%s）[/color]" % [
		summon_name, str(spawn_grid), hp_val, ac_val, " | 专注" if is_conc else "",
	])
	return true


func _handle_dismiss_summon(action: Dictionary) -> bool:
	var summon_id: String = str(action.get("summon_id", "")).strip_edges()
	var reason: String = str(action.get("reason", "主动解散")).strip_edges()
	if summon_id.is_empty():
		var owner_id: String = str(action.get("owner_id", "")).strip_edges()
		if owner_id.is_empty():
			return false
		var only_conc: bool = bool(action.get("only_concentration", false))
		var ids: Array[String] = []
		for sid_var: Variant in _active_summons.keys():
			var sid: String = str(sid_var)
			var info: Dictionary = _active_summons[sid] as Dictionary
			if str(info.get("owner_id", "")) == owner_id and (not only_conc or bool(info.get("concentration", false))):
				ids.append(sid)
		for sid: String in ids:
			_handle_dismiss_summon({"summon_id": sid, "reason": reason})
		return not ids.is_empty()

	if not _active_summons.has(summon_id):
		return false
	var info: Dictionary = _active_summons[summon_id] as Dictionary
	var sname: String = str(info.get("name", summon_id))
	_active_summons.erase(summon_id)
	dispatch({"type": "DELETE_TOKEN", "instance_id": summon_id, "skip_undo": true})
	summon_dismissed.emit(summon_id)
	combat_log_emitted.emit("[color=#95A5A6][召唤退场] %s 已消散（%s）[/color]" % [sname, reason])
	return true


func _handle_transform_token(action: Dictionary) -> bool:
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var form_id: String = str(action.get("form_id", "")).strip_edges().to_lower()
	var mode: String = str(action.get("mode", "wild_shape")).strip_edges().to_lower()
	var caster_id: String = str(action.get("caster_id", instance_id)).strip_edges()
	var is_conc: bool = bool(action.get("concentration", mode == "polymorph"))
	var form: Dictionary = SUMMON_TRANSFORM_SCRIPT.call("get_beast_form", form_id) as Dictionary
	if instance_id.is_empty() or form.is_empty():
		return false

	var tok: Node = _bound_battle_map.call("get_token", instance_id) as Node if (_bound_battle_map != null and _bound_battle_map.has_method("get_token")) else null
	# Snapshot original form only on first transformation (so double-transform still reverts to true form!)
	if not _transformed_tokens.has(instance_id):
		var orig_snap: Dictionary = {
			"instance_id": instance_id,
			"mode": mode,
			"form_id": form_id,
			"form_name": str(form.get("name", form_id)),
			"caster_id": caster_id,
			"concentration": is_conc,
			"orig_name": str(tok.get("token_name")) if tok != null else instance_id,
			"orig_ac": int(tok.get("ac")) if tok != null else 10,
			"orig_speed_ft": int(tok.get("base_speed_ft")) if tok != null else 30,
			"orig_size_tiles": int(tok.get("size_tiles")) if tok != null else 1,
			"orig_character_data": (tok.get("character_data") as Dictionary).duplicate(true) if (tok != null and typeof(tok.get("character_data")) == TYPE_DICTIONARY) else {},
		}
		_transformed_tokens[instance_id] = orig_snap
	else:
		var prev: Dictionary = _transformed_tokens[instance_id] as Dictionary
		prev["mode"] = mode
		prev["form_id"] = form_id
		prev["form_name"] = str(form.get("name", form_id))
		prev["caster_id"] = caster_id
		prev["concentration"] = is_conc
		_transformed_tokens[instance_id] = prev

	var form_name: String = str(form.get("name", form_id))
	var base_name: String = str((_transformed_tokens[instance_id] as Dictionary).get("orig_name", instance_id))
	var form_ac: int = int(form.get("ac", 12))
	var form_spd: int = int(form.get("speed_ft", 30))
	var form_size: int = maxi(1, int(form.get("size_tiles", 1)))
	var form_thp: int = maxi(1, int(form.get("temp_hp", 10)))
	if mode == "wild_shape":
		var dlvl: int = maxi(2, int(action.get("druid_level", 10)))
		form_thp = maxi(form_thp, dlvl * 3)

	if tok != null:
		tok.set("token_name", "%s [%s]" % [base_name, form_name])
		tok.set("ac", maxi(int(tok.get("ac")), form_ac) if mode == "wild_shape" else form_ac)
		tok.set("base_speed_ft", form_spd)
		tok.set("remaining_speed_ft", form_spd)
		tok.set("size_tiles", form_size)
		var cdict: Dictionary = (tok.get("character_data") as Dictionary).duplicate(true) if typeof(tok.get("character_data")) == TYPE_DICTIONARY else {}
		cdict["quick_actions"] = (form.get("quick_actions", []) as Array).duplicate(true)
		cdict["transformed_form"] = form_id
		tok.set("character_data", cdict)
		if tok.has_method("queue_redraw"):
			tok.call("queue_redraw")

	# 2024 D&D 5r: Both Wild Shape and Polymorph grant beast Temporary HP!
	dispatch({"type": "SET_TEMP_HP", "instance_id": instance_id, "amount": form_thp, "force": true, "skip_undo": true})
	var mode_cn: String = "荒野形态" if mode == "wild_shape" else "变形术"
	token_transformed.emit(instance_id, (_transformed_tokens[instance_id] as Dictionary).duplicate(true))
	combat_log_emitted.emit("[color=#58D68D][%s] %s 变身为 [b]%s[/b]（AC %d | 移速 %dft | 临时生命 +%d）[/color]" % [
		mode_cn, base_name, form_name, form_ac, form_spd, form_thp,
	])
	return true


func _handle_revert_transform(action: Dictionary) -> bool:
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var reason: String = str(action.get("reason", "主动解除")).strip_edges()
	if not _transformed_tokens.has(instance_id):
		return false
	var snap: Dictionary = _transformed_tokens[instance_id] as Dictionary
	_transformed_tokens.erase(instance_id)

	var tok: Node = _bound_battle_map.call("get_token", instance_id) as Node if (_bound_battle_map != null and _bound_battle_map.has_method("get_token")) else null
	if tok != null:
		tok.set("token_name", str(snap.get("orig_name", instance_id)))
		tok.set("ac", int(snap.get("orig_ac", 10)))
		tok.set("base_speed_ft", int(snap.get("orig_speed_ft", 30)))
		tok.set("remaining_speed_ft", int(snap.get("orig_speed_ft", 30)))
		tok.set("size_tiles", maxi(1, int(snap.get("orig_size_tiles", 1))))
		tok.set("character_data", (snap.get("orig_character_data", {}) as Dictionary).duplicate(true))
		if tok.has_method("queue_redraw"):
			tok.call("queue_redraw")
	# Clear leftover transform temp HP on revert
	dispatch({"type": "SET_TEMP_HP", "instance_id": instance_id, "amount": 0, "force": true, "skip_undo": true})
	token_reverted.emit(instance_id)
	combat_log_emitted.emit("[color=#F5B041][解除变形] %s 恢复原形态（%s）[/color]" % [
		str(snap.get("orig_name", instance_id)), reason,
	])
	return true


func export_state() -> Dictionary:
	return {
		"token_hp_states": _token_hp_states.duplicate(true),
		"token_condition_states": _token_condition_states.duplicate(true),
		"door_states": _door_states.duplicate(true),
		"combat_state": _combat_state.duplicate(true),
		"readied_actions": _readied_actions.duplicate(true),
		"grappled_pairs": _grappled_pairs.duplicate(true),
		"grappled_by_target": _grappled_by_target.duplicate(true),
		"mount_riders": _mount_riders.duplicate(true),
		"rider_mounts": _rider_mounts.duplicate(true),
		"boss_traits": _boss_traits.duplicate(true),
	}


func import_state(state: Dictionary) -> void:
	_token_hp_states = (state.get("token_hp_states", {}) as Dictionary).duplicate(true)
	_token_condition_states = (state.get("token_condition_states", {}) as Dictionary).duplicate(true)
	_door_states = (state.get("door_states", {}) as Dictionary).duplicate(true)
	_combat_state = (state.get("combat_state", {
		"active": false,
		"round": 0,
		"current_index": 0,
		"initiative_order": [],
	}) as Dictionary).duplicate(true)
	_readied_actions = (state.get("readied_actions", {}) as Dictionary).duplicate(true)
	_grappled_pairs = (state.get("grappled_pairs", {}) as Dictionary).duplicate(true)
	_grappled_by_target = (state.get("grappled_by_target", {}) as Dictionary).duplicate(true)
	_mount_riders = (state.get("mount_riders", {}) as Dictionary).duplicate(true)
	_rider_mounts = (state.get("rider_mounts", {}) as Dictionary).duplicate(true)
	_boss_traits = (state.get("boss_traits", {}) as Dictionary).duplicate(true)
	if not _combat_state.has("initiative_order"):
		_combat_state["initiative_order"] = []

	_last_instant_death.clear()
	for id_var: Variant in _token_hp_states.keys():
		var instance_id: String = str(id_var)
		_last_instant_death[instance_id] = false
		var hp_state: Dictionary = _token_hp_states[id_var] as Dictionary
		token_hp_changed.emit(
			instance_id,
			int(hp_state.get("hp", 0)),
			maxi(1, int(hp_state.get("max_hp", 1)))
		)
		token_temp_hp_changed.emit(instance_id, maxi(0, int(hp_state.get("temp_hp", 0))))

	for id_var: Variant in _token_condition_states.keys():
		var instance_id: String = str(id_var)
		var cstate: Dictionary = _token_condition_states[id_var] as Dictionary
		token_conditions_changed.emit(
			instance_id,
			(cstate.get("conditions", []) as Array).duplicate(),
			clampi(int(cstate.get("exhaustion_level", 0)), 0, 6)
		)

	for door_id_var: Variant in _door_states.keys():
		var prop_id: String = str(door_id_var)
		door_toggled.emit(prop_id, bool(_door_states[door_id_var]))

	turn_advanced.emit(_combat_state.duplicate(true))


func _handle_set_temp_hp(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or typeof(action.get("amount")) != TYPE_INT:
		return false
	var instance_id: String = str(action["instance_id"])
	var amount: int = maxi(0, int(action["amount"]))
	var force_set: bool = bool(action.get("force", false))
	var state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	var max_hp: int = maxi(1, int(state.get("max_hp", int(action.get("max_hp", 10)))))
	var hp: int = clampi(int(state.get("hp", int(action.get("current_hp", max_hp)))), 0, max_hp)
	var current_temp_hp: int = maxi(0, int(state.get("temp_hp", 0)))
	var next_temp_hp: int = amount if force_set else maxi(current_temp_hp, amount)
	_token_hp_states[instance_id] = {
		"hp": hp,
		"max_hp": max_hp,
		"temp_hp": next_temp_hp,
	}
	token_temp_hp_changed.emit(instance_id, next_temp_hp)
	return true


func _handle_change_hp(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or typeof(action.get("delta")) != TYPE_INT:
		return false
	var instance_id: String = str(action["instance_id"])
	var delta: int = int(action["delta"])
	var state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	var max_hp: int = maxi(1, int(action.get("max_hp", state.get("max_hp", 10))))
	var current_hp: int = clampi(int(action.get("current_hp", state.get("hp", max_hp))), 0, max_hp)
	var current_temp_hp: int = maxi(0, int(state.get("temp_hp", 0)))
	var new_hp: int = current_hp
	var new_temp_hp: int = current_temp_hp
	var instant_death: bool = false

	if delta < 0:
		var incoming_damage: int = -delta
		var absorbed: int = mini(new_temp_hp, incoming_damage)
		new_temp_hp -= absorbed
		incoming_damage -= absorbed
		if incoming_damage > 0:
			var post_hp: int = current_hp - incoming_damage
			if post_hp <= 0:
				var overflow: int = -post_hp
				new_hp = 0
				instant_death = overflow >= max_hp
			else:
				new_hp = post_hp
	elif delta > 0:
		new_hp = clampi(current_hp + delta, 0, max_hp)

	_token_hp_states[instance_id] = {
		"hp": new_hp,
		"max_hp": max_hp,
		"temp_hp": new_temp_hp,
	}
	_last_instant_death[instance_id] = instant_death
	if new_temp_hp != current_temp_hp:
		token_temp_hp_changed.emit(instance_id, new_temp_hp)
	token_hp_changed.emit(instance_id, new_hp, max_hp)

	if instant_death:
		add_condition(instance_id, "dead")
		combat_log_emitted.emit("[color=#C0392B][b]%s[/b] 遭受过量伤害，当场死亡！[/color]" % instance_id)

	# Auto-dismiss fallen summons at 0 HP
	if delta < 0 and new_hp <= 0 and _active_summons.has(instance_id):
		var sinfo: Dictionary = _active_summons[instance_id] as Dictionary
		if not bool(sinfo.get("invulnerable", false)):
			_handle_dismiss_summon({"summon_id": instance_id, "reason": "生命归零"})

	# Auto-revert 2024 5r Polymorph (when Temp HP hits 0) & Wild Shape (when HP hits 0)
	if delta < 0 and _transformed_tokens.has(instance_id):
		var tf_info: Dictionary = _transformed_tokens[instance_id] as Dictionary
		var tf_mode: String = str(tf_info.get("mode", ""))
		if tf_mode == "polymorph" and new_temp_hp <= 0:
			_handle_revert_transform({"instance_id": instance_id, "reason": "变形临时生命归零"})
		elif tf_mode == "wild_shape" and new_hp <= 0:
			_handle_revert_transform({"instance_id": instance_id, "reason": "陷入昏迷"})

	if delta < 0 and _boss_traits.has(instance_id):
		var boss_traits: Dictionary = _boss_traits[instance_id] as Dictionary
		var regen: Dictionary = boss_traits.get("regeneration", {}) as Dictionary
		var damage_type: String = str(action.get("damage_type", "")).strip_edges().to_lower()
		if bool(BOSS_MECHANICS_SCRIPT.call("should_suppress_regeneration", regen, damage_type)):
			regen["suppressed"] = true
			boss_traits["regeneration"] = regen
			_boss_traits[instance_id] = boss_traits

	if delta < 0 and bool(action.get("check_concentration", false)):
		var cpr: Node = get_node_or_null("/root/CombatWorkflowCPR")
		if cpr != null:
			var target_data: Dictionary = _build_actor_snapshot_for_cpr(instance_id)
			if action.has("target_data") and typeof(action["target_data"]) == TYPE_DICTIONARY:
				var incoming_target: Dictionary = action["target_data"] as Dictionary
				for key_var: Variant in incoming_target.keys():
					target_data[str(key_var)] = incoming_target[key_var]
			var concentration_context: Dictionary = (action.get("concentration_context", {}) as Dictionary).duplicate(true)
			cpr.call("resolve_concentration_check", target_data, -delta, concentration_context)
	return true


func _validate_map_los_and_range(attacker_id: String, target_id: String, max_range_ft: int, action_label: String) -> bool:
	if _bound_battle_map == null or attacker_id.is_empty() or target_id.is_empty() or attacker_id == target_id:
		return true
	if not _bound_battle_map.has_method("has_token_line_of_sight") or not _bound_battle_map.has_method("get_token_distance_ft"):
		return true
	var toks: Variant = _bound_battle_map.get("tokens_by_id")
	if typeof(toks) != TYPE_DICTIONARY:
		return true
	var tdict: Dictionary = toks as Dictionary
	if not tdict.has(attacker_id) or not tdict.has(target_id):
		return true
	if not bool(_bound_battle_map.call("has_token_line_of_sight", attacker_id, target_id)):
		combat_log_emitted.emit("[color=#E74C3C][阻挡] %s 失败：视线被墙体或关闭的门阻挡！[/color]" % action_label)
		return false
	if max_range_ft > 0:
		var dist_ft: int = int(_bound_battle_map.call("get_token_distance_ft", attacker_id, target_id))
		if dist_ft > max_range_ft:
			combat_log_emitted.emit("[color=#E74C3C][超出射程] %s 失败：距离 %dft 超过有效范围 %dft！[/color]" % [action_label, dist_ft, max_range_ft])
			return false
	return true


func _handle_execute_cpr_workflow(action: Dictionary) -> bool:
	var cpr: Node = get_node_or_null("/root/CombatWorkflowCPR")
	if cpr == null:
		return false
	var request: Dictionary = (action.get("request", {}) as Dictionary).duplicate(true)
	if request.is_empty():
		request = {
			"attacker": (action.get("attacker", {}) as Dictionary).duplicate(true),
			"target": (action.get("target", {}) as Dictionary).duplicate(true),
			"attack": (action.get("attack", {}) as Dictionary).duplicate(true),
			"context": (action.get("context", {}) as Dictionary).duplicate(true),
		}
	var cpr_atk: Dictionary = request.get("attacker", {}) as Dictionary
	var cpr_tgt: Dictionary = request.get("target", {}) as Dictionary
	var cpr_wpn: Dictionary = request.get("attack", {}) as Dictionary
	var cpr_atk_id: String = str(cpr_atk.get("instance_id", "")).strip_edges()
	var cpr_tgt_id: String = str(cpr_tgt.get("instance_id", "")).strip_edges()
	var cpr_range: int = maxi(int(cpr_wpn.get("range_ft", 5)), int(cpr_wpn.get("long_range_ft", 0)))
	if not _validate_map_los_and_range(cpr_atk_id, cpr_tgt_id, cpr_range, str(cpr_wpn.get("label", "攻击"))):
		return false
	var card: Dictionary = cpr.call("execute_attack_workflow", request) as Dictionary
	if card.is_empty():
		return false
	attack_resolved.emit((card.get("attack_result", {}) as Dictionary).duplicate(true))
	return bool(card.get("ok", false))


func _handle_resolve_attack(action: Dictionary) -> bool:
	var attacker_data: Dictionary = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var weapon_action: Dictionary = (action.get("weapon_action", {}) as Dictionary).duplicate(true)
	var options: Dictionary = (action.get("options", {}) as Dictionary).duplicate(true)
	var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
	var attacker_id: String = str(action.get("attacker_id", ""))
	var target_id: String = str(action.get("target_id", ""))
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return false
	var max_rng: int = maxi(int(weapon_action.get("range_ft", 5)), int(weapon_action.get("long_range_ft", 0)))
	if not _validate_map_los_and_range(attacker_id, target_id, max_rng, str(weapon_action.get("label", "攻击"))):
		return false

	options["attacker_id"] = attacker_id
	options["target_id"] = target_id
	if _bound_battle_map != null and _bound_battle_map.has_method("compute_auto_cover") and not attacker_id.is_empty() and not target_id.is_empty():
		var auto_cover: String = str(_bound_battle_map.call("compute_auto_cover", attacker_id, target_id)).strip_edges().to_lower()
		if auto_cover == "none" or auto_cover == "half" or auto_cover == "three_quarters" or auto_cover == "total":
			options["cover"] = auto_cover
	var res: Dictionary = rules.call("resolve_attack", attacker_data, target_data, weapon_action, options) as Dictionary
	res["attacker_id"] = attacker_id
	res["target_id"] = target_id

	var reaction_manager: Node = get_node_or_null("/root/ReactionManager")
	var enable_reactions: bool = bool(context.get("enable_reactions", false))
	if enable_reactions and reaction_manager != null:
		var hit_reaction: Dictionary = reaction_manager.call(
			"evaluate_attack_hit_reactions",
			res,
			attacker_data,
			target_data,
			context
		) as Dictionary
		if hit_reaction.has("attack_result") and typeof(hit_reaction["attack_result"]) == TYPE_DICTIONARY:
			res = (hit_reaction["attack_result"] as Dictionary).duplicate(true)
		_emit_reaction_resolution_log(hit_reaction)

	if enable_reactions and reaction_manager != null and bool(res.get("hit", false)) and int(res.get("final_damage", 0)) > 0:
		var allies_raw: Array = []
		if action.has("allies_data") and typeof(action["allies_data"]) == TYPE_ARRAY:
			allies_raw = action["allies_data"] as Array
		elif action.has("allies") and typeof(action["allies"]) == TYPE_ARRAY:
			allies_raw = action["allies"] as Array
		var allies_typed: Array[Dictionary] = _to_dict_array(allies_raw)
		var dmg_reaction: Dictionary = reaction_manager.call(
			"evaluate_damage_reactions",
			{
				"damage": int(res.get("final_damage", 0)),
				"damage_type": str(res.get("damage_type", "")),
				"attack_result": res.duplicate(true),
			},
			attacker_data,
			target_data,
			allies_typed,
			context
		) as Dictionary
		_emit_reaction_resolution_log(dmg_reaction)
		if dmg_reaction.has("damage_after_reaction"):
			var dmg_after: int = maxi(0, int(dmg_reaction.get("damage_after_reaction", 0)))
			res["final_damage"] = dmg_after
			res["total_damage"] = dmg_after
		var retaliation: Dictionary = dmg_reaction.get("retaliation_damage", {}) as Dictionary
		if not retaliation.is_empty():
			res["retaliation_damage"] = retaliation.duplicate(true)
			var retaliation_damage: int = maxi(0, int(retaliation.get("final_damage", retaliation.get("damage", 0))))
			if retaliation_damage > 0 and not attacker_id.is_empty():
				dispatch({
					"type": "CHANGE_HP",
					"instance_id": attacker_id,
					"delta": -retaliation_damage,
				})

	var final_dmg: int = int(res.get("final_damage", 0))
	if final_dmg > 0 and not target_id.is_empty():
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": target_id,
			"delta": -final_dmg,
		})

	_apply_mastery_followups(res, action)
	if not attacker_id.is_empty():
		dispatch({
			"type": "USE_TURN_RESOURCE",
			"instance_id": attacker_id,
			"resource": "attack",
		})
		if bool(res.get("nick_granted", false)):
			dispatch({
				"type": "USE_TURN_RESOURCE",
				"instance_id": attacker_id,
				"resource": "nick",
			})

	attack_resolved.emit(res)
	var summary: String = str(res.get("summary_bbcode", ""))
	var reversed_by_reaction: String = str(res.get("reversed_by_reaction", "")).strip_edges()
	if not reversed_by_reaction.is_empty():
		summary += " | [color=#AF7AC5]反应逆转命中: %s[/color]" % reversed_by_reaction
	if not summary.is_empty():
		combat_log_emitted.emit(summary)
	return true


func _handle_resolve_cunning_strike(action: Dictionary) -> bool:
	if typeof(action.get("attacker_data")) != TYPE_DICTIONARY \
			or typeof(action.get("target_data")) != TYPE_DICTIONARY \
			or typeof(action.get("base_sneak_dice")) != TYPE_INT \
			or typeof(action.get("chosen_effects")) != TYPE_ARRAY:
		return false
	var attacker_data: Dictionary = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var base_sneak_dice: int = maxi(0, int(action.get("base_sneak_dice", 0)))
	var chosen_effects: Array = (action.get("chosen_effects", []) as Array).duplicate(true)
	var rules: Node = get_node_or_null("/root/Rules5r")
	var result: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"resolve_cunning_strike",
		attacker_data,
		target_data,
		base_sneak_dice,
		chosen_effects,
		rules
	) as Dictionary
	if not bool(result.get("ok", false)):
		return false
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	var applied_conditions: Array = result.get("applied_conditions", []) as Array
	if not target_id.is_empty():
		for cond_var: Variant in applied_conditions:
			var cond: String = str(cond_var).strip_edges().to_lower()
			if not cond.is_empty():
				add_condition(target_id, cond)
	var effect_labels: PackedStringArray = PackedStringArray()
	for eff_var: Variant in (result.get("effects_used", []) as Array):
		effect_labels.append(str(eff_var))
	var cond_labels: PackedStringArray = PackedStringArray()
	for cond_var: Variant in applied_conditions:
		cond_labels.append(str(cond_var))
	var summary: String = "[color=#5DADE2][诡诈打击] %s 对 %s 触发 [%s]，潜袭骰消耗 %d / 剩余 %d，DC %d，附加状态：%s[/color]" % [
		str(attacker_data.get("name", "攻击者")),
		str(target_data.get("name", "目标")),
		", ".join(effect_labels) if not effect_labels.is_empty() else "无",
		int(result.get("cost_dice", 0)),
		int(result.get("remaining_sneak_dice", 0)),
		int(result.get("save_dc", 0)),
		", ".join(cond_labels) if not cond_labels.is_empty() else "无",
	]
	if bool(result.get("withdraw_granted", false)):
		summary += " [color=#58D68D](撤离生效)[/color]"
	combat_log_emitted.emit(summary)
	attack_resolved.emit({
		"type": "cunning_strike",
		"attacker_id": str(action.get("attacker_id", attacker_data.get("instance_id", ""))).strip_edges(),
		"target_id": target_id,
		"result": result.duplicate(true),
	})
	return true


func _handle_resolve_brutal_strike(action: Dictionary) -> bool:
	if typeof(action.get("attacker_data")) != TYPE_DICTIONARY or typeof(action.get("target_data")) != TYPE_DICTIONARY:
		return false
	var attacker_data: Dictionary = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var attacker_grid: Vector2i = _extract_grid_for_class_action(action.get("attacker_grid", null), attacker_data)
	var target_grid: Vector2i = _extract_grid_for_class_action(action.get("target_grid", null), target_data)
	var option_id: String = str(action.get("option_id", "forceful_blow")).strip_edges().to_lower()
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var rules: Node = get_node_or_null("/root/Rules5r")
	var result: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"resolve_brutal_strike",
		attacker_data,
		target_data,
		option_id,
		attacker_grid,
		target_grid,
		dice,
		rules
	) as Dictionary
	if not bool(result.get("ok", false)):
		return false
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	var extra_damage: int = maxi(0, int(result.get("extra_damage", 0)))
	if extra_damage > 0 and not target_id.is_empty():
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": target_id,
			"delta": -extra_damage,
		})
	if bool(result.get("has_push", false)) and result.get("pushed_to") is Vector2i and not target_id.is_empty():
		dispatch({
			"type": "MOVE_TOKEN",
			"instance_id": target_id,
			"to_grid": result.get("pushed_to", target_grid) as Vector2i,
		})
	var apply_eff: Dictionary = (result.get("apply_effect", {}) as Dictionary).duplicate(true)
	if not apply_eff.is_empty() and not target_id.is_empty():
		var effect_manager: Node = get_node_or_null("/root/EffectManager")
		if effect_manager != null and effect_manager.has_method("add_effect"):
			effect_manager.call("add_effect", target_id, apply_eff)
	var summary: String = "[color=#E67E22][残暴打击] %s 对 %s 造成额外 [b]%d[/b] 点伤害（%s）[/color]" % [
		str(attacker_data.get("name", "野蛮人")),
		str(target_data.get("name", "目标")),
		extra_damage,
		str(result.get("extra_formula", "1d10")),
	]
	if bool(result.get("has_push", false)):
		summary += " [color=#5DADE2](推离至 %s)[/color]" % str(result.get("pushed_to", target_grid))
	if not apply_eff.is_empty():
		summary += " [color=#AF7AC5](附加断筋减速)[/color]"
	combat_log_emitted.emit(summary)
	attack_resolved.emit({
		"type": "brutal_strike",
		"attacker_id": str(action.get("attacker_id", attacker_data.get("instance_id", ""))).strip_edges(),
		"target_id": target_id,
		"result": result.duplicate(true),
	})
	return true


func _handle_stunning_strike(action: Dictionary) -> bool:
	if typeof(action.get("target_data")) != TYPE_DICTIONARY:
		return false
	var monk_data: Dictionary = {}
	if action.has("monk_data") and typeof(action["monk_data"]) == TYPE_DICTIONARY:
		monk_data = (action.get("monk_data", {}) as Dictionary).duplicate(true)
	elif action.has("attacker_data") and typeof(action["attacker_data"]) == TYPE_DICTIONARY:
		monk_data = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	if monk_data.is_empty():
		return false
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var rules: Node = get_node_or_null("/root/Rules5r")
	var result: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"resolve_stunning_strike",
		monk_data,
		target_data,
		rules
	) as Dictionary
	if not bool(result.get("ok", false)):
		return false
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	var apply_cond: String = str(result.get("apply_condition", "")).strip_edges().to_lower()
	if not apply_cond.is_empty() and not target_id.is_empty():
		add_condition(target_id, apply_cond)
	var apply_eff: Dictionary = (result.get("apply_effect", {}) as Dictionary).duplicate(true)
	if not apply_eff.is_empty() and not target_id.is_empty():
		var effect_manager: Node = get_node_or_null("/root/EffectManager")
		if effect_manager != null and effect_manager.has_method("add_effect"):
			effect_manager.call("add_effect", target_id, apply_eff)
	var summary: String = "[color=#F5B041][震慑打击] %s 触发震慑，DC %d -> %s（专注点剩余 %d）[/color]" % [
		str(monk_data.get("name", "武僧")),
		int(result.get("dc", 0)),
		"豁免失败，目标震慑" if not bool(result.get("saved", false)) else "豁免成功，触发余劲减速",
		int(result.get("focus_remaining", 0)),
	]
	combat_log_emitted.emit(summary)
	attack_resolved.emit({
		"type": "stunning_strike",
		"attacker_id": str(action.get("attacker_id", monk_data.get("instance_id", ""))).strip_edges(),
		"target_id": target_id,
		"result": result.duplicate(true),
	})
	return true


func _handle_flurry_of_blows(action: Dictionary) -> bool:
	if typeof(action.get("target_data")) != TYPE_DICTIONARY:
		return false
	var monk_data: Dictionary = {}
	if action.has("monk_data") and typeof(action["monk_data"]) == TYPE_DICTIONARY:
		monk_data = (action.get("monk_data", {}) as Dictionary).duplicate(true)
	elif action.has("attacker_data") and typeof(action["attacker_data"]) == TYPE_DICTIONARY:
		monk_data = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	if monk_data.is_empty():
		return false
	var focus_cur: int = int(monk_data.get("focus_points_current", monk_data.get("focus_points", 0)))
	if focus_cur < 1:
		return false
	monk_data["focus_points_current"] = focus_cur - 1
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return false
	var attacker_id: String = str(action.get("attacker_id", monk_data.get("instance_id", ""))).strip_edges()
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
	context["attacker_id"] = attacker_id
	context["target_id"] = target_id
	var strikes: Array[Dictionary] = []
	var total_damage: int = 0
	for _i: int in range(2):
		var strike: Dictionary = rules.call("resolve_unarmed_strike", monk_data, target_data, "damage", context) as Dictionary
		strikes.append(strike.duplicate(true))
		var dmg: int = maxi(0, int(strike.get("final_damage", 0)))
		total_damage += dmg
		if dmg > 0 and not target_id.is_empty():
			dispatch({
				"type": "CHANGE_HP",
				"instance_id": target_id,
				"delta": -dmg,
			})
	if not attacker_id.is_empty():
		dispatch({
			"type": "USE_TURN_RESOURCE",
			"instance_id": attacker_id,
			"resource": "bonus_action",
		})
	var out: Dictionary = {
		"type": "flurry_of_blows",
		"attacker_id": attacker_id,
		"target_id": target_id,
		"focus_remaining": focus_cur - 1,
		"strikes": strikes,
		"final_damage": total_damage,
		"hit": total_damage > 0,
	}
	attack_resolved.emit(out)
	combat_log_emitted.emit("[color=#58D68D][连环拳] %s 对 %s 进行两次徒手打击，总伤害 [b]%d[/b]（专注点剩余 %d）[/color]" % [
		str(monk_data.get("name", "武僧")),
		str(target_data.get("name", "目标")),
		total_damage,
		focus_cur - 1,
	])
	return true


func _handle_offhand_attack(action: Dictionary) -> bool:
	if typeof(action.get("attacker_data")) != TYPE_DICTIONARY \
			or typeof(action.get("target_data")) != TYPE_DICTIONARY \
			or typeof(action.get("offhand_weapon")) != TYPE_DICTIONARY:
		return false
	var attacker_data: Dictionary = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	var offhand_weapon: Dictionary = (action.get("offhand_weapon", {}) as Dictionary).duplicate(true)
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return false
	var attacker_id: String = str(action.get("attacker_id", attacker_data.get("instance_id", ""))).strip_edges()
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	var weapon_action: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"build_offhand_weapon_action",
		attacker_data,
		offhand_weapon
	) as Dictionary
	var max_rng: int = maxi(int(weapon_action.get("range_ft", 5)), int(weapon_action.get("long_range_ft", 0)))
	if not _validate_map_los_and_range(attacker_id, target_id, max_rng, str(weapon_action.get("label", "副手攻击"))):
		return false
	var options: Dictionary = (action.get("options", {}) as Dictionary).duplicate(true)
	options["attacker_id"] = attacker_id
	options["target_id"] = target_id
	var res: Dictionary = rules.call("resolve_attack", attacker_data, target_data, weapon_action, options) as Dictionary
	res["attacker_id"] = attacker_id
	res["target_id"] = target_id
	var final_dmg: int = int(res.get("final_damage", 0))
	if final_dmg > 0 and not target_id.is_empty():
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": target_id,
			"delta": -final_dmg,
		})
	_apply_mastery_followups(res, {
		"target_id": target_id,
	})
	var consumes_bonus: bool = bool(weapon_action.get("consumes_bonus_action", true))
	if consumes_bonus and not attacker_id.is_empty():
		dispatch({
			"type": "USE_TURN_RESOURCE",
			"instance_id": attacker_id,
			"resource": "bonus_action",
		})
	elif not attacker_id.is_empty():
		dispatch({
			"type": "USE_TURN_RESOURCE",
			"instance_id": attacker_id,
			"resource": "nick",
		})
	attack_resolved.emit(res)
	var summary: String = str(res.get("summary_bbcode", ""))
	if summary.is_empty():
		summary = "[color=#5DADE2][副手攻击] %s -> %s，伤害 [b]%d[/b][/color]" % [
			str(attacker_data.get("name", "攻击者")),
			str(target_data.get("name", "目标")),
			final_dmg,
		]
	if not consumes_bonus:
		summary += " [color=#58D68D](Nick：不消耗附赠动作)[/color]"
	combat_log_emitted.emit(summary)
	return true


func _handle_resolve_divine_smite(action: Dictionary) -> bool:
	if typeof(action.get("target_data")) != TYPE_DICTIONARY:
		return false
	var attacker_data: Dictionary = {}
	if action.has("attacker_data") and typeof(action["attacker_data"]) == TYPE_DICTIONARY:
		attacker_data = (action.get("attacker_data", {}) as Dictionary).duplicate(true)
	var target_data: Dictionary = (action.get("target_data", {}) as Dictionary).duplicate(true)
	if attacker_data.is_empty():
		attacker_data = {
			"name": str(action.get("attacker_name", "圣武士")),
			"instance_id": str(action.get("attacker_id", "")),
		}
	var slot_level: int = maxi(1, int(action.get("slot_level", 1)))
	var formula: String = str(CLASS_MECHANICS_SCRIPT.call("compute_divine_smite_formula", slot_level, target_data))
	if formula.is_empty():
		return false
	var rules: Node = get_node_or_null("/root/Rules5r")
	if bool(action.get("is_crit", false)) and rules != null and rules.has_method("double_dice_formula"):
		formula = str(rules.call("double_dice_formula", formula))
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var roll: Dictionary = dice.call("roll", formula, "normal", str(attacker_data.get("name", "圣武士")), "至圣斩") as Dictionary if dice != null else {"total": 0}
	var raw_damage: int = maxi(0, int(roll.get("total", 0)))
	var final_damage: int = raw_damage
	if rules != null:
		var mod_res: Dictionary = rules.call(
			"apply_damage_modifiers",
			raw_damage,
			"radiant",
			_extract_string_array(target_data.get("damage_resistances", [])),
			_extract_string_array(target_data.get("damage_immunities", [])),
			_extract_string_array(target_data.get("damage_vulnerabilities", [])),
			_extract_string_array(target_data.get("conditions", []))
		) as Dictionary
		final_damage = maxi(0, int(mod_res.get("final_damage", raw_damage)))
	var target_id: String = str(action.get("target_id", target_data.get("instance_id", ""))).strip_edges()
	if final_damage > 0 and not target_id.is_empty():
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": target_id,
			"delta": -final_damage,
		})
	var out: Dictionary = {
		"type": "divine_smite",
		"attacker_id": str(action.get("attacker_id", attacker_data.get("instance_id", ""))).strip_edges(),
		"target_id": target_id,
		"slot_level": slot_level,
		"formula": formula,
		"raw_damage": raw_damage,
		"final_damage": final_damage,
		"damage_type": "radiant",
	}
	attack_resolved.emit(out)
	combat_log_emitted.emit("[color=#F4D03F][至圣斩] %s 对 %s 造成 [b]%d[/b] 点光耀伤害（%s）[/color]" % [
		str(attacker_data.get("name", "圣武士")),
		str(target_data.get("name", "目标")),
		final_damage,
		formula,
	])
	return true


func _handle_bardic_inspiration_reversal(action: Dictionary) -> bool:
	if typeof(action.get("failed_total")) != TYPE_INT \
			or typeof(action.get("target_dc")) != TYPE_INT \
			or typeof(action.get("bard_level")) != TYPE_INT:
		return false
	var failed_total: int = int(action.get("failed_total", 0))
	var target_dc: int = int(action.get("target_dc", 10))
	var bard_level: int = maxi(1, int(action.get("bard_level", 1)))
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var result: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"resolve_bardic_inspiration_reversal",
		failed_total,
		target_dc,
		bard_level,
		dice
	) as Dictionary
	if not bool(result.get("ok", false)):
		return false
	attack_resolved.emit({
		"type": "bardic_inspiration_reversal",
		"result": result.duplicate(true),
	})
	var summary: String = "[color=#AF7AC5][诗人激励逆转] 追加 %s 得到 +%d，总计 %d vs DC %d -> %s[/color]" % [
		str(result.get("die", "1d6")),
		int(result.get("bonus", 0)),
		int(result.get("new_total", 0)),
		target_dc,
		"逆转成功" if bool(result.get("reversed_to_success", false)) else "仍然失败",
	]
	combat_log_emitted.emit(summary)
	return true


func _apply_metamagic_to_cast_spell(caster_dict: Dictionary, spell_payload: Variant, context: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"ok": true,
		"spell_payload": spell_payload,
		"context": context.duplicate(true),
	}
	var metamagic_id: String = str(context.get("metamagic", "")).strip_edges().to_lower()
	if metamagic_id.is_empty():
		return out
	if bool(context.get("_metamagic_applied", false)):
		return out
	var spell_dict: Dictionary = _resolve_spell_payload_for_metamagic(spell_payload)
	if spell_dict.is_empty():
		return {
			"ok": false,
			"reason": "spell_not_found",
			"metamagic": metamagic_id,
			"spell_id": "",
			"summary_bbcode": "[color=#E74C3C]超魔施放失败：无法解析法术数据。[/color]",
		}
	var mm_res: Dictionary = CLASS_MECHANICS_SCRIPT.call(
		"apply_metamagic",
		caster_dict,
		spell_dict.duplicate(true),
		metamagic_id,
		context.duplicate(true)
	) as Dictionary
	if not bool(mm_res.get("ok", false)):
		var fail_reason: String = str(mm_res.get("reason", "metamagic_failed"))
		return {
			"ok": false,
			"reason": fail_reason,
			"metamagic": metamagic_id,
			"spell_id": str(spell_dict.get("id", "")),
			"summary_bbcode": "[color=#E74C3C]超魔 %s 失败：%s[/color]" % [metamagic_id, fail_reason],
		}
	var mm_ctx: Dictionary = (mm_res.get("context", {}) as Dictionary).duplicate(true)
	mm_ctx["_metamagic_applied"] = true
	return {
		"ok": true,
		"spell_payload": (mm_res.get("spell", spell_dict) as Dictionary).duplicate(true),
		"context": mm_ctx,
		"metamagic": metamagic_id,
		"sorcery_points_remaining": int(mm_res.get("sorcery_points_remaining", caster_dict.get("sorcery_points_current", 0))),
	}


func _resolve_spell_payload_for_metamagic(spell_payload: Variant) -> Dictionary:
	if typeof(spell_payload) == TYPE_DICTIONARY:
		return (spell_payload as Dictionary).duplicate(true)
	if typeof(spell_payload) != TYPE_STRING:
		return {}
	var spell_id: String = str(spell_payload).strip_edges().to_lower()
	if spell_id.is_empty():
		return {}
	var compendium: Node = get_node_or_null("/root/Compendium5r")
	if compendium != null and compendium.has_method("get_spell"):
		var comp_spell: Dictionary = compendium.call("get_spell", spell_id) as Dictionary
		if not comp_spell.is_empty():
			return comp_spell
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules != null and rules.has_method("get_spell"):
		return rules.call("get_spell", spell_id) as Dictionary
	return {}


func _extract_grid_for_class_action(raw_grid: Variant, fallback_data: Dictionary) -> Vector2i:
	if raw_grid is Vector2i:
		return raw_grid as Vector2i
	if fallback_data.has("grid_pos") and fallback_data["grid_pos"] is Vector2i:
		return fallback_data["grid_pos"] as Vector2i
	if fallback_data.has("grid_x") and fallback_data.has("grid_y"):
		return Vector2i(int(fallback_data.get("grid_x", 0)), int(fallback_data.get("grid_y", 0)))
	return Vector2i.ZERO


func _apply_mastery_followups(res: Dictionary, action: Dictionary) -> void:
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	var mastery_effects: Array = res.get("mastery_effects", []) as Array
	if effect_manager != null:
		for item_var: Variant in mastery_effects:
			if typeof(item_var) != TYPE_DICTIONARY:
				continue
			var effect_payload: Dictionary = item_var as Dictionary
			var target_id: String = str(effect_payload.get("target_id", ""))
			if target_id.is_empty():
				continue
			var effect_dict: Dictionary = (effect_payload.get("effect", {}) as Dictionary).duplicate(true)
			effect_manager.call("add_effect", target_id, effect_dict)

	var mastery_condition: String = str(res.get("mastery_condition", "")).strip_edges().to_lower()
	var target_id_from_action: String = str(action.get("target_id", ""))
	if not mastery_condition.is_empty() and not target_id_from_action.is_empty():
		add_condition(target_id_from_action, mastery_condition)

	if res.has("pushed_to") and res["pushed_to"] is Vector2i and not target_id_from_action.is_empty():
		dispatch({
			"type": "MOVE_TOKEN",
			"instance_id": target_id_from_action,
			"to_grid": res["pushed_to"] as Vector2i,
		})

	var cleave_result: Dictionary = res.get("cleave_result", {}) as Dictionary
	if not cleave_result.is_empty():
		var cleave_target_id: String = str(cleave_result.get("target_id", ""))
		var cleave_damage: int = int(cleave_result.get("final_damage", 0))
		if cleave_damage > 0 and not cleave_target_id.is_empty():
			dispatch({
				"type": "CHANGE_HP",
				"instance_id": cleave_target_id,
				"delta": -cleave_damage,
			})


func _handle_resolve_unarmed_strike(action: Dictionary) -> bool:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return false
	var attacker_data: Dictionary = action.get("attacker_data", {}) as Dictionary
	var target_data: Dictionary = action.get("target_data", {}) as Dictionary
	var mode: String = str(action.get("mode", "damage")).strip_edges().to_lower()
	var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
	context["attacker_id"] = str(action.get("attacker_id", ""))
	context["target_id"] = str(action.get("target_id", ""))
	var res: Dictionary = rules.call("resolve_unarmed_strike", attacker_data, target_data, mode, context) as Dictionary
	res["attacker_id"] = str(action.get("attacker_id", ""))
	res["target_id"] = str(action.get("target_id", ""))

	var target_id: String = str(action.get("target_id", ""))
	var attacker_id: String = str(action.get("attacker_id", ""))
	var final_damage: int = int(res.get("final_damage", 0))
	if final_damage > 0 and not target_id.is_empty():
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": target_id,
			"delta": -final_damage,
		})
	if bool(res.get("condition_applied", false)):
		var cond: String = str(res.get("condition", "")).strip_edges().to_lower()
		if not cond.is_empty() and not target_id.is_empty():
			add_condition(target_id, cond)
			if cond == "grappled" and mode == "grapple" and not attacker_id.is_empty():
				_register_grapple_pair(attacker_id, target_id)
	if res.has("pushed_to") and res["pushed_to"] is Vector2i and not target_id.is_empty():
		dispatch({
			"type": "MOVE_TOKEN",
			"instance_id": target_id,
			"to_grid": res["pushed_to"] as Vector2i,
		})
	if not attacker_id.is_empty():
		dispatch({
			"type": "USE_TURN_RESOURCE",
			"instance_id": attacker_id,
			"resource": "attack",
		})

	attack_resolved.emit(res)
	var summary: String = str(res.get("summary_bbcode", ""))
	if not summary.is_empty():
		combat_log_emitted.emit(summary)
	return true


func _handle_resolve_hide(action: Dictionary) -> bool:
	var rules: Node = get_node_or_null("/root/Rules5r")
	if rules == null:
		return false
	var actor_data: Dictionary = action.get("actor_data", {}) as Dictionary
	var context: Dictionary = action.get("context", {}) as Dictionary
	var res: Dictionary = rules.call("resolve_hide", actor_data, context) as Dictionary
	var actor_id: String = str(action.get("instance_id", ""))
	if bool(res.get("success", false)) and not actor_id.is_empty():
		var apply_condition: String = str(res.get("apply_condition", "invisible")).strip_edges().to_lower()
		if not apply_condition.is_empty():
			add_condition(actor_id, apply_condition)
	var summary: String = str(res.get("summary_bbcode", ""))
	if not summary.is_empty():
		combat_log_emitted.emit(summary)
	return true


func _handle_resolve_help(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or not _has_string(action, "help_type"):
		return false
	var helper_id: String = str(action["instance_id"])
	var help_type: String = str(action["help_type"]).strip_edges().to_lower()
	var target_id: String = str(action.get("target_id", helper_id)).strip_edges()
	if target_id.is_empty():
		target_id = helper_id
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	if effect_manager == null:
		return false

	var effect: Dictionary = {
		"name": "Help",
		"source_id": helper_id,
		"target_id": target_id,
		"duration_type": "until_consumed",
		"owner_turn_id": target_id,
		"modifiers": {},
	}
	if help_type == "attack":
		var against_target_id: String = str(action.get("against_target_id", "")).strip_edges()
		var mods_atk: Dictionary = {
			"consume_on_attack": true,
		}
		if against_target_id.is_empty():
			mods_atk["next_attack_adv"] = true
		else:
			mods_atk["next_attack_adv_vs"] = against_target_id
		effect["modifiers"] = mods_atk
	elif help_type == "check":
		effect["modifiers"] = {
			"next_check_adv": true,
			"consume_on_check": true,
		}
	else:
		return false

	effect_manager.call("add_effect", target_id, effect)
	dispatch({
		"type": "USE_TURN_RESOURCE",
		"instance_id": helper_id,
		"resource": "action",
	})
	var help_summary: String = "[color=#58D68D][%s] 使用协助(Help) -> %s (%s)[/color]" % [
		helper_id,
		target_id,
		help_type,
	]
	combat_log_emitted.emit(help_summary)
	return true


func _handle_stand_up(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var cstate: Dictionary = _get_condition_state(instance_id)
	var actor: Dictionary = (action.get("actor", {}) as Dictionary).duplicate(true)
	if actor.is_empty():
		actor = {
			"instance_id": instance_id,
			"conditions": _as_string_array(cstate.get("conditions", []) as Array),
			"max_speed_ft": int(action.get("max_speed_ft", action.get("speed_ft", 30))),
			"speed_ft": int(action.get("speed_ft", action.get("max_speed_ft", 30))),
		}
	else:
		if not actor.has("conditions"):
			actor["conditions"] = _as_string_array(cstate.get("conditions", []) as Array)
		if not actor.has("max_speed_ft"):
			actor["max_speed_ft"] = int(action.get("max_speed_ft", actor.get("speed_ft", 30)))
	var turn_resources: Dictionary = (action.get("turn_resources", {}) as Dictionary).duplicate(true)
	if not turn_resources.has("movement_left_ft"):
		var fallback_mv: int = int(action.get("movement_left_ft", turn_resources.get("remaining_speed_ft", turn_resources.get("movement_remaining_ft", -1))))
		if fallback_mv < 0 and _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
			var tok_mv: Node = _bound_battle_map.call("get_token", instance_id) as Node
			if tok_mv != null and tok_mv.has_method("get_turn_resources_snapshot"):
				var snap_mv: Dictionary = tok_mv.call("get_turn_resources_snapshot") as Dictionary
				fallback_mv = int(snap_mv.get("movement_left_ft", 30))
		turn_resources["movement_left_ft"] = maxi(0, fallback_mv)

	var result: Dictionary = SPATIAL_RULES_SCRIPT.call("stand_up_from_prone", actor, turn_resources) as Dictionary
	if not bool(result.get("ok", false)):
		return false

	var next_conditions: Array[String] = _extract_string_array(result.get("conditions", []))
	var exhaustion_level: int = int(cstate.get("exhaustion_level", 0))
	_set_conditions(instance_id, next_conditions, exhaustion_level)
	turn_resources_changed.emit(instance_id, (result.get("turn_resources", {}) as Dictionary).duplicate(true))
	return true


func _handle_respond_reaction(action: Dictionary) -> bool:
	if not _has_string(action, "prompt_id") or typeof(action.get("trigger")) != TYPE_BOOL:
		return false
	var reaction_manager: Node = get_node_or_null("/root/ReactionManager")
	if reaction_manager == null:
		return false
	var prompt_id: String = str(action.get("prompt_id", ""))
	var trigger: bool = bool(action.get("trigger", false))
	var option_id: String = str(action.get("option_id", ""))
	var extra: Dictionary = (action.get("extra", {}) as Dictionary).duplicate(true)
	var response: Dictionary = reaction_manager.call(
		"respond_reaction",
		prompt_id,
		trigger,
		option_id,
		extra
	) as Dictionary
	if not bool(response.get("ok", false)):
		return false
	var resolution: Dictionary = response.get("resolution", {}) as Dictionary
	var picked_option: String = str(resolution.get("option_id", ""))
	var msg: String = ""
	if bool(resolution.get("trigger", false)):
		msg = "[color=#AF7AC5][反应] 玩家确认触发 %s[/color]" % picked_option
	else:
		msg = "[color=#95A5A6][反应] 玩家跳过反应[/color]"
	combat_log_emitted.emit(msg)
	return true


func _handle_trigger_opportunity_attacks(action: Dictionary) -> bool:
	var mover_payload: Dictionary = action.get("mover_data", action.get("mover", {})) as Dictionary
	var enemies_payload: Array = []
	if action.has("enemies_data") and typeof(action["enemies_data"]) == TYPE_ARRAY:
		enemies_payload = action["enemies_data"] as Array
	elif action.has("enemies") and typeof(action["enemies"]) == TYPE_ARRAY:
		enemies_payload = action["enemies"] as Array
	if typeof(mover_payload) != TYPE_DICTIONARY \
			or not (action.get("from_grid") is Vector2i) \
			or not (action.get("to_grid") is Vector2i) \
			or enemies_payload.is_empty():
		return false
	var reaction_manager: Node = get_node_or_null("/root/ReactionManager")
	if reaction_manager == null:
		return false
	var mover: Dictionary = mover_payload.duplicate(true)
	var from_grid: Vector2i = action.get("from_grid", Vector2i.ZERO) as Vector2i
	var to_grid: Vector2i = action.get("to_grid", Vector2i.ZERO) as Vector2i
	var enemies: Array = enemies_payload
	var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
	var oa_results: Array = reaction_manager.call(
		"evaluate_opportunity_attacks",
		mover,
		from_grid,
		to_grid,
		enemies,
		context
	) as Array
	var mover_id: String = str(mover.get("instance_id", ""))
	for res_var: Variant in oa_results:
		if typeof(res_var) != TYPE_DICTIONARY:
			continue
		var oa_res: Dictionary = res_var as Dictionary
		var dmg: int = maxi(0, int(oa_res.get("final_damage", 0)))
		if dmg > 0 and not mover_id.is_empty():
			dispatch({
				"type": "CHANGE_HP",
				"instance_id": mover_id,
				"delta": -dmg,
			})
		var summary: String = str(oa_res.get("summary_bbcode", ""))
		if not summary.is_empty():
			combat_log_emitted.emit(summary)
		if bool(oa_res.get("sentinel_stopped", false)):
			combat_log_emitted.emit("[color=#AF7AC5][反应] Sentinel 命中：%s 速度归零。[/color]" % mover_id)
	return true


func _handle_check_counterspell(action: Dictionary) -> bool:
	var caster_payload: Dictionary = action.get("caster_data", action.get("caster", {})) as Dictionary
	var enemies_payload: Array = []
	if action.has("enemies_data") and typeof(action["enemies_data"]) == TYPE_ARRAY:
		enemies_payload = action["enemies_data"] as Array
	elif action.has("enemies") and typeof(action["enemies"]) == TYPE_ARRAY:
		enemies_payload = action["enemies"] as Array
	if typeof(caster_payload) != TYPE_DICTIONARY \
			or typeof(action.get("spell")) != TYPE_DICTIONARY \
			or enemies_payload.is_empty():
		return false
	var reaction_manager: Node = get_node_or_null("/root/ReactionManager")
	if reaction_manager == null:
		return false
	var caster: Dictionary = caster_payload.duplicate(true)
	var spell: Dictionary = (action.get("spell", {}) as Dictionary).duplicate(true)
	var enemies: Array = enemies_payload
	var context: Dictionary = (action.get("context", {}) as Dictionary).duplicate(true)
	var res: Dictionary = reaction_manager.call(
		"evaluate_counterspell",
		caster,
		spell,
		enemies,
		context
	) as Dictionary
	var summary: String = str(res.get("summary_bbcode", ""))
	if not summary.is_empty():
		combat_log_emitted.emit(summary)
	return true


func _emit_reaction_resolution_log(reaction_result: Dictionary) -> void:
	var summary: String = str(reaction_result.get("summary_bbcode", ""))
	if not summary.is_empty():
		combat_log_emitted.emit(summary)


func _to_dict_array(values: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in values:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func _handle_move_token_action(instance_id: String, to_grid: Vector2i, action: Dictionary) -> bool:
	var has_from_grid: bool = false
	var from_grid: Vector2i = Vector2i.ZERO
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		var mover_tok: Node = _bound_battle_map.call("get_token", instance_id) as Node
		if mover_tok != null:
			from_grid = mover_tok.get("grid_pos") as Vector2i
			has_from_grid = true
	token_moved.emit(instance_id, to_grid)

	if bool(action.get("drag_grappled", false)) and _grappled_pairs.has(instance_id):
		var grappled_id: String = str(_grappled_pairs.get(instance_id, "")).strip_edges()
		if not grappled_id.is_empty():
			var dragged_grid: Vector2i = to_grid
			if has_from_grid and _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
				var dragged_tok: Node = _bound_battle_map.call("get_token", grappled_id) as Node
				if dragged_tok != null:
					var delta: Vector2i = to_grid - from_grid
					dragged_grid = (dragged_tok.get("grid_pos") as Vector2i) + delta
			token_moved.emit(grappled_id, dragged_grid)

	if _mount_riders.has(instance_id):
		var rider_id: String = str(_mount_riders.get(instance_id, "")).strip_edges()
		if not rider_id.is_empty():
			token_moved.emit(rider_id, to_grid)
	return true


func _handle_ready_action(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or not _has_string(action, "trigger") or typeof(action.get("payload")) != TYPE_DICTIONARY:
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var trigger: String = str(action.get("trigger", "")).strip_edges().to_lower()
	var payload: Dictionary = (action.get("payload", {}) as Dictionary).duplicate(true)
	if instance_id.is_empty() or trigger.is_empty() or payload.is_empty():
		return false
	_readied_actions[instance_id] = {
		"trigger": trigger,
		"payload": payload.duplicate(true),
	}
	_set_turn_resource_flag(instance_id, "action", false)
	combat_log_emitted.emit("[color=#5DADE2][预备动作] %s 已准备触发器：%s[/color]" % [instance_id, trigger])
	return true


func _handle_trigger_ready_action(action: Dictionary) -> bool:
	if not _has_string(action, "trigger"):
		return false
	var trigger: String = str(action.get("trigger", "")).strip_edges().to_lower()
	if trigger.is_empty():
		return false
	var candidate_ids: Array[String] = []
	if _has_string(action, "instance_id"):
		candidate_ids.append(str(action.get("instance_id", "")).strip_edges())
	else:
		for actor_id_var: Variant in _readied_actions.keys():
			candidate_ids.append(str(actor_id_var))

	var fired: bool = false
	for actor_id: String in candidate_ids:
		if not _readied_actions.has(actor_id):
			continue
		var ready_info: Dictionary = _readied_actions.get(actor_id, {}) as Dictionary
		var ready_trigger: String = str(ready_info.get("trigger", "")).strip_edges().to_lower()
		if ready_trigger != trigger:
			continue
		if not _consume_reaction_resource(actor_id):
			combat_log_emitted.emit("[color=#95A5A6][预备动作] %s 反应不可用，无法触发。[/color]" % actor_id)
			continue
		var payload: Dictionary = (ready_info.get("payload", {}) as Dictionary).duplicate(true)
		_readied_actions.erase(actor_id)
		if not payload.has("type") or typeof(payload.get("type")) != TYPE_STRING:
			combat_log_emitted.emit("[color=#E74C3C][预备动作] %s 的预备动作载荷无效。[/color]" % actor_id)
			continue
		payload["skip_undo"] = true
		var ok: bool = dispatch(payload)
		fired = fired or ok
		combat_log_emitted.emit("[color=#AF7AC5][预备动作触发] %s -> %s (%s)[/color]" % [
			actor_id,
			str(payload.get("type", "")),
			"成功" if ok else "失败",
		])
	return fired


func _handle_dodge_action(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	if instance_id.is_empty():
		return false
	var effect_manager: Node = get_node_or_null("/root/EffectManager")
	if effect_manager == null:
		return false
	effect_manager.call("add_effect", instance_id, {
		"name": "Dodge",
		"source_id": instance_id,
		"target_id": instance_id,
		"duration_type": "until_start_of_next_turn",
		"owner_turn_id": instance_id,
		"modifiers": {
			"incoming_attack_disadv": true,
			"dex_save_adv": true,
			"stack_key": "dodge_%s" % instance_id,
		},
	})
	_set_turn_resource_flag(instance_id, "action", false)
	_set_turn_resource_flag(instance_id, "dodged", true)
	combat_log_emitted.emit("[color=#F5B041][闪避] %s 进入 Dodge 状态。[/color]" % instance_id)
	return true


func _handle_escape_grapple(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var grapple_dc: int = maxi(1, int(action.get("grapple_dc", 10)))
	var actor_data: Dictionary = (action.get("actor_data", {}) as Dictionary).duplicate(true)
	if actor_data.is_empty() and _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		var tok: Node = _bound_battle_map.call("get_token", instance_id) as Node
		if tok != null and tok.has_method("to_token_data"):
			actor_data = tok.call("to_token_data") as Dictionary
	if actor_data.is_empty():
		actor_data = {
			"instance_id": instance_id,
			"name": instance_id,
			"abilities": { "str": 10, "dex": 10 },
		}
	var abilities: Dictionary = actor_data.get("abilities", {}) as Dictionary
	var str_mod: int = CharacterData.get_ability_modifier(int(abilities.get("str", 10)))
	var dex_mod: int = CharacterData.get_ability_modifier(int(abilities.get("dex", 10)))
	var escape_mod: int = maxi(str_mod, dex_mod)
	var roll_res: Dictionary = _roll_d20_with_modifier(escape_mod, str(actor_data.get("name", instance_id)), "挣脱擒抱")
	var total: int = int(roll_res.get("total", 0))
	var success: bool = total >= grapple_dc
	_set_turn_resource_flag(instance_id, "action", false)
	if success:
		remove_condition(instance_id, "grappled")
		_clear_grapple_state_for_target(instance_id)
	combat_log_emitted.emit("[color=#5DADE2][挣脱擒抱] %s 检定 %d vs DC %d -> %s[/color]" % [
		str(actor_data.get("name", instance_id)),
		total,
		grapple_dc,
		"成功" if success else "失败",
	])
	return true


func _handle_set_elevation(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or typeof(action.get("elevation_ft")) != TYPE_INT:
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var elevation_ft: int = int(action.get("elevation_ft", 0))
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		var tok: Node = _bound_battle_map.call("get_token", instance_id) as Node
		if tok != null:
			tok.set("elevation_ft", elevation_ft)
	return true


func _handle_resolve_fall_damage(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action.get("instance_id", "")).strip_edges()
	var height_ft: int = maxi(0, int(action.get("height_ft", 0)))
	var dice_count: int = mini(20, floori(float(height_ft) / 10.0))
	if dice_count <= 0:
		return true
	var formula: String = "%dd6" % dice_count
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var roll_res: Dictionary = dice.call("roll", formula, "normal", instance_id, "坠落伤害") as Dictionary if dice != null else {}
	var damage: int = maxi(0, int(roll_res.get("total", 0)))
	if damage > 0:
		dispatch({
			"type": "CHANGE_HP",
			"instance_id": instance_id,
			"delta": -damage,
			"skip_undo": true,
		})
	add_condition(instance_id, "prone")
	combat_log_emitted.emit("[color=#E67E22][坠落] %s 从 %dft 坠落，受到 %d 点钝击伤害并倒地。[/color]" % [
		instance_id,
		height_ft,
		damage,
	])
	return true


func _handle_mount_token(action: Dictionary) -> bool:
	if not _has_string(action, "mount_id") or not _has_string(action, "rider_id"):
		return false
	var mount_id: String = str(action.get("mount_id", "")).strip_edges()
	var rider_id: String = str(action.get("rider_id", "")).strip_edges()
	if mount_id.is_empty() or rider_id.is_empty() or mount_id == rider_id:
		return false
	_clear_mount_state_for_token(rider_id)
	_clear_mount_state_for_token(mount_id)
	_mount_riders[mount_id] = rider_id
	_rider_mounts[rider_id] = mount_id
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		var mount_tok: Node = _bound_battle_map.call("get_token", mount_id) as Node
		if mount_tok != null and mount_tok.get("grid_pos") is Vector2i:
			token_moved.emit(rider_id, mount_tok.get("grid_pos") as Vector2i)
	combat_log_emitted.emit("[color=#58D68D][骑乘] %s 骑乘 %s。[/color]" % [rider_id, mount_id])
	return true


func _handle_dismount_token(action: Dictionary) -> bool:
	var rider_id: String = str(action.get("rider_id", "")).strip_edges()
	var mount_id: String = str(action.get("mount_id", "")).strip_edges()
	if rider_id.is_empty() and not mount_id.is_empty():
		rider_id = str(_mount_riders.get(mount_id, "")).strip_edges()
	if mount_id.is_empty() and not rider_id.is_empty():
		mount_id = str(_rider_mounts.get(rider_id, "")).strip_edges()
	if rider_id.is_empty() or mount_id.is_empty():
		return false
	_mount_riders.erase(mount_id)
	_rider_mounts.erase(rider_id)
	if action.has("to_grid") and action["to_grid"] is Vector2i:
		token_moved.emit(rider_id, action["to_grid"] as Vector2i)
	combat_log_emitted.emit("[color=#95A5A6][骑乘] %s 从 %s 下马。[/color]" % [rider_id, mount_id])
	return true


func _register_grapple_pair(grappler_id: String, target_id: String) -> void:
	var clean_grappler: String = grappler_id.strip_edges()
	var clean_target: String = target_id.strip_edges()
	if clean_grappler.is_empty() or clean_target.is_empty():
		return
	_clear_grapple_state_for_token(clean_grappler)
	_clear_grapple_state_for_target(clean_target)
	_grappled_pairs[clean_grappler] = clean_target
	_grappled_by_target[clean_target] = clean_grappler


func _clear_grapple_state_for_target(target_id: String) -> void:
	var clean_target: String = target_id.strip_edges()
	if clean_target.is_empty():
		return
	if _grappled_by_target.has(clean_target):
		var grappler_id: String = str(_grappled_by_target.get(clean_target, "")).strip_edges()
		_grappled_by_target.erase(clean_target)
		if not grappler_id.is_empty() and _grappled_pairs.has(grappler_id):
			_grappled_pairs.erase(grappler_id)
	for grappler_var: Variant in _grappled_pairs.keys():
		var grappler_key: String = str(grappler_var)
		if str(_grappled_pairs.get(grappler_key, "")) == clean_target:
			_grappled_pairs.erase(grappler_key)
			_grappled_by_target.erase(clean_target)
			break


func _clear_grapple_state_for_token(instance_id: String) -> void:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return
	if _grappled_pairs.has(clean_id):
		var target_id: String = str(_grappled_pairs.get(clean_id, "")).strip_edges()
		_grappled_pairs.erase(clean_id)
		if not target_id.is_empty():
			_grappled_by_target.erase(target_id)
	_clear_grapple_state_for_target(clean_id)


func _clear_mount_state_for_token(instance_id: String) -> void:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return
	if _mount_riders.has(clean_id):
		var rider_id: String = str(_mount_riders.get(clean_id, "")).strip_edges()
		_mount_riders.erase(clean_id)
		if not rider_id.is_empty():
			_rider_mounts.erase(rider_id)
	if _rider_mounts.has(clean_id):
		var mount_id: String = str(_rider_mounts.get(clean_id, "")).strip_edges()
		_rider_mounts.erase(clean_id)
		if not mount_id.is_empty():
			_mount_riders.erase(mount_id)


func _consume_reaction_resource(instance_id: String) -> bool:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty():
		return false
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		var tok: Node = _bound_battle_map.call("get_token", clean_id) as Node
		if tok != null and typeof(tok.get("turn_resources")) == TYPE_DICTIONARY:
			var resources: Dictionary = tok.get("turn_resources") as Dictionary
			if not bool(resources.get("reaction", true)):
				return false
			_set_turn_resource_flag(clean_id, "reaction", false)
			return true
	return true


func _set_turn_resource_flag(instance_id: String, resource: String, value: bool) -> void:
	if _bound_battle_map == null or not _bound_battle_map.has_method("get_token"):
		return
	var tok: Node = _bound_battle_map.call("get_token", instance_id) as Node
	if tok == null or typeof(tok.get("turn_resources")) != TYPE_DICTIONARY:
		return
	var resources: Dictionary = (tok.get("turn_resources") as Dictionary).duplicate(true)
	resources[resource] = value
	tok.set("turn_resources", resources)
	if tok.has_method("get_turn_resources_snapshot"):
		notify_turn_resources_changed(instance_id, tok.call("get_turn_resources_snapshot") as Dictionary)


func _roll_d20_with_modifier(modifier: int, roller: String, label: String) -> Dictionary:
	var dice: Node = get_node_or_null("/root/DiceEngine")
	if dice == null:
		return {"total": 0}
	var formula: String = "1d20"
	if modifier > 0:
		formula += "+%d" % modifier
	elif modifier < 0:
		formula += str(modifier)
	return dice.call("roll", formula, "normal", roller, label) as Dictionary


func _set_condition_presence(instance_id: String, condition: String, present: bool) -> bool:
	var clean_condition: String = condition.strip_edges().to_lower()
	if instance_id.is_empty() or clean_condition.is_empty():
		return false
	var cstate: Dictionary = _get_condition_state(instance_id)
	var conds: Array[String] = _as_string_array((cstate.get("conditions", []) as Array))
	var had_cond: bool = conds.has(clean_condition)
	if present and not had_cond:
		conds.append(clean_condition)
	elif (not present) and had_cond:
		conds.erase(clean_condition)
	else:
		return false
	if clean_condition == "grappled" and not present:
		_clear_grapple_state_for_target(instance_id)
	var exh: int = int(cstate.get("exhaustion_level", 0))
	_set_conditions(instance_id, conds, exh)
	return true


func _set_conditions(instance_id: String, conditions: Array[String], exhaustion_level: int) -> void:
	if not conditions.has("grappled"):
		_clear_grapple_state_for_target(instance_id)
	_token_condition_states[instance_id] = {
		"conditions": conditions.duplicate(),
		"exhaustion_level": clampi(exhaustion_level, 0, 6),
	}
	token_conditions_changed.emit(instance_id, conditions.duplicate(), clampi(exhaustion_level, 0, 6))


func _get_condition_state(instance_id: String) -> Dictionary:
	return _token_condition_states.get(instance_id, {
		"conditions": [],
		"exhaustion_level": 0,
	}) as Dictionary


func _get_exhaustion_level(instance_id: String) -> int:
	var cstate: Dictionary = _get_condition_state(instance_id)
	return clampi(int(cstate.get("exhaustion_level", 0)), 0, 6)


func _as_string_array(values: Array) -> Array[String]:
	var out: Array[String] = []
	for item: Variant in values:
		out.append(str(item).strip_edges().to_lower())
	return out


func _extract_string_array(values: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(values) != TYPE_ARRAY:
		return out
	for item: Variant in values as Array:
		var clean: String = str(item).strip_edges().to_lower()
		if clean.is_empty():
			continue
		out.append(clean)
	return out


func _build_caster_dict_from_character_data(char_data: CharacterData, instance_id: String) -> Dictionary:
	if char_data == null:
		return {}
	return {
		"instance_id": instance_id,
		"name": char_data.name,
		"level": char_data.level,
		"class": char_data.char_class,
		"proficiency_bonus": char_data.proficiency_bonus,
		"abilities": char_data.abilities.duplicate(true),
		"conditions": char_data.conditions.duplicate(),
		"hp": char_data.hp_current,
		"hp_current": char_data.hp_current,
		"spell_slots": char_data.spell_slots.duplicate(true),
		"known_spells": char_data.known_spells.duplicate(),
		"spellcasting_ability": char_data.spellcasting_ability,
		"spell_save_dc": char_data.get_spell_save_dc(),
		"spell_attack_bonus": char_data.get_spell_attack_bonus(),
		"faction": "pc",
	}


func _build_actor_snapshot_for_cpr(instance_id: String) -> Dictionary:
	var out: Dictionary = {
		"instance_id": instance_id,
		"name": instance_id,
		"conditions": [],
		"feats": [],
	}
	var hp_state: Dictionary = _token_hp_states.get(instance_id, {}) as Dictionary
	if not hp_state.is_empty():
		out["hp"] = int(hp_state.get("hp", 0))
		out["hp_current"] = int(hp_state.get("hp", 0))
		out["max_hp"] = int(hp_state.get("max_hp", 1))
		out["temp_hp"] = int(hp_state.get("temp_hp", 0))
	var cond_state: Dictionary = _token_condition_states.get(instance_id, {}) as Dictionary
	if not cond_state.is_empty():
		out["conditions"] = (cond_state.get("conditions", []) as Array).duplicate()
		out["exhaustion_level"] = int(cond_state.get("exhaustion_level", 0))
	var tok: Node = null
	if _bound_battle_map != null and _bound_battle_map.has_method("get_token"):
		tok = _bound_battle_map.call("get_token", instance_id) as Node
	if tok != null:
		var token_data: Dictionary = tok.call("to_token_data") as Dictionary if tok.has_method("to_token_data") else {}
		for key_var: Variant in token_data.keys():
			out[str(key_var)] = token_data[key_var]
		out["name"] = str(tok.get("token_name"))
		var char_ref_str: String = str(tok.get("character_ref"))
		if not char_ref_str.is_empty():
			var path: String = "res://data/characters/%s.json" % char_ref_str
			if FileAccess.file_exists(path):
				var char_data: CharacterData = CharacterData.load_from_file(path)
				if char_data != null:
					out["feats"] = char_data.feats.duplicate()
					out["abilities"] = char_data.abilities.duplicate(true)
					out["spell_slots"] = char_data.spell_slots.duplicate(true)
					out["class"] = char_data.char_class
					out["level"] = char_data.level
					out["proficiency_bonus"] = char_data.proficiency_bonus
	return out


func _handle_register_boss_traits(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	var raw_traits: Dictionary = (action.get("traits", action.get("boss_traits", {})) as Dictionary).duplicate(true)
	if raw_traits.is_empty() and action.has("legendary_resistance_max"):
		raw_traits = action.duplicate(true)
		raw_traits.erase("type")
		raw_traits.erase("instance_id")
	var normalized: Dictionary = BOSS_MECHANICS_SCRIPT.call("normalize_traits", raw_traits) as Dictionary
	_boss_traits[instance_id] = normalized
	return true


func _handle_use_legendary_action(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	if not _boss_traits.has(instance_id):
		return false
	var traits: Dictionary = _boss_traits[instance_id] as Dictionary
	var cost: int = maxi(1, int(action.get("cost", 1)))
	if not bool(BOSS_MECHANICS_SCRIPT.call("can_afford_legendary_action", traits, cost)):
		return false
	if not bool(BOSS_MECHANICS_SCRIPT.call("spend_legendary_action", traits, cost)):
		return false
	_boss_traits[instance_id] = traits
	var payload: Dictionary = (action.get("payload", action.get("action", {})) as Dictionary).duplicate(true)
	var payload_ok: bool = true
	var action_label: String = str(action.get("label", "")).strip_edges()
	if not payload.is_empty():
		if action_label.is_empty():
			action_label = str(payload.get("type", "动作"))
		payload_ok = dispatch(payload)
	elif action_label.is_empty():
		action_label = "传奇动作"
	var display_name: String = str(action.get("name", instance_id)).strip_edges()
	var remaining: int = int((_boss_traits[instance_id] as Dictionary).get("legendary_actions_current", 0))
	combat_log_emitted.emit(str(BOSS_MECHANICS_SCRIPT.call(
		"format_legendary_action_log",
		display_name,
		action_label,
		cost,
		remaining
	)))
	return payload_ok


func _handle_trigger_lair_action(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or not _has_string(action, "lair_action_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	var lair_action_id: String = str(action["lair_action_id"]).strip_edges()
	if not _boss_traits.has(instance_id):
		return false
	var traits: Dictionary = _boss_traits[instance_id] as Dictionary
	var initiative: int = int(action.get("initiative", 20))
	var validation: Dictionary = BOSS_MECHANICS_SCRIPT.call(
		"validate_lair_action",
		traits,
		lair_action_id,
		initiative
	) as Dictionary
	if not bool(validation.get("ok", false)):
		return false
	BOSS_MECHANICS_SCRIPT.call("mark_lair_action_used", traits, lair_action_id)
	_boss_traits[instance_id] = traits
	var payload: Dictionary = (action.get("payload", action.get("action", {})) as Dictionary).duplicate(true)
	var payload_ok: bool = true
	if not payload.is_empty():
		payload_ok = dispatch(payload)
	var display_name: String = str(action.get("name", instance_id)).strip_edges()
	combat_log_emitted.emit(str(BOSS_MECHANICS_SCRIPT.call(
		"format_lair_action_log",
		display_name,
		lair_action_id
	)))
	return payload_ok


func _handle_consume_recharge_ability(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or not _has_string(action, "ability_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	var ability_id: String = str(action["ability_id"]).strip_edges()
	if not _boss_traits.has(instance_id):
		return false
	var traits: Dictionary = _boss_traits[instance_id] as Dictionary
	if not bool(BOSS_MECHANICS_SCRIPT.call("consume_recharge_ability", traits, ability_id)):
		return false
	_boss_traits[instance_id] = traits
	return true


func _handle_roll_recharge(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id") or not _has_string(action, "ability_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	var ability_id: String = str(action["ability_id"]).strip_edges()
	if not _boss_traits.has(instance_id):
		return false
	var traits: Dictionary = _boss_traits[instance_id] as Dictionary
	var abilities: Dictionary = traits.get("recharge_abilities", {}) as Dictionary
	if not abilities.has(ability_id):
		return false
	var dice: Node = get_node_or_null("/root/DiceEngine")
	var display_name: String = str(action.get("name", instance_id)).strip_edges()
	var roll_result: Dictionary = dice.call(
		"roll",
		"1d6",
		"normal",
		display_name,
		"充能 %s" % ability_id
	) as Dictionary if dice != null else {"total": 1}
	var roll_total: int = int(roll_result.get("total", 1))
	var applied: Dictionary = BOSS_MECHANICS_SCRIPT.call(
		"apply_recharge_roll",
		traits,
		ability_id,
		roll_total
	) as Dictionary
	if not bool(applied.get("ok", false)):
		return false
	_boss_traits[instance_id] = traits
	combat_log_emitted.emit(str(BOSS_MECHANICS_SCRIPT.call(
		"format_recharge_log",
		display_name,
		ability_id,
		roll_total,
		int(applied.get("recharge_min", 5)),
		bool(applied.get("recharged", false))
	)))
	return true


func _handle_apply_regeneration(action: Dictionary) -> bool:
	if not _has_string(action, "instance_id"):
		return false
	var instance_id: String = str(action["instance_id"]).strip_edges()
	if not _boss_traits.has(instance_id):
		return false
	var traits: Dictionary = _boss_traits[instance_id] as Dictionary
	var regen: Dictionary = (traits.get("regeneration", {}) as Dictionary).duplicate(true)
	if regen.is_empty():
		return false
	var current_hp: int = get_token_hp(instance_id)
	var resolved: Dictionary = BOSS_MECHANICS_SCRIPT.call(
		"resolve_regeneration_tick",
		regen,
		current_hp
	) as Dictionary
	traits["regeneration"] = regen
	_boss_traits[instance_id] = traits
	if not bool(resolved.get("ok", false)):
		return false
	if bool(resolved.get("healed", false)):
		var heal_amount: int = maxi(0, int(resolved.get("heal_amount", 0)))
		if heal_amount > 0:
			dispatch({
				"type": "CHANGE_HP",
				"instance_id": instance_id,
				"delta": heal_amount,
				"skip_undo": true,
			})
			var display_name: String = str(action.get("name", instance_id)).strip_edges()
			combat_log_emitted.emit(str(BOSS_MECHANICS_SCRIPT.call(
				"format_regeneration_log",
				display_name,
				heal_amount
			)))
	return true


func _process_boss_start_turn(instance_id: String) -> void:
	var clean_id: String = instance_id.strip_edges()
	if clean_id.is_empty() or not _boss_traits.has(clean_id):
		return
	var traits: Dictionary = _boss_traits[clean_id] as Dictionary
	BOSS_MECHANICS_SCRIPT.call("reset_legendary_actions", traits)
	_boss_traits[clean_id] = traits

	var expended: Array = BOSS_MECHANICS_SCRIPT.call("list_expended_recharge_abilities", traits) as Array
	for ability_var: Variant in expended:
		var ability_id: String = str(ability_var).strip_edges()
		if ability_id.is_empty():
			continue
		dispatch({
			"type": "ROLL_RECHARGE",
			"instance_id": clean_id,
			"ability_id": ability_id,
			"skip_undo": true,
		})

	var regen: Dictionary = traits.get("regeneration", {}) as Dictionary
	if not regen.is_empty():
		dispatch({
			"type": "APPLY_REGENERATION",
			"instance_id": clean_id,
			"skip_undo": true,
		})


func _has_string(dict: Dictionary, key: String) -> bool:
	return dict.has(key) and typeof(dict[key]) == TYPE_STRING and not str(dict[key]).is_empty()
