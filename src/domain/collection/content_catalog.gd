extends RefCounted
## Shared content definitions. No clocks, RNG or persistence here.
const ITEMS_PATH := "res://data/items/catalogue.json"
const MISSIONS_PATH := "res://data/missions/catalogue.json"
const EVENTS_PATH := "res://data/events/catalogue.json"

static var _definitions: Dictionary = {}

static func _file(path: String) -> Dictionary:
	if not _definitions.has(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and parsed.get("version", 0) == 1:
			_definitions[path] = _exact_config_numbers(parsed)
		else:
			push_error("Missing or invalid Looted content config: " + path)
			return {}
	return _definitions[path]

static func items() -> Dictionary:
	return _file(ITEMS_PATH).get("items", {}).duplicate(true)

static func item(id: String) -> Dictionary:
	return _file(ITEMS_PATH).get("items", {}).get(id, {}).duplicate(true)

static func sets() -> Dictionary:
	return _file(ITEMS_PATH).get("sets", {}).duplicate(true)

static func set_definition(id: String) -> Dictionary:
	return _file(ITEMS_PATH).get("sets", {}).get(id, {}).duplicate(true)

static func shop() -> Dictionary:
	return _file(ITEMS_PATH).get("shop", {}).duplicate(true)

static func missions() -> Dictionary:
	return _file(MISSIONS_PATH).get("missions", {}).duplicate(true)

static func events() -> Dictionary:
	return _file(EVENTS_PATH).duplicate(true)

## Godot's JSON reader represents JSON numbers as floats; wallet rewards require true ints.
## Preserve anything fractional and avoid converting numbers outside exactly representable range.
static func _exact_config_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		for key in value:
			value[key] = _exact_config_numbers(value[key])
	elif value is Array:
		for index in range(value.size()):
			value[index] = _exact_config_numbers(value[index])
	elif value is float:
		if is_finite(value) and absf(value) <= 9007199254740991.0 and value == floorf(value):
			return int(value)
	return value
