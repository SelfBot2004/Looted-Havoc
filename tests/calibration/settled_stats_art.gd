extends SceneTree

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _count(node: Node, key: String) -> int:
	var count := int(str(node.get_meta("ui_illustration", "")) == key)
	for child: Node in node.get_children():
		count += _count(child, key)
	return count

func _label(node: Node, words: String) -> bool:
	if node is Label and node.text.contains(words):
		return true
	for child: Node in node.get_children():
		if _label(child, words):
			return true
	return false

func _check(answer: bool, reason: String) -> void:
	checks += 1
	if not answer:
		failures.append(reason)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), int(args[1])) if args.size() >= 2 else Vector2i(360, 780)
	var app := (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	_check(_count(app, "machine-stat-stake") == 0, "no icon before a settlement")
	var result: Dictionary = app.call("_submit", "Spin", {})
	await process_frame
	var committed := bool(result.get("ok", false))
	_check(committed and _count(app, "machine-stat-stake") == 1 and _count(app, "machine-stat-gross-payout") == 1, "real result attaches exactly one stake and payout cue")
	var store := root.get_node("GameStore")
	var saved: Dictionary = store.call("snapshot")
	for a: Array in [[-5, "down"], [0, "neutral"], [5, "up"]]:
		app.set("last_result", {"events":[{"type":"SpinResolved","payload":{"stake":100,"gross":100+a[0],"net":a[0]}}]})
		app.call("_draw")
		await process_frame
		_check(_count(app, "machine-stat-net-" + a[1]) == 1, "net decoration matches sign " + a[1])
		_check(_label(app, "Stake 100") and _label(app, "Gross " + str(100+a[0])) and _label(app, "Net " + str(a[0])), "values stay live and separate")
	_check(store.call("snapshot") == saved, "presentation fixtures did not mutate state")
	app.call("_submit","UpdateSettings",{"accessibility":{"font_scale":1.8}})
	app.set("last_result", {"events":[{"type":"SpinResolved","payload":{"stake":100,"gross":95,"net":-5}}]})
	app.call("_draw")
	await process_frame
	_check(_count(app, "machine-stat-net-down") == 0 and _label(app, "Stake 100 · Gross 95 · Net -5"), "large text keeps complete disclosure without icon clutter")
	app.queue_free()
	await process_frame
	for msg: String in failures:
		push_error(msg)
	print("SETTLED_STATS ", checks-failures.size(), "/", checks, " at ", root.size)
	quit(0 if failures.is_empty() else 1)
