extends SceneTree
## Lane 4: all eight boss encounters, deterministic legal input and UI counters.

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Combat = preload("res://src/domain/combat/rival_combat.gd")
const Binding = preload("res://src/ui/domain_bindings.gd")
const Worlds = preload("res://src/domain/world/world_progression.gd")

var store: Node
var directory: String
var sequence: int = 0
var failures: Array[String] = []

# Binding-level harness: render the production Boss screen and drive its
# actual Button callbacks into the isolated live GameStore.
class RivalControls:
	extends Control
	var send_command: Callable
	var last_reply := {}
	func _card(title: String, description: String = "") -> VBoxContainer:
		var card := VBoxContainer.new()
		card.add_child(_label(title, 18, Color.WHITE))
		card.add_child(_label(description, 16, Color.WHITE))
		add_child(card)
		return card
	func _label(title: String, _size: int, _color: Color) -> Label:
		var label := Label.new()
		label.text = title
		return label
	func _button(title: String, callback: Callable = Callable()) -> Button:
		var button := Button.new()
		button.text = title
		button.disabled = not callback.is_valid()
		if callback.is_valid():
			button.pressed.connect(callback)
		return button
	func _submit(kind: String, args: Dictionary) -> void:
		last_reply = send_command.call(kind, args)
	func label_contains(part: String) -> bool:
		for card: Node in get_children():
			for item: Node in card.get_children():
				if item is Label and part in item.text:
					return true
		return false
	func find_button(prefix: String) -> Button:
		for card: Node in get_children():
			for item: Node in card.get_children():
				if item is Button and item.text.begins_with(prefix):
					return item
		return null

func _initialize() -> void:
	_run.call_deferred()

func _open() -> Dictionary:
	store = Store.new()
	store._saves = Saves.new(directory)
	store._settings_repo = Settings.new(directory)
	root.add_child(store)
	Bootstrap.register_all(store)
	return store.boot()

func _issue(kind: String, payload: Dictionary = {}) -> Dictionary:
	sequence += 1
	return store.submit({"id":"qa-a4:%d" % sequence, "expected_revision":store.revision(), "type":kind, "payload":payload})

func _must(kind: String, payload: Dictionary = {}) -> Dictionary:
	var reply := _issue(kind, payload)
	_expect(bool(reply.get("ok", false)), "%s: %s" % [kind, str(reply.get("error_code", ""))])
	return reply

func _expect(value: bool, label: String) -> void:
	if not value:
		failures.append(label)

func _fixture(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	for def: Dictionary in Combat.encounters()["bosses"]:
		var id: String = def["world_id"]
		var world: Dictionary = Worlds.new().call("_new_world", id, true)
		candidate["worlds"][id] = world
		world["unlocked"] = true
		world["completed_once"] = true
		world["boss_state"] = {"cleared":false, "phase_index":0}
		for building: Dictionary in world["buildings"]:
			building["purchased_stage"] = 5
	return {"ok":true}

func _screen(snapshot: Dictionary, id: String) -> RivalControls:
	var screen := RivalControls.new()
	root.add_child(screen)
	screen.set_meta("world_id", id)
	screen.send_command = _issue
	var binding := Binding.new()
	binding.install({"rivals":Combat})
	_expect(binding.render(screen, "Boss", snapshot), "Boss controls rendered")
	return screen

func _run() -> void:
	directory = "user://qa-boss-cues-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var booted := str(_open().get("status", "")) == "NEW" and bool(store.new_game().get("ok", false))
	if not booted:
		push_error("fixture boot")
		quit(1)
		return
	store.register_handler("FixtureBossCues", _fixture)
	_must("FixtureBossCues")
	var definitions: Array = Combat.encounters()["bosses"]
	_expect(definitions.size() == 8, "exact eight bosses")
	var turns := 0
	for def: Dictionary in definitions:
		var id: String = def["world_id"]
		var phases: Array = def["phases"]
		for i in range(phases.size()):
			var phase: Dictionary = phases[i]
			var counter: String = phase["allowed"][0]
			for candidate: String in phase["allowed"]:
				if int(phase["damage"][candidate]) > int(phase["damage"][counter]):
					counter = candidate
			var remaining := int(phase["health"])
			while remaining > 0:
				turns += 1
				var before: Dictionary = store.snapshot()
				var card := _screen(before, id)
				_expect(card.label_contains("Phase %d of %d" % [i + 1, phases.size()]), id + " phase")
				_expect(card.label_contains(str(phase["kind"]).replace("_", " ").capitalize()), id + " cue")
				_expect(card.label_contains("Defence: %d" % remaining), id + " health")
				for move: String in phase["allowed"]:
					_expect(card.label_contains("%s: %d damage" % [move.capitalize(), phase["damage"][move]]), id + " damage")
				var option := card.find_button(counter.capitalize())
				_expect(option != null and option.disabled, id + " counter disabled before preparation")
				var prepare := card.find_button("Prepare for boss")
				_expect(prepare != null and not prepare.disabled, id + " prepare shown")
				if prepare != null:
					prepare.pressed.emit()
					_expect(bool(card.last_reply.get("ok",false)), id + " prepare command")
				card.free()
				before = store.snapshot()
				var invalid := _issue("ResolveBossPhase", {"world_id":id, "move":"unsupported_test"})
				_expect(not invalid.get("ok",false) and store.snapshot() == before, id + " unsupported counter leaves state unchanged")
				card = _screen(before, id)
				_expect(card.label_contains("Ready. Choose one counter."), id + " ready hint")
				prepare = card.find_button("Prepare for boss")
				_expect(prepare != null and prepare.disabled, id + " prepare no duplicate")
				option = card.find_button(counter.capitalize())
				_expect(option != null and not option.disabled, id + " matching counter enabled")
				if option != null:
					option.pressed.emit()
					_expect(bool(card.last_reply.get("ok",false)), id + " production counter command")
				card.free()
				remaining -= int(phase["damage"][counter])
		var state: Dictionary = store.snapshot()
		_expect(state["worlds"][id]["boss_state"]["cleared"], id + " clear persisted")
		_expect(not _issue("PrepareBoss", {"world_id":id}).get("ok",false) and store.snapshot() == state, id + " cannot farm boss rewards")
	for message: String in failures:
		push_error(message)
	if failures.is_empty():
		print("L4_BOSS_CUE_PASS boss=8 ui_turns=", turns)
	quit(0 if failures.is_empty() else 1)
