extends SceneTree
## Runtime art QA. Use an isolated XDG directory; fixture gold is test-only.
var app: Control
var store_node: Node
var count := 0
var problems: Array[String] = []
var shot_dir := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		problems.append(label)

func _texture(node: Node, path: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key", "") == path:
		return node as TextureRect
	for child: Node in node.get_children():
		var found := _texture(child, path)
		if found != null:
			return found
	return null

func _command(kind: String, payload: Dictionary = {}) -> bool:
	var result: Dictionary = app.call("_submit", kind, payload)
	_check(bool(result.get("ok", false)), kind + " " + str(payload) + " "+str(result.get("error_code", "")))
	return bool(result.get("ok", false))

func _fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 1_000_000
	candidate["wallet"]["materials"] = 10_000
	return {"ok": true}

func _go(page: String) -> void:
	if app.get("page") == page:
		app.call("_draw")
	else:
		app.call("_go", page)

func _capture(name: String) -> void:
	if shot_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_check(img != null and not img.is_empty() and img.save_png(shot_dir.path_join(name + ".png")) == OK, "Screenshot " + name)

func _button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child: Node in node.get_children():
		var found := _button(child, title)
		if found != null:
			return found
	return null

func _touch(title: String) -> bool:
	var b := _button(app, title)
	_check(b != null and not b.disabled, "Reachable native button " + title)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true

func _blocked(command: String, payload: Dictionary, code: String) -> void:
	var before: int = store_node.call("revision")
	var result: Dictionary = app.call("_submit", command, payload)
	_check(not result.get("ok", false) and result.get("error_code") == code and int(store_node.call("revision")) == before, command + " blocked without mutation: " + str(result.get("error_code", "")))
	app.call("_status", "")

func _shown_art(rel: String, capture_name: String) -> void:
	await process_frame
	await process_frame
	var asset := _texture(app, rel)
	_check(asset != null and asset.texture.resource_path.ends_with("/" + rel), rel + " real bound texture")
	if asset != null:
		app.get("scroll").ensure_control_visible(asset)
		await process_frame
		await _capture(capture_name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		shot_dir = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() >= 3 else Vector2i(360, 780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	store_node = root.get_node("GameStore")
	app.call("_start_playing")
	store_node.register_handler("FixtureFund", _fund)
	_command("FixtureFund")
	for number: int in range(1, 6):
		var world_id := "world_%02d" % number
		if number > 1:
			_command("UnlockWorld", {"world_id":world_id})
		if number == 5:
			app.set_meta("world_id", world_id)
			_go("World")
			await _shown_art("world_05/terrain.png", "aztec-fresh")
			_check(_texture(app, "world_05/bg.webp") != null and _texture(app, "world_04/bg.webp") == null, "Only W5 backdrop for Aztec")
			_check(_texture(app, "world_05/boss_01/portrait.png") != null, "Chapter entry has portrait")
			_touch("View chapter boss")
			_check(app.get("page") == "Boss" and _button(app, "Prepare for boss") == null, "Locked chapter entry shows no combat controls")
			_blocked("PrepareBoss", {"world_id":world_id}, "LOCKED_CONTENT")
			await _shown_art("world_05/boss_01/full_body.png", "boss-locked")
			_go("World")
		for index: int in range(1, 6):
			var building_id := "b_%02d_%02d" % [number,index]
			for stage: int in range(1, 6):
				_command("UpgradeBuilding", {"world_id":world_id,"building_id":building_id})
				if number == 5:
					var rel := "world_05/%s/s%02d.png" % [building_id,stage]
					_check(_texture(app, rel) != null, "Exact canonical stage " + rel)
		_command("ClaimWorldCompletion", {"world_id":world_id})
	_blocked("UnlockWorld", {"world_id":"world_06"}, "LOCKED_CONTENT")
	await _shown_art("world_05/terrain.png", "aztec-completed")
	var terrain := _texture(app, "world_05/terrain.png")
	if terrain != null:
		var board: Control = terrain.get_parent()
		for index: int in range(1, 6):
			var item := _texture(app, "world_05/b_05_%02d/s05.png" % index)
			_check(item != null and item.get_parent() == terrain and board.get_global_rect().grow(1).encloses(item.get_global_rect()), "Stage 5 fits board " + str(index))
	_touch("View chapter boss")
	_blocked("ResolveBossPhase", {"world_id":"world_05","move":"distract"}, "INVALID_TARGET")
	_blocked("ResolveBossPhase", {"world_id":"world_05","move":"breach"}, "INSUFFICIENT_RESOURCES")
	await _shown_art("world_05/boss_01/full_body.png", "boss-ready")
	var moves := ["Breach","Breach","Strike","Strike"]
	for move: String in moves:
		_touch("Prepare for boss")
		_touch(move)
	var snapshot: Dictionary = store_node.call("snapshot")
	_check(snapshot["worlds"]["world_05"]["boss_state"].get("cleared", false), "Boss clear persisted in production state")
	_check(_button(app, "Prepare for boss") == null, "No preparation after victory")
	_blocked("PrepareBoss", {"world_id":"world_05"}, "LOCKED_CONTENT")
	_command("UnlockWorld", {"world_id":"world_06"})
	var cards := ["Jade", "Maize", "Feather", "Pyramid temple", "Marketplace", "Royal palace"]
	for i: int in range(cards.size()):
		app.set_meta("collection_filter", {"type":"card","query":cards[i],"world": "world_05"})
		app.set_meta("item_offset", 0)
		_go("Collection")
		await _shown_art("items/card_05_%02d.png" % [i+1], "aztec-card-%02d" % [i+1])
	app.queue_free()
	await process_frame
	await process_frame
	for problem: String in problems:
		push_error(problem)
	print("WORLD05_RELEASE_GATE ", count - problems.size(), "/", count)
	quit(0 if problems.is_empty() else 1)
