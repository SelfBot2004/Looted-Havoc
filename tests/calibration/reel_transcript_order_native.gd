extends SceneTree
var ui: Control
var store_node: Node
var count := 0
var failures := 0
var out := ""
var enforce := false
func _initialize() -> void: _run.call_deferred()
func _settle() -> void:
	await process_frame
	await process_frame
func _check(passed: bool, detail: String) -> void:
	count += 1
	failures += int(not passed)
	print("PASS " if passed else "FAIL ",detail)
func _nodes(node: Node, wanted: Callable) -> Array[Node]:
	var items: Array[Node] = []
	if wanted.call(node):
		items.append(node)
	for c: Node in node.get_children():
		items.append_array(_nodes(c,wanted))
	return items
func _button(name: String) -> Button:
	var n := _nodes(ui,func(n: Node) -> bool:return n is Button and (n.text==name or n.accessibility_name==name))
	return n[0] as Button if not n.is_empty() else null
func _click(button: Button) -> void:
	if button==null:
		_check(false,"Missing physical button")
		return
	var s: ScrollContainer=ui.get("scroll")
	if s.is_ancestor_of(button):
		s.ensure_control_visible(button)
		await _settle()
	var p := button.get_global_rect().get_center()
	for pressed: bool in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=p
		e.global_position=p
		e.pressed=pressed
		root.push_input(e,true)
	await _settle()
func _fixture(state: Dictionary,_payload:Dictionary,_ctx:Dictionary) -> Dictionary:
	state["rng_streams"]["slots"] = 317
	return {"ok":true}
func _submit(kind: String,payload:Dictionary) -> bool:
	var r: Dictionary=store_node.call("submit",{"id":"reel-mobile-"+kind,"type":kind,"expected_revision":store_node.call("revision"),"payload":payload})
	return bool(r.get("ok",false))
func _photo(name:String) -> void:
	if out.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+"/"+name+".png")
func _verify_grid(columns:int) -> void:
	var labels := _nodes(ui,func(n:Node)->bool:return n is Label and n.has_meta("reel_role"))
	_check(labels.size()==columns*3,"Has native %dx3 caption count" % columns)
	var fit := true
	for l: Label in labels:
		var full:=l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
		fit=fit and l.get_line_count()<=1 and full<=l.size.x
	_check(fit,"Compact captions fit enlarged type, no missing role text")
func _primary_inside(title:String) -> void:
	var b := _button(title)
	var s: ScrollContainer = ui.get("scroll")
	var br:=Rect2() if b==null else b.get_global_rect()
	var sr:=s.get_global_rect()
	var is_visible:=b!=null and not b.disabled and br.position.y>=sr.position.y and br.end.y<=sr.end.y
	print("ACTION ",title," visible=",is_visible," button=",br," scroll=",sr)
	if enforce:
		_check(is_visible,title+" stays reachable at scroll top")
		if b != null:
			var style := b.get_theme_stylebox("normal")
			var measure:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
			_check(measure + style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT) <= b.size.x,title+" visual label avoids ellipsis")
func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty(): out=args[0]
	if args.size()>1: enforce=args[1]=="check"
	root.size=Vector2i(int(args[2]),780)
	var scale := float(args[3])
	ui=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _settle()
	store_node=root.get_node("GameStore")
	await _click(_button("Skip tutorial and play"))
	_check(ui.get("page")=="Home","Physical tap opens Home")
	_check(_submit("UpdateSettings",{"accessibility":{"font_scale":scale}}),"Accessibility configured by existing settings contract")
	_check(bool(store_node.call("register_handler","ReelFixture",_fixture)) and _submit("ReelFixture",{}),"Seeded isolated fixture (no production odds changes)")
	ui.call("_draw")
	await _settle()
	if scale > 1.0: _primary_inside("Spin")
	await _click(_button("Spin"))
	var paid:Dictionary=store_node.call("stats_snapshot")
	_check(int(paid.get("paid_spins",0))==1,"Genuine one paid turn, seeded bonus")
	var snapshot:Dictionary=store_node.call("snapshot")
	_check(not snapshot["bonus_queue"].is_empty(),"Free bonus created")
	var s:ScrollContainer=ui.get("scroll")
	s.scroll_vertical=0
	await _settle()
	_verify_grid(3)
	var rows := _nodes(ui,func(n:Node)->bool:return n is Label and n.text.begins_with("Row "))
	_check(rows.size()==3,"Preserves all three visible, spoken reel rows")
	var free_spin := _button("Continue free spins")
	_check(free_spin != null and not free_spin.disabled and free_spin.get_global_rect().end.y <= (rows[0] as Label).get_global_rect().position.y, "Enabled next action comes before the full transcript")
	if scale==1.0 and free_spin!=null:
		s.ensure_control_visible(free_spin)
		await _settle()
	if scale > 1.0: _primary_inside("Continue free spins")
	await _photo("reel-bonus-320-180")
	await _click(_button("Continue free spins"))
	_check(int(store_node.call("stats_snapshot").get("paid_spins",0))==1,"Free turn is not paid")
	var columns := [["wild","meter","scatter"],["rare","raid","attack"],["premium","common","uncommon"],["meter","premium","scatter"],["uncommon","raid","wild"]]
	ui.set("last_result",{"events":[{"type":"SpinResolved","id":"five-reel-fixture","payload":{"stake":1500,"gross":22500,"net":21000,"grid":columns}}]})
	ui.call("_draw")
	s.scroll_vertical=0
	await _settle();s.scroll_vertical=0;await _settle()
	_verify_grid(5)
	if scale > 1.0: _primary_inside("Continue free spins")
	await _photo("reel-five-320-180")
	print("REEL_ACTION_QA ",count-failures,"/",count)
	quit(1 if failures else 0)
