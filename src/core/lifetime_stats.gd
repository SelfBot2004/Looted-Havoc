extends RefCounted
## Bounded lifetime counters. Reads and writes only normalized committed events.
## Saturating analytics must never veto an otherwise valid transaction.
const Contracts = preload("res://src/core/contracts.gd")
const VERSION: int = 1
const COUNTERS: Array[String] = [
	"paid_spins", "bonus_turns", "gold_staked", "spin_gold_gross", "spin_gold_net",
	"jackpots_claimed", "jackpot_gold", "buildings_upgraded", "buildings_repaired",
	"attacks", "sabotages", "raids_completed", "raid_gold", "worlds_completed",
	"seasonal_worlds_completed", "boss_clears", "prestiges", "offline_gold",
	"offline_materials", "missions_completed", "cards_traded",
]

static func normalize(raw: Variant) -> Dictionary:
	var source: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var counters: Dictionary = {"version":VERSION, "ledger_capped":source.get("ledger_capped") == true}
	for key: String in COUNTERS:
		var amount: Variant = source.get(key, 0)
		var floor_value: int = -Contracts.MAX_VALUE if key == "spin_gold_net" else 0
		counters[key] = clampi(amount, floor_value, Contracts.MAX_VALUE) if typeof(amount) == TYPE_INT else 0
	return counters

static func _increment(counters: Dictionary, key: String, amount: Variant) -> void:
	if typeof(amount) != TYPE_INT:
		return
	var floor_value: int = -Contracts.MAX_VALUE if key == "spin_gold_net" else 0
	if amount < floor_value or amount > Contracts.MAX_VALUE:
		return
	var old: int = counters[key]
	if amount > 0 and old > Contracts.MAX_VALUE - amount:
		counters[key] = Contracts.MAX_VALUE
		counters["ledger_capped"] = true
	elif amount < 0 and old < floor_value - amount:
		counters[key] = floor_value
		counters["ledger_capped"] = true
	else:
		counters[key] = old + amount

static func apply(previous: Variant, events: Array, command_type: String) -> Dictionary:
	var counters: Dictionary = normalize(previous)
	for event: Dictionary in events:
		var detail: Dictionary = event["payload"]
		match str(event["type"]):
			"SpinResolved", "BonusAdvanced":
				_increment(counters, "paid_spins" if event["type"] == "SpinResolved" else "bonus_turns", 1)
				_increment(counters, "gold_staked", detail.get("stake", 0))
				_increment(counters, "spin_gold_gross", detail.get("gross", 0))
				_increment(counters, "spin_gold_net", detail.get("net", 0))
			"BuildingUpgraded": _increment(counters, "buildings_upgraded", 1)
			"BuildingRepaired": _increment(counters, "buildings_repaired", 1)
			"AttackResolved": _increment(counters, "attacks", 1)
			"SabotageResolved": _increment(counters, "sabotages", 1)
			"RaidCompleted":
				_increment(counters, "raids_completed", 1)
				_increment(counters, "raid_gold", detail.get("earned", 0))
			"WorldCompleted": _increment(counters, "worlds_completed", 1)
			"SeasonalWorldCompleted": _increment(counters, "seasonal_worlds_completed", 1)
			"BossCleared": _increment(counters, "boss_clears", 1)
			"PrestigeCompleted": _increment(counters, "prestiges", 1)
			"MissionCompleted": _increment(counters, "missions_completed", 1)
			"CardTraded": _increment(counters, "cards_traded", 1)
			"RewardGranted":
				if command_type == "ResolveJackpot" and typeof(detail.get("reward")) == TYPE_INT and detail.has("tier"):
					_increment(counters, "jackpots_claimed", 1)
					_increment(counters, "jackpot_gold", detail["reward"])
				elif command_type == "ApplyOfflineInterval" and detail.has("credited_seconds") and detail.has("carry_s"):
					_increment(counters, "offline_gold", detail.get("gold", 0))
					_increment(counters, "offline_materials", detail.get("materials", 0))
	return counters
