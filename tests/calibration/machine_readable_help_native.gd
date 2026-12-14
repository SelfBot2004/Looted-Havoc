extends SceneTree
var app: Control
var count := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, why: String) -> void:
	count += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ",why)
func scan(n: Node, wanted: Callable) -> Array[Node]:
	var items: Array[Node] = []
	if wanted.call(n): items.append(n)
	for c: Node in n.get_children(): items.append_array(scan(c,wanted))
	return items
func texts(part: String) -> Array[Node]:
	return scan(app,func(n:Node)->bool:return n is Label and n.text.contains(part) and n.is_visible_in_tree())
func run() -> void:
	var a := OS.get_cmdline_user_args()
	root.size = Vector2i(int(a[0]),780)
	app=load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":float(a[1])}})
	await process_frame
	var store := root.get_node("GameStore")
	var prior_wallet: Dictionary=store.call("snapshot")["wallet"]
	var prior_revision: int=store.call("revision")
	var anchors := scan(app,func(n:Node)->bool:return n is Button and n.text=="Show rules and odds")
	check(anchors.size()==1,"Exactly one machine rules control")
	var button := anchors[0] as Button
	check(texts("How line payouts work").is_empty(),"Machine details collapsed by default")
	var width := button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
	check(width+20<=button.size.x,"Show rules label fits")
	var physical := button.size * root.get_stretch_transform().get_scale()
	check(physical.y>=47.5,"At least 48-pixel tap height")
	var scroll := app.get("scroll") as ScrollContainer
	scroll.ensure_control_visible(button)
	await process_frame
	await process_frame
	button.grab_focus()
	button.pressed.emit()
	await process_frame
	check(button.has_focus() and button.accessibility_name=="Hide rules and odds","Expanded disclosure retains focus and announces needed next action")
	for heading in ["How line payouts work","Bonus rounds","Virtual jackpots","Line multipliers","Paylines","Reel symbols"]:
		check(texts(heading).size()>=1,"Readable section: "+heading)
	check(texts("Bonus selection chances below apply only once").size()==1,"No conditional odds described as unconditional")
	check(texts("These chances apply to each paid spin and each Jackpot Hunt free spin.").size()==1,"Jackpot chance scope explicit")
	check(texts("Strip_order:").is_empty() and texts("Bonus_table:").is_empty(),"No raw debug arrays")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(a[2])==OK,"Rendered actual viewport")
	button.pressed.emit()
	await process_frame
	check(texts("How line payouts work").is_empty() and button.has_focus(),"Collapse preserves focus")
	check(store.call("snapshot")["wallet"]==prior_wallet and store.call("revision")==prior_revision,"Presentation action does not mutate wallet or revision")
	print("MACHINE_DISCLOSURE_NATIVE ",count-failures,"/",count)
	quit(failures)
