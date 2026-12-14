extends SceneTree
## Use a dedicated test save. The five buildings and claim use production reducers.
var app: Control
var store: Node
var checks := 0
var failures := 0
var sequence := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func _fixture(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 1_000_000
	candidate["wallet"]["materials"] = 10_000
	return {"ok": true}

func _submit(command_type: String, payload: Dictionary = {}) -> bool:
	sequence += 1
	var result: Dictionary = store.call("submit", {"id": "world-claim-fixture-%d" % sequence,
		"type": command_type, "payload": payload, "expected_revision": store.call("revision")})
	return result.get("ok", false)

func _button(node: Node, title: String) -> Button:
	if node is Button and node.text == title and node.is_visible_in_tree():
		return node
	for child: Node in node.get_children():
		var match_button := _button(child, title)
		if match_button != null:
			return match_button
	return null

func _tap(title: String) -> void:
	var target := _button(app, title)
	_check(target != null and not target.disabled, "Enabled target: " + title)
	if target == null or target.disabled:
		return
	var scroll: ScrollContainer = app.get("scroll")
	if scroll.is_ancestor_of(target):
		scroll.ensure_control_visible(target)
	await process_frame
	await process_frame
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = target.get_global_rect().get_center()
		click.global_position = click.position
		root.push_input(click, true)
		await process_frame
	await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[0]), 780) if args.size() >= 2 else Vector2i(360, 780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	store = root.get_node("GameStore")
	await _tap("Skip tutorial and play")
	_check(app.get("page") == "Home", "Genuine onboarding entry")
	store.call("register_handler", "FixtureWorldClaimFunds", _fixture)
	_check(_submit("FixtureWorldClaimFunds"), "Fixture fuel committed")
	var scale := float(args[1]) if args.size() >= 2 else 1.0
	_check(_submit("UpdateSettings", {"accessibility": {"font_scale": scale}}), "Text scale applied")
	for plot: int in range(1, 6):
		for stage: int in range(1, 6):
			_check(_submit("UpgradeBuilding", {"world_id": "world_01", "building_id": "b_01_%02d" % plot}), "Real upgrade %s/%s" % [plot, stage])
	await _tap("World")
	var before: Dictionary = store.call("snapshot")
	var before_revision: int = store.call("revision")
	_check(before.worlds.world_01.completed_once and not before.worlds.world_01.completion_claimed, "Earned, unclaimed reward")
	await _tap("Claim reward")
	var after: Dictionary = store.call("snapshot")
	_check(after.worlds.world_01.completion_claimed and after.wallet.gold == before.wallet.gold + 2500
		and int(store.call("revision")) == before_revision + 1, "Reward committed exactly once")
	var notice: Label = app.get("notice")
	_check(notice.is_visible_in_tree() and notice.text == "Completion reward claimed.", "Visible confirmation after commit")
	_check(_button(app, "Claim reward") == null, "Claim action removed")
	var again: Dictionary = app.call("_submit", "ClaimWorldCompletion", {"world_id": "world_01"})
	_check(not again.get("ok", false) and again.get("error_code") == "DUPLICATE_CLAIM", "Duplicate remains rejected")
	_check(store.call("snapshot") == after and int(store.call("revision")) == before_revision + 1, "Duplicate did not grant or write")
	_check(notice.is_visible_in_tree() and notice.text == "This reward was already claimed.", "Failure replaces success, never reports a fresh grant")
	print("WORLD_COMPLETION_NOTICE_GATE %d/%d size=%s text=%d%%" % [checks - failures, checks, root.size, roundi(scale * 100)])
	quit(0 if failures == 0 else 1)
