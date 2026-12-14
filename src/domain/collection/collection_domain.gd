extends RefCounted
## Mutates only the command bus candidate. Failure must discard that candidate.
const Catalog = preload("res://src/domain/collection/content_catalog.gd")
const EFFECT_CAPS: Dictionary = {
	"repair_discount_bp": 1000, "construction_discount_bp": 1000,
	"research_discount_bp": 1000, "materials_bonus_bp": 1000,
	"vault_clues": 2, "shield_capacity": 2,
}
const COLLECTION_COMMANDS: Array[String] = [
	"TradeCard", "RecycleCard", "CraftCard", "UpgradePet", "EquipPet", "UpgradeHero", "EquipHero",
	"BuyVirtualItem", "EquipCosmetic", "ClaimCollection",
]

static func ok(type: String, payload: Dictionary, reward: Dictionary = {}) -> Dictionary:
	return {"ok": true, "events": [{"type": type, "payload": payload}], "display_summary": payload, "reward": reward}

static func fail(error: String) -> Dictionary:
	return {"ok": false, "error_code": error}

static func _ensure(state: Dictionary, key: String) -> Dictionary:
	if not state.has(key):
		state[key] = {}
	return state[key]

static func _count(inventory: Dictionary, id: String) -> int:
	return int(inventory.get(id, 0))

static func _subtract(inventory: Dictionary, id: String, amount: int) -> void:
	var left: int = _count(inventory, id) - amount
	if left == 0:
		inventory.erase(id)
	else:
		inventory[id] = left

static func execute(type: String, state: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var inv: Dictionary = _ensure(state, "inventory")
	var wallet: Dictionary = _ensure(state, "wallet")
	var companions: Dictionary = _ensure(state, "companions")
	var collections: Dictionary = _ensure(state, "collections")
	var ledger: Dictionary = _ensure(state, "claim_ledger")
	var id: String = str(payload.get("item_id", ""))
	var item: Dictionary = Catalog.item(id)
	var item_type: String = str(item.get("type", ""))
	match type:
		"TradeCard":
			return _trade(state, inv, str(payload.get("offer_id", "")), int(ctx.get("tick", 0)))
		"RecycleCard":
			var qty: Variant = payload.get("quantity", 1)
			if item_type != "card" or not qty is int or qty < 1 or qty >= _count(inv, id):
				return fail("INVALID_TARGET")
			var credit: int = int(qty) * int(item["trade_value"])
			if int(wallet.get("craft_credit", 0)) > 1000000000000000 - credit:
				return fail("OVERFLOW")
			_subtract(inv, id, int(qty))
			wallet["craft_credit"] = int(wallet.get("craft_credit", 0)) + credit
			return ok("CardRecycled", {"item_id": id, "quantity": qty, "craft_credit": credit})
		"CraftCard":
			if item_type != "card" or not _world_accessible(state, str(item["world_id"])):
				return fail("LOCKED_CONTENT")
			if _count(inv, id) >= int(item["stack_cap"]):
				return fail("INVALID_TARGET")
			var craft_cost: int = int(item["trade_value"]) * 3
			if int(wallet.get("craft_credit", 0)) < craft_cost:
				return fail("INSUFFICIENT_RESOURCES")
			wallet["craft_credit"] = int(wallet["craft_credit"]) - craft_cost
			return ok("CardCrafted", {"item_id": id, "craft_credit_cost": craft_cost}, {"items": {id: 1}})
		"UpgradePet", "UpgradeHero":
			var expected: String = "pet" if type == "UpgradePet" else "hero"
			var quote := _companion_upgrade_quote(state, item, expected)
			if not str(quote["error_code"]).is_empty():
				return fail(quote["error_code"])
			var levels: Dictionary = _ensure(companions, "levels")
			var level: int = quote["level"]
			var cost: int = quote["cost"]
			var resource: String = quote["resource"]
			_subtract(inv, resource, cost)
			levels[id] = level + 1
			return ok("CompanionUpgraded", {"item_id": id, "level": level + 1, "resource": resource, "cost": cost})
		"EquipPet", "EquipHero":
			var expected: String = "pet" if type == "EquipPet" else "hero"
			if not id.is_empty() and (item_type != expected or _count(inv, id) == 0):
				return fail("INVALID_TARGET")
			companions["active_" + expected] = id
			return ok("CompanionEquipped", {"item_id": id, "slot": expected})
		"BuyVirtualItem":
			var offer: Dictionary = Catalog.shop().get(id, {})
			if offer.is_empty() or _count(inv, id) >= int(item.get("stack_cap", 0)):
				return fail("INVALID_TARGET")
			var currency: String = str(offer["currency"])
			var cost: int = int(offer["cost"])
			if int(wallet.get(currency, 0)) < cost:
				return fail("INSUFFICIENT_RESOURCES")
			wallet[currency] = int(wallet[currency]) - cost
			return ok("VirtualItemBought", {"item_id": id, "cost": cost, "currency": currency}, {"items": {id: 1}})
		"EquipCosmetic":
			if _count(inv, id) == 0 or not item_type in ["avatar", "decoration", "title", "machine_skin"]:
				return fail("INVALID_TARGET")
			var cosmetics: Dictionary = _ensure(collections, "equipped")
			cosmetics[item_type] = id
			return ok("CosmeticEquipped", {"item_id": id, "slot": item_type})
		"ClaimCollection":
			var set_id: String = str(payload.get("set_id", ""))
			var definition: Dictionary = Catalog.sets().get(set_id, {})
			if definition.is_empty():
				return fail("INVALID_TARGET")
			var key: String = "collection:" + set_id
			if ledger.has(key):
				return fail("DUPLICATE_CLAIM")
			for card in definition["cards"]:
				if _count(inv, str(card)) == 0:
					return fail("LOCKED_CONTENT")
			ledger[key] = true
			var reward: Dictionary = definition["reward"].duplicate(true)
			reward["items"] = {str(definition["mark"]): 1}
			return ok("CollectionClaimed", {"set_id": set_id}, reward)
	return fail("INVALID_COMMAND")

## The collection preview and execution use the same owned/level/resource checks.
static func _companion_upgrade_quote(state: Dictionary, item: Dictionary, expected: String) -> Dictionary:
	var inventory: Dictionary = state.get("inventory", {})
	var id := str(item.get("id", ""))
	if item.get("type", "") != expected or _count(inventory, id) == 0:
		return {"error_code":"INVALID_TARGET"}
	var level := clampi(int(state.get("companions", {}).get("levels", {}).get(id, 1)), 1, 5)
	if level == 5:
		return {"level":level, "error_code":"LOCKED_CONTENT"}
	var resource := "pet_xp" if expected == "pet" else "hero_shards"
	var cost := int(item["upgrade_costs"][level - 1])
	var available := _count(inventory, resource)
	return {"level":level, "cost":cost, "available":available, "resource":resource,
		"error_code":"INSUFFICIENT_RESOURCES" if available < cost else ""}

static func _world_accessible(state: Dictionary, world_id: String) -> bool:
	var world: Dictionary = state.get("worlds", {}).get(world_id, {})
	return world_id == "world_01" or bool(world.get("unlocked", false))

static func _trade(state: Dictionary, inv: Dictionary, id: String, tick: int) -> Dictionary:
	var bot_world: Dictionary = state.get("bot_world", {})
	var offer: Dictionary = bot_world.get("trade_offers", {}).get(id, {})
	var bot_id: String = str(offer.get("bot_id", ""))
	var bot: Dictionary = bot_world.get("profiles", {}).get(bot_id, {})
	var other: Dictionary = bot.get("inventory", {})
	var offered: String = str(offer.get("offered_item", ""))
	var requested: String = str(offer.get("requested_item", ""))
	var receive: int = int(offer.get("offered_quantity", 0))
	var give: int = int(offer.get("requested_quantity", 0))
	var error := _trade_error(offer, bot, inv, tick)
	if not error.is_empty():
		return fail(error)
	_subtract(inv, requested, give)
	_subtract(other, offered, receive)
	inv[offered] = _count(inv, offered) + receive
	other[requested] = _count(other, requested) + give
	offer["accepted"] = true
	return ok("CardTraded", {"offer_id": id, "bot_id": bot_id, "received": offered, "received_quantity": receive, "given": requested, "given_quantity": give})

## Keep quote availability and settlement rules identical; execution rechecks at its own tick.
static func _trade_error(offer: Dictionary, bot: Dictionary, inv: Dictionary, tick: int) -> String:
	if offer.is_empty() or offer.get("accepted", false) or (offer.has("expiry_tick") and tick >= int(offer["expiry_tick"])):
		return "INVALID_TARGET"
	var offered := str(offer.get("offered_item", ""))
	var requested := str(offer.get("requested_item", ""))
	var receive := int(offer.get("offered_quantity", 0))
	var give := int(offer.get("requested_quantity", 0))
	var offer_item := Catalog.item(offered)
	var want_item := Catalog.item(requested)
	var other: Dictionary = bot.get("inventory", {})
	if offered == requested or bot.is_empty() or offer_item.get("type", "") != "card" or want_item.get("type", "") != "card":
		return "INVALID_TARGET"
	if receive < 1 or receive > 10 or give < 1 or give > 10:
		return "INVALID_TARGET"
	if int(offer_item["trade_value"]) * receive != int(want_item["trade_value"]) * give:
		return "INVALID_TARGET"
	if _count(inv, requested) < give or _count(other, offered) < receive:
		return "INSUFFICIENT_RESOURCES"
	if _count(inv, offered) + receive > int(offer_item["stack_cap"]) or _count(other, requested) + give > int(want_item["stack_cap"]):
		return "INVALID_TARGET"
	return ""

static func effects(state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var companions: Dictionary = state.get("companions", {})
	for slot in ["active_pet", "active_hero"]:
		var id: String = str(companions.get(slot, ""))
		var item: Dictionary = Catalog.item(id)
		if item.is_empty() or _count(state.get("inventory", {}), id) < 1:
			continue
		var level: int = clampi(int(companions.get("levels", {}).get(id, 1)), 1, 5)
		var key: String = str(item.get("effect_id", ""))
		var steps: Array = item.get("effect_steps", [])
		if EFFECT_CAPS.has(key) and steps.size() == 5:
			out[key] = mini(int(EFFECT_CAPS[key]), int(out.get(key, 0)) + int(steps[level - 1]))
	return out

static func view(state: Dictionary, filter: Dictionary = {}) -> Dictionary:
	var owned: Dictionary = state.get("inventory", {})
	var search: String = str(filter.get("query", "")).strip_edges().to_lower()
	var allowed_type: String = str(filter.get("type", ""))
	var sort_key: String = str(filter.get("sort", "name"))
	var rows: Array[Dictionary] = []
	var rarity_order: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
	for row in Catalog.items().values():
		var item: Dictionary = row
		var id: String = str(item["id"])
		if not allowed_type.is_empty() and item["type"] != allowed_type:
			continue
		if not search.is_empty() and not str(item["name"]).to_lower().contains(search):
			continue
		var count: int = _count(owned, id)
		if bool(filter.get("owned_only", false)) and count < 1:
			continue
		item = item.duplicate(true)
		item["quantity"] = count
		item["duplicates"] = maxi(0, count - 1) if item["type"] == "card" else 0
		if item["type"] in ["pet", "hero"]:
			item["upgrade_quote"] = _companion_upgrade_quote(state, item, str(item["type"]))
		rows.append(item)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match sort_key:
			"rarity":
				var ar: int = rarity_order.find(str(a["rarity"]))
				var br: int = rarity_order.find(str(b["rarity"]))
				if ar != br: return ar > br
			"world":
				if a.get("world_id", "") != b.get("world_id", ""): return a.get("world_id", "") < b.get("world_id", "")
			"owned":
				if a["quantity"] != b["quantity"]: return a["quantity"] > b["quantity"]
		var an: String = str(a["name"])
		var bn: String = str(b["name"])
		return str(a["id"]) < str(b["id"]) if an == bn else an.naturalnocasecmp_to(bn) < 0)
	var set_rows: Array[Dictionary] = []
	for entry in Catalog.sets().values():
		var set_row: Dictionary = entry.duplicate(true)
		var found: int = 0
		for id in set_row["cards"]:
			found += 1 if _count(owned, str(id)) > 0 else 0
		set_row["owned"] = found
		set_row["claimed"] = state.get("claim_ledger", {}).has("collection:" + str(set_row["id"]))
		set_rows.append(set_row)
	var market: Array[Dictionary] = []
	for entry in Catalog.shop().values():
		var listing: Dictionary = entry.duplicate(true)
		var definition: Dictionary = Catalog.item(str(listing["item_id"]))
		listing["name"] = definition.get("name", listing["item_id"])
		listing["description"] = str(definition.get("type", "")).replace("_", " ").capitalize()
		listing["affordable"] = int(state.get("wallet", {}).get(str(listing["currency"]), 0)) >= int(listing["cost"]) and _count(owned, str(listing["item_id"])) == 0
		market.append(listing)
	var bot_world: Dictionary = state.get("bot_world", {})
	var trade_rows: Dictionary = {}
	var last_known_tick := int(state.get("clock_watermarks", {}).get("last_tick", 0))
	for offer_id in bot_world.get("trade_offers", {}):
		var trade: Dictionary = bot_world["trade_offers"][offer_id].duplicate(true)
		if trade.get("accepted", false): continue
		var bot: Dictionary = bot_world.get("profiles", {}).get(str(trade.get("bot_id", "")), {})
		var offered: String = str(trade.get("offered_item", ""))
		var requested: String = str(trade.get("requested_item", ""))
		var give: int = int(trade.get("requested_quantity", 0))
		var receive: int = int(trade.get("offered_quantity", 0))
		var receive_card: Dictionary = Catalog.item(offered)
		var give_card: Dictionary = Catalog.item(requested)
		trade["id"] = offer_id
		trade["name"] = "%s · AI trade" % bot.get("name", trade.get("bot_id", "Rival"))
		trade["exchange"] = "Give %d × %s · Receive %d × %s" % [give, give_card.get("name", requested), receive, receive_card.get("name", offered)]
		trade["can_accept"] = _trade_error(trade, bot, owned, last_known_tick).is_empty()
		trade_rows[offer_id] = trade
	return {"items": rows, "sets": set_rows, "market": market, "companions": state.get("companions", {}).duplicate(true), "equipped": state.get("collections", {}).get("equipped", {}).duplicate(true), "effects": effects(state), "trade_offers": trade_rows}
