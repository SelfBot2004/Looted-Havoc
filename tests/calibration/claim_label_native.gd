extends SceneTree
var app: Control
var store_node:Node
var failures:=0
var checks:=0
var out:=""
var enforce:=false
func _initialize()->void: _run.call_deferred()
func _frames()->void:
	await process_frame
	await process_frame
func _check(ok:bool,why:String)->void:
	checks+=1
	failures+=int(not ok)
	print("PASS " if ok else "FAIL ",why)
func _find(n:Node,cb:Callable)->Node:
	if cb.call(n):return n
	for c:Node in n.get_children():
		var g:=_find(c,cb)
		if g!=null:return g
	return null
func _button(prefix:String)->Button:
	return _find(app,func(n:Node)->bool:return n is Button and n.text.begins_with(prefix) and n.is_visible_in_tree()) as Button
func _tap(prefix:String)->void:
	var b:=_button(prefix)
	if b==null:
		_check(false,"Missing visible "+prefix)
		return
	var s:ScrollContainer=app.get("scroll")
	if s.is_ancestor_of(b):s.ensure_control_visible(b);await _frames()
	for press:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=b.get_global_rect().get_center()
		e.global_position=e.position;e.pressed=press;e.button_index=MOUSE_BUTTON_LEFT
		root.push_input(e,true)
	await _frames()
func _shot(key:String)->void:
	if out.is_empty():return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+"/"+key+".png")
func _terrain()->TextureRect:
	return _find(app,func(n:Node)->bool:return n is TextureRect and n.get_meta("calibration_key","")=="world_01/terrain.png") as TextureRect
func _board()->Control:
	return _terrain().get_parent() as Control
func _art_ratio()->float:
	var s:ScrollContainer=app.get("scroll")
	var art:=s.get_global_rect().intersection(_board().get_global_rect())
	return art.get_area()/(app.size.x*app.size.y)
func _fund(state:Dictionary,_payload:Dictionary,_ctx:Dictionary)->Dictionary:
	state["wallet"]["gold"]=1000000
	state["wallet"]["materials"]=10000
	return {"ok":true}
func _cmd(ctype:String,payload:Dictionary,id:String)->bool:
	var receipt:Dictionary=store_node.call("submit",{"id":id,"type":ctype,"payload":payload,"expected_revision":store_node.call("revision")})
	return bool(receipt.get("ok",false))
func _scroll_top()->void:
	var s:ScrollContainer=app.get("scroll")
	s.scroll_vertical=0
	await _frames()
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	enforce=args.size()>1
	root.size=Vector2i(360,780)
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _frames()
	store_node=root.get_node("GameStore")
	await _tap("Skip tutorial and play")
	_check(app.get("page")=="Home","Actual onboarding reachability")
	_check(bool(store_node.call("register_handler","ArtFixture",_fund)) and _cmd("ArtFixture",{},"fund-1"),"Scope-isolated test funds")
	for i:int in range(1,6):
		for stage:int in range(1,6):
			_check(_cmd("UpgradeBuilding",{"world_id":"world_01","building_id":"b_01_%02d" % i},"fill-%d-%d"%[i,stage]),"Seeded real building purchase "+str(i)+"-"+str(stage))
	await _tap("World")
	await _scroll_top()
	var claim := _button("Claim reward")
	var details := _button("Details")
	_check(claim != null and details != null, "Active completed world shows claim and details")
	if claim != null and details != null:
		var width := claim.get_theme_font("font").get_string_size(claim.text, HORIZONTAL_ALIGNMENT_LEFT, -1, claim.get_theme_font_size("font_size")).x
		_check(width + 24 <= claim.size.x, "Claim reward fits full reserved button width")
		_check(claim.accessibility_name == "Claim completion reward" and claim.tooltip_text == claim.accessibility_name, "Full accessible label retained")
		_check(not claim.get_global_rect().intersects(details.get_global_rect()), "Separate tap targets")
		await _shot("claim-360-100")
		await _tap("Claim reward")
		_check(_button("Claim reward") == null, "Actual tap claimed once")
	print("NATIVE_ACTIVE_CLAIM ",checks-failures,"/",checks)
	quit(failures)
