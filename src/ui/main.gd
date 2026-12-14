extends Control
const Typefaces = preload("res://src/presentation/typeface_catalog.gd")
const Kit = preload("res://src/presentation/illustrated_ui_kit.gd")
const ArtQA = preload("res://src/presentation/qa_calibration.gd")
const GitHubUpdate = preload("res://src/presentation/github_update.gd")
const ANDROID_BUILD_CODE := 1 # Keep this equal to version/code in the Android export preset.
var update_request: HTTPRequest
# Presentation only: the UI never changes wallet or game state directly.

const PAGES := ["Home", "World", "Rivals", "Collection", "Missions"]
const MORE := ["Map", "Research", "Boss", "Clans", "Leaderboards", "Market",
	"Profile", "Settings", "Save and recovery", "Diagnostics", "Help"]
const INK := Color("#182439")
const CARD := Color("#293b54")
const MINT := Color("#b6efd3")
const CREAM := Color("#fff5df")
const AMBER := Color("#ffd29b")
const SHELL_RULE := Color("#56647a")
const NAV_SURFACE := Color("#27374e")
const NAV_MUTED := Color("#e8e9e6")
const NAV_SELECTED := Color("#eec77a")
const NAV_SELECTED_INK := Color("#24334c")
const NAV_FONT_SIZE := 32.0
const NAV_TEXT_GUTTER := 20.0
var store_node: Node
var domain_bindings: RefCounted
var viewport_shell: MarginContainer
var world_backdrop: TextureRect
var shell_divider: ColorRect
var body: VBoxContainer
var scroll: ScrollContainer
var nav: GridContainer
var balance: Label
var hud: HFlowContainer
var notice: Label
var notice_row: HBoxContainer
var notice_icon: TextureRect
var heading: Label
var brand: Label
var _font_id := ""
var _original_theme: Theme
var _title_face: Font

var page := "Home"
var page_history: Array[String] = []
var positions: Dictionary = {}
var boot_status: Dictionary = {}
var ready_to_play := false
var sequence := 0
var session_nonce := ""
var review_dialog: ConfirmationDialog
var _confirm_previous_focus: WeakRef
var last_result: Dictionary = {}
var auto_remaining := 0
var auto_generation := 0
var started := false
var catchup_cancelled := false
var automation_pending := false
var app_foreground := true
var catchup_in_progress := false
var picker_pending := false
var tutorial_step := 0
var offline_changes: Dictionary = {}
var music: AudioStreamPlayer
const WorldMotif = preload("res://src/ui/world_motif.gd")

func _ready() -> void:
	_original_theme = theme
	session_nonce = "%d-%d" % [Time.get_ticks_usec(), randi()]
	_construct()
	music = WorldMotif.new()
	add_child(music)
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	store_node = get_node_or_null("/root/GameStore")
	if store_node == null:
		_status("Local game storage is unavailable.")
		_draw()
		return
	_register_domains()
	var bootstrap_path := "res://src/game_bootstrap.gd"
	if ResourceLoader.exists(bootstrap_path):
		var bootstrap: Script = load(bootstrap_path)
		var modules: Dictionary = bootstrap.call("register_all", store_node)
		if domain_bindings != null:
			domain_bindings.call("install", modules)
	boot_status = store_node.call("boot")
	ready_to_play = bool(boot_status.get("ok", false)) and str(boot_status.get("status", "")) != "CORRUPT"
	if not ready_to_play:
		page = "Save and recovery"
	elif str(boot_status.get("status", "")) == "NEW":
		var creation: Dictionary = store_node.call("new_game")
		ready_to_play = bool(creation.get("ok", false))
		page = "Welcome" if ready_to_play else "Save and recovery"
	elif store_node.has_method("catch_up"):
		page = "Checking local progress"
		_draw()
		await _catch_up()
		var settings: Dictionary = store_node.call("settings_snapshot")
		page = "Home" if bool(_section(settings, "tutorial").get("completed", false)) else "Welcome"
	_draw()
	started = true
	if store_node.has_signal("committed"):
		store_node.connect("committed", _schedule_automation)

func _catch_up() -> void:
	var previous_remaining := -1
	var totals := {"gold": 0, "gems": 0, "materials": 0, "damage": 0, "shields": 0}
	for chunk in range(24):
		if catchup_cancelled:
			_status("Offline catch-up paused. Your latest completed interval is saved.")
			return
		await get_tree().process_frame
		if catchup_cancelled:
			continue
		var previous_wallet := _section(_snapshot(), "wallet")
		var result: Dictionary = store_node.call("catch_up")
		if not bool(result.get("ok", false)):
			_status("Could not finish offline catch-up. Saved progress is still available.")
			return
		var current_wallet := _section(_snapshot(), "wallet")
		for key: String in ["gold", "gems", "materials"]:
			totals[key] = int(totals[key]) + int(current_wallet.get(key, 0)) - int(previous_wallet.get(key, 0))
		var summary: Variant = result.get("display_summary", {})
		if summary is Dictionary:
			var ai: Dictionary = _section(_section(summary, "sources"), "bots")
			totals["damage"] += int(ai.get("offline_damage", 0))
			totals["shields"] += int(bool(ai.get("shield_absorbed", false)))
		if totals.values().any(func(amount: Variant) -> bool: return int(amount) != 0):
			offline_changes = totals.duplicate()
		var remaining := int(summary.get("remaining_seconds", 0)) if summary is Dictionary else 0
		if remaining <= 0 or remaining == previous_remaining:
			return
		previous_remaining = remaining
		_status("Checking local progress: %d hours remaining" % ceili(remaining / 3600.0))

func _resume_catch_up() -> void:
	if not started or not ready_to_play or not app_foreground or catchup_in_progress or picker_pending or review_dialog.visible:
		return
	catchup_in_progress = true
	catchup_cancelled = false
	var prior_page := page
	positions[page] = scroll.scroll_vertical
	page = "Checking local progress"
	_draw()
	await _catch_up()
	page = prior_page
	catchup_in_progress = false
	_draw()

func _pause_catch_up() -> void:
	catchup_cancelled = true

func _register_domains() -> void:
	var bridge: String = "res://src/ui/domain_bindings.gd"
	if ResourceLoader.exists(bridge):
		var bindings: Script = load(bridge)
		if bindings != null and bindings.can_instantiate():
			domain_bindings = bindings.new()

func _construct() -> void:
	var bg := ColorRect.new()
	bg.color = INK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	world_backdrop = TextureRect.new()
	world_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	world_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	world_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_backdrop.visible = false
	add_child(world_backdrop)
	world_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_shell = MarginContainer.new()
	viewport_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(viewport_shell)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	viewport_shell.add_child(layout)
	brand = _label("LOOTED: HAVOC  /  OFFLINE", 14, AMBER)
	layout.add_child(brand)
	heading = _label("Home", 31, CREAM)
	layout.add_child(heading)
	balance = _label("", 15, CREAM)
	layout.add_child(balance)
	hud = HFlowContainer.new()
	hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.add_theme_constant_override("h_separation", 8)
	hud.add_theme_constant_override("v_separation", 5)
	layout.add_child(hud)
	notice_row = HBoxContainer.new()
	notice_row.add_theme_constant_override("separation", 8)
	notice_row.visible = false
	layout.add_child(notice_row)
	notice_icon = TextureRect.new()
	notice_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	notice_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	notice_icon.custom_minimum_size = Vector2(38.0, 38.0)
	notice_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	notice_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_icon.visible = false
	notice_row.add_child(notice_icon)
	notice = _label("", 16, AMBER)
	notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notice.visible = false
	notice_row.add_child(notice)
	shell_divider = ColorRect.new()
	shell_divider.color = SHELL_RULE
	shell_divider.custom_minimum_size.y = 2
	shell_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(shell_divider)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	nav = GridContainer.new()
	nav.columns = 3
	nav.add_theme_constant_override("h_separation", 8)
	nav.add_theme_constant_override("v_separation", 8)
	layout.add_child(nav)
	for item: String in PAGES + ["More"]:
		var button := _button(item, _go.bind(item))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.accessibility_name = item
		_nav_style(button, false)
		nav.add_child(button)
		button.resized.connect(_fit_nav_caption.bind(button))
	review_dialog = ConfirmationDialog.new()
	review_dialog.borderless = true
	add_child(review_dialog)
	review_dialog.canceled.connect(_cancel_confirm)
	review_dialog.close_requested.connect(_cancel_confirm)

func _nav_style(button: Button, selected: bool) -> void:
	for style: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var chip := StyleBoxFlat.new()
		chip.bg_color = NAV_SELECTED if selected else NAV_SURFACE
		chip.set_corner_radius_all(26)
		chip.set_content_margin_all(8.0)
		if style == "hover":
			chip.bg_color = chip.bg_color.lightened(0.13)
		elif style == "pressed":
			chip.bg_color = chip.bg_color.darkened(0.14)
		if style == "focus":
			chip.draw_center = false
			chip.set_border_width_all(3)
			chip.border_color = CREAM
		elif selected:
			chip.set_border_width_all(2)
			chip.border_color = Color("#ffe4aa")
			chip.shadow_color = Color(0.03, 0.08, 0.05, 0.45)
			chip.shadow_size = 4
			chip.shadow_offset = Vector2(0, 3)
		button.add_theme_stylebox_override(style, chip)
	button.add_theme_color_override("font_color", NAV_SELECTED_INK if selected else NAV_MUTED)
	button.add_theme_color_override("font_hover_color", NAV_SELECTED_INK if selected else Color.WHITE)
	button.add_theme_color_override("font_pressed_color", NAV_SELECTED_INK if selected else CREAM)
	button.add_theme_color_override("font_focus_color", NAV_SELECTED_INK if selected else CREAM)
	button.accessibility_description = "Current section" if selected else ""

func _fit_nav_caption(button: Button) -> void:
	var size_px := roundi(NAV_FONT_SIZE * _font_scale())
	if button.size.x > NAV_TEXT_GUTTER:
		var font := button.get_theme_font("font")
		var available := button.size.x - NAV_TEXT_GUTTER - (45.0 if button.icon != null else 0.0)
		var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		while width > available and size_px > 18:
			size_px -= 1
			width = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	button.add_theme_font_size_override("font_size", size_px)

func _set_world_backdrop(texture: Texture2D) -> void:
	var illustrated := texture != null
	world_backdrop.texture = texture
	world_backdrop.visible = illustrated
	if illustrated:
		world_backdrop.set_meta("calibration_key", texture.resource_path.trim_prefix(ArtQA.BASE))
	else:
		world_backdrop.remove_meta("calibration_key")
	shell_divider.modulate.a = 0.0 if illustrated else 1.0
	for label: Label in [brand, heading, notice]:
		if illustrated:
			label.add_theme_color_override("font_outline_color", Color("#101b2b"))
			label.add_theme_constant_override("outline_size", 12 if label == heading else 8)
		else:
			label.remove_theme_color_override("font_outline_color")
			label.remove_theme_constant_override("outline_size")

func _refresh_shell() -> void:
	var scale := _font_scale()
	# Scale the shell labels too; only the fixed-width tabs fit to the available cell.
	brand.add_theme_font_size_override("font_size", roundi(28.0 * scale))
	heading.add_theme_font_size_override("font_size", roundi(62.0 * scale))
	balance.add_theme_font_size_override("font_size", roundi(30.0 * scale))
	notice.add_theme_font_size_override("font_size", roundi(32.0 * scale))
	var section := "More" if page in MORE else page
	for button: Button in nav.get_children():
		_nav_style(button, button.text == section)
		button.icon = Kit.texture("nav/" + button.text.to_lower()) if scale <= 1.15 else null
		button.add_theme_constant_override("icon_max_width", 40)
		_fit_nav_caption(button)

func _apply_safe_area() -> void:
	var pad := Vector4(14, 12, 14, 12)
	if OS.has_feature("android"):
		var safe := DisplayServer.get_display_safe_area()
		var display := DisplayServer.screen_get_size()
		if display.x > 0 and display.y > 0 and safe.size.x > 0 and safe.size.y > 0:
			var view := get_viewport_rect().size
			pad.x += float(maxi(0, safe.position.x)) * view.x / float(display.x)
			pad.y += float(maxi(0, safe.position.y)) * view.y / float(display.y)
			pad.z += float(maxi(0, display.x - safe.end.x)) * view.x / float(display.x)
			pad.w += float(maxi(0, display.y - safe.end.y)) * view.y / float(display.y)
	# A viewport resize can leave already-mounted controls without a redraw.
	_refresh_touch_sizes(nav)
	_refresh_touch_sizes(body)
	if review_dialog != null and review_dialog.visible:
		_size_confirmation_actions()
	for entry: Array in [["left", pad.x], ["top", pad.y], ["right", pad.z], ["bottom", pad.w]]:
		viewport_shell.add_theme_constant_override("margin_" + str(entry[0]), roundi(float(entry[1])))

func _touch_height() -> float:
	var pixel_scale := get_viewport().get_stretch_transform().get_scale().y
	return maxf(96.0, ceilf(48.0 / pixel_scale)) if pixel_scale > 0.0 else 96.0

func _refresh_touch_sizes(branch: Node) -> void:
	if branch == null:
		return
	for child: Node in branch.get_children():
		if child is Button and (branch == nav or child.get_meta("physical_touch_minimum", false)):
			child.custom_minimum_size.y = _touch_height()
		_refresh_touch_sizes(child)

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", roundi(2.0 * float(font_size) * _font_scale()))
	label.add_theme_color_override("font_color", tint)
	return label

func _button(title: String, handler: Callable = Callable()) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = _touch_height()
	button.set_meta("physical_touch_minimum", true)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", roundi(34.0 * _font_scale()))
	for style: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color("#314861")
		if style == "hover":
			frame.bg_color = Color("#4a627c")
		elif style == "pressed":
			frame.bg_color = Color("#23354d")
		elif style == "disabled":
			frame.bg_color = Color("#25364b")
		frame.set_corner_radius_all(16)
		frame.set_content_margin_all(12.0)
		if style == "focus":
			frame.draw_center = false
			frame.set_border_width_all(3)
			frame.border_color = AMBER
		elif style != "disabled":
			frame.set_border_width_all(2)
			frame.border_color = Color("#708198")
		button.add_theme_stylebox_override(style, frame)
	button.disabled = not handler.is_valid()
	if title.begins_with("Upgrade ·") or title.begins_with("Repair ·"):
		Kit.button(button, "parchment")
	elif title.begins_with("Inspect") or title == "Search & filter" or title == "Hide filters":
		Kit.button(button, "indigo")
	if handler.is_valid():
		button.pressed.connect(handler)
	return button

func _card(title: String, content: String = "") -> VBoxContainer:
	var panel := PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = CARD
	frame.set_corner_radius_all(22)
	frame.set_border_width_all(2)
	frame.border_color = Color("#4c6079")
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame.set_content_margin(side, 14.0)
	panel.add_theme_stylebox_override("panel", frame)
	if title.ends_with(" machine") or title in ["Collection", "Looted: Havoc"] or page == "World" and body.get_child_count() == 0:
		var sculpted := Kit.skin("panels/collector_indigo", Vector2(27,26), Vector2(14,12))
		if sculpted != null:
			panel.add_theme_stylebox_override("panel", sculpted)
	body.add_child(panel)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	panel.add_child(inside)
	var card_title := _label(title, 22, CREAM)
	if _title_face != null:
		card_title.add_theme_font_override("font", _title_face)
	inside.add_child(card_title)
	if not content.is_empty():
		inside.add_child(_label(content, 16, MINT))
	return inside

func _apply_typeface() -> void:
	var settings: Dictionary = store_node.call("settings_snapshot") if store_node != null else {}
	var id := str(_section(settings, "accessibility").get("font_pack", "default"))
	if id == _font_id:
		return
	_font_id = id
	var face := Typefaces.resolve(id)
	_title_face = Typefaces.resolve(id, true)
	if face == null:
		theme = _original_theme
	else:
		var selected := _original_theme.duplicate() as Theme if _original_theme != null else Theme.new()
		selected.default_font = face
		theme = selected
	if review_dialog != null:
		review_dialog.theme = theme
	if _title_face != null:
		heading.add_theme_font_override("font", _title_face)
		brand.add_theme_font_override("font", _title_face)
	else:
		heading.remove_theme_font_override("font")
		brand.remove_theme_font_override("font")

func _font_scale() -> float:
	if store_node == null or not store_node.has_method("settings_snapshot"):
		return 1.0
	var configured: Dictionary = store_node.call("settings_snapshot")
	return clampf(float(_section(configured, "accessibility").get("font_scale", 1.0)), 0.85, 1.8)

func _status(message: String, feedback: String = "") -> void:
	notice.text = message
	notice.visible = not message.is_empty()
	notice_row.visible = notice.visible
	# The existing readable message is the source of truth; glyph is redundant.
	notice_icon.texture = Kit.texture("status/" + feedback) if notice.visible and feedback in ["info", "success", "warning"] else null
	notice_icon.visible = notice_icon.texture != null

func _go(next: String) -> void:
	if page == next:
		return
	_stop_auto()
	positions[page] = scroll.scroll_vertical
	page_history.append(page)
	if page_history.size() > 24:
		page_history.pop_front()
	page = next
	_status("")
	_draw()

func _notification(what: int) -> void:
	if not started:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		app_foreground = false
		_stop_auto()
		if music != null:
			music.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		app_foreground = true
		_sync_music(_snapshot())
		if what == NOTIFICATION_APPLICATION_RESUMED:
			_resume_catch_up.call_deferred()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()

func _back() -> void:
	if page == "Checking local progress":
		_pause_catch_up()
		return
	if review_dialog.visible:
		_cancel_confirm()
	elif not page_history.is_empty():
		positions[page] = scroll.scroll_vertical
		_stop_auto()
		var leaving_recovery := page == "Save and recovery"
		page = page_history.pop_back()
		if leaving_recovery:
			_status("")
		_draw()
	elif page != "Home":
		_go("Home")

func _snapshot() -> Dictionary:
	if store_node == null or not ready_to_play:
		return {}
	return store_node.call("snapshot")

func _section(state: Dictionary, key: String) -> Dictionary:
	var content: Variant = state.get(key)
	return content as Dictionary if content is Dictionary else {}

func _draw() -> void:
	_apply_typeface()
	var state := _snapshot()
	var wallet := _section(state, "wallet")
	_sync_music(state)
	for node: Node in body.get_children():
		body.remove_child(node)
		node.queue_free()
	heading.text = page
	_set_world_backdrop(null)
	_refresh_shell()
	nav.visible = ready_to_play and page not in ["Welcome", "Tutorial", "Checking local progress"]
	balance.text = "%s gold  ·  %s gems  ·  %s materials" % [
		wallet.get("gold", 0), wallet.get("gems", 0), wallet.get("materials", 0)]
	balance.visible = ready_to_play
	_refresh_wallet(wallet)
	if page == "Checking local progress":
		_card("Checking local progress", "Completed intervals are saved as they finish.")
		body.add_child(_button("Continue without the rest", _pause_catch_up))
	elif page == "Welcome":
		_welcome()
	elif page == "Tutorial":
		_tutorial()
	elif page == "Save and recovery":
		_recovery()
	elif not ready_to_play:
		_card("Local game not ready", "Open Save and recovery to see available options.")
		body.add_child(_button("Save and recovery", _go.bind("Save and recovery")))
	elif page == "More":
		_more_routes()
	elif page == "Help":
		_help()
	else:
		if page == "Home" and not offline_changes.is_empty():
			_offline_card()
		_domain_page(state)
	scroll.set_deferred("scroll_vertical", int(positions.get(page, 0)))

func _more_routes() -> void:
	# Supplemental decoration; route labels and the existing focusable buttons remain the affordance.
	var art := {
		"Map": "nav/world", "Research": "more/research", "Boss": "more/boss",
		"Clans": "more/clans", "Leaderboards": "mission-cues/local_leaderboard_medallion",
		"Market": "more/market", "Profile": "more/profile", "Settings": "nav/settings",
		"Save and recovery": "recovery-details/backup_shield",
		"Diagnostics": "more/diagnostics", "Help": "more/help",
	}
	for target: String in MORE:
		var route := _button(tr(target), _go.bind(target))
		route.set_meta("more_route_id", target)
		route.accessibility_name = tr(target)
		route.alignment = HORIZONTAL_ALIGNMENT_LEFT
		route.icon = Kit.texture(str(art.get(target, "")))
		if route.icon != null:
			route.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			route.expand_icon = true
			route.add_theme_constant_override("icon_max_width", 39)
			route.add_theme_constant_override("h_separation", 15)
		body.add_child(route)

func _sync_music(state: Dictionary) -> void:
	if music == null or store_node == null:
		return
	var settings: Dictionary = store_node.call("settings_snapshot")
	var progression := _section(state, "progression")
	var world_key := str(progression.get("seasonal_world_id", ""))
	if world_key.is_empty():
		world_key = str(progression.get("world_id", "world_01"))
	music.call("configure", world_key, ready_to_play and bool(_section(settings, "audio").get("music", true)), app_foreground)

func _welcome() -> void:
	ArtQA.opening(body)
	_card("Build your village. Bother the neighbours.", "Gold, gems and materials are earned in-game. Rival players are simulated AI. No accounts, purchases or cash prizes.")
	body.add_child(_button("Begin tutorial", _open_tutorial))
	body.add_child(_button("Skip tutorial and play", _start_playing))

func _open_tutorial() -> void:
	tutorial_step = 0
	_go("Tutorial")

func _tutorial() -> void:
	var steps := [
		["1 / 3 · Virtual turns", "Select a machine and a stake. The paytable shows fixed weights, and each result lists the stake, gross return and net change separately."],
		["2 / 3 · Build and repair", "Spend earned gold and materials in World. A prank can damage a building, but it never removes a purchased upgrade. Gold or material recovery is available when eligible."],
		["3 / 3 · Rivals and saves", "Use banked tokens to choose optional actions against clearly labelled AI rivals. Progress is saved locally. Back up from Save and recovery at any time."]
	]
	var row: Array = steps[tutorial_step]
	if tutorial_step == 0:
		ArtQA.add_id(body, "pet_capybara/level_1", 120.0, "Pip the capybara")
		body.add_child(_label("Pip · Your guide", 18, Color("#fff5df")))
	_card(row[0], row[1])
	body.add_child(_button("Finish tutorial" if tutorial_step == 2 else "Next", _tutorial_next))
	body.add_child(_button("Skip and play", _start_playing))

func _tutorial_next() -> void:
	if tutorial_step >= 2:
		_start_playing()
	else:
		tutorial_step += 1
		_draw()

func _start_playing() -> void:
	var result := _submit("UpdateSettings", {"tutorial": {"completed": true}})
	if not bool(result.get("ok", false)):
		return
	if page in ["Welcome", "Tutorial"]:
		# Completed onboarding is a one-way transition. Do not push the
		# welcome/tutorial screens into Home's ordinary Back history.
		page_history.clear()
		positions.erase("Welcome")
		positions.erase("Tutorial")
		page = "Home"
		_draw()
	else:
		_go("Home")

func _help() -> void:
	_card("Game updates", "Checks GitHub only on request. Android confirms installation.")
	body.add_child(_button("Check for updates", _check_game_update))
	body.add_child(_button("Open official releases", _open_official_releases))
	_card("The village loop", "Use a virtual stake, inspect the published odds, then use the resources or optional actions in your village. Shields and repairs protect progress.")
	_card("Spin results", "Gross is the amount returned. Net is gross minus stake. Quick spin and animation settings do not change outcomes.")
	_card("Local saves", "Completed actions are saved locally. Make a backup from Save and recovery before replacing a save.")
	body.add_child(_button("Back to Home", _go.bind("Home")))

func _check_game_update() -> void:
	if is_instance_valid(update_request):
		return
	update_request = HTTPRequest.new()
	update_request.timeout = 10.0
	update_request.max_redirects = 0
	update_request.body_size_limit = GitHubUpdate.MAX_RESPONSE
	add_child(update_request)
	update_request.request_completed.connect(_game_update_checked, CONNECT_ONE_SHOT)
	_status("Checking GitHub…")
	var error := update_request.request(GitHubUpdate.LATEST, ["Accept: application/vnd.github+json"])
	if error != OK:
		_game_update_checked(-1, 0, PackedStringArray(), PackedByteArray())

func _game_update_checked(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	if is_instance_valid(update_request):
		update_request.queue_free()
	update_request = null
	if page != "Help":
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_status("Could not connect to GitHub. Try again later.")
		return
	var outcome: Dictionary = GitHubUpdate.classify(code, bytes, ANDROID_BUILD_CODE)
	_status(str(outcome.get("message", "No verified update could be checked.")))

func _open_official_releases() -> void:
	if OS.shell_open(GitHubUpdate.RELEASE_PAGE) != OK:
		_status("Could not open GitHub in a browser.")

func _recovery() -> void:
	var title := "Progress is stored on this device" if ready_to_play else "Could not load progress"
	var subtitle := "Backup, inspect or restore an existing save." if ready_to_play else "A damaged save is not overwritten automatically."
	var intro := _card(title, subtitle)
	var illustration := Kit.marker("recovery-details/backup_shield" if ready_to_play else "recovery-details/recover_save_scroll", 80.0, "save-recovery")
	if illustration != null:
		intro.add_child(illustration)
	if store_node == null:
		return
	var picker_path := "res://src/core/document_picker.gd"
	if ResourceLoader.exists(picker_path):
		body.add_child(_button("Save backup file", _pick_export))
		body.add_child(_button("Open backup file", _pick_import))
	body.add_child(_button("Export save text", _export))
	var input := TextEdit.new()
	input.add_theme_font_size_override("font_size", roundi(30.0 * _font_scale()))
	input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input.custom_minimum_size.y = 130.0
	input.placeholder_text = "Paste an exported save to inspect"
	body.add_child(input)
	body.add_child(_button("Preview import", _preview_import.bind(input)))
	body.add_child(_button("Start new game", _confirm_reset))

func _pick_export() -> void:
	var result: Dictionary = store_node.call("export_save")
	var json_text := str(result.get("json", ""))
	if not bool(result.get("ok", false)) or json_text.is_empty():
		_status("No valid progress to export.", "warning")
		return
	var picker: Script = load("res://src/core/document_picker.gd")
	picker_pending = true
	if int(picker.call("pick_export", json_text, "looted-havoc-save.json", _export_finished)) != OK:
		picker_pending = false
		_status("File picker unavailable. Use the text backup instead.", "info")

func _export_finished(result: Dictionary) -> void:
	picker_pending = false
	if bool(result.get("ok", false)):
		_status("Backup saved.", "success")
	elif str(result.get("error_code", "")) != "CANCELLED":
		_status("Could not write the backup. Your in-game save was not changed.", "warning")

func _pick_import() -> void:
	var picker: Script = load("res://src/core/document_picker.gd")
	picker_pending = true
	if int(picker.call("pick_import", _import_picked)) != OK:
		picker_pending = false
		_status("File picker unavailable. Paste an exported save instead.", "info")

func _import_picked(result: Dictionary) -> void:
	picker_pending = false
	if bool(result.get("ok", false)):
		_preview_raw(str(result.get("json", "")))
	elif str(result.get("error_code", "")) != "CANCELLED":
		_status("Could not open that backup. Your current progress was not changed.", "warning")

func _export() -> void:
	var result: Dictionary = store_node.call("export_save")
	var value: String = str(result.get("json", result.get("text", "")))
	if not bool(result.get("ok", false)) or value.is_empty():
		_status("Save could not be exported.", "warning")
		return
	var field := TextEdit.new()
	field.add_theme_font_size_override("font_size", roundi(30.0 * _font_scale()))
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.text = value
	field.editable = false
	field.custom_minimum_size.y = 150.0
	body.add_child(field)
	_status("Select and copy the exported save text.", "info")

func _preview_import(input: TextEdit) -> void:
	_preview_raw(input.text)

func _preview_raw(raw: String) -> void:
	var preview: Dictionary = store_node.call("preview_import", raw)
	if not bool(preview.get("ok", false)):
		_status("Save could not be read. Your progress was not changed.", "warning")
		return
	var tick := int(preview.get("save_tick", 0))
	var date := Time.get_datetime_string_from_unix_time(tick, true) + " UTC" if tick > 0 else "Unknown date"
	var summary := "%s · %s · revision %s · %s" % [preview.get("profile", "Local player"), preview.get("world_id", ""), preview.get("revision", "unknown"), date]
	_confirm("Import save", "This replaces active progress.\n" + summary, _import_save.bind(raw))

func _import_save(raw: String) -> void:
	_finish_load(store_node.call("import_save", raw, true))

func _confirm_reset() -> void:
	_confirm("Start new game", "This replaces active progress. Export first if you want a separate copy.", _reset)

func _reset() -> void:
	_finish_load(store_node.call("new_game", true))

func _finish_load(result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		ready_to_play = true
		_go("Welcome")
	else:
		_status("Could not change saves. Your current progress was not replaced.", "warning")

func _cancel_confirm() -> void:
	# An Android Back or Escape must not leave an actionable save callback.
	for connection: Dictionary in review_dialog.confirmed.get_connections():
		review_dialog.confirmed.disconnect(connection["callable"])
	review_dialog.hide()
	_restore_confirm_focus.call_deferred()

func _restore_confirm_focus() -> void:
	if review_dialog.visible or _confirm_previous_focus == null:
		return
	var opener: Variant = _confirm_previous_focus.get_ref()
	_confirm_previous_focus = null
	if opener is Control and opener.is_visible_in_tree():
		opener.grab_focus()

func _size_confirmation_actions() -> void:
	var target := _touch_height()
	for action_button: Button in [review_dialog.get_ok_button(), review_dialog.get_cancel_button()]:
		action_button.custom_minimum_size.y = target
		# AcceptDialog uses the theme's internal action-row measurements when it
		# lays its children out. Give the normal frame its own physical floor.
		var font := action_button.get_theme_font("font")
		var face := action_button.get_theme_font_size("font_size")
		var pad := ceilf(maxf(8.0, (target - font.get_height(face)) / 2.0))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var frame := action_button.get_theme_stylebox(state).duplicate() as StyleBox
			frame.set_content_margin(SIDE_TOP, pad)
			frame.set_content_margin(SIDE_BOTTOM, pad)
			action_button.add_theme_stylebox_override(state, frame)

func _confirm(title: String, message: String, action: Callable) -> void:
	if not review_dialog.visible:
		var opener := get_viewport().gui_get_focus_owner()
		_confirm_previous_focus = weakref(opener) if opener != null else null
	for connection: Dictionary in review_dialog.confirmed.get_connections():
		review_dialog.confirmed.disconnect(connection["callable"])
	review_dialog.title = title
	review_dialog.dialog_autowrap = true
	review_dialog.dialog_text = title + "\n\n" + message
	var backdrop := Kit.skin("panels/parchment", Vector2(26,28), Vector2(24,22))
	if backdrop != null:
		review_dialog.add_theme_stylebox_override("panel", backdrop)
	var message_label := review_dialog.get_label()
	message_label.add_theme_color_override("font_color", Color("#3e261b"))
	message_label.add_theme_font_size_override("font_size", roundi(27.0 * _font_scale()))
	var ok := review_dialog.get_ok_button()
	var cancel := review_dialog.get_cancel_button()
	var destructive := title == "Start new game" or title == "Import save"
	ok.text = title if destructive else "Continue"
	for control: Button in [ok, cancel]:
		control.custom_minimum_size = Vector2(132.0, _touch_height())
		control.add_theme_font_size_override("font_size", roundi(28.0 * minf(_font_scale(), 1.35)))
		Kit.button(control, "red" if control == ok and destructive else "indigo" if control == ok else "parchment")
	_size_confirmation_actions()
	review_dialog.confirmed.connect(func() -> void:
		action.call()
		_restore_confirm_focus.call_deferred()
	, CONNECT_ONE_SHOT)
	var dialog_width := clampi(roundi(get_viewport_rect().size.x) - 62, 460, 605)
	review_dialog.popup_centered(Vector2i(dialog_width, 242))
	cancel.grab_focus()

func _domain_page(state: Dictionary) -> void:
	if domain_bindings != null and domain_bindings.call("render", self, page, state):
		return
	_card("Local content unavailable", "This screen could not read its local configuration. Your save has not changed. Try reopening the app or check Diagnostics.")
	body.add_child(_button("Open diagnostics", _go.bind("Diagnostics")))
	body.add_child(_button("Back to Home", _go.bind("Home")))

func _schedule_automation(result: Dictionary) -> void:
	if not started or not app_foreground or catchup_in_progress or automation_pending or auto_remaining > 0 or not bool(result.get("ok", false)):
		return
	automation_pending = true
	_run_automation.call_deferred()

func _run_automation() -> void:
	if app_foreground and ready_to_play and domain_bindings != null and auto_remaining == 0:
		var next: Dictionary = domain_bindings.call("automation_candidate", _snapshot())
		if next.has("type"):
			_submit(str(next["type"]), next.get("payload", {}))
	automation_pending = false

func _submit(command_type: String, payload: Dictionary = {}) -> Dictionary:
	if store_node == null or not ready_to_play:
		return {"ok": false, "error_code": "NOT_READY"}
	# The persisted ticket names the offered reward, not what actually fit in
	# the wallet. Compare committed balances only for this explicit claim.
	var jackpot_gold_before := int(_section(_snapshot(), "wallet").get("gold", 0)) if command_type == "ResolveJackpot" else 0
	sequence += 1
	var result: Dictionary = store_node.call("submit", {"id": "ui-%s-%d" % [session_nonce, sequence],
		"type": command_type, "expected_revision": int(store_node.call("revision")), "payload": payload})
	if bool(result.get("ok", false)):
		last_result = result.duplicate(true)
		var summary: Variant = result.get("display_summary", "")
		if command_type == "ResolveJackpot":
			var jackpot_gold_after := int(_section(_snapshot(), "wallet").get("gold", 0))
			var credited := maxi(0, jackpot_gold_after - jackpot_gold_before)
			_status(tr("Jackpot collected: %d gold added.") % credited if credited > 0 else tr("Jackpot collected: no gold added."), "success")
		elif command_type == "ClaimWorldCompletion":
			_status(tr("Completion reward claimed."), "success")
		else:
			_status(summary if summary is String else "")
		if not automation_pending and auto_remaining == 0:
			_notify_feedback(command_type)
	else:
		_stop_auto()
		var code := str(result.get("error_code", "INVALID_COMMAND"))
		var labels := {"INSUFFICIENT_RESOURCES": "Not enough resources.", "LOCKED_CONTENT": "This is still locked.",
			"STALE_REVISION": "Progress has changed. Review it and try again.", "SAVE_FAILED": "Could not save. Try freeing device storage.",
			"INVALID_TARGET": "That target is no longer available.", "DUPLICATE_CLAIM": "This reward was already claimed."}
		_status(str(labels.get(code, "Action could not be completed (%s)." % code)))
	positions[page] = scroll.scroll_vertical
	if command_type == "UnlockWorld" and bool(result.get("ok", false)):
		# An explicit visit replaces the previous read-only Map inspection.
		# Follow the Store's active world, including seasonal destinations.
		remove_meta("world_id")
		positions["World"] = 0
	_draw()
	return result

func _stop_auto() -> void:
	auto_remaining = 0
	auto_generation += 1

func _auto_spin() -> void:
	if auto_remaining > 0 or not ready_to_play or page != "Home":
		return
	var settings: Dictionary = store_node.call("settings_snapshot")
	auto_remaining = clampi(int(settings.get("auto_spin_batch", 10)), 1, 10)
	auto_generation += 1
	var run := auto_generation
	while run == auto_generation and auto_remaining > 0 and page == "Home":
		var snapshot := _snapshot()
		var machine_state := _section(snapshot, "machines")
		if not (snapshot.get("bonus_queue", []) as Array).is_empty() or not (machine_state.get("_jackpot_tickets", []) as Array).is_empty():
			break
		var response := _submit("Spin")
		if not response.get("ok", false):
			break
		auto_remaining -= 1
		await get_tree().create_timer(0.38, false).timeout
	if run == auto_generation:
		_stop_auto()
		_draw()

func _player_stop() -> void:
	_stop_auto()
	_draw()

func _notify_feedback(command_type: String) -> void:
	# Non-gameplay acknowledgement. No different sound for wins or losses.
	if command_type not in ["UpgradeBuilding", "RepairBuilding", "TradeCard", "EquipPet", "EquipHero"]:
		return
	var settings: Dictionary = store_node.call("settings_snapshot")
	if bool(settings.get("haptics", false)) and OS.has_feature("android"):
		Input.vibrate_handheld(20)
	if bool(_section(settings, "audio").get("sound", true)) and music != null:
		music.call("click")

func _export_diagnostics() -> void:
	var picker_path := "res://src/core/document_picker.gd"
	if not ResourceLoader.exists(picker_path):
		_status("File picker unavailable. Select and copy the diagnostic text.")
		return
	var picker: Script = load(picker_path)
	picker_pending = true
	if int(picker.call("pick_export", store_node.call("diagnostics_json"), "looted-havoc-diagnostics.json", _export_finished)) != OK:
		picker_pending = false
		_status("File picker unavailable. Select and copy the diagnostic text.")

func _offline_card() -> void:
	var card := _card("While you were away", "%+d gold · %+d gems · %+d materials · %d damage · %d blocked by shields" % [
		offline_changes["gold"], offline_changes["gems"], offline_changes["materials"], offline_changes["damage"], offline_changes["shields"]])
	if int(offline_changes["damage"]) > 0:
		card.add_child(_button("Open repairs", _go.bind("World")))
	card.add_child(_button("Dismiss", _dismiss_offline))

func _dismiss_offline() -> void:
	offline_changes.clear()
	_draw()

func _export_statistics() -> void:
	var picker_path := "res://src/core/document_picker.gd"
	if not ResourceLoader.exists(picker_path) or not store_node.has_method("stats_export_json"):
		_status("Statistics export is unavailable on this device.")
		return
	var picker: Script = load(picker_path)
	picker_pending = true
	if int(picker.call("pick_export", store_node.call("stats_export_json"), "looted-havoc-statistics.json", _export_finished)) != OK:
		picker_pending = false
		_status("Could not open the statistics file picker.")

# Strong single primary action; no animated pressure or misleading reward cues.
func _style_primary_action(button: Button) -> void:
	Kit.button(button, "green")
	button.add_theme_font_size_override("font_size", roundi(40.0 * _font_scale()))

func _refresh_wallet(wallet: Dictionary) -> void:
	for node: Node in hud.get_children():
		hud.remove_child(node)
		node.queue_free()
	var plate := Kit.skin("hud/chip_plate", Vector2(14,12), Vector2(12,4))
	hud.visible = ready_to_play and plate != null
	balance.visible = ready_to_play and not hud.visible
	if not hud.visible:
		return
	for row: Array in [["gold","coin","Gold"], ["gems","gem","Gems"], ["materials","materials","Materials"]]:
		var value := str(wallet.get(row[0], 0))
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", plate)
		panel.accessibility_name = value + " " + str(row[2])
		panel.tooltip_text = panel.accessibility_name
		hud.add_child(panel)
		var parts := HBoxContainer.new()
		parts.add_theme_constant_override("separation", 7)
		panel.add_child(parts)
		var icon := TextureRect.new()
		icon.texture = Kit.texture("hud/" + row[1])
		icon.custom_minimum_size = Vector2(29,29)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		parts.add_child(icon)
		var display := _label(value, 15, CREAM)
		display.autowrap_mode = TextServer.AUTOWRAP_OFF
		parts.add_child(display)
