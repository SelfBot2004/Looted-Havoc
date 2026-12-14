extends SceneTree
const World = preload("res://src/domain/world/world_progression.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error(label)

func _run() -> void:
	_expect(World.level_for_xp(1_000_000_000_000_001) >= World.level_for_xp(1_000_000_000_000_000), "upper XP curve monotonic")
	_expect(World.level_for_xp(2_000_000_000_000_000) > World.level_for_xp(1_000_000_000_000_000), "persisted XP over 1e15 continues advancing")
	_expect(World.level_for_xp(9_000_000_000_000_000_000) == 1_341_640_784, "exact capped int XP boundary")
	var lane := World.new()
	var state: Dictionary = {"progression": {"xp": 0}, "worlds": {}, "research": {}, "wallet": {}}
	lane._initialize_state(state)
	var context := {"command_id":"boundary", "tick":0}
	state["progression"]["achievements"]["world_11_complete"] = true
	var secret: Dictionary = lane.progression_view(state)["secret_worlds"][0]
	var closed: Dictionary = lane._dispatch(state, {"world_id":"secret_twilight_forest"}, context, "UnlockWorld")
	_expect(not closed.get("ok",false), "prestige-locked source cannot enter secret")
	_expect(not secret.get("unlocked",false), "secret read model must agree with blocked command")
	state["worlds"]["world_11"] = lane._new_world("world_11", true)
	secret = lane.progression_view(state)["secret_worlds"][0]
	var opened: Dictionary = lane._dispatch(state, {"world_id":"secret_twilight_forest"}, context, "UnlockWorld")
	_expect(secret.get("unlocked",false) and opened.get("ok",false), "achievement plus source opens secret")
	print("A3_BOUNDARY passed=%d failed=%d" % [passed,failed])
	quit(1 if failed else 0)
