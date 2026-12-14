extends SceneTree
## Covers real command dispatch, committed effects and retained receipts across a save reload.

const Store = preload("res://src/core/game_store.gd")
const Bootstrap = preload("res://src/game_bootstrap.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Content = preload("res://src/domain/collection/content_commands.gd")
const DOG := {"item_id":"pet_dog"}
const CARD := {"item_id":"card_01_01","quantity":1}

var store: Node
var folder: String
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(label)

func _open() -> Dictionary:
	store = Store.new()
	store._saves = Saves.new(folder)
	store._settings_repo = Settings.new(folder)
	root.add_child(store)
	Bootstrap.register_all(store)
	return store.boot()

func _issue(id: String, kind: String, payload: Dictionary = {}) -> Dictionary:
	return store.submit({"id":id,"expected_revision":store.revision(),"type":kind,"payload":payload})

func _seed(candidate: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	candidate["inventory"]["pet_dog"] = 1
	candidate["inventory"]["pet_xp"] = 190
	candidate["inventory"]["card_01_01"] = 3
	return {"ok":true,"events":[]}

func _run() -> void:
	folder = "user://qa-companion-recycle-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(_open().get("status") == "NEW", "fresh store")
	_check(bool(store.new_game().get("ok")), "create save")
	var original: Dictionary = store.snapshot()
	_check(_issue("no-dog", "EquipPet", DOG).get("error_code") == "INVALID_TARGET" and store.snapshot() == original, "unowned dog cannot be equipped")
	_check(store.register_handler("CollectionFixture", _seed), "register fixture handler")
	_check(bool(_issue("seed", "CollectionFixture").get("ok")), "seed legitimate owned stacks")
	_check(bool(_issue("equip", "EquipPet", DOG).get("ok")), "equip owned dog")
	_check(Content.companion_effects(store.snapshot()).get("repair_discount_bp") == 150, "base active discount")
	var costs := [10, 25, 55, 100]
	var expected_xp := 190
	var last_upgrade: Dictionary
	for index: int in range(costs.size()):
		var receipt := _issue("dog-%d" % index, "UpgradePet", DOG)
		expected_xp -= costs[index]
		var state: Dictionary = store.snapshot()
		_check(receipt.get("ok") and receipt.get("display_summary", {}).get("cost") == costs[index], "exact paid cost at %d" % index)
		_check(state["companions"]["levels"].get("pet_dog") == index + 2 and int(state["inventory"].get("pet_xp", 0)) == expected_xp, "exact level and XP at %d" % index)
		_check(Content.companion_effects(state).get("repair_discount_bp") == 225 + 75 * index, "active discount at %d" % index)
		last_upgrade = receipt
	var before: Dictionary = store.snapshot()
	_check(_issue("above-max", "UpgradePet", DOG).get("error_code") == "LOCKED_CONTENT" and store.snapshot() == before, "max level rejects without mutation")
	_check(_issue("oversize", "RecycleCard", {"item_id":"card_01_01","quantity":3}).get("error_code") == "INVALID_TARGET" and store.snapshot() == before, "oversize recycle never consumes last copy")
	var first_recycle := _issue("recycle-1","RecycleCard",CARD)
	var state_after_first: Dictionary = store.snapshot()
	_check(first_recycle.get("ok") and first_recycle.get("display_summary", {}).get("craft_credit") == 1 and state_after_first["inventory"]["card_01_01"] == 2, "first duplicate recycles once")
	_check(_issue("recycle-1","RecycleCard",CARD) == first_recycle and store.snapshot() == state_after_first, "same command returns retained receipt without another debit")
	_check(bool(_issue("recycle-2","RecycleCard",CARD).get("ok")), "second duplicate recycles")
	var saved: Dictionary = store.snapshot()
	_check(saved["inventory"]["card_01_01"] == 1 and int(saved["wallet"]["craft_credit"]) == int(before["wallet"]["craft_credit"]) + 2, "one card protected, exactly two credits earned")
	_check(_issue("last-card", "RecycleCard", CARD).get("error_code") == "INVALID_TARGET" and store.snapshot() == saved, "last card cannot be recycled")
	root.remove_child(store)
	store.free()
	_check(_open().get("status") == "READY", "reload isolated save")
	var reopened: Dictionary = store.snapshot()
	_check(reopened["wallet"]["craft_credit"] == saved["wallet"]["craft_credit"] and reopened["inventory"] == saved["inventory"], "inventory and credits survive reload")
	_check(reopened["companions"] == saved["companions"] and Content.companion_effects(reopened).get("repair_discount_bp") == 450, "equipped dog and max effect survive reload")
	_check(_issue("dog-3","UpgradePet",DOG) == last_upgrade and store.snapshot() == reopened, "pet receipt survives reload without taking more XP")
	_check(_issue("recycle-1","RecycleCard",CARD) == first_recycle and store.snapshot() == reopened, "recycle receipt survives reload without spending last card")
	print("COMPANION_RECYCLE_STORE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
