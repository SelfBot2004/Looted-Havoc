extends RefCounted
## Six unique dig positions, three choices. At least four positions yield gold.

static func begin(vault_id: String, world_number: int, rng: Object) -> Dictionary:
	var base := 20 + clampi(world_number, 1, 40) * 4
	var cells: Array = [0, 0, base, base, base * 2, base * 3]
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = rng.range_int(0, i, "ai")
		var held: int = int(cells[j])
		cells[j] = cells[i]
		cells[i] = held
	return {"id": vault_id, "cells": cells, "picked": [], "remaining": 3, "earned": 0}

static func dig(vault: Dictionary, spot: int) -> Dictionary:
	var cells: Array = vault.get("cells", [])
	var picked: Array = vault.get("picked", [])
	var remaining := int(vault.get("remaining", 0))
	if cells.size() != 6 or spot < 0 or spot >= cells.size() or spot in picked or remaining < 1:
		return {"ok":false, "error_code":"INVALID_TARGET"}
	var next: Dictionary = vault.duplicate(true)
	next["picked"].append(spot)
	next["remaining"] = remaining - 1
	var gold := int(cells[spot])
	next["earned"] = int(next["earned"]) + gold
	return {"ok":true, "vault":next, "gold":gold, "completed":remaining == 1, "reveal":cells.duplicate() if remaining == 1 else []}
