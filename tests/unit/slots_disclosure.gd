extends SceneTree

const Slots := preload("res://src/domain/economy/slot_commands.gd")
const EngineData := preload("res://src/domain/slots/slot_engine.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	var cfg := EngineData.read_config()
	var original: Dictionary = cfg.duplicate(true)
	_check(Slots.disclose("unknown").is_empty(), "unknown machine fails closed")
	for id: String in cfg.machines:
		var machine: Dictionary = cfg.machines[id]
		var help: Dictionary = Slots.disclose(id)
		var sections: Array = help.readable_help
		_check(sections.size() == 6, "%s six help sections" % id)
		_check(help.strip_order == machine.strips, "%s original reel data retained" % id)
		_check(help.paylines == machine.lines, "%s original paylines retained" % id)
		_check(help.multipliers == machine.paytable, "%s original multipliers retained" % id)
		for block: Dictionary in sections:
			_check(block.title is String and block.lines is PackedStringArray and block.lines.size() > 1, "%s display contract %s" % [id, block.title])
		var rules: String = "\n".join(sections[0].lines)
		var bonus: String = "\n".join(sections[1].lines)
		var jackpots: String = "\n".join(sections[2].lines)
		var paths: PackedStringArray = sections[4].lines
		_check("%d lines" % machine.lines.size() in rules, "%s line count" % id)
		_check(("cleared and refilled" in rules) == (int(machine.cascade_cap) > 0), "%s only actual cascades mentioned" % id)
		_check(("8 meter symbols" in bonus) == (int(machine.meter_target) == 8), "%s only actual meter mentioned" % id)
		var total := 0
		for w: Variant in machine.bonus_weights:
			total += int(w)
		for i: int in range((cfg.bonuses as Array).size()):
			var w := int(machine.bonus_weights[i])
			var label := str(cfg.bonuses[i].id).trim_prefix("bonus_").replace("_", " ").capitalize()
			var found := ""
			for line: String in sections[1].lines:
				if line.begins_with(label + ":"):
					found = line
			_check((w == 0 and found.is_empty()) or (w > 0 and "%d in %d" % [w, total] in found), "%s conditional weight for %s" % [id, label])
		_check("0.001% (1 in 100000)" in jackpots and "98.889% (98889 in 100000)" in jackpots, "%s exact Havoc and no-jackpot rates" % id)
		_check("paid spin" in jackpots and "Jackpot Hunt free spin" in jackpots, "%s eligible turns" % id)
		_check("×2500 stake plus the pool" in jackpots, "%s non-random pool contribution language" % id)
		_check(paths.size() == machine.lines.size() + 1 and paths[1].begins_with("Line 1: Top"), "%s human-ordered paylines" % id)
		_check(sections[5].lines.size() == int(machine.reels) + 1, "%s each reel shown separately" % id)
		_check("A return below your stake is still a loss" in rules, "%s loss disclosure, not reward hype" % id)
	_check(EngineData.read_config() == original, "no configuration changes")
	print("SLOTS_DISCLOSURE %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr(label)
