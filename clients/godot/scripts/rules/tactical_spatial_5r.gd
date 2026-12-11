class_name TacticalSpatial5r
extends RefCounted

const FEET_PER_TILE: int = 5

const LIGHT_BRIGHT: String = "bright"
const LIGHT_DIM: String = "dim"
const LIGHT_DARKNESS: String = "darkness"
const LIGHT_MAGICAL_DARKNESS: String = "magical_darkness"

const VISION_NORMAL: String = "normal"
const VISION_DARKVISION: String = "darkvision"
const VISION_BLINDSIGHT: String = "blindsight"
const VISION_TRUESIGHT: String = "truesight"
const VISION_DEVILS_SIGHT: String = "devils_sight"

const ATTACK_MODE_NORMAL: String = "normal"
const ATTACK_MODE_DISADVANTAGE: String = "disadvantage"


static func evaluate_vision_visibility(observer: Dictionary, target: Dictionary, light_level: String) -> Dictionary:
	var clean_light_level: String = light_level.strip_edges().to_lower()
	if clean_light_level != LIGHT_BRIGHT \
			and clean_light_level != LIGHT_DIM \
			and clean_light_level != LIGHT_DARKNESS \
			and clean_light_level != LIGHT_MAGICAL_DARKNESS:
		clean_light_level = LIGHT_BRIGHT

	var distance_ft: int = _estimate_distance_ft(observer, target)
	var vision_profile: Dictionary = _build_vision_profile(observer)
	var has_blindsight: bool = int(vision_profile.get("blindsight_ft", 0)) >= distance_ft
	var has_truesight: bool = int(vision_profile.get("truesight_ft", 0)) >= distance_ft
	var has_devils_sight: bool = int(vision_profile.get("devils_sight_ft", 0)) >= distance_ft
	var has_darkvision: bool = int(vision_profile.get("darkvision_ft", 0)) >= distance_ft

	var can_see: bool = true
	var heavily_obscured: bool = false
	match clean_light_level:
		LIGHT_BRIGHT:
			can_see = true
		LIGHT_DIM:
			can_see = true
		LIGHT_DARKNESS:
			if has_blindsight or has_truesight or has_devils_sight or has_darkvision:
				can_see = true
			else:
				can_see = false
				heavily_obscured = true
		LIGHT_MAGICAL_DARKNESS:
			if has_blindsight or has_truesight or has_devils_sight:
				can_see = true
			else:
				can_see = false
				heavily_obscured = true
		_:
			can_see = true

	var attack_mode: String = ATTACK_MODE_NORMAL if can_see else ATTACK_MODE_DISADVANTAGE
	var resolved_vision: String = VISION_NORMAL
	if has_devils_sight:
		resolved_vision = VISION_DEVILS_SIGHT
	elif has_truesight:
		resolved_vision = VISION_TRUESIGHT
	elif has_blindsight:
		resolved_vision = VISION_BLINDSIGHT
	elif has_darkvision:
		resolved_vision = VISION_DARKVISION

	return {
		"can_see": can_see,
		"attack_mode": attack_mode,
		"heavily_obscured": heavily_obscured,
		"resolved_vision": resolved_vision,
		"distance_ft": distance_ft,
		"light_level": clean_light_level,
	}


static func _build_vision_profile(observer: Dictionary) -> Dictionary:
	var char_data: Dictionary = observer.get("character_data", {}) as Dictionary
	var darkvision_ft: int = maxi(0, int(observer.get("darkvision_ft", 0)))
	var blindsight_ft: int = maxi(0, int(observer.get("blindsight_ft", 0)))
	var truesight_ft: int = maxi(0, int(observer.get("truesight_ft", 0)))
	var devils_sight_ft: int = maxi(0, int(observer.get("devils_sight_ft", 0)))
	if darkvision_ft <= 0:
		darkvision_ft = maxi(0, int(char_data.get("darkvision_ft", 0)))
	if blindsight_ft <= 0:
		blindsight_ft = maxi(0, int(char_data.get("blindsight_ft", 0)))
	if truesight_ft <= 0:
		truesight_ft = maxi(0, int(char_data.get("truesight_ft", 0)))
	if devils_sight_ft <= 0:
		devils_sight_ft = maxi(0, int(char_data.get("devils_sight_ft", 0)))
	var vision_type: String = str(observer.get("vision_type", VISION_NORMAL)).strip_edges().to_lower()
	var vision_types: Array[String] = _extract_string_array(observer.get("vision_types", []))
	if vision_type == VISION_NORMAL:
		vision_type = str(char_data.get("vision_type", VISION_NORMAL)).strip_edges().to_lower()
	if vision_types.is_empty():
		vision_types = _extract_string_array(char_data.get("vision_types", []))

	if vision_type == VISION_DARKVISION and darkvision_ft <= 0:
		darkvision_ft = maxi(60, int(observer.get("vision_ft", 60)))
	elif vision_type == VISION_BLINDSIGHT and blindsight_ft <= 0:
		blindsight_ft = maxi(10, int(observer.get("vision_ft", 10)))
	elif vision_type == VISION_TRUESIGHT and truesight_ft <= 0:
		truesight_ft = maxi(60, int(observer.get("vision_ft", 60)))
	elif vision_type == VISION_DEVILS_SIGHT and devils_sight_ft <= 0:
		devils_sight_ft = maxi(120, int(observer.get("vision_ft", 120)))

	if vision_types.has(VISION_DARKVISION) and darkvision_ft <= 0:
		darkvision_ft = maxi(60, int(observer.get("vision_ft", 60)))
	if vision_types.has(VISION_BLINDSIGHT) and blindsight_ft <= 0:
		blindsight_ft = maxi(10, int(observer.get("vision_ft", 10)))
	if vision_types.has(VISION_TRUESIGHT) and truesight_ft <= 0:
		truesight_ft = maxi(60, int(observer.get("vision_ft", 60)))
	if vision_types.has(VISION_DEVILS_SIGHT) and devils_sight_ft <= 0:
		devils_sight_ft = maxi(120, int(observer.get("vision_ft", 120)))

	return {
		"darkvision_ft": darkvision_ft,
		"blindsight_ft": blindsight_ft,
		"truesight_ft": truesight_ft,
		"devils_sight_ft": devils_sight_ft,
	}


static func _estimate_distance_ft(a: Dictionary, b: Dictionary) -> int:
	var grid_a: Vector2i = _extract_grid(a)
	var grid_b: Vector2i = _extract_grid(b)
	var horizontal_tiles: int = maxi(absi(grid_a.x - grid_b.x), absi(grid_a.y - grid_b.y))
	var horizontal_ft: int = horizontal_tiles * FEET_PER_TILE
	var elev_a: int = int(a.get("elevation_ft", 0))
	var elev_b: int = int(b.get("elevation_ft", 0))
	var vertical_ft: int = absi(elev_a - elev_b)
	if vertical_ft <= 0:
		return horizontal_ft
	return int(round(sqrt(float(horizontal_ft * horizontal_ft + vertical_ft * vertical_ft))))


static func _extract_grid(actor: Dictionary) -> Vector2i:
	if actor.has("grid_pos") and actor["grid_pos"] is Vector2i:
		return actor["grid_pos"] as Vector2i
	if actor.has("grid_x") and actor.has("grid_y"):
		return Vector2i(int(actor.get("grid_x", 0)), int(actor.get("grid_y", 0)))
	return Vector2i.ZERO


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
