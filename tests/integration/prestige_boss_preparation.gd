extends SceneTree
const World = preload("res://src/domain/world/world_progression.gd")
const Rivals = preload("res://src/domain/combat/rival_combat.gd")
const Contracts = preload("res://src/core/contracts.gd")
var errors := 0
func _initialize() -> void:
	_run.call_deferred()
func _test(ok: bool, what: String) -> void:
	if not ok:
		errors+=1
		push_error(what)
func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	var world:RefCounted=World.new()
	if args.size()>0:
		var candidate:=GDScript.new()
		candidate.source_code=FileAccess.get_file_as_string(args[0])
		if candidate.reload()!=OK:
			quit(2)
			return
		world=candidate.new()
	var state:=Contracts.fresh(2000000000)
	world.call("_initialize_state",state)
	var id:="world_40"
	state.worlds[id]=world.call("_new_world",id,true)
	state.worlds[id].completed_once=true
	state.worlds[id].boss_state={"cleared":false,"phase_index":2,"remaining":1}
	state.action_queue=[{"id":"fixture:attack","type":"attack","world_id":id,"claimed":false}]
	state.progression.achievements={"world_11_complete":true}
	state.missions={"fixture":{"claimed":true}}
	var ctx:={"tick":2000000000,"command_id":"prestige-recovery"}
	_test(Rivals.prepare_boss(state,{"world_id":id},ctx).get("ok",false),"Prepared final boss")
	_test(Rivals.resolve_boss(state,{"world_id":id,"move":"strike","token_id":"fixture:attack"},ctx).get("ok",false),"Real final phase resolves with matching token")
	_test(state.worlds[id].boss_state.cleared and state.bot_world.boss_ready.get(id,0)==1,"Old preparation is reachable after token-funded clear")
	var before:=state.duplicate(true)
	var rejected:Dictionary=world.call("_dispatch",state,{"confirmed":false},ctx,"Prestige")
	_test(not rejected.get("ok",false) and before==state,"Unconfirmed Prestige has no effect")
	var result:Dictionary=world.call("_dispatch",state,{"confirmed":true},ctx,"Prestige")
	_test(result.get("ok",false) and state.action_queue.is_empty() and state.progression.world_id=="world_01","Normal Prestige resets campaign and temporary tokens")
	_test(state.bot_world.boss_ready.is_empty(),"Prestige clears stale ready entry")
	state.bot_world.erase("boss_ready")
	before.bot_world.erase("boss_ready")
	_test(state.bot_world==before.bot_world and state.missions==before.missions and state.progression.achievements==before.progression.achievements,"Other rivals state, missions and achievements retained")
	print("RECOVERED_PRESTIGE_REPLAY ",7-errors,"/7")
	quit(0 if errors==0 else 1)
