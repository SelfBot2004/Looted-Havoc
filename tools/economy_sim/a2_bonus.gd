extends SceneTree
const SlotEngine = preload("res://src/domain/slots/slot_engine.gd")
const A2 = preload("res://src/domain/economy/slot_commands.gd")
var failures := 0
class ScatterRng:
	extends RefCounted
	var cursor := 0
	func range_int(_lo: int, _hi: int, _stream: String) -> int:
		var result: int = [5,6,9][cursor % 3]
		cursor += 1
		return result
class ZeroRng:
	extends RefCounted
	func range_int(_lo: int, _hi: int, _stream: String) -> int: return 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _run() -> void:
	var cfg := SlotEngine.read_config()
	var rng := ScatterRng.new()
	var started := A2.dispatch({"wallet":{"gold":1000,"materials":0},"machines":{}},{"id":"start","type":"Spin"},rng)
	_check(started.ok and int(started.state.bonus_queue[0].remaining) == 10,"three-scatter 10-spin classic round")
	var draft: Dictionary = started.state
	draft.bonus_queue[0].remaining = 1
	draft.bonus_queue[0].total_granted = 19
	rng.cursor = 0
	var one := A2.dispatch(draft,{"id":"first-bonus","type":"AdvanceBonus"},rng)
	_check(one.ok and not one.state.bonus_queue.is_empty() and int(one.state.bonus_queue[0].total_granted) == 20 and int(one.state.bonus_queue[0].remaining) == 1 and int(one.display_summary.stake) == 0,"retrigger clamps to 20 free turns and charges no stake")
	if failures:
		quit(1)
		return
	var end := A2.dispatch(one.state,{"id":"second-bonus","type":"AdvanceBonus"},rng)
	_check(end.ok and end.state.bonus_queue.is_empty() and int(end.state.wallet.materials) == 2,"second retrigger cannot nest; deferred materials granted")
	var cascade: Dictionary = cfg.machines.machine_cascade.duplicate(true)
	for i in range(int(cascade.reels)): cascade.strips[i] = ["common"]
	var spin := SlotEngine.spin(cascade,100,ZeroRng.new())
	_check(spin.stages.size() == 6 and int(spin.gross) == 6 * 100 * 4,"cascade is bounded to initial grid plus five refills")
	quit(1 if failures else 0)
