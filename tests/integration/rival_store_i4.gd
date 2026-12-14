extends SceneTree
## I4 integration: real production commands and real isolated save reload.

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Combat = preload("res://src/domain/combat/rival_combat.gd")

var store: Node
var directory: String
var sequence: int = 0
var failures: Array[String] = []
var rival_id: String = ""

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
	var kinds := {"a1":"attack","a2":"attack","a3":"attack","a4":"attack","a5":"attack","wrong":"attack","r1":"raid"}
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
	var raid := _must("RaidDig", _payload("r1"))
	if not raid.get("ok", false):
		return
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
