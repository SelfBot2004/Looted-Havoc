extends RefCounted
const BASE := "res://calibration/runtime/"
const MANIFEST := "res://calibration/manifest.json"
static var _paths: Dictionary = {}
static var _indexed := false

static func _path(id: String) -> String:
	if not _indexed:
		_indexed = true
		if FileAccess.file_exists(MANIFEST):
			var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
			if doc is Dictionary:
				for record: Variant in doc.get("records", []):
					if not record is Dictionary or record.get("status") != "REVIEWED":
						continue
					var rel := str(record.get("path", ""))
					if rel.is_empty() or rel.contains("..") or rel.begins_with("/") or rel.contains(":"):
						continue
					_paths[str(record.get("id", ""))] = rel
					for alias: Variant in record.get("aliases", []):
						_paths[str(alias)] = rel
	return str(_paths.get(id, ""))

static func add_id(parent: Control, id: String, px: float, label: String) -> void:
	var t := tile(_path(id), px, label)
	if t != null:
		parent.add_child(t)

static func motifs(parent: Control, ids: PackedStringArray) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for id: String in ids:
		var t := tile(_path(id), 48.0, "World motif: " + id.get_slice("_", 2).capitalize())
		if t != null:
			t.custom_minimum_size.x = 48.0
			row.add_child(t)
	if row.get_child_count() > 0:
		parent.add_child(row)
	else:
		row.free()

const ROLES := ["common","uncommon","rare","premium","scatter","attack","raid","wild","meter"]

static func image(rel: String) -> Texture2D:
	if rel.is_empty():
		return null
	var path := BASE + rel
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D

static func tile(rel: String, px: float, label: String) -> TextureRect:
	var texture := image(rel)
	if texture == null:
		return null
	var t := TextureRect.new()
	t.texture = texture
	t.set_meta("calibration_key", rel)
	t.tooltip_text = label
	t.custom_minimum_size = Vector2(0, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

static func reel(symbol: String) -> TextureRect:
	if symbol not in ROLES:
		return null
	return tile("shared/symbols/%s.png" % symbol, 44.0, symbol.capitalize())

static func opening(body: Control) -> void:
	for path: String in ["brand/emblem.png", "companions/pet_capybara/portrait.png"]:
		var t := tile(path, 80.0, "Calibration preview")
		if t != null:
			body.add_child(t)

static func world(body: Control, world_view: Dictionary) -> bool:
	var id := str(world_view.get("world_id", ""))
	if not str(world_view.get("secret_world_id", "")).is_empty():
		return false
	add_id(body, str(world_view.get("enemy_id", "")), 104.0, str(world_view.get("enemy_label", "Local AI rivals")).capitalize())
	if id != "world_01":
		return false
	var backdrop := tile(_path(id + "/background"), 0.0, "Prehistoric Wilderness")
	var terrain := tile(_path(id + "/terrain"), 0.0, "Settlement terrain")
	if backdrop == null or terrain == null:
		if backdrop != null:
			backdrop.free()
		if terrain != null:
			terrain.free()
		return false
	for row: Dictionary in world_view.get("buildings", []):
		var stage := int(row.get("purchased_stage", 0))
		if stage > 0 and image(_path("%s/stage_%d" % [row.get("id", ""), stage])) == null:
			backdrop.free()
			terrain.free()
			return false
	var board := Control.new()
	board.custom_minimum_size = Vector2(0, 350.0)
	board.clip_contents = true
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(board)
	_place(board, backdrop, Rect2(0.0, 0.0, 1.0, 1.0), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_place(board, terrain, Rect2(0.08, 0.28, 0.84, 0.65), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	var slots := [Vector3(0.321, 0.355, 0.259), Vector3(0.660, 0.355, 0.259),
		Vector3(69.0/360.0, 139.0/206.0, 78.0/360.0), Vector3(178.0/360.0, 139.0/206.0, 78.0/360.0),
		Vector3(290.0/360.0, 139.0/206.0, 78.0/360.0)]
	for index: int in range(slots.size()):
		var building_id := "b_01_%02d" % (index + 1)
		for row: Dictionary in world_view.get("buildings", []):
			if row.get("id") != building_id:
				continue
			var stage := int(row.get("purchased_stage", 0))
			if stage > 0:
				var t := tile(_path("%s/stage_%d" % [building_id, stage]), 0.0, "%s stage %d" % [row.get("name", building_id), stage])
				if t != null:
					_on_plot(terrain, t, slots[index])
			break
	return true

static func _on_plot(terrain: TextureRect, sprite: TextureRect, slot: Vector3) -> void:
	terrain.add_child(sprite)
	var position_sprite := func() -> void:
		var source := terrain.texture.get_size()
		var drawn := source * minf(terrain.size.x / source.x, terrain.size.y / source.y)
		var foot := (terrain.size - drawn) * 0.5 + drawn * Vector2(slot.x, slot.y)
		sprite.size = Vector2.ONE * roundf(drawn.x * slot.z)
		sprite.position = (foot - sprite.size * Vector2(0.5, 1.0)).round()
	terrain.resized.connect(position_sprite)
	position_sprite.call()

static func _place(parent: Control, layer: TextureRect, rect: Rect2, behavior: TextureRect.StretchMode) -> void:
	parent.add_child(layer)
	layer.anchor_left = rect.position.x
	layer.anchor_top = rect.position.y
	layer.anchor_right = rect.end.x
	layer.anchor_bottom = rect.end.y
	layer.stretch_mode = behavior
