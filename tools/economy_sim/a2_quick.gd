extends SceneTree
const Slot = preload("res://src/domain/slots/slot_engine.gd")
const Economy = preload("res://src/domain/economy/slot_commands.gd")
var fails := 0
class ZeroRng:
	extends RefCounted
	func range_int(_lo: int, _hi: int, _stream: String) -> int: return 0
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok: fails += 1
func _run() -> void:
	var cfg := Slot.read_config()
	var machine: Dictionary = cfg.machines.machine_classic
	var pay := Slot.evaluate(machine,[["common","rare","uncommon"],["wild","rare","attack"],["common","rare","uncommon"]],100)
	check(int(pay.gold) == 34 + 165,"exact 100/3 line split plus ordinary wild substitution")
	var special := Slot.evaluate(machine,[["scatter","attack","raid"],["wild","wild","wild"],["scatter","attack","raid"]],100)
	check(int(special.gold) == 0,"wild never substitutes special symbols")
	var rng := ZeroRng.new()
	var starting := {"wallet":{"gold":10000,"materials":0},"machines":{}}
	var got := Economy.dispatch(starting,{"id":"spin","type":"Spin"},rng)
	check(got.ok and int(starting.wallet.gold) == 10000,"candidate coin write leaves original unchanged")
	var draft: Dictionary = got.state
	var ticket: Dictionary = draft.machines._jackpot_tickets[0]
	var incorrect := Economy.dispatch(draft,{"id":"bad","type":"PlayJackpotPuzzle","payload":{"ticket_id":ticket.id,"sigil":"star"}},rng)
	check(incorrect.ok and int(incorrect.display_summary.puzzle.progress) == 0,"wrong sigil cannot advance")
	var correct := Economy.dispatch(incorrect.state,{"id":"good","type":"PlayJackpotPuzzle","payload":{"ticket_id":ticket.id,"sigil":"leaf"}},rng)
	check(correct.ok and int(correct.display_summary.puzzle.progress) == 1,"partial puzzle progress persists in candidate")
	var direct := Economy.dispatch(draft,{"id":"skip","type":"ResolveJackpot","payload":{"ticket_id":ticket.id}},rng)
	var reveal := Economy.dispatch(correct.state,{"id":"take","type":"ResolveJackpot","payload":{"ticket_id":ticket.id}},rng)
	check(direct.ok and reveal.ok and direct.state.wallet.gold == reveal.state.wallet.gold and int(reveal.display_summary.reward) == 2500,"skip and partial puzzle collect identical preset jackpot")
	var dup := Economy.dispatch(reveal.state,{"id":"duplicate","type":"ResolveJackpot","payload":{"ticket_id":ticket.id}},rng)
	check(not dup.ok and dup.error_code == "JACKPOT_UNAVAILABLE","settled jackpot cannot be redeemed twice")
	var bankrupt := {"wallet":{"gold":0,"materials":0},"machines":{}}
	var aid := Economy.dispatch(bankrupt,{"id":"aid","type":"RedeemRecovery"},rng)
	check(aid.ok and int(aid.state.wallet.gold) == 200,"zero-wallet free recovery")
	var mat := Economy.dispatch(aid.state,{"id":"materials","type":"RedeemRecovery","payload":{"resource":"materials"}},rng)
	check(mat.ok and int(mat.state.wallet.materials) == 24 and int(mat.state.wallet.gold) == 200,"material reserve refill no gold spend")
	var selected := Economy.dispatch(starting,{"id":"locked","type":"SelectMachine","payload":{"machine_id":"machine_royale"}},rng)
	check(not selected.ok and selected.error_code == "MACHINE_LOCKED","advanced machine locked in world 1")
	quit(1 if fails else 0)
