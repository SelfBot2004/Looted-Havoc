extends SceneTree
## Exercises the real command bus + persistence with fixture raid events.

const Store = preload("res://src/core/game_store.gd")
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Events = preload("res://src/domain/events/event_domain.gd")
const Catalog = preload("res://src/domain/collection/content_catalog.gd")

var store: Node
var folder: String
var checks := 0
var failures := 0
var seq := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(label)

func _open() -> Dictionary:
	store = Store.new()
	store._saves = Saves.new(folder)
	store._settings_repo = Settings.new(folder)
	root.add_child(store)
	Bootstrap.register_all(store)
	return store.boot()

func _issue(kind: String, payload: Dictionary = {}) -> Dictionary:
	seq += 1
	return store.submit({"id":"lane5:%d" % seq, "expected_revision":store.revision(), "type":kind, "payload":payload})

func _fixture(candidate: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	candidate["inventory"]["pet_xp"] = int(payload["xp"])
	var list: Array[Dictionary] = []
	for _i in range(int(payload.get("raids", 0))):
		list.append({"type":"RaidCompleted","payload":{}})
	return {"ok":true,"events":list}

func _run() -> void:
	folder = "user://qa-mission-remainder-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(_open().get("status") == "NEW", "fresh store")
	_check(bool(store.new_game().get("ok")), "new game")
	_check(store.register_handler("RaidFixture", _fixture), "register isolated fixture")
	var cap: int = int(Catalog.item("pet_xp")["stack_cap"])
	var receipt := _issue("RaidFixture", {"xp":cap - 3,"raids":3})
	_check(bool(receipt.get("ok")), "synthetic committed raid events")
	var state: Dictionary = store.snapshot()
	var now := int(state["event_archive"]["last_tick"])
	var missions: Array = Events.view(state, now)["missions"]
	var row: Dictionary = {}
	for entry: Dictionary in missions:
		if entry["id"] == "weekly_vault": row = entry
	if row.is_empty():
		push_error("weekly vault entry missing")
		quit(1)
		return
	var payload := {"id":"weekly_vault","cycle_id":row["cycle_id"]}
	var inbox_id := "mission_remainder:weekly_vault:" + str(row["cycle_id"])
	_check(int(row["progress"]) == 3, "exact three raid completions")
	var before_wallet: Dictionary = state["wallet"]
	receipt = _issue("ClaimMission", payload)
	_check(bool(receipt.get("ok")), "mission claims despite limited stack space")
	_check(receipt.get("display_summary", {}).get("deferred_items", {}) == {"pet_xp":7}, "exact remainder disclosed")
	state = store.snapshot()
	_check(int(state["inventory"]["pet_xp"]) == cap, "three immediate points fit")
	_check(int(state["wallet"]["gold"]) == int(before_wallet["gold"]) + 900 and int(state["wallet"]["gems"]) == int(before_wallet["gems"]) + 3, "base balances credited once")
	_check(state.get("event_archive", {}).get("inbox", {}).get(inbox_id, {}).get("reward", {}) == {"items":{"pet_xp":7}}, "seven banked points")
	_check(_issue("ClaimMission", payload).get("error_code") == "DUPLICATE_CLAIM" and store.snapshot() == state, "mission replay cannot mutate inventory or bank")
	_check(_issue("ClaimReward", {"id":inbox_id}).get("error_code") == "LOCKED_CONTENT" and store.snapshot() == state, "full-stack claim leaves grant intact")
	_check(Events.view(state, now + 90 * 86400)["inbox_bulk"]["blocked_ids"].has(inbox_id), "grant remains visible after rotation")
	root.remove_child(store)
	store.free()
	_check(_open().get("status") == "READY", "reload real isolated save")
	_check(store.register_handler("RaidFixture", _fixture), "register fixture after reload")
	_check(store.snapshot().get("event_archive", {}).get("inbox", {}).has(inbox_id), "remainder survives restart")
	_check(bool(_issue("RaidFixture", {"xp":cap - 10}).get("ok")), "make room fixture")
	_check(bool(_issue("ClaimReward", {"id":inbox_id}).get("ok")), "withdraw remainder")
	state = store.snapshot()
	_check(int(state["inventory"]["pet_xp"]) == cap - 3 and int(state["wallet"]["gold"]) == int(before_wallet["gold"]) + 900, "only seven saved points granted")
	_check(_issue("ClaimReward", {"id":inbox_id}).get("error_code") == "DUPLICATE_CLAIM" and store.snapshot() == state, "inbox replay cannot mutate")
	print("LANE5_MISSION_REMAINDER checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
