extends RefCounted
## Authored test cases only. Call run_cases() after the I4 QA gate.
const Content = preload("res://src/domain/collection/content_commands.gd")
const Collections = preload("res://src/domain/collection/collection_domain.gd")
const Events = preload("res://src/domain/events/event_domain.gd")
const Catalog = preload("res://src/domain/collection/content_catalog.gd")

static func run_cases() -> Dictionary:
	var checks: Dictionary = {}
	var base: Dictionary = {
		"wallet": {"gold": 3000, "gems": 20, "materials": 20, "craft_credit": 0},
		"inventory": {"card_01_01": 3, "pet_dog": 1, "pet_xp": 20},
		"worlds": {"world_01": {"unlocked": true}},
		"missions": {}, "event_archive": {}, "claim_ledger": {}
	}
	var items: Dictionary = Catalog.items()
	var cards: int = 0
	for row in items.values():
		cards += 1 if row.get("type") == "card" else 0
	checks["40_sets_240_cards"] = Catalog.sets().size() == 40 and cards == 240
	var result: Dictionary = Collections.execute("RecycleCard", base, {"item_id": "card_01_01", "quantity": 2}, {})
	checks["recycle_preserves_last_copy"] = result.get("ok") and base["inventory"]["card_01_01"] == 1 and base["wallet"]["craft_credit"] == 2 and not Collections.execute("RecycleCard", base, {"item_id": "card_01_01"}, {}).get("ok")
	result = Collections.execute("BuyVirtualItem", base, {"item_id": "avatar_chick"}, {})
	checks["shop_uses_fixed_virtual_wallet"] = result.get("ok") and result["reward"]["items"]["avatar_chick"] == 1 and base["wallet"]["gold"] == 2750
	result = Collections.execute("EquipPet", base, {"item_id": "pet_dog"}, {})
	var upgraded: Dictionary = Collections.execute("UpgradePet", base, {"item_id": "pet_dog"}, {})
	checks["equipped_pet_effects_capped"] = result.get("ok") and upgraded.get("ok") and Content.companion_effects(base)["repair_discount_bp"] == 225
	var ctx: Dictionary = {"tick": 172800}
	var evt: Dictionary = {"type": "BuildingUpgraded", "payload": {"world_id": "world_01"}}
	Events.consume(base, {"events": [evt, evt]}, ctx)
	var late_ctx: Dictionary = {"tick": 172800 + 86400 * 30}
	var mission: Dictionary = {"id": "daily_build", "cycle_id": "day_2"}
	result = Events.execute("ClaimMission", base, mission, late_ctx)
	checks["old_earned_mission_retained_and_idempotent"] = result.get("ok") and not Events.execute("ClaimMission", base, mission, late_ctx).get("ok")
	var reward: Dictionary = Events.execute("ClaimReward", base, {"all": true}, late_ctx)
	checks["first_two_cards_from_world_progress"] = reward.get("ok") and reward["reward"]["items"].get("card_01_01") == 1 and reward["reward"]["items"].get("card_01_02") == 1
	Events.consume(base, {"events": [{"type": "BotObjectiveBatch", "payload": {"counts": {"bot_0001": {"BuildingUpgraded": 3}}}}]}, late_ctx)
	var board: Dictionary = Content.mission_view(base, int(late_ctx["tick"]))["tournament_board"]
	checks["bot_objective_batch_scores_actual_actions"] = board["opponents"].get("bot_0001") == 6
	return checks
