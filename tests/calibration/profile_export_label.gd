extends SceneTree
var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _button(node: Node) -> Button:
	if node is Button and node.text == "Export stats": return node
	for ch: Node in node.get_children():
		var hit := _button(ch)
		if hit != null: return hit
	return null
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1]))
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	app.call("_go", "Profile")
	for font: String in ["default", "nunito", "figtree", "atkinsonhyperlegiblenext"]:
		app.call("_submit", "UpdateSettings", {"accessibility":{"font_pack":font,"font_scale":1.8}})
		await process_frame
		await process_frame
		var b := _button(app)
		var check := false
		if b != null:
			var style := b.get_theme_stylebox("normal")
			var max_text := b.size.x - style.get_content_margin(SIDE_LEFT) - style.get_content_margin(SIDE_RIGHT)
			var width := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			check = width <= max_text and b.accessibility_name == "Export lifetime statistics"
		print(font, " profile stats label: ", check)
		failures += int(not check)
	app.queue_free()
	await process_frame
	print("PROFILE_EXPORT_LABEL ",4-failures,"/4")
	quit(0 if failures == 0 else 1)
