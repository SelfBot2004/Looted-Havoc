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
	var r: Dictionary=store.call("submit",{"id":"qa-world25-%d"%n,"type":kind,"payload":args,"expected_revision":store.call("revision")})
	_check(bool(r.get("ok",false)),kind+" "+str(args)+" "+str(r.get("error_code","")))
	return bool(r.get("ok",false))
func _button(node: Node, label: String) -> Button:
	if node is Button and node.text == label:
		return node
	for child: Node in node.get_children():
		var target := _button(child,label)
		if target != null:
			return target
	return null
func _press(label: String) -> bool:
	var b := _button(app,label)
	_check(b != null and not b.disabled,"Enabled real button " + label)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true
func _world26_allowed() -> bool:
	var models: Script = load("res://src/domain/world/world_progression.gd")
	var model: Object = models.new()
	var state: Dictionary = model.call("world_view",store.call("snapshot"),"world_26")
	return bool(state.get("can_unlock",false))
func _clear_boss() -> bool:
	var world := "world_25"
	for action_name: String in ["Breach","Breach","Strike","Strike"]:
		var prior: int = int(store.call("revision"))
		if not _press("Prepare for boss"):
			return false
		_check(int(store.call("revision")) > prior,"Prepare committed")
		prior = int(store.call("revision"))
		if not _press(action_name):
			return false
		_check(int(store.call("revision")) > prior,"Industrial Baron turn committed")
	var snapshot: Dictionary = store.call("snapshot")
	return bool(snapshot.get("worlds",{}).get(world,{}).get("boss_state",{}).get("cleared",false))
func _paint(name: String) -> void:
	for _i: int in range(4):
		await process_frame
	if not shot_dir.is_empty():
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		_check(img!=null and not img.is_empty() and img.save_png(shot_dir.path_join(name+".png"))==OK,"Renders "+name)
func _only_world() -> bool:
	var id := "world_25"
	app.set_meta("world_id",id)
	app.call("_go","World")
	app.call("_draw")
	_check(app.get("page")=="World","main entry World")
	_check(_texture(app,id+"/bg.webp")!=null and _texture(app,id+"/terrain.png")!=null,"Backdrop and terrain in real scene")
	_check(_texture(app,id+"/enemy.png")!=null,"Rival portrait from manifest in real scene")
	for j in range(1,6):
		var b := "b_25_%02d"%j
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
	for _wait: int in range(50):
		await process_frame
	var existing: Dictionary=store.call("snapshot")
	if existing.get("progression",{}).get("world_id","")!="world_25":
		_check(false,"Expected a promoted seed with legal real campaign progress")
		_exit()
		return
	_check(true,"Promoted test save from actual campaign gates")
	_only_world()
	await _paint("world25-stage-five-"+str(root.size.x))
	var land:=_texture(app,"world_25/terrain.png")
	if land!=null:
		var clip: Control=land.get_parent()
		for j in range(1,6):
			var spr:=_texture(app,"world_25/b_25_%02d/s05.png"%j)
			_check(spr!=null and clip.get_global_rect().grow(1).encloses(spr.get_global_rect()),"actual final sprite within clipped board %d"%j)
	var before_boss: Dictionary = store.call("snapshot")
	_check(bool(before_boss.get("worlds",{}).get("world_25",{}).get("completed_once",false)),"World 25 completion persisted pending boss")
	_check(not _world26_allowed(),"World 26 remains locked until Industrial Baron defeated")
	var thumb := _texture(app,"world_25/boss_05/portrait.png")
	_check(thumb != null,"World 25 chapter card contains Industrial Baron portrait")
	if thumb != null:
		for _settle in range(3):
			await process_frame
		var scroll_view: ScrollContainer = app.get("scroll")
		scroll_view.ensure_control_visible(thumb)
		await _paint("world25-boss-portrait-"+str(root.size.x))
	if _press("View chapter boss"):
		_check(app.get("page")=="Boss","Open Boss from World 25 chapter card")
		_check(_texture(app,"world_25/boss_05/full_body.png")!=null,"Boss page contains Industrial Baron full body")
		await _paint("world25-boss-body-"+str(root.size.x))
		_check(_clear_boss(),"Native UI defeated all three Industrial Baron phases")
		_check(_world26_allowed(),"World 26 next gate available after clear, not opened")
	app.call("_go","Map")
	_check(ResourceLoader.exists("res://assets/ui/world-emblems/world_25.png"),"existing medallion retained")
	app.call("_go","Home")
	for motif in ["briefcase","train","skyline"]:
		_check(_texture(app,"world_25/symbol_25_%s.png"%motif)!=null,"home motif "+motif)
	app.set_meta("collection_filter",{"type":"card","query":"Headquarters"})
	app.call("_go","Collection")
	_check(_texture(app,"items/card_25_06.png")!=null,"chapter 25 card found by live Collection filter")
	app.queue_free()
	await process_frame
	_exit()
func _exit() -> void:
	print("WORLD25_UI_REAL ",n-failures.size(),"/",n)
	for a: String in failures:
		push_error(a)
	quit(0 if failures.is_empty() else 1)
