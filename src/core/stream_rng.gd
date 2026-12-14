extends RefCounted
## Version 1 xorshift32. A missing/invalid stream or range fails the transaction.
## Rejection sampling accounts for xorshift's nonzero period (2^32 - 1).
const PERIOD: int = 0xffffffff
var streams: Dictionary
var failed: bool = false

func _init(candidate_streams: Dictionary) -> void:
	streams = candidate_streams

func range_int(low: int, high: int, stream: String = "slots") -> int:
	var value: int = int(streams.get(stream, 0))
	if value <= 0 or value > PERIOD or low < -PERIOD or high > PERIOD or low > high:
		failed = true
		return low
	var span: int = high - low + 1
	if span > PERIOD:
		failed = true
		return low
	var ceiling: int = PERIOD - PERIOD % span
	while true:
		value = (value ^ (value << 13)) & PERIOD
		value = (value ^ (value >> 17)) & PERIOD
		value = (value ^ (value << 5)) & PERIOD
		if value - 1 < ceiling:
			streams[stream] = value
			return low + (value - 1) % span
	return low

func weighted_index(weights: Array, stream: String = "slots") -> int:
	var total: int = 0
	for weight: Variant in weights:
		if typeof(weight) != TYPE_INT or weight < 0 or weight > PERIOD - total:
			failed = true
			return -1
		total += int(weight)
	if total == 0:
		failed = true
		return -1
	var roll: int = range_int(0, total - 1, stream)
	if failed:
		return -1
	for i: int in range(weights.size()):
		roll -= int(weights[i])
		if roll < 0:
			return i
	failed = true
	return -1
