extends RefCounted
const WorldLayouts = preload("res://src/presentation/world_art_layouts.gd")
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
	if t == null:
		return
	if not id.begins_with("b_") or not id.contains("/stage_"):
		parent.add_child(t)
		return
	# Keep stage card art grouped, with room for its transparent silhouette.
	var inset := PanelContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1b303c")
	style.border_color = Color("#4a5b53")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	inset.add_theme_stylebox_override("panel", style)
	inset.add_child(t)
	parent.add_child(inset)

static func motifs(parent: Control, ids: PackedStringArray, names: PackedStringArray) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i: int in range(ids.size()):
		var name := TranslationServer.translate("World motif: %s") % names[i]
		var t := tile(_path(ids[i]), 48.0, name)
		if t != null:
			t.accessibility_name = name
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
	return _tile_from_texture(texture, rel, px, label)

static func _tile_from_texture(texture: Texture2D, rel: String, px: float, label: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.set_meta("calibration_key", rel)
	t.tooltip_text = label
	t.custom_minimum_size = Vector2(0, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

static func art_tile(id: String, px: float, label: String) -> TextureRect:
	return tile(_path(id), px, label)

static func reel(symbol: String) -> TextureRect:
	if symbol not in ROLES:
		return null
	return tile("shared/symbols/%s.png" % symbol, 44.0, symbol.capitalize())

static func opening(body: Control) -> void:
	for path: String in ["brand/emblem.png", "companions/pet_capybara/portrait.png"]:
		var t := tile(path, 80.0, "Calibration preview")
		if t != null:
			body.add_child(t)

static func world_backdrop(id: String) -> Texture2D:
	return image(_path(id + "/background"))

static func world(body: Control, world_view: Dictionary, art_first: bool = false, scenic_overlay: bool = false, full_bleed: bool = false) -> bool:
	var id := str(world_view.get("world_id", ""))
	if not str(world_view.get("secret_world_id", "")).is_empty():
		return false
	if not art_first:
		add_id(body, str(world_view.get("enemy_id", "")), 104.0, str(world_view.get("enemy_label", "Local AI rivals")).capitalize())
	var layout := WorldLayouts.read_world(id)
	if layout.is_empty():
		return false
	var backdrop := tile(_path(id + "/background"), 0.0, str(world_view.get("name", "World")))
	var terrain := tile(_path(id + "/terrain"), 0.0, "Settlement terrain")
	if backdrop == null or terrain == null:
		if backdrop != null:
			backdrop.free()
		if terrain != null:
			terrain.free()
		return false
	# Keep preflight stage resources alive until their TextureRects own them.
	# No cross-board cache: only the currently purchased stage per plot is retained.
	var stage_textures: Dictionary = {}
	for row: Dictionary in world_view.get("buildings", []):
		var stage := int(row.get("purchased_stage", 0))
		if stage > 0:
			var rel := _path("%s/stage_%d" % [row.get("id", ""), stage])
			var texture := image(rel)
			if texture == null:
				backdrop.free()
				terrain.free()
				return false
			stage_textures[rel] = texture
	var board := Control.new()
	board.custom_minimum_size = Vector2(0, 1084.0 if scenic_overlay else 458.0 if art_first else 350.0)
	board.set_meta("settlement_art_board", id)
	board.clip_contents = true
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(board)
	var band: Vector2 = layout["backdrop_band"]
	if band.y > 0.0:
		_crop_vertically(backdrop, band.x, band.y)
	if full_bleed:
		backdrop.free()
	else:
		_place(board, backdrop, Rect2(0.0, 0.0, 1.0, 1.0), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	var terrain_rect := Rect2(0.025, 0.20, 0.95, 0.57) if scenic_overlay else Rect2(0.025, 0.19, 0.95, 0.77) if art_first else Rect2(0.045, 0.24, 0.91, 0.71)
	_place(board, terrain, terrain_rect, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	var slots: Array[Vector3] = layout["slots"]
	var draw_order: Array[int] = layout["draw_order"]
	for index: int in draw_order:
		var building_id := "b_%s_%02d" % [id.get_slice("_", 1), index + 1]
		for row: Dictionary in world_view.get("buildings", []):
			if row.get("id") != building_id:
				continue
			var stage := int(row.get("purchased_stage", 0))
			if stage > 0:
				var rel := _path("%s/stage_%d" % [building_id, stage])
				var texture: Texture2D = stage_textures.get(rel)
				if texture != null:
					var t := _tile_from_texture(texture, rel, 0.0, "%s stage %d" % [row.get("name", building_id), stage])
					_on_plot(terrain, t, slots[index])
			break
	if full_bleed:
		return true
	# A quiet picture frame closes off the sharp image-to-panel seam.
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = Color("#795e3c")
	edge.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", edge)
	board.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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


# Bridge the illustrated concept to a portrait banner using approved textures.
# Worlds without an approved backdrop retain the normal Machine heading.
static func home_banner(parent: Control, world_id: String) -> void:
	var panorama := tile(_path(world_id + "/background"), 0.0, "World backdrop")
	if panorama == null:
		return
	_crop_vertically(panorama, 0.12, 0.28)
	var panel := Panel.new()
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color("#133354")
	rim.border_color = Color("#edc778")
	rim.set_border_width_all(3)
	rim.set_corner_radius_all(23)
	panel.add_theme_stylebox_override("panel", rim)
	panel.clip_contents = true
	panel.custom_minimum_size.y = 202.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	_place(panel, panorama, Rect2(0.012, 0.025, 0.976, 0.95), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	var pip := tile(_path("pet_capybara/level_1"), 0.0, "Pip the capybara")
	if pip != null:
		_place(panel, pip, Rect2(0.012, 0.06, 0.34, 0.91), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	var emblem := tile(_path("brand/emblem"), 0.0, "Looted: Havoc emblem")
	if emblem != null:
		_place(panel, emblem, Rect2(0.80, 0.095, 0.17, 0.58), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)


static func _crop_vertically(layer: TextureRect, top: float, span: float) -> void:
	var extent := layer.texture.get_size()
	var band := AtlasTexture.new()
	band.atlas = layer.texture
	band.region = Rect2(0, roundf(extent.y * top), extent.x, roundf(extent.y * span))
	band.filter_clip = true
	layer.texture = band
