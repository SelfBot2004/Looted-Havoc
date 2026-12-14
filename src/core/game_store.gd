extends Node
## Composition root. Reducers never receive a reference to live committed state.
signal committed(result: Dictionary)
signal settings_changed(settings: Dictionary)
signal paused

const Contracts = preload("res://src/core/contracts.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Streams = preload("res://src/core/stream_rng.gd")
const Stats = preload("res://src/core/lifetime_stats.gd")
const GameClock = preload("res://src/core/game_clock.gd")
const SETTINGS_COMMANDS: Array[String] = ["UpdateSettings", "ExportSave", "ImportSave", "RecoverSave"]

var _saves := Saves.new()
var _settings_repo := Settings.new()
var _clock := GameClock.new()
var _state: Dictionary = {}
var _settings: Dictionary = {}
var _handlers: Dictionary = {}
var _initializers: Dictionary = {}
var _offline: Dictionary = {}
var _event_consumers: Dictionary = {}
var _busy: bool = false
var _status: String = "NOT_BOOTED"
var _diagnostics: Array[Dictionary] = []

func snapshot() -> Dictionary:
	return _state.duplicate(true)

func settings_snapshot() -> Dictionary:
	return _settings.duplicate(true)

func stats_snapshot() -> Dictionary:
	return Stats.normalize(_state.get("progression", {}).get("statistics"))

func stats_export_json() -> String:
	var data: Dictionary = stats_snapshot()
	# Ordinary JSON readers may round very large integers, so export exact
	# decimal strings for amounts/counters and retain typed metadata.
	for key: String in Stats.COUNTERS:
		data[key] = str(data[key])
	return JSON.stringify({"snapshot_revision": str(revision()), "virtual_only":true, "statistics":data}, "\t")

func revision() -> int:
	return int(_state.get("revision", 0))

func register_handler(type: String, handler: Callable) -> bool:
	if type in SETTINGS_COMMANDS or type in ["CreateProfile","ApplyOfflineInterval","BeginOfflineInterval"]:
		return false
	return _register(_handlers, type, handler)

func register_initializer(name: String, handler: Callable) -> bool:
	return _register(_initializers, name, handler)

func register_offline(name: String, handler: Callable) -> bool:
	return _register(_offline, name, handler)

func register_event_consumer(name: String, handler: Callable) -> bool:
	return _register(_event_consumers, name, handler)

func _register(registry: Dictionary, key: String, handler: Callable) -> bool:
	if not Contracts.valid_id(key) or not handler.is_valid() or registry.has(key) or _busy:
		return false
	registry[key] = handler
	return true

func boot() -> Dictionary:
	if _busy:
		return _fail("", "ACTION_BUSY")
	_settings = _settings_repo.load_current()
	_apply_settings()
	var result: Dictionary = _saves.load_best()
	_status = str(result["status"])
	_state = result.get("state", {})
	if result["ok"] and not _state.is_empty():
		var candidate: Dictionary = _state.duplicate(true)
		if _grant_starter_capybara(candidate):
			var next_revision: int = Contracts.add_amount(revision(), 1)
			if next_revision < 0:
				_record("starter_migration", "OVERFLOW")
			else:
				candidate["revision"] = next_revision
				if Contracts.valid_state(candidate) and _saves.write(candidate):
					_state = candidate
				else:
					_record("starter_migration", "SAVE_FAILED")
	if not result["ok"]:
		_record("boot", str(result["error_code"]))
	return {"ok":result["ok"], "error_code":result.get("error_code",""), "revision":revision(), "status":_status}

## Idempotent content migration; never replaces an existing equipped pet.
static func _grant_starter_capybara(candidate: Dictionary) -> bool:
	var ledger: Dictionary = candidate["claim_ledger"]
	if ledger.has("starter:capybara"):
		return false
	var inventory: Dictionary = candidate["inventory"]
	inventory["pet_capybara"] = 1
	var companions: Dictionary = candidate["companions"]
	var levels: Dictionary = companions.get("levels", {})
	levels["pet_capybara"] = clampi(int(levels.get("pet_capybara", 1)), 1, 5)
	companions["levels"] = levels
	if str(companions.get("active_pet", "")).is_empty() and not companions.has("active_pet"):
		companions["active_pet"] = "pet_capybara"
	ledger["starter:capybara"] = true
	return true

func new_game(confirmed: bool = false) -> Dictionary:
	if _busy or _status == "NOT_BOOTED":
		return _fail("", "ACTION_BUSY")
	if _status != "NEW" and not confirmed:
		return _fail("", "CONFIRM_REQUIRED")
	_busy = true
	var current_rev: int = revision()
	var candidate: Dictionary = Contracts.fresh(_clock.observed())
	candidate["progression"]["statistics"] = Stats.normalize({})
	var keys: Array = _initializers.keys()
	keys.sort()
	for key: Variant in keys:
		var initialize: Callable = _initializers[key]
		initialize.call(candidate)
	if not Contracts.valid_state(candidate):
		_busy = false
		return _fail("", "INVALID_CONFIG")
	if _status != "NEW":
		# Preserve the entire prior save group before a confirmed reset. A
		# failed fresh write rolls the reset back instead of losing live state.
		var prior: String = _saves.directory
		var saved_settings: Dictionary = _settings.duplicate(true)
		var backup: String = prior + ".backup-" + str(_clock.observed()) + "-" + str(Time.get_ticks_usec())
		var absolute_prior: String = ProjectSettings.globalize_path(prior)
		var absolute_backup: String = ProjectSettings.globalize_path(backup)
		if DirAccess.rename_absolute(absolute_prior, absolute_backup) != OK:
			_busy = false
			return _fail("", "SAVE_FAILED")
		if not _saves.write(candidate):
			# At this point only a temporary write may remain in the fresh folder.
			DirAccess.remove_absolute(absolute_prior.path_join("commit.tmp"))
			DirAccess.remove_absolute(absolute_prior)
			DirAccess.rename_absolute(absolute_backup, absolute_prior)
			_busy = false
			return _fail("", "SAVE_FAILED")
		if not _settings_repo.write(saved_settings):
			_record("settings", "SAVE_FAILED")
	else:
		candidate["revision"] = current_rev
		if not _saves.write(candidate):
			_busy = false
			return _fail("", "SAVE_FAILED")
	_state = candidate
	_status = "READY"
	_busy = false
	var receipt: Dictionary = _control_result("NewGame", {"status": _status})
	committed.emit(receipt.duplicate(true))
	return receipt

func export_save() -> Dictionary:
	if _state.is_empty():
		return _fail("", "SAVE_CORRUPT")
	var json_text: String = _saves.serialize(_state)
	if json_text.is_empty():
		return _fail("", "SAVE_FAILED")
	return {"ok":true,"json":json_text,"revision":revision()}

func preview_import(json_text: String) -> Dictionary:
	var inspected: Dictionary = _saves.inspect_json(json_text)
	if not inspected["ok"]:
		return _fail("", str(inspected["error_code"]))
	var source: Dictionary = inspected["state"]
	return {
		"ok":true, "revision":source["revision"],
		"profile":str(source["profile"].get("display_name","")),
		"world_id":str(source["progression"].get("world_id","world_01")),
		"save_tick":source["clock_watermarks"]["last_tick"],
		"will_replace":not _state.is_empty() or _status == "CORRUPT",
	}

func import_save(json_text: String, confirmed: bool) -> Dictionary:
	if not confirmed:
		return _fail("", "CONFIRM_REQUIRED")
	if _busy or _status == "NOT_BOOTED":
		return _fail("", "ACTION_BUSY")
	var inspected: Dictionary = _saves.inspect_json(json_text)
	if not inspected["ok"]:
		return _fail("", str(inspected["error_code"]))
	var candidate: Dictionary = inspected["state"]
	var next_rev: int = Contracts.add_amount(maxi(revision(), int(candidate["revision"])), 1)
	if next_rev < 0:
		return _fail("", "OVERFLOW")
	candidate["revision"] = next_rev
	_grant_starter_capybara(candidate)
	candidate["receipt_queue"] = []
	var water: Dictionary = candidate["clock_watermarks"]
	water["last_tick"] = maxi(_clock.observed(), int(water["last_tick"]))
	if not _state.is_empty():
		water["last_tick"] = maxi(int(_state["clock_watermarks"]["last_tick"]), int(water["last_tick"]))
	water["pending_from"] = 0
	water["pending_to"] = 0
	# Do not allow unsupported legacy slots to block the imported save.
	if _status == "CORRUPT":
		var home: String = ProjectSettings.globalize_path(_saves.directory)
		var backup: String = home + ".import-" + str(_clock.observed()) + "-" + str(Time.get_ticks_usec())
		if DirAccess.rename_absolute(home, backup) != OK:
			return _fail("", "SAVE_FAILED")
		if not _saves.write(candidate):
			DirAccess.remove_absolute(home.path_join("commit.tmp"))
			DirAccess.remove_absolute(home)
			DirAccess.rename_absolute(backup, home)
			return _fail("", "SAVE_FAILED")
		if not _settings_repo.write(_settings):
			_record("settings", "SAVE_FAILED")
	elif not _saves.archive_slots() or not _saves.write(candidate):
		return _fail("", "SAVE_FAILED")
	_state = candidate
	_status = "READY"
	var receipt: Dictionary = _control_result("ImportSave", {"status":"READY"})
	committed.emit(receipt.duplicate(true))
	return receipt

func catch_up() -> Dictionary:
	# One zero-to-one-hour chunk per call. UI may resume/stop between calls.
	if _state.is_empty():
		return _fail("", "SAVE_CORRUPT")
	if _busy:
		return _fail("", "ACTION_BUSY")
	if _offline.is_empty():
		return _control_result("ApplyOfflineInterval", {"remaining_seconds":0,"status":"NO_CONSUMERS"})
	var water: Dictionary = _state["clock_watermarks"]
	if water["pending_from"] >= water["pending_to"]:
		var observed: int = _clock.observed()
		var last: int = int(water["last_tick"])
		if observed <= last:
			if _clock.wall_rollback(last):
				_record("clock", "CLOCK_ROLLBACK")
			return _control_result("ApplyOfflineInterval", {"remaining_seconds":0})
		var start: int = maxi(last, observed - GameClock.OFFLINE_CAP)
		var start_result: Dictionary = submit({
			"id":"offline.begin:%d:%d" % [last, observed], "type":"BeginOfflineInterval",
			"expected_revision":revision(), "payload":{"from_tick":start, "to_tick":observed},
		})
		if not start_result["ok"]:
			return start_result
		water = _state["clock_watermarks"]
	var from_tick: int = int(water["pending_from"])
	var to_tick: int = mini(int(water["pending_to"]), from_tick + GameClock.CHUNK_SECONDS)
	return submit({
		"id":"offline.step:%d:%d" % [from_tick, to_tick], "type":"ApplyOfflineInterval",
		"expected_revision":revision(), "payload":{"from_tick":from_tick,"to_tick":to_tick},
	})

func submit(command: Dictionary) -> Dictionary:
	var id_value: Variant = command.get("id")
	var type_value: Variant = command.get("type")
	var payload_value: Variant = command.get("payload", {})
	if not Contracts.valid_id(id_value) or not Contracts.valid_id(type_value) or typeof(payload_value) != TYPE_DICTIONARY:
		return _fail("", "INVALID_COMMAND")
	var id: String = str(id_value)
	var type: String = str(type_value)
	var payload: Dictionary = (payload_value as Dictionary).duplicate(true)
	if _busy:
		return _fail(id, "ACTION_BUSY")
	if type == "ExportSave":
		return export_save()
	if type == "ImportSave":
		return import_save(str(payload.get("json","")), payload.get("confirmed") == true)
	if type == "RecoverSave":
		return new_game(true) if payload.get("confirmed_reset") == true else boot()
	if type == "UpdateSettings":
		if _status == "NOT_BOOTED":
			return _fail(id, "INVALID_COMMAND")
		var proposed: Dictionary = _settings_repo.merged(_settings, payload)
		if not _settings_repo.write(proposed):
			return _fail(id, "SAVE_FAILED")
		_settings = proposed
		_apply_settings()
		settings_changed.emit(settings_snapshot())
		return _control_result(id, {})
	if _state.is_empty():
		return _fail(id, "SAVE_CORRUPT")
	var expected: Variant = command.get("expected_revision")
	if typeof(expected) != TYPE_INT or not _saves.serializable(payload):
		return _fail(id, "INVALID_COMMAND")
	var signature: String = (type + "\n" + var_to_str(payload)).sha256_text()
	for previous: Variant in _state["receipt_queue"]:
		if typeof(previous) == TYPE_DICTIONARY and previous.get("id") == id:
			if previous.get("signature") != signature:
				return _fail(id, "INVALID_COMMAND")
			return (previous["result"] as Dictionary).duplicate(true)
	if expected != revision():
		return _fail(id, "STALE_REVISION")
	var new_revision: int = Contracts.add_amount(revision(), 1)
	if new_revision < 0:
		return _fail(id, "OVERFLOW")
	_busy = true
	var candidate: Dictionary = _state.duplicate(true)
	var rng := Streams.new(candidate["rng_streams"])
	var tick: int = maxi(_clock.observed(), int(candidate["clock_watermarks"]["last_tick"]))
	var ctx: Dictionary = {"rng":rng, "tick":tick, "command_id":id, "command_type":type}
	var raw: Variant
	if type == "CreateProfile":
		raw = _create_profile(candidate, payload)
	elif type == "BeginOfflineInterval":
		raw = _begin_interval(candidate, payload)
	elif type == "ApplyOfflineInterval":
		raw = _apply_interval(candidate, payload, ctx)
	elif _handlers.has(type):
		var handler: Callable = _handlers[type]
		raw = handler.call(candidate, payload, ctx)
	else:
		raw = {"ok":false,"error_code":"INVALID_COMMAND"}
	if typeof(raw) != TYPE_DICTIONARY or not raw.get("ok", false):
		return _abort(id, str(raw.get("error_code","INVALID_COMMAND")) if typeof(raw) == TYPE_DICTIONARY else "INVALID_COMMAND")
	var replacement: Variant = raw.get("state")
	if replacement != null:
		if typeof(replacement) != TYPE_DICTIONARY:
			return _abort(id, "INVALID_COMMAND")
		candidate = (replacement as Dictionary).duplicate(true)
		candidate["rng_streams"] = rng.streams
	if not Contracts.valid_state(candidate):
		return _abort(id, "INVALID_COMMAND")
	if not _apply_reward(candidate, raw.get("reward", {})):
		return _abort(id, "OVERFLOW")
	var raw_events: Variant = raw.get("events", [])
	if typeof(raw_events) != TYPE_ARRAY:
		return _abort(id, "INVALID_COMMAND")
	var events: Array = []
	if not _append_events(events, raw_events, id, tick):
		return _abort(id, "INVALID_COMMAND")
	var input_events: Array = events.duplicate(true)
	if not input_events.is_empty():
		var names: Array = _event_consumers.keys()
		names.sort()
		for name: Variant in names:
			var consumer: Callable = _event_consumers[name]
			var observed: Variant = consumer.call(candidate, {"events":input_events.duplicate(true)}, ctx)
			if typeof(observed) != TYPE_DICTIONARY or not observed.get("ok", false):
				return _abort(id, "INVALID_CONFIG")
			if not _apply_reward(candidate, observed.get("reward",{})) or not _append_events(events, observed.get("events",[]), id, tick):
				return _abort(id, "INVALID_CONFIG")
	if rng.failed:
		return _abort(id, "INVALID_CONFIG")
	if type not in ["BeginOfflineInterval", "ApplyOfflineInterval"]:
		candidate["clock_watermarks"]["last_tick"] = tick
	# Rollback and duplicate/stale paths never reach the persisted update.
	candidate["progression"]["statistics"] = Stats.apply(stats_snapshot(), events, type)
	candidate["revision"] = new_revision
	var summary: Variant = raw.get("display_summary", {})
	if typeof(summary) != TYPE_DICTIONARY:
		return _abort(id, "INVALID_COMMAND")
	var receipt: Dictionary = {"id":id,"ok":true,"error_code":"","revision":new_revision,"events":events,"display_summary":summary}
	var history: Array = candidate["history"]
	history.append_array(events)
	while history.size() > Contracts.MAX_HISTORY:
		history.pop_front()
	var recent: Array = candidate["receipt_queue"]
	recent.append({"id":id,"signature":signature,"result":receipt})
	while recent.size() > Contracts.MAX_RECEIPTS:
		recent.pop_front()
	if not _saves.write(candidate):
		return _abort(id, "SAVE_FAILED")
	_state = candidate
	_busy = false
	committed.emit(receipt.duplicate(true))
	return receipt.duplicate(true)

func _create_profile(candidate: Dictionary, payload: Dictionary) -> Dictionary:
	var name_value: Variant = payload.get("display_name","")
	var avatar_value: Variant = payload.get("avatar_id","avatar_default")
	if typeof(name_value) != TYPE_STRING or not Contracts.valid_id(avatar_value):
		return {"ok":false,"error_code":"INVALID_COMMAND"}
	var display_name: String = name_value.strip_edges()
	if display_name.length() > 24 or "\n" in display_name or "\t" in display_name or "\r" in display_name:
		return {"ok":false,"error_code":"INVALID_COMMAND"}
	candidate["profile"] = {"display_name":display_name,"avatar_id":avatar_value}
	return {"ok":true,"events":[{"type":"ProfileSaved","payload":{}}]}

func _begin_interval(candidate: Dictionary, payload: Dictionary) -> Dictionary:
	var water: Dictionary = candidate["clock_watermarks"]
	var start: Variant = payload.get("from_tick")
	var end: Variant = payload.get("to_tick")
	if typeof(start) != TYPE_INT or typeof(end) != TYPE_INT or start >= end or end > _clock.observed() or end - start > GameClock.OFFLINE_CAP or start < water["last_tick"] or water["pending_from"] < water["pending_to"]:
		return {"ok":false,"error_code":"INVALID_COMMAND"}
	water["pending_from"] = start
	water["pending_to"] = end
	water["last_tick"] = end
	return {"ok":true,"display_summary":{"remaining_seconds":end-start}}

func _apply_interval(candidate: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var water: Dictionary = candidate["clock_watermarks"]
	var start: Variant = payload.get("from_tick")
	var end: Variant = payload.get("to_tick")
	if typeof(start) != TYPE_INT or typeof(end) != TYPE_INT or start != water["pending_from"] or end <= start or end > water["pending_to"] or end - start > GameClock.CHUNK_SECONDS:
		return {"ok":false,"error_code":"INVALID_COMMAND"}
	var events: Array = []
	var summaries: Dictionary = {}
	var names: Array = _offline.keys()
	names.sort()
	var interval: Dictionary = {
		"elapsed_seconds":end-start, "from_tick":start, "to_tick":end,
		"interval_end_tick":water["pending_to"], "final_chunk":end == water["pending_to"],
	}
	for name: Variant in names:
		var handler: Callable = _offline[name]
		var response: Variant = handler.call(candidate, interval.duplicate(true), ctx)
		if typeof(response) != TYPE_DICTIONARY or not response.get("ok",false):
			return {"ok":false,"error_code":"INVALID_CONFIG"}
		var additions: Variant = response.get("events",[])
		if typeof(additions) != TYPE_ARRAY:
			return {"ok":false,"error_code":"INVALID_CONFIG"}
		events.append_array(additions)
		if not _apply_reward(candidate,response.get("reward",{})):
			return {"ok":false,"error_code":"OVERFLOW"}
		summaries[name] = response.get("display_summary",{})
	var remaining: int = int(water["pending_to"]) - end
	water["pending_from"] = end if remaining > 0 else 0
	if remaining == 0:
		water["pending_to"] = 0
	return {"ok":true,"events":events,"display_summary":{"remaining_seconds":remaining,"sources":summaries}}

func _append_events(destination: Array, additions: Variant, id: String, tick: int) -> bool:
	if typeof(additions) != TYPE_ARRAY or destination.size() + additions.size() > 128:
		return false
	for event: Variant in additions:
		if typeof(event) != TYPE_DICTIONARY or not Contracts.valid_id(event.get("type")) or typeof(event.get("payload",{})) != TYPE_DICTIONARY:
			return false
		var copy: Dictionary = event.duplicate(true)
		copy["id"] = "%s:%d" % [id, destination.size()]
		copy["tick"] = tick
		copy["payload"] = copy.get("payload",{})
		destination.append(copy)
	return true

func _apply_reward(candidate: Dictionary, reward: Variant) -> bool:
	if typeof(reward) != TYPE_DICTIONARY:
		return false
	for field: String in Contracts.WALLET_FIELDS:
		if reward.has(field):
			var new_total: int = Contracts.add_amount(candidate["wallet"][field], reward[field])
			if new_total < 0:
				return false
			candidate["wallet"][field] = new_total
	if reward.has("xp"):
		var xp: int = Contracts.add_amount(candidate["progression"]["xp"], reward["xp"])
		if xp < 0:
			return false
		candidate["progression"]["xp"] = xp
	var items: Variant = reward.get("items",{})
	var tokens: Variant = reward.get("tokens",[])
	if typeof(items) != TYPE_DICTIONARY or typeof(tokens) != TYPE_ARRAY or items.size() + tokens.size() > Contracts.MAX_REWARD_ENTRIES:
		return false
	for item: Variant in items:
		if not Contracts.valid_id(item):
			return false
		var total: int = Contracts.add_amount(candidate["inventory"].get(item,0), items[item])
		if total < 0 or total > 1000000:
			return false
		candidate["inventory"][item] = total
	var queue: Array = candidate["action_queue"]
	var ids: Dictionary = {}
	for token: Variant in queue:
		if typeof(token) == TYPE_DICTIONARY:
			ids[token.get("id","")] = true
	for token: Variant in tokens:
		if typeof(token) != TYPE_DICTIONARY or not Contracts.valid_id(token.get("id")) or not Contracts.valid_id(token.get("type")) or ids.has(token["id"]):
			return false
		ids[token["id"]] = true
		queue.append(token.duplicate(true))
	return true

func _control_result(id: String, summary: Dictionary) -> Dictionary:
	return {"id":id,"ok":true,"error_code":"","revision":revision(),"events":[],"display_summary":summary}

func _fail(id: String, code: String) -> Dictionary:
	_record("command", code)
	return Contracts.fail(id, code, revision())

func _abort(id: String, code: String) -> Dictionary:
	_busy = false
	return _fail(id, code)

func _record(area: String, code: String) -> void:
	_diagnostics.append({"area":area,"code":code,"revision":revision()})
	if _diagnostics.size() > 128:
		_diagnostics.pop_front()

func diagnostics_json() -> String:
	return JSON.stringify({"schema_version":Contracts.SCHEMA_VERSION,"content_version":Contracts.CONTENT_VERSION,"status":_status,"history":_diagnostics})

func _apply_settings() -> void:
	Engine.max_fps = int(_settings.get("fps",60))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		paused.emit()
