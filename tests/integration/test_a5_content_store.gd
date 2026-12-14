extends SceneTree
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Content = preload("res://src/domain/collection/content_commands.gd")
const Catalog = preload("res://src/domain/collection/content_catalog.gd")

var store_node: Node
var path: String
var sequence := 0
var checks: Dictionary = {}
var diagnostics: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _open() -> Dictionary:
	store_node = Store.new()
	store_node._saves = Saves.new(path)
	store_node._settings_repo = Settings.new(path)
	root.add_child(store_node)
	Bootstrap.register_all(store_node)
	return store_node.boot()

func _submit(type: String, payload: Dictionary = {}, id: String = "") -> Dictionary:
	sequence += 1
	var nonce := "a5-integration:%d" % sequence if id.is_empty() else id
	return store_node.submit({"id": nonce, "type": type, "expected_revision": store_node.revision(), "payload": payload})

func _fund_many(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	var inbox: Dictionary = {}
	for item: Dictionary in Catalog.items().values():
		if item["type"] != "card" or inbox.size() == 130: continue
		var id: String = str(item["id"])
		inbox[id] = {"id": id, "label": id, "kind": "chest", "reward": {"items": {id: 1}}, "claimed": false}
	candidate["event_archive"]["inbox"] = inbox
	return {"ok": true}

func _event(candidate: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	# Explicit fixture build event; the reducer and reward grant remain production code.
	if bool(payload.get("set", false)):
		for id in Catalog.set_definition("world_01")["cards"]:
			candidate["inventory"][id] = 1
	return {"ok": true, "events": [{"type": str(payload.get("event", "BuildingUpgraded")), "payload": {"world_id": "world_01"}}]}

func _run() -> void:
	path = "user://a5-real-store-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var boot: Dictionary = _open()
	var fresh: Dictionary = store_node.new_game()
	if boot.get("status") != "NEW" or not fresh.get("ok", false):
		printerr("A5 fixture boot: ", boot, " ", fresh)
		quit(2)
		return
	var before: Dictionary = store_node.snapshot()
	var started: Dictionary = _submit("StartTreasure")
	checks["real_store_treasure_starts"] = started.get("ok", false)
	var after_start: Dictionary = store_node.snapshot()
	checks["treasure_changes_only_event_rng_stream"] = after_start["rng_streams"]["ai"] == before["rng_streams"]["ai"] and after_start["rng_streams"]["slots"] == before["rng_streams"]["slots"] and after_start["rng_streams"]["events"] != before["rng_streams"]["events"]
	var now: int = int(after_start["clock_watermarks"]["last_tick"])
	var dig: Dictionary = _submit("DigTreasure", {"spot":0})
	var revision: int = store_node.revision()
	var repeat: Dictionary = _submit("DigTreasure", {"spot":0})
	checks["real_store_repeat_dig_rollback"] = dig.get("ok", false) and not repeat.get("ok", false) and store_node.revision() == revision
	var two: Dictionary = _submit("DigTreasure", {"spot":1})
	var three: Dictionary = _submit("DigTreasure", {"spot":2})
	var view: Dictionary = Content.mission_view(store_node.snapshot(), now)
	var cycle: String = str(view["weekly_cycle"])
	var before_claim: Dictionary = store_node.snapshot()
	var award: Dictionary = _submit("ClaimTreasure", {"cycle_id":cycle})
	var amount: int = int(store_node.snapshot()["wallet"]["gold"]) - int(before_claim["wallet"]["gold"])
	var duplicate: Dictionary = _submit("ClaimReward", {"id":"treasure:" + cycle})
	checks["vault_banked_reward_guaranteed_no_double_claim"] = two.get("ok", false) and three.get("ok", false) and award.get("ok", false) and amount > 0 and not duplicate.get("ok", false)
	store_node.register_handler("A5FixtureEvent", _event)
	var first: Dictionary = _submit("A5FixtureEvent")
	var second: Dictionary = _submit("A5FixtureEvent", {"set":true})
	var daily: Dictionary = {}
	for row: Dictionary in Content.mission_view(store_node.snapshot(), now)["missions"]:
		if row["id"] == "daily_build": daily = row
	var mission: Dictionary = _submit("ClaimMission", {"id":"daily_build", "cycle_id":daily.get("cycle_id", "")})
	var collection: Dictionary = _submit("ClaimCollection", {"set_id":"world_01"})
	checks["JSON_daily_reward_credits_real_store"] = first.get("ok", false) and second.get("ok", false) and mission.get("ok", false)
	checks["JSON_collection_reward_credits_real_store"] = collection.get("ok", false)
	if not mission.get("ok", false) or not collection.get("ok", false):
		diagnostics.append("mission error=%s collection error=%s" % [mission.get("error_code", ""),collection.get("error_code", "")])
	var claimed_small: Dictionary = _submit("ClaimReward", {"all":true})
	store_node.register_handler("A5FixtureFund", _fund_many)
	var seeded: Dictionary = _submit("A5FixtureFund")
	var pre_bulk: Dictionary = Content.mission_view(store_node.snapshot(), now)["inbox_bulk"]
	var bulk: Dictionary = _submit("ClaimReward", {"all":true})
	var after_bulk: Dictionary = Content.mission_view(store_node.snapshot(), now)["inbox_bulk"]
	checks["bulk_larger_than_core_batch_claims_without_losing_remainder"] = seeded.get("ok", false) and bulk.get("ok", false) and int(pre_bulk["count"]) > 0 and int(after_bulk["count"]) > 0 and int(pre_bulk["count"]) + int(after_bulk["count"]) == 130
	if not bulk.get("ok", false):
		diagnostics.append("bulk error=%s preview_count=%d" % [str(bulk.get("error_code", "")), int(pre_bulk["count"])])
	var saved: Dictionary = store_node.snapshot()
	store_node.free()
	var reopen: Dictionary = _open()
	checks["treasure_and_inbox_claim_ledgers_survive_reopen"] = reopen.get("ok", false) and saved == store_node.snapshot()
	for line: String in diagnostics:
		print("A5_DETAIL ", line)
	var failed := 0
	for name: String in checks:
		if not checks[name]: failed += 1
		print("A5_STORE %s %s" % ["PASS" if checks[name] else "FAIL", name])
	print("A5_STORE_SUMMARY passed=%d failed=%d total=%d" % [checks.size() - failed, failed, checks.size()])
	quit(0 if failed == 0 else 1)
