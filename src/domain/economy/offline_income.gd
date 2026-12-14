extends RefCounted
## Pure capped income calculation. Caller supplies A1's accepted elapsed interval and
## persists returned carry and grant in the same offline transaction as its watermark.
const CAP := 1000000000000
const MAX_ELAPSED_S := 86400

static func calculate(elapsed_s: int, carry_s: int, purchased_stages: int) -> Dictionary:
	if elapsed_s <= 0 or purchased_stages <= 0:
		return {"gold":0,"materials":0,"carry_s":clampi(carry_s, 0, 3599),"credited_seconds":0}
	var credited := mini(elapsed_s, MAX_ELAPSED_S)
	var total := mini(MAX_ELAPSED_S, credited + clampi(carry_s, 0, 3599))
	var hours: int = total / 3600
	var stages := clampi(purchased_stages, 0, 25)
	return {"gold":hours * (25 + 5 * stages),"materials":hours * (stages / 5),"carry_s":total % 3600,"credited_seconds":credited}

static func apply_wallet(wallet: Dictionary, grant: Dictionary) -> Dictionary:
	var updated := wallet.duplicate(true)
	for key in ["gold", "materials"]:
		var old := clampi(int(wallet.get(key, 0)), 0, CAP)
		updated[key] = old + clampi(int(grant.get(key, 0)), 0, CAP - old)
	return updated
