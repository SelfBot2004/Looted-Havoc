extends RefCounted
const BASE := "res://calibration/runtime/"
const ROLES := ["common","uncommon","rare","premium","scatter","attack","raid","wild","meter"]

static func image(rel: String) -> Texture2D:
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

static func world(body: Control, world_view: Dictionary) -> void:
	if world_view.get("world_id") != "world_01" or not str(world_view.get("secret_world_id", "")).is_empty():
		return
	var backdrop := tile("world_01/bg.webp", 0.0, "World 1 backdrop preview")
	var terrain := tile("world_01/terrain.png", 0.0, "World 1 terrain preview")
	if backdrop == null or terrain == null:
		return
	var board := Control.new()
	board.custom_minimum_size = Vector2(0, 295.0)
	board.clip_contents = true
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(board)
	_place(board, backdrop, Rect2(0.0, 0.0, 1.0, 1.0), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_place(board, terrain, Rect2(0.08, 0.28, 0.84, 0.65), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	for row: Dictionary in world_view.get("buildings", []):
		if row.get("id") != "b_01_01":
			continue
		var stage: int = int(row.get("purchased_stage", 0))
		if stage in [1,2,3,4,5]:
			var t := tile("world_01/b_01_01/s%02d.png" % stage, 0.0, "Hut stage %s" % stage)
			if t != null:
				_place(board, t, Rect2(0.23, 0.07, 0.24, 0.45), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)

static func _place(parent: Control, layer: TextureRect, rect: Rect2, behavior: TextureRect.StretchMode) -> void:
	parent.add_child(layer)
	layer.anchor_left = rect.position.x
	layer.anchor_top = rect.position.y
	layer.anchor_right = rect.end.x
	layer.anchor_bottom = rect.end.y
	layer.stretch_mode = behavior
