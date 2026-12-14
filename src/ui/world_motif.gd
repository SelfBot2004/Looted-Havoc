extends AudioStreamPlayer
# Quiet optional procedural music; no asset downloads or recorded audio.
const RATE := 12000
const NOTE_FRAMES := 2400
const SCALES := [[0,2,7,4,9,7,4,2],[0,3,7,5,10,7,3,5],
	[0,5,7,10,12,7,5,3],[0,4,7,9,12,11,7,4]]
var world_key := ""
var cue: AudioStreamPlayer

func configure(id: String, enabled: bool, foreground: bool) -> void:
	# Headless QA has no audible output; avoid creating dummy playback.
	if DisplayServer.get_name() == "headless":
		return
	if not enabled or not foreground:
		stream_paused = true
		return
	if id != world_key or stream == null:
		world_key = id
		stream = _score(id)
		volume_db = -30.0
		stream_paused = false
		play()
	else:
		stream_paused = false
		if not playing:
			play()

func click() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if cue == null:
		cue = AudioStreamPlayer.new()
		add_child(cue)
		cue.volume_db = -25.0
		var samples := 480
		var pcm := PackedByteArray()
		pcm.resize(samples * 2)
		for i: int in range(samples):
			var position := float(i) / float(samples)
			var amplitude := minf(position * 16.0, 1.0) * (1.0 - position)
			pcm.encode_s16(i * 2, roundi(amplitude * sin(TAU * 480.0 * float(i) / RATE) * 8191.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.data = pcm
		cue.stream = wav
	cue.play()

func _score(id: String) -> AudioStreamWAV:
	var seed := String(id).hash() % 40
	var scale: Array = SCALES[seed % SCALES.size()]
	var root_hz := 146.83 * pow(2.0, float(seed % 7) / 12.0)
	var pcm := PackedByteArray()
	var samples := NOTE_FRAMES * scale.size()
	pcm.resize(samples * 2)
	for i: int in range(samples):
		@warning_ignore("integer_division")
		var index: int = i / NOTE_FRAMES
		var local := float(i % NOTE_FRAMES) / float(NOTE_FRAMES)
		var frequency := root_hz * pow(2.0, float(scale[index]) / 12.0)
		var time := float(i % NOTE_FRAMES) / float(RATE)
		var envelope := minf(local * 22.0, 1.0) * pow(maxf(0.0, 1.0 - local), 1.7)
		var tone := sin(TAU * frequency * time) + 0.15 * sin(TAU * frequency * time * 2.0)
		pcm.encode_s16(i * 2, roundi(tone * envelope * 8191.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	wav.data = pcm
	return wav

func _exit_tree() -> void:
	if cue != null:
		cue.stop()
		cue.stream = null
	stop()
	stream = null
