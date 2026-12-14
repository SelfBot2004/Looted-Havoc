extends SceneTree

const Authored = preload("res://src/domain/collection/deferred_content_checks.gd")
const Content = preload("res://src/domain/collection/content_commands.gd")
const Collections = preload("res://src/domain/collection/collection_domain.gd")
const Events = preload("res://src/domain/events/event_domain.gd")
const DAY := 86400

var checks: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	checks.merge(Authored.run_cases())
	_trade()
	_inbox()
	_rotation()
	var failed := 0
	for name: String in checks:
		if not checks[name]:
			failed += 1
		print("A5 %s %s" % ["PASS" if checks[name] else "FAIL", name])
	print("A5_SUMMARY passed=%d failed=%d total=%d" % [checks.size() - failed, failed, checks.size()])
	quit(0 if failed == 0 else 1)

func _trade() -> void:
	var state: Dictionary = {"wallet": {}, "inventory": {"card_01_01": 2}, "bot_world": {
		"profiles": {"bot_0001": {"name": "Mock Bot", "inventory": {"card_02_01": 3, "card_02_06": 1}}},
		"trade_offers": {
			"equal": {"bot_id": "bot_0001", "offered_item": "card_02_01", "requested_item": "card_01_01", "offered_quantity": 1, "requested_quantity": 1},
			"unequal": {"bot_id": "bot_0001", "offered_item": "card_02_06", "requested_item": "card_01_01", "offered_quantity": 1, "requested_quantity": 1},
			"expired": {"bot_id": "bot_0001", "offered_item": "card_02_01", "requested_item": "card_01_01", "offered_quantity": 1, "requested_quantity": 1, "expiry_tick": 5}
		}}}
	var view: Dictionary = Content.collection_view(state)
	checks["trade_quote_has_exact_id_and_named_exchange"] = view["trade_offers"]["equal"]["id"] == "equal" and str(view["trade_offers"]["equal"]["exchange"]).contains("Give 1")
	var result: Dictionary = Collections.execute("TradeCard", state, {"offer_id": "equal"}, {"tick": 5})
	var bot: Dictionary = state["bot_world"]["profiles"]["bot_0001"]["inventory"]
	checks["trade_atomically_moves_both_inventories"] = result.get("ok", false) and state["inventory"] == {"card_01_01": 1, "card_02_01": 1} and int(bot.get("card_02_01", 0)) == 2 and int(bot.get("card_01_01", 0)) == 1
	var after: Dictionary = state["inventory"].duplicate()
	var other_after: Dictionary = bot.duplicate()
	var repeated: Dictionary = Collections.execute("TradeCard", state, {"offer_id": "equal"}, {"tick": 5})
	var unfair: Dictionary = Collections.execute("TradeCard", state, {"offer_id": "unequal"}, {"tick": 5})
	var late: Dictionary = Collections.execute("TradeCard", state, {"offer_id": "expired"}, {"tick": 5})
	checks["trade_replay_unfair_and_expired_no_inventory_mutation"] = not repeated.get("ok", false) and not unfair.get("ok", false) and not late.get("ok", false) and after == state["inventory"] and other_after == bot

func _inbox() -> void:
	var state: Dictionary = {"inventory": {"card_01_01": 99}, "wallet": {}, "claim_ledger": {}, "event_archive": {"inbox": {
		"a": {"id": "a", "label": "Full stack", "reward": {"gold": 25, "items": {"card_01_01": 1}}, "claimed": false},
		"b": {"id": "b", "label": "Coins", "reward": {"gold": 40}, "claimed": false},
		"c": {"id": "c", "label": "Card", "reward": {"items": {"card_01_02": 1}}, "claimed": false}
	}}}
	var view: Dictionary = Content.mission_view(state, 0)
	var preview: Dictionary = view["inbox_bulk"]
	var result: Dictionary = Events.execute("ClaimReward", state, {"all": true}, {"tick": 0})
	checks["bulk_preview_matches_claim_and_protects_earned_blocked_reward"] = preview["ids"] == ["b", "c"] and preview["blocked_ids"] == ["a"] and result.get("ok", false) and result.get("reward", {}) == preview["reward"] and not state["event_archive"]["inbox"]["a"]["claimed"]
	var repeat: Dictionary = Events.execute("ClaimReward", state, {"all": true}, {"tick": 0})
	state["inventory"]["card_01_01"] = 98
	var unblocked: Dictionary = Events.execute("ClaimReward", state, {"id": "a"}, {"tick": 0})
	checks["bulk_replay_rejected_and_old_full_stack_grant_remains_claimable"] = not repeat.get("ok", false) and unblocked.get("ok", false) and int(unblocked["reward"]["gold"]) == 25 and int(unblocked["reward"]["items"]["card_01_01"]) == 1

func _rotation() -> void:
	var state: Dictionary = {}
	var early: int = 3 * DAY + DAY - 1
	var model: Dictionary = Content.mission_view(state, early)
	var active: String = model["active_season"]
	var season_def: Dictionary = {}
	for row: Dictionary in model["seasons"]:
		if row["id"] == active: season_def = row
	checks["UTC_midnight_and_Monday_boundaries"] = int(model["daily_reset_utc_s"]) == 4 * DAY and int(model["weekly_reset_utc_s"]) == 4 * DAY and Content.mission_view(state, 4 * DAY)["weekly_cycle"] != model["weekly_cycle"]
	var started: Dictionary = Events.execute("StartSeason", state, {"id": active}, {"tick": early})
	var named: String = str(season_def["trigger_event"])
	var committed: Array = []
	for _i: int in range(int(season_def["target"])):
		committed.append({"type": named, "payload": {}})
	Events.consume(state, {"events": committed}, {"tick": early + 28 * DAY})
	var old_claim: Dictionary = Events.execute("ClaimSeason", state, {"id": active}, {"tick": early + 29 * DAY})
	var duplicates: Dictionary = Events.execute("ClaimSeason", state, {"id": active}, {"tick": early + 29 * DAY})
	var rollback: Dictionary = Content.mission_view(state, early)
	var rows: Array = Content.seasonal_world_access(state, early)
	var archived: bool = false
	for row: Dictionary in rows:
		if row["season_id"] == active:
			archived = row["archive_unlocked"] and not row["offered"]
	checks["late_season_reward_and_archive_survive_clock_rollback"] = started.get("ok", false) and old_claim.get("ok", false) and not duplicates.get("ok", false) and rollback["active_season"] != active and archived
