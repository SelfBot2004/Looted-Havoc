extends SceneTree
## I4-only execution. Authored during implementation; not executed in I0-I3.

const Rivals = preload("res://src/domain/ai/bot_world.gd")
const Combat = preload("res://src/domain/combat/rival_combat.gd")
const Vault = preload("res://src/domain/combat/vault.gd")
var failures: Array[String] = []

class StableRng extends RefCounted:
	var index := 0
	func range_int(lo: int, hi: int, _stream: String) -> int:
		index += 1
		return lo + posmod(index * 71, hi - lo + 1)
	func weighted_index(weights: Array, _stream: String) -> int:
		var total := 0
		for weight: Variant in weights:
			total += int(weight)
		var draw := range_int(0, total - 1, "ai")
		for i: int in range(weights.size()):
			draw -= int(weights[i])
			if draw < 0:
				return i
		return 0

class RaidRng extends StableRng:
	func weighted_index(_weights: Array, _stream: String) -> int:
		return 3

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var seed: Dictionary = {"clock_watermarks":{"last_tick":100000}, "wallet":{"gold":1000, "materials":10}}
	Combat.initialize_profile(seed)
	_expect(seed.get("bot_world", {}).get("profiles", {}).size() == 500, "exact roster")
	var data: Dictionary = seed["bot_world"]
	_expect(data["factions"].size() == 10 and data["clans"].size() == 25, "faction/clan counts")
	var baseline: Dictionary = data.duplicate(true)
	var copy: Dictionary = baseline.duplicate(true)
	var a := Rivals.advance(data, 100000, 220000, StableRng.new())
	var c := Rivals.advance(copy, 100000, 220000, StableRng.new())
	_expect(a == c and data == copy, "deterministic offline queue")
	_expect(int(a["steps"]) <= Rivals.MAX_STEPS, "bounded offline queue")
	_expect(int(Rivals.advance(data, 100000, 220000, StableRng.new())["steps"]) == 0, "repeated timestamp and interval cannot replay")
	_expect(int(Rivals.advance(data, 100000, 219000, StableRng.new())["steps"]) == 0, "clock rollback cannot replay")
	for profile: Dictionary in data["profiles"].values():
		_expect(bool(profile["is_ai"]) and profile["history"].size() <= 50, "owned labels and history bound")
	var vault := Vault.begin("qa_vault", 1, StableRng.new())
	for x: int in range(6):
		for y: int in range(x + 1, 6):
			for z: int in range(y + 1, 6):
				var first := Vault.dig(vault, x)
				var second := Vault.dig(first["vault"], y)
				var third := Vault.dig(second["vault"], z)
				_expect(bool(third["completed"]) and int(third["vault"]["earned"]) > 0, "every legal three-choice combination grants gold")
				_expect(not bool(Vault.dig(first["vault"], x)["ok"]), "duplicates rejected")
	_expect(vault["picked"].is_empty() and int(vault["remaining"]) == 3, "vault read model not mutated")
	_expect(Combat.leaderboard({"bot_world": baseline}).size() == 500, "leaderboard includes all rivals")
	_offline_split(seed, baseline)
	for message: String in failures:
		push_error(message)
	if failures.is_empty():
		print("A4_RIVALS_I4_PASS")
	quit(0 if failures.is_empty() else 1)

func _offline_split(seed: Dictionary, baseline: Dictionary) -> void:
	var game: Dictionary = seed.duplicate(true)
	game["bot_world"] = baseline.duplicate(true)
	for bot: Dictionary in game["bot_world"]["profiles"].values():
		bot["world_id"] = "world_01"
		bot["buildings"] = Rivals.make_buildings(1, 1)
	game["bot_world"]["shields"]["charges"] = 0
	game["worlds"] = {"world_01":{"world_id":"world_01", "unlocked":true, "completed_once":true, "buildings":Rivals.make_buildings(1, 1)}}
	var ctx := {"rng":RaidRng.new(), "tick":118000, "command_id":"split_return"}
	var first := Combat.offline(game, {"from_tick":100000, "to_tick":109000, "interval_end_tick":118000}, ctx)
	_expect(int(first["display_summary"]["offline_damage"]) > 0, "first chunk contains legal attack")
	var after: Array = game["worlds"]["world_01"]["buildings"].duplicate(true)
	var second := Combat.offline(game, {"from_tick":109000, "to_tick":118000, "interval_end_tick":118000}, ctx)
	_expect(int(second["display_summary"]["bot_steps"]) > 0 and int(second["display_summary"]["offline_damage"]) == 0, "later chunk advances rivals without new attack")
	_expect(game["worlds"]["world_01"]["buildings"] == after and bool(game["worlds"]["world_01"]["completed_once"]), "damage cannot erase construction or completion")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
