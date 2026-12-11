class_name SpatialRules5r
extends RefCounted

const FEET_PER_TILE: int = 5
const _DIRECTIONS_8: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]
const _ABILITY_KEYS: Array[String] = ["str", "dex", "con", "int", "wis", "cha"]


static func compute_fall_damage(drop_ft: int, has_feather_fall: bool = false) -> Dictionary:
	var clean_drop_ft: int = maxi(drop_ft, 0)
	if has_feather_fall or clean_drop_ft < 10:
		return {
			"triggered": false,
			"dice_count": 0,
			"damage": 0,
			"applies_prone": false,
		}
	var dice_count: int = clampi(clean_drop_ft / 10, 1, 20)
	var damage: int = 0
	var dice_engine: Node = _get_dice_engine()
	if dice_engine != null:
		var roll_result: Dictionary = dice_engine.call(
			"roll",
			"%dd6" % dice_count,
			"normal",
			"系统",
			"坠落伤害"
		) as Dictionary
		damage = maxi(0, int(roll_result.get("total", 0)))
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = int(clean_drop_ft * 7919 + dice_count * 131)
		for _i: int in range(dice_count):
			damage += rng.randi_range(1, 6)
	return {
		"triggered": true,
		"dice_count": dice_count,
		"damage": damage,
		"applies_prone": true,
	}


static func compute_step_elevation_cost_ft(
	from_elev_ft: int,
	to_elev_ft: int,
	has_stairs_or_ramp: bool = false
) -> Dictionary:
	var delta_ft: int = to_elev_ft - from_elev_ft
	var extra_cost_ft: int = 0
	var blocked: bool = false
	var will_fall: bool = false
	var drop_ft: int = 0
	if not has_stairs_or_ramp:
		if delta_ft > 0:
			if delta_ft <= 5:
				extra_cost_ft = 5
			else:
				blocked = delta_ft > 10
		elif delta_ft < 0:
			drop_ft = absi(delta_ft)
			if drop_ft >= 10:
				will_fall = true
	return {
		"delta_ft": delta_ft,
		"extra_cost_ft": extra_cost_ft,
		"blocked": blocked,
		"will_fall": will_fall,
		"drop_ft": drop_ft,
	}


static func evaluate_high_ground_cover(attacker_elev_ft: int, target_elev_ft: int, base_cover: String) -> String:
	var base: String = base_cover.strip_edges().to_lower()
	if base != "none" and base != "half" and base != "three_quarters" and base != "total":
		base = "none"
	var delta_ft: int = attacker_elev_ft - target_elev_ft
	if delta_ft >= 10 and base == "half":
		return "none"
	if delta_ft <= -10 and base == "none":
		return "half"
	return base


static func get_size_tiles(size_str: String) -> int:
	var key: String = size_str.strip_edges().to_lower()
	match key:
		"tiny", "small", "medium":
			return 1
		"large":
			return 2
		"huge":
			return 3
		"gargantuan":
			return 4
		_:
			return 1


static func get_footprint_cells(origin: Vector2i, size_tiles: int) -> Array[Vector2i]:
	var footprint: Array[Vector2i] = []
	var span: int = maxi(size_tiles, 1)
	for y: int in range(span):
		for x: int in range(span):
			footprint.append(origin + Vector2i(x, y))
	return footprint


static func get_distance_ft_between_footprints(
	origin_a: Vector2i,
	size_a: int,
	origin_b: Vector2i,
	size_b: int
) -> int:
	var cells_a: Array[Vector2i] = get_footprint_cells(origin_a, size_a)
	var cells_b: Array[Vector2i] = get_footprint_cells(origin_b, size_b)
	var min_tiles: int = 1_000_000
	for ca: Vector2i in cells_a:
		for cb: Vector2i in cells_b:
			var dist_tiles: int = maxi(absi(ca.x - cb.x), absi(ca.y - cb.y))
			if dist_tiles < min_tiles:
				min_tiles = dist_tiles
	if min_tiles == 1_000_000:
		return 0
	return min_tiles * FEET_PER_TILE


static func can_footprint_fit(origin: Vector2i, size_tiles: int, is_tile_blocked: Callable) -> bool:
	var span: int = maxi(size_tiles, 1)
	for y: int in range(span):
		for x: int in range(span):
			var cell: Vector2i = origin + Vector2i(x, y)
			if is_tile_blocked.is_valid() and bool(is_tile_blocked.call(cell)):
				return false
	return true


static func find_weighted_path(
	start: Vector2i,
	goal: Vector2i,
	size_tiles: int,
	max_move_ft: int,
	context: Dictionary
) -> Dictionary:
	var max_ft: int = maxi(max_move_ft, 0)
	if max_ft <= 0:
		return {
			"reachable": false,
			"path": [],
			"cost_ft": 0,
			"reason": "insufficient_movement",
		}
	var span: int = maxi(size_tiles, 1)
	if not _can_origin_be_on_grid(start, span, context):
		return {
			"reachable": false,
			"path": [],
			"cost_ft": 0,
			"reason": "invalid_start",
		}
	if not _can_origin_be_on_grid(goal, span, context):
		return {
			"reachable": false,
			"path": [],
			"cost_ft": 0,
			"reason": "invalid_goal",
		}
	if start == goal:
		return {
			"reachable": true,
			"path": [start],
			"cost_ft": 0,
			"reason": "",
		}

	var goal_occupied: bool = _footprint_hits_cells(goal, span, context.get("ally_cells", {}) as Dictionary) \
		or _footprint_hits_cells(goal, span, context.get("enemy_cells", {}) as Dictionary)
	if goal_occupied:
		return {
			"reachable": false,
			"path": [],
			"cost_ft": 0,
			"reason": "occupied",
		}

	var max_tiles_budget: int = maxi(1, int(ceili(float(max_ft) / float(FEET_PER_TILE))))
	var direct_tiles: int = maxi(absi(goal.x - start.x), absi(goal.y - start.y))
	var search_margin: int = maxi(max_tiles_budget + span + 2, direct_tiles + span + 2)
	var min_x: int = mini(start.x, goal.x) - search_margin
	var max_x: int = maxi(start.x, goal.x) + search_margin
	var min_y: int = mini(start.y, goal.y) - search_margin
	var max_y: int = maxi(start.y, goal.y) + search_margin

	var frontier: Array[Dictionary] = []
	var start_key: String = _vec_key(start)
	var goal_key: String = _vec_key(goal)
	var cost_so_far: Dictionary = { start_key: 0 }
	var came_from: Dictionary = { start_key: "" }
	var pos_by_key: Dictionary = { start_key: start }
	frontier.append({
		"key": start_key,
		"pos": start,
		"cost": 0,
		"priority": _heuristic_ft(start, goal),
	})

	var found: bool = false
	while not frontier.is_empty():
		frontier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("priority", 0)) < int(b.get("priority", 0))
		)
		var current: Dictionary = frontier.pop_front() as Dictionary
		var current_pos: Vector2i = current.get("pos", Vector2i.ZERO) as Vector2i
		var current_key: String = str(current.get("key", ""))
		var current_cost: int = int(current.get("cost", 0))
		if current_key == goal_key:
			found = true
			break

		for dir: Vector2i in _DIRECTIONS_8:
			var next_pos: Vector2i = current_pos + dir
			if next_pos.x < min_x or next_pos.x > max_x or next_pos.y < min_y or next_pos.y > max_y:
				continue
			if dir.x != 0 and dir.y != 0:
				if not _can_step_diagonal(current_pos, dir, span, context):
					continue
			if not _can_origin_be_on_grid(next_pos, span, context):
				continue
			var step_cost_ft: int = _step_cost_ft(next_pos, span, context)
			if step_cost_ft <= 0:
				continue
			var next_cost: int = current_cost + step_cost_ft
			if next_cost > max_ft:
				continue
			var next_key: String = _vec_key(next_pos)
			var known_cost: int = int(cost_so_far.get(next_key, 1_000_000_000))
			if next_cost >= known_cost:
				continue
			cost_so_far[next_key] = next_cost
			came_from[next_key] = current_key
			pos_by_key[next_key] = next_pos
			frontier.append({
				"key": next_key,
				"pos": next_pos,
				"cost": next_cost,
				"priority": next_cost + _heuristic_ft(next_pos, goal),
			})

	if not found:
		return {
			"reachable": false,
			"path": [],
			"cost_ft": 0,
			"reason": "no_path",
		}

	var path: Array[Vector2i] = []
	var walk_key: String = goal_key
	while not walk_key.is_empty():
		if not pos_by_key.has(walk_key):
			break
		path.append(pos_by_key[walk_key] as Vector2i)
		walk_key = str(came_from.get(walk_key, ""))
	path.reverse()
	var final_cost: int = int(cost_so_far.get(goal_key, 0))
	return {
		"reachable": true,
		"path": path,
		"cost_ft": final_cost,
		"reason": "",
	}


static func stand_up_from_prone(actor: Dictionary, turn_resources: Dictionary) -> Dictionary:
	var actor_copy: Dictionary = actor.duplicate(true)
	var resources: Dictionary = turn_resources.duplicate(true)
	var conds: Array[String] = _extract_string_array(actor_copy.get("conditions", []))
	var has_prone: bool = conds.has("prone")
	var max_speed_ft: int = maxi(0, int(actor_copy.get("max_speed_ft", actor_copy.get("speed_ft", 0))))
	var movement_left_ft: int = maxi(
		0,
		int(resources.get("movement_left_ft", resources.get("remaining_speed_ft", actor_copy.get("movement_left_ft", 0))))
	)
	var stand_cost: int = int(floor(float(max_speed_ft) / 2.0))

	if not has_prone:
		resources["movement_left_ft"] = movement_left_ft
		return {
			"ok": true,
			"reason": "",
			"cost_ft": 0,
			"movement_left_ft": movement_left_ft,
			"conditions": conds.duplicate(),
			"turn_resources": resources.duplicate(true),
		}

	if max_speed_ft <= 0 or movement_left_ft < stand_cost:
		return {
			"ok": false,
			"reason": "insufficient_movement",
			"cost_ft": stand_cost,
			"movement_left_ft": movement_left_ft,
			"conditions": conds.duplicate(),
			"turn_resources": resources.duplicate(true),
		}

	conds.erase("prone")
	var next_movement_left: int = maxi(0, movement_left_ft - stand_cost)
	resources["movement_left_ft"] = next_movement_left
	resources["remaining_speed_ft"] = next_movement_left
	return {
		"ok": true,
		"reason": "",
		"cost_ft": stand_cost,
		"movement_left_ft": next_movement_left,
		"conditions": conds.duplicate(),
		"turn_resources": resources.duplicate(true),
	}


static func evaluate_lighting_visibility(
	observer: Dictionary,
	target_light_level: String,
	distance_ft: int
) -> Dictionary:
	var light: String = target_light_level.strip_edges().to_lower()
	if light != "bright" and light != "dim" and light != "darkness":
		light = "bright"
	var darkvision_ft: int = maxi(0, int(observer.get("darkvision_ft", 0)))
	var dist: int = maxi(0, distance_ft)
	var effective_light: String = light
	if light == "darkness" and darkvision_ft >= dist:
		effective_light = "dim"
	var perception_disadv: bool = (effective_light == "dim" or effective_light == "darkness")
	var effectively_blinded: bool = (effective_light == "darkness")
	return {
		"effective_light": effective_light,
		"perception_disadv": perception_disadv,
		"effectively_blinded": effectively_blinded,
	}


static func compute_auto_cover(
	attacker_grid: Vector2i,
	target_grid: Vector2i,
	obstacle_cells: Dictionary,
	creature_cells: Dictionary = {}
) -> String:
	if attacker_grid == target_grid:
		return "none"
	var attacker_center: Vector2 = Vector2(float(attacker_grid.x) + 0.5, float(attacker_grid.y) + 0.5)
	var attacker_corners: Array[Vector2] = [
		Vector2(float(attacker_grid.x), float(attacker_grid.y)),
		Vector2(float(attacker_grid.x) + 1.0, float(attacker_grid.y)),
		Vector2(float(attacker_grid.x), float(attacker_grid.y) + 1.0),
		Vector2(float(attacker_grid.x) + 1.0, float(attacker_grid.y) + 1.0),
	]
	var target_corners: Array[Vector2] = [
		Vector2(float(target_grid.x), float(target_grid.y)),
		Vector2(float(target_grid.x) + 1.0, float(target_grid.y)),
		Vector2(float(target_grid.x), float(target_grid.y) + 1.0),
		Vector2(float(target_grid.x) + 1.0, float(target_grid.y) + 1.0),
	]

	var hard_blocked_rays: int = 0
	var crossed_creature: bool = false
	for tgt_corner: Vector2 in target_corners:
		var center_ray: Dictionary = _trace_cover_ray(
			attacker_center,
			tgt_corner,
			attacker_grid,
			target_grid,
			obstacle_cells,
			creature_cells
		)
		if bool(center_ray.get("blocked_hard", false)):
			hard_blocked_rays += 1
		if bool(center_ray.get("crossed_creature", false)):
			crossed_creature = true
		for origin_corner: Vector2 in attacker_corners:
			var corner_ray: Dictionary = _trace_cover_ray(
				origin_corner,
				tgt_corner,
				attacker_grid,
				target_grid,
				obstacle_cells,
				creature_cells
			)
			if bool(corner_ray.get("crossed_creature", false)):
				crossed_creature = true

	if hard_blocked_rays >= 4:
		return "total"
	if hard_blocked_rays == 3:
		return "three_quarters"
	if hard_blocked_rays >= 1 or crossed_creature:
		return "half"
	return "none"


static func _can_origin_be_on_grid(origin: Vector2i, size_tiles: int, context: Dictionary) -> bool:
	var span: int = maxi(size_tiles, 1)
	var ground_cells: Dictionary = context.get("ground_cells", {}) as Dictionary
	var blocked_cells: Dictionary = context.get("blocked_cells", {}) as Dictionary
	var enemy_cells: Dictionary = context.get("enemy_cells", {}) as Dictionary
	for cell: Vector2i in get_footprint_cells(origin, span):
		if not ground_cells.is_empty() and not _dict_has_cell(ground_cells, cell):
			return false
		if _dict_has_cell(blocked_cells, cell):
			return false
		if _dict_has_cell(enemy_cells, cell):
			return false
	return true


static func _footprint_hits_cells(origin: Vector2i, size_tiles: int, cells_dict: Dictionary) -> bool:
	if cells_dict.is_empty():
		return false
	var span: int = maxi(size_tiles, 1)
	for cell: Vector2i in get_footprint_cells(origin, span):
		if _dict_has_cell(cells_dict, cell):
			return true
	return false


static func _step_cost_ft(origin: Vector2i, size_tiles: int, context: Dictionary) -> int:
	var difficult_cells: Dictionary = context.get("difficult_cells", {}) as Dictionary
	var ally_cells: Dictionary = context.get("ally_cells", {}) as Dictionary
	var span: int = maxi(size_tiles, 1)
	var has_difficult: bool = false
	var has_ally: bool = false
	for cell: Vector2i in get_footprint_cells(origin, span):
		if _dict_has_cell(difficult_cells, cell):
			has_difficult = true
		if _dict_has_cell(ally_cells, cell):
			has_ally = true
	return 10 if (has_difficult or has_ally) else 5


static func _can_step_diagonal(from_origin: Vector2i, delta: Vector2i, size_tiles: int, context: Dictionary) -> bool:
	var span: int = maxi(size_tiles, 1)
	var step_x: Vector2i = from_origin + Vector2i(delta.x, 0)
	var step_y: Vector2i = from_origin + Vector2i(0, delta.y)
	return _can_origin_be_on_grid(step_x, span, context) and _can_origin_be_on_grid(step_y, span, context)


static func _heuristic_ft(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) * FEET_PER_TILE


static func _vec_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func _extract_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw as Array:
		out.append(str(item).strip_edges().to_lower())
	return out


static func _dict_has_cell(cells_dict: Dictionary, cell: Vector2i) -> bool:
	if cells_dict.has(cell):
		return bool(cells_dict[cell])
	var key: String = _vec_key(cell)
	if cells_dict.has(key):
		return bool(cells_dict[key])
	return false


static func _trace_cover_ray(
	start: Vector2,
	dest: Vector2,
	attacker_grid: Vector2i,
	target_grid: Vector2i,
	obstacle_cells: Dictionary,
	creature_cells: Dictionary
) -> Dictionary:
	var ray_cells: Array[Vector2i] = _trace_ray_cells(start, dest)
	var blocked_hard: bool = false
	var crossed_creature: bool = false
	for cell: Vector2i in ray_cells:
		if cell == attacker_grid or cell == target_grid:
			continue
		if _dict_has_cell(obstacle_cells, cell):
			blocked_hard = true
			break
		if _dict_has_cell(creature_cells, cell):
			crossed_creature = true
	return {
		"blocked_hard": blocked_hard,
		"crossed_creature": crossed_creature,
	}


static func _trace_ray_cells(start: Vector2, dest: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	var dx: float = absf(dest.x - start.x)
	var dy: float = absf(dest.y - start.y)
	var steps: int = maxi(1, int(ceili(maxf(dx, dy) * 8.0)))
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var p: Vector2 = start.lerp(dest, t)
		var cell: Vector2i = Vector2i(floori(p.x), floori(p.y))
		if not seen.has(cell):
			seen[cell] = true
			out.append(cell)
	return out


static func _get_dice_engine() -> Node:
	var main_loop: MainLoop = Engine.get_main_loop()
	if not (main_loop is SceneTree):
		return null
	var tree: SceneTree = main_loop as SceneTree
	if tree.root == null:
		return null
	return tree.root.get_node_or_null("DiceEngine")
