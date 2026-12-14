extends SceneTree
## Runtime art QA. Use an isolated XDG directory; fixture gold is test-only.
var app: Control
var store_node: Node
var count := 0
var problems: Array[String] = []
var shot_dir := ""
var quiet_sequence := 0
var quiet := false
const Kit = preload("res://src/presentation/illustrated_ui_kit.gd")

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

func _has_reel_trim(node: Node) -> bool:
	if node is PanelContainer:
		var box := (node as PanelContainer).get_theme_stylebox("panel")
		if box is StyleBoxTexture and box.texture != null and box.texture.resource_path.ends_with("/reel_cell_rim.svg"):
			return true
	for child: Node in node.get_children():
		if _has_reel_trim(child):
			return true
	return false

func _command(kind: String, payload: Dictionary = {}) -> bool:
	var result: Dictionary
	if quiet:
		quiet_sequence += 1
		result = store_node.call("submit", {"id":"w23-quiet-%d" % quiet_sequence,"type":kind,"payload":payload,"expected_revision":store_node.call("revision")})
	else:
		result = app.call("_submit", kind, payload)
	_check(bool(result.get("ok", false)), kind + " " + str(payload) + " "+str(result.get("error_code", "")))
	return bool(result.get("ok", false))

func _fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 2_000_000_000
	candidate["wallet"]["materials"] = 100_000_000
	# Isolated prior-world state; final integrated campaign gate separately traverses 1–25.
	var rows: Array = []
	for index: int in range(1, 6):
		rows.append({"id":"b_22_%02d" % index,"purchased_stage":5,"damage":0})
	candidate["worlds"]["world_22"] = {"world_id":"world_22","unlocked":true,"completed_once":true,
		"buildings":rows,"boss_state":{"cleared":false,"phase":0},"decorations":[],"completion_claimed":true}
	return {"ok": true}

func _prior_boss_fixture(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	var previous: Dictionary = candidate.get("worlds",{}).get(str(_payload.get("previous","world_05")),{})
	var boss: Dictionary = previous.get("boss_state",{})
	if not previous.get("completed_once",false) or boss.is_empty():
		return {"ok": false, "error_code": "FIXTURE_PREREQUISITE"}
	boss["cleared"] = true
	previous["boss_state"] = boss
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

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		shot_dir = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() >= 3 else Vector2i(360, 780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	store_node = root.get_node("GameStore")
	_check(_texture(app, "brand/emblem.png") != null, "Welcome emblem")
	app.call("_open_tutorial")
	_check(_texture(app, "companions/pet_capybara/s01.png") != null, "Pip tutorial full body")
	app.call("_start_playing")
	store_node.register_handler("FixtureFund", _fund)
	var funded: Dictionary = store_node.call("submit", {"id":"qa-fund", "type":"FixtureFund", "payload":{}, "expected_revision":store_node.call("revision")})
	_check(bool(funded.get("ok", false)), "Fixture funded")
	_go("Home")
	_check(_texture(app, "world_01/symbol_01_flint.png") != null, "World 1 decorative motif")
	await _capture("home")
	var hud: Control = app.get("hud")
	_check(hud.visible and hud.get_child_count() == 3, "Wallet uses three state-backed resource chips")
	_check(Kit.texture("nav/home") != null and Kit.texture("buttons/green_normal") != null,
		"Illustrated nav and primary textures resolve")
	_command("Spin")
	_check(_has_reel_trim(app), "Real committed spin uses illustrated reel rims")
	await _capture("machine")
	_go("Map")
	_check((_texture(app, "world_23/map.png") != null or ResourceLoader.exists("res://assets/ui/world-emblems/world_23.png")), "World 23 map")
	for number: int in [23]:
		var world_id := "world_%02d" % number
		app.set_meta("world_id", world_id)
		_go("World")
		if number>1:
			_command("UnlockWorld", {"world_id":world_id})
		for index: int in range(1,6):
			var building_id := "b_%02d_%02d" % [number,index]
			for stage: int in range(1,6):
				var rel := "%s/b_%02d_%02d/s%02d.png" % [world_id,number,index,stage]
				if number == 23:
					_check(_texture(app,rel)==null,"No premature art "+rel)
				if _command("UpgradeBuilding", {"world_id":world_id,"building_id":building_id}) and number == 23:
					_check(_texture(app,rel)!=null,"Canonical stage art "+rel)
		if number == 23:
			await process_frame
			await process_frame
			var terrain := _texture(app, "world_23/terrain.png")
			_check(terrain!=null and _texture(app, "world_23/bg.webp")!=null, "Correct terrain and backdrop")
			_check(_texture(app,"world_23/enemy.png")!=null,"Actual world portrait")
			if terrain != null:
				var board: Control = terrain.get_parent()
				for i in range(1,6):
					var node := _texture(app,"world_23/b_23_%02d/s05.png" % i)
					_check(node != null and node.get_parent()==terrain and board.get_global_rect().grow(1.0).encloses(node.get_global_rect()),"World 23 finished asset anchored within board %d" % i)
			await _capture("world-23")
		_command("ClaimWorldCompletion", {"world_id":world_id})
	_go("Home")
	for motif: String in ["burger","bicycle","mailbox"]:
		_check(_texture(app,"world_23/symbol_23_"+motif+".png")!=null,"American Suburbia motif "+motif)
	_go("Collection")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items/catalogue.json"))
	var items: Dictionary = catalog.get("items", {})
	for i: int in range(1, 7):
		var card_id := "card_23_%02d" % i
		var label: String = items.get(card_id, {}).get("name", "")
		_check(not label.is_empty(), "Canonical card item: "+card_id)
		app.set_meta("collection_filter", {"type":"card","query":label})
		app.set_meta("item_offset",0)
		_go("Collection")
		_check(_texture(app, "items/"+card_id+".png") != null, "World 23 card icon "+card_id)
	app.set_meta("collection_filter", {"type":"card","query":"Flint"})
	_go("Collection")
	_check(_texture(app, "items/card_01_01.png") != null, "Card ID binds filtered collection")
	for pair: Array in [["Fox Scout", "fox"], ["Village Chick", "chick"]]:
		app.set_meta("collection_filter", {"type":"avatar","query":pair[0]})
		app.set_meta("item_offset", 0)
		_go("Collection")
		_check(_texture(app, "items/avatar_%s.png" % pair[1]) != null, pair[0] + " binds as avatar")
	await process_frame
	await process_frame
	var chick := _texture(app, "items/avatar_chick.png")
	if chick != null:
		app.get("scroll").ensure_control_visible(chick)
		await process_frame
	await _capture("collection")
	app.queue_free()
	await process_frame
	await process_frame
	for problem: String in problems:
		push_error(problem)
	print("WORLD23_ART_QA ", count - problems.size(), "/", count)
	quit(0 if problems.is_empty() else 1)
