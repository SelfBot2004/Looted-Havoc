extends SceneTree
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var app: Control = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	for step: int in range(50):
		await process_frame
	var s: Dictionary = root.get_node("GameStore").call("snapshot")
	var w: Dictionary = s.get("worlds", {}).get("world_20", {})
	var p: Dictionary = s.get("progression", {})
	var rows: Array = w.get("buildings", [])
	var valid: bool = p.get("world_id","") == "world_20" and bool(w.get("completed_once", false)) and bool(w.get("boss_state", {}).get("cleared", false)) and rows.size() == 5
	for b: Dictionary in rows:
		valid = valid and int(b.get("purchased_stage", 0)) == 5
	print("WORLD20_RELOAD ", "PASS" if valid else "FAIL", "; active=",p.get("world_id"),"; buildings=",rows.size(),"; saved boss=",w.get("boss_state",{}).get("cleared",false))
	quit(0 if valid else 1)
