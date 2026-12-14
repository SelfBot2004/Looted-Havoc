extends SceneTree
var app: Control
var failed := 0
func _initialize() -> void:
	_run.call_deferred()
func find(node: Node, type: String, label := "") -> Node:
	if node.is_class(type) and (label.is_empty() or node.get("text") == label): return node
	for child: Node in node.get_children():
		var match_node := find(child,type,label)
		if match_node != null: return match_node
	return null
func check(value: bool,label: String) -> void:
	failed += int(not value)
	print(label,"=",value)
func _run() -> void:
	root.size = Vector2i(360,780)
	app = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	var start: int = store.call("revision")
	app.call("_go","Collection")
	await process_frame
	find(app,"Button","Search & filter").pressed.emit()
	var edit: LineEdit = find(app,"LineEdit")
	edit.grab_focus()
	for code: int in [70,108,105,110,116]:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = code
		Input.parse_input_event(event)
	await process_frame
	check(edit.text == "Flint","draft exists before rebuild")
	find(app,"OptionButton").item_selected.emit(1)
	edit = find(app,"LineEdit")
	check(edit.text == "Flint","typed search draft survives category change")
	check(str((app.get_meta("collection_filter",{}) as Dictionary).get("query","")).is_empty(),"draft remains unapplied")
	edit.text = "Flint"
	edit.text_submitted.emit(edit.text)
	check(find(app,"Label","Flint") != null,"exact search shows item")
	app.call("_go","World")
	app.call("_back")
	check(app.get("page") == "Collection" and find(app,"Label","Flint") != null,"Back restores filtered Collection")
	check(int(store.call("revision")) == start,"progression unchanged")
	print("COLLECTION_DRAFT_BACK failures=",failed)
	quit(1 if failed else 0)
