extends SceneTree
var app: Control
var store: Node
var total := 0
var bad := 0
const WORLD := "world_15"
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
		buildings.append({"id":"b_14_%02d" % i,"purchased_stage":5,"damage":0})
	candidate["worlds"]["world_14"]={"world_id":"world_14","unlocked":true,"completed_once":true,"completion_claimed":true,
		"buildings":buildings,"boss_state":{"cleared":false,"phase":0}}
	candidate["wallet"]["gold"] = 5_000_000
	candidate["wallet"]["materials"] = 20_000
	return {"ok":true}
func _run() -> void:
	var args := OS.get_cmdline_user_args();root.size=Vector2i(360,780)
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate();root.add_child(app);await process_frame
	app.call("_start_playing");store=root.get_node("GameStore")
	app.call("_go","Map")
	ok(asset(app,"world_15/map.png")!=null,"Reviewed canon medallion")
	var closed: Dictionary=app.call("_submit","UnlockWorld",{"world_id":WORLD})
	ok(not closed.get("ok",false),"World 15 never opens before World 14 completed")
	store.register_handler("FixturePriorWorld15",_fixture)
	submit("FixturePriorWorld15",{})
	submit("UnlockWorld",{"world_id":WORLD})
	app.set_meta("world_id",WORLD);app.call("_go","World")
	ok(asset(app,"world_15/enemy.png")!=null,"Ember Dragons key")
	ok(asset(app,"world_15/bg.webp")!=null,"World 15 authentic backdrop")
	ok(asset(app,"world_15/terrain.png")!=null,"World 15 authentic terrain")
	for i: int in range(1,6):
		var b := "b_15_%02d" % i
		for stage: int in range(1,6):
			var p := "world_15/%s/s%02d.png" % [b,stage]
			ok(asset(app,p)==null,"No premature sprite "+p)
			submit("UpgradeBuilding",{"world_id":WORLD,"building_id":b})
			ok(asset(app,p)!=null,"Exact committed sprite "+p)
	await process_frame
	await process_frame
	var t := asset(app,"world_15/terrain.png")
	if t != null:
		for i: int in range(1,6):
			var b := asset(app,"world_15/b_15_%02d/s05.png" % i)
			ok(b!=null and b.get_parent()==t and (t.get_parent() as Control).get_global_rect().grow(1).encloses(b.get_global_rect()),"Stage 5 anchor/clip "+str(i))
	if not args.is_empty():
		await RenderingServer.frame_post_draw
		ok(root.get_texture().get_image().save_png(args[0])==OK,"Actual screenshot")
	submit("ClaimWorldCompletion",{"world_id":WORLD})
	ok(asset(app,"world_15/boss_03/portrait.png")!=null,"Elder Dragon world-page portrait binds exact canon ID")
	app.call("_go","Boss")
	ok(asset(app,"world_15/boss_03/full_body.png")!=null,"Canonical distinct Elder Dragon full-body on boss screen")
	var spec0: Dictionary=app.call("_submit","UnlockWorld",{"world_id":"world_16"})
	ok(not spec0.get("ok",false),"World 16 requires actual Elder Dragon clear")
	for move: String in ["breach","breach","strike","strike"]:
		submit("PrepareBoss",{"world_id":WORLD})
		submit("ResolveBossPhase",{"world_id":WORLD,"move":move})
	var actual: Dictionary=store.call("snapshot")
	ok(actual["worlds"][WORLD]["boss_state"].get("cleared",false),"Real Elder Dragon phases cleared without fixture")
	submit("UnlockWorld",{"world_id":"world_16"})
	submit("UnlockWorld",{"world_id":WORLD})
	app.call("_go","Home")
	for id: String in ["scale","egg","flame"]:
		ok(asset(app,"world_15/symbol_15_"+id+".png")!=null,"Canonical motif "+id)
	app.call("_go","Collection")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/items/catalogue.json"))
	for i: int in range(1,7):
		var id := "card_15_%02d" % i
		app.set_meta("collection_filter",{"type":"card","query":catalog.items[id].name})
		app.set_meta("item_offset",0)
		app.call("_draw")
		ok(asset(app,"items/"+id+".png")!=null,"Canonical card "+id)
	var frag: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://calibration/manifest.json"))
	var count := 0
	for row: Dictionary in frag.get("records",[]):
		var path: String = row.get("path","")
		if not path.begins_with("world_15/") and not path.begins_with("items/card_15_"): continue
		count += 1
		var uri := "res://calibration/runtime/"+path
		ok(ResourceLoader.exists(uri,"Texture2D") and ResourceLoader.load(uri) is Texture2D,"Import "+path)
	ok(count==40,"Exact 40 art assets imported")
	print("WORLD_15_QA ",total-bad,"/",total)
	quit(0 if bad==0 else 1)
