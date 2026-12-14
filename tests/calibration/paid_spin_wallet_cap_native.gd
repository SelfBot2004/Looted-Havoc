extends SceneTree
## Real Home pointer action, paid-slot receipt, cap messaging, and saved replay.
const Slots = preload("res://src/domain/economy/slot_commands.gd")
var ui: Control
var store_node: Node
var count := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	await process_frame
	await process_frame

func _check(passed: bool, label: String) -> void:
	count += 1
	if not passed:
		failures += 1
		push_error(label)

func _native_button(title: String) -> Button:
	for child: Node in ui.find_children("*", "Button", true, false):
		if child.text == title and not child.disabled and child.is_visible_in_tree():
			return child as Button
	return null

func _click(title: String) -> void:
	var button := _native_button(title)
	_check(button != null, "Enabled native button: " + title)
	if button == null:
		return
	var scroll := ui.get("scroll") as ScrollContainer
	if scroll.is_ancestor_of(button):
		scroll.ensure_control_visible(button)
		await _settle()
	var point := button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)
	await _settle()

func _fixture(state: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	state.wallet.gold = int(payload.gold)
	state.rng_streams.slots = int(payload.seed)
	state.bonus_queue = []
	return {"ok":true}

func _submit(id: String, kind: String, payload: Dictionary) -> Dictionary:
	return store_node.call("submit", {"id":id,"type":kind,"expected_revision":store_node.call("revision"),"payload":payload})

func _labels_starting(prefix: String) -> Array[Node]:
	return ui.find_children("*", "Label", true, false).filter(
		func(node: Node) -> bool: return node.is_visible_in_tree() and node.text.begins_with(prefix))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]) if not args.is_empty() else 360, 780)
	var scale := float(args[1]) if args.size() > 1 else 1.0
	ui = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(ui)
	await _settle()
	store_node = root.get_node("GameStore")
	await _click("Skip tutorial and play")
	_check(ui.get("page") == "Home", "Real pointer opens Home")
	_check(bool(_submit("cap-settings","UpdateSettings",{"accessibility":{"font_scale":scale}}).get("ok")), "Apply text scale")
	_check(bool(store_node.call("register_handler","PaidSpinCapFixture",_fixture)), "Register test-only wallet fixture")
	var cases := [
		{"gold":Slots.CAP - 1,"seed":141,"net":132,"change":1,"note":"Wallet limit: 1 gold added."},
		{"gold":Slots.CAP,"seed":141,"net":132,"change":0,"note":"Wallet limit: no gold added."},
		{"gold":500,"seed":141,"net":132,"change":132,"note":""},
		{"gold":Slots.CAP,"seed":1,"net":-100,"change":-100,"note":""},
	]
	var receipts: Array[Dictionary] = []
	for i in range(cases.size()):
		var sample: Dictionary = cases[i]
		_check(bool(_submit("cap-seed-%d" % i,"PaidSpinCapFixture",{"gold":sample.gold,"seed":sample.seed}).get("ok")), "Seed isolated wallet and slot RNG")
		ui.call("_draw")
		await _settle()
		var turn_before := int((store_node.call("stats_snapshot") as Dictionary).get("paid_spins",0))
		await _click("Spin")
		var receipt: Dictionary = ui.get("last_result")
		receipts.append(receipt.duplicate(true))
		var summary: Dictionary = receipt.get("display_summary", {})
		var capped: bool = not sample.note.is_empty()
		var state: Dictionary = store_node.call("snapshot")
		_check(bool(receipt.get("ok")) and int(state.progression.statistics.get("paid_spins",0)) == turn_before + 1, "One paid spin through Home")
		_check(int(summary.get("stake",0)) == 100 and int(summary.get("net",0)) == int(sample.net) and int(summary.get("gross",0)) == 100 + int(sample.net), "Stake, gross and arithmetic net remain exact")
		_check(int(state.wallet.gold) - int(sample.gold) == int(sample.change), "Actual change follows existing rules")
		var resolutions: Array = receipt.get("events", []).filter(func(event: Dictionary) -> bool: return event.get("type") == "SpinResolved")
		_check(resolutions.size() == 1 and resolutions[0].get("payload",{}) == summary, "Persisted spin event and summary agree")
		_check(summary.has("wallet_gold_delta") == capped and int(summary.get("wallet_gold_delta",sample.net)) == int(sample.change), "Only capped wins disclose actual credit")
		var notes := _labels_starting("Wallet limit:")
		_check(notes.size() == int(capped), "One cap label only when needed")
		if capped and notes.size() == 1:
			var note := notes[0] as Label
			var spin := _native_button("Spin")
			var scroll := ui.get("scroll") as ScrollContainer
			_check(spin != null and spin.get_global_rect().end.y <= note.get_global_rect().position.y, "Notice stays below live Spin action")
			scroll.ensure_control_visible(note)
			await _settle()
			_check(note.text == sample.note and scroll.get_global_rect().encloses(note.get_global_rect()) and note.get_line_count() >= 1, "Exact cap copy is readable in portrait scroll view")
	var before: Dictionary = store_node.call("snapshot")
	_check((store_node.call("boot") as Dictionary).get("status") == "READY", "Reload the committed save")
	_check(store_node.call("snapshot") == before, "Snapshot exactly survives reload")
	var capped_result: Dictionary = receipts[0]
	_check(_submit(str(capped_result.get("id")), "Spin", {}) == capped_result and store_node.call("snapshot") == before, "Replayed old command neither recredits nor recomputes the recorded delta")
	var legacy: Dictionary = capped_result.duplicate(true)
	legacy.get("display_summary", {}).erase("wallet_gold_delta")
	for event: Dictionary in legacy.get("events", []):
		event.get("payload", {}).erase("wallet_gold_delta")
	ui.set("last_result", legacy)
	ui.call("_draw")
	await _settle()
	_check(_labels_starting("Wallet limit:").is_empty(), "Older receipts don't imply a current wallet cap")
	print("PAID_SPIN_WALLET_CAP_NATIVE %d/%d" % [count-failures,count])
	quit(0 if failures == 0 else 1)
