extends Control
## Asset-free, read-only view of the five plots. The action cards remain the
## accessible way to inspect, upgrade and repair buildings.

const MOTION_EVENTS := ["BuildingUpgraded", "BuildingRepaired", "BuildingDamaged", "WorldCompleted"]
const LABEL := Color("#f6f1e5")
const SECONDARY := Color("#c1d8dc")
const EDGE := Color("#152b37")
const PALETTES: Array[Color] = [
	Color("#b98959"), Color("#9d786a"), Color("#6e9478"), Color("#9686b1"),
	Color("#6a8da3"), Color("#a39267"), Color("#698ea8"), Color("#817fa9"),
]

var _world: Dictionary = {}
var _event: String = ""
var _event_building: String = ""
var _pulse: float = 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, 218.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

func configure(world_view: Dictionary, recent_event: Dictionary = {}, reduced_motion: bool = false) -> void:
	_world = world_view.duplicate(true)
	var payload: Dictionary = recent_event.get("payload", {})
	var current_id: String = str(_world.get("id", _world.get("world_id", "")))
	if str(payload.get("world_id", current_id)) == current_id:
		_event = str(recent_event.get("type", ""))
		_event_building = str(payload.get("building_id", ""))
	queue_redraw()
	if not reduced_motion and _event in MOTION_EVENTS:
		_play_summary.call_deferred()

func _play_summary() -> void:
	if not is_inside_tree():
		return
	var tween: Tween = create_tween()
	tween.tween_method(_set_pulse, 1.0, 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _set_pulse(value: float) -> void:
	_pulse = value
	queue_redraw()

func _draw() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var number: int = int(str(_world.get("world_id", "world_01")).get_slice("_", 1))
	var chapter: int = int(_world.get("chapter", (maxi(number, 1) - 1) / 5 + 1))
	var accent: Color = PALETTES[posmod(chapter - 1, PALETTES.size())]
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#192f3e")
	panel.set_corner_radius_all(14)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(14.0, 24.0), "Settlement", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, LABEL)
		var complete: bool = bool(_world.get("completed_once", false))
		var status: String = "Complete" if complete else "5 plots"
		draw_string(font, Vector2(size.x - 105.0, 24.0), status, HORIZONTAL_ALIGNMENT_RIGHT, 91.0, 15, SECONDARY)
	var plots: Array = _world.get("buildings", [])
	var want_width: float = clampf(size.x / 3.6, 26.0, 96.0)
	var origins: Array[Vector2] = [Vector2(0.34, 0.43), Vector2(0.66, 0.43),
		Vector2(0.18, 0.75), Vector2(0.50, 0.75), Vector2(0.82, 0.75)]
	for i: int in range(5):
		var slot: Dictionary = plots[i] if i < plots.size() and plots[i] is Dictionary else {}
		_plot(size * origins[i], want_width, slot, accent, i, font)
	if _event == "WorldCompleted" and _pulse > 0.0:
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2.0, 2.0)),
			Color(0.55, 0.84, 0.69, _pulse * 0.55), false, 2.0)

func _plot(center: Vector2, width: float, slot: Dictionary, accent: Color, index: int, font: Font) -> void:
	var half: float = width * 0.47
	var lift: float = width * 0.16
	var stage: int = clampi(int(slot.get("purchased_stage", 0)), 0, 5)
	var damage: int = clampi(int(slot.get("damage", 0)), 0, 2)
	var target: bool = _event_building != "" and _event_building == str(slot.get("id", ""))
	var left := center - Vector2(half, 0.0)
	var right := center + Vector2(half, 0.0)
	var back := center - Vector2(0.0, lift)
	var front := center + Vector2(0.0, lift)
	var plot: Color = accent.darkened(0.40) if stage > 0 else accent.darkened(0.59)
	_poly([left, back, right, front], plot)
	if target and _pulse > 0.0:
		var flash := Color(1.0, 0.81, 0.58, _pulse * 0.55) if _event == "BuildingDamaged" else Color(0.75, 1.0, 0.83, _pulse * 0.48)
		_poly([left, back, right, front], flash)
	if stage > 0:
		var build_color: Color = accent.lerp(Color("#e9d9b0"), 0.19 + float(index) * 0.025)
		_block(center - Vector2(width * 0.09, width * 0.055), width * (0.30 + float(stage) * 0.045),
			width * (0.14 + float(stage) * 0.052), build_color, damage)
		if stage >= 2:
			_block(center + Vector2(width * 0.18, width * 0.025), width * 0.22,
				width * (0.11 + float(stage) * 0.017), build_color.darkened(0.09), 0)
		if stage >= 4:
			var pole := center + Vector2(-width * 0.20, -width * 0.43)
			draw_line(pole, pole + Vector2(0.0, width * 0.14), SECONDARY, 1.5, true)
			_poly([pole, pole + Vector2(width * 0.12, width * 0.026), pole + Vector2(0.0, width * 0.063)], Color("#ed805d"))
	if font != null:
		var caption: String = "%d  ·  %d/5" % [index + 1, stage]
		if damage > 0:
			caption += "  !%d" % damage
		draw_string(font, center + Vector2(-half, lift + 17.0), caption,
			HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, 13, LABEL if damage == 0 else Color("#ffd594"))

func _block(center: Vector2, width: float, height: float, tint: Color, damage: int) -> void:
	var reach := Vector2(width * 0.52, 0.0)
	var depth := Vector2(0.0, width * 0.22)
	var rise := Vector2(0.0, height)
	var left := center - reach
	var right := center + reach
	var front := center + depth
	var back := center - depth
	_poly([left, front, front - rise, left - rise], tint.darkened(0.15))
	_poly([front, right, right - rise, front - rise], tint.darkened(0.32))
	_poly([left - rise, back - rise, right - rise, front - rise], tint.lightened(0.24))
	draw_line(left - rise, front - rise, EDGE, 1.0, true)
	if damage > 0:
		var crack := front - rise * 0.85
		draw_polyline(PackedVector2Array([crack, crack + Vector2(-width * 0.13, height * 0.25),
			crack + Vector2(-width * 0.02, height * 0.40),
			crack + Vector2(-width * 0.12, height * 0.65)]), Color("#442b35"), 2.0, true)
	if damage > 1:
		draw_line(front + Vector2(0.5, -height * 0.30), right - rise * 0.55, Color("#442b35"), 1.5, true)

func _poly(points: Array, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), tint)
