extends SceneTree
## Isolated portrait QA. Render real scene, use real buttons; never alter campaign state.
var app: Control
var seen := 0
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, name: String) -> void:
	seen += 1
	if not ok:
		errors.append(name)

func _all(root_node: Node, kind: String) -> Array:
	var found: Array = [root_node] if root_node.is_class(kind) else []
	for child: Node in root_node.get_children():
		found.append_array(_all(child, kind))
	return found

func _step() -> void:
	for _i: int in range(4):
		await process_frame

func _proof(dir: String, name: String) -> void:
	if dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image != null and not image.is_empty() and image.save_png(dir.path_join(name + ".png")) == OK, "Captures " + name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1])) if args.size() >= 2 else Vector2i(360,780)
	var shot := args[2] if args.size() >= 3 else ""
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _step()
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var wallet: Dictionary = store.call("snapshot").get("wallet", {})
	var body: VBoxContainer = app.get("body")
	for font_scale: float in [1.0, 1.8]:
		var settings: Dictionary = store.call("submit", {"type":"UpdateSettings","id":"map-font-%s" % font_scale,
			"expected_revision":store.call("revision"),"payload":{"accessibility":{"font_scale":font_scale}}})
		_expect(bool(settings.get("ok",false)), "Text-size setting")
		var before := int(store.call("revision"))
		app.call("_go","Map")
		await _step()
		var row_count := 0
		for card: Control in body.get_children():
			if not card.has_meta("map_row_world_id"):
				continue
			row_count += 1
			var title: Label = _all(card,"Label")[0]
			var state: Label = _all(card,"Label")[1]
			var inspect: Button = _all(card,"Button")[0]
			var targets := root.get_stretch_transform().get_scale()
			_expect(inspect.size.x * targets.x >= 47.95 and inspect.size.y * targets.y >= 47.95, "Inspect tap size " + title.text)
			_expect(inspect.text == "Inspect" and inspect.accessibility_name == "Inspect " + title.text, "Inspect remains clearly labeled " + title.text)
			_expect(inspect.get_theme_stylebox("normal") is StyleBoxFlat and inspect.get_theme_stylebox("focus").get_border_width(SIDE_TOP)>=3, "Matte and visible focus " + title.text)
			var room: float = inspect.size.x - 20.0
			var ink := inspect.get_theme_font("font").get_string_size(inspect.text,HORIZONTAL_ALIGNMENT_LEFT,-1,inspect.get_theme_font_size("font_size")).x
			_expect(ink < room + .01,"Full Inspect label fits " + title.text)
			_expect(title.size.x > 45.0 and state.size.x > 45.0 and title.get_line_count() > 0 and state.get_line_count() > 0, "Both native map labels fit " + title.text)
			_expect((state.get_global_rect().end.x <= inspect.get_global_rect().position.x and title.get_global_rect().end.x <= inspect.get_global_rect().position.x) or (state.get_global_rect().end.y <= inspect.get_global_rect().position.y and title.get_global_rect().end.y <= inspect.get_global_rect().position.y), "No title or state crashes into action " + title.text)
		_expect(row_count >= 40, "All campaign rows")
		await _proof(shot, "map-%s-%s" % [root.size.x,font_scale])
		for number: int in range(1,7):
			var id := "world_%02d" % number
			app.set_meta("world_id", id)
			if app.get("page") == "World":
				app.call("_draw")
			else:
				app.call("_go","World")
			await _step()
			var first: Control = body.get_child(0)
			var header: Control = null
			for node: Control in _all(first,"Control"):
				if node.get_meta("native_world_heading","") == id:
					header = node
					break
			var decorated := number <= 4 and font_scale == 1.0
			_expect((header != null) == decorated, "Exact decorative world whitelist and large-text fallback " + id)
			if header != null:
				var title: Label = _all(header,"Label")[0]
				var pics := _all(header,"TextureRect")
				_expect(pics.size()==3 and (pics[0] as TextureRect).texture.resource_path == "res://assets/ui/world-headers/%s.svg" % id, "Exact reviewed backing plus two art motifs " + id)
				_expect(title.accessibility_name == title.text.replace("\n"," "), "Native header keeps accessible canonical name " + id)
				_expect(title.get_line_count() == 2 and title.size.x > 0 and title.size.y > 0, "Two line title no clip " + id)
				for pic: TextureRect in pics:
					_expect(pic.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Decorations do not capture taps " + id)
				if root.size.x == 360:
					await _proof(shot, "world-%s-normal" % number)
			else:
				var title: Label = _all(first,"Label")[0]
				_expect(title.visible and not title.text.is_empty() and title.get_line_count() >= 1, "Plain native title remains when backing skipped " + id)
				if number == 1 and font_scale == 1.8:
					await _proof(shot, "world-1-large-%s" % root.size.x)
		_expect(int(store.call("revision")) == before and store.call("snapshot").get("wallet", {}) == wallet, "Read-only Map/World views")
	app.queue_free()
	await _step()
	for error: String in errors:
		push_error(error)
	print("MAP_MODERN_HEADERS %d/%d at %s" % [seen-errors.size(),seen,root.size])
	quit(0 if errors.is_empty() else 1)
