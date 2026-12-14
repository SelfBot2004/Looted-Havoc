extends SceneTree
var app: Control
var store_node: Node
var seq := 0
var count := 0
var issues: Array[String] = []
var shots := ""
func _initialize() -> void:
	_run.call_deferred()
func ok(v: bool, context: String) -> void:
	count += 1
	if not v: issues.append(context)
func tex(n: Node,rel: String) -> TextureRect:
	if n is TextureRect and n.get_meta("calibration_key","") == rel:
		return n
	for child: Node in n.get_children():
		var t := tex(child,rel)
		if t != null: return t
	return null
func _issue(kind: String,payload: Dictionary = {}) -> Dictionary:
	seq += 1
	return store_node.call("submit",{"id":"world24-fixture:%d" % seq,"type":kind,"expected_revision":store_node.call("revision"),"payload":payload})
func must(kind: String,payload: Dictionary = {}) -> bool:
	var res := _issue(kind,payload)
	var v := bool(res.get("ok",false))
	ok(v,kind+" "+str(payload)+" "+str(res.get("error_code","")))
	return v
func fund(s: Dictionary,_p: Dictionary,_c: Dictionary) -> Dictionary:
	s["wallet"]["gold"] = 100_000_000_000
	s["wallet"]["materials"] = 1_000_000
	return {"ok":true}
func _capture(name: String) -> void:
	if shots.is_empty(): return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	ok(image != null and image.save_png(shots.path_join(name+".png")) == OK,"record "+name)
func _run() -> void:
	root.size = Vector2i(360,780)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): shots = args[0]
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	store_node = root.get_node("GameStore")
	store_node.register_handler("FixtureWorld09Fund",fund)
	must("FixtureWorld09Fund")
	ok(not bool(_issue("UnlockWorld",{"world_id":"world_24"}).get("ok",false)),"cannot skip ahead")
	for n: int in range(1,24):
		var w := "world_%02d" % n
		if n > 1 and not must("UnlockWorld",{"world_id":w}): break
		for i: int in range(1,6):
			for j: int in range(1,6):
				if not must("UpgradeBuilding",{"world_id":w,"building_id":"b_%02d_%02d" % [n,i]}): break
		if not must("ClaimWorldCompletion",{"world_id":w}): break
		if n in [5,10,15,20]: clear_boss(w)
	if must("UnlockWorld",{"world_id":"world_24"}):
		app.set_meta("world_id","world_24")
		app.call("_go","World")
		ok(tex(app,"world_24/bg.webp")!=null and tex(app,"world_24/terrain.png")!=null and tex(app,"world_24/enemy.png")!=null,"bound authored assets")
		await _capture("w24-fresh")
		for slot: int in range(1,6):
			var building_id := "b_24_%02d" % slot
			for stage: int in range(1,6):
				var p := "world_24/%s/s%02d.png" % [building_id,stage]
				ok(tex(app,p)==null,"next sprite not prematurely visible "+p)
				if must("UpgradeBuilding",{"world_id":"world_24","building_id":building_id}):
					app.call("_draw"); await process_frame
					ok(tex(app,p)!=null,"purchased sprite mounted "+p)
		var terrain := tex(app,"world_24/terrain.png")
		for slot: int in range(1,6):
			var t := tex(app,"world_24/b_24_%02d/s05.png" % slot)
			ok(terrain != null and t != null and t.get_parent() == terrain and (terrain.get_parent() as Control).get_global_rect().grow(1.0).encloses(t.get_global_rect()),"stage5 board bounds plot %d" % slot)
		await _capture("w24-developed")
		must("ClaimWorldCompletion",{"world_id":"world_24"})
		app.call("_go","Home")
		for k: String in ["clapperboard","film_reel","star"]:
			ok(tex(app,"world_24/symbol_24_%s.png" % k)!=null,"Home catalogue motif "+k)
		for pair: Array in [["Clapperboard",1],["Film reel",2],["Star",3],["Film studio",4],["Celebrity mansion",5],["Premiere theatre",6]]:
			app.set_meta("collection_filter",{"type":"card","query":pair[0]})
			app.set_meta("item_offset",0)
			app.call("_go","Collection"); app.call("_draw"); await process_frame
			ok(tex(app,"items/card_24_%02d.png" % pair[1])!=null,"collection card "+pair[0])
	for msg: String in issues: push_error(msg)
	print("WORLD24_ART_GATE ",count-issues.size(),"/",count," checks")
	quit(0 if issues.is_empty() else 1)
func clear_boss(w: String) -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies/encounters.json"))
	for spec: Dictionary in cfg["bosses"]:
		if spec.get("world_id") != w: continue
		for _turn: int in range(24):
			var state: Dictionary = store_node.call("snapshot")["worlds"][w]["boss_state"]
			if bool(state.get("cleared",false)): return
			var choices: Array = spec["phases"][int(state.get("phase_index",0))]["allowed"]
			if not must("PrepareBoss",{"world_id":w}) or not must("ResolveBossPhase",{"world_id":w,"move":choices[0]}): return
	ok(false,"prior boss failed to clear")
