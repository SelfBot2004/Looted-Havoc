extends SceneTree
## I4 only. Example: godot --headless --script tools/economy_sim/simulate.gd -- 1000000 10
## Sampling only: analytic rare tier odds come from the recorded integer config.
const Engine = preload("res://src/domain/slots/slot_engine.gd")
const Economy = preload("res://src/domain/economy/slot_commands.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := clampi(int(args[0]) if args.size() > 0 else 1000000, 1, 10000000)
	var seeds := clampi(int(args[1]) if args.size() > 1 else 10, 1, 1000)
	var cfg := Engine.read_config()
	if cfg.is_empty():
		push_error("Machine config is not available")
		quit(2)
		return
	for machine_id in cfg.machines:
		var machine: Dictionary = cfg.machines[machine_id]
		var world := "world_%02d" % int(machine.unlock_world)
		var totals := {"spins":0,"gross":0,"stake":0,"bonus_payout":0,"bonus_rounds":0,"positive_net":0,"zero_gross":0,"below_stake":0,"break_even":0,"max_single_paid_payout":0,"jackpots":{}}
		for run_seed in range(seeds):
			var rng := RandomNumberGenerator.new()
			rng.seed = run_seed + 31337
			var draft := {"wallet":{"gold":500000000000},"progression":{"world_id":world},"machines":{"_selection":{"machine_id":machine_id,"stake_multiplier":1}}}
			var count: int = spins / seeds + (1 if run_seed < spins % seeds else 0)
			for i in range(count):
				var cid := "s%d_%d" % [run_seed,i]
				var paid := Economy.dispatch(draft, {"id":cid,"type":"Spin","payload":{}}, rng)
				if not paid.ok:
					push_error("Reducer failed: " + str(paid))
					quit(3)
					return
				draft = paid.state
				var summary: Dictionary = paid.display_summary
				totals.spins += 1
				totals.gross += int(summary.gross)
				totals.stake += int(summary.stake)
				totals.max_single_paid_payout = maxi(int(totals.max_single_paid_payout), int(summary.gross))
				if int(summary.net) > 0:
					totals.positive_net += 1
				elif int(summary.net) == 0:
					totals.break_even += 1
				elif int(summary.gross) == 0:
					totals.zero_gross += 1
				else:
					totals.below_stake += 1
				if not draft.bonus_queue.is_empty():
					totals.bonus_rounds += 1
					for j in range(20):
						if draft.bonus_queue.is_empty():
							break
						var bonus := Economy.dispatch(draft, {"id":cid + "_b%d" % j,"type":"AdvanceBonus","payload":{}}, rng)
						if not bonus.ok:
							push_error("Bonus reducer failed: " + str(bonus))
							quit(4)
							return
						draft = bonus.state
						totals.bonus_payout += int(bonus.display_summary.gross)
				var initial_tickets: Array = draft.machines._jackpot_tickets.duplicate()
				for ticket in initial_tickets:
					var settled := Economy.dispatch(draft, {"id":str(ticket.id) + "_claim","type":"ResolveJackpot","payload":{"ticket_id":ticket.id}}, rng)
					if not settled.ok:
						push_error("Jackpot settlement failed: " + str(settled))
						quit(5)
						return
					draft = settled.state
					totals.jackpots[ticket.tier] = int(totals.jackpots.get(ticket.tier, 0)) + 1
				# Ignore combat and inventory outside this isolated economy simulation.
				draft.action_queue.clear()
		print(JSON.stringify({"machine_id":machine_id,"seed_count":seeds,"totals":totals,"jackpot_fixed_table":cfg.jackpots,"jackpot_denominator":cfg.jackpot_denominator}))
	quit()
