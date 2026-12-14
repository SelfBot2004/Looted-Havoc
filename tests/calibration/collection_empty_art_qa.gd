extends SceneTree
var ui: Control
var store_node: Node
var count := 0
var fails := 0
var shots := ""
func _initialize() -> void:
	_run.call_deferred()
func _settle() -> void:
	await process_frame
	await process_frame
func _check(passed: bool, what: String) -> void:
	count += 1
	fails += int(not passed)
	print("PASS " if passed else "FAIL ",what)
func _find(root_node:Node, predicate:Callable) -> Node:
	if predicate.call(root_node): return root_node
	for c: Node in root_node.get_children():
		var got := _find(c,predicate)
		if got != null: return got
	return null
func _button(key: String) -> Button:
	return _find(ui,func(n:Node) -> bool: return n is Button and n.text==key) as Button
func _tap(key:String) -> void:
	var b := _button(key)
	if b==null:
		_check(false,"Missing "+key)
		return
	var scroll:ScrollContainer=ui.get("scroll")
	if scroll.is_ancestor_of(b):
		scroll.ensure_control_visible(b)
		await _settle()
	for pressed:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=pressed
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=b.get_global_rect().get_center()
		e.global_position=e.position
		root.push_input(e,true)
	await _settle()
func _picture(name:String)->void:
	if shots.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots+"/"+name+".png")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty(): shots=args[0]
	root.size=Vector2i(360,780)
	ui=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _settle()
	store_node=root.get_node("GameStore")
	await _tap("Skip tutorial and play")
	await _tap("Collection")
	_check(ui.get("page")=="Collection","Actual navigation opens collection")
	_check(_find(ui,_illustration)==null,"Populated collection has no empty backdrop")
	await _tap("Search & filter")
	var input:=_find(ui,func(n:Node)->bool:return n is LineEdit and n.is_visible_in_tree()) as LineEdit
	_check(input!=null,"Filter input appears")
	if input!=null:
		input.text="zz_no_match_qa_876"
	await _tap("Apply filter")
	var before: Dictionary=store_node.call("snapshot")
	_check(_find(ui,_illustration)!=null,"No-match artwork shown for actual search")
	await _tap("Hide filters")
	var reset:=_button("Clear filters")
	_check(reset!=null and not reset.disabled,"Clear filters is directly actionable while filters collapsed")
	var r:TextureRect=_find(ui,_illustration) as TextureRect
	_check(r!=null and r.mouse_filter==Control.MOUSE_FILTER_IGNORE and r.texture.resource_path.ends_with("/no_matches.svg"),"Correct SVG is decorative and nonblocking")
	await _picture("collection-empty-360-100")
	root.size=Vector2i(320,780)
	var rd:Dictionary=store_node.call("submit",{"id":"no-match-font","type":"UpdateSettings","expected_revision":store_node.call("revision"),"payload":{"accessibility":{"font_scale":1.8}}})
	_check(bool(rd.get("ok",false)),"High accessibility text selected")
	ui.call("_draw")
	await _settle()
	reset=_button("Clear filters")
	if reset!=null:
		var s:StyleBox=reset.get_theme_stylebox("normal")
		var need:=reset.get_theme_font("font").get_string_size(reset.text,HORIZONTAL_ALIGNMENT_LEFT,-1,reset.get_theme_font_size("font_size")).x+s.get_margin(SIDE_LEFT)+s.get_margin(SIDE_RIGHT)
		var hit:=reset.size.y*root.size.x/ui.size.x
		_check(need<=reset.size.x and hit>=47.5,"320px / 180% direct reset avoids clipping and remains 48px touch")
		var scroll:ScrollContainer = ui.get("scroll")
		_check(scroll.get_global_rect().encloses(reset.get_global_rect()),"Clear action fully visible before decorative art at 320px / 180%")
		await _picture("collection-empty-320-180")
	else:
		_check(false,"No direct reset in 320px / 180% mode")
	var rev:int=store_node.call("revision")
	await _tap("Clear filters")
	_check(_find(ui,_illustration)==null and (ui.get_meta("collection_filter",{}) as Dictionary).is_empty(),"Actual clear removes artwork and restores rows")
	_check(int(store_node.call("revision"))==rev and store_node.call("snapshot")["wallet"]==before["wallet"],"Filter recovery reads only, with no save mutation")
	print("COLLECTION_EMPTY_ART_QA ",count-fails,"/",count)
	quit(1 if fails else 0)
func _illustration(node:Node)->bool:
	return node is TextureRect and node.get_meta("ui_illustration","")=="collection-no-matches"
