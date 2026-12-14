extends SceneTree
## Test-only exercise of the production Store, offline reducers and save slots.
## Run "replicate" twice with separate clean XDG profiles, then "reopen"
## against the first profile with its emitted SHA-256. See the QA receipt.

const Bootstrap = preload("res://src/game_bootstrap.gd")
const Store = preload("res://src/core/game_store.gd")
const Clock = preload("res://src/core/game_clock.gd")
const Saves = preload("res://src/core/save_repository.gd")
const Settings = preload("res://src/core/local_settings.gd")
const Bots = preload("res://src/domain/ai/bot_world.gd")
const FIXTURE := "user://qa-rival-offline-persistence"
const BASE_TICK := 2000000000
const ABSENCE := 7 * 24 * 60 * 60
const RETURNS := 3
const ARCHETYPES := ["builder", "casual", "collector", "competitive", "defensive", "mixed", "raider"]
const IDENTITY_FIELDS := ["id", "name", "settlement", "avatar_id", "personality", "faction_id", "clan_id", "phase_seed", "is_ai"]

class FixedClock:
	extends Clock
	var tick: int = BASE_TICK
	func observed() -> int:
		return tick

var errors: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message)

func _command(store: Node, id: String, kind: String, payload: Dictionary) -> Dictionary:
	return store.submit({"id":id, "type":kind, "expected_revision":store.revision(), "payload":payload})

func _fixture(state: Dictionary, _payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	state["profile"]["tutorial_active"] = false
	state["rng_streams"] = {"ai":42, "events":84, "slots":126, "world":168}
	state["bot_world"]["shields"]["charges"] = 1
	for building: Dictionary in state["worlds"]["world_01"]["buildings"]:
		building["purchased_stage"] = 5
	return {"ok":true}

func _audit_rivals(state: Dictionary, initial: Dictionary = {}) -> void:
	var profiles: Dictionary = state["bot_world"]["profiles"]
	var catalogue: Array = Bots.catalogue()["profiles"]
	var styles: Dictionary = {}
	var evolved: int = 0
	_expect(profiles.size() == 500 and catalogue.size() == 500, "exactly 500 rivals")
	for definition: Dictionary in catalogue:
		var id: String = definition["id"]
		var profile: Dictionary = profiles.get(id, {})
		var stable: bool = profile.get("is_ai") == true
		for field: String in IDENTITY_FIELDS:
			stable = stable and profile.get(field) == definition.get(field)
		_expect(stable, "%s retains its original fictional identity" % id)
		_expect(profile.get("history", []).size() <= Bots.HISTORY_LIMIT, "%s history bounded" % id)
		styles[str(profile.get("personality", ""))] = true
		if not initial.is_empty() and profile != initial.get(id, {}):
			evolved += 1
	var actual_styles: Array = styles.keys()
	actual_styles.sort()
	_expect(actual_styles == ARCHETYPES, "all seven expected archetypes present")
	if not initial.is_empty():
		_expect(evolved == 500, "every rival actually evolved across the fixture")

func _audit_buildings(state: Dictionary) -> void:
	var buildings: Array = state["worlds"]["world_01"]["buildings"]
	_expect(buildings.size() == 5, "all five player plots present")
	for b: Dictionary in buildings:
		_expect(b["purchased_stage"] == 5 and int(b["damage"]) in [0, 1, 2], "purchased stage retained; damage bounded for %s" % b["id"])

func _replicate(store: Node, clock: FixedClock) -> void:
	if not store.new_game().get("ok", false):
		_expect(false, "fixture created")
		return
	if not _command(store, "qa:rival.seed", "SeedRivalFixture", {}).get("ok", false):
		_expect(false, "deterministic fixture committed")
		return
	var initial: Dictionary = store.snapshot()["bot_world"]["profiles"]
	var steps: int = 0
	var damage: int = 0
	var shields: int = 0
	for n: int in range(1, RETURNS + 1):
		clock.tick = BASE_TICK + n * ABSENCE
		var start: int = clock.tick - Clock.OFFLINE_CAP
		var interval_damage: int = 0
		var interval_shields: int = 0
		var last_reply: Dictionary = {}
		for chunk: int in range(Clock.OFFLINE_CAP / Clock.CHUNK_SECONDS):
			last_reply = store.catch_up()
			if not last_reply.get("ok", false):
				_expect(false, "production catch-up return %d chunk %d: %s" % [n, chunk, last_reply])
				return
			var summary: Dictionary = last_reply.get("display_summary", {})
			_expect(summary.get("remaining_seconds") == Clock.OFFLINE_CAP - (chunk + 1) * Clock.CHUNK_SECONDS, "24-hour cap and exact remaining time")
			var bot: Dictionary = summary.get("sources", {}).get("bots", {})
			_expect(not bot.is_empty(), "production rival reducer ran")
			steps += int(bot.get("bot_steps", 0))
			interval_damage += int(bot.get("offline_damage", 0))
			interval_shields += int(bot.get("shield_absorbed", false))
		damage += interval_damage
		shields += interval_shields
		_expect(interval_damage <= 2 and interval_shields <= 1 and (interval_damage == 0 or interval_shields == 0), "at most one bounded attack per return")
		_audit_buildings(store.snapshot())
		var before: String = store.export_save().get("json", "")
		var from_tick: int = clock.tick - Clock.CHUNK_SECONDS
		var replay := _command(store, "offline.step:%d:%d" % [from_tick, clock.tick], "ApplyOfflineInterval", {"from_tick":from_tick, "to_tick":clock.tick})
		_expect(replay == last_reply, "duplicate command returns identical receipt")
		_expect(store.catch_up().get("display_summary", {}).get("remaining_seconds") == 0, "repeated same-time catch-up is empty")
		clock.tick = start - 1
		_expect(store.catch_up().get("display_summary", {}).get("remaining_seconds") == 0, "clock rollback cannot replay")
		_expect(not before.is_empty() and store.export_save().get("json", "") == before, "repeat and rollback leave save bytes unchanged")
	_audit_rivals(store.snapshot(), initial)
	_expect(steps > 0 and shields == 1 and damage > 0, "positive fixture covers evolution, an intercepted attack and actual damage")
	print("rival_fixture steps=%d shields=%d damage=%d" % [steps, shields, damage])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if not args.is_empty() else ""
	var store := Store.new()
	var clock := FixedClock.new()
	store._clock = clock
	store._saves = Saves.new(FIXTURE)
	store._settings_repo = Settings.new(FIXTURE)
	root.add_child(store)
	Bootstrap.register_all(store)
	store.register_handler("SeedRivalFixture", _fixture)
	var boot: Dictionary = store.boot()
	var hash: String = ""
	if mode == "replicate" and boot.get("status") == "NEW":
		_replicate(store, clock)
		var bytes: String = store.export_save().get("json", "")
		_expect(not bytes.is_empty(), "fixture is exportable")
		hash = bytes.sha256_text()
	elif mode == "reopen" and args.size() == 2 and boot.get("status") == "READY":
		clock.tick = BASE_TICK + RETURNS * ABSENCE
		var bytes: String = store.export_save().get("json", "")
		hash = bytes.sha256_text()
		_expect(not bytes.is_empty() and hash == args[1], "fresh process loads byte-identical fixture")
		_audit_rivals(store.snapshot())
		_audit_buildings(store.snapshot())
		_expect(store.catch_up().get("display_summary", {}).get("remaining_seconds") == 0, "restart cannot repeat last absence")
		_expect(store.export_save().get("json", "") == bytes, "fresh process replay keeps bytes identical")
	else:
		_expect(false, "expected 'replicate' on a clean fixture or 'reopen <sha256>' on a completed fixture")
	for message: String in errors:
		push_error(message)
	if errors.is_empty():
		print("L4_RIVAL_PERSISTENCE_OFFLINE_PASS %s checks=%d revision=%d sha256=%s" % [mode, checks, store.revision(), hash])
	store.free()
	quit(0 if errors.is_empty() else 1)
