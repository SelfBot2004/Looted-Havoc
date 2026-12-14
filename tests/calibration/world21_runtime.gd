extends SceneTree
var app: Control
var store: Node
var total := 0
var bad := 0
const WORLD := "world_21"
func _initialize() -> void: _run.call_deferred()
func ok(cond: bool, label: String) -> void:
	total += 1
	if not cond:
		bad += 1
		push_error(label)
func asset(node: Node, path: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key", "") == path:
		return node
	for child: Node in node.get_children():
		var got := asset(child,path)
		if got != null: return got
	return null
func submit(kind: String, payload: Dictionary) -> bool:
	var res: Dictionary = app.call("_submit",kind,payload)
	ok(res.get("ok",false), "%s %s %s" % [kind,payload,res.get("error_code","")])
	return res.get("ok",false)
func _fixture(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	var buildings: Array[Dictionary] = []
	for i: int in range(1,6):
		buildings.append({"id":"b_20_%02d" % i,"purchased_stage":5,"damage":0})
	candidate["worlds"]["world_20"]={"world_id":"world_20","unlocked":true,"completed_once":true,"completion_claimed":true,
		"buildings":buildings,"boss_state":{"cleared":true,"phase":3}}
	candidate["wallet"]["gold"] = 100_000_000
	candidate["wallet"]["materials"] = 20_000
	return {"ok":true}
func _run() -> void:
	var args := OS.get_cmdline_user_args();root.size=Vector2i(360,780)
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate();root.add_child(app);await process_frame
	app.call("_start_playing");store=root.get_node("GameStore")
	app.call("_go","Map")
	ok(asset(app,"world_21/map.png")!=null,"Reviewed canon medallion")
	var closed: Dictionary=app.call("_submit","UnlockWorld",{"world_id":WORLD})
	ok(not closed.get("ok",false),"World 21 never opens before World 20 completed")
	store.register_handler("FixturePriorWorld21",_fixture)
	submit("FixturePriorWorld21",{})
	submit("UnlockWorld",{"world_id":WORLD})
	app.set_meta("world_id",WORLD);app.call("_go","World")
	ok(asset(app,"world_21/enemy.png")!=null,"Steam Barons key")
	ok(asset(app,"world_21/bg.webp")!=null,"World 21 authentic backdrop")
	ok(asset(app,"world_21/terrain.png")!=null,"World 21 authentic terrain")
	for i: int in range(1,6):
		var b := "b_21_%02d" % i
		for stage: int in range(1,6):
			var p := "world_21/%s/s%02d.png" % [b,stage]
			ok(asset(app,p)==null,"No premature sprite "+p)
			submit("UpgradeBuilding",{"world_id":WORLD,"building_id":b})
			ok(asset(app,p)!=null,"Exact committed sprite "+p)
	await process_frame
	await process_frame
	var t := asset(app,"world_21/terrain.png")
	if t != null:
		for i: int in range(1,6):
			var b := asset(app,"world_21/b_21_%02d/s05.png" % i)
			ok(b!=null and b.get_parent()==t and (t.get_parent() as Control).get_global_rect().grow(1).encloses(b.get_global_rect()),"Stage 5 anchor/clip "+str(i))
	if not args.is_empty():
		await RenderingServer.frame_post_draw
		ok(root.get_texture().get_image().save_png(args[0])==OK,"Actual screenshot")
	submit("ClaimWorldCompletion",{"world_id":WORLD})
	submit("UnlockWorld",{"world_id":"world_22"})
	submit("UnlockWorld",{"world_id":WORLD})
	app.call("_go","Home")
	for id: String in ["cog","steam_whistle","brass"]:
		ok(asset(app,"world_21/symbol_21_"+id+".png")!=null,"Canonical motif "+id)
	app.call("_go","Collection")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/items/catalogue.json"))
	for i: int in range(1,7):
		var id := "card_21_%02d" % i
		app.set_meta("collection_filter",{"type":"card","query":catalog.items[id].name})
		app.set_meta("item_offset",0)
		app.call("_draw")
		ok(asset(app,"items/"+id+".png")!=null,"Canonical card "+id)
	var frag: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://calibration/manifest.json"))
	var count := 0
	for row: Dictionary in frag.get("records",[]):
		var path: String = row.get("path","")
		if not path.begins_with("world_21/") and not path.begins_with("items/card_21_"): continue
		count += 1
		var uri := "res://calibration/runtime/"+path
		ok(ResourceLoader.exists(uri,"Texture2D") and ResourceLoader.load(uri) is Texture2D,"Import "+path)
	ok(count==38,"Exact 38 art assets imported")
	print("WORLD_21_QA ",total-bad,"/",total)
	quit(0 if bad==0 else 1)
