extends SceneTree
## Requires World 11 art/layout patch integrated. Fixture only funds; unlocks and
## boss moves are normal store commands. Never run against a personal save.
var app: Control
var persisted: Node
var sequence := 0
var passed := 0
var total := 0
var output_dir := ""
func _initialize() -> void:
	_run.call_deferred()

func _assert(ok: bool, reason: String) -> void:
	total += 1
	if ok:
		passed += 1
	else:
		push_error(reason)

func _checkpoint(kind: String, payload: Dictionary = {}) -> Dictionary:
	sequence += 1
	return persisted.call("submit", {"id": "w11-check-%d" % sequence, "type":kind,
		"payload":payload, "expected_revision":persisted.call("revision")})

func _must(kind: String, payload: Dictionary = {}) -> bool:
	var result := _checkpoint(kind, payload)
	var ok := bool(result.get("ok", false))
	_assert(ok, kind+" "+str(payload)+" "+str(result.get("error_code", "")))
	return ok

func _fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate.wallet.gold = 100_000_000
	candidate.wallet.materials = 100_000
	return {"ok":true}

func _texture(node: Node, path: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key", "") == path:
		return node as TextureRect
	for child: Node in node.get_children():
		var found := _texture(child, path)
		if found != null:
			return found
	return null

func _proof(name: String, rel: String) -> void:
	await process_frame
	await process_frame
	var tile := _texture(app, rel)
	_assert(tile != null and tile.texture.resource_path.ends_with(rel), "Real bound texture " + rel)
	if output_dir.is_empty() or tile == null:
		return
	app.get("scroll").ensure_control_visible(tile)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_assert(image != null and not image.is_empty() and image.save_png(output_dir.path_join(name+".png")) == OK, "Proof capture "+name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		output_dir = args[0]
	root.size = Vector2i(int(args[1]),int(args[2])) if args.size() >= 3 else Vector2i(360,780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	persisted = root.get_node("GameStore")
	persisted.call("register_handler", "FixtureFund", _fund)
	_must("FixtureFund")
	for n: int in range(1, 11):
		var id := "world_%02d" % n
		if n > 1 and not _must("UnlockWorld", {"world_id":id}):
			quit(1)
			return
		for index: int in range(1,6):
			for stage: int in range(1,6):
				_must("UpgradeBuilding", {"world_id":id,"building_id": "b_%02d_%02d" % [n,index]})
		_must("ClaimWorldCompletion", {"world_id":id})
		if n % 5 != 0:
			continue
		var encounters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies/encounters.json"))
		var matches: Array = encounters["bosses"].filter(func(row: Dictionary) -> bool: return row.get("world_id")==id)
		var spec: Dictionary = matches[0]
		if n == 10:
			var r: Dictionary = _checkpoint("UnlockWorld", {"world_id":"world_11"})
			_assert(not r.get("ok",false) and r.get("error_code")=="LOCKED_CONTENT","W11 is locked until Iron King clears")
		for turn: int in range(24):
			var snap: Dictionary = persisted.call("snapshot")
			var boss: Dictionary = snap["worlds"][id]["boss_state"]
			if boss.get("cleared",false):
				break
			var available: Dictionary = spec["phases"][int(boss.get("phase_index",0))]
			_must("PrepareBoss", {"world_id":id})
			_must("ResolveBossPhase", {"world_id":id,"move":available["allowed"][0]})
		var snapshot: Dictionary = persisted.call("snapshot")
		_assert(snapshot["worlds"][id]["boss_state"].get("cleared",false),"Cleared gate boss "+id)
	var world := "world_11"
	_must("UnlockWorld", {"world_id":world})
	app.set_meta("world_id",world)
	app.call("_go","World")
	await _proof("w11-open","world_11/terrain.png")
	_assert(_texture(app,"world_11/bg.webp")!=null and _texture(app,"world_11/enemy.png")!=null,"Enchanted Forest backdrop and enemy")
	for index: int in range(1,6):
		for stage: int in range(1,6):
			var building := "b_11_%02d" % index
			_must("UpgradeBuilding", {"world_id":world,"building_id":building})
			app.call("_draw")
			_assert(_texture(app,"world_11/%s/s%02d.png" % [building,stage]) != null,"Exact stage "+building+" "+str(stage))
	await _proof("w11-built","world_11/terrain.png")
	var board := _texture(app,"world_11/terrain.png")
	for index: int in range(1,6):
		var t := _texture(app,"world_11/b_11_%02d/s05.png" % index)
		_assert(board != null and t != null and t.get_parent()==board and board.get_parent().get_global_rect().grow(1).encloses(t.get_global_rect()),"Stage 5 anchored inside board "+str(index))
	_must("ClaimWorldCompletion",{"world_id":world})
	var dup := _checkpoint("ClaimWorldCompletion",{"world_id":world})
	_assert(not dup.get("ok",false),"No double claim")
	var names := ["Leaf","Acorn","Mushroom","Treehouse","Ancient oak","Forest palace"]
	for i: int in range(names.size()):
		app.set_meta("collection_filter",{"type":"card","query":names[i]})
		app.set_meta("item_offset",0)
		if app.get("page") == "Collection":
			app.call("_draw")
		else:
			app.call("_go","Collection")
		await _proof("w11-card-%02d" % [i+1],"items/card_11_%02d.png" % [i+1])
	_must("UnlockWorld", {"world_id":"secret_twilight_forest"})
	app.set_meta("world_id","secret_twilight_forest")
	app.call("_go","World")
	_assert(_texture(app,"world_11/bg.webp")==null and _texture(app,"world_11/terrain.png")==null and _texture(app,"world_11/enemy.png")==null, "Twilight Forest does not borrow normal art")
	_must("UnlockWorld", {"world_id":"world_11"})
	app.set_meta("world_id","world_11")
	app.call("_go","Map")
	_assert(_texture(app,"world_11/map.png") != null,"Authored canonical map badge outranks fallback")
	print("WORLD11_ENCHANTED_GATE ",passed,"/",total)
	app.queue_free()
	await process_frame
	quit(0 if passed==total else 1)
