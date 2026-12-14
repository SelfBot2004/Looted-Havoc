extends SceneTree
var app: Control
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", description)

func frames() -> void:
	await process_frame
	await process_frame

func find_button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child: Node in node.get_children():
		var found := find_button(child, caption)
		if found != null:
			return found
	return null

func tap(caption: String, scroll_to: bool = true) -> void:
	var button := find_button(app, caption)
	var scroller := app.get("scroll") as ScrollContainer
	if button != null and scroll_to:
		scroller.ensure_control_visible(button)
	await frames()
	var usable := button != null and button.is_visible_in_tree() and not button.disabled
	check(usable, "Reachable GUI control: " + caption)
	if not usable:
		return
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event, true)
	await frames()

func back() -> void:
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["skip", "finish"]:
		push_error("Use a fresh profile and specify skip or finish.")
		quit(2)
		return
	root.size = Vector2i(320, 780)
	app = load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await frames()
	app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":1.8}})
	await frames()
	check(app.get("page") == "Welcome", "Fresh profile opens Welcome")
	var store := root.get_node("GameStore")
	if args[0] == "skip":
		await tap("Skip tutorial and play")
	else:
		await tap("Begin tutorial")
		check(app.get("page") == "Tutorial", "Begin opens Tutorial")
		await back()
		check(app.get("page") == "Welcome", "Back still returns to Welcome before completing")
		await tap("Begin tutorial")
		await tap("Next")
		await tap("Next")
		await tap("Finish tutorial")
	var settings: Dictionary = store.call("settings_snapshot")
	check(bool(settings.tutorial.completed) and app.get("page") == "Home", "Completion persists and opens Home")
	await back()
	check(app.get("page") == "Home" and (app.get("nav") as Control).is_visible_in_tree(), "Back at first Home does not reopen completed onboarding")
	# Restore the expected entry point so the broken baseline can still
	# diagnose whether normal history behavior is independent of onboarding.
	if app.get("page") != "Home":
		app.call("_go", "Home")
		await frames()
	await tap("More", false)
	await tap("Settings")
	check(app.get("page") == "Settings", "Normal bottom navigation opens More then Settings")
	await back()
	check(app.get("page") == "More", "Back from Settings restores More")
	await back()
	check(app.get("page") == "Home", "Back from More restores Home")
	print("ONBOARDING_BACK_POINTER ", args[0], " ", checks-failures, "/", checks)
	quit(failures)
