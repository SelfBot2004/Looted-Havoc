extends SceneTree
## Isolated fresh save. Covers rendering of empty and nonempty search,
## switching pages, framed populated art, plain text fallback and large text.
const POSTER := "res://calibration/runtime/items/card_01_01.png"
const FRAME := "res://assets/ui/collection/card_frame_common.svg"
var app: Control
var count := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, key: String) -> void:
	count += 1
	if not ok:
		failures.append(key)

func _all(node: Node, kind: String) -> Array:
	var results: Array = [node] if node.is_class(kind) else []
	for child: Node in node.get_children():
		results.append_array(_all(child, kind))
	return results

func _button(name: String) -> Button:
	for button: Button in _all(app, "Button"):
		if button.text == name:
			return button
	return null

func _label(name: String) -> bool:
	for label: Label in _all(app, "Label"):
		if label.text == name:
			return true
	return false

func _texture(path: String, node: Node) -> TextureRect:
	for t: TextureRect in _all(node, "TextureRect"):
		if t.texture != null and t.texture.resource_path == path:
			return t
	return null

func _step() -> void:
	for _frame: int in range(3):
		await process_frame

func _scale(store: Node, value: float) -> bool:
	var settings: Dictionary = store.call("submit", {
		"type":"UpdateSettings","id":"collection-scale-%s" % value,"expected_revision":store.call("revision"),
		"payload":{"accessibility":{"font_scale":value}}})
	return bool(settings.get("ok", false))

func _pager(physical: Vector2i, scale: float) -> void:
	var prev := _button("Previous")
	var next := _button("Next")
	_expect(prev != null and next != null, "pager exists")
	if prev == null or next == null:
		return
	var pixel := root.get_stretch_transform().get_scale()
	_expect(prev.disabled and not next.disabled and prev.accessibility_name == "Previous items" and next.accessibility_name == "Next items", "first pager states and full accessible names")
	for b: Button in [prev, next]:
		var style := b.get_theme_stylebox("normal")
		var room: float = b.size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
		var ink_width := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		_expect(b.size.y * pixel.y >= 47.99 and b.size.x * pixel.x >= 47.99 and ink_width <= room, "48px pager target and no truncation %s at %s/%s" % [b.text,physical,scale])
	_expect(absf(prev.position.y-next.position.y) < 1 and prev.position.x < next.position.x, "Compact pager flows horizontally")
	next.pressed.emit()
	await _step()
	_expect(int(app.get_meta("item_offset",0)) == 24 and not _button("Previous").disabled, "Next loads nonempty second page")
	var body: VBoxContainer = app.get("body")
	_expect(body.get_child_count() > 2, "Second page shows actual item/collection rows")
	_button("Previous").pressed.emit()
	await _step()
	_expect(int(app.get_meta("item_offset",0)) == 0 and _button("Previous").disabled, "Previous restores first page")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var physical := Vector2i(360, 780)
	if args.size() >= 2:
		physical = Vector2i(int(args[0]),int(args[1]))
	root.size = physical
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _step()
	var store := root.get_node("GameStore")
	app.call("_start_playing")
	var body: VBoxContainer = app.get("body")
	for value: float in [1.0,1.8]:
		_expect(_scale(store,value),"Text setting applied")
		app.call("_go", "Home")
		app.call("_draw")
		await _step()
		var spin := _button("Spin")
		var scroll: ScrollContainer = app.get("scroll")
		_expect(spin != null and scroll.get_global_rect().encloses(spin.get_global_rect()), "Fresh Spin visible without scrolling at %s/%s" % [physical,value])
		app.remove_meta("collection_filter")
		app.set_meta("item_offset",0)
		app.call("_go", "Collection")
		await _step()
		_expect(body.get_child_count() > 2 and not _label("No matching items"), "Default Collection renders populated rows, not just pager")
		await _pager(physical,value)
	var before: int = store.call("revision")
	_button("Search & filter").pressed.emit()
	var options := _all(app, "OptionButton")
	_expect(options.size() == 2,"Found category and sort callbacks")
	if options.size() == 2:
		(options[0] as OptionButton).item_selected.emit(1)
		_expect((app.get_meta("collection_filter",{}) as Dictionary).get("type") == "card", "Card category selected")
		var sorting := _all(app,"OptionButton")
		(sorting[1] as OptionButton).item_selected.emit(1)
		_expect((app.get_meta("collection_filter",{}) as Dictionary).get("sort") == "rarity", "Rarity sort selected")
	var input: LineEdit = _all(app,"LineEdit")[0]
	input.text = "  FlInT  "
	input.text_submitted.emit(input.text)
	_expect((app.get_meta("collection_filter",{}) as Dictionary).get("query") == "FlInT", "Query trims whitespace")
	_button("Hide filters").pressed.emit()
	await _step()
	_expect(_label("Flint"), "Case-insensitive search finds item")
	var poster := _texture(POSTER, app)
	_expect(poster != null and poster.get_meta("calibration_key","") == "items/card_01_01.png", "Exact Flint poster mounted, with canonical metadata")
	if poster != null:
		var frame := _texture(FRAME, poster.get_parent())
		_expect(frame != null and frame.get_parent() == poster.get_parent(), "Common rarity frame surrounds real poster")
		var scroller: ScrollContainer = app.get("scroll")
		scroller.ensure_control_visible(poster.get_parent())
		await _step()
		_expect(scroller.get_global_rect().encloses(poster.get_global_rect()) and poster.size.x > 0 and poster.is_visible_in_tree(), "Exact poster visible in game viewport")
		if args.size() >= 3:
			await RenderingServer.frame_post_draw
			var captured := root.get_texture().get_image()
			_expect(captured.save_png(args[2]) == OK, "Captured real viewport")
	_button("Search & filter").pressed.emit()
	input = _all(app,"LineEdit")[0]
	input.text = "porcelain"
	input.text_submitted.emit(input.text)
	_expect(_label("Porcelain") and _texture("res://calibration/runtime/items/card_06_03.png",app) == null, "Unillustrated card uses text fallback")
	input = _all(app,"LineEdit")[0]
	input.text = "NoSuchItemXY"
	input.text_submitted.emit(input.text)
	_expect(_label("No matching items"), "Unmatched search has empty state")
	_button("Clear filters").pressed.emit()
	await _step()
	_expect((app.get_meta("collection_filter",{}) as Dictionary).is_empty() and body.get_child_count()>2, "Clear returns populated default")
	_expect(int(store.call("revision")) == before, "Filtering and paging do not mutate gameplay progress")
	for issue: String in failures:
		push_error(issue)
	print("COLLECTION_ART_REGRESSION %d/%d at %s" % [count - failures.size(),count,physical])
	quit(1 if not failures.is_empty() else 0)
