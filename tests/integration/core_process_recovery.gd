extends SceneTree
## Run three separate invocations in order with the same isolated XDG dirs:
## -- seed, -- resume, -- recover. Do not point this destructive fixture at live saves.
const StoreScript = preload("res://src/core/game_store.gd")
const SaveScript = preload("res://src/core/save_repository.gd")
const SettingsScript = preload("res://src/core/local_settings.gd")
const FIXTURE_DIR = "user://qa-core-process"
const FIXED_TICK: int = 2_000_000_000
var _errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)

func _run() -> void:
	var store := StoreScript.new()
	store._saves = SaveScript.new(FIXTURE_DIR)
	store._settings_repo = SettingsScript.new(FIXTURE_DIR)
	root.add_child(store)
	store.register_offline("qa-income", func(state: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
		var seconds: int = payload.get("elapsed_seconds", 0)
		state["wallet"]["gold"] += seconds
		return {"ok":true, "events":[{"type":"RewardGranted", "payload":{"gold":seconds, "materials":0, "credited_seconds":seconds, "carry_s":0}}]})
	var args := OS.get_cmdline_user_args()
	var phase: String = args[0] if args.size() == 1 else ""
	var boot: Dictionary = store.boot()
	match phase:
		"seed":
			_expect(boot.get("status") == "NEW", "clean process fixture starts new")
			# Anchor the fixture far enough into the future to avoid dependence on current clock.
			store._clock._wall_anchor = FIXED_TICK - 90000
			_expect(store.new_game().get("ok",false), "create initial save")
			store._clock._wall_anchor = FIXED_TICK
			var result: Dictionary = store.catch_up()
			_expect(result.get("ok",false), "first bounded chunk committed")
			_expect(result.get("display_summary",{}).get("remaining_seconds") == 82800, "24h cap and first 1h chunk")
			_expect(store.revision() == 2 and store.stats_snapshot()["offline_gold"] == 3600, "seed revision and stats")
		"resume":
			_expect(boot.get("status") == "READY" and store.revision() == 2, "separate process reopens revision 2")
			_expect(store.stats_snapshot()["offline_gold"] == 3600, "first chunk survives full restart")
			for _i: int in range(23):
				var chunk: Dictionary = store.catch_up()
				_expect(chunk.get("ok",false), "a saved rolling chunk advances")
			_expect(store.revision() == 25 and store.stats_snapshot()["offline_gold"] == 86400, "24 chunks commit exactly once")
			var stable: Dictionary = store.snapshot()
			_expect(store.catch_up().get("display_summary",{}).get("remaining_seconds") == 0, "clock rollback cannot start a second award")
			_expect(stable == store.snapshot(), "rollback leaves state and revision unchanged")
			var file := FileAccess.open(FIXTURE_DIR.path_join("save_1.json"), FileAccess.WRITE)
			_expect(file != null, "can corrupt latest fixture")
			if file != null:
				file.store_string("invalid output deliberately written to test recovery")
				file.close()
		"recover":
			_expect(boot.get("status") == "RECOVERED" and store.revision() == 24, "separate process recovers prior rotating slot")
			_expect(store.stats_snapshot()["offline_gold"] == 82800, "prior stats and wallet recover together")
			_expect(store.catch_up().get("ok",false), "resume only uncommitted recovered chunk")
			_expect(store.stats_snapshot()["offline_gold"] == 86400, "recovery reapplies exactly one lost committed chunk")
		_:
			_errors.append("expected seed, resume, or recover")
	for error: String in _errors:
		push_error(error)
	if _errors.is_empty():
		print("CORE_PROCESS_RECOVERY_PASS ", phase)
	quit(0 if _errors.is_empty() else 1)
