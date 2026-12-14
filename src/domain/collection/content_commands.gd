extends RefCounted
const Collections = preload("res://src/domain/collection/collection_domain.gd")
const Events = preload("res://src/domain/events/event_domain.gd")

static func register_with(service: Object) -> bool:
	return register(service)

static func register(service: Object) -> bool:
	for command_type in Collections.COLLECTION_COMMANDS:
		if not service.register_handler(command_type, _run_collection.bind(command_type)):
			return false
	for command_type in Events.COMMANDS:
		if not service.register_handler(command_type, _run_event.bind(command_type)):
			return false
	return service.register_event_consumer("content", Events.consume)

static func _run_collection(state: Dictionary, payload: Dictionary, ctx: Dictionary, command_type: String) -> Dictionary:
	return Collections.execute(command_type, state, payload, ctx)

static func _run_event(state: Dictionary, payload: Dictionary, ctx: Dictionary, command_type: String) -> Dictionary:
	return Events.execute(command_type, state, payload, ctx)

static func collection_view(state: Dictionary, filter: Dictionary = {}) -> Dictionary:
	return Collections.view(state, filter)

static func mission_view(state: Dictionary, tick: int) -> Dictionary:
	return Events.view(state, tick)

static func companion_effects(state: Dictionary) -> Dictionary:
	return Collections.effects(state)

static func seasonal_world_access(state: Dictionary, supplied_tick: int = 0) -> Array[Dictionary]:
	return Events.seasonal_world_access(state, supplied_tick)

## At most one deterministic proposal; the caller owns confirmation and dispatch.
static func next_deterministic_collection_action(state: Dictionary) -> Dictionary:
	var inventory: Dictionary = state.get("inventory", {})
	var ledger: Dictionary = state.get("claim_ledger", {})
	var sets: Dictionary = preload("res://src/domain/collection/content_catalog.gd").sets()
	var ids: Array = sets.keys()
	ids.sort()
	for value in ids:
		var id: String = str(value)
		if ledger.has("collection:" + id): continue
		var complete: bool = true
		for card in sets[id]["cards"]:
			if int(inventory.get(card, 0)) <= 0:
				complete = false
				break
		if complete:
			return {"type": "ClaimCollection", "payload": {"set_id": id}}
	return {}
