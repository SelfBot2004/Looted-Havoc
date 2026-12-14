extends SceneTree
var app: Control
var fails := 0
var checks := 0
func _initialize() -> void: run.call_deferred()
func frames() -> void:
	await process_frame
	await process_frame
func check(ok:bool,what:String) -> void:
	checks+=1
	fails+=int(not ok)
	print("PASS " if ok else "FAIL ",what)
func find(n:Node,cb:Callable) -> Control:
	if cb.call(n): return n
	for c in n.get_children():
		var found := find(c,cb)
		if found!=null: return found
	return null
func visible_label(t:String) -> Control:
	return find(app,func(n:Node)->bool:return n is Label and n.text.contains(t) and n.is_visible_in_tree())
func tap(b:Button) -> void:
	var scroll := app.get("scroll") as ScrollContainer
	scroll.ensure_control_visible(b)
	await frames()
	check(not b.disabled and scroll.get_global_rect().encloses(b.get_global_rect()),"Enabled button entirely in scroll viewport")
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=pressed
		e.position=b.get_global_rect().get_center()
		e.global_position=e.position
		root.push_input(e,true)
	await frames()
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	root.size=Vector2i(int(args[0]),780)
	app=load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await frames()
	app.call("_start_playing")
	app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":float(args[1])}})
	await frames()
	var toggle:=find(app,func(n:Node)->bool:return n is Button and n.text=="Show rules and odds") as Button
	check(toggle!=null and not toggle.disabled,"Existing odds control is enabled")
	var store:=root.get_node("GameStore")
	var revision:=int(store.call("revision"))
	await tap(toggle)
	check(toggle.text=="Hide rules and odds" and toggle.has_focus(),"Native pointer opens disclosure and gives it focus")
	check(visible_label("How line payouts work")!=null and visible_label("Bonus selection chances below apply only once")!=null,"Rules and conditional odds present")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[2])
	await tap(toggle)
	check(toggle.text=="Show rules and odds" and visible_label("How line payouts work")==null,"Native pointer closes disclosure")
	check(int(store.call("revision"))==revision,"No save mutation")
	print("ODDS_POINTER ",checks-fails,"/",checks)
	quit(fails)
