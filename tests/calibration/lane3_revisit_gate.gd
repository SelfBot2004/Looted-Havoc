extends SceneTree
## Native game scene and Store; test-only funds/season archive. Use isolated XDG.
var app:Control
var store:Node
var total:=0
var passes:=0
var sequence:=0
const ONE:="world_01"
const TWO:="world_02"
const SEASON:="event_world_lantern_fair"
func _initialize()->void:
	_run.call_deferred()
func _test(ok:bool,why:String)->void:
	total+=1
	if ok:
		passes+=1
	else:
		push_error(why)
func _fixture(state:Dictionary,_p:Dictionary,_c:Dictionary)->Dictionary:
	state.wallet.gold=100000
	state.wallet.materials=5000
	state["event_archive"]["seen_seasons"]={"lantern_fair":true}
	return {"ok":true}
func _issue(cmd:String,payload:Dictionary={})->Dictionary:
	sequence+=1
	return store.call("submit",{"id":"revisit-%d"%sequence,"type":cmd,"expected_revision":store.call("revision"),"payload":payload})
func _find(node:Node,title:String,kind:String)->Control:
	if node is Control and node.is_class(kind) and node.text==title:
		return node
	for c:Node in node.get_children():
		var result:=_find(c,title,kind)
		if result!=null:return result
	return null
func _row(id:String)->Control:
	for child:Control in app.get("body").get_children():
		if child.get_meta("map_row_world_id","")==id:return child
	return null
func _tap(node:Node,title:String)->void:
	var b:=_find(node,title,"Button") as Button if node!=null else null
	_test(b!=null and not b.disabled,"Visible functional button "+title)
	if b==null or b.disabled:return
	app.get("scroll").ensure_control_visible(b)
	await process_frame
	await process_frame
	for pressed:bool in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		click.position=b.get_global_rect().get_center()
		click.global_position=click.position
		root.push_input(click,true)
		await process_frame
	await process_frame
func _go(page:String)->void:
	app.call("_go",page)
	await process_frame
	await process_frame
func _active()->String:
	return store.call("snapshot").progression.world_id
func _snapshot()->Dictionary:
	return store.call("snapshot")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	root.size=Vector2i(360,780)
	app=load("res://src/ui/main.tscn").instantiate()
	if args.size()>0:
		var script:=GDScript.new()
		script.source_code=FileAccess.get_file_as_string(args[0])
		if script.reload()!=OK:
			quit(2)
			return
		app.set_script(script)
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	store=root.get_node("GameStore")
	store.call("register_handler","Fixture",_fixture)
	var diagnostic := _issue("Fixture")
	_test(diagnostic.get("ok",false),"Test fixture "+str(diagnostic))
	for b:int in range(1,6):
		for n:int in range(5):
			_test(_issue("UpgradeBuilding",{"world_id":ONE,"building_id":"b_01_%02d"%b}).get("ok",false),"Actual World 1 stage")
	_test(_issue("ClaimWorldCompletion",{"world_id":ONE}).get("ok",false),"One legitimate completion claim")
	await _go("Map")
	await _tap(_row(TWO),"Inspect")
	_test(_active()==ONE,"Preview does not pay or switch")
	await _tap(app.get("body"),"Unlock world")
	_test(_active()==TWO,"Explicit Unlock changes active world")
	await _go("Map")
	var before:=_snapshot()
	await _tap(_row(ONE),"Inspect")
	_test(_snapshot()==before and app.get("page")=="World","Completed-world Inspect is read-only and displays World screen")
	_test(_find(app.get("body"),"Claim completion reward","Button")==null and _find(app.get("body"),"Claim reward","Button")==null,"Previously claimed reward is not offered")
	await _tap(app.get("body"),"Back to current world")
	_test(_snapshot()==before and _find(app.get("body"),"Ancient Egypt","Label")!=null and not app.has_meta("world_id"),"Return from Inspect is navigation only")
	await _go("Map")
	await _tap(_row(ONE),"Inspect")
	await _tap(app.get("body"),"Visit world")
	_test(_active()==ONE and _snapshot().wallet==before.wallet and _snapshot().worlds[ONE].completion_claimed,"Visiting completed world selects deliberately but never pays again")
	var replay_before:=_snapshot()
	var duplicate:=_issue("ClaimWorldCompletion",{"world_id":ONE})
	_test(duplicate.get("error_code")=="DUPLICATE_CLAIM" and _snapshot()==replay_before,"Duplicate reward command has no mutation")
	await _go("Map")
	await _tap(_row(TWO),"Inspect")
	await _tap(app.get("body"),"Visit world")
	_test(_active()==TWO and _snapshot().wallet==before.wallet,"Visit another unlocked world returns without payout")
	await _go("Map")
	await _tap(_row(ONE),"Inspect")
	_test(app.get_meta("world_id","")==ONE and _active()==TWO,"A prior read-only inspection still lives while navigating")
	var denied:Dictionary=app.call("_submit","UnlockWorld",{"world_id":"world_40"})
	_test(not denied.get("ok",false) and _active()==TWO and app.get_meta("world_id","")==ONE,"Denied switch never drops current inspection")
	await _go("Map")
	await _tap(_row(SEASON),"Open seasonal world")
	_test(_snapshot().progression.seasonal_world_id==SEASON and _active()==TWO,"Explicit seasonal visit selects known season without changing campaign world")
	await _go("World")
	_test(_find(app.get("body"),"Lantern Fair","Label")!=null and not app.has_meta("world_id"),"World tab follows explicit seasonal arrival, not stale campaign preview")
	_test(_snapshot().worlds[ONE].completion_claimed and _snapshot().wallet==before.wallet,"Reward status and wallet survive inspection, return and seasonal visit")
	print("LANE3_REVISIT ",passes,"/",total)
	quit(0 if passes==total else 1)
