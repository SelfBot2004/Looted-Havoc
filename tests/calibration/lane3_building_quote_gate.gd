extends SceneTree
## Actual production Store + scene. Only funds and a damage fixture are injected.
## Use a fresh isolated XDG_DATA_HOME. Optional args: [candidate.gd] [capture directory].
const WORLD = preload("res://src/domain/world/world_progression.gd")
var app: Control
var store: Node
var domain: RefCounted
var passed: int = 0
var total: int = 0
var seq: int = 0
var shots := ""

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	total += 1
	if ok:
		passed += 1
	else:
		push_error(message)

func _seek(node: Node, type: String, phrase: String) -> Control:
	if node is Control and node.is_class(type) and node.get("text").begins_with(phrase):
		return node
	for child: Node in node.get_children():
		var found := _seek(child,type,phrase)
		if found != null:
			return found
	return null

func _plot(title: String) -> Control:
	var body: Control = app.get("body")
	for panel: Node in body.get_children():
		if panel.get_meta("settlement_building",false) and _seek(panel,"Label",title) != null:
			return panel
	return null

func _draw_world(id: String) -> void:
	app.set_meta("world_id",id)
	if app.get("page") == "World":
		app.call("_draw")
	else:
		app.call("_go","World")

func _fund(s: Dictionary, _p: Dictionary, _ctx: Dictionary) -> Dictionary:
	s.wallet.gold = 100000
	s.wallet.materials = 5000
	return {"ok":true}

func _damage(s: Dictionary, _p: Dictionary, _ctx: Dictionary) -> Dictionary:
	var evaluated := WORLD.apply_damage(s.worlds.world_01,"b_01_01",2)
	if not evaluated.get("ok",false):
		return {"ok":false,"error_code":"INVALID_TARGET"}
	s.worlds.world_01 = evaluated.world
	return {"ok":true}

func _cmd(name: String, payload: Dictionary = {}) -> Dictionary:
	seq += 1
	return store.call("submit",{"id":"lane3-%d" % seq,"type":name,
		"expected_revision":store.call("revision"),"payload":payload})

func _settings(scale_value: float) -> void:
	_expect(_cmd("UpdateSettings",{"accessibility":{"font_scale":scale_value}}).get("ok",false),"Scale update")
	app.call("_draw")
	await process_frame
	await process_frame

func _view() -> Dictionary:
	var model: Object = domain.get("modules")["world"]
	return model.call("world_view",store.call("snapshot"),"world_01")

func _quoted() -> Dictionary:
	return _view()["buildings"][0]

func _wallet() -> Dictionary:
	return store.call("snapshot")["wallet"]

func _capture(tag: String, plot: Control) -> void:
	if shots.is_empty() or plot == null:
		return
	app.get("scroll").ensure_control_visible(plot)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image != null and image.save_png(shots.path_join(tag+".png"))==OK,"Capture "+tag)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		shots = args[1]
	root.size = Vector2i(360,780)
	app = load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	domain = app.get("domain_bindings")
	if args.size() >= 1 and not args[0].is_empty():
		var code := GDScript.new()
		code.source_code = FileAccess.get_file_as_string(args[0])
		if code.reload() != OK:
			push_error("Could not compile isolated candidate")
			quit(2)
			return
		var active: RefCounted = code.new()
		active.call("install",domain.get("modules"))
		app.set("domain_bindings",active)
		domain=active
	app.call("_start_playing")
	store = root.get_node("GameStore")
	store.call("register_handler","FixtureFunds",_fund)
	store.call("register_handler","FixtureDamage",_damage)
	_expect(_cmd("FixtureFunds").get("ok",false),"Test funds only")
	_draw_world("world_02")
	var locked := _plot("pyramid")
	var button := _seek(locked,"Button","Upgrade ·") as Button
	_expect(button != null and button.disabled,"Locked World2 cannot use Upgrade CTA")
	var before: int=store.call("revision")
	var result:=_cmd("UnlockWorld",{"world_id":"world_02"})
	_expect(not result.get("ok",false) and result.get("error_code")=="LOCKED_CONTENT" and store.call("revision")==before,"World2 remains locked with no mutation")
	_draw_world("world_01")
	for viewport: Vector2i in [Vector2i(320,568),Vector2i(360,780),Vector2i(412,915)]:
		root.size=viewport
		await process_frame
		for scale_value: float in [1.0,1.8]:
			await _settings(scale_value)
			var visible_plot:=_plot("tribal hut")
			var row:=_quoted()
			var quote:=_seek(visible_plot,"Label","Next upgrade: ") as Label
			button=_seek(visible_plot,"Button","Upgrade ·") as Button
			var expected_cost: String="%s gold · %s %s" % [row.next_gold,row.next_materials,"material" if int(row.next_materials)==1 else "materials"]
			_expect(quote != null and quote.text=="Next upgrade: "+expected_cost and quote.get_line_count()>0 and quote.size.x<=visible_plot.size.x,"True native wrapping quote at %s scale %.1f" %[viewport,scale_value])
			_expect(button != null and button.text=="Upgrade · Stage 1" and not button.disabled and button.accessibility_name.contains(expected_cost),"Clear upgrade CTA + full accessible price")
			var px := root.get_stretch_transform().get_scale().y
			_expect(button != null and px*button.size.y>=47.9,"48px CTA tap height")
			if viewport.x==360:
				await _capture("next-%.1f" % scale_value,visible_plot)
	await _settings(1.0)
	for n: int in range(1,6):
		var plot:=_plot("tribal hut")
		button=_seek(plot,"Button","Upgrade ·") as Button
		var row:=_quoted()
		var wallet_before:=_wallet()
		_expect(button != null and not button.disabled,"Enabled production upgrade CTA for stage "+str(n))
		if button!=null:
			button.pressed.emit()
		var wallet_after:=_wallet()
		_expect(int(_quoted().purchased_stage)==n and wallet_before.gold-wallet_after.gold==row.next_gold and wallet_before.materials-wallet_after.materials==row.next_materials,"Purchase matches exact Store quote and stage "+str(n))
		if n != 1:
			continue
		_expect(_cmd("FixtureDamage").get("ok",false),"Use production apply_damage for fixture")
		app.call("_draw")
		plot=_plot("tribal hut")
		_expect(_seek(plot,"Label","Repair before upgrading")!=null and _seek(plot,"Button","Upgrade ·")==null and _seek(plot,"Label","Next upgrade:")==null,"Damaged building gives honest block not clickable zero price")
		await _capture("repair-first",plot)
		var revision:int=store.call("revision")
		var rejected:=_cmd("UpgradeBuilding",{"world_id":"world_01","building_id":"b_01_01"})
		_expect(not rejected.get("ok",false) and store.call("revision")==revision,"Domain rejects broken-plot purchase with no commit")
		var repair:=_seek(plot,"Button","Repair ·") as Button
		row=_quoted()
		wallet_before=_wallet()
		_expect(repair!=null and not repair.disabled,"Repair action still usable")
		if repair!=null:
			repair.pressed.emit()
		_expect(int(_quoted().damage)==0 and wallet_before.gold-_wallet().gold==row.repair_gold and int(_quoted().purchased_stage)==1,"Repair costs and purchased stage unchanged")
	var full:=_plot("tribal hut")
	_expect(_seek(full,"Label","Fully upgraded")!=null and _seek(full,"Button","Upgrade ·")==null and _seek(full,"Label","Next upgrade:")==null,"Maxed plot never offers bogus upgrade for zero")
	await _capture("fully-upgraded",full)
	var revision:int=store.call("revision")
	var max_attempt:=_cmd("UpgradeBuilding",{"world_id":"world_01","building_id":"b_01_01"})
	_expect(not max_attempt.get("ok",false) and store.call("revision")==revision,"Max remains denied by domain")
	for index: int in range(2,6):
		for level: int in range(5):
			_expect(_cmd("UpgradeBuilding",{"world_id":"world_01","building_id":"b_01_%02d" % index}).get("ok",false),"Canonical baseline stage")
	app.call("_draw")
	var claim:=_seek(app.get("body"),"Button","Claim reward") as Button
	_expect(claim!=null and not claim.disabled and _view().completed_once,"Completing all 25 stages exposes same claim")
	if claim!=null:
		claim.pressed.emit()
	_expect(_view().completion_claimed,"World claim persists")
	_expect(_cmd("UnlockWorld",{"world_id":"world_02"}).get("ok",false),"World2 then unlocks, same gate")
	print("LANE3_BUILDING_QUOTES ",passed,"/",total)
	quit(0 if passed==total else 1)
