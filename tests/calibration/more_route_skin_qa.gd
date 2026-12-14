extends SceneTree
var app: Control
var store_node: Node
var fail := 0
var count := 0
var output := ""
func _initialize() -> void: call_deferred("_run")
func _check(condition: bool, why: String) -> void:
	count += 1
	fail += int(not condition)
	print("PASS " if condition else "FAIL ",why)
func _settle() -> void:
	await process_frame
	await process_frame
func _route(node: Node, name: String) -> Button:
	if node is Button and node.get("text") == name:
		return node
	for child: Node in node.get_children():
		var match_node := _route(child,name)
		if match_node != null:
			return match_node
	return null
func _tap(control: Button) -> void:
	if control == null:
		return
	if app.get("scroll").is_ancestor_of(control):
		app.get("scroll").ensure_control_visible(control)
		await _settle()
	for down: bool in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.position = control.get_global_rect().get_center()
		ev.global_position = ev.position
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		root.push_input(ev,true)
	await _settle()
func _photo(filename: String) -> void:
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"/"+filename+".png")
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: output = args[0]
	root.size = Vector2i(360,780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _settle()
	store_node = root.get_node("GameStore")
	await _tap(_route(app,"Skip tutorial and play"))
	_check(app.get("page")=="Home","Fresh player can reach Home")
	await _tap(_route(app,"More"))
	var menu: Array = app.get("body").get_children()
	_check(menu.size()==11,"11 original routes in More")
	var var_no := 0
	for w: int in [320,360,412]:
		for s: float in [1.0,1.8]:
			root.size=Vector2i(w,780)
			var_no += 1
			var receipt: Dictionary = store_node.call("submit", {"id":"more-layout-%d" % var_no,"type":"UpdateSettings","expected_revision":store_node.call("revision"),"payload":{"accessibility":{"font_scale":s}}})
			_check(bool(receipt.get("ok",false)),"Text scale fixture "+str(s))
			app.call("_draw")
			await _settle()
			menu=app.get("body").get_children()
			var icons := 0
			var all_fit := true
			var min_touch := INF
			for r: Button in menu:
				icons += int(r.icon!=null)
				var frame := r.get_theme_stylebox("normal")
				var full: float = r.get_theme_font("font").get_string_size(r.text,HORIZONTAL_ALIGNMENT_LEFT,-1,r.get_theme_font_size("font_size")).x
				var pad: float = frame.get_margin(SIDE_LEFT)+frame.get_margin(SIDE_RIGHT)
				if r.icon != null:
					pad += float(r.get_theme_constant("icon_max_width")+r.get_theme_constant("h_separation"))
				if full+pad > r.size.x:
					print("OVERFLOW @",w,"/",s," ",r.text," requested=",full+pad," available=",r.size.x)
					all_fit=false
				min_touch = minf(min_touch,r.size.y*float(root.size.x)/app.size.x)
				_check(r.text == r.accessibility_name and r.get_meta("more_route_id","") == r.text and not r.disabled,"Visible and accessible route " + r.text)
			_check(icons==11,"All authored/reused icons loaded "+str(w)+"/"+str(s))
			_check(all_fit,"No text ellipsis needed "+str(w)+"/"+str(s))
			_check(min_touch>=47.5,"Each native hit area >=48px "+str(w)+"/"+str(s)+" observed="+str(min_touch))
			if w==360 and s==1.0 or w==320 and s==1.8:
				await _photo("more-%d-%d" % [w,roundi(s*100)])
	await _tap(_route(app,"Save and recovery"))
	_check(app.get("page")=="Save and recovery","Actual decorated route retains save navigation")
	await _tap(_route(app,"More"))
	await _tap(_route(app,"Help"))
	_check(app.get("page")=="Help","Actual decorated route retains help navigation")
	print("MORE_ROUTE_QA ",count-fail,"/",count)
	quit(1 if fail else 0)
