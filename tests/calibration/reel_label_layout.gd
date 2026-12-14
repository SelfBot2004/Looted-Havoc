extends SceneTree
var app: Control
var failures: Array[String] = []
var columns := [
	["common","uncommon","rare"], ["premium","scatter","attack"], ["raid","wild","meter"],
	["uncommon","rare","scatter"], ["meter","uncommon","wild"]
]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var size_arg := OS.get_cmdline_user_args()
	var physical := Vector2i(360, 780)
	if size_arg.size() == 2:
		physical = Vector2i(int(size_arg[0]), int(size_arg[1]))
	root.size = physical
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	var settings: Node = root.get_node("GameStore")
	app.call("_start_playing")
	for scale: float in [1.0,1.8]:
		var update: Dictionary = settings.call("submit", {"type":"UpdateSettings", "payload":{"accessibility":{"font_scale":scale}}, "id":"layout-scale-%s" % scale,"expected_revision":settings.call("revision")})
		if not bool(update.get("ok", false)):
			failures.append("could not set text scale")
		for n: int in [3,5]:
			app.set("last_result", {"events":[{"id":"","type":"SpinResolved","payload":{"grid":columns.slice(0,n),"stake":100,"gross":0,"net":-100}}]})
			app.call("_draw")
			await process_frame
			await process_frame
			await process_frame
			var grid := _get_grid(app,n)
			if grid == null:
				push_error("grid missing n=%d" % n)
				quit(1)
				return
			var wraps := 0
			var over := 0
			var widths: Array[float] = []
			var texts: Array[String] = []
			var roles := 0
			for tile: Control in grid.get_children():
				var label := _get_label(tile)
				if label == null:
					continue
				var text_width := label.get_theme_font("font").get_string_size(label.text.replace("\n", " "), HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
				roles += int(label.has_meta("reel_role") and label.tooltip_text == str(label.get_meta("reel_role", "")).capitalize())
				wraps += int(label.get_line_count() > 1)
				over += int(text_width > label.size.x + 0.5)
				widths.append(tile.size.x)
				texts.append(label.text.replace("\n", "/"))
			if wraps != 0 or over != 0 or roles != n * 3 or widths.is_empty() or float(widths.max()) - float(widths.min()) > 2.0:
				failures.append("reels=%d scale=%s wrap=%d over=%d roles=%d" % [n, scale, wraps, over, roles])
			if not _has_caption(app, "Row 2: Uncommon, Scatter, Wild"):
				failures.append("full canonical roles missing from readout")
			print("GRID_LAYOUT ",JSON.stringify({"viewport":str(app.size),"reels":n,"scale":scale,"grid_px":grid.size.x,"tile_px_min":widths.min(),"tile_px_max":widths.max(),"overflow_n":over,"multiline_n":wraps,"labels":texts}))
	app.queue_free()
	await process_frame
	await process_frame
	for problem: String in failures:
		push_error(problem)
	print("REEL_LABEL_QA ", "PASS" if failures.is_empty() else "FAIL", " ", physical)
	quit(0 if failures.is_empty() else 1)

func _has_caption(node: Node, prefix: String) -> bool:
	if node is Label and node.text.begins_with(prefix):
		return true
	for child: Node in node.get_children():
		if _has_caption(child, prefix):
			return true
	return false

func _get_grid(node: Node, n: int) -> GridContainer:
	if node is GridContainer and node.columns == n and node.get_child_count() == n*3:
		return node
	for child: Node in node.get_children():
		var result := _get_grid(child,n)
		if result != null:
			return result
	return null

func _get_label(node: Node) -> Label:
	if node is Label:
		return node
	for child: Node in node.get_children():
		var result := _get_label(child)
		if result != null:
			return result
	return null
