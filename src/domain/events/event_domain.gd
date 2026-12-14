extends RefCounted
## Committed event reduction. No wall clock calls or direct persistence.
const Catalog = preload("res://src/domain/collection/content_catalog.gd")
const Collections = preload("res://src/domain/collection/collection_domain.gd")
const Contracts = preload("res://src/core/contracts.gd")

## The shared vault defaults to the rival RNG; treasure hunts must not advance it.
class TreasureRng:
	extends RefCounted
	var source: Object
	func _init(rng_source: Object) -> void:
		source = rng_source
	func range_int(low: int, high: int, _default_stream: String = "events") -> int:
		return source.range_int(low, high, "events")
const DAY := 86400
const REWARD_KEYS: Array[String] = ["gold", "gems", "materials", "xp", "craft_credit"]
const CARD_THRESHOLDS: Array[int] = [1, 2, 4, 6, 8, 10]
const COMMANDS: Array[String] = ["ClaimMission", "ClaimReward", "ClaimTournament", "StartSeason", "ClaimSeason", "StartTreasure", "DigTreasure", "ClaimTreasure"]

static func _ensure(state: Dictionary, key: String) -> Dictionary:
	if not state.has(key):
		state[key] = {}
	return state[key]

static func _cycle(tick: int, rotation: String) -> String:
	var day: int = floori(float(maxi(0, tick)) / DAY)
	match rotation:
		"daily": return "day_%d" % day
		"weekly": return "week_%d" % floori(float(day + 3) / 7)
	return "once"

static func _tick(state: Dictionary, supplied: int) -> int:
	return maxi(supplied, int(state.get("event_archive", {}).get("last_tick", 0)))

static func _season_active(tick: int, seasons: Array) -> String:
	if seasons.is_empty(): return ""
	var idx: int = posmod(floori(float(maxi(tick, 0)) / (28 * DAY)), seasons.size())
	return str(seasons[idx]["id"])

static func _reward_add(whole: Dictionary, part: Dictionary) -> bool:
	for key in REWARD_KEYS:
		var quantity: int = maxi(0, int(part.get(key, 0)))
		if quantity > 0:
			var sum: int = Contracts.add_amount(int(whole.get(key, 0)), quantity)
			if sum < 0: return false
			whole[key] = sum
	var items: Dictionary = _ensure(whole, "items")
	for id in part.get("items", {}):
		var count: int = maxi(0, int(part["items"][id]))
		if count > 0:
			var sum: int = Contracts.add_amount(int(items.get(id, 0)), count)
			if sum < 0: return false
			items[id] = sum
	if items.is_empty(): whole.erase("items")
	return true

static func _limited_reward(state: Dictionary, raw: Dictionary) -> Dictionary:
	var reward: Dictionary = raw.duplicate(true)
	var items: Dictionary = reward.get("items", {})
	var inv: Dictionary = state.get("inventory", {})
	for id in items.keys():
		var definition: Dictionary = Catalog.item(str(id))
		var remaining: int = maxi(0, int(definition.get("stack_cap", 0)) - int(inv.get(id, 0)))
		var amount: int = mini(remaining, int(items[id]))
		if amount > 0: items[id] = amount
		else: items.erase(id)
	if items.is_empty(): reward.erase("items")
	return reward

static func _fits_balances(state: Dictionary, reward: Dictionary) -> bool:
	for key in Contracts.WALLET_FIELDS:
		if reward.has(key) and Contracts.add_amount(state.get("wallet", {}).get(key, 0), reward[key]) < 0:
			return false
	return not reward.has("xp") or Contracts.add_amount(state.get("progression", {}).get("xp", 0), reward["xp"]) >= 0

static func _inbox_preview(state: Dictionary, inbox: Dictionary, ledger: Dictionary, id: String = "") -> Dictionary:
	var keys: Array = inbox.keys() if id.is_empty() else [id]
	keys.sort()
	var ids: Array[String] = []
	var total: Dictionary = {}
	var blocked: Array[String] = []
	var next_batch: int = 0
	for key in keys:
		var entry: Dictionary = inbox.get(key, {})
		if entry.is_empty() or entry.get("claimed", false) or ledger.has("inbox:" + str(key)): continue
		var candidate: Dictionary = total.duplicate(true)
		if not _reward_add(candidate, entry["reward"]) or not _fits_balances(state, candidate):
			blocked.append(str(key))
			continue
		if candidate.get("items", {}).size() > Contracts.MAX_REWARD_ENTRIES:
			next_batch += 1
			continue
		var fitted: Dictionary = _limited_reward(state, candidate)
		if fitted.get("items", {}) != candidate.get("items", {}):
			blocked.append(str(key))
			continue
		total = candidate
		ids.append(str(key))
	return {"ids": ids, "count": ids.size(), "claimable": not ids.is_empty(), "reward": total, "blocked_ids": blocked, "next_batch_count": next_batch}

static func _record_grant(archive: Dictionary, id: String, label: String, reward: Dictionary, kind: String = "reward") -> void:
	var inbox: Dictionary = _ensure(archive, "inbox")
	if not inbox.has(id):
		inbox[id] = {"id": id, "label": label, "kind": kind, "reward": reward.duplicate(true), "claimed": false}

static func _award_card(archive: Dictionary, evt: Dictionary) -> void:
	if evt.get("type", "") != "BuildingUpgraded": return
	var payload: Dictionary = evt.get("payload", {})
	var world_id: String = str(payload.get("world_id", ""))
	var definition: Dictionary = Catalog.set_definition(world_id)
	if definition.is_empty(): return
	var count_by_world: Dictionary = _ensure(archive, "world_card_steps")
	var index: int = int(count_by_world.get(world_id, 0)) + 1
	if index > CARD_THRESHOLDS[-1]: return
	count_by_world[world_id] = index
	var slot: int = CARD_THRESHOLDS.find(index)
	if slot < 0: return
	var card: String = str(definition["cards"][slot])
	var name: String = str(Catalog.item(card).get("name", card))
	_record_grant(archive, "first_card:" + card, "Collection reward: " + name, {"items": {card: 1}}, "chest")
	var progression_grants: Dictionary = {
		"world_06": {"pet_robot": 1, "hero_thief": 1},
		"world_15": {"pet_dragon": 1, "hero_warrior": 1},
		"world_25": {"hero_wizard": 1},
	}
	if slot == 0 and progression_grants.has(world_id):
		_record_grant(archive, "companion:" + world_id, "New travelling companions", {"items": progression_grants[world_id]}, "chest")

static func _world_random(archive: Dictionary, evt: Dictionary, events_data: Dictionary) -> void:
	if evt.get("type", "") not in ["BuildingUpgraded", "BuildingRepaired", "RaidCompleted"]: return
	var serial: int = int(archive.get("world_action_serial", 0)) + 1
	archive["world_action_serial"] = serial
	if serial % 8 != 0: return
	var seed: int = absi(str(evt.get("id", "world-action:%d" % serial)).hash())
	var rows: Array = events_data.get("random", [])
	var total: int = 0
	for row in rows: total += int(row["weight"])
	if total <= 0: return
	var draw: int = posmod(seed, total)
	for row in rows:
		draw -= int(row["weight"])
		if draw < 0:
			_record_grant(archive, "world_event:%d" % serial, str(row["name"]), row["reward"])
			return

static func consume(state: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var archive: Dictionary = _ensure(state, "event_archive")
	var missions: Dictionary = _ensure(state, "missions")
	var events_data: Dictionary = Catalog.events()
	var definitions: Dictionary = Catalog.missions()
	var tick: int = _tick(state, int(ctx.get("wall_utc_s", ctx.get("tick", 0))))
	archive["last_tick"] = tick
	var seasons: Array = events_data.get("seasons", [])
	var active: String = _season_active(tick, seasons)
	var seen: Dictionary = _ensure(archive, "seen_seasons")
	if not active.is_empty(): seen[active] = true
	var emitted: Array[Dictionary] = []
	for entry in payload.get("events", []):
		if not entry is Dictionary: continue
		var evt: Dictionary = entry
		var name: String = str(evt.get("type", ""))
		for def in definitions.values():
			if name != def["trigger_event"]: continue
			var cycle: String = _cycle(tick, str(def["rotation"]))
			var id: String = str(def["id"])
			var key: String = id + ":" + cycle
			var row: Dictionary = missions.get(key, {"id": id, "cycle_id": cycle, "progress": 0, "target": int(def["target"]), "claimed": false})
			if int(row["progress"]) < int(row["target"]):
				row["progress"] = int(row["progress"]) + 1
				if int(row["progress"]) == int(row["target"]):
					emitted.append({"type": "MissionCompleted", "payload": {"id": id, "cycle_id": cycle}})
			missions[key] = row
		_award_card(archive, evt)
		_world_random(archive, evt, events_data)
		_season_progress(archive, seasons, name)
		_tournament_progress(archive, events_data.get("tournament", {}), evt, tick)
	return {"ok": true, "events": emitted}

static func _season_progress(archive: Dictionary, seasons: Array, name: String) -> void:
	var attempts: Dictionary = _ensure(archive, "season_attempts")
	for id in attempts:
		var attempt: Dictionary = attempts[id]
		for season in seasons:
			if str(season["id"]) == id and season["trigger_event"] == name:
				attempt["progress"] = mini(int(season["target"]), int(attempt.get("progress", 0)) + 1)

static func _tournament_progress(archive: Dictionary, def: Dictionary, evt: Dictionary, tick: int) -> void:
	var name: String = str(evt.get("type", ""))
	var evt_payload: Dictionary = evt.get("payload", {})
	var scoring: Dictionary = def.get("scoring", {})
	var boards: Dictionary = _ensure(archive, "tournament_boards")
	var cycle: String = _cycle(tick, "weekly")
	var row: Dictionary = boards.get(cycle, {"score": 0, "opponents": {}})
	if name == "BotObjectiveBatch":
		var counts: Dictionary = evt_payload.get("counts", {})
		var opponents: Dictionary = row["opponents"]
		for bot_id in counts:
			var per_bot: Dictionary = counts[bot_id]
			var added: int = 0
			for objective_type in scoring:
				added += clampi(int(per_bot.get(objective_type, 0)), 0, 1000000) * int(scoring[objective_type])
			if added > 0:
				opponents[bot_id] = mini(1000000, int(opponents.get(bot_id, 0)) + added)
	elif name == "BotAction":
		var bot: String = str(evt_payload.get("bot_id", ""))
		var objective: String = str(evt_payload.get("objective_type", ""))
		if bot.is_empty() or not scoring.has(objective): return
		var opponents: Dictionary = row["opponents"]
		opponents[bot] = mini(1000000, int(opponents.get(bot, 0)) + int(scoring[objective]))
	elif scoring.has(name):
		row["score"] = mini(1000000, int(row["score"]) + int(scoring[name]))
	else:
		return
	boards[cycle] = row

static func execute(type: String, state: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var archive: Dictionary = _ensure(state, "event_archive")
	var ledger: Dictionary = _ensure(state, "claim_ledger")
	var tick: int = _tick(state, int(ctx.get("wall_utc_s", ctx.get("tick", 0))))
	var definitions: Dictionary = Catalog.events()
	match type:
		"ClaimMission":
			var id: String = str(payload.get("id", ""))
			var cycle: String = str(payload.get("cycle_id", ""))
			var definition: Dictionary = Catalog.missions().get(id, {})
			var key: String = id + ":" + cycle
			var progress: Dictionary = state.get("missions", {}).get(key, {})
			if definition.is_empty() or progress.is_empty() or int(progress["progress"]) < int(progress["target"]):
				return Collections.fail("LOCKED_CONTENT")
			if ledger.has("mission:" + key): return Collections.fail("DUPLICATE_CLAIM")
			var raw_reward: Dictionary = definition["reward"]
			var reward: Dictionary = _limited_reward(state, raw_reward)
			var deferred: Dictionary = {}
			for item_id in raw_reward.get("items", {}):
				# Already-owned unique unlocks are satisfied; bank only stackable overflow.
				if int(Catalog.item(str(item_id)).get("stack_cap", 0)) <= 1:
					continue
				var left := int(raw_reward["items"][item_id]) - int(reward.get("items", {}).get(item_id, 0))
				if left > 0:
					deferred[item_id] = left
			if not deferred.is_empty():
				_record_grant(archive, "mission_remainder:" + key, str(definition["name"]) + " · Remaining reward", {"items": deferred})
			ledger["mission:" + key] = true
			progress["claimed"] = true
			return Collections.ok("MissionClaimed", {"id": id, "cycle_id": cycle, "deferred_items": deferred}, reward)
		"ClaimReward":
			var inbox: Dictionary = _ensure(archive, "inbox")
			var requested: String = str(payload.get("id", ""))
			var preview: Dictionary = _inbox_preview(state, inbox, ledger, requested if not payload.get("all", false) else "")
			var claimed: Array = preview["ids"]
			if claimed.is_empty() or (requested.is_empty() and not payload.get("all", false)):
				var error: String = "LOCKED_CONTENT" if not preview["blocked_ids"].is_empty() else "DUPLICATE_CLAIM"
				return Collections.fail(error)
			for id in claimed:
				ledger["inbox:" + str(id)] = true
				inbox[id]["claimed"] = true
			return Collections.ok("InboxClaimed", {"ids": claimed}, preview["reward"])
		"ClaimTournament":
			var cycle: String = str(payload.get("cycle_id", _cycle(tick, "weekly")))
			var board: Dictionary = archive.get("tournament_boards", {}).get(cycle, {})
			var tournament: Dictionary = definitions.get("tournament", {})
			if board.is_empty() or tournament.is_empty() or int(board["score"]) < int(tournament["score_target"]):
				return Collections.fail("LOCKED_CONTENT")
			var key: String = "tournament:" + cycle
			if ledger.has(key): return Collections.fail("DUPLICATE_CLAIM")
			ledger[key] = true
			return Collections.ok("TournamentClaimed", {"cycle_id": cycle, "score": board["score"]}, _limited_reward(state, tournament["reward"]))
		"StartSeason", "ClaimSeason":
			return _season_command(type, state, archive, ledger, definitions.get("seasons", []), str(payload.get("id", "")), tick)
		"StartTreasure", "DigTreasure", "ClaimTreasure":
			return _treasure_command(type, state, archive, ledger, payload, ctx, tick)
	return Collections.fail("INVALID_COMMAND")

static func _season_command(type: String, state: Dictionary, archive: Dictionary, ledger: Dictionary, seasons: Array, id: String, tick: int) -> Dictionary:
	var definition: Dictionary = {}
	for season in seasons:
		if str(season["id"]) == id:
			definition = season
			break
	var is_active: bool = id == _season_active(tick, seasons)
	if definition.is_empty() or (not is_active and not archive.get("seen_seasons", {}).has(id)):
		return Collections.fail("LOCKED_CONTENT")
	var attempts: Dictionary = _ensure(archive, "season_attempts")
	var existing: Dictionary = attempts.get(id, {})
	var key: String = "season:" + id
	if type == "StartSeason":
		if not existing.is_empty() and int(existing.get("progress", 0)) < int(definition["target"]):
			return Collections.fail("ACTION_BUSY")
		if not existing.is_empty() and not ledger.has(key):
			return Collections.fail("ACTION_BUSY")
		attempts[id] = {"id": id, "attempt_id": int(existing.get("attempt_id", 0)) + 1, "progress": 0, "theme_world_id": definition["theme_world_id"], "limited_world_key": definition["limited_world_key"]}
		_ensure(archive, "seen_seasons")[id] = true
		return Collections.ok("SeasonStarted", attempts[id].duplicate(true))
	if existing.is_empty() or int(existing.get("progress", 0)) < int(definition["target"]):
		return Collections.fail("LOCKED_CONTENT")
	if ledger.has(key): return Collections.fail("DUPLICATE_CLAIM")
	ledger[key] = true
	return Collections.ok("SeasonClaimed", {"id": id}, _limited_reward(state, definition["reward"]))

static func _treasure_command(type: String, state: Dictionary, archive: Dictionary, ledger: Dictionary, payload: Dictionary, ctx: Dictionary, tick: int) -> Dictionary:
	var cycle: String = str(payload.get("cycle_id", _cycle(tick, "weekly")))
	var runs: Dictionary = _ensure(archive, "treasure_runs")
	var run: Dictionary = runs.get(cycle, {})
	var script: Script = load("res://src/domain/combat/vault.gd") as Script
	if script == null: return Collections.fail("INVALID_CONFIG")
	match type:
		"StartTreasure":
			if not run.is_empty(): return Collections.fail("ACTION_BUSY")
			if cycle != _cycle(tick, "weekly"): return Collections.fail("LOCKED_CONTENT")
			var rng: Variant = ctx.get("rng")
			if not rng is Object or not rng.has_method("range_int"): return Collections.fail("INVALID_CONFIG")
			var progress: Dictionary = state.get("progression", {})
			var world_id: String = str(progress.get("world_id", "world_01"))
			var w: int = world_id.trim_prefix("world_").to_int()
			var vault: Dictionary = script.call("begin", "treasure:" + cycle, clampi(w, 1, 40), TreasureRng.new(rng))
			if vault.is_empty(): return Collections.fail("INVALID_CONFIG")
			runs[cycle] = {"vault": vault, "gold": 0, "completed": false}
			return Collections.ok("TreasureStarted", {"cycle_id": cycle})
		"DigTreasure":
			if run.is_empty() or run["completed"]: return Collections.fail("LOCKED_CONTENT")
			var spot: Variant = payload.get("spot", -1)
			if not spot is int: return Collections.fail("INVALID_TARGET")
			var result: Dictionary = script.call("dig", run["vault"], int(spot))
			if not result.get("ok", false): return Collections.fail(str(result.get("error_code", "INVALID_TARGET")))
			run["vault"] = result["vault"]
			run["gold"] = int(run["gold"]) + int(result.get("gold", 0))
			run["completed"] = bool(result.get("completed", false))
			if run["completed"]:
				_record_grant(archive, "treasure:" + cycle, "Treasure hunt", {"gold": int(run["gold"])}, "chest")
			return Collections.ok("TreasureDug", {"cycle_id": cycle, "spot": spot, "gold": result.get("gold", 0), "completed": run["completed"], "reveal": result.get("reveal", [])})
		"ClaimTreasure":
			var key: String = "treasure:" + cycle
			if run.is_empty() or not run["completed"]: return Collections.fail("LOCKED_CONTENT")
			if ledger.has("inbox:" + key): return Collections.fail("DUPLICATE_CLAIM")
			ledger["inbox:" + key] = true
			var entry: Dictionary = _ensure(archive, "inbox").get(key, {})
			if not entry.is_empty(): entry["claimed"] = true
			return Collections.ok("TreasureClaimed", {"cycle_id": cycle}, {"gold": int(run["gold"])})
	return Collections.fail("INVALID_COMMAND")

static func view(state: Dictionary, supplied_tick: int) -> Dictionary:
	var archive: Dictionary = state.get("event_archive", {})
	var current_tick: int = _tick(state, supplied_tick)
	var mission_state: Dictionary = state.get("missions", {})
	var rows: Array[Dictionary] = []
	var history: Array[Dictionary] = []
	for definition in Catalog.missions().values():
		var cycle: String = _cycle(current_tick, str(definition["rotation"]))
		var key: String = str(definition["id"]) + ":" + cycle
		var row: Dictionary = definition.duplicate(true)
		row.merge(mission_state.get(key, {"cycle_id": cycle, "progress": 0, "claimed": false}), true)
		rows.append(row)
		var old: Array = mission_state.keys().filter(func(k: Variant) -> bool: return str(k).begins_with(str(definition["id"]) + ":") and str(k) != key)
		old.sort()
		for match_key in old:
			var prior: Dictionary = definition.duplicate(true)
			prior.merge(mission_state[match_key], true)
			history.append(prior)
	# The narrow mission feed caps visible rows. Surface older claimable rewards
	# before completed/unfinished history so an expired window never hides earnings.
	history.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_ready := mini(int(a.get("progress", 0)), int(a["target"])) == int(a["target"]) and not bool(a.get("claimed", false))
		var b_ready := mini(int(b.get("progress", 0)), int(b["target"])) == int(b["target"]) and not bool(b.get("claimed", false))
		if a_ready != b_ready: return a_ready
		var a_cycle := str(a.get("cycle_id", "")).get_slice("_", 1).to_int()
		var b_cycle := str(b.get("cycle_id", "")).get_slice("_", 1).to_int()
		if str(a.get("rotation", "")) == "weekly": a_cycle = 7 * a_cycle - 3
		if str(b.get("rotation", "")) == "weekly": b_cycle = 7 * b_cycle - 3
		if a_cycle != b_cycle: return a_cycle > b_cycle
		return str(a.get("id", "")) < str(b.get("id", "")))
	var definitions: Dictionary = Catalog.events()
	var seasons: Array = definitions.get("seasons", [])
	var tournament_cycle: String = _cycle(current_tick, "weekly")
	var board: Dictionary = archive.get("tournament_boards", {}).get(tournament_cycle, {"score": 0, "opponents": {}}).duplicate(true)
	var ledger: Dictionary = state.get("claim_ledger", {})
	var tournament: Dictionary = definitions.get("tournament", {})
	var target: int = int(tournament.get("score_target", 1))
	board["name"] = tournament.get("name", "Bot tournament")
	board["target"] = target
	board["claimed"] = ledger.has("tournament:" + tournament_cycle)
	board["claimable"] = not board["claimed"] and int(board["score"]) >= target
	var rankings: Array[Dictionary] = [{"id": "player", "ai": false, "score": int(board["score"])}]
	for id in board["opponents"]:
		rankings.append({"id": id, "ai": true, "score": int(board["opponents"][id])})
	rankings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]) if a["score"] == b["score"] else a["score"] > b["score"])
	board["rankings"] = rankings
	board["cycle_id"] = tournament_cycle
	var tour_history: Array[Dictionary] = []
	for cycle in archive.get("tournament_boards", {}):
		if cycle != tournament_cycle:
			var prior_board: Dictionary = archive["tournament_boards"][cycle]
			var claimed: bool = ledger.has("tournament:" + str(cycle))
			tour_history.append({"cycle_id": cycle, "name": "Tournament · " + str(cycle), "score": prior_board["score"], "target": target, "claimed": claimed, "claimable": not claimed and int(prior_board["score"]) >= target})
	var day: int = floori(float(current_tick) / DAY)
	var next_utc_midnight: int = (day + 1) * DAY
	var next_monday_utc: int = (day + 7 - posmod(day + 3, 7)) * DAY
	var active_season: String = _season_active(current_tick, seasons)
	var season_rows: Array[Dictionary] = []
	var attempt_rows: Dictionary = {}
	for def in seasons:
		var row: Dictionary = def.duplicate(true)
		var id: String = str(row["id"])
		var saved: Dictionary = archive.get("season_attempts", {}).get(id, {}).duplicate(true)
		var unlocked: bool = active_season == id or archive.get("seen_seasons", {}).has(id)
		var target_progress: int = int(row["target"])
		var claimed: bool = ledger.has("season:" + id)
		var complete: bool = not saved.is_empty() and int(saved.get("progress", 0)) >= target_progress
		row["active"] = active_season == id
		row["archive_unlocked"] = unlocked
		row["can_start"] = unlocked and (saved.is_empty() or (complete and claimed))
		row["claimed"] = claimed
		season_rows.append(row)
		if not saved.is_empty():
			saved.merge({"name": row["name"], "season_id": id, "target": target_progress, "completed": complete, "claimed": claimed, "claimable": complete and not claimed}, true)
			attempt_rows[id] = saved
	var inbox: Dictionary = archive.get("inbox", {})
	var inbox_rows: Array[Dictionary] = []
	var blocked_inbox: Array[Dictionary] = []
	var claimed_inbox: Array[Dictionary] = []
	for entry in inbox.values():
		var row: Dictionary = entry.duplicate(true)
		row["name"] = row["label"]
		row["claimed"] = row.get("claimed", false) or ledger.has("inbox:" + str(row["id"]))
		var original: Dictionary = row["reward"]
		var fitted: Dictionary = _limited_reward(state, original)
		var has_room: bool = fitted.get("items", {}) == original.get("items", {})
		var fits_wallet: bool = _fits_balances(state, original)
		row["claimable"] = not row["claimed"] and has_room and fits_wallet
		if not row["claimed"] and not row["claimable"]:
			row["blocked_reason"] = "Make room in your inventory. This reward will stay here." if not has_room else "Make room in your virtual balance. This reward will stay here."
		if row["claimable"]:
			inbox_rows.append(row)
		elif not row["claimed"]:
			blocked_inbox.append(row)
		else:
			claimed_inbox.append(row)
	# Put earned work ahead of history, including overflow waiting for room.
	inbox_rows.append_array(blocked_inbox)
	inbox_rows.append_array(claimed_inbox)
	var hunts: Array[Dictionary] = []
	for cycle in archive.get("treasure_runs", {}):
		var run: Dictionary = archive["treasure_runs"][cycle]
		var claimed: bool = ledger.has("inbox:treasure:" + str(cycle))
		hunts.append({"cycle_id": cycle, "name": "Treasure hunt · " + str(cycle), "completed": run["completed"], "claimed": claimed, "claimable": run["completed"] and not claimed, "gold": run["gold"], "dug": run["vault"].get("picked", []).duplicate(), "remaining": int(run["vault"].get("remaining", 0))})
	return {"missions": rows, "mission_history": history, "inbox": inbox_rows, "inbox_bulk": _inbox_preview(state, inbox, ledger), "seasons": season_rows, "active_season": active_season, "seen_seasons": archive.get("seen_seasons", {}).duplicate(true), "season_attempts": attempt_rows, "tournament": tournament.duplicate(true), "tournament_board": board, "tournament_history": tour_history, "weekly_cycle": tournament_cycle, "rotation_clock": "UTC", "daily_reset_utc_s": next_utc_midnight, "weekly_reset_utc_s": next_monday_utc, "treasure_hunts": hunts, "can_start_treasure": not archive.get("treasure_runs", {}).has(tournament_cycle)}

static func seasonal_world_access(state: Dictionary, supplied_tick: int = 0) -> Array[Dictionary]:
	var tick: int = _tick(state, supplied_tick)
	var seasons: Array = Catalog.events().get("seasons", [])
	var current: String = _season_active(tick, seasons)
	var seen: Dictionary = state.get("event_archive", {}).get("seen_seasons", {})
	var rows: Array[Dictionary] = []
	for season in seasons:
		var id: String = str(season["id"])
		rows.append({"id": season["limited_world_key"], "offered": current == id, "archive_unlocked": seen.has(id), "source_world_id": season["theme_world_id"], "name": season["name"], "season_id": id})
	return rows
