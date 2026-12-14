extends SceneTree

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")

var sequence := 0
var passed := 0
var failed := 0
var store: Node
var modules: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func issue(kind: String, payload: Dictionary = {}) -> Dictionary:
	sequence += 1
	return store.submit({"id":"a3-extra:%d"%sequence, "expected_revision":store.revision(), "type":kind, "payload":payload})

func verify(result: bool, name: String) -> void:
	if result:
		passed += 1
	else:
		failed += 1
		push_error(name)

func _run() -> void:
	var isolated := "user://a3-extra-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	store = Store.new()
	store._saves = Saves.new(isolated)
	store._settings_repo = Settings.new(isolated)
	root.add_child(store)
	modules = Bootstrap.register_all(store)
	verify(store.boot().status == "NEW" and store.new_game().ok, "fresh save")
	var world: Object = modules.world
	var paid_before: int = store.snapshot().wallet.gold
	verify(issue("SelectResearch", {"node_id":"economy_1"}).ok, "select research")
	verify(issue("SelectResearch", {"node_id":"economy_1", "cancel":true}).ok, "cancel research")
	verify(store.snapshot().wallet.gold == paid_before and store.snapshot().research.queue.is_empty(), "free cancellation")
	verify(issue("SelectResearch", {"node_id":"economy_1"}).ok, "re-pad queue")
	verify(issue("ConfigureAutomation", {"research":true, "gold_floor":9999}).ok, "configure with protected minimum")
	verify(world.next_automation_command(store.snapshot()).is_empty(), "protected balance blocks automation")
	verify(issue("ConfigureAutomation", {"gold_floor":0}).ok, "remove protected minimum")
	var suggestion: Dictionary = world.next_automation_command(store.snapshot())
	verify(suggestion.get("type", "") == "CompleteResearch", "research automation legal proposal")
	if not suggestion.is_empty():
		verify(issue(suggestion.type, suggestion.payload).ok, "dispatch research proposal")
	verify(store.snapshot().research.completed.has("economy_1"), "funded research committed")
	verify(int(world.modifiers(store.snapshot()).get("repair_discount_bp",0))==300, "configured modifier takes effect")
	var stale: int = store.revision()
	verify(not issue("CompleteResearch", {"node_id":"economy_1"}).ok and store.revision()==stale, "duplicate research preserves revision")
	var seasonal: Array = world.progression_view(store.snapshot()).get("seasonal_worlds",[])
	var offered: String = ""
	for row: Dictionary in seasonal:
		if row.get("offered",false):
			offered = str(row["id"])
	verify(not offered.is_empty(), "catalogued active seasonal provider")
	if not offered.is_empty():
		var selection: Dictionary = issue("UnlockWorld", {"world_id":offered})
		verify(selection.ok, "exact provider seasonal entry commits")
		var view: Dictionary = world.world_view(store.snapshot(), offered)
		var buildings: Array = view.get("buildings", [])
		verify(buildings.size()==5 and view.get("unlocked",false), "seasonal selected and rendered as distinct read model")
		if not buildings.is_empty():
			verify(issue("UpgradeBuilding",{"world_id":offered,"building_id":buildings[0]["id"]}).ok, "seasonal building command commits")
		verify(store.snapshot().progression.world_id == "world_01", "seasonal keeps campaign selection")
		verify(world.progression_view(store.snapshot()).map.size()==40, "seasonal leaves main map at 40")
	print("A3_EXTRA passed=%d failed=%d" % [passed,failed])
	quit(1 if failed else 0)
