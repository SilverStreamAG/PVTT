extends Node

const CLASSES_PATH: String = "res://data/rules_5r/classes.json"
const SUBCLASSES_PATH: String = "res://data/rules_5r/subclasses.json"
const SPECIES_PATH: String = "res://data/rules_5r/species.json"
const BACKGROUNDS_PATH: String = "res://data/rules_5r/backgrounds.json"
const FEATS_PATH: String = "res://data/rules_5r/feats.json"
const FEATURES_PATH: String = "res://data/rules_5r/features.json"
const WEAPONS_PATH: String = "res://data/rules_5r/weapons.json"
const ARMORS_PATH: String = "res://data/rules_5r/armors.json"
const SPELLS_PATH: String = "res://data/rules_5r/spells.json"
const MONSTERS_PATH: String = "res://data/rules_5r/monsters.json"
const I18N_ZH_PATH: String = "res://data/rules_5r/i18n_zh.json"

const FULL_CASTER_SLOTS: Array[Dictionary] = [
	{},
	{"1": 2},
	{"1": 3},
	{"1": 4, "2": 2},
	{"1": 4, "2": 3},
	{"1": 4, "2": 3, "3": 2},
	{"1": 4, "2": 3, "3": 3},
	{"1": 4, "2": 3, "3": 3, "4": 1},
	{"1": 4, "2": 3, "3": 3, "4": 2},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1, "7": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1, "7": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1, "7": 1, "8": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1, "7": 1, "8": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2, "6": 1, "7": 1, "8": 1, "9": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 3, "6": 1, "7": 1, "8": 1, "9": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 3, "6": 2, "7": 1, "8": 1, "9": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 3, "6": 2, "7": 2, "8": 1, "9": 1},
]

const HALF_CASTER_SLOTS: Array[Dictionary] = [
	{},
	{},
	{"1": 2},
	{"1": 3},
	{"1": 3},
	{"1": 4, "2": 2},
	{"1": 4, "2": 2},
	{"1": 4, "2": 3},
	{"1": 4, "2": 3},
	{"1": 4, "2": 3, "3": 2},
	{"1": 4, "2": 3, "3": 2},
	{"1": 4, "2": 3, "3": 3},
	{"1": 4, "2": 3, "3": 3},
	{"1": 4, "2": 3, "3": 3, "4": 1},
	{"1": 4, "2": 3, "3": 3, "4": 1},
	{"1": 4, "2": 3, "3": 3, "4": 2},
	{"1": 4, "2": 3, "3": 3, "4": 2},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 1},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2},
	{"1": 4, "2": 3, "3": 3, "4": 3, "5": 2},
]

const PACT_CASTER_SLOTS: Array[Dictionary] = [
	{},
	{"slot_level": 1, "slots": 1},
	{"slot_level": 1, "slots": 2},
	{"slot_level": 2, "slots": 2},
	{"slot_level": 2, "slots": 2},
	{"slot_level": 3, "slots": 2},
	{"slot_level": 3, "slots": 2},
	{"slot_level": 4, "slots": 2},
	{"slot_level": 4, "slots": 2},
	{"slot_level": 5, "slots": 2},
	{"slot_level": 5, "slots": 2},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 3},
	{"slot_level": 5, "slots": 4},
	{"slot_level": 5, "slots": 4},
	{"slot_level": 5, "slots": 4},
	{"slot_level": 5, "slots": 4},
]

var _classes: Array[Dictionary] = []
var _classes_by_id: Dictionary = {}
var _subclasses: Array[Dictionary] = []
var _subclasses_by_id: Dictionary = {}
var _species: Array[Dictionary] = []
var _species_by_id: Dictionary = {}
var _backgrounds: Array[Dictionary] = []
var _backgrounds_by_id: Dictionary = {}
var _feats: Array[Dictionary] = []
var _feats_by_id: Dictionary = {}
var _features: Array[Dictionary] = []
var _features_by_id: Dictionary = {}
var _weapons: Array[Dictionary] = []
var _weapons_by_id: Dictionary = {}
var _armors: Array[Dictionary] = []
var _armors_by_id: Dictionary = {}
var _spells: Array[Dictionary] = []
var _spells_by_id: Dictionary = {}
var _monsters: Array[Dictionary] = []
var _monsters_by_id: Dictionary = {}
var _i18n_zh: Dictionary = {}


func _ready() -> void:
	_i18n_zh = _load_json_dict(I18N_ZH_PATH)
	reload()


func reload() -> void:
	_i18n_zh = _load_json_dict(I18N_ZH_PATH)
	_classes = _load_json_array(CLASSES_PATH)
	_classes_by_id = _index_by_id(_classes)

	_subclasses = _load_json_array(SUBCLASSES_PATH)
	_subclasses_by_id = _index_by_id(_subclasses)

	_species = _load_json_array(SPECIES_PATH)
	_species_by_id = _index_by_id(_species)

	_backgrounds = _load_json_array(BACKGROUNDS_PATH)
	_backgrounds_by_id = _index_by_id(_backgrounds)

	_feats = _load_json_array(FEATS_PATH)
	_feats_by_id = _index_by_id(_feats)

	_features = _load_json_array(FEATURES_PATH)
	_features_by_id = _index_by_id(_features)

	_weapons = _load_json_array(WEAPONS_PATH)
	_weapons_by_id = _index_by_id(_weapons)

	_armors = _load_json_array(ARMORS_PATH)
	_armors_by_id = _index_by_id(_armors)

	_spells = _load_json_array(SPELLS_PATH)
	_spells_by_id = _index_by_id(_spells)

	_monsters = _load_json_array(MONSTERS_PATH)
	_monsters_by_id = _index_by_id(_monsters)


func get_zh_name(category: String, id_or_key: String, fallback: String = "") -> String:
	var key: String = id_or_key.strip_edges().to_lower()
	var fallback_text: String = fallback if not fallback.is_empty() else id_or_key
	if key.is_empty():
		return fallback_text

	var category_key: String = category.strip_edges().to_lower()
	if not category_key.is_empty():
		var direct: String = _lookup_i18n_entry(category_key, key)
		return direct if not direct.is_empty() else fallback_text

	for cat_var: Variant in _i18n_zh.keys():
		var cat_key: String = str(cat_var).strip_edges().to_lower()
		var translated: String = _lookup_i18n_entry(cat_key, key)
		if not translated.is_empty():
			return translated
	return fallback_text


func get_display_name(entry: Dictionary, category: String = "") -> String:
	var zh_name: String = str(entry.get("name_zh", "")).strip_edges()
	if not zh_name.is_empty():
		return zh_name

	var entry_id: String = str(entry.get("id", "")).strip_edges().to_lower()
	if not entry_id.is_empty():
		var translated: String = get_zh_name(category, entry_id, "")
		if not translated.is_empty() and translated != entry_id:
			return translated

	var en_name: String = str(entry.get("name", "")).strip_edges()
	if not en_name.is_empty():
		return en_name
	if not entry_id.is_empty():
		return get_zh_name(category, entry_id, entry_id)
	return ""


func get_class_data(id: String) -> Dictionary:
	return _get_by_id(_classes_by_id, id)


func get_all_classes() -> Array[Dictionary]:
	return _clone_array(_classes)


func get_all_species() -> Array[Dictionary]:
	return _clone_array(_species)


func get_all_backgrounds() -> Array[Dictionary]:
	return _clone_array(_backgrounds)


func get_all_weapons() -> Array[Dictionary]:
	return _clone_array(_weapons)


func get_all_armors() -> Array[Dictionary]:
	return _clone_array(_armors)


func get_subclass_data(id: String) -> Dictionary:
	return _get_by_id(_subclasses_by_id, id)


func get_subclasses_for_class(class_id: String) -> Array[Dictionary]:
	var key: String = class_id.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for entry: Dictionary in _subclasses:
		if str(entry.get("class_id", "")).strip_edges().to_lower() == key:
			out.append(entry.duplicate(true))
	return out


func get_species(id: String) -> Dictionary:
	return _get_by_id(_species_by_id, id)


func get_background(id: String) -> Dictionary:
	return _get_by_id(_backgrounds_by_id, id)


func get_feat(id: String) -> Dictionary:
	return _get_by_id(_feats_by_id, id)


func get_feats_by_category(cat: String) -> Array[Dictionary]:
	var key: String = cat.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for entry: Dictionary in _feats:
		if str(entry.get("category", "")).strip_edges().to_lower() == key:
			out.append(entry.duplicate(true))
	return out


func get_feature(id: String) -> Dictionary:
	return _get_by_id(_features_by_id, id)


func get_weapon(id: String) -> Dictionary:
	return _get_by_id(_weapons_by_id, id)


func get_armor(id: String) -> Dictionary:
	return _get_by_id(_armors_by_id, id)


func get_spell(id: String) -> Dictionary:
	return _get_by_id(_spells_by_id, id)


func search_spells(level: int = -1, class_id: String = "", school: String = "", query: String = "") -> Array[Dictionary]:
	var class_key: String = class_id.strip_edges().to_lower()
	var school_key: String = school.strip_edges().to_lower()
	var query_key: String = query.strip_edges().to_lower()
	var out: Array[Dictionary] = []

	for spell: Dictionary in _spells:
		if level >= 0 and int(spell.get("level", -999)) != level:
			continue
		if not class_key.is_empty():
			var class_match: bool = false
			var cls: Array = spell.get("classes", []) as Array
			if cls.is_empty():
				class_match = true
			for item: Variant in cls:
				if str(item).strip_edges().to_lower() == class_key:
					class_match = true
					break
			if not class_match:
				continue
		if not school_key.is_empty() and str(spell.get("school", "")).strip_edges().to_lower() != school_key:
			continue
		if not query_key.is_empty():
			var hay: String = "%s %s %s %s" % [
				str(spell.get("id", "")),
				str(spell.get("name", "")),
				str(spell.get("name_zh", "")),
				str(spell.get("summary", "")),
			]
			if not hay.to_lower().contains(query_key):
				continue
		out.append(spell.duplicate(true))

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var la: int = int(a.get("level", 0))
		var lb: int = int(b.get("level", 0))
		if la == lb:
			return str(a.get("id", "")) < str(b.get("id", ""))
		return la < lb
	)
	return out


func get_monster(id: String) -> Dictionary:
	return _get_by_id(_monsters_by_id, id)


func search_monsters(max_cr: float = 30.0, creature_type: String = "", query: String = "") -> Array[Dictionary]:
	var type_key: String = creature_type.strip_edges().to_lower()
	var query_key: String = query.strip_edges().to_lower()
	var out: Array[Dictionary] = []

	for monster: Dictionary in _monsters:
		var cr_val: float = _to_float(monster.get("cr", 0.0))
		if cr_val > max_cr + 0.0001:
			continue
		if not type_key.is_empty():
			var ctype: String = str(monster.get("creature_type", "")).to_lower()
			if ctype != type_key:
				continue
		if not query_key.is_empty():
			var hay: String = "%s %s %s" % [
				str(monster.get("id", "")),
				str(monster.get("name", "")),
				str(monster.get("creature_type", "")),
			]
			if not hay.to_lower().contains(query_key):
				continue
		out.append(monster.duplicate(true))

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: float = _to_float(a.get("cr", 0.0))
		var cb: float = _to_float(b.get("cr", 0.0))
		if absf(ca - cb) < 0.0001:
			return str(a.get("id", "")) < str(b.get("id", ""))
		return ca < cb
	)
	return out


func get_proficiency_bonus(level: int) -> int:
	var lv: int = clampi(level, 1, 20)
	if lv <= 4:
		return 2
	if lv <= 8:
		return 3
	if lv <= 12:
		return 4
	if lv <= 16:
		return 5
	return 6


func get_spell_slots_for_class_level(class_id: String, level: int) -> Dictionary:
	var lv: int = clampi(level, 1, 20)
	var class_data: Dictionary = get_class_data(class_id)
	if class_data.is_empty():
		return {}
	var progression: String = str(class_data.get("spellcasting_progression", "none")).strip_edges().to_lower()

	match progression:
		"full":
			return (FULL_CASTER_SLOTS[lv] as Dictionary).duplicate(true)
		"half":
			return (HALF_CASTER_SLOTS[lv] as Dictionary).duplicate(true)
		"pact":
			var pact: Dictionary = (PACT_CASTER_SLOTS[lv] as Dictionary).duplicate(true)
			return {
				"pact_slots": int(pact.get("slots", 0)),
				"pact_slot_level": int(pact.get("slot_level", 0)),
			}
		_:
			return {}


func compute_armor_ac(
	armor_id: String,
	has_shield: bool,
	dex_mod: int,
	con_mod: int = 0,
	wis_mod: int = 0,
	class_id: String = "",
	feats: Array[String] = []
) -> int:
	var armor_key: String = armor_id.strip_edges().to_lower()
	var class_key: String = class_id.strip_edges().to_lower()
	var armor: Dictionary = get_armor(armor_key)
	var shield_bonus: int = 2 if (has_shield or armor_key == "shield") else 0
	var body_armor_present: bool = not armor_key.is_empty() and armor_key != "unarmored" and armor_key != "none" and armor_key != "shield"
	var base_ac: int = 10

	if body_armor_present and not armor.is_empty():
		base_ac = int(armor.get("base_ac", 10))
		var dex_cap: int = int(armor.get("dex_cap", 0))
		if dex_cap < 0:
			base_ac += dex_mod
		elif dex_cap > 0:
			base_ac += mini(dex_mod, dex_cap)
	else:
		if class_key == "barbarian":
			base_ac = 10 + dex_mod + con_mod
		elif class_key == "monk":
			base_ac = 10 + dex_mod + wis_mod
		else:
			base_ac = 10 + dex_mod

	var has_defense_style: bool = false
	for feat_id: String in feats:
		var key: String = feat_id.strip_edges().to_lower()
		if key == "fighting_style_defense" or key == "defense_fighting_style" or key == "defense":
			has_defense_style = true
			break

	if has_defense_style and body_armor_present:
		base_ac += 1

	return base_ac + shield_bonus


func _load_json_array(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		push_warning("Compendium5r: file not found: %s" % path)
		return out
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_warning("Compendium5r: expected array in %s" % path)
		return out
	for item: Variant in parsed as Array:
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("Compendium5r: file not found: %s" % path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Compendium5r: expected dictionary in %s" % path)
		return {}
	return (parsed as Dictionary).duplicate(true)


func _lookup_i18n_entry(category_key: String, key: String) -> String:
	if not _i18n_zh.has(category_key):
		return ""
	var category_raw: Variant = _i18n_zh[category_key]
	if typeof(category_raw) != TYPE_DICTIONARY:
		return ""
	var category_dict: Dictionary = category_raw as Dictionary
	if not category_dict.has(key):
		return ""
	return str(category_dict.get(key, "")).strip_edges()


func _index_by_id(items: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for item: Dictionary in items:
		var id: String = str(item.get("id", "")).strip_edges().to_lower()
		if not id.is_empty():
			out[id] = item
	return out


func _get_by_id(index: Dictionary, id: String) -> Dictionary:
	var key: String = id.strip_edges().to_lower()
	if index.has(key):
		return (index[key] as Dictionary).duplicate(true)
	return {}


func _clone_array(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in items:
		out.append(item.duplicate(true))
	return out


func _to_float(val: Variant) -> float:
	match typeof(val):
		TYPE_FLOAT:
			return float(val)
		TYPE_INT:
			return float(val)
		TYPE_STRING:
			var text: String = str(val).strip_edges()
			if text.contains("/"):
				var parts: PackedStringArray = text.split("/")
				if parts.size() == 2:
					var a: float = float(parts[0].to_float())
					var b: float = float(parts[1].to_float())
					if absf(b) > 0.00001:
						return a / b
			return text.to_float()
		_:
			return 0.0
