extends RefCounted
## Player-readable disclosure only; never influences spin, RNG, or saved state.

const SYMBOL_NAMES := {
	"common": "Common", "uncommon": "Uncommon", "rare": "Rare", "premium": "Premium",
	"wild": "Wild", "scatter": "Scatter", "attack": "Attack", "raid": "Raid", "meter": "Meter"
}
const ROW_NAMES := ["Top", "Middle", "Bottom"]

static func sections(cfg: Dictionary, machine: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var line_count := (machine.lines as Array).size()
	var rules := PackedStringArray([
		"Your total stake is split across %d lines. Any extra gold goes to the first lines, one gold each." % line_count,
		"Three or more matching symbols in a row from the left can pay. Wilds can replace ordinary symbols; only the highest payout on each line counts.",
		"Gross is gold returned on a spin; net is gross minus stake. A return below your stake is still a loss.",
	])
	var cascade_cap := int(machine.cascade_cap)
	if cascade_cap > 0:
		rules.append("After a paying grid, winning cells are cleared and refilled, up to %d times." % cascade_cap)
	result.append(_section("How line payouts work", rules))

	var bonus_total := 0
	for weight: Variant in machine.bonus_weights:
		bonus_total += int(weight)
	var bonus_lines := PackedStringArray(["At least three scatters anywhere on a paid spin start a bonus round. Free spins do not charge a stake."])
	var meter_target := int(machine.meter_target)
	if meter_target > 0:
		bonus_lines.append("Collect %d meter symbols across paid spins to trigger a bonus, too." % meter_target)
	bonus_lines.append("Bonus selection chances below apply only once a bonus round starts.")
	for i: int in range((cfg.bonuses as Array).size()):
		var weight := int(machine.bonus_weights[i])
		if weight == 0:
			continue
		var def: Dictionary = cfg.bonuses[i]
		var name := str(def.id).trim_prefix("bonus_").replace("_", " ").capitalize()
		bonus_lines.append("%s: %d free spins to start; %s" % [name, int(def.spins), _chance(weight, bonus_total)])
	result.append(_section("Bonus rounds", bonus_lines))

	var jackpot_lines := PackedStringArray([
		"These chances apply to each paid spin and each Jackpot Hunt free spin.",
		"A jackpot is a separate virtual-gold award. You can skip its optional puzzle and collect the same amount.",
	])
	var denominator := int(cfg.jackpot_denominator)
	var total_tier_weight := 0
	for tier: Dictionary in cfg.jackpots:
		var weight := int(tier.weight)
		var tier_name := str(tier.tier)
		total_tier_weight += weight
		jackpot_lines.append("%s: ×%d stake%s; %s" % [
			tier_name.capitalize(), int(tier.multiplier), " plus the pool" if tier_name == "havoc" else "",
			_chance(weight, denominator),
		])
	jackpot_lines.append("No jackpot: %s" % _chance(denominator - total_tier_weight, denominator))
	jackpot_lines.append("%d%% of paid stake (rounded down) goes into the virtual Havoc pool, up to %d gold. The pool resets when awarded." % [
		int(cfg.jackpot_contribution_percent), int(cfg.jackpot_pool_cap),
	])
	result.append(_section("Virtual jackpots", jackpot_lines))

	var pay_lines := PackedStringArray(["Multipliers apply to a line's share of your stake, not the total stake."])
	for symbol: String in SYMBOL_NAMES:
		if not machine.paytable.has(symbol):
			continue
		var values := PackedStringArray()
		var multipliers: Array = machine.paytable[symbol]
		for i: int in range(multipliers.size()):
			values.append("%d matches: ×%d" % [i + 3, int(multipliers[i])])
		pay_lines.append("%s: %s" % [SYMBOL_NAMES[symbol], "; ".join(values)])
	result.append(_section("Line multipliers", pay_lines))

	var paths := PackedStringArray(["Read each line from left to right."])
	for i: int in range(line_count):
		var rows := PackedStringArray()
		for row: Variant in machine.lines[i]:
			rows.append(ROW_NAMES[int(row)])
		paths.append("Line %d: %s" % [i + 1, " → ".join(rows)])
	result.append(_section("Paylines", paths))

	var reels := PackedStringArray(["Every stop on a reel is equally likely. The three shown symbols are consecutive; the order loops back to the start."])
	for i: int in range((machine.strips as Array).size()):
		var symbols := PackedStringArray()
		for id: Variant in machine.strips[i]:
			symbols.append(str(SYMBOL_NAMES.get(str(id), str(id))))
		reels.append("Reel %d: %s" % [i + 1, " · ".join(symbols)])
	result.append(_section("Reel symbols", reels))
	return result

static func _section(title: String, lines: PackedStringArray) -> Dictionary:
	return {"title": title, "lines": lines}

static func _chance(weight: int, denominator: int) -> String:
	if denominator <= 0:
		return "not available"
	var ratio := "%d in %d" % [weight, denominator]
	if weight == 0 or weight == denominator:
		return "%d%% (%s)" % [100 if weight == denominator else 0, ratio]
	var percent := 100.0 * float(weight) / float(denominator)
	var rounded := roundf(percent * 1000.0) / 1000.0
	if rounded <= 0.0 or rounded >= 100.0:
		return ratio
	var display := ("%.3f" % rounded).rstrip("0").trim_suffix(".")
	return "%s%s%% (%s)" % ["≈" if (weight * 100000) % denominator != 0 else "", display, ratio]
