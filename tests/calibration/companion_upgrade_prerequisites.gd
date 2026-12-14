extends SceneTree
const MAIN = preload("res://src/ui/main.tscn")
var app: Control
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _find(node: Node, node_class: String, label: String) -> Node:
	if node.is_class(node_class) and node.get("text") == label:
		return node
	for child: Node in node.get_children():
		var match_node := _find(child, node_class, label)
		if match_node != null:
			return match_node
	return null

func _fixture(candidate: Dictionary, payload: Dictionary, _ctx: Dictionary) -> Dictionary:
	candidate["inventory"]["pet_dog"] = 1
	candidate["inventory"]["pet_xp"] = int(payload["xp"])
	candidate["companions"]["levels"] = {"pet_dog":int(payload["level"])}
	return {"ok":true,"events":[]}

func _run() -> void:
	root.size = Vector2i(360, 780)
	app = MAIN.instantiate()
	root.add_child(app)
	await process_frame
	app.call("_start_playing")
	var store := root.get_node("GameStore")
	_check(store.register_handler("PetQuoteFixture", _fixture), "register isolated fixture")
	app.set_meta("collection_filter", {"type":"pet","query":"Dog"})
	app.call("_go", "Collection")
	await process_frame
	_check(_find(app, "Label", "Not owned") != null, "unowned reason visible")
	for entry: Dictionary in [
		{"level":1,"xp":9,"subtext":"Level 1 · 9/10 Pet XP","disabled":true},
		{"level":1,"xp":10,"subtext":"Level 1 · 10/10 Pet XP","disabled":false},
		{"level":5,"xp":0,"subtext":"Level 5 · Max level","disabled":true},
	]:
		_check(bool(store.submit({"id":"pet-quote:%d" % checks,"expected_revision":store.revision(),"type":"PetQuoteFixture","payload":{"level":entry["level"],"xp":entry["xp"]}}).get("ok")), "set fixture")
		app.call("_draw")
		await process_frame
		var button := _find(app, "Button", "Upgrade pet") as Button
		_check(button != null and button.disabled == entry["disabled"], "upgrade button state matches cost/level: " + str(entry["subtext"]))
		_check(_find(app, "Label", entry["subtext"]) != null, "readable prerequisite: " + str(entry["subtext"]))
	print("COMPANION_UPGRADE_PREREQUISITES checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
