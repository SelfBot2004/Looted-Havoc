extends SceneTree
var ui: Control
var store_node: Node
var tests := 0
var failed := 0
var pics := ""
func _initialize() -> void: _run.call_deferred()
func _settle() -> void:
	await process_frame
	await process_frame
func _check(yes:bool, detail:String) -> void:
	tests += 1
	failed += int(not yes)
	print("PASS " if yes else "FAIL ",detail)
func _node_under(node:Node, match_it:Callable) -> Node:
	if match_it.call(node): return node
	for c:Node in node.get_children():
		var result:=_node_under(c,match_it)
		if result!=null: return result
	return null
func _button(name:String) -> Button:
	return _node_under(ui,func(n:Node)->bool:return n is Button and n.text==name) as Button
func _tap(name:String) -> void:
	var b:=_button(name)
	if b==null:
		_check(false,"Missing "+name)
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
func _marker(key:String, wording:String) -> bool:
	var m:TextureRect=ui.get("notice_icon")
	var line:Label=ui.get("notice")
	return m.texture!=null and m.is_visible_in_tree() and m.texture.resource_path.ends_with("/"+key+".svg") and line.is_visible_in_tree() and line.text.contains(wording)
func _picture(name:String) -> void:
	if pics.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics+"/"+name+".png")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():pics=args[0]
	root.size=Vector2i(320,780)
	ui=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _settle()
	store_node=root.get_node("GameStore")
	await _tap("Skip tutorial and play")
	_check(ui.get("page")=="Home","Actual fresh onboarding to Home")
	var reply:Dictionary=store_node.call("submit",{"id":"recovery-large","type":"UpdateSettings","expected_revision":store_node.call("revision"),"payload":{"accessibility":{"font_scale":1.8}}})
	_check(bool(reply.get("ok",false)),"320px viewport and 180% current settings")
	await _tap("More")
	await _tap("Save and recovery")
	_check(ui.get("page")=="Save and recovery","Save and recovery reachable through More")
	var input:=_node_under(ui,func(n:Node)->bool:return n is TextEdit and n.editable) as TextEdit
	_check(input!=null,"Editable paste field available")
	if input!=null:input.text="{ intentionally incorrect"
	var snap:Dictionary=store_node.call("snapshot")
	await _tap("Preview import")
	_check(_marker("warning","Your progress was not changed"),"Malformed text surfaces both an explicit warning and matching glyph")
	_check(store_node.call("snapshot")==snap and not ui.get("review_dialog").visible,"Corrupt preview never opens confirmation or mutates progress")
	var row:HBoxContainer=ui.get("notice_row")
	var line:Label=ui.get("notice")
	var icon:TextureRect=ui.get("notice_icon")
	_check(row.get_global_rect().encloses(line.get_global_rect()) and icon.get_global_rect().end.x<line.get_global_rect().position.x,"180% wrapped text stays clear of glyph and viewport edge")
	_check(line.get_line_count()>1 and icon.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Legible multiline warning, no icon input interception")
	await _picture("recovery-warning-320-180")
	await _tap("Export save text")
	_check(_marker("info","Select and copy"),"Real local text export replaces warning with info")
	_check(store_node.call("snapshot")==snap,"Text export doesn't change save")
	root.size=Vector2i(360,780)
	ui.call("_draw")
	await _settle()
	ui.call("_export_finished",{"ok":true}) # callback receipt simulation, not real Android document picker
	await _settle()
	_check(_marker("success","Backup saved"),"Success callback renders check and plain text")
	await _picture("recovery-success-callback")
	ui.call("_export_finished",{"ok":false,"error_code":"WRITE_FAILED"})
	await _settle()
	_check(_marker("warning","save was not changed"),"Failed callback immediately clears success icon")
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=KEY_ESCAPE
	root.push_input(e,true)
	await _settle()
	_check(ui.get("page")=="More" and not row.visible and icon.texture==null,"Native Escape back hides stale recovery warning")
	print("RECOVERY_FEEDBACK_QA ",tests-failed,"/",tests)
	quit(1 if failed else 0)
