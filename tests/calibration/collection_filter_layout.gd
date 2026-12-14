extends SceneTree
var issues := 0
var app: Control
func _initialize() -> void:
	run.call_deferred()
func expect(value: bool, title: String) -> void:
	print(title, ": ", value)
	issues += int(not value)
func all(node: Node, type: String) -> Array:
	var list: Array = [node] if node.is_class(type) else []
	for child: Node in node.get_children():
		list.append_array(all(child, type))
	return list
func button(name: String) -> Button:
	for b: Button in all(app, "Button"):
		if b.text == name: return b
	return null
func run() -> void:
	root.size = Vector2i(320, 568)
	app = load("res://src/ui/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var result: Dictionary = store.call("submit", {"type":"UpdateSettings","payload":{"accessibility":{"font_scale":1.8}},"expected_revision":store.call("revision"),"id":"probe"})
	expect(result.get("ok", false), "180% text")
	app.call("_go", "Collection")
	expect(all(app, "OptionButton").is_empty(), "filters collapsed by default")
	button("Search & filter").pressed.emit()
	await process_frame
	await process_frame
	var choices := all(app, "OptionButton")
	expect(choices.size() == 2, "category and sort dropdowns")
	expect(choices[0].size.x < root.get_visible_rect().size.x, "dropdown within 320 portrait viewport")
	choices[0].item_selected.emit(1)
	expect(app.get_meta("collection_filter").get("type") == "card", "category applies")
	var field: LineEdit = all(app, "LineEdit")[0]
	field.text = "NoSuchItemXY"
	field.text_submitted.emit(field.text)
	var empty := false
	for label: Label in all(app, "Label"):
		empty = empty or label.text == "No matching items"
	expect(empty, "empty state")
	button("Clear filters").pressed.emit()
	expect(app.get_meta("collection_filter").is_empty(), "clear resets all")
	button("Hide filters").pressed.emit()
	expect(all(app, "OptionButton").is_empty(), "filters collapse")
	print("FILTER_PROBE failures=",issues)
	quit(1 if issues else 0)
