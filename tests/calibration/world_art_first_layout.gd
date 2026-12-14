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
		for stage:int in range(1,5):
			_check(_cmd("UpgradeBuilding",{"world_id":"world_01","building_id":"b_01_%02d" % i},"fill-%d-%d"%[i,stage]),"Seeded real building purchase "+str(i)+"-"+str(stage))
	await _tap("World")
	await _scroll_top()
	_check(_terrain()!=null,"Native World draws approved painted terrain")
	print("BOARD_VISIBLE_AREA_360 ",_art_ratio())
	await _shot("world-360-100")
	if enforce:
		_check(_art_ratio()>.5,"Scenic canvas occupies majority of native viewport")
		var terrain:=_terrain()
		var board:=_board()
		var cta:=_button("View buildings")
		var details:=_button("Details")
		var plotted_ok:=true
		for item:Control in terrain.get_children():
			plotted_ok=plotted_ok and board.get_global_rect().encloses(item.get_global_rect()) and not item.get_global_rect().intersects(cta.get_global_rect()) and not item.get_global_rect().intersects(details.get_global_rect())
		_check(plotted_ok,"Both overlay hit zones are outside every building")
		var clipping: ScrollContainer = app.get("scroll")
		var art_rect := clipping.get_global_rect().intersection(board.get_global_rect())
		var info := _find(board,func(node:Node)->bool:return node.get_meta("settlement_title_overlay",false)) as Control
		var pictured := art_rect.get_area() - art_rect.intersection(info.get_global_rect()).get_area() - art_rect.intersection(cta.get_global_rect()).get_area() - art_rect.intersection(details.get_global_rect()).get_area()
		var unobstructed := pictured/(app.size.x*app.size.y)
		print("ART_VISIBLE_WITHOUT_SCENE_CONTROLS ",unobstructed)
		_check(unobstructed>.5,"Art is still >50% even excluding title scrim and controls")
		_check(cta.get_global_rect().size.y*root.size.x/app.size.x>=47.5,"Primary target >=48 actual px")
		var details_physical := details.get_global_rect().size*root.size.x/app.size.x
		var detail_text:=details.get_theme_font("font").get_string_size(details.text,HORIZONTAL_ALIGNMENT_LEFT,-1,details.get_theme_font_size("font_size")).x
		_check(minf(details_physical.x,details_physical.y)>=47.5 and detail_text+24<=details.size.x,"Details target >=48 actual px both axes with full label")
		_check(_button("Upgrade shield capacity")==null,"Shields and milestones initially in closed details")
		var s:ScrollContainer=app.get("scroll")
		var pos0:=s.scroll_vertical
		await _tap("View buildings")
		_check(s.scroll_vertical>pos0,"Primary jumps to building options via real tap")
		await _tap("Upgrade ·")
		_check(int(store_node.call("snapshot")["worlds"]["world_01"]["buildings"][0]["purchased_stage"])==5,"Actual building purchase still commits")
		await _scroll_top()
		await _tap("Details")
		_check(_button("Upgrade shield capacity")!=null,"Details reveals original shield actions")
		await _tap("Hide details")
		_check(_button("Upgrade shield capacity")==null,"Details is reversible without route changes")
	root.size=Vector2i(320,780)
	_check(_cmd("UpdateSettings",{"accessibility":{"font_scale":1.8}},"large-text"),"320/180% fixture settings applied")
	app.call("_draw")
	await _frames();await _scroll_top()
	print("BOARD_VISIBLE_AREA_320_LARGE ",_art_ratio())
	await _shot("world-320-180")
	if enforce:
		var scroll: ScrollContainer=app.get("scroll")
		var btn:=_button("View buildings")
		_check(btn!=null and scroll.get_global_rect().encloses(btn.get_global_rect()),"Primary action fully visible at 320/180% (flow fallback)")
		app.set_meta("world_id","world_05")
		app.call("_draw")
		await _frames();await _scroll_top()
		_check(_button("Back to current world")!=null and _button("View chapter boss")!=null,"Locked preview preserves back and boss entry")
		await _tap("View chapter boss")
		_check(app.get("page")=="Boss" and _button("Prepare for boss")==null,"Locked chapter entry does not expose combat")
	print("WORLD_ART_FIRST_QA ",checks-failures,"/",checks)
	quit(1 if failures else 0)
