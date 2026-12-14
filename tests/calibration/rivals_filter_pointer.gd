extends SceneTree
var app: Control
var failures := 0
var count := 0
func _initialize() -> void: run.call_deferred()
func frames() -> void:
	await process_frame
	await process_frame
func check(ok: bool, why: String) -> void:
	count += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ",why)
func find(n: Node, select: Callable) -> Control:
	if select.call(n): return n
	for child in n.get_children():
		var c := find(child,select)
		if c != null: return c
	return null
func button(title: String) -> Button:
	return find(app,func(n:Node)->bool:return n is Button and n.text==title and n.is_visible_in_tree()) as Button
func text(t: String) -> Label:
	return find(app,func(n:Node)->bool:return n is Label and n.text==t and n.is_visible_in_tree()) as Label
func tap(control: Button) -> void:
	var scroll := app.get("scroll") as ScrollContainer
	scroll.ensure_control_visible(control)
	await frames()
	check(control.is_visible_in_tree() and not control.disabled and scroll.get_global_rect().encloses(control.get_global_rect()), "Reachable enabled button: "+control.text)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	await frames()
func photo(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]),780)
	app=load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await frames()
	app.call("_start_playing")
	app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":float(args[1])}})
	await frames()
	check(button("Spin")!=null,"Home still provides Spin control")
	await photo(args[2]+"/home.png")
	app.call("_go","Rivals")
	await frames()
	var first := text("AI rivals")
	check(first!=null,"Existing profile list remains")
	print("FIRST_RIVAL_PAGER_PIXELS ",(root.get_stretch_transform()*first.get_global_rect()).position.y)
	await photo(args[2]+"/rivals.png")
	if args[3]=="before":
		print("RIVAL_FILTER_BASELINE ",count-failures,"/",count)
		quit(failures)
		return
	var filter := button("Filter rivals")
	check(filter!=null and button("All rivals")==null,"Filter choices begin compact")
	check((root.get_stretch_transform()*filter.get_global_rect()).size.y>=47.5,"Filter control target at least 48px")
	var store := root.get_node("GameStore")
	var revision := int(store.call("revision"))
	filter.grab_focus()
	await tap(filter)
	for label in ["All rivals","Current world","My allies","Recent attackers","Levels 1 to 10","Faction map"]:
		check(button(label)!=null,"Existing control remains available: "+label)
	check(filter.has_focus() and filter.accessibility_name=="Hide rival filters","Disclosure focus and accessibility name preserved")
	await tap(button("Recent attackers"))
	check(text("Showing: Recent attackers")!=null,"Active filter visible while collapsed")
	check(text("No AI rivals match")!=null and button("Show all rivals")!=null,"Filtered empty state offers reset")
	await tap(button("Show all rivals"))
	check(text("AI rivals")!=null and text("Showing: All rivals")!=null,"Reset restores profile list")
	check(int(store.call("revision"))==revision,"No filter presentation mutates saved state")
	print("RIVAL_FILTER_NATIVE ",count-failures,"/",count)
	quit(failures)
