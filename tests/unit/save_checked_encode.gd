extends SceneTree
## Use only with isolated XDG test directories.
const StoreScript = preload("res://src/core/game_store.gd")
const SaveScript = preload("res://src/core/save_repository.gd")
const SettingsScript = preload("res://src/core/local_settings.gd")
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Catalog = preload("res://src/core/contracts.gd")
const BASELINE_ENVELOPE_SHA256 = "d424196a2148730b936afac051b9e6264bc96419f7fcee88864365e66e4d17c0"

class ReadFaultRepository extends SaveScript:
	var reject_readback: bool = false
	func _load_file(path: String) -> Dictionary:
		if reject_readback and path.get_file() == "commit.tmp":
			return {"ok":false, "error_code":"SAVE_CORRUPT"}
		return super._load_file(path)

var _checks: int = 0
var _errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, details: String) -> void:
	_checks += 1
	if not ok:
		_errors.append(details)

func _run() -> void:
	var dir: String = "user://qa-checked-encode-" + str(Time.get_ticks_usec())
	var store := StoreScript.new()
	var save := ReadFaultRepository.new(dir.path_join("candidate"))
	store._saves = save
	store._settings_repo = SettingsScript.new(dir)
	root.add_child(store)
	Bootstrap.register_all(store)
	_expect(store.boot().get("status") == "NEW", "clean fixture")
	_expect(store.new_game().get("ok", false), "real Store creates first slot")
	var state: Dictionary = store.snapshot()
	var fixed: Dictionary = Catalog.fresh(2_000_000_000)
	fixed["rng_streams"] = {"slots": 1, "ai": 2, "events": 3, "world": 4}
	fixed["qa_encoding_types"] = [null, true, false, 5.5, "$i123", "$$coins", "_invalid_save_value", -9_223_372_036_854_775_807, 9_223_372_036_854_775_807, {"$":"☃"}]
	var encoded: String = save.serialize(fixed)
	_expect(encoded.sha256_text() == BASELINE_ENVELOPE_SHA256, "identical envelope to pinned Batch03 for deterministic nested types")
	var round_trip: Dictionary = save.inspect_json(encoded)
	_expect(round_trip.get("ok",false) and round_trip.get("state",{}) == fixed, "checked envelope round trips nested types, prefix escapes and exact integers")
	for rejected: Variant in [NAN, INF, -INF, Vector2.ONE, &"_invalid_save_value", {3:"number key"}, {&"string_name":true}]:
		var bad: Dictionary = state.duplicate(true)
		bad["qa_encoding_types"] = [{"nested": [rejected]}]
		_expect(not save.serializable(bad) and save.serialize(bad) == "", "reject unsupported nested value type %s" % typeof(rejected))
	var deep: Variant = null
	for _i: int in range(SaveScript.MAX_DEPTH - 1):
		deep = [deep]
	state["qa_encoding_types"] = deep
	_expect(save.serializable(state) and save.serialize(state) != "", "accept deepest supported leaf")
	state["qa_encoding_types"] = [deep]
	_expect(not save.serializable(state) and save.serialize(state) == "", "reject one level below max depth")
	state.erase("qa_encoding_types")
	state["revision"] = int(state["revision"]) + 1
	_expect(save.write(state), "full verified write succeeds")
	var slot: String = "save_%d.json" % (int(state["revision"]) % 3)
	_expect(FileAccess.get_file_as_bytes(save.directory.path_join(slot)) == save.serialize(state).to_utf8_buffer(), "stored bytes match expected envelope")
	var old_slot: PackedByteArray = FileAccess.get_file_as_bytes(save.directory.path_join(slot))
	var refused: Dictionary = state.duplicate(true)
	refused["revision"] = int(state["revision"]) + 3
	save.reject_readback = true
	_expect(not save.write(refused), "temp readback failure returns false")
	_expect(FileAccess.get_file_as_bytes(save.directory.path_join(slot)) == old_slot, "failed replacement leaves prior slot untouched")
	save.reject_readback = false
	_expect(SaveScript.new(save.directory).load_best().get("state",{}) == state, "new repository ignores abandoned temp and reopens prior commit")
	for err: String in _errors:
		push_error(err)
	print("SAVE_CHECKED_ENCODE ", _checks - _errors.size(), "/", _checks)
	quit(0 if _errors.is_empty() else 1)
