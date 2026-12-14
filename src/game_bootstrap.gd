extends RefCounted
## Compose offline domains once before GameStore boots. UI keeps the returned
## references for read models, and submits all changes through the same store.

const WorldProgression = preload("res://src/domain/world/world_progression.gd")
const Slots = preload("res://src/domain/economy/slot_commands.gd")
const Rivals = preload("res://src/domain/combat/rival_combat.gd")
const Content = preload("res://src/domain/collection/content_commands.gd")
const MODULES_KEY := &"looted_domain_modules"

static func register_all(store: Node) -> Dictionary:
	if store.has_meta(MODULES_KEY):
		var installed: Dictionary = store.get_meta(MODULES_KEY)
		return installed.duplicate()
	var world = WorldProgression.new()
	world.register_modifier_source(_companion_effects)
	world.register_seasonal_source(_seasonal_worlds)
	world.register(store)
	Slots.register(store)
	Rivals.register_modifier_source(_companion_effects)
	Rivals.register_with(store)
	Content.register(store)
	var modules: Dictionary = {
		"world": world,
		"slots": Slots,
		"rivals": Rivals,
		"content": Content,
	}
	store.set_meta(MODULES_KEY, modules)
	return modules.duplicate()


static func _companion_effects(state: Dictionary) -> Dictionary:
	return Content.companion_effects(state)


static func _seasonal_worlds(state: Dictionary, tick: int) -> Array[Dictionary]:
	return Content.seasonal_world_access(state, tick)
