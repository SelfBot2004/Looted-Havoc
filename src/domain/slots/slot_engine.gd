extends RefCounted
## Pure calculation, no persisted mutation. One supplied RNG stream clone per command.
const DEFINITIONS := "res://data/machines/machines_v1.json"

static func read_config() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFINITIONS))
	return parsed if parsed is Dictionary else {}

static func bounded(rng: Object, bound: int) -> int:
	assert(bound > 0 and bound <= 4294967296)
	if rng.has_method("range_int"):
		return int(rng.call("range_int", 0, bound - 1, "slots"))
	var limit: int = 4294967296 - 4294967296 % bound
	var roll: int = int(rng.call("randi"))
	while roll >= limit:
		roll = int(rng.call("randi"))
	return roll % bound

static func spin(machine: Dictionary, stake: int, rng: Object, wild_mode: String = "", held: Array = []) -> Dictionary:
	var cells: Array = []
	var reels := int(machine.reels)
	for c in range(reels):
		var strip: Array = machine.strips[c]
		var top := bounded(rng, strip.size())
		cells.append([strip[top], strip[(top + 1) % strip.size()], strip[(top + 2) % strip.size()]])
	if wild_mode == "sticky" or wild_mode == "walking":
		for point in held:
			var col := int(point[0]) + (1 if wild_mode == "walking" else 0)
			var row := int(point[1])
			if col >= 0 and col < reels and row >= 0 and row < 3:
				cells[col][row] = "wild"
	if wild_mode == "expanding":
		for col in cells:
			if col.has("wild"):
				col.fill("wild")
	var initial: Array = cells.duplicate(true)
	var wilds: Array = []
	for col in range(reels):
		for row in range(3):
			if initial[col][row] == "wild":
				wilds.append([col, row])
	var counts := {"scatter": 0, "attack": 0, "raid": 0, "meter": 0}
	for col in initial:
		for symbol in col:
			if counts.has(symbol):
				counts[symbol] += 1
	var ladder: Array = []
	var total := 0
	for stage in range(int(machine.cascade_cap) + 1):
		var pay := evaluate(machine, cells, stake)
		total += int(pay.gold)
		ladder.append({"grid": cells.duplicate(true), "line_wins": pay.wins, "payout": pay.gold})
		if pay.wins.is_empty() or stage == int(machine.cascade_cap):
			break
		for col in range(reels):
			var kept: Array = []
			for row in range(3):
				if not pay.clear.has(Vector2i(col, row)):
					kept.append(cells[col][row])
			var strip: Array = machine.strips[col]
			while kept.size() < 3:
				kept.push_front(strip[bounded(rng, strip.size())])
			cells[col] = kept
	return {"grid": initial,"stages": ladder,"stake": stake,"gross": total,"net": total - stake,"symbols": counts,"wilds": wilds}

static func evaluate(machine: Dictionary, grid: Array, stake: int) -> Dictionary:
	var lines: Array = machine.lines
	var paytable: Dictionary = machine.paytable
	var per_line: int = stake / lines.size()
	var remainder: int = stake % lines.size()
	var union: Dictionary = {}
	var wins: Array = []
	var gold := 0
	for i in range(lines.size()):
		var line: Array = lines[i]
		var best := 0
		var best_symbol := ""
		var best_length := 0
		for symbol in paytable.keys():
			var streak := 0
			for col in range(line.size()):
				var item: String = grid[col][line[col]]
				if item != symbol and item != "wild":
					break
				streak += 1
			if streak >= 3:
				var mul := int(paytable[symbol][streak - 3])
				if mul > best:
					best = mul
					best_symbol = symbol
					best_length = streak
		if best == 0:
			continue
		var won := best * (per_line + (1 if i < remainder else 0))
		if won == 0:
			continue
		wins.append({"line": i,"symbol": best_symbol,"matches": best_length,"payout": won})
		gold += won
		for col in range(best_length):
			union[Vector2i(col, line[col])] = true
	return {"gold": gold,"wins": wins,"clear": union}
