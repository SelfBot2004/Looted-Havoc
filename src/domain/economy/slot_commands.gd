extends RefCounted
## Pure candidate-state command reducer. Core persists candidate and RNG atomically.
const SlotEngine = preload("res://src/domain/slots/slot_engine.gd")
const MachineHelp = preload("res://src/domain/slots/machine_help.gd")
const CAP := 1000000000000
const CHOICES := [1, 2, 5, 10]
const Income = preload("res://src/domain/economy/offline_income.gd")
const TOKEN_CAP := 1000

static func dispatch(state: Dictionary, command: Dictionary, rng: Object, fixed_study_config: Dictionary = {}) -> Dictionary:
	var draft: Dictionary = state.duplicate(true)
	var cfg := SlotEngine.read_config() if fixed_study_config.is_empty() else fixed_study_config
	if cfg.is_empty():
		return {"ok":false,"error_code":"MACHINE_CONFIG_UNAVAILABLE"}
	var machines: Dictionary = cfg.machines
	var p: Dictionary = command.get("payload", {})
	var kind := str(command.get("type", ""))
	var progress: Dictionary = draft.get("progression", {})
	var world_num := _active_world_number(progress)
	var world_id := "world_%02d" % world_num
	var mstate: Dictionary = draft.get("machines", {})
	var selection: Dictionary = mstate.get("_selection", {})
	var current := str(selection.get("machine_id", "machine_classic"))
	var machine_id := str(p.get("machine_id", current))
	if not machines.has(machine_id) or world_num < int(machines[machine_id].unlock_world):
		return {"ok":false,"error_code":"MACHINE_LOCKED"}
	var machine: Dictionary = machines[machine_id]
	var stake_choice := int(selection.get("stake_multiplier", 1))
	var base_stake := _base_stake(world_num)
	var wallet: Dictionary = draft.get("wallet", {})
	var balance := int(wallet.get("gold", 10000))
	var rounds: Array = draft.get("bonus_queue", [])
	var actions: Array = draft.get("action_queue", [])
	if kind == "Spin" or kind == "AdvanceBonus":
		var active: Array = []
		for token in actions:
			if not bool(token.get("claimed", false)):
				active.append(token)
		actions = active
		var reserve := 62 if kind == "Spin" else 3
		if actions.size() > TOKEN_CAP - reserve:
			return {"ok":false,"error_code":"USE_BANKED_ACTIONS_FIRST"}
	var pools: Dictionary = draft.get("jackpot_pools", {})
	var tickets: Array = mstate.get("_jackpot_tickets", [])
	var m: Dictionary = mstate.get(machine_id, {"collection_meter":0,"upgrades":0})
	var events: Array = []
	var summary: Dictionary = {}
	var cid := str(command.get("id", ""))
	match kind:
		"SelectMachine", "SelectStake", "Spin":
			if not rounds.is_empty():
				return {"ok":false,"error_code":"BONUS_ACTIVE"}
			if kind == "SelectStake":
				stake_choice = int(p.get("multiplier", 0))
				if not CHOICES.has(stake_choice):
					return {"ok":false,"error_code":"INVALID_STAKE"}
			var stake := int(base_stake * stake_choice)
			if kind != "SelectMachine" and balance < stake:
				return {"ok":false,"error_code":"INSUFFICIENT_GOLD"}
			selection["machine_id"] = machine_id
			selection["stake_multiplier"] = stake_choice
			if kind == "Spin":
				summary = SlotEngine.spin(machine, stake, rng)
				summary["machine_id"] = machine_id
				summary["config_version"] = cfg.version
				var symbols: Dictionary = summary.symbols
				var gold_before := balance
				balance = clampi(balance + int(summary.net), 0, CAP)
				# Preserve stake/gross/net math while recording the actual change if capped.
				if balance - gold_before != int(summary.net):
					summary["wallet_gold_delta"] = balance - gold_before
				_tokens(actions, symbols, cid, world_id)
				var target := int(machine.meter_target)
				var meter := int(m.collection_meter) + int(symbols.meter)
				if int(symbols.scatter) >= 3 or (target > 0 and meter >= target):
					var selected := _select_bonus(cfg, machine, rng)
					rounds.append({"id":selected.id,"modifier":selected.modifier,"machine_id":machine_id,"config_version":cfg.version,"source_command_id":cid,"stake":stake,"remaining":selected.spins,"total_granted":selected.spins,"retriggers_used":0,"index":0,"holds":[],"keys":0,"queued":{},"world_id":world_id})
					events.append(_event(cid, "BonusStarted", {"bonus":selected.id}))
				m["collection_meter"] = meter % target if target > 0 else 0
				var offered := _jackpot(cfg, pools, tickets, machine_id, stake, cid, rng, true)
				if not offered.is_empty():
					summary["jackpot_ticket"] = offered.duplicate(true)
				events.append(_event(cid, "SpinResolved", summary))
		"AdvanceBonus":
			if rounds.is_empty():
				return {"ok":false,"error_code":"NO_BONUS"}
			var round_state: Dictionary = rounds.front()
			machine_id = str(round_state.machine_id)
			var bonus_machine: Dictionary = machines[machine_id]
			var mode := str(round_state.modifier)
			var index := int(round_state.index)
			var styles := ["sticky","expanding","walking"]
			var style: String = styles[index % 3] if mode == "wild_havoc" else ("walking" if mode == "mega_havoc" else "")
			var bonus_stake := int(round_state.stake)
			summary = SlotEngine.spin(bonus_machine, bonus_stake, rng, style, round_state.holds)
			round_state.holds = summary.wilds
			round_state.index = index + 1
			round_state.remaining -= 1
			var gross := int(summary.gross)
			if mode == "gold_rush" or mode == "mega_havoc":
				gross *= 2
			elif mode == "multiplier_madness":
				gross *= mini(5, 1 + index)
			if mode == "gem_frenzy":
				_credit(wallet, "gems", int(summary.symbols.meter))
			if mode == "raid_rampage":
				_token(actions, cid + ":bonus_raid", "raid", str(round_state.world_id))
			if mode == "vault_breaker":
				round_state.keys += int(summary.symbols.raid)
				if int(round_state.keys) >= 3:
					gross += bonus_stake * 4 * (int(round_state.keys) / 3)
					round_state.keys = int(round_state.keys) % 3
			if mode == "companion_frenzy":
				var inventory: Dictionary = draft.get("inventory", {})
				_credit(inventory, "pet_xp", 5)
				_credit(inventory, "hero_shards", int(summary.symbols.meter))
				draft["inventory"] = inventory
				summary["items"] = {"pet_xp":5,"hero_shards":int(summary.symbols.meter)}
			if mode == "jackpot_hunt":
				_jackpot(cfg, pools, tickets, machine_id, bonus_stake, cid, rng, false)
			_tokens(actions, summary.symbols, cid, str(round_state.world_id))
			if int(summary.symbols.scatter) >= 3:
				if int(round_state.retriggers_used) == 0:
					var extra := mini(5, 20 - int(round_state.total_granted))
					round_state.total_granted += extra
					round_state.remaining += extra
					round_state.retriggers_used = 1
				else:
					_credit(round_state.queued, "materials", 2)
			balance = clampi(balance + gross, 0, CAP)
			summary.stake = 0
			summary.gross = gross
			summary.net = gross
			summary["machine_id"] = machine_id
			summary["config_version"] = cfg.version
			events.append(_event(cid, "BonusAdvanced", summary))
			if int(round_state.remaining) == 0:
				_credit(wallet, "materials", int(round_state.queued.get("materials", 0)))
				rounds.pop_front()
				events.append(_event(cid, "BonusCompleted", {"bonus":round_state.id}))
			m = mstate.get(machine_id, {"collection_meter":0,"upgrades":0})
		"PlayJackpotPuzzle":
			var sigil: Variant = p.get("sigil")
			if not sigil is String or not ["leaf", "moon", "star"].has(sigil):
				return {"ok":false,"error_code":"INVALID_JACKPOT_SIGIL"}
			var index := _ticket_index(tickets, p.get("ticket_id"))
			if index < 0:
				return {"ok":false,"error_code":"JACKPOT_UNAVAILABLE"}
			var ticket: Dictionary = tickets[index]
			var puzzle: Dictionary = ticket.get("puzzle", _puzzle(str(ticket.tier)))
			var pattern: Array = puzzle.pattern
			var position := clampi(int(puzzle.progress), 0, pattern.size())
			var matched: bool = position < pattern.size() and sigil == pattern[position]
			puzzle["progress"] = position + (1 if matched else 0)
			puzzle["ready"] = int(puzzle.progress) >= pattern.size()
			ticket["puzzle"] = puzzle
			tickets[index] = ticket
			summary = {"ticket_id":ticket.id,"puzzle":puzzle.duplicate(true),"matched":matched,"collect_available":true}
		"ResolveJackpot":
			var found := false
			for i in range(tickets.size()):
				var ticket: Dictionary = tickets[i]
				if str(ticket.id) == str(p.get("ticket_id", "")):
					summary = ticket.duplicate(true)
					balance = clampi(balance + int(ticket.reward), 0, CAP)
					tickets.remove_at(i)
					found = true
					break
			if not found:
				return {"ok":false,"error_code":"JACKPOT_UNAVAILABLE"}
			events.append(_event(cid, "RewardGranted", summary))
		"RedeemRecovery":
			var resource := str(p.get("resource", "gold"))
			if resource == "materials":
				# Maximum normal campaign stage asks for fewer than 24 materials.
				# This is a reserve refill, not an unbounded stockpiling route.
				var stock := int(wallet.get("materials", 0))
				if stock >= 24:
					return {"ok":false,"error_code":"RECOVERY_NOT_NEEDED"}
				_credit(wallet, "materials", 24 - stock)
				summary = {"gold":0,"materials":24 - stock,"mode":"materials_reserve"}
			elif resource == "gold":
				var reserve := _gold_reserve(base_stake, balance)
				if not reserve.available:
					return {"ok":false,"error_code":"RECOVERY_NOT_NEEDED"}
				balance += int(reserve.gold)
				var stock := int(wallet.get("materials", 0))
				_credit(wallet, "materials", int(reserve.materials))
				# The persisted receipt reports the credit that fit, not the nominal grant.
				summary = {"gold":reserve.gold,"materials":int(wallet.materials) - stock,"mode":"gold_reserve"}
			else:
				return {"ok":false,"error_code":"RECOVERY_RESOURCE_UNKNOWN"}
			events.append(_event(cid, "RewardGranted", summary))
		"UpgradeMachine":
			if not rounds.is_empty():
				return {"ok":false,"error_code":"BONUS_ACTIVE"}
			var level := int(m.upgrades)
			if level >= 3 or balance < 500 * (level + 1):
				return {"ok":false,"error_code":"UPGRADE_UNAVAILABLE"}
			balance -= 500 * (level + 1)
			m["upgrades"] = level + 1
			m["skin"] = "finish_%d" % (level + 1)
			summary = {"upgrade":m.upgrades,"skin":m.skin}
		_:
			return {"ok":false,"error_code":"COMMAND_UNSUPPORTED"}
	mstate[machine_id] = m
	wallet["gold"] = balance
	draft["machines"] = mstate
	draft["wallet"] = wallet
	draft["bonus_queue"] = rounds
	draft["action_queue"] = actions
	draft["jackpot_pools"] = pools
	mstate["_jackpot_tickets"] = tickets
	mstate["_selection"] = selection
	return {"ok":true,"state":draft,"events":events,"display_summary":summary}

## Slot controls can state the threshold and grant without duplicating either.
static func gold_recovery_view(state: Dictionary) -> Dictionary:
	var progress: Dictionary = state.get("progression", {})
	var base_stake := _base_stake(_active_world_number(progress))
	var balance := int(state.get("wallet", {}).get("gold", 10000))
	return _gold_reserve(base_stake, balance)

static func _active_world_number(progress: Dictionary) -> int:
	return clampi(int(str(progress.get("current_world_id", progress.get("world_id", "world_01"))).get_slice("_", 1)), 1, 40)

static func _base_stake(world_num: int) -> int:
	@warning_ignore("integer_division")
	return 100 * (1 + (world_num - 1) / 5)

static func _gold_reserve(base_stake: int, balance: int) -> Dictionary:
	return {"threshold_gold":base_stake, "gold":base_stake * 2, "materials":3, "available":balance < base_stake}

static func _event(cid: String, type: String, data: Dictionary) -> Dictionary:
	return {"id":cid + ":" + type,"type":type,"payload":data}

static func _credit(wallet: Dictionary, currency: String, value: int) -> void:
	wallet[currency] = clampi(int(wallet.get(currency, 0)) + value, 0, CAP)

static func _token(actions: Array, id: String, type: String, world_id: String) -> void:
	actions.append({"id":id,"type":type,"source":id,"world_id":world_id,"claimed":false})

static func _tokens(actions: Array, counts: Dictionary, cid: String, world_id: String) -> void:
	for type in ["attack","raid"]:
		if int(counts[type]) >= 3:
			_token(actions, cid + ":" + type, type, world_id)

static func _select_bonus(cfg: Dictionary, machine: Dictionary, rng: Object) -> Dictionary:
	var sum := 0
	for weight in machine.bonus_weights:
		sum += int(weight)
	var rolled := SlotEngine.bounded(rng, sum)
	for i in range(machine.bonus_weights.size()):
		rolled -= int(machine.bonus_weights[i])
		if rolled < 0:
			return cfg.bonuses[i]
	return cfg.bonuses[0]

static func _jackpot(cfg: Dictionary, pools: Dictionary, tickets: Array, machine_id: String, stake: int, cid: String, rng: Object, paid: bool) -> Dictionary:
	var pool := int(pools.get(machine_id, 0))
	if paid:
		pool = mini(int(cfg.jackpot_pool_cap), pool + (stake * int(cfg.jackpot_contribution_percent)) / 100)
	var offer: Dictionary = {}
	var roll := SlotEngine.bounded(rng, int(cfg.jackpot_denominator))
	for tier in cfg.jackpots:
		roll -= int(tier.weight)
		if roll < 0:
			var award := stake * int(tier.multiplier) + (pool if tier.tier == "havoc" else 0)
			offer = {"id":cid + ":jackpot","tier":tier.tier,"reward":award,"puzzle":_puzzle(str(tier.tier))}
			tickets.append(offer)
			if tier.tier == "havoc":
				pool = 0
			break
	pools[machine_id] = pool
	return offer

static func register(store: Object) -> void:
	for kind: String in ["Spin","AdvanceBonus","PlayJackpotPuzzle","ResolveJackpot","SelectMachine","SelectStake","RedeemRecovery","UpgradeMachine"]:
		store.register_handler(kind, _handle.bind(kind))
	store.register_offline("income", _offline_income)

static func _handle(state: Dictionary, payload: Dictionary, ctx: Dictionary, kind: String) -> Dictionary:
	return dispatch(state, {"id":ctx.command_id,"type":kind,"payload":payload}, ctx.rng)

## Read-only disclosure for the in-game help screen; zeros are kept explicit.
static func disclose(machine_id: String) -> Dictionary:
	var cfg := SlotEngine.read_config()
	if cfg.is_empty() or not cfg.machines.has(machine_id):
		return {}
	var machine: Dictionary = cfg.machines[machine_id]
	var choices: Array = []
	var total := 0
	for i in range(cfg.bonuses.size()):
		var weight := int(machine.bonus_weights[i])
		total += weight
		choices.append({"id":cfg.bonuses[i].id,"weight":weight})
	var tiers: Array = []
	for def in cfg.jackpots:
		tiers.append({"tier":def.tier,"numerator":def.weight,"denominator":cfg.jackpot_denominator,"multiplier":def.multiplier})
	return {"machine_id":machine_id,"version":cfg.version,"provisional":cfg.provisional,"strip_order":machine.strips,"paylines":machine.lines,"multipliers":machine.paytable,"virtual_stakes":machine.stake_multipliers,"bonus_table":choices,"bonus_weight_total":total,"bonus_trigger":"Three scatters, or fill the collection meter on Havoc Royale.","jackpot_table":tiers,"jackpots_eligible":"Paid spins and Jackpot Hunt bonus spins","progressive_pool_percent":cfg.jackpot_contribution_percent,"progressive_pool_cap":cfg.jackpot_pool_cap,"jackpot_reveal":"The exact virtual award is fixed when earned. Match the displayed sigil order or skip and collect the same award without a cost or timer.","readable_help":MachineHelp.sections(cfg, machine)}

static func _offline_income(state: Dictionary, payload: Dictionary, ctx: Dictionary) -> Dictionary:
	var progress: Dictionary = state.get("progression", {})
	var active := str(progress.get("current_world_id", progress.get("world_id", state.get("current_world_id", "world_01"))))
	var world: Dictionary = state.get("worlds", {}).get(active, {})
	var buildings: Variant = world.get("buildings", {})
	var entries: Array = buildings.values() if buildings is Dictionary else (buildings if buildings is Array else [])
	var stages := 0
	for item in entries:
		if item is Dictionary:
			stages += clampi(int(item.get("purchased_stage", item.get("stage", 0))), 0, 5)
	var watermarks: Dictionary = state.get("clock_watermarks", {})
	var grant := Income.calculate(int(payload.get("elapsed_seconds", 0)), int(watermarks.get("income_carry_s", 0)), stages)
	watermarks["income_carry_s"] = grant.carry_s
	state["clock_watermarks"] = watermarks
	state["wallet"] = Income.apply_wallet(state.get("wallet", {}), grant)
	var events: Array = []
	if int(grant.gold) > 0 or int(grant.materials) > 0:
		events.append(_event(str(ctx.get("command_id", "offline_income")) + ":" + str(payload.get("to_tick", 0)), "RewardGranted", grant))
	return {"ok":true,"events":events,"display_summary":grant}

## The order is fixed by tier, with no random draws and no effect on award.
static func _puzzle(tier: String) -> Dictionary:
	var orders := {
		"mini":["leaf","moon","star"],
		"major":["star","leaf","moon"],
		"mega":["moon","star","leaf"],
		"havoc":["star","moon","leaf"]
	}
	return {"pattern":orders.get(tier, orders.mini),"progress":0,"ready":false}

static func _ticket_index(tickets: Array, key: Variant) -> int:
	if not key is String or key == "":
		return -1
	for i in range(tickets.size()):
		if str(tickets[i].id) == key:
			return i
	return -1
