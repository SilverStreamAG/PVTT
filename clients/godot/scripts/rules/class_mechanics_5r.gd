class_name ClassMechanics5r
extends RefCounted

# 2024 D&D 5r (SRD 5.2) Deep Class Combat Mechanics:
# - Rogue Cunning Strike (Poison / Trip / Withdraw)
# - Barbarian Brutal Strike (Forceful Blow / Hamstring Blow)
# - Sorcerer Sorcery Points & 6 Metamagic Options (Quickened/Subtle/Careful/Empowered/Distant/Twinned)
# - Monk Real Stunning Strike (CON save -> stunned or 2024 pass half-speed + adv) & Flurry of Blows
# - Two-Weapon Fighting & Nick Mastery Offhand Attack
# - Paladin Divine Smite (+1d8 vs Undead/Fiend & slot scaling)
# - Bardic Inspiration Post-Failure Reversal

const METAMAGIC_COSTS: Dictionary = {
	"quickened": 2,
	"subtle": 1,
	"careful": 1,
	"empowered": 1,
	"distant": 1,
	"twinned": 1,
}

const CUNNING_STRIKE_COSTS: Dictionary = {
	"poison": 1,
	"trip": 1,
	"withdraw": 1,
}


# 1. ROGUE CUNNING STRIKE (2024 5r Lv.5+)
static func resolve_cunning_strike(
	attacker: Dictionary,
	target: Dictionary,
	base_sneak_dice: int,
	chosen_effects: Array,
	rules_node: Node
) -> Dictionary:
	var total_cost: int = 0
	var valid_effects: Array[String] = []
	for eff_var: Variant in chosen_effects:
		var eff: String = str(eff_var).strip_edges().to_lower()
		var cost: int = int(CUNNING_STRIKE_COSTS.get(eff, 0))
		if cost > 0 and total_cost + cost <= base_sneak_dice:
			total_cost += cost
			valid_effects.append(eff)

	var remaining_dice: int = maxi(0, base_sneak_dice - total_cost)
	var dex_mod: int = CharacterData.get_ability_modifier(int((attacker.get("abilities", {}) as Dictionary).get("dex", 10)))
	var pb: int = int(attacker.get("proficiency_bonus", 2))
	var save_dc: int = 8 + pb + dex_mod

	var applied_conditions: Array[String] = []
	var saves: Array[Dictionary] = []
	var withdraw_granted: bool = false

	for eff: String in valid_effects:
		match eff:
			"poison":
				var sr: Dictionary = rules_node.call("roll_saving_throw", target, "con", save_dc, {}) as Dictionary if rules_node != null else {"saved": false}
				saves.append({"effect": "poison", "save": sr})
				if not bool(sr.get("saved", false)):
					applied_conditions.append("poisoned")
			"trip":
				var sr2: Dictionary = rules_node.call("roll_saving_throw", target, "dex", save_dc, {}) as Dictionary if rules_node != null else {"saved": false}
				saves.append({"effect": "trip", "save": sr2})
				if not bool(sr2.get("saved", false)):
					applied_conditions.append("prone")
			"withdraw":
				withdraw_granted = true

	return {
		"ok": true,
		"base_sneak_dice": base_sneak_dice,
		"cost_dice": total_cost,
		"remaining_sneak_dice": remaining_dice,
		"save_dc": save_dc,
		"effects_used": valid_effects,
		"applied_conditions": applied_conditions,
		"withdraw_granted": withdraw_granted,
		"saves": saves,
	}


# 2. BARBARIAN BRUTAL STRIKE (2024 5r Lv.9+)
static func resolve_brutal_strike(
	attacker: Dictionary,
	target: Dictionary,
	option_id: String,
	attacker_grid: Vector2i,
	target_grid: Vector2i,
	dice_node: Node,
	rules_node: Node
) -> Dictionary:
	var opt: String = option_id.strip_edges().to_lower()
	if opt != "forceful_blow" and opt != "hamstring_blow":
		opt = "forceful_blow"
	var lvl: int = int(attacker.get("level", 9))
	var extra_formula: String = "2d10" if lvl >= 17 else "1d10"
	var dmg_roll: Dictionary = dice_node.call("roll", extra_formula, "normal", str(attacker.get("name", "野蛮人")), "残暴打击") as Dictionary if dice_node != null else {"total": 6}
	var extra_damage: int = maxi(1, int(dmg_roll.get("total", 6)))

	var pushed_to: Vector2i = target_grid
	var has_push: bool = false
	var apply_effect: Dictionary = {}
	if opt == "forceful_blow" and rules_node != null:
		pushed_to = rules_node.call("compute_push_destination", attacker_grid, target_grid, 3, Callable()) as Vector2i # 15ft = 3 tiles!
		has_push = (pushed_to != target_grid)
	elif opt == "hamstring_blow":
		apply_effect = {
			"id": "brutal_hamstring",
			"name": "残暴打击·断筋 (-15ft)",
			"source_id": str(attacker.get("instance_id", "")),
			"duration_type": "rounds",
			"rounds_remaining": 1,
			"modifiers": {"speed_delta_ft": -15, "stack_key": "brutal_hamstring"},
		}

	return {
		"ok": true,
		"option": opt,
		"extra_formula": extra_formula,
		"extra_damage": extra_damage,
		"has_push": has_push,
		"pushed_to": pushed_to,
		"apply_effect": apply_effect,
	}


# 3. SORCERER METAMAGIC & SORCERY POINTS (6 Options)
static func apply_metamagic(
	caster: Dictionary,
	spell: Dictionary,
	metamagic_id: String,
	context: Dictionary = {}
) -> Dictionary:
	var mm: String = metamagic_id.strip_edges().to_lower()
	if not METAMAGIC_COSTS.has(mm):
		return {"ok": false, "reason": "unknown_metamagic"}
	var spell_level: int = int(spell.get("level", 0))
	var cost: int = int(METAMAGIC_COSTS[mm])
	if mm == "twinned":
		cost = maxi(1, spell_level)
	var sp_cur: int = int(caster.get("sorcery_points_current", caster.get("sorcery_points", 0)))
	if sp_cur < cost:
		return {"ok": false, "reason": "insufficient_sorcery_points", "needed": cost, "current": sp_cur}

	caster["sorcery_points_current"] = sp_cur - cost
	var mod_spell: Dictionary = spell.duplicate(true)
	var mod_ctx: Dictionary = context.duplicate(true)
	match mm:
		"quickened":
			mod_spell["casting_time"] = "bonus_action"
			mod_ctx["quickened"] = true
		"subtle":
			mod_ctx["subtle_spell"] = true
			mod_ctx["ignore_silence"] = true
			mod_ctx["immune_counterspell"] = true
		"careful":
			mod_ctx["careful_spell"] = true
			mod_ctx["careful_ally_ids"] = context.get("careful_ally_ids", [])
		"empowered":
			var cha_mod: int = maxi(1, CharacterData.get_ability_modifier(int((caster.get("abilities", {}) as Dictionary).get("cha", 10))))
			mod_ctx["empowered_bonus_damage"] = cha_mod * 2
		"distant":
			var rng_ft: int = int(mod_spell.get("range_ft", 0))
			mod_spell["range_ft"] = 30 if rng_ft <= 5 else rng_ft * 2
		"twinned":
			mod_spell["max_targets"] = maxi(2, int(mod_spell.get("max_targets", 1)) + 1)
			mod_ctx["twinned"] = true

	return {
		"ok": true,
		"metamagic": mm,
		"cost": cost,
		"sorcery_points_remaining": sp_cur - cost,
		"spell": mod_spell,
		"context": mod_ctx,
	}


# 4. MONK REAL STUNNING STRIKE (2024 5r CON save -> stunned OR pass: half speed + next atk adv)
static func resolve_stunning_strike(
	monk: Dictionary,
	target: Dictionary,
	rules_node: Node
) -> Dictionary:
	var focus_cur: int = int(monk.get("focus_points_current", monk.get("focus_points", 1)))
	if focus_cur < 1:
		return {"ok": false, "reason": "insufficient_focus_points"}
	monk["focus_points_current"] = focus_cur - 1

	var wis_mod: int = CharacterData.get_ability_modifier(int((monk.get("abilities", {}) as Dictionary).get("wis", 10)))
	var pb: int = int(monk.get("proficiency_bonus", 2))
	var dc: int = 8 + pb + wis_mod
	var sr: Dictionary = rules_node.call("roll_saving_throw", target, "con", dc, {}) as Dictionary if rules_node != null else {"saved": false}
	var saved: bool = bool(sr.get("saved", false))
	var apply_cond: String = ""
	var apply_eff: Dictionary = {}
	if not saved:
		apply_cond = "stunned"
	else:
		# 2024 5r Stunning Strike on successful save: speed halved + next attack has advantage!
		apply_eff = {
			"id": "stunning_strike_glancing",
			"name": "震慑余劲 (移速减半/受击优势)",
			"source_id": str(monk.get("instance_id", "")),
			"duration_type": "rounds",
			"rounds_remaining": 1,
			"modifiers": {"speed_delta_ft": -15, "incoming_attack_adv": true, "stack_key": "stunning_strike_glancing"},
		}
	return {
		"ok": true,
		"dc": dc,
		"saved": saved,
		"save_result": sr,
		"focus_remaining": focus_cur - 1,
		"apply_condition": apply_cond,
		"apply_effect": apply_eff,
	}


# 5. TWO-WEAPON FIGHTING & NICK MASTERY OFFHAND ATTACK
static func build_offhand_weapon_action(attacker: Dictionary, offhand_weapon: Dictionary) -> Dictionary:
	var wpn: Dictionary = offhand_weapon.duplicate(true)
	var has_twf_style: bool = false
	var raw_feats: Variant = attacker.get("features", [])
	if typeof(raw_feats) == TYPE_ARRAY:
		for f_var: Variant in raw_feats as Array:
			var fid: String = str((f_var as Dictionary).get("id", "")) if typeof(f_var) == TYPE_DICTIONARY else str(f_var)
			if fid.to_lower() in ["two_weapon_fighting", "fighting_style_two_weapon"]:
				has_twf_style = true
				break
	var is_nick: bool = str(wpn.get("mastery", "")).strip_edges().to_lower() == "nick"
	wpn["consumes_bonus_action"] = not is_nick
	if not has_twf_style:
		# Strip positive ability mod from offhand damage (e.g. "1d6+4" -> "1d6")
		var dmg: String = str(wpn.get("damage", "1d6")).strip_edges()
		var plus_idx: int = dmg.find("+")
		if plus_idx > 0:
			wpn["damage"] = dmg.substr(0, plus_idx)
	return wpn


# 6. PALADIN DIVINE SMITE (2024 5r: (1+slot)d8 radiant + 1d8 vs undead/fiend)
static func compute_divine_smite_formula(slot_level: int, target: Dictionary) -> String:
	var eff_slot: int = clampi(slot_level, 1, 5)
	var dice_count: int = 1 + eff_slot # L1=2d8, L2=3d8 ... L5=6d8
	var ctype: String = str(target.get("creature_type", target.get("type", ""))).strip_edges().to_lower()
	if ctype == "undead" or ctype == "fiend":
		dice_count += 1
	return "%dd8" % dice_count


# 7. BARDIC INSPIRATION POST-FAILURE REVERSAL (2024 5r)
static func resolve_bardic_inspiration_reversal(
	failed_total: int,
	target_dc: int,
	bard_level: int,
	dice_node: Node
) -> Dictionary:
	var die: String = "1d6"
	if bard_level >= 15:
		die = "1d12"
	elif bard_level >= 10:
		die = "1d10"
	elif bard_level >= 5:
		die = "1d8"
	var r: Dictionary = dice_node.call("roll", die, "normal", "诗人激励", "补掷逆转") as Dictionary if dice_node != null else {"total": 4}
	var bonus: int = int(r.get("total", 4))
	var new_total: int = failed_total + bonus
	return {
		"ok": true,
		"die": die,
		"bonus": bonus,
		"old_total": failed_total,
		"new_total": new_total,
		"dc": target_dc,
		"reversed_to_success": new_total >= target_dc,
	}
