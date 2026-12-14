extends RefCounted
## Stable core schema; read models are detached before crossing the UI boundary.
const SCHEMA_VERSION: int = 1
const CONTENT_VERSION: int = 1
const MAX_VALUE: int = 9000000000000000000
const WALLET_FIELDS: Array[String] = ["gold", "gems", "materials", "craft_credit", "prestige_points"]
const RNG_STREAMS: Array[String] = ["slots", "ai", "events", "world"]
const MAX_RECEIPTS: int = 256
const MAX_HISTORY: int = 256
const MAX_REWARD_ENTRIES: int = 128

static func fresh(now: int) -> Dictionary:
	var crypto := Crypto.new()
	var entropy := crypto.generate_random_bytes(16)
	var streams: Dictionary = {}
	for i: int in range(RNG_STREAMS.size()):
		var value: int = entropy.decode_u32(i * 4)
		streams[RNG_STREAMS[i]] = value if value != 0 else 1 + i
	return {
		"revision": 0, "profile": {},
		"wallet": {"gold":10000, "gems":20, "materials":50, "craft_credit":0, "prestige_points":0},
		"progression": {"xp": 0, "world_id": "world_01"}, "worlds": {}, "machines": {},
		"bonus_queue": [], "action_queue": [], "jackpot_pools": {},
		"bot_world": {}, "inventory": {"pet_capybara":1}, "collections": {}, "companions": {"active_pet":"pet_capybara","levels":{"pet_capybara":1}},
		"research": {}, "missions": {}, "event_archive": {}, "history": [],
		"clock_watermarks": {"last_tick": now, "pending_from": 0, "pending_to": 0},
		"rng_streams": streams, "claim_ledger": {"starter:capybara":true}, "receipt_queue": [],
	}

static func valid_amount(value: Variant) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= MAX_VALUE

static func add_amount(left: Variant, right: Variant) -> int:
	if not valid_amount(left) or not valid_amount(right) or right > MAX_VALUE - left:
		return -1
	return int(left) + int(right)

static func valid_id(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING or value.is_empty() or value.length() > 128:
		return false
	for i: int in range(value.length()):
		var ch: int = value.unicode_at(i)
		if not (ch >= 65 and ch <= 90 or ch >= 97 and ch <= 122 or ch >= 48 and ch <= 57 or ch in [45, 46, 58, 95]):
			return false
	return true

static func valid_state(state: Dictionary) -> bool:
	if not valid_amount(state.get("revision")):
		return false
	var groups: Array[String] = [
		"profile", "wallet", "progression", "worlds", "machines", "jackpot_pools",
		"bot_world", "inventory", "collections", "companions", "research", "missions",
		"event_archive", "clock_watermarks", "rng_streams", "claim_ledger",
	]
	for key: String in groups:
		if typeof(state.get(key)) != TYPE_DICTIONARY:
			return false
	for key: String in ["bonus_queue", "action_queue", "history", "receipt_queue"]:
		if typeof(state.get(key)) != TYPE_ARRAY:
			return false
	var wallet: Dictionary = state["wallet"]
	for field: String in WALLET_FIELDS:
		if not valid_amount(wallet.get(field)):
			return false
	var progression: Dictionary = state["progression"]
	if not valid_amount(progression.get("xp")):
		return false
	var streams: Dictionary = state["rng_streams"]
	for stream: String in RNG_STREAMS:
		var seed_value: Variant = streams.get(stream)
		if typeof(seed_value) != TYPE_INT or seed_value <= 0 or seed_value > 0xffffffff:
			return false
	var clock: Dictionary = state["clock_watermarks"]
	for field: String in ["last_tick", "pending_from", "pending_to"]:
		if not valid_amount(clock.get(field)):
			return false
	return clock["pending_from"] <= clock["pending_to"] and clock["pending_to"] <= clock["last_tick"]

static func fail(id: String, code: String, revision: int) -> Dictionary:
	return {"id":id, "ok":false, "error_code":code, "revision":revision, "events":[], "display_summary":{}}
