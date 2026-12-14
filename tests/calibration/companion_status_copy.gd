extends SceneTree
var app: Control
var failures := 0
var checks := 0
const ROBOT := "Rare pet · Materials bonus not active in this build."
const GUIDE := "Pip · Your guide"

func _initialize() -> void:
	_run.call_deferred()

func _label(node: Node, message: String) -> Label:
	if node is Label and node.text == message: return node
	for child: Node in node.get_children():
		var found := _label(child, message)
		if found != null: return found
	return null

func _check(result: bool, name: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(name)

func _fixture(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["inventory"]["pet_robot"] = 1
	return {"ok":true}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1])) if args.size() == 2 else Vector2i(320,568)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	var store := root.get_node("GameStore")
	_check(store.register_handler("FixtureRobot", _fixture), "guard isolated store")
	for scale in [1.0,1.8]:
		var set_scale: Dictionary = store.submit({"type":"UpdateSettings","expected_revision":store.revision(),"id":"test-scale:%s" % scale,"payload":{"accessibility":{"font_scale":scale}}})
		_check(bool(set_scale.get("ok")), "applied text scale")
		app.call("_open_tutorial")
		await process_frame
		await process_frame
		_layout(_label(app, GUIDE), "tutorial guide", 2)
		app.call("_start_playing")
		app.set_meta("collection_filter", {"type":"pet"})
		app.call("_go", "Collection")
		await process_frame
		await process_frame
		var robot := _label(app, "Robot")
		var subtitle := _label(app, ROBOT)
		_layout(subtitle, "Robot status", 6)
		_check(robot != null and subtitle != null and robot.get_parent() == subtitle.get_parent(), "status belongs only to Robot")
		_check(_label(app, "Pip") == null, "guide is not listed as a playable pet")
		if scale == 1.0:
			var claimed: Dictionary = store.submit({"type":"FixtureRobot","expected_revision":store.revision(),"id":"fixture-ownership","payload":{}})
			_check(bool(claimed.get("ok")), "fixture owns Robot without modifying production")
	print("LANE5_COMPANION_STATUS_COPY checks=%d failures=%d physical=%s" % [checks,failures,str(root.size)])
	quit(int(failures > 0))

func _layout(label: Label, caption: String, max_lines: int) -> void:
	if label == null:
		_check(false, caption + " missing")
		return
	var shown := label.get_visible_line_count()
	var box := label.get_global_rect()
	_check(label.is_visible_in_tree() and shown == label.get_line_count() and shown > 0 and shown <= max_lines, caption + " fully wraps without line truncation, shown " + str(shown))
	_check(box.position.x >= 0 and box.end.x <= root.get_visible_rect().size.x + 1, caption + " stays horizontally inside viewport")
