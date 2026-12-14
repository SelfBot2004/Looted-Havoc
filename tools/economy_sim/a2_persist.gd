extends SceneTree
const Store = preload("res://src/core/game_store.gd")
const A2 = preload("res://src/domain/economy/slot_commands.gd")
var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _fixture(state: Dictionary) -> void:
	state.machines["_jackpot_tickets"] = [{"id":"fixture-award","tier":"mini","reward":2500}]
func _run() -> void:
	var store := Store.new()
	root.add_child(store)
	A2.register(store)
	store.register_initializer("qa_fixture", _fixture)
	store.boot()
	_check(store.new_game().ok, "isolated transaction save created")
	if failures:
		quit(1)
		return
	var game_start := int(store.snapshot().wallet.gold)
	var play := {"id":"qa-jackpot-input","type":"PlayJackpotPuzzle","payload":{"ticket_id":"fixture-award","sigil":"leaf"},"expected_revision":store.revision()}
	var played := store.submit(play)
	_check(played.ok, "puzzle input committed through GameStore")
	store.free()
	var resumed := Store.new()
	root.add_child(resumed)
	A2.register(resumed)
	_check(resumed.boot().ok, "committed save recovered on fresh Store")
	var snapshot := resumed.snapshot()
	_check(int(snapshot.machines._jackpot_tickets[0].puzzle.progress) == 1, "puzzle progress survived reload")
	var claim := {"id":"qa-jackpot-claim","type":"ResolveJackpot","payload":{"ticket_id":"fixture-award"},"expected_revision":resumed.revision()}
	var first := resumed.submit(claim)
	var replay := resumed.submit(claim)
	_check(first.ok and replay == first and int(resumed.snapshot().wallet.gold) == game_start + 2500, "repeat command replays receipt without double paying")
	quit(1 if failures else 0)
