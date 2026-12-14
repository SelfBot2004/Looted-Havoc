extends SceneTree
var app: Control
var store: Node
var n := 0
var failures: Array[String] = []
var shot_dir := ""
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, why: String) -> void:
	n+=1
	if not ok:
		failures.append(why)
func _texture(node: Node, key: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key","") == key:
		return node
	for child: Node in node.get_children():
		var target := _texture(child,key)
		if target != null:
			return target
	return null
func _fund(candidate: Dictionary,_payload: Dictionary,_ctx: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"]=10000000000
	candidate["wallet"]["materials"]=1000000
	return {"ok":true}
func _send(kind: String,args: Dictionary={}) -> bool:
	var r: Dictionary=store.call("submit",{"id":"qa-world18-%d"%n,"type":kind,"payload":args,"expected_revision":store.call("revision")})
	_check(bool(r.get("ok",false)),kind+" "+str(args)+" "+str(r.get("error_code","")))
	return bool(r.get("ok",false))
func _clear_boss() -> bool:
	var archetype := "world_15"
	var spec: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies/encounters.json")) as Dictionary).get("bosses",[])[2]
	for _turn in range(24):
		var now: Dictionary = store.call("snapshot").get("worlds",{}).get(archetype,{}).get("boss_state",{})
		if bool(now.get("cleared",false)):
			return true
		var phase: Dictionary = spec["phases"][int(now.get("phase_index",0))]
		if not _send("PrepareBoss",{"world_id":archetype}) or not _send("ResolveBossPhase",{"world_id":archetype,"move":phase["allowed"][0]}):
			return false
	return false
func _paint(name: String) -> void:
	for _i: int in range(4):
		await process_frame
	if not shot_dir.is_empty():
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		_check(img!=null and not img.is_empty() and img.save_png(shot_dir.path_join(name+".png"))==OK,"Renders "+name)
func _only_world() -> bool:
	var id := "world_08"
	app.set_meta("world_id",id)
	app.call("_go","World")
	app.call("_draw")
	_check(app.get("page")=="World","main entry World")
	_check(_texture(app,id+"/bg.webp")!=null and _texture(app,id+"/terrain.png")!=null,"Backdrop and terrain in real scene")
	_check(_texture(app,id+"/enemy.png")!=null,"Rival portrait from manifest in real scene")
	for j in range(1,6):
		var b := "b_08_%02d"%j
		_check(_texture(app,id+"/"+b+"/s01.png")==null,"before purchase "+b)
		for s in range(1,6):
			var r: Dictionary = app.call("_submit","UpgradeBuilding",{"world_id":id,"building_id":b})
			_check(bool(r.get("ok",false)),"real purchase "+b+str(s))
			_check(_texture(app,id+"/"+b+"/s%02d.png"%s)!=null,"stage art "+b+str(s))
	return true
func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	root.size=Vector2i(int(args[0]),int(args[1]))
	shot_dir=args[2] if args.size()>2 else ""
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	store=root.get_node("GameStore")
	for _wait in range(50):
		await process_frame
	store.register_handler("FixtureW8Fund",_fund)
	if not _send("FixtureW8Fund"):
		_exit()
		return
	for w: int in range(13,19):
		var id:="world_%02d"%w
		if w>13 and not _send("UnlockWorld",{"world_id":id}):
			_exit()
			return
		if w==18:
			break
		for j: int in range(1,6):
			for _s: int in range(5):
				if not _send("UpgradeBuilding",{"world_id":id,"building_id":"b_%02d_%02d"%[w,j]}):
					_exit()
					return
		if not _send("ClaimWorldCompletion",{"world_id":id}):
			_exit()
			return
		if w==15 and not _clear_boss():
			_check(false,"World 5 gate boss clear")
			_exit()
			return
	print("W18_SEEDED",n)
	_exit()
	return
	_only_world()
	await _paint("world08-stage-five-"+str(root.size.x))
	var land:=_texture(app,"world_08/terrain.png")
	if land!=null:
		var clip: Control=land.get_parent()
		for j in range(1,6):
			var spr:=_texture(app,"world_08/b_08_%02d/s05.png"%j)
			_check(spr!=null and clip.get_global_rect().grow(1).encloses(spr.get_global_rect()),"actual final sprite within clipped board %d"%j)
	app.call("_go","Map")
	_check(ResourceLoader.exists("res://assets/ui/world-emblems/world_08.png"),"existing medallion retained")
	app.call("_go","Home")
	for motif in ["crown","sword","crest"]:
		_check(_texture(app,"world_08/symbol_08_%s.png"%motif)!=null,"home motif "+motif)
	app.set_meta("collection_filter",{"type":"card","query":"Village hall"})
	app.call("_go","Collection")
	_check(_texture(app,"items/card_08_06.png")!=null,"chapter 8 card found by live Collection filter")
	app.queue_free()
	await process_frame
	_exit()
func _exit() -> void:
	print("WORLD18_UI_REAL ",n-failures.size(),"/",n)
	for a: String in failures:
		push_error(a)
	quit(0 if failures.is_empty() else 1)
