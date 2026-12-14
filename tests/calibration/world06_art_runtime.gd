extends SceneTree
## Runtime art QA. Use an isolated XDG directory; fixture gold is test-only.
var app: Control
var store_node: Node
var count := 0
var problems: Array[String] = []
var shot_dir := ""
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
	var result: Dictionary = app.call("_submit", kind, payload)
	_check(bool(result.get("ok", false)), kind + " " + str(payload) + " "+str(result.get("error_code", "")))
	return bool(result.get("ok", false))

func _fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 1_000_000
	candidate["wallet"]["materials"] = 10_000
	return {"ok": true}

func _prior_boss_fixture(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	var previous: Dictionary = candidate.get("worlds",{}).get("world_05",{})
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
	for number: int in range(1, 7):
		_check(_texture(app, "world_%02d/map.png" % number) != null, "Map icon %d" % number)
	_check(_texture(app, "world_07/map.png") == null, "Unillustrated world has no borrowed icon")
	await _capture("map")
	for number: int in range(1, 7):
		app.set_meta("world_id", "world_%02d" % number)
		_go("World")
		_check(_texture(app, "world_%02d/enemy.png" % number) != null, "Exact world enemy art %d" % number)
		_check(_texture(app, "world_01/bg.webp") != null if number == 1 else _texture(app, "world_01/bg.webp") == null,
			"World 1 terrain/backdrop cannot leak to other worlds %d" % number)
	for number: int in [1, 2, 3, 4, 5, 6]:
		var world_id := "world_%02d" % number
		app.set_meta("world_id", world_id)
		_go("World")
		if number == 6:
			var closed: Dictionary = app.call("_submit", "UnlockWorld", {"world_id":world_id})
			_check(not closed.get("ok",false),"World 6 locked until boss clear")
			store_node.register_handler("FixturePriorBoss", _prior_boss_fixture)
			_command("FixturePriorBoss")
		if number > 1:
			_command("UnlockWorld", {"world_id":world_id})
		for index: int in range(1, 6):
			var building_id := "b_%02d_%02d" % [number,index]
			for stage: int in range(1, 6):
				var rel := "%s/%s/s%02d.png" % [world_id, building_id, stage]
				_check(_texture(app, rel) == null, "No premature stage " + rel)
				if _command("UpgradeBuilding", {"world_id":world_id,"building_id":building_id}):
					_check(_texture(app, rel) != null, "Correct purchased artwork " + rel)
		await process_frame
		await process_frame
		if number == 1:
			var terrain := _texture(app, "world_01/terrain.png")
			if terrain != null:
				var clip: Control = terrain.get_parent()
				for i: int in range(1, 6):
					var asset := _texture(app, "world_01/b_01_%02d/s05.png" % i)
					_check(asset != null and clip.get_global_rect().grow(1.0).encloses(asset.get_global_rect()), "Stage 5 lies within board %d" % i)
			else:
				_check(false, "Stage 5 terrain")
			await _capture("world-01")
		if number > 1:
			var terrain := _texture(app, world_id + "/terrain.png")
			_check(terrain != null and _texture(app, world_id + "/bg.webp") != null, world_id + " backdrop and terrain present")
			if terrain != null:
				var clip: Control = terrain.get_parent()
				for i: int in range(1, 6):
					var asset := _texture(app, "%s/b_%02d_%02d/s05.png" % [world_id,number,i])
					_check(asset != null and asset.get_parent() == terrain and clip.get_global_rect().grow(1.0).encloses(asset.get_global_rect()), world_id + " stage 5 anchored and within board %d" % i)
			await _capture("world-%02d" % number)
		_command("ClaimWorldCompletion", {"world_id":world_id})
	_go("Home")
	for motif: String in ["lantern","silk","porcelain"]:
		_check(_texture(app,"world_06/symbol_06_"+motif+".png")!=null,"Imperial China motif "+motif)
	_go("Collection")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items/catalogue.json"))
	var items: Dictionary = catalog.get("items", {})
	for i: int in range(1, 7):
		var card_id := "card_06_%02d" % i
		var label: String = items.get(card_id, {}).get("name", "")
		_check(not label.is_empty(), "Canonical card item: "+card_id)
		app.set_meta("collection_filter", {"type":"card","query":label})
		app.set_meta("item_offset",0)
		_go("Collection")
		_check(_texture(app, "items/"+card_id+".png") != null, "World 6 card icon "+card_id)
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
	print("CHAPTER_ART_QA ", count - problems.size(), "/", count)
	quit(0 if problems.is_empty() else 1)
