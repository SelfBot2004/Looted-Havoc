extends RefCounted
## Use a monotonic elapsed source in-process, a non-decreasing persisted UTC
## watermark across boots. A forged future wall clock cannot be replayed after rollback.
const OFFLINE_CAP: int = 86400
const CHUNK_SECONDS: int = 3600
var _wall_anchor: int
var _monotonic_anchor: int

func _init() -> void:
	_wall_anchor = maxi(0, int(Time.get_unix_time_from_system()))
	_monotonic_anchor = Time.get_ticks_msec()

func observed() -> int:
	@warning_ignore("integer_division")
	var elapsed: int = (Time.get_ticks_msec() - _monotonic_anchor) / 1000
	return maxi(maxi(0, int(Time.get_unix_time_from_system())), _wall_anchor + maxi(0, elapsed))

func wall_rollback(last_tick: int) -> bool:
	return observed() < last_tick
