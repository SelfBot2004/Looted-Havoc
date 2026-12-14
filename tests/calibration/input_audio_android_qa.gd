extends SceneTree
var total := 0
var bad := 0
var app: Control
func _initialize() -> void: _run.call_deferred()
func yes(ok: bool, desc: String) -> void:
	total += 1
	if not ok:
		bad += 1
		push_error(desc)
func find_button(node: Node, lead: String) -> Button:
	if node is Button and node.text.begins_with(lead): return node
	for c: Node in node.get_children():
		var b := find_button(c, lead)
		if b != null: return b
	return null
func tap(lead: String) -> void:
	var b := find_button(app, lead)
	yes(b != null and not b.disabled, "Missing enabled button " + lead)
	if b == null: return
	var scroll: ScrollContainer = app.get("scroll")
	if scroll.is_ancestor_of(b):
		scroll.ensure_control_visible(b)
		await process_frame
		await process_frame
	var middle := root.get_stretch_transform() * b.get_global_rect().get_center()
	for on: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = on
		event.position = middle
		event.global_position = middle
		Input.parse_input_event(event)
		await process_frame
	await process_frame
func _run() -> void:
	root.size = Vector2i(360,780)
	var cfg := preload("res://src/core/local_settings.gd").new("user://broken-settings")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://broken-settings"))
	var f := FileAccess.open("user://broken-settings/settings.json",FileAccess.WRITE)
	f.store_string("{this is broken")
	f.close()
	yes(cfg.load_current()==cfg.DEFAULTS,"Malformed saved preferences recover")
	var mal := cfg.sanitize({"audio":{"sound":1,"music":"false"},"motion":{"reduced":0},"accessibility":{"font_scale":999,"font_pack":"bad"}})
	yes(mal.audio.sound and mal.audio.music and not mal.motion.reduced and mal.accessibility.font_scale == 1.8 and mal.accessibility.font_pack == "default","Invalid preference types and limits normalized")
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var gs := root.get_node("GameStore")
	app.call("_go","Settings")
	await process_frame
	await tap("Music:")
	yes(not gs.call("settings_snapshot").audio.music,"Pointer event toggles music")
	var music: AudioStreamPlayer = app.get("music")
	yes(music.stream_paused,"Graphical music stream paused")
	await tap("Music:")
	yes(gs.call("settings_snapshot").audio.music and not music.stream_paused and music.playing,"Pointer event resumes actual music player")
	await tap("Reduced motion:")
	yes(gs.call("settings_snapshot").motion.reduced,"Pointer updates reduced motion")
	await tap("Sound:")
	yes(not gs.call("settings_snapshot").audio.sound,"Pointer disables button feedback")
	app.call("_notify_feedback","UpgradeBuilding")
	yes(music.get("cue")==null,"Muted feedback does not create click stream")
	await tap("Sound:")
	app.call("_notify_feedback","UpgradeBuilding")
	yes(music.get("cue")!=null and music.get("cue").stream!=null,"Enabled feedback creates click WAV")
	app.call("_go","Home")
	await process_frame
	await tap("Spin")
	yes(not str(app.get_meta("shown_reels","")).is_empty(),"Spin result rendered using pointer input")
	yes(gs.call("settings_snapshot").motion.reduced,"Reduced motion persists through real spin")
	print("GRAPHICAL_INPUT_AUDIO_QA ",total-bad,"/",total)
	quit(0 if bad==0 else 1)
