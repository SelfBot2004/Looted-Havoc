extends SceneTree
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var store := Store.new()
	store._saves = Saves.new("user://host-timing-fixture")
	store._settings_repo = Settings.new("user://host-timing-fixture")
	root.add_child(store)
	Bootstrap.register_all(store)
	if not store.boot().ok or not store.new_game().ok:
		push_error("fixture boot failed")
		quit(1)
		return
	var ms: Array[float] = []
	var n := 0
	for sample: int in range(36):
		var state := store.snapshot()
		var kind := "AdvanceBonus" if not state.bonus_queue.is_empty() else "Spin"
		n += 1
		var start := Time.get_ticks_usec()
		var result := store.submit({"id":"host-timing:%d" % n,"type":kind,"expected_revision":store.revision(),"payload":{}})
		var used := float(Time.get_ticks_usec() - start) / 1000.0
		if not result.ok:
			push_error(str(result))
			quit(2)
			return
		if sample >= 6:
			ms.append(used)
	ms.sort()
	print("HOST_ONLY_TIMING ",JSON.stringify({"commits":ms.size(),"warmup":6,"median_ms":ms[14],"p95_ms":ms[28],"min_ms":ms[0],"max_ms":ms[-1],"bytes":FileAccess.get_file_as_bytes("user://host-timing-fixture/save_0.json").size()}))
	quit(0)
