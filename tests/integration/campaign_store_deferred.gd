extends SceneTree
## Authored for I4 only: exercises production command composition and save
## boundaries with deterministic fixture funds, not natural economy pacing.

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")

var _store: Node
var _sequence: int = 0
var _target_world: int = 40
var _no_enter_next: bool = false
var _purchases: int = 0
var _bosses: int = 0
var _failures: Array[String] = []
var _directory: String = ""
var _modules: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _open_store() -> Dictionary:
	_store = Store.new()
	_store._saves = Saves.new(_directory)
	_store._settings_repo = Settings.new(_directory)
	root.add_child(_store)
	_modules = Bootstrap.register_all(_store)
	return _store.boot()

func _issue(kind: String, payload: Dictionary = {}) -> Dictionary:
	_sequence += 1
	return _store.submit({
		"id":"campaign-fixture:%d" % _sequence,
		"expected_revision":_store.revision(),
		"type":kind,
		"payload":payload,
	})

func _must(kind: String, payload: Dictionary = {}) -> bool:
	var result := _issue(kind, payload)
	if not bool(result.get("ok", false)):
		_failures.append("%s %s: %s" % [kind, str(payload), result.get("error_code", "")])
		return false
	return true

func _fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 100_000_000_000_000
	candidate["wallet"]["materials"] = 1_000_000_000
	return {"ok":true}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0].is_valid_int():
		_target_world = clampi(int(args[0]), 1, 40)
	_no_enter_next = "--no-enter-next" in args
	_directory = "user://i4-campaign-fixture-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_run_campaign()
	print("CAMPAIGN_STORE_GATE ", _target_world, " worlds; ", _purchases, " stages; ", _bosses, " bosses; issues=", _failures.size())
	for reason: String in _failures:
		push_error(reason)
	quit(0 if _failures.is_empty() else 1)

func _run_campaign() -> void:
	if _open_store().get("status") != "NEW" or not _store.new_game().get("ok", false):
		_failures.append("Fresh isolated campaign failed to boot")
		return
	_store.register_handler("FixtureFund", _fund)
	if not _must("FixtureFund"):
		return
	if _issue("UnlockWorld", {"world_id":"world_02"}).get("ok", false):
		_failures.append("World 2 was unlocked out of order")
		return
	for number: int in range(1, _target_world + 1):
		var id: String = "world_%02d" % number
		if number > 1 and not _must("UnlockWorld", {"world_id":id}):
			return
		var snapshot: Dictionary = _store.snapshot()
		var world: Dictionary = snapshot.get("worlds", {}).get(id, {})
		var buildings: Array = world.get("buildings", [])
		if buildings.size() != 5:
			_failures.append("Bad building count in " + id)
			return
		for building: Dictionary in buildings:
			for _level: int in range(5):
				if not _must("UpgradeBuilding", {"world_id":id, "building_id":building["id"]}):
					return
				_purchases += 1
		if not _must("ClaimWorldCompletion", {"world_id":id}):
			return
		var revision: int = _store.revision()
		if _issue("ClaimWorldCompletion", {"world_id":id}).get("ok", false) or _store.revision() != revision:
			_failures.append("Duplicate completion mutated " + id)
			return
		if number % 5 == 0:
			if not _clear_boss(id):
				return
			_bosses += 1
		if number == 20 or number == _target_world and _target_world < 40:
			var expected: Dictionary = _store.snapshot()
			_store.free()
			if not _open_store().get("ok", false) or _store.snapshot() != expected:
				_failures.append("Mid-campaign save and restore mismatch")
				return
	if _target_world < 40:
		if _no_enter_next:
			var next_id := "world_%02d" % (_target_world + 1)
			var world_view: Dictionary = _modules["world"].call("world_view", _store.snapshot(), next_id)
			if world_view.get("unlocked", false) or not world_view.get("can_unlock", false):
				_failures.append("Next world was not eligible and unopened")
			return
		if not _must("UnlockWorld", {"world_id":"world_%02d" % (_target_world + 1)}):
			return
		return
	var earned: Dictionary = _store.snapshot()
	if not _must("Prestige", {"confirmed":true}):
		return
	var reset: Dictionary = _store.snapshot()
	if int(reset["progression"].get("prestige",0)) != 1 or reset["progression"]["world_id"] != "world_01":
		_failures.append("Prestige reset did not return to World 1")
	if reset["inventory"] != earned["inventory"] or reset["collections"] != earned["collections"] or reset["wallet"]["gems"] != earned["wallet"]["gems"]:
		_failures.append("Prestige unexpectedly changed retained inventory, collections or gems")

func _clear_boss(id: String) -> bool:
	var bosses: Array = _modules["rivals"].call("encounters").get("bosses", [])
	var spec: Dictionary = {}
	for row: Dictionary in bosses:
		if row.get("world_id") == id:
			spec = row
			break
	var phases: Array = spec.get("phases", [])
	if phases.size() != 3:
		_failures.append("Missing three-phase boss for " + id)
		return false
	for _turn: int in range(24):
		var boss: Dictionary = _store.snapshot()["worlds"][id]["boss_state"]
		if bool(boss.get("cleared", false)):
			return true
		var phase: int = int(boss.get("phase_index", 0))
		var choices: Array = phases[phase].get("allowed", [])
		if choices.is_empty():
			_failures.append("No legal move at boss " + id)
			return false
		if not _must("PrepareBoss", {"world_id":id}) or not _must("ResolveBossPhase", {"world_id":id,"move":choices[0]}):
			return false
	_failures.append("Boss exceeded fixture step limit at " + id)
	return false
