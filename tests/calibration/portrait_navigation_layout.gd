extends SceneTree
func _initialize() -> void:
	_run.call_deferred()
func _assert(b: bool, s: String) -> void:
	if not b:
		push_error(s)
		quit(1)
func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1]))
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	var nav: GridContainer = app.get("nav")
	_assert(not nav.visible, "Fresh onboarding should not display navigation")
	app.call("_start_playing")
	var gs := root.get_node("GameStore")
	for text_scale: float in [1.0, 1.8]:
		var settings: Dictionary = gs.call("submit", {"type":"UpdateSettings", "id":"nav-qa-%s" % text_scale,
			"expected_revision":gs.call("revision"), "payload":{"accessibility":{"font_scale":text_scale}}})
		_assert(settings.ok, "Text scale fixture failed")
		for page: String in ["World", "Collection", "Research"]:
			app.call("_go", page)
			for i: int in range(3):
				await process_frame
			var pixel_scale := root.get_stretch_transform().get_scale().y
			for btn: Button in nav.get_children():
				var width := btn.get_theme_font("font").get_string_size(
					btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, btn.get_theme_font_size("font_size")).x
				var selected := btn.text == ("More" if page == "Research" else page)
				_assert(btn.size.x * pixel_scale >= 47.9 and btn.size.y * pixel_scale >= 47.9,
					"Tab tap target %s: %s × %s" % [btn.text, btn.size, pixel_scale])
				_assert(width + 20 <= btn.size.x, "Tab would truncate %s, %s/%s" % [btn.text,width,btn.size.x])
				_assert((btn.accessibility_description == "Current section") == selected, "Wrong active tab")
			print("NAV FIT ", root.size, " text=", text_scale, " page=", page,
				" width=", nav.get_child(0).size.x * pixel_scale, " height=", nav.get_child(0).size.y * pixel_scale,
				" font=", nav.get_child(3).get_theme_font_size("font_size") * pixel_scale)
	if args.size() > 2:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[2])
	app.queue_free()
	await process_frame
	quit()
