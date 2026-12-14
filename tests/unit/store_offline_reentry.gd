extends SceneTree
const Store = preload("res://src/core/game_store.gd")
const Save = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Clock = preload("res://src/core/game_clock.gd")
class FixtureClock extends Clock:
	var tick := 100_000
	func observed() -> int: return tick
var failures: Array[String] = []
var checks := 0
var recursion := false
var fail_award := false
var nested: Array[Dictionary] = []
var chunks: Array[Array] = []
func _initialize() -> void: _run.call_deferred()
func check(yes: bool, label: String) -> void:
	checks += 1
	if not yes: failures.append(label)
func award(_state: Dictionary, interval: Dictionary, _ctx: Dictionary) -> Dictionary:
	if fail_award: return {"ok":false}
	chunks.append([interval.from_tick,interval.to_tick])
	return {"ok":true,"reward":{"gold":interval.elapsed_seconds}}
func make_store(path: String, clock: FixtureClock) -> Node:
	var node := Store.new()
	node._saves = Save.new(path)
	node._settings_repo = Settings.new(path)
	node._clock = clock
	root.add_child(node)
	node.register_offline("FixtureSeconds",award)
	return node
func signal_reentry(receipt: Dictionary, store: Node) -> void:
	if not recursion and str(receipt.id).begins_with("offline."):
		recursion = true
		nested.append(store.catch_up())
		recursion = false
func _run() -> void:
	var path := "user://offline-reentry-" + str(Time.get_ticks_usec())
	var clock := FixtureClock.new()
	var store := make_store(path,clock)
	check(store.boot().status=="NEW","clean isolated save")
	check(store.new_game().ok,"fresh baseline")
	var starting_gold: int = store.snapshot().wallet.gold
	store.committed.connect(signal_reentry.bind(store))
	clock.tick += 7_205
	var first: Dictionary = store.catch_up()
	check(first.get("ok",false) and first.get("display_summary",{}).get("remaining_seconds")==3605,"one outer call applies exactly one hour")
	check(chunks==[[100000,103600]],"begin/step observers cannot recursively apply further chunks")
	check(store.revision()==2,"begin plus exactly one step committed")
	check(nested.size()==2 and nested.all(func(x: Dictionary): return x.get("error_code")=="ACTION_BUSY"),"both synchronous observers receive busy")
	check(store.snapshot().wallet.gold == starting_gold+3600,"wallet grants one hour only")
	var reloaded := make_store(path,clock)
	check(reloaded.boot().ok,"reopen exact persistent save")
	var second: Dictionary=reloaded.catch_up()
	check(second.get("ok",false) and second.display_summary.remaining_seconds==5,"restart applies second hour only")
	var third: Dictionary=reloaded.catch_up()
	check(third.get("ok",false) and third.display_summary.remaining_seconds==0,"final five seconds accepted")
	check(chunks==[[100000,103600],[103600,107200],[107200,107205]],"committed interval coverage contiguous and unique")
	var before: Dictionary = reloaded.snapshot()
	check(reloaded.catch_up().ok and reloaded.snapshot()==before and before.wallet.gold==starting_gold+7205,"replay changes neither economy nor revision")
	clock.tick -= 1000
	check(reloaded.catch_up().ok and reloaded.snapshot()==before,"rollback changes neither wallet nor watermark")
	clock.tick = 107225
	fail_award = true
	var failed: Dictionary = reloaded.catch_up()
	check(failed.get("error_code","")=="INVALID_CONFIG","failed offline consumer reports actual cause")
	check(reloaded.revision()==int(before.revision)+1 and reloaded.snapshot().wallet.gold==before.wallet.gold,"failed chunk leaves only the saved interval intent")
	fail_award = false
	var retried: Dictionary = reloaded.catch_up()
	check(retried.get("ok",false) and retried.display_summary.remaining_seconds==0,"guard released after failed chunk so next call can retry")
	check(reloaded.revision()==int(before.revision)+2 and reloaded.snapshot().wallet.gold==before.wallet.gold+20,"retry applies only the pending chunk once")
	check(chunks[-1]==[107205,107225],"retry resumed exact saved interval")
	for e: String in failures: printerr("FAIL "+e)
	print("OFFLINE_REENTRY ",checks-failures.size(),"/",checks)
	quit(0 if failures.is_empty() else 1)
