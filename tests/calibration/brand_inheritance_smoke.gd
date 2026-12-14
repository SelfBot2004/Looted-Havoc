extends SceneTree
var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)
func _find(n: Node, kind: String) -> Array[Control]:
	var result: Array[Control] = []
	if n is Control and n.is_class(kind):
		result.append(n)
	for child in n.get_children():
		result.append_array(_find(child, kind))
	return result
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]),780)
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var scale := float(args[1])
	app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":scale}})
	await process_frame
	var wallet: Label = app.get("balance")
	_check(wallet.get_theme_font("font").base_font.resource_path.contains("/figtree/"), "wallet Figtree")
	app.call("_go", "More")
	await process_frame
	var buttons := _find(app.get("body"), "Button")
	_check(buttons.size() >= 10, "More actions present")
	for action in buttons:
		_check(action.get_theme_font("font").base_font.resource_path.contains("/figtree/"), "More Figtree action")
	_check(app.get("heading").get_theme_font("font").base_font.resource_path.contains("/nunito/"), "More Nunito title")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[2].path_join("more.png"))
	app.call("_go", "Save and recovery")
	await process_frame
	var fields := _find(app.get("body"), "TextEdit")
	_check(fields.size() == 1, "recovery text editor visible in tree")
	for editor in fields:
		_check(editor.get_theme_font("font").base_font.resource_path.contains("/figtree/"), "recovery Figtree")
		_check(editor.get_theme_font_size("font_size")==roundi(30.0*scale), "recovery text scales")
	print("BRAND_SMOKE failures=", failures, " ", root.size, " scale=", scale)
	quit(failures)
