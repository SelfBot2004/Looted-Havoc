extends RefCounted
## A4 handlers only mutate a detached transaction candidate. Core persists receipts,
## publishes events, advances RNG and credits rewards atomically.

const BotWorld = preload("res://src/domain/ai/bot_world.gd")
const Vault = preload("res://src/domain/combat/vault.gd")
const WorldProgression = preload("res://src/domain/world/world_progression.gd")
const ENCOUNTERS_PATH := "res://data/enemies/encounters.json"
const MAX_TRADE_OFFERS := 25

static var _encounters: Dictionary = {}
static var _modifier_source: Callable

static func register_modifier_source(provider: Callable) -> void:
	_modifier_source = provider

static func _modifier(game: Dictionary, key: String, maximum: int) -> int:
	if not _modifier_source.is_valid():
		return 0
	var effects: Variant = _modifier_source.call(game)
	return clampi(int(effects.get(key, 0)), 0, maximum) if effects is Dictionary else 0

static func shield_view(game: Dictionary) -> Dictionary:
	var stored: Dictionary = game.get("bot_world", {}).get("shields", {"capacity":1, "charges":0})
	var purchased := clampi(int(stored["capacity"]), 1, 5)
	var total := mini(5, purchased + _modifier(game, "shield_capacity", 4))
	return {"capacity":total, "purchased_capacity":purchased, "charges":mini(total, int(stored["charges"]))}

static func register_with(core: Object) -> void:
	core.register_handler("Attack", attack)
	core.register_handler("Revenge", revenge)
	core.register_handler("Sabotage", sabotage)
	core.register_handler("RaidDig", raid_dig)
	core.register_handler("PrepareBoss", prepare_boss)
	core.register_handler("ResolveBossPhase", resolve_boss)
	core.register_handler("JoinClan", join_clan)
	core.register_handler("AcceptAlliance", accept_alliance)
	core.register_handler("UpgradeShield", upgrade_shield)
	core.register_handler("ReplenishShield", replenish_shield)
	core.register_handler("SimulateBots", simulate_bots)
	core.register_handler("RefreshTradeOffers", refresh_trade_offers)
	core.register_offline("bots", offline)
	core.register_initializer("bots", initialize_profile)

static func initialize_profile(game: Dictionary) -> void:
	BotWorld.initialize(game, int(game.get("clock_watermarks", {}).get("last_tick", 0)))

static func encounters() -> Dictionary:
	if _encounters.is_empty():
		var file := FileAccess.open(ENCOUNTERS_PATH, FileAccess.READ)
		if file != null:
			var decoded: Variant = JSON.parse_string(file.get_as_text())
			if decoded is Dictionary:
				for boss: Dictionary in decoded.get("bosses", []):
					var reward: Dictionary = boss.get("reward", {})
					for key: String in reward:
						reward[key] = int(reward[key])
				_encounters = decoded
	return _encounters.duplicate(true)

static func _fail(code: String) -> Dictionary:
	return {"ok":false, "error_code":code}

static func _event(kind: String, payload: Dictionary) -> Dictionary:
	return {"type":kind, "payload":payload}

static func _ok(info: Dictionary, events: Array = [], reward: Dictionary = {}) -> Dictionary:
	return {"ok":true, "display_summary":info, "events":events, "reward":reward}

static func _world(game: Dictionary, key: String) -> Dictionary:
	var world: Dictionary = game.get("worlds", {}).get(key, {})
	return world if bool(world.get("unlocked", false)) else {}

static func _view_for_command(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	var world_id := str(payload.get("world_id", ""))
	var bot_id := str(payload.get("bot_id", ""))
	var bot: Dictionary = data.get("profiles", {}).get(bot_id, {})
	if not _hostile_block(game, data, bot, world_id).is_empty():
		return {}
	return {"data":data, "world_id":world_id, "bot":bot}

static func _token(game: Dictionary, token_id: String, kind: String, world_id: String) -> Dictionary:
	if token_id.is_empty():
		return {}
	for token: Dictionary in game.get("action_queue", []):
		if str(token.get("id", "")) != token_id or str(token.get("type", "")) != kind or bool(token.get("claimed", false)):
			continue
		var token_world := str(token.get("world_id", ""))
		if token_world.is_empty() or token_world == world_id:
			return token
	return {}

static func _record(data: Dictionary, info: Dictionary) -> void:
	var history: Array = data["player_history"]
	history.append(info.duplicate(true))
	if history.size() > BotWorld.HISTORY_LIMIT:
		history.pop_front()

static func _new_token(ctx: Dictionary, kind: String, world_id: String) -> Dictionary:
	var source := str(ctx["command_id"])
	return {"id":"rival:" + source.sha256_text().left(32) + ":" + kind, "type":kind, "source":source, "world_id":world_id, "claimed":false}

static func attack(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	return _hostile(game, payload, ctx, "attack", false)

static func revenge(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	return _hostile(game, payload, ctx, "attack", true)

static func sabotage(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	return _hostile(game, payload, ctx, "sabotage", false)

static func _hostile(game: Dictionary, payload: Dictionary, ctx: Dictionary, kind: String, is_revenge: bool) -> Dictionary:
	var target := _view_for_command(game, payload, ctx)
	if target.is_empty():
		return _fail("INVALID_TARGET")
	var data: Dictionary = target["data"]
	var world_id: String = target["world_id"]
	var bot: Dictionary = target["bot"]
	if is_revenge and str(data["revenge"].get(bot["id"], {}).get("world_id", "")) != world_id:
		return _fail("INVALID_TARGET")
	var chain_id := str(payload.get("chain_id", ""))
	var existing: Dictionary = data["chain"]
	var building_id := str(payload.get("building_id", ""))
	if not chain_id.is_empty():
		if kind != "attack" or is_revenge or not bool(payload.get("confirm_chain", false)) or str(existing.get("id", "")) != chain_id or existing.get("bot_id", "") != bot["id"] or existing.get("world_id", "") != world_id or int(existing.get("count", 3)) >= 3:
			return _fail("INVALID_TARGET")
	var token := _token(game, str(payload.get("token_id", "")), kind, world_id)
	if token.is_empty():
		return _fail("INSUFFICIENT_RESOURCES")
	var shielded := int(bot["shields"]) > 0
	var building_found := false
	for b: Dictionary in bot["buildings"]:
		if b["id"] == building_id and int(b["purchased_stage"]) > 0 and int(b["damage"]) < 2:
			building_found = true
			break
	if kind == "sabotage" and not shielded:
		return _fail("INVALID_TARGET")
	if kind == "attack" and not building_found:
		return _fail("INVALID_TARGET")
	if shielded:
		bot["shields"] -= 1
	else:
		for b: Dictionary in bot["buildings"]:
			if b["id"] == building_id:
				b["damage"] += 1
				break
	token["claimed"] = true
	if is_revenge:
		data["revenge"].erase(bot["id"])
	var count := 1 if chain_id.is_empty() else int(existing["count"]) + 1
	if kind == "attack" and not is_revenge:
		data["chain"] = {"id":str(ctx["command_id"]) if chain_id.is_empty() else chain_id, "count":count, "bot_id":bot["id"], "world_id":world_id}
	else:
		data["chain"] = {}
	var info := {"kind": "revenge" if is_revenge else kind, "bot_id":bot["id"], "world_id":world_id, "building_id":building_id, "shielded":shielded, "chain":data["chain"].duplicate(true), "tick":int(ctx["tick"])}
	_record(data, info)
	BotWorld.add_history(bot, int(ctx["tick"]), "player_action", info)
	var scale := BotWorld.world_number(world_id)
	var reward := {"gold":20 + scale * 5, "materials":1, "xp":10} if kind == "attack" and not shielded else {"xp":3}
	return _ok(info, [_event("BotAction", info), _event("AttackResolved" if kind == "attack" else "SabotageResolved", info)], reward)

static func raid_dig(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var vault: Dictionary = data["vault"]
	if not payload.has("spot"):
		if not vault.is_empty() and int(vault["remaining"]) > 0:
			return _fail("ACTION_BUSY")
		var target := _view_for_command(game, payload, ctx)
		if target.is_empty():
			return _fail("INVALID_TARGET")
		var world_id: String = target["world_id"]
		var token := _token(game, str(payload.get("token_id", "")), "raid", world_id)
		if token.is_empty():
			return _fail("INSUFFICIENT_RESOURCES")
		token["claimed"] = true
		vault = Vault.begin(str(ctx["command_id"]), BotWorld.world_number(world_id), ctx["rng"])
		vault["bot_id"] = target["bot"]["id"]
		vault["world_id"] = world_id
		var clue_count := _modifier(game, "vault_clues", 2)
		var clue_spots: Array = []
		var cells: Array = vault["cells"]
		for i: int in range(cells.size()):
			if clue_spots.size() >= clue_count:
				break
			if int(cells[i]) > 0:
				clue_spots.append(i)
		vault["clue_spots"] = clue_spots
		data["vault"] = vault
		return _ok({"remaining":3, "vault_id":vault["id"], "picked":[], "clue_spots":clue_spots.duplicate()}, [_event("RaidStarted", {"bot_id":vault["bot_id"], "world_id":world_id})])
	if vault.is_empty() or not (payload["spot"] is int or payload["spot"] is float) or float(payload["spot"]) != floorf(float(payload["spot"])):
		return _fail("INVALID_TARGET")
	var result := Vault.dig(vault, int(payload["spot"]))
	if not bool(result["ok"]):
		return result
	var next: Dictionary = result["vault"]
	data["vault"] = next
	var details := {"vault_id":next["id"], "world_id":next["world_id"], "bot_id":next["bot_id"], "remaining":next["remaining"], "picked":next["picked"].duplicate(), "gold":result["gold"], "earned":next["earned"], "reveal":result["reveal"]}
	var reward := {"gold":result["gold"], "materials":1 if int(result["gold"]) > 0 else 0}
	var events: Array = [_event("RaidDigResolved", details)]
	if bool(result["completed"]):
		reward["xp"] = 15
		reward["tokens"] = [_new_token(ctx, "sabotage", str(next["world_id"]))]
		events.append(_event("RaidCompleted", details))
		_record(data, {"kind":"raid", "bot_id":next["bot_id"], "tick":int(ctx["tick"]), "gold":next["earned"]})
	return _ok(details, events, reward)

static func vault_view(game: Dictionary) -> Dictionary:
	var vault: Dictionary = game.get("bot_world", {}).get("vault", {})
	if vault.is_empty():
		return {}
	var result := vault.duplicate(true)
	if int(result["remaining"]) > 0:
		result.erase("cells")
	return result

static func _boss_definition(world_id: String) -> Dictionary:
	for entry: Dictionary in encounters().get("bosses", []):
		if entry["world_id"] == world_id:
			return entry
	return {}

static func prepare_boss(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var world_id := str(payload.get("world_id", ""))
	var world := _world(game, world_id)
	var boss: Dictionary = world.get("boss_state", {})
	if not bool(world.get("completed_once", false)) or bool(boss.get("cleared", false)) or _boss_definition(world_id).is_empty():
		return _fail("LOCKED_CONTENT")
	if int(data["boss_ready"].get(world_id, 0)) > 0:
		return _fail("ACTION_BUSY")
	data["boss_ready"][world_id] = 1
	return _ok({"world_id":world_id, "prepared":true}, [_event("BossPrepared", {"world_id":world_id})])

static func resolve_boss(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var world_id := str(payload.get("world_id", ""))
	var world := _world(game, world_id)
	var spec := _boss_definition(world_id)
	var boss: Dictionary = world.get("boss_state", {})
	if spec.is_empty() or not bool(world.get("completed_once", false)) or bool(boss.get("cleared", false)):
		return _fail("LOCKED_CONTENT")
	var phases: Array = spec["phases"]
	var phase := int(boss.get("phase_index", 0))
	if phase < 0 or phase >= phases.size():
		return _fail("INVALID_CONFIG")
	var objective: Dictionary = phases[phase]
	var move := str(payload.get("move", ""))
	if move not in objective["allowed"]:
		return _fail("INVALID_TARGET")
	var token := _token(game, str(payload.get("token_id", "")), "attack", world_id)
	if token.is_empty():
		if int(data["boss_ready"].get(world_id, 0)) < 1:
			return _fail("INSUFFICIENT_RESOURCES")
		data["boss_ready"].erase(world_id)
	else:
		token["claimed"] = true
	var remaining := maxi(0, int(boss.get("remaining", objective["health"])) - int(objective["damage"][move]))
	if remaining == 0:
		phase += 1
		if phase < phases.size():
			remaining = int(phases[phase]["health"])
	var cleared := phase == phases.size()
	boss.merge({"phase_index":phase, "remaining":remaining, "cleared":cleared, "boss_id":spec["id"]}, true)
	world["boss_state"] = boss
	var info := {"boss_id":spec["id"], "world_id":world_id, "phase_index":phase, "remaining":remaining, "cleared":cleared, "move":move}
	return _ok(info, [_event("BossCleared" if cleared else "BossPhaseResolved", info)], spec["reward"].duplicate(true) if cleared else {})

static func join_clan(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var clan_id := str(payload.get("clan_id", ""))
	for clan: Dictionary in data["clans"]:
		if clan["id"] == clan_id:
			if data["player_clan_id"] == clan_id:
				return _fail("DUPLICATE_CLAIM")
			data["player_clan_id"] = clan_id
			return _ok({"clan_id":clan_id}, [_event("ClanJoined", {"clan_id":clan_id})])
	return _fail("INVALID_TARGET")

static func accept_alliance(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var bot_id := str(payload.get("bot_id", ""))
	var bot: Dictionary = data["profiles"].get(bot_id, {})
	if bot.is_empty():
		return _fail("INVALID_TARGET")
	if data["alliances"].has(bot_id):
		return _fail("DUPLICATE_CLAIM")
	if not _can_alliance(data, bot):
		return _fail("INVALID_TARGET")
	data["alliances"][bot_id] = {"since":int(ctx["tick"]), "faction_id":bot["faction_id"]}
	var info := {"bot_id":bot_id, "faction_id":bot["faction_id"], "is_ai":true}
	return _ok(info, [_event("AllianceAccepted", info)])

static func upgrade_shield(game: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var shields: Dictionary = data["shields"]
	var old := int(shields["capacity"])
	if old >= 5:
		return _fail("LOCKED_CONTENT")
	var cost := old * 250
	var wallet: Dictionary = game["wallet"]
	if int(wallet["gold"]) < cost:
		return _fail("INSUFFICIENT_RESOURCES")
	wallet["gold"] = int(wallet["gold"]) - cost
	shields["capacity"] = old + 1
	return _ok(shields.duplicate(true), [_event("ShieldUpgraded", shields.duplicate(true))])

static func replenish_shield(game: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var shields: Dictionary = data["shields"]
	var limits := shield_view(game)
	if int(limits["charges"]) >= int(limits["capacity"]):
		return _fail("INVALID_TARGET")
	var wallet: Dictionary = game["wallet"]
	if int(wallet["materials"]) < 2:
		return _fail("INSUFFICIENT_RESOURCES")
	wallet["materials"] = int(wallet["materials"]) - 2
	shields["charges"] += 1
	var info := shield_view(game)
	return _ok(info, [_event("ShieldReplenished", info)])

static func refresh_trade_offers(game: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var data := BotWorld.initialize(game, int(ctx["tick"]))
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var profiles: Dictionary = data["profiles"]
	var inventory: Dictionary = game.get("inventory", {})
	var existing: Dictionary = data["trade_offers"]
	var active_pairs: Dictionary = {}
	for previous_id: String in existing.keys():
		var row: Dictionary = existing[previous_id]
		if bool(row.get("accepted", false)):
			existing.erase(previous_id)
		else:
			var old_bot: Dictionary = profiles.get(row["bot_id"], {})
			var old_inventory: Dictionary = old_bot.get("inventory", {})
			if int(old_inventory.get(row["offered_item"], 0)) < 1 or int(inventory.get(row["requested_item"], 0)) < 1:
				existing.erase(previous_id)
			else:
				active_pairs["%s:%s:%s" % [row["bot_id"], row["requested_item"], row["offered_item"]]] = true
	var bot_ids: Array = profiles.keys()
	var user_cards: Array = inventory.keys()
	var values := [1, 1, 2, 3, 5, 8]
	var added := 0
	bot_ids.sort()
	user_cards.sort()
	for id: String in bot_ids:
		if existing.size() >= MAX_TRADE_OFFERS:
			break
		var cards: Dictionary = profiles[id]["inventory"]
		var their_cards: Array = cards.keys()
		their_cards.sort()
		for ask: String in user_cards:
			if existing.size() >= MAX_TRADE_OFFERS:
				break
			if not ask.begins_with("card_") or int(inventory[ask]) < 2:
				continue
			for offer: String in their_cards:
				if existing.size() >= MAX_TRADE_OFFERS:
					break
				if not offer.begins_with("card_") or ask == offer or ask.right(2) != offer.right(2) or int(cards[offer]) < 2 or int(inventory.get(offer, 0)) > 0:
					continue
				var slot := int(offer.right(2))
				if slot < 1 or slot > values.size():
					continue
				var pair := "%s:%s:%s" % [id, ask, offer]
				if not active_pairs.has(pair):
					var offer_id := "trade:" + str(ctx["command_id"]).sha256_text().left(16) + ":" + pair
					active_pairs[pair] = true
					existing[offer_id] = {"id":offer_id, "bot_id":id, "offered_item":offer, "requested_item":ask, "offered_quantity":1, "requested_quantity":1, "fair_value_band":values[slot - 1], "accepted":false}
					added += 1
	return _ok({"new_offers":added}, [_event("TradeOffersRefreshed", {"count":added})])

static func simulate_bots(game: Dictionary, _payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var tick := int(ctx["tick"])
	var data := BotWorld.initialize(game, tick)
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var from_tick := int(data["last_action_tick"])
	var result := BotWorld.advance(data, from_tick, tick, ctx["rng"])
	return _ok({"bot_steps":result["steps"]}, _bot_events(result))

static func offline(game: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var to_tick := int(payload.get("to_tick", ctx["tick"]))
	var from_tick := int(payload.get("from_tick", to_tick))
	var data := BotWorld.initialize(game, from_tick)
	if data.is_empty():
		return _fail("INVALID_CONFIG")
	var ran := BotWorld.advance(data, from_tick, to_tick, ctx["rng"])
	var summary := {"bot_steps":ran["steps"], "offline_damage":0, "shield_absorbed":false}
	var events := _bot_events(ran)
	var return_id := int(payload.get("interval_end_tick", to_tick))
	if return_id <= int(data.get("last_threat_interval_end_tick", -1)):
		return _ok(summary, events)
	var active_id := _latest_world(game)
	if active_id.is_empty():
		return _ok(summary, events)
	var bot: Dictionary = {}
	for id: String in ran["aggressors"]:
		var candidate: Dictionary = data["profiles"].get(id, {})
		if _hostile_block(game, data, candidate, active_id).is_empty() and int(candidate.get("resources", {}).get("gold", 0)) >= 5:
			bot = candidate
			break
	if bot.is_empty():
		return _ok(summary, events)
	var aggressor: String = bot["id"]
	var world := _world(game, active_id)
	var candidates: Array = []
	for b: Dictionary in world.get("buildings", []):
		if int(b.get("purchased_stage", 0)) > 0 and int(b.get("damage", 0)) < 2:
			candidates.append(b["id"])
	if candidates.is_empty():
		return _ok(summary, events)
	var profile: Dictionary = game.get("profile", {})
	if bool(profile.get("tutorial_active", false)):
		return _ok(summary, events)
	var shields: Dictionary = data["shields"]
	var bot_resources: Dictionary = bot["resources"]
	if int(bot_resources["gold"]) < 5:
		return _ok(summary, events)
	var info := {"kind":"offline_attack", "bot_id":aggressor, "world_id":active_id, "tick":to_tick, "is_ai":true}
	var effective_shields := shield_view(game)
	if int(effective_shields["charges"]) > 0:
		shields["charges"] = int(effective_shields["charges"]) - 1
		summary["shield_absorbed"] = true
	else:
		var start: int = ctx["rng"].range_int(0, candidates.size() - 1, "ai")
		for i: int in range(candidates.size()):
			if int(summary["offline_damage"]) >= 2:
				break
			var building_id: String = candidates[posmod(start + i, candidates.size())]
			var result := WorldProgression.apply_damage(world, building_id, 2 - int(summary["offline_damage"]))
			if bool(result.get("ok", false)):
				world = result["world"]
				game["worlds"][active_id] = world
				summary["offline_damage"] += int(result["damage_applied"])
				events.append(_event("BuildingDamaged", {"world_id":active_id, "building_id":building_id, "damage":int(result["damage_applied"]), "bot_id":aggressor}))
		if int(summary["offline_damage"]) == 0:
			return _ok(summary, events)
	bot_resources["gold"] -= 5
	data["last_threat_interval_end_tick"] = return_id
	info.merge(summary, true)
	_record(data, info)
	BotWorld.add_history(bot, to_tick, "offline_attack", info)
	data["revenge"].erase(aggressor)
	data["revenge"][aggressor] = {"tick":to_tick, "world_id":active_id}
	if data["revenge"].size() > 12:
		var oldest: String = data["revenge"].keys()[0]
		data["revenge"].erase(oldest)
	events.append(_event("BotAction", info))
	return _ok(summary, events)

static func _bot_events(result: Dictionary) -> Array:
	var events: Array = []
	if int(result["steps"]) > 0:
		events.append(_event("BotsAdvanced", {"steps":result["steps"]}))
	var objective_counts: Dictionary = result.get("objective_counts", {})
	if not objective_counts.is_empty():
		events.append(_event("BotObjectiveBatch", {"counts":objective_counts}))
	return events

static func _latest_world(game: Dictionary) -> String:
	var explicit := str(game.get("progression", {}).get("active_world_id", ""))
	if not explicit.is_empty() and not _world(game, explicit).is_empty():
		return explicit
	var result := ""
	for id: String in game.get("worlds", {}):
		if id > result and not _world(game, id).is_empty():
			result = id
	return result

static func leaderboard(game: Dictionary) -> Array:
	var rows: Array = []
	for bot: Dictionary in game.get("bot_world", {}).get("profiles", {}).values():
		rows.append({"id":bot["id"], "name":bot["name"], "level":bot["level"], "world_id":bot["world_id"], "progress":bot["progress"], "is_ai":true})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["world_id"] != b["world_id"]:
			return str(a["world_id"]) > str(b["world_id"])
		if a["progress"] != b["progress"]:
			return int(a["progress"]) > int(b["progress"])
		return str(a["id"]) < str(b["id"])
	)
	return rows

## Read models return only display-safe fields. No saves, RNG or state mutation.
static func _clean_label(value: Variant, length: int = 64) -> String:
	return str(value).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(length)

static func faction_view(game: Dictionary) -> Dictionary:
	var data: Dictionary = game.get("bot_world", {})
	var alliances: Dictionary = data.get("alliances", {})
	var faction_counts: Dictionary = {}
	var clan_counts: Dictionary = {}
	var world_totals: Dictionary = {}
	var world_allies: Dictionary = {}
	for bot: Dictionary in data.get("profiles", {}).values():
		var faction_id := str(bot.get("faction_id", ""))
		var clan_id := str(bot.get("clan_id", ""))
		var world_id := str(bot.get("world_id", ""))
		var counts: Dictionary = faction_counts.get(faction_id, {"members":0, "allied":0, "worlds":{}})
		var locations: Dictionary = counts["worlds"]
		counts["members"] += 1
		counts["allied"] += int(alliances.has(bot.get("id", "")))
		if _valid_world_number(world_id):
			locations[world_id] = int(locations.get(world_id, 0)) + 1
			world_totals[world_id] = int(world_totals.get(world_id, 0)) + 1
			world_allies[world_id] = int(world_allies.get(world_id, 0)) + int(alliances.has(bot.get("id", "")))
		faction_counts[faction_id] = counts
		clan_counts[clan_id] = int(clan_counts.get(clan_id, 0)) + 1
	var factions: Array = []
	var territory_by_world: Dictionary = {}
	for source: Dictionary in data.get("factions", []):
		var id := str(source.get("id", ""))
		var counts: Dictionary = faction_counts.get(id, {"members":0, "allied":0, "worlds":{}})
		var territory: Array[String] = []
		for key: Variant in source.get("territory", []):
			if _valid_world_number(str(key)):
				territory.append(str(key))
		factions.append({"id":id, "name":_clean_label(source.get("name", id)), "territory":territory, "member_count":counts["members"], "allied_count":counts["allied"], "world_members":counts["worlds"]})
	for faction: Dictionary in factions:
		for world_id: String in faction["territory"]:
			var top_id := ""
			var top_name := ""
			var top_count := 0
			for candidate: Dictionary in factions:
				var count := int(candidate["world_members"].get(world_id, 0))
				if count > top_count or count == top_count and count > 0 and str(candidate["id"]) < top_id:
					top_id = str(candidate["id"])
					top_name = str(candidate["name"])
					top_count = count
			var total := int(world_totals.get(world_id, 0))
			var allied := int(world_allies.get(world_id, 0))
			territory_by_world[world_id] = {
				"faction_id":faction["id"], "faction_name":faction["name"],
				"local_members":int(faction["world_members"].get(world_id, 0)), "all_faction_members":int(faction["member_count"]),
				"rival_members":total - allied, "allied_members":allied, "total_members":total,
				"leading_faction_id":top_id, "leading_faction_name":top_name, "leading_count":top_count,
			}
	var clans: Array = []
	var current := str(data.get("player_clan_id", ""))
	for source: Dictionary in data.get("clans", []):
		var id := str(source.get("id", ""))
		clans.append({"id":id, "name":_clean_label(source.get("name", id)), "member_count":int(clan_counts.get(id, 0)), "joined":id == current})
	var ally_ids: Array = alliances.keys()
	ally_ids.sort()
	return {"factions":factions, "clans":clans, "player_clan_id":current, "alliances":ally_ids, "territory_by_world":territory_by_world}

static func rival_profiles(game: Dictionary, filters: Dictionary = {}) -> Array:
	var data: Dictionary = game.get("bot_world", {})
	var bots: Dictionary = data.get("profiles", {})
	var current := str(filters.get("current_world_id", _latest_world(game)))
	var selected_id := str(filters.get("bot_id", ""))
	var requested_faction := str(filters.get("faction_id", ""))
	var requested_clan := str(filters.get("clan_id", ""))
	var requested_world := str(filters.get("world_id", ""))
	var ally_only := bool(filters.get("ally_only", false))
	var recent_only := bool(filters.get("revenge_only", false))
	var level_min := maxi(1, int(filters.get("min_level", 1)))
	var level_max := maxi(level_min, int(filters.get("max_level", 1000000)))
	var detail := not selected_id.is_empty()
	var include_buildings := detail or bool(filters.get("include_buildings", false))
	var offset := clampi(int(filters.get("offset", 0)), 0, BotWorld.PROFILE_LIMIT)
	var limit := clampi(int(filters.get("limit", BotWorld.PROFILE_LIMIT)), 1, BotWorld.PROFILE_LIMIT)
	var rows: Array = []
	var keys: Array = [selected_id] if detail else bots.keys()
	keys.sort()
	var matched := 0
	for id: String in keys:
		var bot: Dictionary = bots.get(id, {})
		if bot.is_empty():
			continue
		var level := int(bot.get("level", 1))
		var faction_id := str(bot.get("faction_id", ""))
		var clan_id := str(bot.get("clan_id", ""))
		var world_id := str(bot.get("world_id", ""))
		var allied: bool = data.get("alliances", {}).has(id)
		var same_clan := not clan_id.is_empty() and clan_id == str(data.get("player_clan_id", ""))
		var recent: Dictionary = data.get("revenge", {}).get(id, {})
		if level < level_min or level > level_max or not requested_faction.is_empty() and faction_id != requested_faction or not requested_clan.is_empty() and clan_id != requested_clan or not requested_world.is_empty() and world_id != requested_world:
			continue
		if ally_only and not allied or recent_only and recent.is_empty():
			continue
		matched += 1
		if matched <= offset:
			continue
		var reason := _hostile_block(game, data, bot, current)
		var has_target := _has_attack_target(bot)
		var row := {
			"id":id, "name":_clean_label(bot.get("name", id)), "settlement":_clean_label(bot.get("settlement", "")),
			"avatar_id":_clean_label(bot.get("avatar_id", ""), 80), "personality":_clean_label(bot.get("personality", ""), 24),
			"world_id":world_id, "level":level, "progress":int(bot.get("progress", 0)), "shields":clampi(int(bot.get("shields", 0)), 0, 5),
			"clan_id":clan_id, "faction_id":faction_id, "is_ai":true, "allied":allied, "same_clan":same_clan,
			"attack_eligible":reason.is_empty() and has_target, "sabotage_eligible":reason.is_empty() and int(bot.get("shields", 0)) > 0,
			"raid_eligible":reason.is_empty(), "alliance_eligible":_can_alliance(data, bot), "blocked_reason":reason,
			"revenge_available":reason.is_empty() and has_target and str(recent.get("world_id", "")) == current,
		}
		if include_buildings:
			var buildings: Array = []
			for building: Dictionary in bot.get("buildings", []):
				buildings.append({"id":str(building.get("id", "")), "purchased_stage":clampi(int(building.get("purchased_stage", 0)), 0, 5), "damage":clampi(int(building.get("damage", 0)), 0, 2)})
			row["buildings"] = buildings
		if detail:
			row["history"] = _rival_history_view(bot)
		rows.append(row)
		if rows.size() >= limit:
			break
	return rows

static func _rival_history_view(bot: Dictionary) -> Array:
	var entries: Array = bot.get("history", [])
	var result: Array = []
	for i: int in range(entries.size() - 1, maxi(-1, entries.size() - 16), -1):
		var source: Dictionary = entries[i]
		var details: Dictionary = source.get("detail", {})
		var visible: Dictionary = {}
		for key: String in ["building_id", "world_id", "bot_id", "outcome", "offered", "received"]:
			if details.has(key):
				visible[key] = _clean_label(details[key])
		for key: String in ["stage", "gold", "materials", "charges", "offline_damage"]:
			if details.has(key):
				visible[key] = int(details[key])
		for key: String in ["shielded", "shield_absorbed"]:
			if details.has(key):
				visible[key] = bool(details[key])
		result.append({"tick":int(source.get("tick", 0)), "kind":_clean_label(source.get("kind", ""), 32), "detail":visible})
	return result

static func _has_attack_target(bot: Dictionary) -> bool:
	for building: Dictionary in bot.get("buildings", []):
		if int(building.get("purchased_stage", 0)) > 0 and int(building.get("damage", 0)) < 2:
			return true
	return false

static func _can_alliance(data: Dictionary, bot: Dictionary) -> bool:
	var allies: Dictionary = data.get("alliances", {})
	return not allies.has(bot.get("id", "")) and allies.size() < 5 and bot.get("personality", "") in ["builder", "collector", "defensive", "casual"]

static func _hostile_block(game: Dictionary, data: Dictionary, bot: Dictionary, world_id: String) -> String:
	if bot.is_empty():
		return "INVALID_TARGET"
	if _world(game, world_id).is_empty():
		return "LOCKED_CONTENT"
	if absi(BotWorld.world_number(world_id) - BotWorld.world_number(str(bot.get("world_id", "")))) > 1:
		return "OUT_OF_RANGE"
	if data.get("alliances", {}).has(bot.get("id", "")):
		return "ALLIED"
	if not str(data.get("player_clan_id", "")).is_empty() and bot.get("clan_id", "") == data["player_clan_id"]:
		return "SAME_CLAN"
	return ""

static func _valid_world_number(id: String) -> bool:
	var n := BotWorld.world_number(id)
	return n >= 1 and n <= 40
