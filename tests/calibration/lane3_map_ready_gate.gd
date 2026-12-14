extends SceneTree
## Native scene + production Store. Use fresh XDG. Optional CLI candidate path, then screenshot folder.
var app: Control
var domain: RefCounted
var store: Node
var passed := 0
var count := 0
var seq := 0
var shots := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	count += 1
	if ok:
		passed += 1
	else:
		push_error(label)

func _fund(s: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	s.wallet.gold = 100_000_000
	s.wallet.materials = 100_000
	return {"ok":true}

func _command(cmd: String, payload: Dictionary = {}, expect_success: bool = true) -> Dictionary:
	seq += 1
	var outcome: Dictionary = store.call("submit", {"id":"lane3-map-%d" % seq,"type":cmd,"payload":payload,"expected_revision":store.call("revision")})
	_check(bool(outcome.get("ok",false))==expect_success, cmd+" "+str(payload)+" "+str(outcome.get("error_code","")))
	return outcome

func _controls(node: Node, kind: String) -> Array:
	var items: Array = [node] if node.is_class(kind) else []
	for child: Node in node.get_children():
		items.append_array(_controls(child,kind))
	return items

func _row(id: String) -> Control:
	for panel: Control in app.get("body").get_children():
		if panel.get_meta("map_row_world_id","")==id:
			return panel
	return null

func _status(id: String, display: String, marker: String) -> void:
	var row:=_row(id)
	_check(row!=null,"Map row "+id)
	if row==null:
		return
	var labels:=_controls(row,"Label")
	var icons:=_controls(row,"TextureRect")
	_check(labels.size()>=2 and labels[1].text==display,"Expected status "+id+" "+display)
	_check(icons.any(func(icon: TextureRect) -> bool: return icon.get_meta("ui_illustration","")==marker),"Expected decorative map pin "+marker+" for "+id)

func _button(node: Node, label: String) -> Button:
	for b: Button in _controls(node,"Button"):
		if b.text==label:
			return b
	return null

func _click(button: Button) -> void:
	_check(button!=null and not button.disabled,"Reachable native action")
	if button==null or button.disabled:
		return
	app.get("scroll").ensure_control_visible(button)
	await process_frame
	await process_frame
	for pressed: bool in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=button.get_global_rect().get_center()
		click.global_position=click.position
		click.pressed=pressed
		root.push_input(click,true)
		await process_frame

func _map() -> void:
	if app.get("page")=="Map":
		app.call("_draw")
	else:
		app.call("_go","Map")
	await process_frame
	await process_frame

func _complete(n: int) -> void:
	var world_id: String="world_%02d" % n
	for index: int in range(1,6):
		for stage: int in range(5):
			_command("UpgradeBuilding",{"world_id":world_id,"building_id":"b_%02d_%02d" % [n,index]})
	_command("ClaimWorldCompletion",{"world_id":world_id})

func _boss(n: int) -> void:
	var world_id: String="world_%02d" % n
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies/encounters.json"))
	var rows: Array = config["bosses"].filter(func(row: Dictionary)->bool:return row.get("world_id")==world_id)
	var spec: Dictionary=rows[0]
	for attempt: int in range(24):
		var snapshot: Dictionary=store.call("snapshot")
		var state: Dictionary=snapshot["worlds"][world_id]["boss_state"]
		if state.get("cleared",false):
			return
		var phase: Dictionary=spec["phases"][int(state.get("phase_index",0))]
		_command("PrepareBoss",{"world_id":world_id})
		_command("ResolveBossPhase",{"world_id":world_id,"move":phase["allowed"][0]})
	_check(false,"Boss must clear "+world_id)

func _proof(tag: String, row: Control) -> void:
	if shots.is_empty():
		return
	app.get("scroll").ensure_control_visible(row)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(shots.path_join(tag+".png"))==OK,"Saved native Map proof")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()>1:
		shots=args[1]
	root.size=Vector2i(360,780)
	app=load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	domain=app.get("domain_bindings")
	if args.size()>0 and not args[0].is_empty():
		var code:=GDScript.new()
		code.source_code=FileAccess.get_file_as_string(args[0])
		if code.reload()!=OK:
			push_error("Could not compile isolated candidate")
			quit(2)
			return
		var loaded: RefCounted=code.new()
		loaded.call("install",domain.get("modules"))
		app.set("domain_bindings",loaded)
		domain=loaded
	app.call("_start_playing")
	store=root.get_node("GameStore")
	store.call("register_handler","FixtureFunds",_fund)
	_command("FixtureFunds")
	await _map()
	_status("world_02","Finish Prehistoric Wilderness first.","map_pin_locked")
	var before: Dictionary=store.call("snapshot")
	await _click(_button(_row("world_02"),"Inspect"))
	_check(app.get("page")=="World" and app.get_meta("world_id","")=="world_02","Blocked destination still previews")
	_check(_button(app.get("body"),"Unlock world")==null and store.call("snapshot")==before,"Blocked Inspect is read-only, no unlock action")
	_complete(1)
	await _map()
	_status("world_02","Ready to unlock","map_pin_unselected")
	_status("world_03","Finish Ancient Egypt first.","map_pin_locked")
	await _proof("ready-normal",_row("world_02"))
	_command("UpdateSettings",{"accessibility":{"font_scale":1.8}})
	await _map()
	_status("world_02","Ready to unlock","map_pin_unselected")
	await _proof("ready-180",_row("world_02"))
	_command("UpdateSettings",{"accessibility":{"font_scale":1.0}})
	await _map()
	before=store.call("snapshot")
	await _click(_button(_row("world_02"),"Inspect"))
	_check(app.get("page")=="World" and before==store.call("snapshot") and not before["worlds"].has("world_02"),"Ready Inspect is read-only and still unvisited")
	await _click(_button(app.get("body"),"Unlock world"))
	_check(store.call("snapshot")["worlds"]["world_02"]["unlocked"],"Explicit Unlock control is the only unlock")
	await _map()
	_status("world_02","Current world","map_pin_current")
	_status("world_01","Complete","map_world_complete")
	_command("UnlockWorld",{"world_id":"world_01"})
	await _map()
	_status("world_02","Unlocked","map_pin_unselected")
	_status("world_01","Current world · Complete","map_pin_current")
	var denied:=_command("UnlockWorld",{"world_id":"secret_twilight_forest"},false)
	_check(denied.get("error_code")=="LOCKED_CONTENT","Unearned secret remains denied")
	for i: int in range(2,12):
		_command("UnlockWorld",{"world_id":"world_%02d" % i})
		_complete(i)
		if i%5==0:
			if i==5:
				await _map()
				_status("world_06","Defeat Ancient Emperor first.","map_pin_locked")
			_boss(i)
			if i==5:
				await _map()
				_status("world_06","Ready to unlock","map_pin_unselected")
	_command("UnlockWorld",{"world_id":"secret_twilight_forest"})
	before=store.call("snapshot")
	_check(before["progression"]["secret_world_id"]=="secret_twilight_forest" and before["progression"]["world_id"]=="world_11","Earned secret still selects base campaign world correctly")
	await _map()
	_check(_row("secret_twilight_forest")==null,"Existing secret discoverability is unchanged; no new Map route")
	_status("world_11","Current world · Complete","map_pin_current")
	_status("world_12","Ready to unlock","map_pin_unselected")
	await _click(_button(_row("world_12"),"Inspect"))
	_check(before==store.call("snapshot") and app.get_meta("world_id","")=="world_12","Inspect never consumes readiness or exits the selected secret state")
	print("LANE3_MAP_READY ",passed,"/",count)
	quit(0 if passed==count else 1)
