extends SceneTree
var failed: Array[String] = []
var view: Control

func _initialize() -> void:
	call_deferred("_run")

func _button(node: Node, label: String) -> Button:
	if node is Button and (node as Button).text.begins_with(label):
		return node as Button
	for child: Node in node.get_children():
		var candidate := _button(child, label)
		if candidate != null:
			return candidate
	return null

func _tap(label: String) -> bool:
	var button := _button(view, label)
	if button == null or button.disabled:
		failed.append("Missing or disabled button: " + label)
		return false
	button.pressed.emit()
	return true

func _expect(condition: bool, name: String) -> void:
	if condition:
		print("A6 PASS ", name)
	else:
		failed.append(name)

func _run() -> void:
	var entry := load("res://src/ui/main.tscn") as PackedScene
	view = entry.instantiate()
	root.add_child(view)
	await process_frame
	var store: Node = root.get_node("GameStore")
	_expect(view.get("page") == "Welcome", "fresh launch reaches onboarding")
	_tap("Begin tutorial")
	_expect(view.get("page") == "Tutorial", "tutorial opens")
	_tap("Next")
	_tap("Next")
	_tap("Finish tutorial")
	_expect(view.get("page") == "Home", "tutorial completion reaches Home")
	var settings: Dictionary = store.call("settings_snapshot")
	_expect(bool(settings.get("tutorial", {}).get("completed", false)), "tutorial completion persisted")
	var start: int = store.call("revision")
	_tap("Spin")
	_expect(int(store.call("revision")) == start + 1, "button dispatch commits one spin")
	var stats: Dictionary = store.call("stats_snapshot")
	_expect(int(stats.get("paid_spins", 0)) == 1, "actual committed spin updates statistics")
	_tap("World")
	_expect(view.get("page") == "World", "World tab connected")
	_tap("Upgrade ·")
	var snapshot: Dictionary = store.call("snapshot")
	var worlds: Dictionary = snapshot.get("worlds", {})
	var world: Dictionary = worlds.get("world_01", {})
	var buildings: Array = world.get("buildings", [])
	_expect(not buildings.is_empty() and int(buildings[0].get("purchased_stage", 0)) == 1, "upgrade commits real first stage")
	for tab: String in ["Rivals", "Collection", "Missions", "More"]:
		_tap(tab)
		_expect(view.get("page") == tab, tab + " tab opens")
	_tap("Save and recovery")
	_expect(view.get("page") == "Save and recovery", "recovery navigable")
	_tap("Export save text")
	var raw: Dictionary = store.call("export_save")
	var before_revision: int = store.call("revision")
	var bad: Dictionary = store.call("preview_import", "{invalid")
	_expect(not bad.get("ok", false) and int(store.call("revision")) == before_revision, "corrupt import does not mutate")
	var preview: Dictionary = store.call("preview_import", raw.get("json", ""))
	_expect(bool(preview.get("ok", false)), "export can be previewed")
	_tap("Start new game")
	var dialog: Window = view.get("review_dialog")
	_expect(dialog.visible, "reset presents confirmation")
	view.call("_back")
	_expect(not dialog.visible and int(store.call("revision")) == before_revision, "Back cancels reset without spending")
	view.queue_free()
	await process_frame
	await process_frame
	for issue: String in failed:
		push_error(issue)
	print("A6_UI_SMOKE ", "PASS" if failed.is_empty() else "FAIL", " problems=", failed.size())
	quit(0 if failed.is_empty() else 1)
