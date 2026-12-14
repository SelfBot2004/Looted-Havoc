extends RefCounted
## Offline campaign reducers. Register with the core transaction store; never writes a save.
const WORLD_PATH := "res://data/worlds/campaign.json"
const BUILDING_PATH := "res://data/buildings/campaign.json"
const RESEARCH_PATH := "res://data/research/branches.json"
const CoreContracts = preload("res://src/core/contracts.gd")
# 5n² + 25n + 100 still fits signed 64-bit at this upper bracket.
const LEVEL_SEARCH_HIGH := 1_350_000_000
const LIMIT_CURRENCY := 1_000_000_000_000_000
const STAGES := 5
const DAMAGE_CAP := 2
const AUTOMATION_KEYS := ["repairs", "collection", "research", "gold_floor", "materials_floor"]
const COMMANDS := [
	"UpgradeBuilding", "RepairBuilding", "UnlockWorld", "ClaimWorldCompletion",
	"SelectResearch", "CompleteResearch", "ConfigureAutomation", "Prestige",
	"ClaimProgressMilestone", "EquipPrestigeAppearance"
]

var _defs: Dictionary = {}
var _ordered: Array = []
var _buildings: Dictionary = {}
var _nodes: Dictionary = {}
var _research_spec: Dictionary = {}
var _secrets: Dictionary = {}
var _ready := false
var _modifier_source := Callable()
var _seasonal_source := Callable()

func _init() -> void:
	_load_catalogue()

func register(store: Object) -> void:
	store.call("register_initializer", "campaign", _initialize_state)
	for command_type: String in COMMANDS:
		store.call("register_handler", command_type, _dispatch.bind(command_type))

func register_modifier_source(source: Callable) -> void:
	_modifier_source = source

func register_seasonal_source(source: Callable) -> void:
	_seasonal_source = source

func _initialize_state(state: Dictionary) -> void:
	if not _ready:
		return
	state["worlds"] = {"world_01": _new_world("world_01", true)}
	var progression: Dictionary = state.get("progression", {})
	progression["world_id"] = "world_01"
	progression["secret_world_id"] = ""
	progression["seasonal_world_id"] = ""
	progression["prestige"] = 0
	progression["prestige_appearance"] = "classic"
	progression["achievements"] = {}
	progression["milestone_claimed_through"] = 0
	progression["automation"] = default_automation()
	state["progression"] = progression
	state["research"] = {"completed": {}, "queue": []}

func _dispatch(state: Dictionary, payload: Dictionary, context: Dictionary, command_type: String) -> Dictionary:
	if not _ready:
		return _error("INVALID_CONFIG")
	match command_type:
		"UpgradeBuilding", "RepairBuilding":
			return _building_change(state, payload, context, command_type == "RepairBuilding")
		"UnlockWorld":
			return _unlock(state, payload, context)
		"ClaimWorldCompletion":
			return _claim_completion(state, payload, context)
		"SelectResearch":
			return _select_research(state, payload, context)
		"CompleteResearch":
			return _complete_research(state, payload, context)
		"ConfigureAutomation":
			return _configure_automation(state, payload, context)
		"Prestige":
			return _prestige(state, payload, context)
		"ClaimProgressMilestone":
			return _claim_milestone(state, payload, context)
		"EquipPrestigeAppearance":
			return _equip_prestige_appearance(state, payload, context)
	return _error("INVALID_COMMAND")

static func apply_damage(world: Dictionary, building_id: String, amount: int) -> Dictionary:
	if amount < 1 or amount > DAMAGE_CAP or not world.get("unlocked", false):
		return _error("INVALID_TARGET")
	var entries: Variant = world.get("buildings", [])
	if not entries is Array or entries.size() != 5:
		return _error("INVALID_TARGET")
	for i: int in range(entries.size()):
		var entry: Variant = entries[i]
		if not entry is Dictionary or entry.get("id", "") != building_id:
			continue
		var stage: int = int(entry.get("purchased_stage", 0))
		var current: int = int(entry.get("damage", 0))
		if stage < 1 or stage > STAGES or current < 0 or current >= DAMAGE_CAP:
			return _error("INVALID_TARGET")
		var candidate: Dictionary = world.duplicate(true)
		var applied: int = mini(amount, DAMAGE_CAP - current)
		candidate["buildings"][i]["damage"] = current + applied
		return {"ok": true, "world": candidate, "damage_applied": applied}
	return _error("INVALID_TARGET")

func _building_change(state: Dictionary, payload: Dictionary, context: Dictionary, repair: bool) -> Dictionary:
	var world_id: String = str(payload.get("world_id", ""))
	var building_id: String = str(payload.get("building_id", ""))
	var world: Dictionary = _saved_world(state, world_id)
	if world_id.begins_with("event_world_") and not _can_access_season(state, world_id, int(context.get("tick", 0))):
		return _error("LOCKED_CONTENT")
	if not world.get("unlocked", false):
		return _error("LOCKED_CONTENT")
	var index: int = _building_index(world, building_id)
	if index < 0 or not _buildings.has(building_id):
		return _error("INVALID_TARGET")
	var building: Dictionary = world["buildings"][index]
	var stage: int = int(building["purchased_stage"])
	var damage: int = int(building["damage"])
	var cost: Dictionary = _building_price(state, building_id, stage, damage, repair, world_id.begins_with("event_world_"))
	if cost.is_empty():
		return _error("INVALID_TARGET")
	if not _pay(state, int(cost["gold"]), int(cost["materials"])):
		return _error("INSUFFICIENT_RESOURCES")
	if repair:
		building["damage"] = 0
	else:
		building["purchased_stage"] = stage + 1
	var event_name := "BuildingRepaired" if repair else "BuildingUpgraded"
	var result: Dictionary = _success(context, event_name, {
		"world_id": world_id, "building_id": building_id, "purchased_stage": building["purchased_stage"],
		"damage": building["damage"], "previous_damage": damage, "cost": cost
	}, {"xp": 6 if repair else 12 + stage * 4})
	if not world["completed_once"] and _is_complete(world):
		world["completed_once"] = true
		var progression: Dictionary = state["progression"]
		var achievements: Dictionary = progression.get("achievements", {})
		achievements[world_id + "_complete"] = true
		progression["achievements"] = achievements
		if world_id.begins_with("event_world_"):
			result["events"].append(_event(context, "SeasonalWorldCompleted", {"world_id":world_id}, 1))
		else:
			result["events"].append(_event(context, "WorldCompleted", {"world_id": world_id, "boss_id": _defs[world_id]["boss_id"]}, 1))
	return result

func _unlock(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var id: String = str(payload.get("world_id", ""))
	if id.begins_with("event_world_"):
		var world_row: Dictionary = _season_row(state, id, int(context.get("tick", 0)))
		if not _can_access_row(world_row):
			return _error("LOCKED_CONTENT")
		var season_world: Dictionary = _saved_world(state, id)
		if season_world.is_empty():
			season_world = _new_world(world_row["source_world_id"], true)
			season_world["world_id"] = id
			state["worlds"][id] = season_world
		state["progression"]["seasonal_world_id"] = id
		state["progression"]["secret_world_id"] = ""
		return _success(context, "SeasonalWorldSelected", {"world_id":id, "season_id":world_row["season_id"]})
	if _secrets.has(id):
		var secret: Dictionary = _secrets[id]
		var progress: Dictionary = state["progression"]
		if not progress.get("achievements", {}).has(secret["achievement_id"]) or not _saved_world(state, secret["source_world_id"]).get("unlocked", false):
			return _error("LOCKED_CONTENT")
		progress["secret_world_id"] = id
		progress["seasonal_world_id"] = ""
		progress["world_id"] = secret["source_world_id"]
		return _success(context, "SecretWorldSelected", {"world_id":secret["source_world_id"], "secret_world_id":id})
	if not _defs.has(id):
		return _error("INVALID_TARGET")
	if not _can_unlock(state, id):
		return _error("LOCKED_CONTENT")
	var worlds: Dictionary = state["worlds"]
	var saved: Dictionary = _saved_world(state, id)
	var newly_unlocked: bool = not saved.get("unlocked", false)
	if newly_unlocked:
		worlds[id] = _new_world(id, true)
	state["progression"]["world_id"] = id
	state["progression"]["secret_world_id"] = ""
	state["progression"]["seasonal_world_id"] = ""
	return _success(context, "WorldSelected" if not newly_unlocked else "WorldUnlocked", {"world_id": id})

func _claim_completion(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var id: String = str(payload.get("world_id", ""))
	var world: Dictionary = _saved_world(state, id)
	var seasonal: bool = id.begins_with("event_world_")
	if not world.get("completed_once", false) or (not seasonal and not _defs.has(id)):
		return _error("LOCKED_CONTENT")
	if world.get("completion_claimed", false):
		return _error("DUPLICATE_CLAIM")
	world["completion_claimed"] = true
	if seasonal:
		return _success(context, "SeasonalWorldCompletionClaimed", {"world_id":id}, _season_reward())
	var defined: Dictionary = _defs[id]["completion_reward"]
	var reward := {"gold":int(defined["gold"]),"gems":int(defined["gems"]),
		"materials":int(defined["materials"]),"xp":int(defined["xp"])}
	return _success(context, "WorldCompletionClaimed", {"world_id": id}, reward)

func _select_research(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var node_id: String = str(payload.get("node_id", ""))
	if not _nodes.has(node_id):
		return _error("INVALID_TARGET")
	var research: Dictionary = _research_state(state)
	if research["completed"].has(node_id):
		return _error("DUPLICATE_CLAIM")
	var queue: Array = research["queue"]
	if payload.get("cancel", false) == true:
		queue.erase(node_id)
		return _success(context, "ResearchPriorityCancelled", {"node_id":node_id})
	queue.erase(node_id)
	queue.push_front(node_id)
	return _success(context, "ResearchPrioritized", {"node_id": node_id})

func _complete_research(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var node_id: String = str(payload.get("node_id", ""))
	if not _nodes.has(node_id):
		return _error("INVALID_TARGET")
	var research: Dictionary = _research_state(state)
	if research["completed"].has(node_id):
		return _error("DUPLICATE_CLAIM")
	var def: Dictionary = _nodes[node_id]
	if not _research_unlocked(state, def, research["completed"]):
		return _error("LOCKED_CONTENT")
	if not _pay(state, _research_gold(state, def), int(def["materials"])):
		return _error("INSUFFICIENT_RESOURCES")
	research["completed"][node_id] = true
	research["queue"].erase(node_id)
	return _success(context, "ResearchCompleted", {"node_id": node_id, "effect": def["effect"], "strength": def["strength"]}, {"xp": 20})

func _configure_automation(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var next: Dictionary = default_automation()
	next.merge(state["progression"].get("automation", {}), true)
	for key: String in payload:
		if not AUTOMATION_KEYS.has(key):
			return _error("INVALID_COMMAND")
		var value: Variant = payload[key]
		if key.ends_with("_floor"):
			if not _is_whole(value) or value < 0 or value > LIMIT_CURRENCY:
				return _error("INVALID_COMMAND")
			next[key] = int(value)
		else:
			if not value is bool:
				return _error("INVALID_COMMAND")
			next[key] = value
	state["progression"]["automation"] = next
	return _success(context, "AutomationConfigured", next.duplicate(true))

func _prestige(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	if payload.get("confirmed", false) != true:
		return _error("INVALID_COMMAND")
	var final_world: Dictionary = _saved_world(state, "world_40")
	if not final_world.get("completed_once", false) or not final_world.get("boss_state", {}).get("cleared", false):
		return _error("LOCKED_CONTENT")
	var progression: Dictionary = state["progression"]
	var count: int = int(progression.get("prestige", 0))
	if count >= LIMIT_CURRENCY:
		return _error("OVERFLOW")
	var prestige_points: int = int(state["wallet"].get("prestige_points", 0))
	if prestige_points >= LIMIT_CURRENCY:
		return _error("OVERFLOW")
	progression["prestige"] = count + 1
	progression["world_id"] = "world_01"
	progression["secret_world_id"] = ""
	progression["seasonal_world_id"] = ""
	# Permanent collection, companions, cosmetics, titles, trophies, XP, stats,
	# research, gems and achievements are intentionally not reset.
	var retained: Dictionary = {"world_01": _new_world("world_01", true)}
	for id: String in state["worlds"]:
		if id.begins_with("event_world_"):
			retained[id] = state["worlds"][id]
	state["worlds"] = retained
	state["wallet"]["gold"] = 10_000
	state["wallet"]["materials"] = 50
	state["wallet"]["prestige_points"] = prestige_points + 1
	state["action_queue"] = []
	# A prepared boss phase is temporary campaign state, just like its discarded attack tokens.
	# Keep everything else in the local rivals simulation.
	var rivals: Variant = state.get("bot_world")
	if rivals is Dictionary and rivals.get("boss_ready") is Dictionary:
		rivals["boss_ready"].clear()
	return _success(context, "PrestigeCompleted", {"prestige": count + 1, "world_id":"world_01", "appearances":_prestige_appearances(count + 1)})

static func _prestige_appearances(rank: int) -> Array[String]:
	var options: Array[String] = ["classic"]
	if rank >= 1:
		options.append("bronze_founder")
	if rank >= 3:
		options.append("silver_builder")
	if rank >= 5:
		options.append("gold_pathfinder")
	return options

func _equip_prestige_appearance(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var id: String = str(payload.get("appearance_id", ""))
	var progression: Dictionary = state["progression"]
	if not _prestige_appearances(int(progression.get("prestige", 0))).has(id):
		return _error("LOCKED_CONTENT")
	progression["prestige_appearance"] = id
	return _success(context, "PrestigeAppearanceEquipped", {"appearance_id":id})

func _claim_milestone(state: Dictionary, payload: Dictionary, context: Dictionary) -> Dictionary:
	var raw: Variant = payload.get("level", 0)
	if not _is_whole(raw) or raw < 5 or raw > LEVEL_SEARCH_HIGH + 1 or int(raw) % 5 != 0:
		return _error("INVALID_TARGET")
	var milestone: int = int(raw)
	var current: int = level_for_xp(int(state["progression"].get("xp", 0)))
	var claimed: int = int(state["progression"].get("milestone_claimed_through", 0))
	if milestone > current or milestone != claimed + 5:
		return _error("DUPLICATE_CLAIM" if claimed >= milestone else "LOCKED_CONTENT")
	state["progression"]["milestone_claimed_through"] = milestone
	@warning_ignore("integer_division")
	var gems: int = mini(20, 1 + milestone / 20)
	@warning_ignore("integer_division")
	var materials: int = mini(250, 5 + milestone / 2)
	return _success(context, "ProgressMilestoneClaimed", {"level": milestone}, {
		"gold": mini(1_000_000, 200 * milestone), "gems":gems,
		"materials":materials
	})

static func level_for_xp(xp: int) -> int:
	# Level 1 starts at zero. The next-level threshold is 100 + 25n + 5n².
	var bounded: int = clampi(xp, 0, CoreContracts.MAX_VALUE)
	var low := 0
	var high := LEVEL_SEARCH_HIGH
	while low < high:
		@warning_ignore("integer_division")
		var n: int = (low + high + 1) / 2
		if 100 + 25 * n + 5 * n * n <= bounded:
			low = n
		else:
			high = n - 1
	return low + 1

static func default_automation() -> Dictionary:
	return {"repairs":false, "collection":false, "research":false, "gold_floor": 0, "materials_floor": 0}

func next_automation_command(state: Dictionary, collection_action: Dictionary = {}) -> Dictionary:
	## Suggest one legal action to the coordinator; re-evaluate after commit.
	## Deterministic collection action is supplied by its owning service.
	var progression: Dictionary = state.get("progression", {})
	var config: Dictionary = progression.get("automation", default_automation())
	var wallet: Dictionary = state.get("wallet", {})
	var gold: int = int(wallet.get("gold", 0)) - int(config.get("gold_floor", 0))
	var material: int = int(wallet.get("materials", 0)) - int(config.get("materials_floor", 0))
	if config.get("repairs", false):
		var id: String = str(progression.get("world_id", "world_01"))
		var active_season: String = str(progression.get("seasonal_world_id", ""))
		if _can_access_season(state, active_season, 0):
			id = active_season
		var world: Dictionary = _saved_world(state, id)
		for b: Dictionary in world.get("buildings", []):
			var price: Dictionary = _building_price(state, b["id"], int(b["purchased_stage"]), int(b["damage"]), true, id.begins_with("event_world_"))
			if not price.is_empty() and gold >= price["gold"] and material >= price["materials"]:
				return {"type":"RepairBuilding", "payload":{"world_id": id, "building_id": b["id"]}}
	if config.get("research", false):
		var research: Dictionary = state.get("research", {})
		for id: String in research.get("queue", []):
			var def: Dictionary = _nodes.get(id, {})
			if not def.is_empty() and _research_unlocked(state, def, research.get("completed", {})) and gold >= _research_gold(state, def) and material >= int(def["materials"]):
				return {"type":"CompleteResearch", "payload":{"node_id": id}}
	if config.get("collection", false) and collection_action.get("type", "") == "ClaimCollection":
		return collection_action.duplicate(true)
	return {}

func world_view(snapshot: Dictionary, world_id: String) -> Dictionary:
	var progression: Dictionary = snapshot.get("progression", {})
	if progression.get("world_id", "") == world_id:
		var active_season: String = str(progression.get("seasonal_world_id", ""))
		if _can_access_season(snapshot, active_season, 0):
			world_id = active_season
	if world_id.begins_with("event_world_"):
		return _seasonal_view(snapshot, world_id)
	var secret: Dictionary = _secrets.get(world_id, {})
	var base_id: String = str(secret.get("source_world_id", world_id))
	if secret.is_empty() and snapshot.get("progression", {}).get("world_id", "") == base_id:
		secret = _secrets.get(snapshot.get("progression", {}).get("secret_world_id", ""), {})
	if not secret.is_empty() and not snapshot.get("progression", {}).get("achievements", {}).has(secret["achievement_id"]):
		return {}
	world_id = base_id
	var def: Dictionary = _defs.get(world_id, {})
	if def.is_empty():
		return {}
	var world: Dictionary = _saved_world(snapshot, world_id)
	var unlocked: bool = world.get("unlocked", false)
	if world.is_empty():
		world = _new_world(world_id, false)
	var display: Array = []
	for entry: Dictionary in world["buildings"]:
		var id: String = entry["id"]
		var stage: int = int(entry["purchased_stage"])
		var damage: int = int(entry["damage"])
		var building: Dictionary = _buildings[id]
		var next: Dictionary = _building_price(snapshot, id, stage, damage, false)
		var repair: Dictionary = _building_price(snapshot, id, stage, damage, true)
		display.append({
			"id":id, "name":building["name"], "purchased_stage":stage, "damage":damage,
			"next_gold":next.get("gold", 0), "next_materials":next.get("materials", 0),
			"repair_gold":repair.get("gold", 0),
			"placeholder_key":building["placeholder_keys"][stage-1] if stage > 0 else "placeholder/empty_plot"
		})
	return {
		"world_id":world_id, "name":secret.get("name",def["name"]), "secret_world_id":secret.get("id",""), "unlocked":unlocked, "can_unlock":_can_unlock(snapshot, world_id),
		"completed_once":world["completed_once"], "completion_claimed":world["completion_claimed"],
		"unlock_reason":_unlock_reason(snapshot, world_id),
		"buildings":display, "boss_id":def["boss_id"], "boss_state":world["boss_state"].duplicate(true),
		"completion_reward":def["completion_reward"].duplicate(true),
		"enemy_id":def["enemy_id"], "enemy_label":def["enemy_label"],
		"prestige_appearance":snapshot.get("progression", {}).get("prestige_appearance","classic"),
		"themed_symbol_ids":def["themed_symbol_ids"].duplicate(),
		"themed_symbol_labels":def.get("themed_symbol_labels", []).duplicate(),
		"placeholder_key":def["placeholder_key"] if secret.is_empty() else "placeholder/%s/background" % secret["id"]
	}

func progression_view(snapshot: Dictionary) -> Dictionary:
	var progression: Dictionary = snapshot.get("progression", {})
	var xp: int = int(progression.get("xp", 0))
	var level: int = level_for_xp(xp)
	var claimed: int = int(progression.get("milestone_claimed_through", 0))
	var map: Array = []
	var secret_worlds: Array = []
	var achievements: Dictionary = progression.get("achievements", {})
	for def: Dictionary in _ordered:
		var id: String = def["id"]
		var saved: Dictionary = _saved_world(snapshot, id)
		map.append({
			"id": id, "name":def["name"], "chapter":def["chapter"], "boss_id":def["boss_id"],
			"unlocked":saved.get("unlocked", false), "completed":saved.get("completed_once", false),
			"can_unlock":_can_unlock(snapshot, id), "unlock_reason":_unlock_reason(snapshot, id), "boss_cleared":saved.get("boss_state", {}).get("cleared", false)
		})
		var secret: Variant = def["optional_secret_rule"]
		if secret is Dictionary:
			var variant: Dictionary = secret.duplicate(true)
			variant["source_world_id"] = id
			var earned: bool = achievements.has(secret["achievement_id"])
			variant["earned"] = earned
			variant["unlocked"] = earned and saved.get("unlocked", false)
			variant["unlock_reason"] = "" if variant["unlocked"] else ("Reopen %s this prestige." % def["name"] if earned else "Finish %s first." % def["name"])
			secret_worlds.append(variant)
	var seasonal_worlds: Array = _season_views(snapshot)
	var research: Dictionary = snapshot.get("research", {})
	var completed: Dictionary = research.get("completed", {})
	var final_world: Dictionary = _saved_world(snapshot, "world_40")
	var skill_defs: Array = _research_spec.get("skills", [])
	var skills: Array = []
	for skill: Dictionary in skill_defs:
		var view: Dictionary = skill.duplicate()
		view["unlocked"] = level >= int(skill["level"])
		skills.append(view)
	return {
		"map":map, "world_id":progression.get("world_id", "world_01"), "xp":xp, "level":level,
		"seasonal_world_id":progression.get("seasonal_world_id", ""), "seasonal_worlds":seasonal_worlds,
		"research":{"branches":_research_branches_view(snapshot, completed), "completed":completed.duplicate(), "queue":research.get("queue", []).duplicate()},
		"automation":progression.get("automation", default_automation()).duplicate(), "skills":skills,
		"milestone_chests":{"claimed_through":claimed, "next_level":claimed+5, "available":level>=claimed+5},
		"prestige":{"count":int(progression.get("prestige", 0)), "available":final_world.get("completed_once", false) and final_world.get("boss_state", {}).get("cleared", false),
			"appearances":_prestige_appearances(int(progression.get("prestige", 0))),
			"active_appearance":progression.get("prestige_appearance", "classic"),
			"preview":_prestige_preview(snapshot),
			"retains":["gems","xp","research","collections","pets","heroes","cosmetics","trophies","titles","stats","achievements"],
			"resets":["gold","materials","worlds","action_queue","boss preparation"]},
		"secret_worlds":secret_worlds, "modifiers":modifiers(snapshot)
	}

func _season_views(state: Dictionary) -> Array:
	var result: Array = []
	for row: Dictionary in _season_rows(state, 0):
		var copy: Dictionary = row.duplicate(true)
		var saved: Dictionary = _saved_world(state, row["id"])
		copy["can_visit"] = _can_access_row(row)
		copy["visited"] = not saved.is_empty()
		copy["completed_once"] = saved.get("completed_once", false)
		result.append(copy)
	return result

func _season_rows(state: Dictionary, tick: int) -> Array:
	if not _seasonal_source.is_valid():
		return []
	var input: Variant = _seasonal_source.call(state, tick)
	if not input is Array:
		return []
	var rows: Array = []
	for row: Variant in input:
		if row is Dictionary and str(row.get("id","")).begins_with("event_world_") and _defs.has(row.get("source_world_id", "")):
			rows.append(row)
	return rows

func _season_row(state: Dictionary, id: String, tick: int) -> Dictionary:
	if not id.begins_with("event_world_"):
		return {}
	for row: Dictionary in _season_rows(state, tick):
		if row["id"] == id:
			return row
	return {}

func _can_access_season(state: Dictionary, id: String, tick: int) -> bool:
	return _can_access_row(_season_row(state, id, tick))

static func _can_access_row(row: Dictionary) -> bool:
	return row.get("offered",false) == true or row.get("archive_unlocked",false) == true

static func _season_reward() -> Dictionary:
	return {"gold":1200,"gems":2,"materials":8,"xp":50}

func _seasonal_view(state: Dictionary, id: String) -> Dictionary:
	var row: Dictionary = _season_row(state, id, 0)
	if row.is_empty():
		return {}
	var saved: Dictionary = _saved_world(state, id)
	var has_access: bool = _can_access_row(row)
	var base_id: String = row["source_world_id"]
	if saved.is_empty():
		saved = _new_world(base_id, false)
	var display: Array = []
	for entry: Dictionary in saved["buildings"]:
		var building_id: String = entry["id"]
		var stage: int = int(entry["purchased_stage"])
		var damage: int = int(entry["damage"])
		var quote: Dictionary = _building_price(state, building_id, stage, damage, false, true)
		var repair: Dictionary = _building_price(state, building_id, stage, damage, true, true)
		display.append({
			"id":building_id, "name":_buildings[building_id]["name"], "purchased_stage":stage, "damage":damage,
			"next_gold":quote.get("gold",0), "next_materials":quote.get("materials",0), "repair_gold":repair.get("gold",0),
			"placeholder_key":"placeholder/%s/%s/stage_%d" % [id, building_id, stage]
		})
	return {
		"world_id":id, "name":row["name"], "season_id":row["season_id"], "source_world_id":base_id,
		"offered":row["offered"], "archive_unlocked":row["archive_unlocked"], "unlocked":has_access and saved["unlocked"], "can_unlock":has_access,
		"completed_once":saved["completed_once"], "completion_claimed":saved["completion_claimed"],
		"buildings":display, "boss_id":null, "boss_state":{}, "completion_reward":_season_reward(),
		"placeholder_key":"placeholder/%s/background" % id,
		"themed_symbol_ids":_defs[base_id]["themed_symbol_ids"].duplicate(),
		"themed_symbol_labels":_defs[base_id].get("themed_symbol_labels", []).duplicate(),
		"enemy_id":_defs[base_id]["enemy_id"], "enemy_label":_defs[base_id]["enemy_label"]
	}

func modifiers(state: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	var level: int = level_for_xp(int(state.get("progression", {}).get("xp", 0)))
	for skill: Dictionary in _research_spec.get("skills", []):
		if level >= int(skill["level"]):
			var k: String = skill["effect"]
			values[k] = int(values.get(k, 0)) + int(skill["strength"])
	for id: String in state.get("research", {}).get("completed", {}):
		if _nodes.has(id):
			var def: Dictionary = _nodes[id]
			var k: String = def["effect"]
			values[k] = int(values.get(k, 0)) + int(def["strength"])
	var prestige: int = clampi(int(state.get("progression", {}).get("prestige", 0)), 0, 10)
	values["repair_discount_bp"] = int(values.get("repair_discount_bp", 0)) + 150 * prestige
	values["construction_discount_bp"] = int(values.get("construction_discount_bp", 0)) + 100 * prestige
	if _modifier_source.is_valid():
		var external: Variant = _modifier_source.call(state)
		if external is Dictionary:
			for k: String in ["repair_discount_bp","construction_discount_bp","research_discount_bp"]:
				values[k] = int(values.get(k, 0)) + clampi(int(external.get(k, 0)), 0, 3_000)
	var caps: Dictionary = _research_spec.get("caps", {}).duplicate()
	caps["research_discount_bp"] = 2_000
	for k: String in values:
		values[k] = clampi(int(values[k]), 0, int(caps.get(k, 0)))
	return values

func _research_branches_view(state: Dictionary, completed: Dictionary) -> Array:
	var branches: Array = _research_spec.get("branches", []).duplicate(true)
	for branch: Dictionary in branches:
		for node: Dictionary in branch["nodes"]:
			node["completed"] = completed.has(node["id"])
			node["unlocked"] = _research_unlocked(state, node, completed)
			node["gold"] = _research_gold(state, node)
	return branches

func _research_gold(state: Dictionary, def: Dictionary) -> int:
	var bp: int = int(modifiers(state).get("research_discount_bp", 0))
	@warning_ignore("integer_division")
	return maxi(1, int(def["gold"]) * (10_000 - bp) / 10_000)

func _new_world(world_id: String, unlocked: bool) -> Dictionary:
	var buildings: Array = []
	var def: Dictionary = _defs[world_id]
	for id: String in def["building_ids"]:
		buildings.append({"id": id, "purchased_stage":0, "damage":0})
	return {
		"world_id":world_id, "unlocked":unlocked, "completed_once":false,
		"buildings":buildings, "boss_state":{"cleared":false,"phase":0},
		"decorations":[], "completion_claimed":false
	}

static func _saved_world(state: Dictionary, id: String) -> Dictionary:
	var worlds: Variant = state.get("worlds", {})
	if not worlds is Dictionary:
		return {}
	var world: Variant = worlds.get(id, {})
	return world if world is Dictionary else {}

static func _building_index(world: Dictionary, id: String) -> int:
	var buildings: Array = world.get("buildings", [])
	for i: int in range(buildings.size()):
		if buildings[i].get("id", "") == id:
			return i
	return -1

static func _is_complete(world: Dictionary) -> bool:
	var buildings: Array = world.get("buildings", [])
	if buildings.size() != 5:
		return false
	for b: Dictionary in buildings:
		if int(b.get("purchased_stage", 0)) != STAGES or int(b.get("damage", 0)) != 0:
			return false
	return true

func _can_unlock(state: Dictionary, id: String) -> bool:
	var def: Dictionary = _defs.get(id, {})
	if def.is_empty():
		return false
	if _saved_world(state, id).get("unlocked", false) or id == "world_01":
		return true
	var prerequisite: Dictionary = def["prerequisite"]
	var prior: Dictionary = _saved_world(state, prerequisite["world_id"])
	return prior.get("completed_once", false) and (
		not prerequisite["requires_boss_clear"] or prior.get("boss_state", {}).get("cleared", false)
	)

func _unlock_reason(state: Dictionary, id: String) -> String:
	if _can_unlock(state, id):
		return ""
	var definition: Dictionary = _defs.get(id, {})
	var req: Variant = definition.get("prerequisite")
	if not req is Dictionary:
		return "Unavailable."
	var prior: Dictionary = _saved_world(state, req["world_id"])
	var prior_definition: Dictionary = _defs[req["world_id"]]
	if not prior.get("completed_once", false):
		return "Finish %s first." % prior_definition["name"]
	if req.get("requires_boss_clear", false):
		return "Defeat %s first." % prior_definition["boss_name"]
	return "Unavailable."

static func _prestige_preview(state: Dictionary) -> Dictionary:
	var wallet: Dictionary = state.get("wallet", {})
	var campaign_worlds := 0
	var seasonal_worlds := 0
	for id: String in state.get("worlds", {}):
		if id.begins_with("event_world_"):
			seasonal_worlds += 1
		else:
			campaign_worlds += 1
	return {
		"gold_before":int(wallet.get("gold",0)), "gold_after":10_000,
		"materials_before":int(wallet.get("materials",0)), "materials_after":50,
		"gems_retained":int(wallet.get("gems",0)), "action_tokens_reset":state.get("action_queue",[]).size(),
		"campaign_worlds_before":campaign_worlds, "campaign_worlds_after":1,
		"seasonal_worlds_retained":seasonal_worlds
	}

func _building_price(state: Dictionary, id: String, stage: int, damage: int, repair: bool, seasonal: bool = false) -> Dictionary:
	var def: Dictionary = _buildings.get(id, {})
	if def.is_empty() or stage < 0 or stage > STAGES:
		return {}
	var effects: Dictionary = modifiers(state)
	var costs: Array = [250, 500, 750, 1000, 1500] if seasonal else def["stage_costs"]
	if repair:
		if stage == 0 or damage < 1 or damage > DAMAGE_CAP:
			return {}
		# Restart from base stage price, charge <= 10% even at two damage units.
		var formula: Dictionary = def["repair_formula"]
		var base: int = int(costs[stage - 1])
		@warning_ignore("integer_division")
		var base_repair: int = base * int(formula["numerator"]) * damage / (int(formula["denominator"]) * DAMAGE_CAP)
		@warning_ignore("integer_division")
		var final_cost: int = base_repair * (10_000 - int(effects.get("repair_discount_bp", 0))) / 10_000
		return {"gold":maxi(0, final_cost), "materials":0}
	if stage >= STAGES or damage != 0:
		return {}
	@warning_ignore("integer_division")
	var price: int = int(costs[stage]) * (10_000 - int(effects.get("construction_discount_bp", 0))) / 10_000
	var materials: Array = [1,2,3,4,6] if seasonal else def["stage_materials"]
	return {"gold":maxi(1, price), "materials":int(materials[stage])}

static func _pay(state: Dictionary, gold: int, materials: int) -> bool:
	var wallet: Dictionary = state.get("wallet", {})
	var gold_balance: int = int(wallet.get("gold", 0))
	var materials_balance: int = int(wallet.get("materials", 0))
	if gold < 0 or materials < 0 or gold_balance < gold or materials_balance < materials:
		return false
	wallet["gold"] = gold_balance - gold
	wallet["materials"] = materials_balance - materials
	return true

static func _research_state(state: Dictionary) -> Dictionary:
	var research: Dictionary = state.get("research", {})
	if not research.has("completed"):
		research["completed"] = {}
	if not research.has("queue"):
		research["queue"] = []
	state["research"] = research
	return research

static func _research_unlocked(state: Dictionary, def: Dictionary, completed: Dictionary) -> bool:
	var req: Variant = def["prerequisite"]
	if req != null and not completed.has(req):
		return false
	var world_id: String = "world_%02d" % int(def["minimum_world"])
	return _saved_world(state, world_id).get("unlocked", false)

static func _is_whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and floor(value) == value)

static func _error(code: String) -> Dictionary:
	return {"ok":false, "error_code":code}

static func _event(context: Dictionary, name: String, info: Dictionary, index: int = 0) -> Dictionary:
	return {
		"id":"%s:%s:%d" % [str(context.get("command_id", "")), name, index],
		"type":name, "tick":int(context.get("tick", 0)), "payload":info
	}

static func _success(context: Dictionary, name: String, info: Dictionary, reward: Dictionary = {}) -> Dictionary:
	return {"ok":true, "events":[_event(context, name, info)], "display_summary":info, "reward":reward}

static func _load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not result is Dictionary or result.get("version", 0) != 1:
		return {}
	return result

func _load_catalogue() -> void:
	var world_data: Variant = _load(WORLD_PATH).get("worlds", [])
	var building_data: Variant = _load(BUILDING_PATH).get("buildings", [])
	_research_spec = _load(RESEARCH_PATH)
	var branches: Variant = _research_spec.get("branches", [])
	if not world_data is Array or world_data.size() != 40:
		return
	if not building_data is Array or building_data.size() != 200:
		return
	if not branches is Array or branches.size() != 3:
		return
	for def: Variant in building_data:
		if not def is Dictionary:
			return
		var id: String = str(def.get("id", ""))
		if id.is_empty() or _buildings.has(id):
			return
		for table: String in ["stage_costs","stage_materials","placeholder_keys"]:
			var vals: Variant = def.get(table, [])
			if not vals is Array or vals.size() != 5:
				return
			for value: Variant in vals:
				if table == "placeholder_keys":
					if not value is String or value.is_empty():
						return
				elif not _is_whole(value) or value <= 0 or value > LIMIT_CURRENCY / 10_000:
					return
		_buildings[id] = def
	for i: int in range(world_data.size()):
		var def: Variant = world_data[i]
		if not def is Dictionary:
			return
		var id: String = "world_%02d" % (i+1)
		if def.get("id", "") != id:
			return
		var ids: Variant = def.get("building_ids", [])
		if not ids is Array or ids.size() != 5:
			return
		var seen: Dictionary = {}
		for building_id: String in ids:
			if seen.has(building_id) or not _buildings.has(building_id) or _buildings[building_id]["world_id"] != id:
				return
			seen[building_id] = true
		if i > 0:
			var prerequisite: Variant = def.get("prerequisite")
			if not prerequisite is Dictionary or prerequisite.get("world_id", "") != "world_%02d" % i:
				return
		var secret: Variant = def.get("optional_secret_rule")
		if secret is Dictionary:
			var entry: Dictionary = secret.duplicate(true)
			entry["source_world_id"] = id
			_secrets[secret["id"]] = entry
		_defs[id] = def
		_ordered.append(def)
	for branch: Dictionary in branches:
		var nodes: Array = branch.get("nodes", [])
		if nodes.size() != 5:
			return
		for node: Dictionary in nodes:
			var id: String = str(node.get("id", ""))
			if id.is_empty() or _nodes.has(id):
				return
			var requirement: Variant = node.get("prerequisite")
			if requirement != null and not _nodes.has(requirement):
				return
			_nodes[id] = node
	_ready = true
