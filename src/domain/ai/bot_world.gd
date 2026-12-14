extends RefCounted
## A4 deterministic offline rivals. Input is the transaction's detached candidate.

const CATALOGUE_PATH := "res://data/bots/rivals.json"
const OFFLINE_LIMIT := 86400
const HISTORY_LIMIT := 50
const PROFILE_LIMIT := 500
const MAX_STEPS := 13000
const RESOURCE_CAP := 1000000

static var _catalogue: Dictionary = {}

static func catalogue() -> Dictionary:
	if _catalogue.is_empty():
		var file := FileAccess.open(CATALOGUE_PATH, FileAccess.READ)
		if file != null:
			var decoded: Variant = JSON.parse_string(file.get_as_text())
			if decoded is Dictionary:
				# Godot JSON numbers are floats; RNG requires integer weights.
				for style: Dictionary in decoded.get("styles", {}).values():
					var weights: Array = style.get("weights", [])
					for i: int in range(weights.size()):
						weights[i] = int(weights[i])
				_catalogue = decoded
	return _catalogue

static func initialize(game: Dictionary, tick: int) -> Dictionary:
	var existing: Dictionary = game.get("bot_world", {})
	if not existing.get("profiles", {}).is_empty():
		return existing
	var data := catalogue()
	var definitions: Array = data.get("profiles", [])
	if definitions.size() != PROFILE_LIMIT:
		return {}
	var profiles: Dictionary = {}
	for definition: Dictionary in definitions:
		var bot: Dictionary = definition.duplicate(true)
		var seed := int(bot["phase_seed"])
		var start_world := 1 if seed <= 100 else 1 + posmod(seed * 7, 8)
		bot["world_id"] = world_id(start_world)
		bot["level"] = start_world
		bot["resources"] = {"gold": 28 + posmod(seed * 31, 60), "materials": 7 + seed % 8}
		bot["buildings"] = make_buildings(start_world, seed)
		bot["shields"] = seed % 3
		bot["next_tick"] = tick + 1 + posmod(seed * 47, 3600)
		bot["inventory"] = {card_id(start_world, 1 + seed % 6): 1 + seed % 3}
		bot["history"] = []
		bot["progress"] = 0
		profiles[bot["id"]] = bot
	var result := {
		"profiles": profiles,
		"factions": data.get("factions", []).duplicate(true),
		"clans": data.get("clans", []).duplicate(true),
		"trade_offers": {},
		"alliances": {},
		"player_clan_id": "",
		"shields": {"capacity": 1, "charges": 1},
		"vault": {},
		"player_history": [],
		"revenge": {},
		"chain": {},
		"boss_ready": {},
		"last_action_tick": tick,
	}
	game["bot_world"] = result
	return result

static func world_id(number: int) -> String:
	return "world_%02d" % number

static func world_number(id: String) -> int:
	return int(id.trim_prefix("world_")) if id.begins_with("world_") and id.trim_prefix("world_").is_valid_int() else 0

static func card_id(world: int, slot: int) -> String:
	return "card_%02d_%02d" % [world, slot]

static func make_buildings(world: int, seed: int) -> Array:
	var buildings: Array = []
	for i: int in range(5):
		buildings.append({"id":"b_%02d_%02d" % [world, i + 1], "purchased_stage": 1 + posmod(seed + i, 2), "damage": 0})
	return buildings

static func add_history(target: Dictionary, tick: int, kind: String, info: Dictionary) -> void:
	var history: Array = target.get("history", [])
	history.append({"tick": tick, "kind": kind, "detail": info.duplicate(true)})
	if history.size() > HISTORY_LIMIT:
		history.pop_front()
	target["history"] = history

static func advance(data: Dictionary, from_tick: int, to_tick: int, rng: Object) -> Dictionary:
	var effective_start := maxi(maxi(from_tick, to_tick - OFFLINE_LIMIT), int(data.get("last_action_tick", 0)))
	if effective_start >= to_tick:
		return {"steps":0, "aggressors":[]}
	var bots: Dictionary = data["profiles"]
	var ids: Array = bots.keys()
	ids.sort()
	var heap: Array = []
	for id: String in ids:
		var actor: Dictionary = bots[id]
		var due := int(actor["next_tick"])
		if due <= effective_start:
			due = effective_start + 1 + posmod(int(actor["phase_seed"]) * 47, 3600)
			actor["next_tick"] = due
		_push(heap, [due, id])
	var steps := 0
	var aggressors: Dictionary = {}
	var objective_counts: Dictionary = {}
	var styles: Dictionary = catalogue().get("styles", {})
	while not heap.is_empty() and int(heap[0][0]) <= to_tick and steps < MAX_STEPS:
		var entry: Array = _pop(heap)
		var tick := int(entry[0])
		var actor: Dictionary = bots[entry[1]]
		var style: Dictionary = styles[actor["personality"]]
		var kind: int = rng.weighted_index(style["weights"], "ai")
		if kind == 3 and actor["personality"] == "raider":
			aggressors[actor["id"]] = true
		var objective := _act(actor, bots, ids, kind, tick, rng)
		if objective != 0:
			var id: String = actor["id"]
			var counts: Dictionary = objective_counts.get(id, {})
			var key := "BuildingRepaired" if objective == 2 else "BuildingUpgraded"
			counts[key] = int(counts.get(key, 0)) + 1
			if objective == 3:
				counts["WorldCompleted"] = int(counts.get("WorldCompleted", 0)) + 1
			objective_counts[id] = counts
		actor["next_tick"] = tick + int(style["cadence"]) + rng.range_int(0, 900, "ai")
		_push(heap, [actor["next_tick"], actor["id"]])
		steps += 1
	data["last_action_tick"] = to_tick
	return {"steps": steps, "aggressors": aggressors.keys(), "objective_counts":objective_counts}

static func _act(actor: Dictionary, bots: Dictionary, ids: Array, kind: int, tick: int, rng: Object) -> int:
	var resources: Dictionary = actor["resources"]
	var buildings: Array = actor["buildings"]
	var world := world_number(actor["world_id"])
	if kind == 1:
		for building_offset: int in range(5):
			var index: int = posmod(int(actor["phase_seed"]) + tick + building_offset, 5)
			var b: Dictionary = buildings[index]
			if int(b["damage"]) > 0 and int(resources["gold"]) >= 3:
				resources["gold"] -= 3
				b["damage"] -= 1
				add_history(actor, tick, "repair", {"building_id": b["id"]})
				return 2
			var cost := 6 + 3 * int(b["purchased_stage"]) + world
			if int(b["purchased_stage"]) < 5 and int(resources["gold"]) >= cost and int(resources["materials"]) >= 1:
				resources["gold"] -= cost
				resources["materials"] -= 1
				b["purchased_stage"] += 1
				actor["progress"] += 1
				add_history(actor, tick, "upgrade", {"building_id":b["id"], "stage":b["purchased_stage"]})
				if world < 40 and _complete(buildings):
					actor["world_id"] = world_id(world + 1)
					actor["level"] += 1
					actor["buildings"] = make_buildings(world + 1, int(actor["phase_seed"]))
					add_history(actor, tick, "progress", {"world_id":actor["world_id"]})
					return 3
				return 1
	if kind == 2 and int(actor["shields"]) < 5 and int(resources["gold"]) >= 5:
		resources["gold"] -= 5
		actor["shields"] += 1
		add_history(actor, tick, "shield", {"charges":actor["shields"]})
		return 0
	if kind in [3, 4] and int(resources["gold"]) >= 5:
		var target: Dictionary = _nearby(bots, ids, actor, rng)
		if not target.is_empty():
			if kind == 3 and _rival_attack(actor, target, tick, rng):
				resources["gold"] -= 5
				return 0
			if kind == 4 and _swap_cards(actor, target, tick):
				resources["gold"] -= 5
				return 0
	resources["gold"] = mini(RESOURCE_CAP, int(resources["gold"]) + 9 + world)
	resources["materials"] = mini(RESOURCE_CAP, int(resources["materials"]) + 2)
	add_history(actor, tick, "gather", {"gold": 9 + world, "materials": 2})
	return 0

static func _complete(buildings: Array) -> bool:
	for b: Dictionary in buildings:
		if int(b["purchased_stage"]) < 5 or int(b["damage"]) > 0:
			return false
	return true

static func _nearby(bots: Dictionary, ids: Array, actor: Dictionary, rng: Object) -> Dictionary:
	var start: int = rng.range_int(0, ids.size() - 1, "ai")
	var world := world_number(actor["world_id"])
	for i: int in range(mini(ids.size(), 12)):
		var target: Dictionary = bots[ids[posmod(start + i, ids.size())]]
		if target["id"] != actor["id"] and absi(world - world_number(target["world_id"])) <= 1 and target["clan_id"] != actor["clan_id"]:
			return target
	return {}

static func _rival_attack(actor: Dictionary, target: Dictionary, tick: int, rng: Object) -> bool:
	var outcome := "shield"
	if int(target["shields"]) > 0:
		target["shields"] -= 1
	else:
		var buildings: Array = target["buildings"]
		var start: int = rng.range_int(0, 4, "ai")
		var applied := false
		for i: int in range(5):
			var b: Dictionary = buildings[posmod(start + i, 5)]
			if int(b["purchased_stage"]) > 0 and int(b["damage"]) < 2:
				b["damage"] += 1
				outcome = str(b["id"])
				applied = true
				break
		if not applied:
			return false
	add_history(actor, tick, "attack", {"bot_id":target["id"], "outcome":outcome})
	add_history(target, tick, "attacked", {"bot_id":actor["id"], "outcome":outcome})
	return true

static func _swap_cards(actor: Dictionary, target: Dictionary, tick: int) -> bool:
	var mine: Dictionary = actor["inventory"]
	var theirs: Dictionary = target["inventory"]
	var mine_ids: Array = mine.keys()
	var their_ids: Array = theirs.keys()
	mine_ids.sort()
	their_ids.sort()
	for a: String in mine_ids:
		if int(mine[a]) < 2:
			continue
		for b: String in their_ids:
			if a == b or int(theirs[b]) < 2 or a.right(2) != b.right(2):
				continue
			mine[a] -= 1
			theirs[b] -= 1
			mine[b] = int(mine.get(b, 0)) + 1
			theirs[a] = int(theirs.get(a, 0)) + 1
			add_history(actor, tick, "trade", {"bot_id":target["id"], "offered":a, "received":b})
			add_history(target, tick, "trade", {"bot_id":actor["id"], "offered":b, "received":a})
			return true
	return false

static func _less(a: Array, b: Array) -> bool:
	return int(a[0]) < int(b[0]) or (a[0] == b[0] and str(a[1]) < str(b[1]))

static func _push(heap: Array, entry: Array) -> void:
	heap.append(entry)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if not _less(heap[i], heap[p]):
			break
		var swap: Array = heap[p]
		heap[p] = heap[i]
		heap[i] = swap
		i = p

static func _pop(heap: Array) -> Array:
	var first: Array = heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty():
		return first
	heap[0] = tail
	var i := 0
	while (i * 2 + 1) < heap.size():
		var child := i * 2 + 1
		if child + 1 < heap.size() and _less(heap[child + 1], heap[child]):
			child += 1
		if not _less(heap[child], heap[i]):
			break
		var swap: Array = heap[child]
		heap[child] = heap[i]
		heap[i] = swap
		i = child
	return first
