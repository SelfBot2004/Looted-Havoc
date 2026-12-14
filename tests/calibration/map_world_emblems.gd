extends SceneTree
## Tests the actual portrait Map. Use a fresh isolated data directory.
var seen := 0
var errors: Array[String] = []
var app: Control

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, label: String) -> void:
	seen += 1
	if not ok:
		errors.append(label)

func _all(node: Node, kind: String) -> Array:
	var list: Array = [node] if node.is_class(kind) else []
	for child: Node in node.get_children():
		list.append_array(_all(child, kind))
	return list

func _step() -> void:
	for _i: int in range(3):
		await process_frame

func _click(button: Button) -> void:
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		root.push_input(click, true)
		await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(360,780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _step()
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var revision := int(store.call("revision"))
	var starting: Dictionary = store.call("snapshot")
	app.call("_go", "Map")
	await _step()
	var body: VBoxContainer = app.get("body")
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/campaign.json"))
	_expect(doc is Dictionary and (doc.get("worlds", []) as Array).size() == 40,"Canonical campaign count")
	var worlds: Array = doc.get("worlds", []) if doc is Dictionary else []
	_expect(body.get_child_count() >= worlds.size(), "Rendered all canonical Map cards")
	var emblems := 0
	var authored := 0
	var pins := 0
	var inspector: Button = null
	var proof_icon: TextureRect = null
	for index: int in range(mini(worlds.size(), body.get_child_count())):
		var card: Control = body.get_child(index)
		var data: Dictionary = worlds[index]
		var id := str(data["id"])
		var labels := _all(card, "Label")
		_expect(not labels.is_empty() and labels[0].text == data["name"], "Correct canonical title " + id)
		var state_text := str(labels[1].text) if labels.size() > 1 else ""
		_expect(state_text == "Current world" if index == 0 else not state_text.is_empty() and state_text != "Current world", "Live state text " + id)
		for icon: TextureRect in _all(card, "TextureRect"):
			var marker := str(icon.get_meta("ui_illustration",""))
			if marker.begins_with("map_"):
				pins += 1
				_expect(marker == "map_pin_current" if index == 0 else marker == "map_pin_locked", "Fresh live state pin " + id)
			if icon.has_meta("calibration_key"):
				authored += 1
				_expect(index < 5 and icon.get_meta("calibration_key") == id + "/map.png", "Original authored map art " + id)
			if icon.has_meta("map_fallback_world_id"):
				emblems += 1
				_expect(index >= 5 and icon.get_meta("map_fallback_world_id") == id, "Fallback name binds exactly " + id)
				_expect(icon.texture != null and icon.texture.resource_path == "res://assets/ui/world-emblems/%s.png" % id and icon.texture.get_size() == Vector2(96,96), "Canonical asset path " + id)
				_expect(icon.mouse_filter == Control.MOUSE_FILTER_IGNORE and icon.focus_mode == Control.FOCUS_NONE, "Fallback can't intercept actions " + id)
				if index == 5:
					proof_icon = icon
		var inspect: Button = null
		for button: Button in _all(card,"Button"):
			if button.text == "Inspect":
				inspect = button
				break
		_expect(inspect != null and not inspect.disabled, "Inspect remains available " + id)
		if index == 5:
			inspector = inspect
	_expect(authored == 5 and emblems == 35 and pins == 40,"5 original, 35 fallback, 40 unchanged state markers")
	for index: int in range(worlds.size(), body.get_child_count()):
		var card: Control = body.get_child(index)
		for icon: TextureRect in _all(card,"TextureRect"):
			_expect(not icon.has_meta("map_fallback_world_id"), "Seasonal row doesn't borrow art")
	var binding: RefCounted = app.get("domain_bindings")
	for bad: String in ["world_05","world_6","world_41","event_world_lantern_fair","world_06_seasonal"]:
		_expect(binding.call("_fallback_world_emblem",bad) == null, "No guessed assets for " + bad)
	var scroll: ScrollContainer = app.get("scroll")
	if proof_icon != null:
		scroll.ensure_control_visible(proof_icon)
		await _step()
		_expect(scroll.get_global_rect().encloses(proof_icon.get_global_rect()),"Fallback visible in actual portrait Map viewport")
		if not args.is_empty():
			scroll.scroll_vertical += roundi(proof_icon.get_global_rect().get_center().y - scroll.get_global_rect().get_center().y)
			await _step()
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			_expect(frame != null and not frame.is_empty() and frame.save_png(args[0]) == OK,"Captured fallback visible in Map")
	if inspector != null:
		scroll.ensure_control_visible(inspector)
		await _step()
		await _click(inspector)
		await _step()
		_expect(app.get("page") == "World" and app.get_meta("world_id","") == "world_06","Original GUI Inspect selects locked world_06 without unlocking")
	var after: Dictionary = store.call("snapshot")
	_expect(after.get("wallet") == starting.get("wallet") and int(store.call("revision")) == revision,"Preview neither purchases nor edits the save")
	app.queue_free()
	await _step()
	for e: String in errors:
		push_error(e)
	print("MAP_WORLD_EMBLEMS %d/%d" % [seen-errors.size(),seen])
	quit(0 if errors.is_empty() else 1)
