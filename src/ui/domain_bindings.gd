extends RefCounted
const Typefaces = preload("res://src/presentation/typeface_catalog.gd")
const Kit = preload("res://src/presentation/illustrated_ui_kit.gd")
const ArtQA = preload("res://src/presentation/qa_calibration.gd")
# Presentation composition. Missing modules are explicit during parallel development.
const PATHS := {
	"world": "res://src/domain/world/world_progression.gd",
	"rivals": "res://src/domain/combat/rival_combat.gd",
	"content": "res://src/domain/collection/content_commands.gd",
	"slots": "res://src/domain/economy/slot_commands.gd"}
var modules: Dictionary = {}
var scripts: Dictionary = {}

func install(retained: Dictionary) -> void:
	modules = retained
	for key: Variant in retained:
		var value: Variant = retained[key]
		if value is Script:
			scripts[key] = value
		elif value is Object:
			scripts[key] = value.get_script()


func render(ui: Control, page: String, state: Dictionary) -> bool:
	match page:
		"Home": return _slots(ui, state)
		"World", "Map", "Research": return _world(ui, page, state)
		"Rivals", "Boss", "Clans", "Leaderboards", "Faction map": return _rivals(ui, page, state)
		"Collection", "Missions", "Market": return _content(ui, page, state)
		"Settings", "Profile", "Diagnostics": return _app(ui, page, state)
	return false

func _action(ui: Control, card: VBoxContainer, title: String, command: String,
		payload: Dictionary = {}, enabled: bool = true) -> void:
	var callback := Callable(ui, "_submit").bind(command, payload) if enabled else Callable()
	var control: Button = ui.call("_button", title, callback)
	if command in ["Spin", "AdvanceBonus"]:
		ui.call("_style_primary_action", control)
	card.add_child(control)

func _box(ui: Control, title: String, caption: String = "") -> VBoxContainer:
	return ui.call("_card", title, caption)

func _slots(ui: Control, state: Dictionary) -> bool:
	if not modules.has("slots"):
		return false
	var machines: Dictionary = state.get("machines", {})
	var selection: Dictionary = machines.get("_selection", {})
	var machine := str(selection.get("machine_id", "machine_classic"))
	var multiplier := int(selection.get("stake_multiplier", 1))
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/machines/machines_v1.json"))
	var decorative := float(ui.call("_font_scale")) < 1.55
	if decorative:
		ArtQA.home_banner(ui.get("body"), str((state.get("progression", {}) as Dictionary).get("world_id", "world_01")))
	var spin := _box(ui, "%s machine" % machine.trim_prefix("machine_").capitalize(), "Virtual stake ×%d" % multiplier)
	var world: Object = modules.get("world")
	if world != null and world.has_method("world_view"):
		var current := str((state.get("progression", {}) as Dictionary).get("world_id", "world_01"))
		var skin: Dictionary = world.call("world_view", state, current)
		var motifs := PackedStringArray(skin.get("themed_symbol_ids", []))
		if not motifs.is_empty():
			var configured := PackedStringArray(skin.get("themed_symbol_labels", []))
			var names := PackedStringArray()
			for i: int in range(motifs.size()):
				var full_name := configured[i].strip_edges() if i < configured.size() else ""
				if full_name.is_empty():
					var parts := motifs[i].split("_", false, 2)
					full_name = parts[2] if parts.size() == 3 else motifs[i]
				names.append(tr(full_name).capitalize())
			var motif_text := "%s motifs · %s" % [skin.get("name", current), " / ".join(names)] if decorative else "Motifs · " + " / ".join(names)
			spin.add_child(ui.call("_label", motif_text, 14, Color("#b6efd3")))
			if decorative:
				ArtQA.motifs(spin, motifs, names)
		spin.set_meta("motifs", motifs)
	var bonus: Array = state.get("bonus_queue", [])
	var spinning := int(ui.get("auto_remaining")) > 0
	# At enlarged text sizes the full narrated result can run below the fold.
	# Put the one live slot action above that readout, with the same callbacks.
	if not decorative:
		if spinning:
			spin.add_child(ui.call("_button", "Stop auto-spin", Callable(ui, "_player_stop")))
		elif not bonus.is_empty():
			_action(ui, spin, "Play free spin", "AdvanceBonus")
			var next_free: Button = spin.get_child(-1)
			next_free.accessibility_name = "Continue free spins"
			next_free.tooltip_text = "Continue free spins"
		else:
			_action(ui, spin, "Spin", "Spin")
	var reel_rows := PackedStringArray()
	var cap_note := ""
	var result: Dictionary = ui.get("last_result")
	for event: Variant in result.get("events", []):
		if event is Dictionary and str(event.get("type", "")) in ["SpinResolved", "BonusAdvanced", "JackpotResolved"]:
			var item: Dictionary = event.get("payload", {})
			_result_summary(ui, spin, item, decorative)
			# Older receipts don't record this delta. Don't infer it from today's balance.
			if event.get("type") == "SpinResolved" and item.get("wallet_gold_delta") is int:
				var credited := int(item.wallet_gold_delta)
				cap_note = tr("Wallet limit: %d gold added.") % credited if credited > 0 else tr("Wallet limit: no gold added.")
			var grid: Variant = item.get("grid", [])
			if grid is Array and not grid.is_empty():
				reel_rows.append_array(_reels(ui, spin, grid, str(event.get("id", ""))))
	if decorative or spinning or not bonus.is_empty():
		_action(ui, spin, "Spin", "Spin", {}, bonus.is_empty() and not spinning)
	if decorative or not spinning:
		spin.add_child(ui.call("_button", "Stop auto-spin" if spinning else "Auto-spin (up to 10 turns)", Callable(ui, "_player_stop") if spinning else Callable(ui, "_auto_spin") if bonus.is_empty() else Callable()))
	if decorative and not bonus.is_empty():
		_action(ui, spin, "Continue free spins", "AdvanceBonus")
	# Keep result detail below the next action, even when the wallet hit its cap.
	if not cap_note.is_empty():
		spin.add_child(ui.call("_label", cap_note, 15, Color("#fff5df")))
	# Keep the full readable transcript, but don't put it ahead of the next action.
	for caption: String in reel_rows:
		spin.add_child(ui.call("_label", caption, 13, Color("#fff5df")))
	var controls := _box(ui, "Machine options", "Change your virtual stake or recover resources.")
	var reserve: Dictionary = scripts["slots"].call("gold_recovery_view", state)
	_action(ui, controls, "Spin reserve", "RedeemRecovery")
	controls.add_child(ui.call("_label",
		"Under %d gold? Claim %d gold and up to %d materials at no cost. This restores your base stake, not necessarily enough to build." % [
			reserve.threshold_gold, reserve.gold, reserve.materials,
		], 16, Color("#fff5df")))
	_action(ui, controls, "Recover materials", "RedeemRecovery", {"resource": "materials"})
	_action(ui, controls, "Upgrade machine", "UpgradeMachine", {"machine_id": machine})
	for multiplier_option: int in [1, 2, 5, 10]:
		_action(ui, controls, "Virtual stake ×%d" % multiplier_option, "SelectStake", {"multiplier": multiplier_option}, not spinning and bonus.is_empty())
	var tickets: Variant = machines.get("_jackpot_tickets", [])
	if tickets is Array:
		for t: Variant in tickets:
			if t is Dictionary and t.has("id"):
				var ticket_id := str(t["id"])
				var puzzle: Dictionary = t.get("puzzle", {})
				var earned := _box(ui, "%s jackpot" % str(t.get("tier", "Virtual")).capitalize(),
					"Virtual reward: %s gold. The award is already fixed." % t.get("reward", "—"))
				if not puzzle.is_empty() and not bool(puzzle.get("ready", false)):
					earned.add_child(ui.call("_label", "Repeat %s · %s matched" % [" / ".join(PackedStringArray(puzzle.get("pattern", []))), puzzle.get("progress", 0)], 16, Color("#fff5df")))
					for sigil: String in ["leaf", "moon", "star"]:
						_action(ui, earned, sigil.capitalize(), "PlayJackpotPuzzle", {"ticket_id": ticket_id, "sigil": sigil})
				_action(ui, earned, "Skip and collect" if not puzzle.is_empty() and not bool(puzzle.get("ready", false)) else "Collect jackpot", "ResolveJackpot", {"ticket_id": ticket_id})
	var options: Variant = config.get("machines", []) if config is Dictionary else config
	var disclosure: Dictionary = scripts["slots"].call("disclose", machine)
	_machine_rules(ui, disclosure, machine)
	var details := _box(ui, "Machines", "The result is committed independently of its presentation.")
	if options is Dictionary:
		var world_id := str((state.get("progression", {}) as Dictionary).get("world_id", "world_01"))
		var world_num := maxi(1, int(world_id.get_slice("_", 1)))
		for id: String in options:
			var item: Dictionary = options[id]
			var gate := int(item.get("unlock_world", 1))
			var label := id.trim_prefix("machine_").capitalize()
			if gate > world_num:
				label += " · unlocks in world %d" % gate
			_action(ui, details, label, "SelectMachine", {"machine_id": id}, not spinning and bonus.is_empty() and gate <= world_num)
	return true

func _machine_rules(ui: Control, disclosure: Dictionary, machine: String) -> void:
	var card := _box(ui, tr("Fixed odds and paylines"), tr("Read this machine’s virtual payout rules, bonus chances, and reel order. These do not change based on how you play."))
	var sections: Array = disclosure.get("readable_help", [])
	if sections.is_empty():
		card.add_child(ui.call("_label", tr("Rules are unavailable for this machine."), 16, Color("#fff5df")))
		return
	var title_open := tr("Hide rules and odds")
	var title_closed := tr("Show rules and odds")
	var expanded := str(ui.get_meta("open_machine_rules", "")) == machine
	var toggle: Button = ui.call("_button", title_open if expanded else title_closed, Callable())
	toggle.disabled = false
	toggle.custom_minimum_size.y = _settings_target(ui)
	card.add_child(toggle)
	var listing := VBoxContainer.new()
	listing.visible = expanded
	listing.add_theme_constant_override("separation", 12)
	card.add_child(listing)
	for section: Dictionary in sections:
		var heading: Label = ui.call("_label", tr(str(section.get("title", ""))), 19, Color("#fff5df"))
		var display := ui.get("_title_face") as Font
		if display != null:
			heading.add_theme_font_override("font", display)
		listing.add_child(heading)
		for line: String in section.get("lines", PackedStringArray()):
			listing.add_child(ui.call("_label", tr(line), 15, Color("#d5e8df")))
	toggle.pressed.connect(func() -> void:
		listing.visible = not listing.visible
		ui.set_meta("open_machine_rules", machine if listing.visible else "")
		toggle.text = title_open if listing.visible else title_closed
		toggle.accessibility_name = toggle.text)

func _result_summary(ui: Control, card: VBoxContainer, item: Dictionary, compact_art: bool) -> void:
	var stake: Variant = item.get("stake", "—")
	var gross: Variant = item.get("gross", "—")
	var net: Variant = item.get("net", "—")
	if not compact_art:
		card.add_child(ui.call("_label", "Stake %s · Gross %s · Net %s" % [stake, gross, net], 18, Color("#fff5df")))
		return
	var line := HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 8)
	line.add_theme_constant_override("v_separation", 6)
	card.add_child(line)
	var sign := 0
	if net is int or net is float:
		sign = 1 if net > 0 else -1 if net < 0 else 0
	var net_icon := "net-up" if sign > 0 else "net-down" if sign < 0 else "net-neutral"
	for result: Array in [["Stake", stake, "stake"], ["Gross", gross, "gross-payout"], ["Net", net, net_icon]]:
		var contents := HBoxContainer.new()
		contents.add_theme_constant_override("separation", 6)
		var chip := PanelContainer.new()
		var surface := StyleBoxFlat.new()
		surface.bg_color = Color("#20344a")
		surface.set_corner_radius_all(11)
		surface.set_content_margin_all(5)
		chip.add_theme_stylebox_override("panel", surface)
		chip.add_child(contents)
		var icon := Kit.marker("stat-cues/" + result[2], 44.0, "machine-stat-" + result[2])
		if icon != null:
			contents.add_child(icon)
		var label: Label = ui.call("_label", "%s %s" % [result[0], result[1]], 15, Color("#fff5df"))
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		contents.add_child(label)
		line.add_child(chip)

func _reels(ui: Control, card: VBoxContainer, columns: Array, event_id: String) -> PackedStringArray:
	var grid := GridContainer.new()
	grid.columns = clampi(columns.size(), 1, 5)
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	card.add_child(grid)
	var spoken := PackedStringArray()
	var tints := {"wild":Color("#e6c576"), "scatter":Color("#b5b3eb"), "raid":Color("#eca79d"), "attack":Color("#eca79d"), "meter":Color("#a7e4cc")}
	for row: int in range(3):
		var names: Array[String] = []
		for column: Variant in columns.slice(0, 5):
			var symbol := str(column[row]) if column is Array and row < column.size() else "—"
			names.append(symbol.capitalize())
			var panel := PanelContainer.new()
			var tile := StyleBoxFlat.new()
			tile.bg_color = Color("#10242e")
			tile.set_corner_radius_all(7)
			panel.add_theme_stylebox_override("panel", tile)
			var rim := Kit.skin("machine/reel_cell_rim", Vector2(12,12), Vector2(3,4), false)
			if rim != null:
				panel.add_theme_stylebox_override("panel", rim)
			panel.custom_minimum_size = Vector2(0, 68)
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(panel)
			var captions := _reel_captions(symbol)
			var label: Label = ui.call("_label", captions[0], 13, tints.get(symbol, Color("#fff5df")))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_OFF
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.set_meta("reel_role", symbol)
			label.tooltip_text = symbol.capitalize()
			panel.tooltip_text = label.tooltip_text
			label.resized.connect(_fit_reel_caption.bind(label, captions))
			var contents := VBoxContainer.new()
			panel.add_child(contents)
			var art := ArtQA.reel(symbol)
			if art != null:
				contents.add_child(art)
			contents.add_child(label)
			_fit_reel_caption.call_deferred(label, captions)
		spoken.append("Row %d: %s" % [row+1,", ".join(PackedStringArray(names))])
	var settings: Dictionary = ui.get("store_node").call("settings_snapshot")
	var motion: Dictionary = settings.get("motion", {})
	if not event_id.is_empty() and ui.get_meta("shown_reels", "") != event_id:
		ui.set_meta("shown_reels", event_id)
		if not bool(settings.get("quick_spin", false)) and not bool(motion.get("reduced", false)):
			grid.modulate.a = 0.42
			grid.create_tween().tween_property(grid, "modulate:a", 1.0, 0.22)
	return spoken


func _reel_captions(symbol: String) -> PackedStringArray:
	# Keep the motif in the machine header and the full game role in the row
	# readout. Tiles prioritise one line, without reducing the user's font scale.
	match symbol:
		"common": return PackedStringArray(["Coin", "CN", "G"])
		"uncommon": return PackedStringArray(["Silver", "SLV", "S"])
		"rare": return PackedStringArray(["Ruby", "RBY", "R"])
		"premium": return PackedStringArray(["Crown", "CRN", "C"])
		"scatter": return PackedStringArray(["Bonus", "BNS", "B"])
		"attack": return PackedStringArray(["Attack", "ATK", "A"])
		"raid": return PackedStringArray(["Raid", "RD", "D"])
		"wild": return PackedStringArray(["Wild", "WLD", "W"])
		"meter": return PackedStringArray(["Meter", "MTR", "M"])
		_: return PackedStringArray(["—"])


func _fit_reel_caption(label: Label, captions: PackedStringArray) -> void:
	if not is_instance_valid(label) or not label.is_inside_tree() or label.size.x <= 4.0:
		return
	var font := label.get_theme_font("font")
	var font_px := label.get_theme_font_size("font_size")
	for caption: String in captions:
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		if width <= label.size.x - 4.0:
			label.text = caption
			return
	label.text = captions[-1]


func _world(ui: Control, page: String, state: Dictionary) -> bool:
	var domain: Object = modules.get("world")
	if domain == null or not domain.has_method("world_view"):
		return false
	var progression: Dictionary = domain.call("progression_view", state)
	var world_id := str(progression.get("world_id", "world_01"))
	var active_id := str(progression.get("seasonal_world_id", ""))
	if active_id.is_empty():
		active_id = str((state.get("progression", {}) as Dictionary).get("secret_world_id", ""))
	if active_id.is_empty():
		active_id = world_id
	var selection: String = ui.get_meta("world_id", active_id)
	if page == "Map":
		var destinations: Array = (progression.get("map", []) as Array).duplicate()
		var campaign_count := destinations.size()
		destinations.append_array(progression.get("seasonal_worlds", []))
		for row_index: int in range(destinations.size()):
			var row: Variant = destinations[row_index]
			if row is Dictionary:
				var id := str(row.get("world_id", row.get("id", "")))
				var unlocked := bool(row.get("unlocked", false))
				var done := bool(row.get("completed", false))
				var current := id == world_id
				var is_campaign := row_index < campaign_count
				var ready_to_unlock := is_campaign and not unlocked and bool(row.get("can_unlock", false))
				var state_label := tr("Current world · Complete") if current and done else tr("Current world") if current else tr("Complete") if done else tr("Unlocked") if unlocked else tr("Ready to unlock") if ready_to_unlock else tr(str(row.get("unlock_reason", "Locked")))
				var title := tr(str(row.get("name", id)))
				if not is_campaign:
					state_label = tr("Seasonal · %s") % state_label
				var panel := PanelContainer.new()
				panel.set_meta("map_row_world_id", id)
				panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var base_style := StyleBoxFlat.new()
				base_style.bg_color = Color("#33465b") if current else Color("#293d50")
				base_style.border_color = Color("#c49d66") if current else Color("#52606b")
				base_style.set_corner_radius_all(15)
				base_style.set_border_width_all(2)
				base_style.set_content_margin_all(14)
				panel.add_theme_stylebox_override("panel", base_style)
				var map_body: VBoxContainer = ui.get("body")
				map_body.add_child(panel)
				var inside := VBoxContainer.new()
				panel.add_child(inside)
				var row_content := HBoxContainer.new()
				row_content.add_theme_constant_override("separation", 14)
				inside.add_child(row_content)
				var thumb := ArtQA.art_tile(id + "/map", 62.0, title)
				if thumb == null and is_campaign:
					thumb = _fallback_world_emblem(id)
				if thumb != null:
					thumb.custom_minimum_size.x = 62.0
					thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					row_content.add_child(thumb)
				var words := VBoxContainer.new()
				words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				words.add_theme_constant_override("separation", 3)
				row_content.add_child(words)
				var name_label: Label = ui.call("_label", title, 20, Color("#fff1d5"))
				words.add_child(name_label)
				var live := HBoxContainer.new()
				live.add_theme_constant_override("separation", 8)
				words.add_child(live)
				var icon_name := "map_pin_current" if current else "map_world_complete" if done else "map_pin_unselected" if unlocked or ready_to_unlock else "map_pin_locked"
				var state_pin := Kit.marker("world-map/" + icon_name, 32.0, icon_name)
				if state_pin != null:
					state_pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					live.add_child(state_pin)
				var caption: Label = ui.call("_label", state_label, 14, Color("#d1d8d1"))
				caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				live.add_child(caption)
				var inspect: Button = ui.call("_button", tr("Inspect"), _inspect_world.bind(ui, id))
				inspect.accessibility_name = tr("Inspect %s") % title
				inspect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				inspect.add_theme_constant_override("outline_size", 0)
				var pixel_scale := ui.get_viewport().get_stretch_transform().get_scale()
				if pixel_scale.y > 0.0 and pixel_scale.x > 0.0:
					inspect.custom_minimum_size.y = maxf(96.0, ceilf(48.0 / pixel_scale.y))
					inspect.custom_minimum_size.x = maxf(ceilf(48.0 / pixel_scale.x),
						inspect.get_theme_font("font").get_string_size(inspect.text, HORIZONTAL_ALIGNMENT_LEFT, -1, inspect.get_theme_font_size("font_size")).x + 24.0)
				for style: String in ["normal", "hover", "pressed", "focus"]:
					var matte := StyleBoxFlat.new()
					matte.bg_color = Color("#47545a") if style == "hover" else Color("#29333e") if style == "pressed" else Color("#38464e")
					matte.border_color = Color("#f6d99a") if style == "focus" else Color("#7d817c")
					matte.set_border_width_all(3 if style == "focus" else 2)
					matte.set_corner_radius_all(12)
					matte.set_content_margin_all(10)
					if style == "focus":
						matte.draw_center = false
					inspect.add_theme_stylebox_override(style, matte)
				for style: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
					inspect.add_theme_color_override(style, Color("#fff2d8"))
				if float(ui.call("_font_scale")) >= 1.45:
					inside.add_theme_constant_override("separation", 8)
					inspect.size_flags_horizontal = Control.SIZE_SHRINK_END
					inside.add_child(inspect)
				else:
					row_content.add_child(inspect)
				if bool(row.get("can_visit", false)):
					_action(ui, inside, "Open seasonal world", "UnlockWorld", {"world_id": id})
					var visit := inside.get_child(inside.get_child_count() - 1) as Button
					if visit != null and pixel_scale.y > 0.0:
						visit.custom_minimum_size.y = maxf(96.0, ceilf(48.0 / pixel_scale.y))
		return true
	if page == "Research":
		var research: Dictionary = progression.get("research", {})
		var automation: Dictionary = progression.get("automation", {})
		_automation_controls(ui, automation)
		for research_branch: Dictionary in research.get("branches", []):
			_box(ui, str(research_branch.get("name", research_branch.get("id", ""))))
			for row: Dictionary in research_branch.get("nodes", []):
				var id := str(row.get("id", ""))
				var caption := "%s gold · %s materials" % [row.get("gold", 0), row.get("materials", 0)]
				var card := _box(ui, str(row.get("name", id)), caption)
				if bool(row.get("completed", false)):
					card.add_child(ui.call("_label", "Completed", 16, Color("#fff5df")))
				else:
					var queued := (research.get("queue", []) as Array).has(id)
					_action(ui, card, "Remove from queue" if queued else "Queue priority", "SelectResearch", {"node_id": id, "cancel": queued})
					_action(ui, card, "Buy research", "CompleteResearch", {"node_id": id}, bool(row.get("unlocked", false)))
		return true
	var view: Dictionary = domain.call("world_view", state, selection)
	var title := tr(str(view.get("name", selection)))
	var purchased := 0
	var plots: Array = view.get("buildings", [])
	for row: Dictionary in plots:
		purchased += clampi(int(row.get("purchased_stage", 0)), 0, 5)
	var world := _box(ui, title)
	var headline := world.get_child(0) as Label
	headline.add_theme_font_size_override("font_size", roundi(34.0 * float(ui.call("_font_scale"))))
	headline.accessibility_name = title
	var progress := tr("%d / %d upgrades") % [purchased, plots.size() * 5]
	if plots.is_empty():
		progress = tr("Level %s") % progression.get("level", 1)
	var progress_label: Label = ui.call("_label", progress, 14, Color("#c4dbd0"))
	world.add_child(progress_label)
	var overlay_wanted := selection == active_id and float(ui.call("_font_scale")) < 1.45
	var backdrop := ArtQA.world_backdrop(selection) if selection == active_id else null
	var illustrated_board := ArtQA.world(world, view, true, overlay_wanted, backdrop != null)
	if illustrated_board and backdrop != null:
		ui.call("_set_world_backdrop", backdrop)
		var panel := world.get_parent() as PanelContainer
		var old_style := panel.get_theme_stylebox("panel")
		var clear := StyleBoxEmpty.new()
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			clear.set_content_margin(side, old_style.get_margin(side))
		panel.add_theme_stylebox_override("panel", clear)
		if not overlay_wanted:
			for label: Label in [headline, progress_label]:
				label.add_theme_color_override("font_outline_color", Color("#101b2b"))
				label.add_theme_constant_override("outline_size", 9)
	var actions: Container = world
	var scenic := overlay_wanted and illustrated_board
	if scenic:
		var canvas: Control = world.get_child(world.get_child_count() - 1)
		# Keep the scenic bottom action pocket visible on shorter portrait ratios.
		# Use the laid-out scroll height in logical units and reserve panel breathing room.
		var scroll: ScrollContainer = ui.get("scroll")
		var available := floorf(scroll.size.y) - 24.0
		if available >= 780.0 and available < canvas.custom_minimum_size.y:
			canvas.custom_minimum_size.y = available
		actions = _settlement_overlay(canvas, world, headline, progress_label)
	var board_path := "res://src/presentation/settlement_board.gd"
	if not illustrated_board and ResourceLoader.exists(board_path):
		var script: Script = load(board_path)
		var board: Control = script.new()
		if board != null:
			var settings: Dictionary = ui.get("store_node").call("settings_snapshot")
			var recent: Dictionary = {}
			var last: Dictionary = ui.get("last_result")
			for event: Variant in last.get("events", []):
				if event is Dictionary and str(event.get("type", "")) in ["BuildingUpgraded", "BuildingRepaired", "BuildingDamaged", "WorldCompleted"]:
					recent = event
			world.add_child(board)
			board.call("configure", view, recent, bool((settings.get("motion", {}) as Dictionary).get("reduced", false)))
	var completed_award := bool(view.get("completed_once", false)) and not bool(view.get("completion_claimed", false))
	if selection != active_id:
		var status := str(view.get("unlock_reason", ""))
		if status.is_empty():
			status = tr("Previewing this world.") if view.get("can_unlock", false) else tr("This world is not available yet.")
		world.add_child(ui.call("_label", tr(status), 16, Color("#fff5df")))
		if view.get("can_unlock", false):
			var entry_label := tr("Visit world") if view.get("unlocked", false) else tr("Unlock world")
			var visit: Button = ui.call("_button", entry_label, Callable(ui, "_submit").bind("UnlockWorld", {"world_id": selection}))
			ui.call("_style_primary_action", visit)
			world.add_child(visit)
			world.add_child(ui.call("_button", tr("Back to current world"), _show_current_world.bind(ui)))
		else:
			var back_button: Button = ui.call("_button", tr("Back to current world"), _show_current_world.bind(ui))
			ui.call("_style_primary_action", back_button)
			world.add_child(back_button)
		if completed_award:
			_action(ui, world, tr("Claim completion reward"), "ClaimWorldCompletion", {"world_id": selection})
	elif completed_award:
		var claim: Button = ui.call("_button", tr("Claim reward"), Callable(ui, "_submit").bind("ClaimWorldCompletion", {"world_id": selection}))
		claim.accessibility_name = tr("Claim completion reward")
		claim.tooltip_text = claim.accessibility_name
		ui.call("_style_primary_action", claim)
		claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(claim)
	elif not plots.is_empty():
		var see_buildings: Button = ui.call("_button", tr("View buildings"), _jump_to_world_buildings.bind(ui))
		ui.call("_style_primary_action", see_buildings)
		see_buildings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(see_buildings)
	# Show a real chapter finale entry, even before the player is eligible.
	# Combat commands remain guarded in the existing boss panel and store.
	var chapter_boss: Variant = view.get("boss_id")
	if scripts.has("rivals") and chapter_boss is String and not String(chapter_boss).is_empty():
		var encounters: Dictionary = scripts["rivals"].call("encounters")
		for encounter: Dictionary in encounters.get("bosses", []):
			if encounter.get("id") != chapter_boss or encounter.get("world_id") != selection:
				continue
			var boss_name := tr(str(encounter.get("name", "Chapter boss")))
			var boss_status: Dictionary = view.get("boss_state", {})
			var chapter_status := tr("Cleared") if boss_status.get("cleared", false) else tr("Ready to challenge") if view.get("completed_once", false) else tr("Complete all buildings to unlock")
			var chapter := _box(ui, boss_name, chapter_status)
			ArtQA.add_id(chapter, String(chapter_boss) + "/portrait", 152.0, boss_name)
			chapter.add_child(ui.call("_button", tr("View chapter boss"), _open_chapter_boss.bind(ui, selection)))
			break
	var details_open := str(ui.get_meta("world_details_open", "")) == selection
	var details_label := tr("Hide details") if details_open else tr("Details") if scenic else tr("World details")
	var details_button: Button = ui.call("_button", details_label, _world_details_toggle.bind(ui, "" if details_open else selection))
	details_button.accessibility_name = tr("Hide world details") if details_open else tr("World details")
	if scenic:
		var font := details_button.get_theme_font("font")
		var font_size := details_button.get_theme_font_size("font_size")
		var scale := absf(ui.get_viewport().get_stretch_transform().get_scale().x)
		details_button.custom_minimum_size.x = maxf(ceilf(48.0 / maxf(scale, 0.05)),
			ceilf(font.get_string_size(details_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 28.0)
	actions.add_child(details_button)
	var details := VBoxContainer.new()
	details.visible = details_open
	details.set_meta("settlement_details", true)
	world.add_child(details)
	details.add_child(ui.call("_label", tr("Level %s · XP %s") % [progression.get("level", 1), progression.get("xp", 0)], 14, Color("#d4e7d9")))
	ArtQA.add_id(details, str(view.get("enemy_id", "")), 94.0, str(view.get("enemy_label", "Local AI rivals")).capitalize())
	if scripts.has("rivals"):
		var protection: Dictionary = scripts["rivals"].call("shield_view", state)
		details.add_child(ui.call("_label", "Shields %s / %s" % [protection.get("charges", 0), protection.get("capacity", 1)], 16, Color("#fff5df")))
		_action(ui, details, "Replenish shield · 2 materials", "ReplenishShield", {}, int(protection.get("charges", 0)) < int(protection.get("capacity", 1)))
		_action(ui, details, "Upgrade shield capacity", "UpgradeShield", {}, int(protection.get("purchased_capacity", 1)) < 5)
	var chest: Dictionary = progression.get("milestone_chests", {})
	if bool(chest.get("available", false)):
		_action(ui, details, "Claim milestone chest", "ClaimProgressMilestone", {"level": chest.get("next_level", 0)})
	var prestige: Dictionary = progression.get("prestige", {})
	if bool(prestige.get("available", false)):
		var detail := "Keeps %s. Resets %s." % [", ".join(PackedStringArray(prestige.get("retains", []))), ", ".join(PackedStringArray(prestige.get("resets", [])))]
		details.add_child(ui.call("_button", "Preview prestige", Callable(ui, "_confirm").bind("Prestige", detail, Callable(ui, "_submit").bind("Prestige", {"confirmed": true}))))
	for building: Variant in view.get("buildings", []):
		if building is Dictionary:
			var payload := {"world_id": selection, "building_id": str(building["id"])}
			var stage := int(building.get("purchased_stage", 0))
			var damage := int(building.get("damage", 0))
			var card := _box(ui, str(building["name"]), "%s · Stage %d/5 · Damage %d/2" % ["■".repeat(stage) + "□".repeat(5-stage), stage, damage])
			card.get_parent().set_meta("settlement_building", true)
			if not illustrated_board and str(view.get("secret_world_id", "")).is_empty() and stage > 0:
				ArtQA.add_id(card, "%s/stage_%d" % [building["id"], stage], 114.0, str(building["name"]))
			if stage >= 5:
				card.add_child(ui.call("_label", tr("Fully upgraded"), 16, Color("#b6efd3")))
			elif damage > 0:
				card.add_child(ui.call("_label", tr("Repair before upgrading"), 16, Color("#ffd29b")))
			else:
				var next_stage := stage + 1
				var material_count := int(building.get("next_materials", 0))
				var material_cost := tr_n("%d material", "%d materials", material_count) % material_count
				var cost := tr("%s gold · %s") % [building.get("next_gold", 0), material_cost]
				card.add_child(ui.call("_label", tr("Next upgrade: %s") % cost, 16, Color("#fff5df")))
				var callback := Callable(ui, "_submit").bind("UpgradeBuilding", payload) if bool(view.get("unlocked", false)) else Callable()
				var upgrade: Button = ui.call("_button", tr("Upgrade · Stage %d") % next_stage, callback)
				upgrade.accessibility_name = tr("Upgrade %s to stage %d: %s") % [tr(str(building["name"])), next_stage, cost]
				upgrade.tooltip_text = upgrade.accessibility_name
				card.add_child(upgrade)
			if damage > 0:
				_action(ui, card, "Repair · %s gold" % building.get("repair_gold", 0), "RepairBuilding", payload)
	return true

func _settlement_overlay(canvas: Control, world: VBoxContainer, headline: Label, progress: Label) -> HBoxContainer:
	# The two pockets are outside painted lots; they are not part of the sprite.
	var plaque := PanelContainer.new()
	plaque.set_meta("settlement_title_overlay", true)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(plaque)
	plaque.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	plaque.offset_left = 18
	plaque.offset_top = 18
	plaque.anchor_right = 1.0
	plaque.offset_right = -18
	var shading := StyleBoxFlat.new()
	shading.bg_color = Color(0.067, 0.103, 0.147, 0.85)
	shading.set_corner_radius_all(16)
	shading.set_content_margin_all(9)
	plaque.add_theme_stylebox_override("panel", shading)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation", 1)
	plaque.add_child(copy)
	world.remove_child(headline)
	world.remove_child(progress)
	copy.add_child(headline)
	copy.add_child(progress)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(actions)
	actions.anchor_left = 0.025
	actions.anchor_right = 0.975
	actions.anchor_top = 1.0
	actions.anchor_bottom = 1.0
	actions.offset_top = -118
	actions.offset_bottom = -18
	actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return actions

func _world_details_toggle(ui: Control, selection: String) -> void:
	var scroll: ScrollContainer = ui.get("scroll")
	var positions: Dictionary = ui.get("positions")
	positions["World"] = scroll.scroll_vertical
	ui.set_meta("world_details_open", selection)
	ui.call("_draw")
	if not selection.is_empty():
		await ui.get_tree().process_frame
		if not is_instance_valid(ui) or ui.get("page") != "World" or ui.get_meta("world_details_open","") != selection:
			return
		var body: VBoxContainer = ui.get("body")
		if body.get_child_count() == 0:
			return
		var hero: Control = body.get_child(0)
		for child: Control in hero.get_children():
			if child.get_meta("settlement_details", false) and child.visible and child.get_child_count() > 0:
				scroll.ensure_control_visible(child.get_child(0))
				break

func _jump_to_world_buildings(ui: Control) -> void:
	var body: VBoxContainer = ui.get("body")
	var scroll: ScrollContainer = ui.get("scroll")
	for child: Control in body.get_children():
		if child.get_meta("settlement_building", false):
			scroll.ensure_control_visible(child)
			return

## Decorative Map fallback only. Seasonal rows never call this helper.
func _fallback_world_emblem(id: String) -> TextureRect:
	var number := int(id.get_slice("_", 1))
	if number < 6 or number > 40 or id != "world_%02d" % number:
		return null
	var path := "res://assets/ui/world-emblems/%s.png" % id
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	var image := ResourceLoader.load(path, "Texture2D") as Texture2D
	if image == null:
		return null
	var thumb := TextureRect.new()
	thumb.texture = image
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(62, 62)
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.set_meta("map_fallback_world_id", id)
	return thumb

func _inspect_world(ui: Control, id: String) -> void:
	ui.set_meta("world_id", id)
	var page_positions: Dictionary = ui.get("positions")
	page_positions["World"] = 0
	ui.call("_go", "World")

func _show_current_world(ui: Control) -> void:
	ui.remove_meta("world_id")
	var page_positions: Dictionary = ui.get("positions")
	page_positions["World"] = 0
	ui.call("_draw")

func _open_chapter_boss(ui: Control, world_id: String) -> void:
	ui.set_meta("world_id", world_id)
	var page_positions: Dictionary = ui.get("positions")
	page_positions["Boss"] = 0
	ui.call("_go", "Boss")

func _rivals(ui: Control, page: String, state: Dictionary) -> bool:
	if not modules.has("rivals"):
		return false
	var rivals: Dictionary = state.get("bot_world", {})
	if page == "Boss":
		var id: String = ui.get_meta("world_id", str((state.get("progression", {}) as Dictionary).get("world_id", "world_01")))
		var definitions: Dictionary = scripts["rivals"].call("encounters")
		var world: Dictionary = (state.get("worlds", {}) as Dictionary).get(id, {})
		var status: Dictionary = world.get("boss_state", {})
		var matches: Array = (definitions.get("bosses", []) as Array).filter(func(row: Variant) -> bool: return row is Dictionary and row.get("world_id", "") == id)
		if matches.is_empty():
			_box(ui, "No boss in this world", "Select a chapter finale in the World map.")
			return true
		var spec: Dictionary = matches[0]
		var phases: Array = spec.get("phases", [])
		var phase := clampi(int(status.get("phase_index", 0)), 0, phases.size())
		var eligible := bool(world.get("completed_once", false)) and not bool(status.get("cleared", false)) and phase < phases.size()
		var phase_data: Dictionary = phases[phase] if eligible else {}
		var caption := "Cleared" if bool(status.get("cleared", false)) else "Complete all buildings to unlock" if not eligible else "Phase %d of %d · %s · Defence: %d" % [phase + 1, phases.size(), str(phase_data.get("kind", "")).replace("_", " ").capitalize(), int(status.get("remaining", phase_data.get("health", 0)))]
		var boss_name := tr(str(spec.get("name", "Chapter boss")))
		var card := _box(ui, boss_name, tr(caption))
		ArtQA.add_id(card, str(spec.get("id", "")) + "/full_body", 278.0, boss_name)
		if eligible:
			var prepared := int(rivals.get("boss_ready", {}).get(id, 0)) > 0
			var counters := PackedStringArray()
			for move: String in phase_data.get("allowed", []):
				counters.append("%s: %d damage" % [move.capitalize(), int(phase_data.get("damage", {}).get(move, 0))])
			card.add_child(ui.call("_label", "Counters: " + " · ".join(counters), 16, Color("#fff5df")))
			card.add_child(ui.call("_label", "Ready. Choose one counter." if prepared else "Prepare before choosing a counter.", 15, Color("#fff5df")))
			_action(ui, card, "Prepare for boss", "PrepareBoss", {"world_id": id}, not prepared)
			for move: String in phase_data.get("allowed", []):
				_action(ui, card, move.capitalize(), "ResolveBossPhase", {"world_id": id, "move": move}, prepared)
		return true
	if page == "Clans":
		for row: Variant in _rival_factions(state).get("clans", []):
			if row is Dictionary:
				var id := str(row.get("id", ""))
				_action(ui, _box(ui, str(row.get("name", id)), "%d AI members" % row.get("member_count", 0)), "Joined" if row.get("joined", false) else "Join", "JoinClan", {"clan_id": id}, not bool(row.get("joined", false)))
		return true
	if page == "Faction map":
		var map_header := _box(ui, "Faction territory", "Simulated territory is listed by current member worlds.")
		var factions: Dictionary = _rival_factions(state)
		var map_path := "res://src/presentation/faction_map.gd"
		if not factions.is_empty() and ResourceLoader.exists(map_path):
			var map_script: Script = load(map_path)
			var map: Control = map_script.new()
			map_header.add_child(map)
			map.call("configure", factions.get("territory_by_world", {}))
		for faction: Variant in factions.get("factions", []):
			if not faction is Dictionary:
				continue
			var id := str(faction.get("id", ""))
			var membership: Dictionary = faction.get("world_members", {}).duplicate()

			var title := str(faction.get("name", id))
			var card := _box(ui, title, "Worlds with members: %d" % membership.size())
			var worlds := membership.keys()
			worlds.sort()
			for world_id: Variant in worlds:
				card.add_child(ui.call("_label", "%s · %d AI rivals" % [str(world_id).replace("_", " ").capitalize(), membership[world_id]], 14, Color("#fff5df")))
			card.add_child(ui.call("_button", "View faction rivals", _filter_rivals.bind(ui, "faction_id", id)))
		return true
	if page == "Leaderboards":
		var card := _box(ui, "Local leaderboard", "All rivals are simulated AI.")
		for row: Variant in (scripts["rivals"].call("leaderboard", state) as Array).slice(0, 30):
			card.add_child(ui.call("_label", "%s · AI · Level %s" % [row.get("name", "Rival"), row.get("level", 0)], 17, Color("#fff5df")))
		return true
	var world: String = ui.get_meta("world_id", str((state.get("progression", {}) as Dictionary).get("world_id", "world_01")))
	var vault: Dictionary = scripts["rivals"].call("vault_view", state)
	var raid_busy := int(vault.get("remaining", 0)) > 0
	var tokens := _rival_action_tokens(state.get("action_queue", []), world)
	if raid_busy:
		var vault_card := _box(ui, "Raid vault", "Remaining digs: %d. No additional stake." % int(vault["remaining"]))
		for spot: int in range(6):
			_action(ui, vault_card, "Dig spot %d" % (spot + 1), "RaidDig", {"spot": spot}, not (vault.get("picked", []) as Array).has(spot))
	elif not vault.is_empty():
		# This is the vault outcome, not a claim about wallet credit at its cap.
		_box(ui, tr("Raid complete"), tr("Vault total: %d gold.") % int(vault["earned"]))
	var offset := int(ui.get_meta("rival_offset", 0))
	var filter: Dictionary = ui.get_meta("rival_filter", {})
	var filter_key := str(filter.get("key", ""))
	var can_query := _has_static(scripts["rivals"], "rival_profiles")
	if not can_query:
		return false
	var source_rows: Array = []
	if can_query:
		var query := {"current_world_id": world}
		if not filter_key.is_empty():
			query[filter_key] = filter.get("value", "")
		source_rows = scripts["rivals"].call("rival_profiles", state, query)

	var filter_names := {"world_id": "Current world", "ally_only": "My allies",
		"revenge_only": "Recent attackers", "max_level": "Levels 1 to 10", "clan_id": "My clan",
		"faction_id": "Selected faction"}
	var filters := _box(ui, tr("Find AI rivals"), tr("Showing: %s") % tr(str(filter_names.get(filter_key, "All rivals"))))
	var toggle: Button = ui.call("_button", tr("Filter rivals"), Callable())
	toggle.disabled = false
	toggle.custom_minimum_size.y = _settings_target(ui)
	filters.add_child(toggle)
	var choices := VBoxContainer.new()
	choices.visible = false
	choices.add_theme_constant_override("separation", 10)
	filters.add_child(choices)
	toggle.pressed.connect(func() -> void:
		choices.visible = not choices.visible
		toggle.text = tr("Hide rival filters") if choices.visible else tr("Filter rivals")
		toggle.accessibility_name = toggle.text)
	choices.add_child(ui.call("_button", tr("All rivals"), _filter_rivals.bind(ui, "", "")))
	choices.add_child(ui.call("_button", tr("Current world"), _filter_rivals.bind(ui, "world_id", world)))
	choices.add_child(ui.call("_button", tr("My allies"), _filter_rivals.bind(ui, "ally_only", true)))
	choices.add_child(ui.call("_button", tr("Recent attackers"), _filter_rivals.bind(ui, "revenge_only", true)))
	choices.add_child(ui.call("_button", tr("Levels 1 to 10"), _filter_rivals.bind(ui, "max_level", 10)))
	var own_clan := str(rivals.get("player_clan_id", ""))
	if not own_clan.is_empty():
		choices.add_child(ui.call("_button", tr("My clan"), _filter_rivals.bind(ui, "clan_id", own_clan)))
	choices.add_child(ui.call("_button", tr("Faction map"), Callable(ui, "_go").bind("Faction map")))
	if source_rows.is_empty():
		if filter_key.is_empty():
			_box(ui, tr("No rivals yet"), tr("Rivals are locally simulated AI."))
		else:
			var empty := _box(ui, tr("No AI rivals match"), tr("Choose a different filter or show everyone."))
			empty.add_child(ui.call("_button", tr("Show all rivals"), _filter_rivals.bind(ui, "", "")))
		return true
	var pager := _box(ui, "AI rivals", "Showing %d–%d of %d" % [offset + 1, mini(offset + 12, source_rows.size()), source_rows.size()])
	pager.add_child(ui.call("_button", "Previous", _rival_page.bind(ui, maxi(offset-12, 0)) if offset > 0 else Callable()))
	pager.add_child(ui.call("_button", "Next", _rival_page.bind(ui, offset + 12) if offset+12 < source_rows.size() else Callable()))
	for listed: Dictionary in source_rows.slice(offset, offset+12):
		var id := str(listed.get("id", ""))
		var row := listed
		if can_query:
			var exact: Array = scripts["rivals"].call("rival_profiles", state, {"bot_id": id, "current_world_id": world})
			if not exact.is_empty():
				row = exact[0]
		var card := _box(ui, "%s · AI" % row.get("name", id), "%s · Level %s · Shields %s" % [row.get("settlement", ""), row.get("level", 0), row.get("shields", 0)])
		if not str(row.get("blocked_reason", "")).is_empty():
			card.add_child(ui.call("_label", str(row["blocked_reason"]).replace("_", " ").capitalize(), 14, Color("#fff5df")))
		card.add_child(ui.call("_label", "Level %s · %s · Faction %s" % [row.get("level", 1), str(row.get("personality", "")).capitalize(), row.get("faction_id", "None")], 14, Color("#fff5df")))
		card.add_child(ui.call("_button", "View recent activity", _rival_history.bind(ui, row)))
		_action(ui, card, "Offer alliance", "AcceptAlliance", {"bot_id": str(id)}, bool(row.get("alliance_eligible", true)))
		for action: String in ["raid", "sabotage", "attack"]:
			if not tokens.has(action):
				continue
			var payload := {"token_id": tokens[action], "world_id": world, "bot_id": id}
			if action == "raid" and not raid_busy and bool(row.get("raid_eligible", false)):
				_action(ui, card, "Open raid vault", "RaidDig", payload)
			elif action == "sabotage" and bool(row.get("sabotage_eligible", false)):
				_action(ui, card, "Sabotage shield", "Sabotage", payload)
			elif action == "attack" and bool(row.get("attack_eligible", false)):
				var buildings: Variant = row.get("buildings", [])
				var options: Array = buildings.keys() if buildings is Dictionary else buildings if buildings is Array else []
				for building: Variant in options:
					if building is Dictionary and (int(building.get("purchased_stage", 0)) <= 0 or int(building.get("damage", 0)) >= 2):
						continue
					var target: Dictionary = payload.duplicate()
					target["building_id"] = str(building.get("id", "")) if building is Dictionary else str(building)
					_action(ui, card, "Prank %s" % target["building_id"], "Attack", target)
					if bool(row.get("revenge_available", false)):
						_action(ui, card, "Revenge · %s" % target["building_id"], "Revenge", target)
					var chain: Dictionary = rivals.get("chain", {})
					if chain.get("bot_id", "") == id and chain.get("world_id", "") == world and int(chain.get("count", 3)) < 3:
						var chain_payload := target.duplicate()
						chain_payload.merge({"chain_id": chain.get("id", ""), "confirm_chain": true})
						card.add_child(ui.call("_button", "Confirm next chain action", Callable(ui, "_confirm").bind("Use another attack token", "Only one action will be committed.", Callable(ui, "_submit").bind("Attack", chain_payload))))
	return true

# Keep the earliest spendable token of each kind. A token may be unbound, but
# a token earned in another world must stay in the queue for that world.
static func _rival_action_tokens(queue: Array, world: String) -> Dictionary:
	var available := {}
	for token: Variant in queue:
		if not token is Dictionary or bool(token.get("claimed", false)):
			continue
		var kind := str(token.get("type", ""))
		if kind not in ["attack", "raid", "sabotage"] or available.has(kind):
			continue
		var id := str(token.get("id", ""))
		var token_world := str(token.get("world_id", ""))
		if not id.is_empty() and (token_world.is_empty() or token_world == world):
			available[kind] = id
	return available

func _rival_page(ui: Control, offset: int) -> void:
	ui.set_meta("rival_offset", offset)
	ui.call("_draw")

func _content(ui: Control, page: String, state: Dictionary) -> bool:
	var module: Object = modules.get("content")
	if module == null:
		return false
	var filter: Dictionary = ui.get_meta("collection_filter", {})
	var query := str(filter.get("query", "")).strip_edges().to_lower()
	var view: Dictionary = scripts["content"].call("mission_view", state, int(Time.get_unix_time_from_system())) if page == "Missions" else scripts["content"].call("collection_view", state, filter)
	var card := _box(ui, "Mission log" if page == "Missions" else page, "Offline · virtual resources only")
	if page == "Collection":
		_collection_controls(ui, card, filter)
	if page == "Missions":
		_mission_cue(card, "task_medallion")
		_action(ui, card, "Start treasure hunt", "StartTreasure", {}, bool(view.get("can_start_treasure", false)))
		var bulk: Dictionary = view.get("inbox_bulk", {})
		if bool(bulk.get("claimable", false)):
			var grant := _box(ui, "Banked rewards", "%s ready · total %s" % [bulk.get("count", 0), bulk.get("reward", {})])
			_mission_cue(grant, "banked_reward_cue")
			_action(ui, grant, "Claim all deterministic grants", "ClaimReward", {"all": true})
		var tournament: Dictionary = view.get("tournament_board", {})
		if not tournament.is_empty():
			var board := _box(ui, "Weekly local tournament", "Objective score %s / %s · window %s" % [tournament.get("score", 0), tournament.get("target", 0), tournament.get("cycle_id", "")])
			_mission_cue(board, "local_leaderboard_medallion")
			_action(ui, board, "Claim tournament award", "ClaimTournament", {"cycle_id": tournament.get("cycle_id", "")}, bool(tournament.get("claimable", false)))
			for row: Dictionary in (tournament.get("rankings", []) as Array).slice(0, 12):
				board.add_child(ui.call("_label", "%s%s · %s" % [row.get("id", ""), " · AI" if row.get("ai", false) else "", row.get("score", 0)], 15, Color("#fff5df")))
	if view.is_empty():
		card.add_child(ui.call("_label", "Nothing to show yet.", 17, Color("#fff5df")))
	for key: Variant in view:
		if page == "Market" and key != "market":
			continue
		if page == "Collection" and key not in ["items", "sets", "trade_offers"]:
			continue
		var group: Variant = view[key]
		var rows: Array = group.values() if group is Dictionary else group if group is Array else []
		if page == "Collection" and key == "items":
			if rows.is_empty():
				var empty := _box(ui, "No matching items", "Try a different search or clear the filters.")
				if not bool(ui.get_meta("collection_controls_open", false)):
					empty.add_child(ui.call("_button", "Clear filters", _clear_filter.bind(ui)))
				var sketch := Kit.marker("collection/no_matches", 98.0, "collection-no-matches")
				if sketch != null:
					sketch.custom_minimum_size.y = 78.0 if float(ui.call("_font_scale")) >= 1.55 else 98.0
					empty.add_child(sketch)
			var offset := clampi(int(ui.get_meta("item_offset", 0)), 0, maxi(0, rows.size() - 1))
			if rows.size() > 24:
				_collection_pager(ui, offset, rows.size())
			rows = rows.slice(offset, offset + 24)
		var visible_rows := 0
		for row: Variant in rows:
			if not row is Dictionary:
				continue
			var id := str(row.get("item_id", row.get("id", "")))
			var name := str(row.get("name", row.get("title", row.get("cycle_id", id))))
			if page == "Collection" and not query.is_empty() and not name.to_lower().contains(query):
				continue
			if name.is_empty() or visible_rows >= 40:
				continue
			visible_rows += 1
			var info := str(row.get("description", row.get("rarity", "")))
			if page == "Collection" and id == "pet_robot":
				info = "Rare pet · Materials bonus not active in this build."
			var owned := int(row.get("quantity", row.get("count", row.get("owned", 0))))
			var kind := str(row.get("type", key)).to_lower()
			var item := _box(ui, name, info)
			if page in ["Collection", "Market"] and not id.is_empty():
				var art_id := "pet_capybara/level_1" if id == "pet_capybara" else id
				if kind == "card":
					var card_art := ArtQA.tile("items/" + art_id + ".png", 0.0, name)
					if card_art != null:
						Kit.framed_card(item, card_art, str(row.get("rarity", "common")))
				else:
					ArtQA.add_id(item, art_id, 86.0, name)
			if page == "Missions":
				match str(key):
					"missions", "mission_history":
						item.add_child(ui.call("_label", "%s / %s" % [row.get("progress", 0), row.get("target", 0)], 16, Color("#fff5df")))
						if row.has("cycle_id") and not bool(row.get("claimed", false)) and int(row.get("progress", 0)) >= int(row.get("target", 1)):
							_action(ui, item, "Claim", "ClaimMission", {"id": id, "cycle_id": row["cycle_id"]})
					"inbox":
						item.add_child(ui.call("_label", "Reward: %s" % str(row.get("reward", {})), 15, Color("#fff5df")))
						_action(ui, item, "Claim reward", "ClaimReward", {"id": id}, bool(row.get("claimable", false)))
					"seasons":
						_action(ui, item, "Begin seasonal challenge", "StartSeason", {"id": id}, bool(row.get("can_start", false)))
					"season_attempts":
						item.add_child(ui.call("_label", "Progress %s / %s" % [row.get("progress", 0), row.get("target", 0)], 15, Color("#fff5df")))
						_action(ui, item, "Claim seasonal reward", "ClaimSeason", {"id": row.get("season_id", id), "attempt_id": row.get("attempt_id", id)}, bool(row.get("claimable", false)))
					"tournament_history":
						_action(ui, item, "Claim tournament award", "ClaimTournament", {"cycle_id": row.get("cycle_id", "")}, bool(row.get("claimable", false)))
					"treasure_hunts":
						_mission_cue(item, "treasure_hunt_pin")
						for spot in range(6):
							_action(ui, item, "Dig spot %d" % (spot + 1), "DigTreasure", {"cycle_id": row.get("cycle_id", ""), "spot": spot}, int(row.get("remaining", 0)) > 0 and not (row.get("dug", []) as Array).has(spot))
						_action(ui, item, "Claim treasure", "ClaimTreasure", {"cycle_id": row.get("cycle_id", "")}, bool(row.get("claimable", false)))
			elif page == "Market" and row.has("cost"):
				_action(ui, item, "Buy · %s %s" % [row["cost"], row.get("currency", "gold")], "BuyVirtualItem", {"item_id": id}, bool(row.get("affordable", false)))
			elif page == "Collection":
				match kind:
					"pet", "hero":
						_companion_actions(ui, item, id, kind, owned, row.get("upgrade_quote", {}))
					"card", "cards":
						_action(ui, item, "Recycle one duplicate", "RecycleCard", {"item_id": id, "quantity": 1}, owned > 1)
					"avatar", "decoration", "machine_skin", "title", "cosmetics":
						_action(ui, item, "Equip", "EquipCosmetic", {"item_id": id}, owned > 0)
					"sets", "card_sets":
						_action(ui, item, "Claim set reward", "ClaimCollection", {"set_id": id}, not bool(row.get("claimed", false)) and int(row.get("owned", 0)) == (row.get("cards", []) as Array).size())
					"trade_offers":
						item.add_child(ui.call("_label", str(row.get("exchange", row.get("terms", ""))), 16, Color("#fff5df")))
						item.add_child(ui.call("_button", "Review exchange", Callable(ui, "_confirm").bind("Confirm virtual trade", str(row.get("exchange", {})), Callable(ui, "_submit").bind("TradeCard", {"offer_id": id})) if bool(row.get("can_accept", false)) else Callable()))
	return true

func _companion_actions(ui: Control, card: VBoxContainer, id: String, kind: String, owned: int, quote: Dictionary) -> void:
	var is_pet := kind == "pet"
	var status := tr("Not owned")
	if owned > 0:
		var level := int(quote.get("level", 1))
		if quote.get("error_code") == "LOCKED_CONTENT":
			status = tr("Level %s · Max level") % level
		elif quote.has("cost"):
			var resource := tr("Pet XP") if is_pet else tr("Hero shards")
			status = tr("Level %s · %s/%s %s") % [level, quote["available"], quote["cost"], resource]
	card.add_child(ui.call("_label", status, 15, Color("#fff5df")))
	_action(ui, card, tr("Equip pet") if is_pet else tr("Equip hero"), "EquipPet" if is_pet else "EquipHero", {"item_id":id}, owned > 0)
	_action(ui, card, tr("Upgrade pet") if is_pet else tr("Upgrade hero"), "UpgradePet" if is_pet else "UpgradeHero", {"item_id":id}, str(quote.get("error_code", "INVALID_TARGET")).is_empty())

const COLLECTION_TYPES := ["", "card", "pet", "hero", "avatar", "decoration", "machine_skin", "title", "trophy"]
const COLLECTION_SORTS := ["name", "rarity", "world", "owned"]

func _collection_pager(ui: Control, offset: int, total: int) -> void:
	var pager := _box(ui, "Items", "%d–%d of %d" % [offset + 1, mini(offset + 24, total), total])
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	pager.add_child(actions)
	var scale := ui.get_viewport().get_stretch_transform().get_scale().y
	var height := maxf(96.0, ceilf(48.0 / scale)) if scale > 0.0 else 96.0
	var previous: Button = ui.call("_button", "Previous", _items_page.bind(ui, maxi(0, offset - 24)) if offset > 0 else Callable())
	var next: Button = ui.call("_button", "Next", _items_page.bind(ui, offset + 24) if offset + 24 < total else Callable())
	previous.accessibility_name = "Previous items"
	next.accessibility_name = "Next items"
	for button: Button in [previous, next]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = height
		actions.add_child(button)

func _collection_controls(ui: Control, card: VBoxContainer, filter: Dictionary) -> void:
	var expanded := bool(ui.get_meta("collection_controls_open", false))
	var category := str(filter.get("type", "")).capitalize()
	if category.is_empty():
		category = "All categories"
	var summary := "%s · %s" % [category, "Owned only" if filter.get("owned_only", false) else "All items"]
	if not str(filter.get("query", "")).is_empty():
		summary += " · “%s”" % str(filter["query"])
	card.add_child(ui.call("_label", summary, 14, Color("#b6efd3")))
	card.add_child(ui.call("_button", "Hide filters" if expanded else "Search & filter",
		_collection_filters_visible.bind(ui, not expanded)))
	if not expanded:
		return
	var find := LineEdit.new()
	find.placeholder_text = "Search item names"
	find.custom_minimum_size.y = 72
	find.add_theme_font_size_override("font_size", roundi(32.0 * float(ui.call("_font_scale"))))
	find.text = str(ui.get_meta("collection_query_draft", filter.get("query", "")))
	find.text_changed.connect(func(value: String) -> void: ui.set_meta("collection_query_draft", value))
	find.text_submitted.connect(func(_value: String) -> void: _set_filter(ui, find))
	card.add_child(find)
	card.add_child(ui.call("_button", "Apply filter", _set_filter.bind(ui, find)))
	card.add_child(ui.call("_label", "Category", 14, Color("#b6efd3")))
	_add_filter_choice(ui, card, COLLECTION_TYPES, str(filter.get("type", "")), _type_filter, "Category")
	card.add_child(ui.call("_label", "Sort by", 14, Color("#b6efd3")))
	_add_filter_choice(ui, card, COLLECTION_SORTS, str(filter.get("sort", "name")), _sort_filter, "Sort by")
	var owned := CheckButton.new()
	owned.text = "Owned only"
	owned.custom_minimum_size.y = 72
	owned.add_theme_font_size_override("font_size", roundi(32.0 * float(ui.call("_font_scale"))))
	owned.button_pressed = bool(filter.get("owned_only", false))
	owned.toggled.connect(func(_value: bool) -> void: _toggle_owned(ui))
	card.add_child(owned)
	card.add_child(ui.call("_button", "Clear filters", _clear_filter.bind(ui)))

func _add_filter_choice(ui: Control, parent: VBoxContainer, values: Array, selected: String, apply_choice: Callable, caption: String) -> void:
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = 72
	choice.fit_to_longest_item = false
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var font_size := roundi(32.0 * float(ui.call("_font_scale")))
	choice.add_theme_font_size_override("font_size", font_size)
	choice.get_popup().add_theme_font_size_override("font_size", font_size)
	choice.get_popup().add_theme_constant_override("v_separation", 18)
	choice.tooltip_text = caption
	for value: String in values:
		choice.add_item("All categories" if value.is_empty() else value.capitalize())
	choice.select(maxi(0, values.find(selected)))
	choice.item_selected.connect(func(index: int) -> void: apply_choice.call(ui, values[index]))
	parent.add_child(choice)

func _collection_filters_visible(ui: Control, visible: bool) -> void:
	ui.set_meta("collection_controls_open", visible)
	ui.call("_draw")

func _set_filter(ui: Control, input: LineEdit) -> void:
	var filter: Dictionary = ui.get_meta("collection_filter", {}).duplicate()
	filter["query"] = input.text.strip_edges()
	ui.set_meta("collection_query_draft", filter["query"])
	ui.set_meta("collection_filter", filter)
	ui.set_meta("item_offset", 0)
	ui.call("_draw")

func _sort_filter(ui: Control, sort: String) -> void:
	var filter: Dictionary = ui.get_meta("collection_filter", {}).duplicate()
	filter["sort"] = sort
	ui.set_meta("collection_filter", filter)
	ui.set_meta("item_offset", 0)
	ui.call("_draw")

func _toggle_owned(ui: Control) -> void:
	var filter: Dictionary = ui.get_meta("collection_filter", {}).duplicate()
	filter["owned_only"] = not bool(filter.get("owned_only", false))
	ui.set_meta("collection_filter", filter)
	ui.set_meta("item_offset", 0)
	ui.call("_draw")

func _clear_filter(ui: Control) -> void:
	if ui.has_meta("collection_query_draft"):
		ui.remove_meta("collection_query_draft")
	ui.set_meta("collection_filter", {})
	ui.set_meta("item_offset", 0)
	ui.call("_draw")

func _mission_cue(card: VBoxContainer, cue: String) -> void:
	var image := Kit.texture("mission-cues/" + cue)
	if image == null or card.get_child_count() == 0 or not card.get_child(0) is Label:
		return
	var label: Label = card.get_child(0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	card.move_child(row, 0)
	var icon := TextureRect.new()
	icon.texture = image
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(48,48)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_meta("mission_cue", cue)
	row.add_child(icon)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.reparent(row, false)

func _app(ui: Control, page: String, state: Dictionary) -> bool:
	var card := _box(ui, "Display and readability" if page == "Settings" else page, "Local only. No accounts or telemetry.")
	if page == "Profile":
		var profile: Dictionary = state.get("profile", {})
		var service: Node = ui.get("store_node")
		if service.has_method("stats_snapshot"):
			var metrics: Dictionary = service.call("stats_snapshot")
			for group: Array in [
				["Machine totals", ["paid_spins", "bonus_turns", "gold_staked", "spin_gold_gross", "spin_gold_net", "jackpots_claimed", "jackpot_gold"]],
				["Settlement totals", ["buildings_upgraded", "buildings_repaired", "worlds_completed", "seasonal_worlds_completed", "boss_clears", "prestiges"]],
				["Rivals and rewards", ["attacks", "sabotages", "raids_completed", "raid_gold", "offline_gold", "offline_materials", "missions_completed", "cards_traded"]]]:
				var stats := _box(ui, group[0], "Lifetime committed totals")
				for key: String in group[1]:
					stats.add_child(ui.call("_label", "%s: %s" % [key.capitalize(), metrics.get(key, 0)], 16, Color("#fff5df")))
			if bool(metrics.get("ledger_capped", false)):
				card.add_child(ui.call("_label", "One or more totals reached their storage cap.", 16, Color("#fff5df")))
			var export_stats: Button = ui.call("_button", "Export stats", Callable(ui, "_export_statistics"))
			export_stats.accessibility_name = "Export lifetime statistics"
			export_stats.tooltip_text = "Export lifetime statistics"
			card.add_child(export_stats)
		var equipment: Dictionary = (state.get("collections", {}) as Dictionary).get("equipped", {})
		var picked := _box(ui, "Equipped appearance")
		for slot: Variant in equipment:
			var id := str(equipment[slot])
			if not id.is_empty():
				picked.add_child(ui.call("_label", "%s: %s" % [str(slot).capitalize(), id.replace("_", " ").capitalize()], 16, Color("#fff5df")))
		if equipment.is_empty():
			picked.add_child(ui.call("_label", "Default appearance. Equip earned cosmetics in Collection.", 16, Color("#fff5df")))
		var name_input := LineEdit.new()
		name_input.add_theme_font_size_override("font_size", roundi(30.0 * float(ui.call("_font_scale"))))
		name_input.text = str(profile.get("display_name", ""))
		name_input.placeholder_text = "Optional local name"
		name_input.max_length = 24
		name_input.custom_minimum_size.y = 96
		card.add_child(name_input)
		card.add_child(ui.call("_button", "Save local profile", _save_profile.bind(ui, name_input, str(profile.get("avatar_id", "")))))
		var history: Array = state.get("history", [])
		for row: Variant in history.slice(maxi(0, history.size() - 15)):
			if row is Dictionary:
				card.add_child(ui.call("_label", str(row.get("type", row.get("summary", "Completed action"))).capitalize(), 16, Color("#fff5df")))
	elif page == "Diagnostics":
		var service: Node = ui.get("store_node")
		card.add_child(ui.call("_label", "Revision %s · QA execution deferred" % service.call("revision"), 17, Color("#fff5df")))
		if service.has_method("diagnostics_json"):
			var diagnostic := TextEdit.new()
			diagnostic.add_theme_font_size_override("font_size", roundi(30.0 * float(ui.call("_font_scale"))))
			diagnostic.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			diagnostic.text = service.call("diagnostics_json")
			diagnostic.editable = false
			diagnostic.custom_minimum_size.y = 120
			card.add_child(diagnostic)
			card.add_child(ui.call("_button", "Save diagnostic file", Callable(ui, "_export_diagnostics")))
	else:
		var service: Node = ui.get("store_node")
		var settings: Dictionary = service.call("settings_snapshot")
		var audio: Dictionary = settings.get("audio", {})
		var motion: Dictionary = settings.get("motion", {})
		var access: Dictionary = settings.get("accessibility", {})
		var font := float(access.get("font_scale", 1.0))
		_settings_command(ui, card, "Text size: %d%%" % roundi(font * 100.0), {"accessibility": {"font_scale": 1.0 if font >= 1.5 else 1.3 if font >= 1.0 and font < 1.3 else 1.6}})
		card.add_child(ui.call("_label", "Typeface", 17, Color("#fff5df")))
		var font_menu := OptionButton.new()
		font_menu.accessibility_name = "Typeface"
		font_menu.fit_to_longest_item = false
		font_menu.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		font_menu.custom_minimum_size.y = _settings_target(ui, 112.0)
		font_menu.add_theme_font_size_override("font_size", roundi(31.0 * font))
		font_menu.get_popup().add_theme_font_size_override("font_size", roundi(31.0 * font))
		font_menu.get_popup().add_theme_constant_override("v_separation", roundi(18.0 * font))
		var arrow := Kit.texture("selectors/dropdown_chevron")
		if arrow != null:
			font_menu.add_theme_icon_override("arrow", arrow)
		var titles := ["Game default", "Nunito", "Figtree", "Atkinson Next"]
		for index: int in range(Typefaces.PACKS.size()):
			var pack: Dictionary = Typefaces.PACKS[index]
			font_menu.add_item(titles[index])
			font_menu.set_item_metadata(index, pack["id"])
			font_menu.get_popup().set_item_tooltip(index, str(pack["title"]))
			if pack["id"] == access.get("font_pack", "default"):
				font_menu.select(index)
				font_menu.accessibility_description = "Selected: " + str(pack["title"])
				font_menu.tooltip_text = font_menu.accessibility_description
		font_menu.item_selected.connect(func(index: int) -> void:
			ui.call("_submit", "UpdateSettings", {"accessibility":{"font_pack":str(font_menu.get_item_metadata(index))}}))
		card.add_child(font_menu)
		var preferences := _box(ui, "Sound and interaction")
		for row: Array in [["quick_spin", "Quick spin"], ["haptics", "Vibration"]]:
			var item: String = row[0]
			var before := bool(settings.get(item, false))
			_setting_toggle(ui, preferences, str(row[1]), before, {item: not before})
		for item: String in ["sound", "music"]:
			var enabled := bool(audio.get(item, true))
			_setting_toggle(ui, preferences, item.capitalize(), enabled, {"audio": {item: not enabled}})
		var reduced := bool(motion.get("reduced", false))
		_setting_toggle(ui, preferences, "Reduced motion", reduced, {"motion": {"reduced": not reduced}})
		var performance := _box(ui, "Performance")
		var fps := int(settings.get("fps", 60))
		_settings_command(ui, performance, "Frame cap: %d FPS" % fps, {"fps": 30 if fps == 60 else 60})
		var batch := int(settings.get("auto_spin_batch", 10))
		_settings_command(ui, performance, "Auto-spin limit: %d" % batch, {"auto_spin_batch": 1 if batch >= 10 else 5 if batch < 5 else 10})
		var replay: Button = ui.call("_button", "Replay tutorial", Callable(ui, "_open_tutorial"))
		_settings_row(ui, replay)
		performance.add_child(replay)
	return true

func _settings_target(ui: Control, logical_minimum: float = 96.0) -> float:
	var pixel_scale := ui.get_viewport().get_stretch_transform().get_scale().y
	return maxf(logical_minimum, ceilf(48.0 / pixel_scale)) if pixel_scale > 0.0 else logical_minimum

func _settings_row(ui: Control, control: Button) -> void:
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.custom_minimum_size.y = _settings_target(ui)
	control.add_theme_constant_override("h_separation", 14)
	control.accessibility_name = control.text

func _settings_command(ui: Control, card: VBoxContainer, title: String, change: Dictionary) -> void:
	var control: Button = ui.call("_button", title, Callable(ui, "_submit").bind("UpdateSettings", change))
	_settings_row(ui, control)
	card.add_child(control)

func _setting_toggle(ui: Control, card: VBoxContainer, label: String, active: bool, change: Dictionary) -> void:
	var control: Button = ui.call("_button", "%s: %s" % [label, "On" if active else "Off"], Callable(ui, "_submit").bind("UpdateSettings", change))
	control.icon = Kit.texture("settings/toggle_on" if active else "settings/toggle_off")
	control.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	control.add_theme_constant_override("icon_max_width", 50)
	_settings_row(ui, control)
	card.add_child(control)

func _automation_controls(ui: Control, settings: Dictionary) -> void:
	var panel := _box(ui, "Settlement automation", "Enabled actions run one at a time after a committed turn. Set reserves before enabling.")
	var choices: Dictionary = {}
	for entry: String in ["repairs", "research", "collection"]:
		var checkbox := CheckBox.new()
		checkbox.text = entry.capitalize()
		checkbox.custom_minimum_size.y = 96
		checkbox.add_theme_font_size_override("font_size", 34)
		checkbox.button_pressed = bool(settings.get(entry, false))
		panel.add_child(checkbox)
		choices[entry] = checkbox
	for entry: String in ["gold_floor", "materials_floor"]:
		panel.add_child(ui.call("_label", entry.capitalize(), 16, Color("#fff5df")))
		var floor_input := SpinBox.new()
		floor_input.min_value = 0
		floor_input.max_value = 1_000_000_000
		floor_input.value = float(settings.get(entry, 0))
		floor_input.custom_minimum_size.y = 96
		panel.add_child(floor_input)
		choices[entry] = floor_input
	panel.add_child(ui.call("_button", "Save automation settings", _save_automation.bind(ui, choices)))

func _save_automation(ui: Control, choices: Dictionary) -> void:
	var payload: Dictionary = {}
	for key: Variant in choices:
		var control: Control = choices[key]
		payload[key] = (control as CheckBox).button_pressed if control is CheckBox else int((control as SpinBox).value)
	ui.call("_submit", "ConfigureAutomation", payload)

func automation_candidate(state: Dictionary) -> Dictionary:
	var world: Object = modules.get("world")
	if world == null or not world.has_method("next_automation_command"):
		return {}
	var collection: Dictionary = {}
	var content_script: Script = scripts.get("content")
	if content_script != null:
		for method: Dictionary in content_script.get_script_method_list():
			if method.get("name") == "next_deterministic_collection_action":
				collection = content_script.call("next_deterministic_collection_action", state)
				break
	return world.call("next_automation_command", state, collection)

func _save_profile(ui: Control, field: LineEdit, avatar: String) -> void:
	ui.call("_submit", "CreateProfile", {"display_name": field.text.strip_edges(), "avatar_id": avatar})

func _filter_rivals(ui: Control, key: String, value: Variant) -> void:
	ui.set_meta("rival_filter", {"key": key, "value": value})
	ui.set_meta("rival_offset", 0)
	if str(ui.get("page")) == "Rivals":
		var positions: Dictionary = ui.get("positions")
		positions["Rivals"] = 0
		ui.call("_draw")
	else:
		ui.call("_go", "Rivals")

func _rival_history(ui: Control, rival: Dictionary) -> void:
	var history: Array = rival.get("history", [])
	var lines: Array[String] = []
	for row: Variant in history.slice(0, 5):
		if row is Dictionary:
			lines.append(str(row.get("kind", "Local AI action")).replace("_", " ").capitalize())
	var info := "\n".join(PackedStringArray(lines)) if not lines.is_empty() else "No recent actions."
	ui.call("_confirm", "%s · AI activity" % rival.get("name", "Rival"), info, func() -> void: pass)

func _type_filter(ui: Control, type: String) -> void:
	var filter: Dictionary = ui.get_meta("collection_filter", {}).duplicate()
	filter["type"] = type
	ui.set_meta("collection_filter", filter)
	ui.set_meta("item_offset", 0)
	ui.call("_draw")

func _items_page(ui: Control, offset: int) -> void:
	ui.set_meta("item_offset", offset)
	ui.call("_draw")

func _has_static(script: Script, method: String) -> bool:
	if script == null:
		return false
	for metadata: Dictionary in script.get_script_method_list():
		if str(metadata.get("name", "")) == method:
			return true
	return false

func _rival_factions(state: Dictionary) -> Dictionary:
	var script: Script = scripts.get("rivals")
	if _has_static(script, "faction_view"):
		return script.call("faction_view", state)
	return {}
