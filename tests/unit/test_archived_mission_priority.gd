extends SceneTree
const Events = preload("res://src/domain/events/event_domain.gd")
const DAY := 86400

func _initialize() -> void:
	var missions := {}
	for day in range(120, 170):
		var cycle := "day_%d" % day
		missions["daily_build:" + cycle] = {"id":"daily_build","cycle_id":cycle,"target":2,"progress":2,"claimed":true}
	for day in [9, 99]:
		var cycle := "day_%d" % day
		missions["daily_repair:" + cycle] = {"id":"daily_repair","cycle_id":cycle,"target":1,"progress":1,"claimed":false}
	missions["weekly_vault:week_15"] = {"id":"weekly_vault","cycle_id":"week_15","target":3,"progress":3,"claimed":false}
	var state := {"missions":missions}
	var before := state.duplicate(true)
	var history: Array = Events.view(state, 200 * DAY)["mission_history"]
	var before_claim_ok: bool = history.size() == 53 and history[0]["cycle_id"] == "week_15" and history[1]["cycle_id"] == "day_99" and history[2]["cycle_id"] == "day_9" and history[3]["cycle_id"] == "day_169" and state == before
	var claim := Events.execute("ClaimMission", state, {"id":"daily_repair","cycle_id":"day_9"}, {"tick":200 * DAY})
	var later: Array = Events.view(state, 200 * DAY)["mission_history"]
	var success: bool = before_claim_ok and bool(claim.get("ok")) and later[2]["cycle_id"] == "day_169" and later.size() == 53
	print("LANE5_ARCHIVED_MISSION_PRIORITY %s" % ("PASS" if success else "FAIL"))
	quit(0 if success else 1)
