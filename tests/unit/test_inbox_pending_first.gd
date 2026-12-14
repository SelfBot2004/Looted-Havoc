extends SceneTree

const Events = preload("res://src/domain/events/event_domain.gd")

func _initialize() -> void:
	var inbox := {}
	for i in range(45):
		var id := "claimed_%02d" % i
		inbox[id] = {"id":id,"label":"Claimed","reward":{"gold":1},"claimed":true}
	inbox["blocked"] = {"id":"blocked","label":"Blocked","reward":{"items":{"pet_xp":7}},"claimed":false}
	inbox["pending"] = {"id":"pending","label":"Pending","reward":{"gold":2},"claimed":false}
	var state := {"inventory":{"pet_xp":99999},"event_archive":{"inbox":inbox}}
	var before := state.duplicate(true)
	var view := Events.view(state, 0)
	var first: Array = view["inbox"].slice(0, 40)
	var success: bool = first[0]["id"] == "pending" and first[0]["claimable"] and first[1]["id"] == "blocked" and not first[1]["claimable"] and view["inbox"].size() == 47 and state == before
	print("LANE5_INBOX_PENDING_FIRST %s" % ("PASS" if success else "FAIL"))
	quit(0 if success else 1)
