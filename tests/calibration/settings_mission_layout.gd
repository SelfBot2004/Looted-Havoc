extends SceneTree
var failures := 0
var checks := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)
func _scan(node: Node, class_name_match: String) -> Array[Node]:
	var out: Array[Node] = []
	if node.is_class(class_name_match):
		out.append(node)
	for child: Node in node.get_children():
		out.append_array(_scan(child, class_name_match))
	return out
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1]))
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var gs := root.get_node("GameStore")
	for factor in [1.0,1.8]:
		app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":factor,"font_pack":"atkinsonhyperlegiblenext"}})
		app.call("_go","Settings")
		for i in range(6): await process_frame
		var view: VBoxContainer = app.get("body")
		var k := root.get_stretch_transform().get_scale().y
		var count := 0
		var reduced: Button
		for any: Node in _scan(view,"BaseButton"):
			var b := any as Button
			if b == null: continue
			count += 1
			_check(b.size.y*k>=47.9,"Target too small: "+b.text)
			if b.text.begins_with("Reduced motion:"): reduced=b
			var f := b.get_theme_font("font")
			var fw := f.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
			var reserve := 90 if b is OptionButton or b.icon != null else 28
			_check(fw<=b.size.x-reserve,"%s too wide for %s at %s" % [b.text,b.size.x,factor])
			if b is OptionButton:
				_check(b.text=="Atkinson Next" and b.accessibility_description.contains("High readability"),"Selected option closed/accessibility text")
		_check(count==10,"Exact controls are present; count %d" % count)
		_check(reduced!=null,"Reduced motion can be found by label")
		if reduced!=null:
			var before: bool = gs.call("settings_snapshot").motion.reduced
			reduced.pressed.emit()
			_check(gs.call("settings_snapshot").motion.reduced != before,"Reduced motion emits commit")
		if args.size() >= 3 and factor == 1.0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[2])
		app.call("_go","Missions")
		await process_frame
		var found := false
		for cue: Node in _scan(app.get("body"),"TextureRect"):
			found = found or cue.get_meta("mission_cue","")=="task_medallion"
		_check(found,"Illustrated mission heading asset resolves")
	print("SETTINGS_MISSION_QA ",checks-failures,"/",checks," viewport ",root.size)
	quit(1 if failures else 0)
