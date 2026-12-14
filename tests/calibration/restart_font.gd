extends SceneTree
var errs: Array[String] = []
var app: Control
var store: Node
func _initialize() -> void: _run.call_deferred()
func _expect(v: bool,s: String) -> void:
	if not v: errs.append(s)
func _choice(n: Node) -> OptionButton:
	if n is OptionButton:
		var o := n as OptionButton
		for i: int in range(o.item_count):
			if o.get_item_metadata(i) == "figtree":
				return o
	for ch: Node in n.get_children():
		var v := _choice(ch)
		if v != null: return v
	return null
func _run() -> void:
	root.size = Vector2i(360,780)
	var mode: String = OS.get_cmdline_user_args()[0]
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	store = root.get_node("GameStore")
	var before: Dictionary = store.call("snapshot")
	if mode == "seed": app.call("_start_playing")
	_expect(app.get("page") == "Home", "Home at restart or after tutorial skip")
	app.call("_go","Settings")
	await process_frame
	var menu := _choice(app)
	_expect(menu != null and menu.size.x > 0 and menu.size.y > 0, "font menu measurable")
	if mode == "seed":
		var res: Dictionary = app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":1.8}})
		_expect(res.get("ok",false), "180 fixture saved")
		menu = _choice(app)
		if menu != null:
			for i: int in range(menu.item_count):
				if menu.get_item_metadata(i) == "figtree":
					menu.select(i)
					menu.item_selected.emit(i)
					break
		app.call("_go","Home")
		var spun: Dictionary = app.call("_submit","Spin",{})
		_expect(spun.get("ok",false),"one virtual spin saved")
	else:
		var stats: Dictionary = store.call("stats_snapshot")
		_expect(stats.get("paid_spins",0) == 1,"committed spin persisted")
		var snapshot: Dictionary = store.call("snapshot")
		app.call("_go","Save and recovery")
		var raw: Dictionary = store.call("export_save")
		_expect(raw.get("ok",false) and str(raw.get("json","")).length() > 100,"backup receipt")
		app.call("_preview_raw",str(raw.get("json","")))
		var dialog := app.get("review_dialog") as ConfirmationDialog
		_expect(dialog.visible,"valid import previews")
		app.call("_back")
		_expect(not dialog.visible and store.call("snapshot") == snapshot,"Back cancels preview with no whole-save mutation")
		app.call("_preview_raw","{malformed")
		_expect(not dialog.visible and store.call("snapshot") == snapshot,"invalid preview leaves state untouched")
		app.call("_go","Settings")
	await process_frame
	var a: Dictionary = store.call("settings_snapshot").get("accessibility",{})
	var expected := "default" if mode == "legacy" else "figtree"
	_expect(a.get("font_pack") == expected and is_equal_approx(a.get("font_scale",0.0),1.8),"persisted font ID plus 180%")
	_expect(app.get("_font_id") == expected and (app.get("_title_face") != null) == (mode != "legacy"),"live typeface matches selection")
	app.call("_go","Home")
	await process_frame
	_expect(is_equal_approx(app.call("_font_scale"),1.8),"Home honors persisted 180%")
	_expect(app.get("heading").get_theme_font_size("font_size") > 40,"Home heading scaled")
	for e: String in errs: push_error(mode+" "+e)
	print("RESTART ",mode," ",errs.size()," FAILURES")
	app.queue_free()
	await process_frame
	quit(0 if errs.is_empty() else 1)
