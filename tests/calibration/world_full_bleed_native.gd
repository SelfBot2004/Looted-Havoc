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
func _check_rendered_background(background: TextureRect) -> void:
	# Compare actual captured pixels with the same controls and only the backdrop hidden.
	await RenderingServer.frame_post_draw
	var with_art: Image = root.get_texture().get_image()
	background.hide()
	await RenderingServer.frame_post_draw
	var without_art: Image = root.get_texture().get_image()
	background.show()
	var w := with_art.get_width()
	var h := with_art.get_height()
	var points := [Vector2i(1, 1), Vector2i(w-2, 1), Vector2i(1, h-2), Vector2i(w-2, h-2),
		Vector2i(1, h/2), Vector2i(w-2, h/2), Vector2i(1, h/8), Vector2i(w-2, 7*h/8)]
	for point: Vector2i in points:
		var art_pixel := with_art.get_pixelv(point)
		var solid := without_art.get_pixelv(point)
		var delta := absf(art_pixel.r-solid.r) + absf(art_pixel.g-solid.g) + absf(art_pixel.b-solid.b)
		_check(delta > 0.08, "Visible scenic pixels reach screen edge at %s" % [point])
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
	root.size=Vector2i(int(args[1]),780)
	var size_scale := float(args[2])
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
	if size_scale > 1.0:
		app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":size_scale}})
		await _frames()
	await _tap("World")
	await _scroll_top()
	var claim := _button("Claim reward")
	var details := _button("Details") if size_scale < 1.5 else _button("World details")
	_check(claim != null and details != null, "Active completed world shows claim and details")
	if claim != null and details != null:
		var width := claim.get_theme_font("font").get_string_size(claim.text, HORIZONTAL_ALIGNMENT_LEFT, -1, claim.get_theme_font_size("font_size")).x
		_check(width + 24 <= claim.size.x, "Claim reward fits full reserved button width")
		_check(claim.accessibility_name == "Claim completion reward" and claim.tooltip_text == claim.accessibility_name, "Full accessible label retained")
		_check(not claim.get_global_rect().intersects(details.get_global_rect()), "Separate tap targets")
		_check(claim.get_theme_font("font").base_font.resource_path.contains("/figtree/"), "Branded body Figtree")
		_check(app.get("heading").get_theme_font("font").base_font.resource_path.contains("/nunito/"), "Branded title Nunito")
		var scroll := app.get("scroll") as ScrollContainer
		if size_scale < 1.45:
			_check(scroll.get_global_rect().encloses(claim.get_global_rect()), "Whole floating CTA within the initial scroll viewport")
		else:
			# At large text on shorter aspect ratios the non-overlay action can require scroll.
			scroll.ensure_control_visible(claim)
			await _frames()
			_check(scroll.get_global_rect().encloses(claim.get_global_rect()), "Whole large-text CTA reachable in its scroll viewport")
		var claim_physical := claim.get_global_rect().size * root.get_stretch_transform().get_scale()
		_check(minf(claim_physical.x, claim_physical.y)>=47.5, "Claim control >=48px")
		var terrain := _terrain()
		var board := _board()
		var hero := board.get_parent().get_parent() as PanelContainer
		_check(hero.get_theme_stylebox("panel") is StyleBoxEmpty, "Settlement panel has no opaque frame or fill")
		_check(not _find(board, func(n:Node)->bool:return n is Panel), "No separate framed background remains on the board")
		var plaque := _find(board,func(n:Node)->bool:return n.get_meta("settlement_title_overlay",false)) as Control
		if size_scale < 1.45:
			_check(plaque != null and claim.get_parent().get_parent() == board, "Normal text uses a short title scrim and floating actions")
		else:
			_check(plaque == null and claim.get_parent() == board.get_parent(), "Large text moves actions below the illustrated board")
			_check(claim.get_global_rect().position.y >= board.get_global_rect().end.y, "Large-text actions do not obscure the terrain")
		for plot: Control in terrain.get_children():
			_check(not plot.get_global_rect().intersects(claim.get_global_rect()) and not plot.get_global_rect().intersects(details.get_global_rect()), "No tap pocket over a building")
		await _shot("claim")
		await _tap("Claim reward")
		_check(_button("Claim reward") == null, "Actual tap claimed once")
	var background := app.get("world_backdrop") as TextureRect
	_check(background.visible and background.size.is_equal_approx(app.size) and background.mouse_filter==Control.MOUSE_FILTER_IGNORE, "World reviewed art fills root and does not consume input")
	_check(background.get_meta("calibration_key","") == "world_01/bg.webp" and background.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED, "Exact reviewed World artwork covers the viewport")
	await _check_rendered_background(background)
	app.call("_go","Home")
	await _frames()
	_check(not background.visible and background.texture==null, "Non-World route clears edge-to-edge scene")
	print("NATIVE_ACTIVE_CLAIM ",checks-failures,"/",checks)
	quit(failures)
