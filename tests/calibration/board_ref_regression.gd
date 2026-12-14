extends SceneTree
const Art = preload("res://src/presentation/qa_calibration.gd")
var issues: Array[String] = []
var checks := 0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool,name: String) -> void:
	checks += 1
	if not ok: issues.append(name)
func _find(n: Node, key: String) -> TextureRect:
	if n is TextureRect and n.get_meta("calibration_key","") == key: return n
	for child: Node in n.get_children():
		var x := _find(child,key)
		if x != null: return x
	return null
func _view(number: int, stage: int) -> Dictionary:
	var rows: Array[Dictionary] = []
	for index: int in range(1,6):
		rows.append({"id":"b_%02d_%02d" % [number,index],"name":"plot","purchased_stage":stage})
	return {"world_id":"world_%02d"%number,"name":"QA board","buildings":rows}
func _run() -> void:
	root.size = Vector2i(360,780)
	var body := VBoxContainer.new()
	body.size = Vector2(680,1200)
	root.add_child(body)
	for world: int in [5,14,24,25]:
		for full_bleed: bool in [false,true]:
			for stage: int in [0,1,5,6]:
				var res := Art.world(body,_view(world,stage),true,true,full_bleed)
				check(res == (stage != 6),"board refusal only for missing art W%d stage %d" % [world,stage])
				if stage == 6:
					check(body.get_child_count() == 0,"failed preflight leaves body empty")
				else:
					var terrain := _find(body,"world_%02d/terrain.png"%world)
					check(terrain != null,"exact terrain remains on board")
					for j: int in range(1,6):
						var rel := "world_%02d/b_%02d_%02d/s%02d.png"%[world,world,j,stage]
						var t := _find(body,rel)
						if stage == 0:
							check(t == null,"unbuilt placeholder has no stage texture")
						else:
							var resource := ResourceLoader.load("res://calibration/runtime/"+rel,"Texture2D") as Texture2D
							check(t != null and t.get_parent()==terrain and t.texture==resource and t.texture.resource_path=="res://calibration/runtime/"+rel,"exact mounted resource identity "+rel)
				for child: Node in body.get_children(): child.free()
	await process_frame
	for issue: String in issues: push_error(issue)
	print("BOARD_REF_REGRESSION ",checks-issues.size(),"/",checks)
	quit(0 if issues.is_empty() else 1)
