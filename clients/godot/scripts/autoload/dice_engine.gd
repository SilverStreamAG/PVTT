extends Node

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _token_regex: RegEx = RegEx.new()


func _ready() -> void:
	_rng.randomize()
	_token_regex.compile("([+-]?)(\\d*d\\d+|\\d+)")


func set_rng(rng: RandomNumberGenerator) -> void:
	if rng != null:
		_rng = rng


func roll(formula: String, mode: String = "normal", roller: String = "", label: String = "") -> Dictionary:
	if _token_regex.get_pattern().is_empty():
		_token_regex.compile("([+-]?)(\\d*d\\d+|\\d+)")

	var normalized_mode: String = mode.strip_edges().to_lower()
	if normalized_mode != "advantage" and normalized_mode != "disadvantage":
		normalized_mode = "normal"

	var clean_formula: String = formula.replace(" ", "").to_lower()
	var matches: Array[RegExMatch] = _token_regex.search_all(clean_formula)

	var total: int = 0
	var breakdown_parts: PackedStringArray = PackedStringArray()
	var is_crit: bool = false
	var is_fumble: bool = false
	var checked_first_d20: bool = false

	for m: RegExMatch in matches:
		var sign_str: String = m.get_string(1)
		var term: String = m.get_string(2)
		var sign_val: int = -1 if sign_str == "-" else 1
		var prefix: String = ""
		if breakdown_parts.size() > 0:
			prefix = "-" if sign_val < 0 else "+"
		elif sign_val < 0:
			prefix = "-"

		if term.contains("d"):
			var parts: PackedStringArray = term.split("d")
			var count: int = 1 if parts[0].is_empty() else int(parts[0])
			var sides: int = int(parts[1])
			if count <= 0 or sides <= 0:
				continue

			var rolls: PackedStringArray = PackedStringArray()
			var term_sum: int = 0

			for i: int in range(count):
				if sides == 20 and not checked_first_d20:
					checked_first_d20 = true
					var chosen: int = 0
					if normalized_mode == "advantage":
						var r1: int = _rng.randi_range(1, 20)
						var r2: int = _rng.randi_range(1, 20)
						chosen = maxi(r1, r2)
						rolls.append("adv(%d,%d)->%d" % [r1, r2, chosen])
					elif normalized_mode == "disadvantage":
						var r1: int = _rng.randi_range(1, 20)
						var r2: int = _rng.randi_range(1, 20)
						chosen = mini(r1, r2)
						rolls.append("dis(%d,%d)->%d" % [r1, r2, chosen])
					else:
						chosen = _rng.randi_range(1, 20)
						rolls.append(str(chosen))

					if chosen == 20:
						is_crit = true
					elif chosen == 1:
						is_fumble = true
					term_sum += chosen
				else:
					var r: int = _rng.randi_range(1, sides)
					rolls.append(str(r))
					term_sum += r

			total += sign_val * term_sum
			breakdown_parts.append("%s[%s]" % [prefix, ",".join(rolls)])
		else:
			var flat_val: int = int(term)
			total += sign_val * flat_val
			breakdown_parts.append("%s%d" % [prefix, flat_val])

	return {
		"total": total,
		"breakdown": "".join(breakdown_parts),
		"is_crit": is_crit,
		"is_fumble": is_fumble,
		"roller": roller,
		"label": label,
		"formula": formula,
		"mode": normalized_mode,
	}
