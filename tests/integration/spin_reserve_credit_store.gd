extends SceneTree
## Real slot command, event publication, persisted receipt and replay at the cap.
const Slots = preload("res://src/domain/economy/slot_commands.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Settings = preload("res://src/core/local_settings.gd")

var store: Node
var folder: String
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _open() -> Dictionary:
	store = Store.new()
	store._saves = Saves.new(folder)
	store._settings_repo = Settings.new(folder)
	root.add_child(store)
	Bootstrap.register_all(store)
	return store.boot()

func _fixture(candidate: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	candidate.wallet.gold = 99
	candidate.wallet.materials = Slots.CAP - int(payload.room)
	return {"ok":true}

func _run() -> void:
	folder = "user://qa-reserve-credit-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(_open().get("status") == "NEW" and bool(store.new_game().get("ok")), "isolated game starts")
	_check(store.register_handler("ReserveFixture", _fixture), "test fixture registered")
	var commands: Array[Dictionary] = []
	var receipts: Array[Dictionary] = []
	for room: int in [10, 3, 2, 1, 0]:
		_check(bool(store.submit({"id":"seed:%d" % room,"type":"ReserveFixture","expected_revision":store.revision(),"payload":{"room":room}}).get("ok")), "fund fixture at cap-%d" % room)
		var command: Dictionary = {"id":"recover:%d" % room,"type":"RedeemRecovery","expected_revision":store.revision(),"payload":{}}
		var receipt: Dictionary = store.submit(command)
		commands.append(command)
		receipts.append(receipt)
		var credited := mini(room, 3)
		var expected := {"gold":200,"materials":credited,"mode":"gold_reserve"}
		var wallet: Dictionary = store.snapshot().wallet
		_check(bool(receipt.get("ok")) and receipt.get("display_summary", {}) == expected, "receipt captures %d material credit" % credited)
		var rewards: Array = receipt.get("events", []).filter(func(event: Dictionary) -> bool: return event.get("type") == "RewardGranted")
		_check(rewards.size() == 1 and rewards[0].get("payload", {}) == expected, "event captures %d material credit" % credited)
		_check(int(wallet.gold) == 299 and int(wallet.materials) == Slots.CAP - room + credited, "wallet matches original cap and gold rules")
		var before: Dictionary = store.snapshot()
		_check(store.submit(command) == receipt and store.snapshot() == before, "immediate replay neither changes receipt nor credits")
	var finished: Dictionary = store.snapshot()
	root.remove_child(store)
	store.free()
	_check(_open().get("status") == "READY", "cap save reloads")
	_check(store.snapshot() == finished, "wallet and all receipts persist exactly")
	for i in range(commands.size()):
		_check(store.submit(commands[i]) == receipts[i] and store.snapshot() == finished, "replay after reopen preserves exact credit and state")
	print("SPIN_RESERVE_CREDIT_STORE %d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
