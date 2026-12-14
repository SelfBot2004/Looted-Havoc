extends Control
## Offline world-by-world territory diagram. Text list below the diagram is
## the accessible detail and filters; the diagram is never the only cue.

const COLOURS: Array[Color] = [
	Color("#75594d"), Color("#355a70"), Color("#4a634d"), Color("#654f79"),
	Color("#7b5732"), Color("#3d6669"), Color("#775268"), Color("#525d35"),
	Color("#42567f"), Color("#784d4f"),
]
var _occupancy: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 244.0
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

## Occupancy: world_XX => {faction_id: "faction_XX", faction_name: "Faction name"}.
## Territory assignments come from the local faction catalogue.
func configure(occupancy: Dictionary) -> void:
	_occupancy = occupancy.duplicate(true)
	queue_redraw()

func _draw() -> void:
	if size.x < 100.0 or size.y < 40.0:
		return
	var font: Font = ThemeDB.fallback_font
	var gap: float = 4.0
	var area: Rect2 = Rect2(Vector2(10.0, 22.0), Vector2(size.x - 20.0, size.y - 26.0))
	var tile: Vector2 = Vector2((area.size.x - gap * 4.0) / 5.0, (area.size.y - gap * 7.0) / 8.0)
	if font != null:
		draw_string(font, Vector2(10.0, 16.0), "Worlds 01–40 · AI faction territory", HORIZONTAL_ALIGNMENT_LEFT,
			area.size.x, 13, Color("#e9f2f1"))
	for j: int in range(40):
		@warning_ignore("integer_division")
		var chapter: int = j / 5
		var col: int = j % 5
		var id: String = "world_%02d" % (j + 1)
		var entry: Dictionary = _occupancy.get(id, {})
		var faction: String = str(entry.get("faction_id", ""))
		var fill: Color = Color("#263744")
		if not faction.is_empty():
			fill = COLOURS[posmod(faction.hash(), COLOURS.size())]
		var bounds := Rect2(area.position + Vector2(col, chapter) * (tile + Vector2.ONE * gap), tile)
		draw_rect(bounds, fill)
		if font != null:
			var code: String = faction.get_slice("_", faction.get_slice_count("_") - 1) if not faction.is_empty() else ""
			var caption: String = "%02d" % (j + 1)
			if not code.is_empty() and tile.x >= 64.0:
				caption += "  F" + code
			draw_string(font, bounds.position + Vector2(0.0, (tile.y + 10.0) * 0.5), caption,
				HORIZONTAL_ALIGNMENT_CENTER, tile.x, 13, Color("#ffffff"))
