extends SceneTree
## I4 integration: real production commands and real isolated save reload.

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Combat = preload("res://src/domain/combat/rival_combat.gd")
const Binding = preload("res://src/ui/domain_bindings.gd")

var store: Node
var directory: String
var sequence: int = 0
var failures: Array[String] = []
var rival_id: String = ""

# Binding-level harness: render the production Rivals screen and drive its
# actual Button callbacks into the isolated live GameStore.
class RivalControls:
	extends Control
	var send_command: Callable
	var last_reply := {}
	func _card(title: String, description: String = "") -> VBoxContainer:
		var card := VBoxContainer.new()
		card.add_child(_label(title, 18, Color.WHITE))
		if not description.is_empty():
			card.add_child(_label(description, 14, Color.WHITE))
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
	func find_button(prefix: String) -> Button:
		for card: Node in get_children():
			for item: Node in card.get_children():
				if item is Button and item.text.begins_with(prefix):
					return item
		return null

	func has_label(exact: String) -> bool:
		for card: Node in get_children():
			for item: Node in card.get_children():
				if item is Label and item.text == exact:
					return true
		return false

func _rival_controls(snapshot: Dictionary) -> RivalControls:
	var screen := RivalControls.new()
	root.add_child(screen)
	screen.set_meta("rival_filter", {"key":"bot_id","value":rival_id})
	screen.set_meta("world_id", "world_01")
	screen.send_command = _issue
	var binding := Binding.new()
	binding.install({"rivals":Combat})
	_expect(binding.render(screen, "Rivals", snapshot), "Rivals control tree rendered")
	return screen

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
	candidate["wallet"]["gold"] = 1000
	candidate["wallet"]["materials"] = 10
	for row: Dictionary in Combat.rival_profiles(candidate, {"world_id":"world_01"}):
		if bool(row["attack_eligible"]):
			rival_id = row["id"]
			break
	if rival_id.is_empty():
		return {"ok":false,"error_code":"INVALID_CONFIG"}
	var target: Dictionary = candidate["bot_world"]["profiles"][rival_id]
	target["shields"] = 1
	candidate["bot_world"]["revenge"][rival_id] = {"tick":100, "world_id":"world_01"}
	var kinds := {"wrong":"attack","a1":"attack","a2":"attack","a3":"attack","a4":"attack","a5":"attack","r1":"raid"}
	for id: String in kinds:
		candidate["action_queue"].append({"id":id,"type":kinds[id],"source":"fixture","world_id":"world_02" if id == "wrong" else "world_01","claimed":false})
	return {"ok":true}

func _payload(token: String, building: String = "") -> Dictionary:
	return {"token_id":token, "building_id":building, "world_id":"world_01", "bot_id":rival_id}

func _run() -> void:
	directory = "user://a4-rival-i4-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if str(_open().get("status", "")) != "NEW" or not bool(store.new_game().get("ok", false)):
		failures.append("isolated store boot")
	else:
		_checks()
	for entry: String in failures:
		push_error(entry)
	if failures.is_empty():
		print("A4_RIVAL_STORE_I4_PASS")
	quit(0 if failures.is_empty() else 1)

func _checks() -> void:
	store.register_handler("FixtureA4", _fixture)
	if not bool(_must("FixtureA4").get("ok", false)):
		return
	var state: Dictionary = store.snapshot()
	var visible_tokens := Binding._rival_action_tokens(state["action_queue"], "world_01")
	_expect(visible_tokens == {"attack":"a1", "raid":"r1"}, "foreign-world head does not hide valid attack or raid")
	_expect(Binding._rival_action_tokens(state["action_queue"], "world_02") == {"attack":"wrong"}, "foreign-world token remains available where valid")
	var mixed: Array = [
		{"id":"spent","type":"attack","world_id":"world_01","claimed":true},
		{"id":"other","type":"raid","world_id":"world_03"},
		{"id":"global-a","type":"attack","world_id":""},
		{"id":"valid-r","type":"raid","world_id":"world_01"},
		{"id":"later-a","type":"attack","world_id":"world_01"},
		{"id":"valid-s","type":"sabotage","world_id":"world_01"},
		{"id":"","type":"sabotage","world_id":"world_01"},
	]
	_expect(Binding._rival_action_tokens(mixed, "world_01") == {"attack":"global-a","raid":"valid-r","sabotage":"valid-s"}, "eligible kinds available concurrently, earliest valid once per kind")
	var view := Combat.faction_view(state)
	_expect(view["territory_by_world"].size() == 40, "all 40 territories visible")
	var labelled := 0
	for faction: Dictionary in view["factions"]:
		labelled += int(faction["member_count"])
	_expect(labelled == 500, "faction membership covers 500 rivals")
	var detail: Array = Combat.rival_profiles(state, {"bot_id":rival_id})
	_expect(detail.size() == 1 and detail[0]["is_ai"] and not detail[0].has("resources") and not detail[0].has("inventory"), "AI details omit economic state")
	if detail.is_empty():
		return
	var building: String = detail[0]["buildings"][0]["id"]
	var building_two: String = detail[0]["buildings"][1]["id"]
	var wallet: Dictionary = state["wallet"]
	_must("UpgradeShield")
	_must("ReplenishShield")
	var shields := Combat.shield_view(store.snapshot())
	_expect(shields["charges"] == 2 and shields["capacity"] == 2, "player shield upgrades and refills")
	_expect(store.snapshot()["wallet"]["gold"] == int(wallet["gold"]) - 250 and store.snapshot()["wallet"]["materials"] == int(wallet["materials"]) - 2, "exact virtual shield costs")
	state = store.snapshot()
	_expect(not _issue("Attack", _payload("wrong", building))["ok"] and store.snapshot() == state, "foreign-world token rejected with no mutation")
	_expect(not _issue("Attack", _payload("r1", building))["ok"] and store.snapshot() == state, "raid token cannot be spent as attack")
	var first := _must("Attack", _payload("a1", building))
	if not first.get("ok", false):
		return
	var chain_id: String = first["display_summary"]["chain"]["id"]
	_expect(Binding._rival_action_tokens(store.snapshot()["action_queue"], "world_01").get("attack", "") == "a2", "committed attack exposes the next valid token")
	detail = Combat.rival_profiles(store.snapshot(), {"bot_id":rival_id})
	_expect(detail[0]["shields"] == 0 and detail[0]["buildings"][0]["damage"] == 0, "shield intercepted the first attack")
	var child := _payload("a2", building)
	child["chain_id"] = chain_id
	state = store.snapshot()
	_expect(not _issue("Attack", child)["ok"] and store.snapshot() == state, "chain requires explicit confirmation")
	child["confirm_chain"] = true
	_must("Attack", child)
	child["token_id"] = "a3"
	_must("Attack", child)
	child["token_id"] = "a4"
	child["building_id"] = building_two
	state = store.snapshot()
	_expect(not _issue("Attack", child)["ok"] and store.snapshot() == state, "fourth link rejected within one chain")
	_must("Revenge", _payload("a4", building_two))
	state = store.snapshot()
	_expect(not _issue("Revenge", _payload("a5", building_two))["ok"] and store.snapshot() == state, "revenge consumed once")
	var screen := _rival_controls(store.snapshot())
	var open_raid := screen.find_button("Open raid vault")
	_expect(open_raid != null and not open_raid.disabled, "later legal raid is visible despite queued attack tokens")
	if open_raid == null:
		screen.free()
		return
	open_raid.pressed.emit()
	_expect(bool(screen.last_reply.get("ok", false)), "visible raid action invokes the legal production command")
	screen.free()
	screen = _rival_controls(store.snapshot())
	_expect(screen.find_button("Open raid vault") == null and screen.find_button("Dig spot 1") != null, "active vault offers digs instead of busy raid launch")
	_expect(screen.has_label("Remaining digs: 3. No additional stake.") and not screen.has_label("Raid complete"), "active raid keeps exact remaining count and no final result")
	screen.free()
	_expect(not Combat.vault_view(store.snapshot()).has("cells"), "unrevealed vault stays private")
	_must("RaidDig", {"spot":0})
	var saved: Dictionary = store.snapshot()
	var saved_vault := Combat.vault_view(saved)
	store.free()
	var reopened := _open()
	_expect(bool(reopened.get("ok", false)) and store.snapshot() == saved, "actual save reload preserves exact raid and wallet")
	_expect(saved_vault["picked"] == [0] and int(saved_vault["remaining"]) == 2, "first dig persisted")
	_expect(not _issue("RaidDig", {"spot":0})["ok"] and store.snapshot() == saved, "duplicate after restart awards nothing")
	_must("RaidDig", {"spot":1})
	_must("RaidDig", {"spot":2})
	var final_state: Dictionary = store.snapshot()
	var finished := Combat.vault_view(final_state)
	_expect(finished["picked"] == [0,1,2] and int(finished["earned"]) > 0 and finished["cells"].size() == 6, "final reveal and guaranteed nonzero reward")
	screen = _rival_controls(final_state)
	_expect(screen.has_label("Raid complete") and screen.has_label("Vault total: %d gold." % int(finished["earned"])), "finished raid shows the saved vault total")
	_expect(screen.find_button("Dig spot") == null, "finished raid shows no dead dig controls")
	screen.free()
	var sabotage: Array = []
	for token: Dictionary in final_state["action_queue"]:
		if token["type"] == "sabotage" and not token["claimed"]:
			sabotage.append(token)
	_expect(sabotage.size() == 1 and sabotage[0]["world_id"] == "world_01", "completed raid granted exactly one world-bound sabotage token")
	if sabotage.size() != 1:
		return
	var guarded: Dictionary = {}
	for row: Dictionary in Combat.rival_profiles(final_state, {"current_world_id":"world_01"}):
		if bool(row["sabotage_eligible"]):
			guarded = row
			break
	_expect(not guarded.is_empty(), "starter world includes a properly guarded target")
	if guarded.is_empty():
		return
	var sabotage_params: Dictionary = {"token_id":sabotage[0]["id"], "world_id":"world_01", "bot_id":guarded["id"]}
	_must("Sabotage", sabotage_params)
	var one_less: Dictionary = Combat.rival_profiles(store.snapshot(), {"bot_id":guarded["id"]})[0]
	_expect(one_less["shields"] == int(guarded["shields"]) - 1, "sabotage removes exactly one shield charge")
	state = store.snapshot()
	_expect(not _issue("Sabotage", sabotage_params)["ok"] and store.snapshot() == state, "sabotage token cannot replay")
	store.free()
	_expect(_open().get("ok", false) and store.snapshot() == state, "completed raid save reopens exactly")
	screen = _rival_controls(store.snapshot())
	_expect(screen.has_label("Raid complete") and screen.has_label("Vault total: %d gold." % int(finished["earned"])), "reopened Rivals retains the completed vault total")
	_expect(screen.find_button("Dig spot") == null, "no dead dig controls after reload")
	screen.free()
