extends RefCounted
## Presentation helpers only: no state mutation and graceful missing-art fallback.
const BASE := "res://assets/ui/"

static func texture(file: String) -> Texture2D:
	var path := BASE + file + ".svg"
	return ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path, "Texture2D") else null

static func skin(file: String, slice: Vector2, pad: Vector2, center: bool = true) -> StyleBoxTexture:
	var t := texture(file)
	if t == null:
		return null
	var box := StyleBoxTexture.new()
	box.texture = t
	box.draw_center = center
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var x_axis := side == SIDE_LEFT or side == SIDE_RIGHT
		box.set_texture_margin(side, slice.x if x_axis else slice.y)
		box.set_content_margin(side, pad.x if x_axis else pad.y)
	return box

static func button(target: Button, tone: String) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var box := skin("buttons/%s_%s" % [tone, state], Vector2(32,30), Vector2(14,9))
		if box != null:
			target.add_theme_stylebox_override(state, box)
	var focus := skin("buttons/focus-ring", Vector2(32,30), Vector2(14,9), false)
	if focus != null:
		target.add_theme_stylebox_override("focus", focus)
	var dark := tone == "parchment"
	var label := Color("#432815") if dark else Color("#fff8db")
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, label)
	target.add_theme_color_override("font_disabled_color", Color("#392c1c"))
	target.add_theme_color_override("font_outline_color", Color("#173e07") if tone == "green" else Color("#23284c"))
	target.add_theme_constant_override("outline_size", 0 if dark or target.disabled else 4)

static func framed_card(parent: Control, asset: TextureRect, rarity: String) -> void:
	var known := ["common", "uncommon", "rare", "epic", "legendary"]
	var frame := texture("collection/card_frame_" + (rarity if rarity in known else "common"))
	if frame == null:
		parent.add_child(asset)
		return
	var row := CenterContainer.new()
	parent.add_child(row)
	var plate := Control.new()
	plate.custom_minimum_size = Vector2(126,192)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(plate)
	plate.add_child(asset)
	asset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	asset.offset_left = 12
	asset.offset_right = -12
	asset.offset_top = 14
	asset.offset_bottom = -24
	var overlay := TextureRect.new()
	overlay.texture = frame
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Decorative texture only. Live status text remains the accessible source.
static func marker(file: String, logical_size: float, role: String = "") -> TextureRect:
	var t := texture(file)
	if t == null:
		return null
	var icon := TextureRect.new()
	icon.texture = t
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(logical_size, logical_size)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not role.is_empty():
		icon.set_meta("ui_illustration", role)
	return icon
