extends SceneTree

const Store = preload("res://src/core/game_store.gd")
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Events = preload("res://src/domain/events/event_domain.gd")
const DAY := 86400

class FixedClock extends "res://src/core/game_clock.gd":
	var tick := 0
	func observed() -> int:
		return tick

var store: Node
var world: Object
var dir: String
var sequence := 0
var fail := 0
var count := 0

func _initialize() -> void:
	_run.call_deferred()

func _require(value: bool, label: String) -> void:
	count += 1
	if not value:
		fail += 1
		push_error(label)

func _open(tick: int) -> Dictionary:
	store = Store.new()
	store._saves = Saves.new(dir)
	store._settings_repo = Settings.new(dir)
	var clock := FixedClock.new()
	clock.tick = tick
	store._clock = clock
	root.add_child(store)
	world = Bootstrap.register_all(store)["world"]
	return store.boot()

func _do(command: String, payload: Dictionary) -> Dictionary:
	sequence += 1
	return store.submit({"id":"season:%s" % sequence,"expected_revision":store.revision(),"type":command,"payload":payload})

func _run() -> void:
	dir = "user://qa-season-archive-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_require(_open(1).get("status") == "NEW", "isolated fresh store")
	_require(bool(store.new_game().get("ok")), "store created")
	var season := {"id":"lantern_fair"}
	var map := {"world_id":"event_world_lantern_fair"}
	_require(bool(_do("StartSeason", season).get("ok")), "start active theme")
	_require(bool(_do("UnlockWorld", map).get("ok")), "visit seasonal world")
	var board: Dictionary = world.world_view(store.snapshot(), map["world_id"])
	var buildings: Array = board.get("buildings", [])
	if buildings.size() != 5:
		push_error("seasonal board has no five buildings")
		quit(1)
		return
	_require(bool(_do("UpgradeBuilding", {"world_id":map["world_id"],"building_id":buildings[0]["id"]}).get("ok")), "actual paid seasonal build grants first objective")
	root.remove_child(store)
	store.free()
	_require(_open(29 * DAY).get("status") == "READY", "reload after season closes")
	_require(not bool(_do("UnlockWorld", {"world_id":"event_world_eclipse_week"}).get("ok")), "unseen inactive theme cannot be entered")
	_require(bool(_do("UnlockWorld", map).get("ok")), "seen theme is accessible from archive")
	for idx in [1, 2]:
		_require(bool(_do("UpgradeBuilding", {"world_id":map["world_id"],"building_id":buildings[idx]["id"]}).get("ok")), "actual paid archived build")
	var state: Dictionary = store.snapshot()
	var view := Events.view(state, 29 * DAY)
	var attempt: Dictionary = view["season_attempts"]["lantern_fair"]
	_require(view["active_season"] == "harbour_harvest" and attempt["progress"] == 3 and attempt["claimable"], "natural objective progresses across rotation")
	_require(state["progression"]["world_id"] == "world_01" and not state["worlds"].has("world_06"), "seasonal board distinct from campaign")
	_require(bool(_do("ClaimSeason", season).get("ok")), "archived first reward claim")
	state = store.snapshot()
	_require(int(state["wallet"]["gold"]) >= 1000, "first reward credited")
	_require(_do("ClaimSeason", season).get("error_code") == "DUPLICATE_CLAIM" and store.snapshot() == state, "duplicate claim rejected atomically")
	_require(bool(_do("StartSeason", season).get("ok")), "archived attempt can be voluntarily replayed")
	_require(Events.view(store.snapshot(), 29 * DAY)["season_attempts"]["lantern_fair"]["attempt_id"] == 2, "new attempt separate from permanent claim ledger")
	for idx in [3, 4, 0]:
		_require(bool(_do("UpgradeBuilding", {"world_id":map["world_id"],"building_id":buildings[idx]["id"]}).get("ok")), "actual build advances optional replay")
	state = store.snapshot()
	attempt = Events.view(state, 29 * DAY)["season_attempts"]["lantern_fair"]
	_require(attempt["completed"] and not attempt["claimable"] and attempt["claimed"], "finished replay does not mint another prize")
	_require(_do("ClaimSeason", season).get("error_code") == "DUPLICATE_CLAIM" and store.snapshot() == state, "replay duplicate rejected atomically")
	print("LANE5_ARCHIVED_SEASON_STORE checks=%d failures=%d" % [count, fail])
	quit(0 if fail == 0 else 1)
