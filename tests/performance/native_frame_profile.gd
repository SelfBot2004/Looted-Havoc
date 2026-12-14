extends SceneTree
## Cloud desktop renderer frame-post-draw timings, isolated disposable XDG.
var ui: Control
var store: Node
var data: Dictionary = {"idle_home": [], "spin_first": [], "spin_tail": [], "spin_pointer_ms": [], "idle_world": [], "upgrade_first": [], "upgrade_tail": [], "upgrade_pointer_ms": []}
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _buttons(parent: Node, label: String, exact: bool) -> Array[Button]:
	var out: Array[Button] = []
	if parent is Button and parent.is_visible_in_tree() and not parent.disabled and (parent.text == label if exact else parent.text.begins_with(label)):
		out.append(parent)
	for child: Node in parent.get_children():
		out.append_array(_buttons(child, label, exact))
	return out

func _point(label: String, exact: bool) -> Variant:
	var valid: Array[Button] = _buttons(ui, label, exact)
	if valid.is_empty():
		return null
	var button: Button = valid.front()
	var scroll: ScrollContainer = ui.get("scroll")
	if is_instance_valid(scroll) and scroll.is_ancestor_of(button):
		scroll.ensure_control_visible(button)
		await process_frame
		await process_frame
	return button.get_global_rect().get_center()

func _inject(target: Vector2) -> void:
	for pressed: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.position = target
		input.global_position = target
		input.pressed = pressed
		input.button_index = MOUSE_BUTTON_LEFT
		root.push_input(input, true)

func _click(label: String, exact: bool = true) -> bool:
	var target: Variant = await _point(label, exact)
	if target == null:
		errors.append("Missing enabled button: " + label)
		return false
	_inject(target)
	await process_frame
	await process_frame
	return true

func _frames(n: int) -> void:
	for _i: int in range(n):
		await RenderingServer.frame_post_draw

func _idle(key: String, n: int) -> void:
	await RenderingServer.frame_post_draw
	var previous: int = Time.get_ticks_usec()
	for _i: int in range(n):
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		data[key].append(float(now - previous) / 1000.0)
		previous = now

func _measure(label: String, exact: bool, key: String) -> bool:
	var target: Variant = await _point(label, exact)
	if target == null:
		errors.append("Missing enabled target: " + label)
		return false
	await RenderingServer.frame_post_draw
	var previous: int = Time.get_ticks_usec()
	_inject(target)
	data[key + "_pointer_ms"].append(float(Time.get_ticks_usec() - previous) / 1000.0)
	for i: int in range(12):
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		data[key + ("_first" if i == 0 else "_tail")].append(float(now - previous) / 1000.0)
		previous = now
	return true

func _total_paid() -> int:
	return int(store.call("stats_snapshot").get("paid_spins",-1))

func _total_stages() -> int:
	var snapshot: Dictionary = store.call("snapshot")
	var total: int = 0
	for plot: Dictionary in snapshot["worlds"]["world_01"]["buildings"]:
		total += int(plot.get("purchased_stage",0))
	return total

func _run() -> void:
	root.size = Vector2i(360,780)
	ui = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _frames(8)
	store = root.get_node("GameStore")
	if ui.get("page") != "Welcome" or not await _click("Skip tutorial and play", false) or ui.get("page") != "Home":
		_fail("Stock Welcome did not reach Home through pointer")
		return
	store.call("register_handler","QAFrameFund", func(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
		candidate["wallet"]["gold"] = 1_000_000
		candidate["wallet"]["materials"] = 5000
		candidate["rng_streams"]["slots"] = 317
		return {"ok":true})
	var fund: Dictionary = store.call("submit",{"id":"qa-frame-fund","type":"QAFrameFund","payload":{},"expected_revision":store.call("revision")})
	if not fund.get("ok",false):
		_fail("QA-only profile funding failed")
		return
	ui.call("_draw")
	await _frames(90)
	print("FRAME_SETUP fps_cap=",Engine.max_fps," vsync=",DisplayServer.window_get_vsync_mode()," renderer=",RenderingServer.get_video_adapter_name()," window=",root.size," canvas=",ui.size)
	await _idle("idle_home",120)
	for i: int in range(8):
		var previous: int = _total_paid()
		if not await _measure("Spin",true,"spin") or not _total_paid() == previous + 1:
			_fail("Home did not commit one paid spin for action " + str(i))
			return
		var continues: int = 0
		while not store.call("snapshot")["bonus_queue"].is_empty() and continues < 25:
			if not await _click("Continue free spins"):
				_fail("Bonus blocked next spin")
				return
			continues += 1
		if continues == 25 or _total_paid() != previous + 1:
			_fail("Bonus cleanup inconsistent")
			return
		await _frames(42)
	if not await _click("World") or ui.get("page") != "World":
		_fail("Home nav never reached World")
		return
	await _frames(60)
	await _idle("idle_world",120)
	for i: int in range(8):
		var previous: int = _total_stages()
		if not await _measure("Upgrade ·",false,"upgrade") or _total_stages() != previous + 1:
			_fail("World did not buy one stage for action " + str(i))
			return
		await _frames(42)
	print("FRAMES_JSON ", JSON.stringify(data))
	print("FRAME_ACTIONS_OK spins=8 upgrades=8")
	quit(0)

func _fail(reason: String) -> void:
	push_error(reason + " " + str(errors))
	quit(1)
