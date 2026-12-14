extends SceneTree
var errors: Array[String] = []
var seen := 0
var confirms := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, label: String) -> void:
	seen += 1
	if not ok:
		errors.append(label)

func _button(node: Node, text: String) -> Button:
	if node is Button and node.text.begins_with(text):
		return node
	for child: Node in node.get_children():
		var match_button := _button(child, text)
		if match_button != null:
			return match_button
	return null

func _markers(node: Node, key: String) -> int:
	var count := int(str(node.get_meta("ui_illustration", "")) == key)
	for child: Node in node.get_children():
		count += _markers(child, key)
	return count

func _proof(dir: String, name: String) -> void:
	if dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_expect(img != null and not img.is_empty() and img.save_png(dir.path_join(name + ".png")) == OK, "capture " + name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1])) if args.size() >= 2 else Vector2i(360, 780)
	var shot := args[2] if args.size() >= 3 else ""
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var baseline: Dictionary = store.call("snapshot")
	app.call("_go", "Map")
	await process_frame
	_expect(_markers(app, "map_pin_current") == 1, "exactly one current pin")
	_expect(_markers(app, "map_pin_locked") > 0, "locked destinations have lock waypoint")
	_expect(_button(app, "Inspect") != null, "existing destination actions present")
	await _proof(shot, "map")
	app.call("_go", "Settings")
	await process_frame
	var old_motion: Dictionary = store.call("settings_snapshot").get("motion", {})
	var toggle := _button(app, "Reduced motion:")
	_expect(toggle != null and toggle.icon != null, "settings toggle has icon")
	if toggle != null:
		var icon_before := toggle.icon
		toggle.pressed.emit()
		await process_frame
		var new_button := _button(app, "Reduced motion:")
		var new_motion: Dictionary = store.call("settings_snapshot").get("motion", {})
		_expect(bool(new_motion.get("reduced", false)) != bool(old_motion.get("reduced", false)), "actual setting flips")
		_expect(new_button != null and new_button.icon != null and new_button.icon != icon_before, "state icon updates")
		_expect(new_button != null and new_button.accessibility_name == new_button.text, "live accessibility state")
		var pixel_factor := root.get_stretch_transform().get_scale().y
		_expect(new_button != null and new_button.size.y * pixel_factor >= 42.0, "setting touch target retained")
	await _proof(shot, "settings")
	app.call("_go", "Save and recovery")
	await process_frame
	_expect(_markers(app, "save-recovery") == 1, "save recovery decoration")
	var dialog: ConfirmationDialog = app.get("review_dialog")
	var start := _button(app, "Start new game")
	_expect(start != null, "native reset button exists")
	if start != null:
		start.pressed.emit()
		await process_frame
		_expect(dialog.visible and dialog.get_theme_stylebox("panel") is StyleBoxTexture, "native styled confirmation opens")
		await _proof(shot, "dialog")
		app.call("_back")
		_expect(not dialog.visible, "back cancels reset")
	app.call("_confirm", "QA", "Check callback replacement.", func() -> void: confirms += 100)
	app.call("_confirm", "QA", "Check callback replacement again.", func() -> void: confirms += 1)
	dialog.confirmed.emit()
	dialog.confirmed.emit()
	_expect(confirms == 1, "only current callback fires once")
	var end: Dictionary = store.call("snapshot")
	_expect(baseline.get("wallet") == end.get("wallet"), "presentation test did not spend resources")
	app.queue_free()
	await process_frame
	for error: String in errors:
		push_error(error)
	print("UI_DETAIL_RUNTIME ", seen-errors.size(), "/", seen, " at ", root.size)
	quit(0 if errors.is_empty() else 1)
