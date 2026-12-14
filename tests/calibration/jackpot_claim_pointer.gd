extends SceneTree
## A fresh-profile fixture supplies an earned ticket; the real Home control
## must dispatch the claim through GameStore rather than call its handler.
const Slots = preload("res://src/domain/economy/slot_commands.gd")
const TICKET_ID := "qa-jackpot-claim-ticket"
const AWARD := 2500
var app: Control
var store: Node
var initial_gold := 10000
var with_puzzle := false
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", message)

func seed_ticket(state: Dictionary) -> void:
	state.wallet.gold = initial_gold
	var ticket := {"id": TICKET_ID, "tier": "mini", "reward": AWARD}
	if with_puzzle:
		ticket["puzzle"] = {"pattern": ["leaf", "moon"], "progress": 0, "ready": false}
	state.machines["_jackpot_tickets"] = [ticket]

func find_button(node: Node, label: String) -> Button:
	if node is Button and node.text == label:
		return node
	for child: Node in node.get_children():
		var found := find_button(child, label)
		if found != null:
			return found
	return null

func frames() -> void:
	await process_frame
	await process_frame

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["full", "partial", "cap"]:
		push_error("Specify fresh-profile scenario: full, partial, or cap")
		quit(2)
		return
	var expected := AWARD if args[0] == "full" else 7 if args[0] == "partial" else 0
	initial_gold = 10000 if args[0] == "full" else Slots.CAP - expected
	with_puzzle = args[0] == "partial"
	root.size = Vector2i(320, 780)
	store = root.get_node("GameStore")
	check(store.call("register_initializer", "qa_jackpot", seed_ticket), "Fixture registered before boot")
	app = load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await frames()
	app.call("_start_playing")
	app.call("_submit", "UpdateSettings", {"accessibility":{"font_scale":1.8}})
	await frames()
	var title := "Skip and collect" if with_puzzle else "Collect jackpot"
	var button := find_button(app, title)
	var snapshot: Dictionary = store.call("snapshot")
	check(button != null and not button.disabled and int(snapshot.wallet.gold) == initial_gold, "Home exposes the earned ticket and exact starting balance")
	if button == null:
		quit(1)
		return
	var before := int(store.call("revision"))
	var scroll := app.get("scroll") as ScrollContainer
	scroll.ensure_control_visible(button)
	await frames()
	check(scroll.get_global_rect().encloses(button.get_global_rect()), "Claim control is in viewport at 180% text")
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event, true)
	await frames()
	snapshot = store.call("snapshot")
	check(int(snapshot.wallet.gold) == initial_gold + expected and int(store.call("revision")) == before + 1, "Actual Home tap commits exactly the permitted gold once")
	check(snapshot.machines._jackpot_tickets.is_empty() and find_button(app, title) == null, "Committed ticket disappears from Home")
	var notice := app.get("notice") as Label
	var expected_text := "Jackpot collected: %d gold added." % expected if expected > 0 else "Jackpot collected: no gold added."
	check(notice.is_visible_in_tree() and notice.text == expected_text, "Home states only the actual committed credit: " + expected_text)
	check(root.get_visible_rect().encloses(notice.get_global_rect()) and notice.get_line_count() == notice.get_visible_line_count(), "Complete visible confirmation fits at 180% text")
	var stale: Dictionary = app.call("_submit", "ResolveJackpot", {"ticket_id":TICKET_ID})
	check(not stale.ok and int(store.call("revision")) == before + 1 and not notice.text.begins_with("Jackpot collected:"), "Stale claim neither pays nor shows a success acknowledgment")
	print("JACKPOT_CLAIM_POINTER ", args[0], " ", checks-failures, "/", checks)
	quit(failures)
