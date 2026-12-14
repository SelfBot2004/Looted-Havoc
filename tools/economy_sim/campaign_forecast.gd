extends SceneTree
## I4 only. Deterministic campaign ledger forecast, NOT end-to-end campaign QA.
## godot --headless --script tools/economy_sim/campaign_forecast.gd -- 20
## Uses real A2 spin/bonus/jackpot/recovery reducers; construction is a forecast ledger.
const A2 = preload("res://src/domain/economy/slot_commands.gd")
const SlotEngine = preload("res://src/domain/slots/slot_engine.gd")
const ECONOMY_CAP := 1000000000000
const BASE_SEED := 43021
const MAX_ACTIONS_WORLD := 15000
const MIN_SEEDS := 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := clampi(int(args[0]) if not args.is_empty() else 20, MIN_SEEDS, 200)
	var action_budget := clampi(int(args[1]) if args.size() > 1 else MAX_ACTIONS_WORLD, 1, MAX_ACTIONS_WORLD)
	var config := SlotEngine.read_config()
	if config.is_empty():
		push_error("No machine definitions; forecast cannot start")
		quit(2)
		return
	var campaign := _campaign_data()
	if campaign.size() != 40:
		push_error("Expected all forty A3 worlds with matching building definitions")
		quit(2)
		return
	for policy in ["no_spin", "low_spin", "high_spin"]:
		var reports: Array = []
		for i in range(seeds):
			reports.append(_campaign(config, campaign, policy, BASE_SEED + i, action_budget))
		print(JSON.stringify(_aggregate(policy, reports, action_budget)))
	quit()

## Read the same A3 costs and completion rewards as the game.
static func _campaign_data() -> Array:
	var worlds: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/campaign.json"))
	var buildings: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings/campaign.json"))
	if not worlds is Dictionary or not buildings is Dictionary:
		return []
	var definitions: Dictionary = {}
	for b in buildings.get("buildings", []):
		definitions[str(b.id)] = b
	var result: Array = []
	for world in worlds.get("worlds", []):
		var gold := 0
		var materials := 0
		var ids: Array = world.building_ids
		if ids.size() != 5:
			return []
		for id in ids:
			if not definitions.has(id):
				return []
			var definition: Dictionary = definitions[id]
			if definition.stage_costs.size() != 5 or definition.stage_materials.size() != 5:
				return []
			for stage in range(5):
				gold += int(definition.stage_costs[stage])
				materials += int(definition.stage_materials[stage])
		result.append({"id":world.id,"gold":gold,"materials":materials,"completion_reward":world.completion_reward,"boss":world.boss_id})
	return result

static func _campaign(config: Dictionary, campaign: Array, policy: String, seed: int, action_budget: int) -> Dictionary:
	var study_rng := RandomNumberGenerator.new()
	study_rng.seed = seed
	var draft := {"wallet":{"gold":10000,"materials":50,"gems":20},"machines":{}}
	var reached: Array = []
	var actions := 0
	var coin_emission := 0
	var material_emission := 0
	var coin_sink := 0
	var material_sink := 0
	var balance_mark := 10000
	var blocker := ""
	var abstracted_bosses: Array = []
	var stake_multiplier := 1 if policy != "high_spin" else 5
	for world in range(1, 41):
		var budget: Dictionary = campaign[world - 1]
		var id := str(budget.id)
		var world_start := actions
		draft["progression"] = {"world_id":id}
		var best := "machine_classic"
		for machine_id in config.machines:
			if int(config.machines[machine_id].unlock_world) <= world and int(config.machines[machine_id].unlock_world) > int(config.machines[best].unlock_world):
				best = machine_id
		draft.machines["_selection"] = {"machine_id":best,"stake_multiplier":stake_multiplier}
		var wallet: Dictionary = draft.wallet
		while int(wallet.gold) < int(budget.gold) or int(wallet.materials) < int(budget.materials):
			if actions - world_start >= action_budget:
				blocker = "ACTION_BUDGET_EXCEEDED"
				break
			actions += 1
			var cid := "%s:%d:%d" % [id, seed, actions]
			var base := 100 * (1 + (world - 1) / 5)
			var use_spin := policy != "no_spin" and (actions % (3 if policy == "low_spin" else 5) != 0)
			use_spin = use_spin and int(wallet.gold) >= base * stake_multiplier
			# Reserve a deterministic material route. Work grants are explicit study assumptions.
			if int(wallet.materials) < int(budget.materials) and actions % 3 == 0:
				use_spin = false
			var g0 := int(wallet.gold)
			var m0 := int(wallet.materials)
			if use_spin:
				var result := A2.dispatch(draft, {"id":cid,"type":"Spin","payload":{}}, study_rng, config)
				if not result.ok:
					blocker = str(result.error_code)
					break
				coin_sink += int(result.display_summary.stake)
				draft = result.state
				for b in range(20):
					if draft.bonus_queue.is_empty():
						break
					var next := A2.dispatch(draft, {"id":cid + ":b%d" % b,"type":"AdvanceBonus","payload":{}}, study_rng, config)
					if not next.ok:
						blocker = str(next.error_code)
						break
					draft = next.state
				for ticket in draft.machines.get("_jackpot_tickets", []).duplicate():
					var jackpot := A2.dispatch(draft, {"id":str(ticket.id) + ":settle","type":"ResolveJackpot","payload":{"ticket_id":ticket.id}}, study_rng, config)
					if jackpot.ok:
						draft = jackpot.state
					else:
						blocker = str(jackpot.error_code)
						break
				draft.action_queue.clear() # Measured only as a ledger; no A4 award invented.
				coin_emission += int(draft.wallet.gold) - g0 + int(result.display_summary.stake)
			elif g0 < base:
				var recovery := A2.dispatch(draft, {"id":cid,"type":"RedeemRecovery","payload":{}}, study_rng, config)
				if not recovery.ok:
					blocker = str(recovery.error_code)
					break
				draft = recovery.state
				coin_emission += int(draft.wallet.gold) - g0
			else:
				wallet.gold = mini(ECONOMY_CAP, g0 + 2 * base)
				wallet.materials = mini(ECONOMY_CAP, m0 + 3)
				coin_emission += int(wallet.gold) - g0
			wallet = draft.wallet
			material_emission += int(wallet.materials) - m0
			balance_mark = maxi(balance_mark, int(wallet.gold))
			if not blocker.is_empty():
				break
		if not blocker.is_empty():
			break
		wallet.gold -= int(budget.gold)
		wallet.materials -= int(budget.materials)
		coin_sink += int(budget.gold)
		material_sink += int(budget.materials)
		var reward: Dictionary = budget.completion_reward
		var award_gold := mini(int(reward.get("gold",0)), ECONOMY_CAP - int(wallet.gold))
		var award_materials := mini(int(reward.get("materials",0)), ECONOMY_CAP - int(wallet.materials))
		wallet.gold += award_gold
		wallet.materials += award_materials
		coin_emission += award_gold
		material_emission += award_materials
		if budget.boss != null:
			abstracted_bosses.append(str(budget.boss))
		reached.append(actions)
	return {"seed":seed,"worlds_completed":reached.size(),"cumulative_actions":reached,"actions":actions,"blocker":blocker,"gold_emitted":coin_emission,"gold_spent":coin_sink,"materials_emitted":material_emission,"materials_spent":material_sink,"peak_balance":balance_mark,"ending_gold":draft.wallet.gold,"boss_gates_excluded":abstracted_bosses}

static func _aggregate(policy: String, reports: Array, action_budget: int) -> Dictionary:
	var worlds: Array = []
	for i in range(40):
		var milestones: Array = []
		for result in reports:
			if result.cumulative_actions.size() > i:
				milestones.append(int(result.cumulative_actions[i]))
		milestones.sort()
		worlds.append({"world":i + 1,"completed_seeds":milestones.size(),"censored_seeds":reports.size() - milestones.size(),"actions_p10":_quantile(milestones, 0.10),"actions_p50":_quantile(milestones, 0.50),"actions_p90":_quantile(milestones, 0.90)})
	var summary := {"gold_emitted":0,"gold_spent":0,"materials_emitted":0,"materials_spent":0}
	for report in reports:
		for key in summary:
			summary[key] += int(report[key])
	return {"mode":"forecast_only","strategy":policy,"action_budget_per_world":action_budget,"worlds":worlds,"ledger":summary,"runs":reports,"coverage":{"real":"A2 spin, bonus, jackpot, broke recovery reducers", "catalogue":"exact A3 stage costs, materials and world completion rewards","provisional":"hypothetical repeatable study-only work grants", "unsupported":["A3 real upgrades and unlocks", "A4 boss and raids", "A5 missions and market", "elapsed-time-to-world","prestige resets and bonuses","persistence"]}}

static func _quantile(values: Array, fraction: float) -> Variant:
	if values.is_empty():
		return null
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)]
