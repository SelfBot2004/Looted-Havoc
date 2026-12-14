extends RefCounted
## Coordinates are relative to each world's aspect-fitted terrain texture.
## Invalid or incomplete entries keep the schematic board available.
const DATA := "res://data/worlds/art_layouts.json"
static var _ready := false
static var _worlds: Dictionary = {}

static func read_world(id: String) -> Dictionary:
	if not _ready:
		_ready = true
		if FileAccess.file_exists(DATA):
			var parser := JSON.new()
			if parser.parse(FileAccess.get_file_as_string(DATA)) == OK and parser.data is Dictionary:
				var doc: Dictionary = parser.data
				if doc.get("version") == 1 and doc.get("worlds") is Dictionary:
					_worlds = doc["worlds"]
	var entry: Variant = _worlds.get(id, {})
	return validate(entry)

static func validate(entry: Variant) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var points: Variant = entry.get("slots")
	var order: Variant = entry.get("draw_order")
	if not points is Array or points.size() != 5 or not order is Array or order.size() != 5:
		return {}
	var positions: Array[Vector3] = []
	var indices: Array[int] = []
	for a: Variant in points:
		if not a is Array or a.size() != 3 or not _unit(a[0]) or not _unit(a[1]) or not _unit(a[2]):
			return {}
		var x := float(a[0])
		var y := float(a[1])
		var width := float(a[2])
		if width < 0.04 or width > 0.40 or x < width * 0.5 or x > 1.0 - width * 0.5 or y < 0.14:
			return {}
		positions.append(Vector3(x,y,width))
	for value: Variant in order:
		if not _unit(value,4.0) or float(value) != floorf(float(value)) or indices.has(int(value)):
			return {}
		indices.append(int(value))
	var output := {"slots":positions, "draw_order":indices, "backdrop_band":Vector2.ZERO}
	var band: Variant = entry.get("backdrop_band")
	if band != null:
		if not band is Array or band.size() != 2 or not _unit(band[0]) or not _unit(band[1]):
			return {}
		if float(band[1]) <= 0.05 or float(band[0]) + float(band[1]) > 1.0:
			return {}
		output["backdrop_band"] = Vector2(float(band[0]),float(band[1]))
	return output

static func _unit(value: Variant, maximum: float = 1.0) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= 0 and float(value) <= maximum
