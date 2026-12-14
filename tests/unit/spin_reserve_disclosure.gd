extends SceneTree
## Exact copy inputs vs reducer boundary; no changed grants.
const Slots := preload("res://src/domain/economy/slot_commands.gd")

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	var count := 0
	var failed := false
	for world: Array in [[1,100], [6,200], [13,300], [25,500], [40,800]]:
		for offset: int in [-1,0,1]:
			count += 1
			var balance: int = world[1] + offset
			var sample := {"progression":{"world_id":"world_%02d" % world[0]}, "wallet":{"gold":balance,"materials":50},
				"machines":{"_selection":{"machine_id":"machine_classic","stake_multiplier":10}}}
			var original: Dictionary = sample.duplicate(true)
			var advertised: Dictionary = Slots.gold_recovery_view(sample)
			var reserve := Slots.dispatch(sample, {"id":"quote", "type":"RedeemRecovery","payload":{}}, rng)
			var ok: bool = sample == original \
				and int(advertised.gold) == world[1] * 2 \
				and int(advertised.materials) == 3 \
				and int(advertised.threshold_gold) == world[1] \
				and advertised.available == (offset < 0) \
				and reserve.ok == advertised.available
			if offset < 0:
				ok = ok and int(reserve.state.wallet.gold) == balance + advertised.gold and int(reserve.state.wallet.materials) == 53
			else:
				ok = ok and reserve.error_code == "RECOVERY_NOT_NEEDED"
			if not ok:
				failed = true
				printerr("Mismatch at %s, gold %d" % [str(world), balance])
	print("SPIN_RESERVE_DISCLOSURE %s (%d boundaries)" % ["FAIL" if failed else "PASS", count])
	quit(1 if failed else 0)
