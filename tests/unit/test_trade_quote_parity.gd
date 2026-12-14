extends SceneTree

const Collection = preload("res://src/domain/collection/collection_domain.gd")

func _initialize() -> void:
	var base := {"clock_watermarks":{"last_tick":50},"inventory":{"card_01_01":2},
		"bot_world":{"profiles":{"bot_0001":{"inventory":{"card_02_01":2,"card_02_06":1}}},"trade_offers":{}}}
	var offer := {"bot_id":"bot_0001","offered_item":"card_02_01","requested_item":"card_01_01","offered_quantity":1,"requested_quantity":1}
	var scenarios := {
		"fair": {},
		"not_yet_expired": {"expiry_tick":51},
		"expired": {"expiry_tick":50},
		"unequal": {"offered_item":"card_02_06"},
		"samesies": {"offered_item":"card_01_01"},
		"invalid_quantity": {"offered_quantity":11,"requested_quantity":11},
		"missing_bot": {"bot_id":"missing"},
		"wrong_type": {"offered_item":"pet_capybara"},
		"bot_at_cap": {},
		"player_at_cap": {},
		"player_short": {},
		"bot_short": {},
	}
	var failures := 0
	for label: String in scenarios:
		var state := base.duplicate(true)
		var exchange := offer.duplicate(true)
		exchange.merge(scenarios[label], true)
		state["bot_world"]["trade_offers"]["fixture"] = exchange
		var bot_stock: Dictionary = state["bot_world"]["profiles"]["bot_0001"]["inventory"]
		match label:
			"invalid_quantity":
				bot_stock["card_02_01"] = 25
				state["inventory"]["card_01_01"] = 25
			"bot_at_cap": bot_stock["card_01_01"] = 99
			"player_at_cap": state["inventory"]["card_02_01"] = 99
			"player_short": state["inventory"].erase("card_01_01")
			"bot_short": bot_stock.erase("card_02_01")
		var before: Dictionary = state["inventory"].duplicate(true)
		var quote: Dictionary = Collection.view(state)["trade_offers"]["fixture"]
		var settlement := Collection.execute("TradeCard", state, {"offer_id":"fixture"}, {"tick":50})
		var expected := label in ["fair", "not_yet_expired"]
		if quote["can_accept"] != expected or bool(settlement.get("ok")) != expected or (not expected and state["inventory"] != before):
			failures += 1
			push_error("Unexpected result for " + label)
	print("LANE5_TRADE_QUOTE cases=%d failures=%d" % [scenarios.size(), failures])
	quit(0 if failures == 0 else 1)
