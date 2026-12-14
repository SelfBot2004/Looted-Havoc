extends SceneTree
## Authored only. Do not execute before I4 is authorized.
const StoreScript = preload("res://src/core/game_store.gd")
const SaveScript = preload("res://src/core/save_repository.gd")
const SettingsScript = preload("res://src/core/local_settings.gd")
const Catalog = preload("res://src/core/contracts.gd")
const StreamRng = preload("res://src/core/stream_rng.gd")
var _failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failures.append(reason)

func _run() -> void:
	var entropy: Dictionary = {"slots":123, "ai":456, "events":789, "world":159}
	var left := StreamRng.new(entropy.duplicate())
	var right := StreamRng.new(entropy.duplicate())
	for _draw: int in range(100):
		_check(left.range_int(0, 199) == right.range_int(0, 199), "seeded draws match")
	_check(left.streams["ai"] == 456, "slot RNG does not move AI RNG")
	_check(left.weighted_index([0,3,0]) == 1, "zero-weight entries cannot win")
	var dir: String = "user://qa-core-" + str(Time.get_ticks_usec())
	var store := StoreScript.new()
	store._saves = SaveScript.new(dir)
	store._settings_repo = SettingsScript.new(dir)
	root.add_child(store)
	_check(store.boot().get("status") == "NEW","missing save gets NEW")
	_check(store.new_game().get("ok",false),"initial seed can persist")
	store.register_handler("FixtureCommit", func(state: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
		state["wallet"]["gold"] = Catalog.MAX_VALUE - 1
		ctx["rng"].range_int(1, 10)
		return {"ok":true,"events":[{"type":"SpinResolved","payload":{"gross":3,"stake":5,"net":-2}}]})
	store.register_handler("FixtureFail", func(state: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
		state["wallet"]["gold"] = 1
		ctx["rng"].range_int(1, 10)
		return {"ok":false,"error_code":"INVALID_TARGET"})
	var issued: Dictionary = {"id":"fixture:one","type":"FixtureCommit","expected_revision":0,"payload":{}}
	var receipt: Dictionary = store.submit(issued)
	_check(receipt.get("ok",false),"transaction persists")
	_check(store.submit(issued) == receipt and store.revision() == 1,"duplicate command idempotent")
	_check(store.stats_snapshot()["paid_spins"] == 1 and store.stats_snapshot()["spin_gold_net"] == -2, "stats count the normalized event once")
	var previous: Dictionary = store.snapshot()
	var failed: Dictionary = store.submit({"id":"fixture:two","type":"FixtureFail","expected_revision":1,"payload":{}})
	_check(not failed["ok"] and store.snapshot() == previous,"failed wallet and RNG update isolated")
	_check(not store.submit({"id":"fixture:three","type":"FixtureCommit","expected_revision":0,"payload":{}})["ok"],"stale receipt cannot commit")
	var data: Dictionary = store.export_save()
	_check(data.get("ok",false),"export produced envelope")
	var restarted := StoreScript.new()
	restarted._saves = SaveScript.new(dir)
	restarted._settings_repo = SettingsScript.new(dir)
	root.add_child(restarted)
	_check(restarted.boot().get("ok",false),"restart loads latest")
	_check(restarted.snapshot() == previous,"64-bit values round trip")
	var latest: String = dir.path_join("save_1.json")
	var corrupt := FileAccess.open(latest, FileAccess.WRITE)
	if corrupt != null:
		corrupt.store_string("damaged fixture")
		corrupt.close()
		_check(restarted.boot().get("status") == "RECOVERED", "backup recovery reported")
		_check(restarted.revision() == 0, "prior revision restored")
	else:
		_failures.append("unable to prepare corruption fixture")
	_check(not restarted.import_save(str(data.get("json","")),false)["ok"],"import requires confirmation")
	for detail: String in _failures:
		push_error(detail)
	quit(0 if _failures.is_empty() else 1)
