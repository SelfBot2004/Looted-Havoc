extends SceneTree
var failures: Array[String] = []
var count := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, desc: String) -> void:
	count += 1
	if not ok: failures.append(desc)
func _find(n: Node, label: String) -> Button:
	if n is Button and n.text == label: return n
	for child in n.get_children():
		var found := _find(child, label)
		if found != null: return found
	return null
func _frames() -> void:
	for i in range(4):
		await process_frame
func _run() -> void:
	root.size = Vector2i(320,780)
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _frames()
	var CAPTURE := OS.get_environment("LH_BROWSER_CAPTURE")
	_check(app.get("update_request") == null, "no startup request")
	app.call("_start_playing")
	app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":1.8,"font_pack":"atkinsonhyperlegiblenext"}})
	app.call("_go","Help")
	await _frames()
	_check(app.get("update_request") == null, "visiting Help does not request")
	_check(not FileAccess.file_exists(CAPTURE), "browser not opened on start or Help")
	var browser: Button
	for desc in ["Check for updates","Open official releases","Back to Home"]:
		var b := _find(app, desc)
		_check(b != null, desc+" exists")
		if b == null: continue
		if desc == "Open official releases": browser = b
		var box := b.get_global_rect().size * root.get_stretch_transform().get_scale()
		_check(box.y >= 48 and box.x >= 48, "%s: touch box %s" % [desc,box])
		var font := b.get_theme_font("font") as FontVariation
		_check(font != null and font.base_font.resource_path.contains("/atkinsonhyperlegiblenext/"), desc+" preserves chosen alternate")
		var width := font.get_string_size(desc,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
		_check(width <= b.size.x-19, "%s label fits (%s available / %s used)" % [desc,b.size.x-19,width])
	if browser != null: browser.grab_focus()
	app.call("_game_update_checked", HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), PackedByteArray())
	_check(str(app.get("notice").text).contains("No signed update"),"synthetic 404 notice")
	app.call("_game_update_checked", -1, 0, PackedStringArray(), PackedByteArray())
	_check(str(app.get("notice").text).contains("Could not connect"),"synthetic failure notice")
	_check(not FileAccess.file_exists(CAPTURE), "callbacks do not open browser")
	if browser != null:
		await _frames()
		_check(browser.has_focus(), "synthetic result preserves browser action focus")
		var physical: Rect2 = root.get_stretch_transform() * browser.get_global_rect()
		_check(physical.position.y >= 0 and physical.end.y <= 780, "scroll reaches whole browser action: "+str(physical))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("LH_HELP_PROOF"))
		browser.pressed.emit()
		await create_timer(.3).timeout
		_check(FileAccess.get_file_as_string(CAPTURE).strip_edges() == "https://github.com/SelfBot2004/Looted-Havoc/releases", "only exact trusted releases page on press")
	_check(app.get("update_request")==null,"no live request in QA")
	for f in failures: push_error(f)
	print("HELP_UPDATE_LAYOUT ", count-failures.size(), "/", count)
	quit(failures.size())
