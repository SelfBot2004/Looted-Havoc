extends SceneTree
## Authored for I4 only. Do not run before complete integrated I3.
const Campaign = preload("res://src/domain/world/world_progression.gd")
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var lane := Campaign.new()
	var state: Dictionary = {
		"progression":{"xp":0}, "worlds":{}, "research":{},
		"wallet":{"gold":100_000,"materials":1_000, "gems":20, "prestige_points":0},
		"action_queue":[]
	}
	lane._initialize_state(state)
	var view: Dictionary = lane.world_view(state, "world_01")
	_expect(view.get("unlocked", false), "starting world unlocked")
	if view.get("buildings", []).size() != 5:
		_expect(false, "starting world contains all five buildings")
		quit(1)
		return
	_expect(lane.progression_view(state)["map"].size() == 40, "campaign map retains all forty nodes")
	var first: String = view["buildings"][0]["id"]
	var building_args := {"world_id":"world_01", "building_id":first}
	var ctx := {"command_id":"case_world", "tick":0}
	var before_gold: int = state["wallet"]["gold"]
	_expect(not Campaign.apply_damage(state["worlds"]["world_01"], first, 1)["ok"], "empty plots immune")
	var up: Dictionary = lane._dispatch(state, building_args, ctx, "UpgradeBuilding")
	_expect(up["ok"] and state["wallet"]["gold"] < before_gold, "purchase spends gold and advances stage")
	var hurt: Dictionary = Campaign.apply_damage(state["worlds"]["world_01"], first, 2)
	_expect(hurt.get("damage_applied",0) == 2 and hurt["world"]["buildings"][0]["purchased_stage"] == 1, "damage never removes investment")
	_expect(state["worlds"]["world_01"]["buildings"][0]["damage"] == 0, "damage adapter doesn't mutate source")
	state["worlds"]["world_01"] = hurt["world"]
	_expect(lane._dispatch(state, building_args, ctx, "RepairBuilding")["ok"], "purchased building repairs")
	_expect(state["worlds"]["world_01"]["buildings"][0].get("damage") == 0, "repair restores function")
	_expect(not lane._dispatch(state, {"world_id":"world_02"}, ctx, "UnlockWorld")["ok"], "next world stays locked")
	for b: Dictionary in state["worlds"]["world_01"]["buildings"]:
		b["purchased_stage"] = 5
	state["worlds"]["world_01"]["buildings"][0]["purchased_stage"] = 4
	_expect(lane._dispatch(state, building_args, ctx, "UpgradeBuilding")["ok"], "final upgrade completes world")
	_expect(lane._dispatch(state, {"world_id":"world_01"},ctx,"ClaimWorldCompletion")["ok"], "completion reward once")
	_expect(not lane._dispatch(state, {"world_id":"world_01"},ctx,"ClaimWorldCompletion")["ok"], "duplicate claim rejected")
	_expect(lane._dispatch(state, {"world_id":"world_02"}, ctx, "UnlockWorld")["ok"], "complete world opens next")
	var gate: Dictionary = lane._new_world("world_05", true)
	gate["completed_once"] = true
	state["worlds"]["world_05"] = gate
	_expect(not lane._dispatch(state, {"world_id":"world_06"},ctx,"UnlockWorld")["ok"], "boss gates chapter")
	gate["boss_state"]["cleared"] = true
	_expect(lane._dispatch(state, {"world_id":"world_06"},ctx,"UnlockWorld")["ok"], "boss clear opens chapter")
	_expect(Campaign.level_for_xp(129) == 1 and Campaign.level_for_xp(130) == 2, "XP progression exact first threshold")
	lane.register_seasonal_source(_seasons)
	var seasonal := {"world_id":"event_world_lantern_fair"}
	_expect(not lane._dispatch(state, seasonal, ctx, "UnlockWorld")["ok"], "inactive unseen event world locked")
	state["event_archive"] = {"fixture_offered":true}
	_expect(lane._dispatch(state, seasonal, ctx, "UnlockWorld")["ok"], "offered event world opens separately")
	var event_view: Dictionary = lane.world_view(state, seasonal["world_id"])
	_expect(event_view.get("buildings", []).size() == 5, "event world can build")
	_expect(state["progression"]["world_id"] == "world_06", "event selection preserves campaign world")
	var event_buy := {"world_id":seasonal["world_id"], "building_id":"b_06_01"}
	_expect(lane._dispatch(state, event_buy, ctx, "UpgradeBuilding")["ok"], "seasonal building purchases executable")
	_expect(state["worlds"]["world_06"]["buildings"][0]["purchased_stage"] == 0, "seasonal purchase cannot change campaign settlement")
	state["event_archive"] = {"fixture_archived":true}
	_expect(lane._dispatch(state, seasonal, ctx, "UnlockWorld")["ok"], "archived event world remains playable")
	_expect(lane.progression_view(state)["map"].size() == 40, "event does not become campaign world 41")
	quit(1 if _failed else 0)

func _seasons(state: Dictionary, _tick: int) -> Array[Dictionary]:
	var flags: Dictionary = state.get("event_archive", {})
	return [{"id":"event_world_lantern_fair","season_id":"lantern_fair","name":"Lantern Fair",
		"source_world_id":"world_06","offered":flags.get("fixture_offered",false),
		"archive_unlocked":flags.get("fixture_archived",false)}]

func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failed += 1
		push_error(label)
