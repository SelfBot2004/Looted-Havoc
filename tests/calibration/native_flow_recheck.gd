extends SceneTree
## Isolated test fixture. Uses ordinary viewport pointer input and stock scene.
var ui: Control
var store_node: Node
var misses: Array[String] = []
var checks := 0
var _qa_seq := 0
var _photo_path := ""
func _initialize() -> void:
	_run.call_deferred()

func _verify(ok: bool, msg: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		misses.append(msg)

func _all(root_node: Node, prefix: String, exact: bool = false) -> Array[Button]:
	var out: Array[Button] = []
	if root_node is Button and root_node.is_visible_in_tree() and (root_node.text == prefix if exact else root_node.text.begins_with(prefix)):
		out.append(root_node)
	for child: Node in root_node.get_children():
		out.append_array(_all(child,prefix,exact))
	return out

func _text(root_node: Node, fragment: String) -> bool:
	if root_node is Label and root_node.is_visible_in_tree() and root_node.text.contains(fragment):
		return true
	for child: Node in root_node.get_children():
		if _text(child,fragment):
			return true
	return false

func _find(prefix: String, index: int = 0, exact: bool = false) -> Button:
	var results := _all(ui,prefix,exact)
	return results[index] if index < results.size() else null

func _frames() -> void:
	await process_frame
	await process_frame

func _point(button: Button) -> Vector2:
	if ui.get("scroll").is_ancestor_of(button):
		ui.get("scroll").ensure_control_visible(button)
		await _frames()
	return button.get_global_rect().get_center()

func _click(point: Vector2) -> void:
	for is_down: bool in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = point
		e.global_position = point
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = is_down
		root.push_input(e,true)

func _choose(prefix: String, index: int = 0, exact: bool = false) -> bool:
	var control := _find(prefix,index,exact)
	if control == null:
		_verify(false,"Missing " + prefix)
		return false
	var target: Vector2 = await _point(control)
	print("TAP ", prefix, " @",target," disabled=",control.disabled)
	_click(target)
	await _frames()
	return true

func _snap() -> Dictionary:
	return store_node.call("snapshot")

func _total_spins() -> int:
	var stats: Dictionary = store_node.call("stats_snapshot")
	return int(stats.get("paid_spins",-1))

func _event(event_type: String) -> Dictionary:
	for event: Dictionary in ui.get("last_result").get("events", []):
		if event.get("type","") == event_type:
			return event
	return {}

func _fixture(candidate: Dictionary, payload: Dictionary, _context: Dictionary) -> Dictionary:
	if payload.has("gold"):
		candidate["wallet"]["gold"] = int(payload["gold"])
	if payload.has("materials"):
		candidate["wallet"]["materials"] = int(payload["materials"])
	if payload.has("seed"):
		candidate["rng_streams"]["slots"] = int(payload["seed"])
	return {"ok":true}

func _mut(payload: Dictionary) -> void:
	_qa_seq += 1
	var command: Dictionary = {"id":"native-flow-%d" % _qa_seq, "type":"QAFlow", "expected_revision":store_node.call("revision"),"payload":payload}
	var result: Dictionary = store_node.call("submit", command)
	_verify(bool(result.get("ok")), "Fixture mutation isolated " + str(payload))
	ui.call("_draw")
	await _frames()

func _photo(name: String) -> void:
	if _photo_path.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_photo_path+"/"+name+".png")

func _stage() -> int:
	var state := _snap()
	return int(state["worlds"]["world_01"]["buildings"][0].get("purchased_stage",0))

func _run() -> void:
	root.size = Vector2i(360,780)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_photo_path = args[0]
	ui = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _frames()
	store_node = root.get_node("GameStore")
	print("BOOT ", ui.get("page"), " root ",root.size," app ",ui.size," UDATA ",OS.get_user_data_dir())
	_verify(ui.get("page") == "Welcome","Fresh installed-like Welcome")
	await _choose("Skip tutorial and play")
	if ui.get("page") != "Home":
		_verify(false,"Native pointer input to Home")
		_finish()
		return
	_verify(true,"Native pointer input to Home")
	_verify(store_node.call("register_handler","QAFlow",_fixture),"Fixture callback registered")
	await _mut({"gold":1000,"materials":20,"seed":317})
	var initial_paid := _total_spins()
	await _choose("Spin",0,true)
	_verify(not _event("SpinResolved").is_empty(),"UI physical input yields genuine SpinResolved event")
	_verify(_total_spins() == initial_paid + 1,"One paid turn on one click")
	_verify(not _snap()["bonus_queue"].is_empty(),"Deterministic seed produced genuine bonus")
	_verify(_text(ui,"Stake") and _text(ui,"Gross") and _text(ui,"Net"),"Stake/Gross/Net presented distinctly")
	await _photo("seeded-bonus")
	var spin := _find("Spin",0,true)
	_verify(spin != null and spin.disabled,"Paid spin disabled during unresolved bonus")
	var bonus_paid := _total_spins()
	if spin != null:
		var at: Vector2 = await _point(spin)
		_click(at)
		_click(at)
		await _frames()
	_verify(_total_spins()==bonus_paid,"Double click on disabled paid spin cannot spend")
	var rounds := 0
	while not _snap()["bonus_queue"].is_empty() and rounds < 25:
		if not await _choose("Continue free spins",0,true):
			break
		rounds += 1
	_verify(rounds>0 and rounds<25 and _snap()["bonus_queue"].is_empty(),"Continue free spins UI completes queued bonus without dead end ("+str(rounds)+")")
	_verify(_total_spins()==bonus_paid,"No paid spin counted on bonus actions")
	await _choose("World",0,true)
	_verify(ui.get("page")=="World","World reachable by native nav")
	await _mut({"gold":0,"materials":0})
	var before := _snap()
	await _choose("Upgrade ·")
	_verify(_stage()==0 and _snap()["wallet"]==before["wallet"] and _snap()["revision"]==before["revision"],"Unaffordable attempt is atomic")
	_verify(_text(ui,"Not enough resources."),"Unaffordable rejection is visible")
	await _mut({"gold":1000,"materials":20})
	var before_gold := int(_snap()["wallet"]["gold"])
	await _choose("Upgrade ·")
	_verify(_stage()==1 and int(_snap()["wallet"]["gold"])<before_gold,"An affordable purchase changes stage and wallet once")
	var bought := _snap()
	_verify(store_node.call("boot").get("ok",false),"Saved state reopens from disk")
	_verify(_stage()==1 and _snap()["wallet"]==bought["wallet"] and _snap()["revision"]==bought["revision"],"Reopened disk revision/wallet/stage equal committed values")
	await _choose("More",0,true)
	await _choose("Map",0,true)
	_verify(ui.get("page")=="Map","Map reachable through More")
	_verify(_text(ui,"Finish Prehistoric Wilderness first"),"Locked Map row exposes the actual prerequisite")
	await _choose("Inspect",1,true)
	_verify(ui.get("meta/world_id") == "world_02" or ui.get_meta("world_id","")=="world_02","Actual second Inspect navigates to World 2")
	_verify(ui.get("page")=="World" and (_text(ui,"Ancient Egypt") or (_text(ui,"Ancient") and _text(ui,"Egypt"))),"Inspect shows intended world")
	var lock_button := _find("Unlock world",0,true)
	_verify(lock_button==null or lock_button.disabled,"Locked inspect exposes no clickable unlock")
	var locked_before := _snap()
	var rejected: Dictionary = store_node.call("submit",{"id":"native-locked-world-direct","type":"UnlockWorld","expected_revision":int(locked_before.revision),"payload":{"world_id":"world_02"}})
	_verify(not rejected.get("ok",false) and _snap()==locked_before,"Direct locked unlock is also rejected without save mutation")
	_verify(_all(ui,"Upgrade ·").all(func(b: Button)->bool: return b.disabled),"Locked inspect cannot buy stages")
	_verify(_snap()["progression"]["world_id"]=="world_01","Inspect never changes actual active world")
	_verify(_text(ui,"Finish Prehistoric Wilderness first"),"Locked Inspect carries forward the real prerequisite")
	await _photo("locked-inspect")
	await _choose("Home",0,true)
	await _choose("World",0,true)
	var before_return := _snap()
	await _choose("Back to current world",0,true)
	_verify(ui.get("page")=="World" and (_text(ui,"Prehistoric Wilderness") or (_text(ui,"Prehistoric") and _text(ui,"Wilderness"))),"Preview has one-click return to owned village")
	_verify(not ui.has_meta("world_id"),"Returning from preview clears sticky world override")
	_verify(_find("Unlock world",0,true)==null,"No redundant unlock action when already current")
	_verify(_snap()["revision"]==before_return["revision"] and _snap()["wallet"]==before_return["wallet"],"Return is UI only with no save mutation")
	await _photo("returned-village")
	_finish()
func _finish() -> void:
	print("NATIVE_FLOW ", checks-misses.size(),"/",checks)
	quit(1 if misses.size()>0 else 0)
