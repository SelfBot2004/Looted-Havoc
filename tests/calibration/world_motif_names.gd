extends SceneTree
## Entry-scene regression for Home's campaign motif text and image names.
## Uses a test-only state selector; progression, rewards, and assets are unchanged.
var app: Control
var store: Node
var world_id := "world_21"
var checks := 0
var failures := 0
var serial := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _fixture(state: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	state["progression"]["world_id"] = world_id
	return {"ok": true}

func _send(command: String, payload: Dictionary = {}) -> bool:
	serial += 1
	var result: Dictionary = store.call("submit", {"type": command, "id": "motif-fixture-%d" % serial,
		"expected_revision": store.call("revision"), "payload": payload})
	return result.get("ok", false)

func _find_caption(node: Node) -> Label:
	if node is Label and (node.text.contains("motifs ·") or node.text.begins_with("Motifs ·")):
		return node
	for child: Node in node.get_children():
		var found := _find_caption(child)
		if found != null:
			return found
	return null

func _find_art(node: Node, key: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key", "") == key:
		return node
	for child: Node in node.get_children():
		var found := _find_art(child, key)
		if found != null:
			return found
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1])) if args.size() > 1 else Vector2i(320, 780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	store = root.get_node("GameStore")
	store.call("register_handler", "FixtureMotifWorld", _fixture)
	for row: Array in [["world_21", "Steam Whistle", "Cog / Steam Whistle / Brass", "symbol_21_steam_whistle"], ["world_24", "Film Reel", "Clapperboard / Film Reel / Star", "symbol_24_film_reel"]]:
		world_id = row[0]
		_check(_send("FixtureMotifWorld"), "Select fixture " + world_id)
		for scale: float in [1.0, 1.8]:
			_check(_send("UpdateSettings", {"accessibility": {"font_scale": scale}}), "Set text scale")
			var before: Dictionary = store.call("snapshot")
			app.call("_go", "World")
			app.call("_go", "Home")
			for _frame: int in range(4):
				await process_frame
			var label := _find_caption(app.get("body"))
			var caption: String = row[2]
			_check(label != null and label.text.ends_with(caption), "Full caption %s at %s" % [caption, scale])
			if label != null:
				_check(label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
					and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
					and label.get_visible_line_count() == label.get_line_count(),
					"Caption wraps without truncated lines at %s" % scale)
			if scale == 1.0:
				var art := _find_art(app.get("body"), "%s/%s.png" % [world_id, row[3]])
				var name_expected := "World motif: " + str(row[1])
				_check(art != null and art.accessibility_name == name_expected and art.tooltip_text == name_expected,
					"Artwork names full motif: " + name_expected)
			_check(store.call("snapshot") == before, "Navigation and painting do not write")
	print("WORLD_MOTIF_NAMES_GATE %d/%d size=%s" % [checks - failures, checks, root.size])
	quit(0 if failures == 0 else 1)
