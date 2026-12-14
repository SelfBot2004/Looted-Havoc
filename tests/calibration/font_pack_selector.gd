extends SceneTree
var tests := 0
var issues: Array[String] = []
const Catalog = preload("res://src/presentation/typeface_catalog.gd")

func _initialize() -> void:
	_run.call_deferred()

func _check(check: bool, note: String) -> void:
	tests += 1
	if not check:
		issues.append(note)

func _find(node: Node) -> OptionButton:
	if node is OptionButton and node.accessibility_name == "Typeface":
		return node
	for child: Node in node.get_children():
		var result := _find(child)
		if result != null:
			return result
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]),int(args[1])) if args.size() >= 2 else Vector2i(360,780)
	var shots := args[2] if args.size() >= 3 else ""
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var old_wallet: Dictionary = store.call("snapshot").get("wallet", {})
	app.call("_go", "Settings")
	await process_frame
	for scale: float in [1.0,1.8]:
		app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":scale}})
		await process_frame
		for i: int in range(4):
			var menu := _find(app)
			if menu == null:
				_check(false,"missing visible font selector")
				break
			_check(menu.get_item_count() == 4,"four menu choices")
			menu.select(i)
			menu.item_selected.emit(i)
			await process_frame
			await process_frame
			var skin := Catalog.PACKS[i]
			var access: Dictionary = store.call("settings_snapshot").get("accessibility", {})
			_check(access.get("font_pack") == skin["id"],"applied "+str(skin["id"]))
			_check((app.theme != null and app.theme.default_font is FontVariation) == true,"actual scene font inherited or restored")
			var title: Label = app.get("heading")
			_check(title.has_theme_font_override("font") == true,"actual heavier heading or restored")
			_check(absf(float(access.get("font_scale")) - scale)<0.01,"font choice preserves text size")
			var face: FontVariation = app.theme.default_font
			var expected_body := str(skin.get("body_face", skin["id"]))
			var expected_heading := str(skin.get("heading_face", skin["id"]))
			_check(face.base_font.resource_path.contains("/"+expected_body+"/"), "correct body family")
			_check(title.get_theme_font("font").base_font.resource_path.contains("/"+expected_heading+"/"), "correct heading family")
			_check(app.get("brand").get_theme_font("font") == title.get_theme_font("font"), "brand title shares display role")
			_check(face.has_char("£".unicode_at(0)), "currency glyph")
			_check(face.has_char("ü".unicode_at(0)), "accent glyph")
			_check(_find(app).get_popup().get_theme_font_size("font_size")==roundi(31.0*scale), "typeface popup honours text size")
			var cells: GridContainer = app.get("nav")
			var fits := true
			for b: Button in cells.get_children():
				var font := b.get_theme_font("font")
				var label_width := font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
				fits = fits and label_width <= b.size.x - (44.0 if b.icon != null else 19.0)
			_check(fits,"all nav captions fit at "+str(scale))
			if not shots.is_empty() and i == 0:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				_check(img != null and not img.is_empty() and img.save_png(shots.path_join(str(skin["id"])+"-"+str(roundi(scale*100))+".png")) == OK,"rendered typography preview")
	var stored := FileAccess.get_file_as_string("user://loot/settings.json")
	var disk: Variant = JSON.parse_string(stored)
	_check(disk is Dictionary and disk.get("accessibility", {}).get("font_pack") == "atkinsonhyperlegiblenext","writes selected id to actual settings file")
	app.call("_submit", "UpdateSettings", {"accessibility":{"font_pack":"invalid/not-a-font"}})
	await process_frame
	_check(store.call("settings_snapshot").get("accessibility",{}).get("font_pack") == "default","invalid id returns default")
	_check(store.call("snapshot").get("wallet") == old_wallet,"font preferences do not change wallet")
	app.queue_free()
	await process_frame
	for failure: String in issues:
		push_error(failure)
	print("FONT_SELECTOR ", tests-issues.size(),"/",tests," at ",root.size)
	quit(0 if issues.is_empty() else 1)
