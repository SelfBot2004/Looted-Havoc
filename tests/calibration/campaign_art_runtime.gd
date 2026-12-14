extends SceneTree
## Use isolated XDG directories; run "play OUT START-END" then "restart OUT END" in a new process.
var app: Control
var store_node: Node
var total := 0
var failures: Array[String] = []
var out_dir := ""
var authored_maps := {}
var map_hashes := {}
func _initialize() -> void: _run.call_deferred()
func check(yes: bool, label: String) -> void:
	total += 1
	if not yes: failures.append(label)
func json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
func find_texture(node: Node, key: String) -> TextureRect:
	if node is TextureRect and node.get_meta("calibration_key", "") == key:
		return node as TextureRect
	for c: Node in node.get_children():
		var got := find_texture(c, key)
		if got != null: return got
	return null
func has_texture(node: Node, key: String) -> bool:
	var t := find_texture(node, key)
	if t == null or t.texture == null: return false
	var source := t.texture
	if source is AtlasTexture: source = source.atlas
	return source != null and source.resource_path == "res://calibration/runtime/" + key
func find_row(node: Node, id: String) -> Node:
	if node.get_meta("map_row_world_id","") == id: return node
	for c: Node in node.get_children():
		var got := find_row(c,id)
		if got != null: return got
	return null
func find_button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption and not node.disabled and node.visible: return node as Button
	for c: Node in node.get_children():
		var got := find_button(c,caption)
		if got != null: return got
	return null
func press(node: Node, caption: String) -> bool:
	if node == null: return false
	var button := find_button(node, caption)
	if button == null: return false
	button.pressed.emit()
	return true
func go(page: String) -> void:
	if not press(app,page):
		if app.get("page") != page: app.call("_go",page)
		else: app.call("_draw")
func has_fallback(node: Node, id: String) -> bool:
	if node is TextureRect and node.get_meta("map_fallback_world_id","") == id:
		return node.texture != null and node.texture.resource_path == "res://assets/ui/world-emblems/"+id+".png"
	for c: Node in node.get_children():
		if has_fallback(c,id): return true
	return false
func inspect(id: String) -> void:
	go("Map")
	var row := find_row(app,id)
	check(row != null and (has_texture(row,id+"/map.png") if authored_maps.has(id) else has_fallback(row,id)),id+" exact map row art")
	check(press(row,"Inspect") and app.get("page") == "World" and app.get_meta("world_id","") == id,id+" native Inspect callback")
func cmd(kind: String, id: String, expect_ok := true, extra := {}) -> bool:
	var payload := {"world_id":id}
	payload.merge(extra)
	var res: Dictionary = app.call("_submit",kind,payload)
	var yes := bool(res.get("ok",false))
	check(yes == expect_ok,"%s %s %s %s" % [kind,id,extra,res.get("error_code","")])
	return yes
func fund(candidate: Dictionary, _payload: Dictionary, _context: Dictionary) -> Dictionary:
	candidate["wallet"]["gold"] = 2000000000
	candidate["wallet"]["materials"] = 2000000
	return {"ok":true}
func snap_world(id: String) -> Dictionary:
	var s: Dictionary = store_node.call("snapshot")
	return s.get("worlds",{}).get(id,{})
func capture(name: String) -> void:
	if out_dir.is_empty() or DisplayServer.get_name() == "headless": return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img != null and not img.is_empty() and img.save_png(out_dir.path_join(name+".png")) == OK,"capture "+name)
func check_assets(row: Dictionary, records: Dictionary, card_root: Dictionary) -> void:
	var id: String = row.id
	var keys: Array[String] = [id+"/bg.webp",id+"/terrain.png",id+"/enemy.png"]
	if authored_maps.has(id):
		keys.append(id+"/map.png")
	else:
		var uri := "res://assets/ui/world-emblems/"+id+".png"
		var tex := ResourceLoader.load(uri,"Texture2D") as Texture2D if ResourceLoader.exists(uri,"Texture2D") else null
		var expected := str(map_hashes.get(id,""))
		check(tex != null and tex.get_width()==96 and tex.get_height()==96 and (expected.is_empty() or FileAccess.get_sha256(uri)==expected),"exact approved fallback resource "+id)
	for sym: String in row.themed_symbol_ids: keys.append(id+"/"+sym+".png")
	for b: String in row.building_ids:
		for stage: int in range(1,6): keys.append("%s/%s/s%02d.png" % [id,b,stage])
	for key: String in card_root:
		if key.begins_with("card_"+id.trim_prefix("world_")+"_"): keys.append("items/"+key+".png")
	if not str(row.get("boss_id","")).is_empty() and row.get("boss_id") != null:
		keys.append("%s/%s/portrait.png" % [id,row.boss_id])
		keys.append("%s/%s/full_body.png" % [id,row.boss_id])
	for key: String in keys:
		var rec: Dictionary = records.get(key,{})
		var uri := "res://calibration/runtime/"+key
		var tex := ResourceLoader.load(uri, "Texture2D") as Texture2D if ResourceLoader.exists(uri,"Texture2D") else null
		var hash := str(rec.get("runtime",{}).get("sha256",""))
		var pixels: Array = rec.get("pixels",rec.get("runtime",{}).get("px",[]))
		check(rec.get("status","") == "REVIEWED" and tex != null and not hash.is_empty() and FileAccess.get_sha256(uri) == hash and pixels.size() == 2 and int(pixels[0]) == tex.get_width() and int(pixels[1]) == tex.get_height(),"reviewed bytes and pixels "+key)
func board(row: Dictionary) -> void:
	var id: String = row.id
	check(has_texture(app,id+"/bg.webp") and has_texture(app,id+"/terrain.png") and has_texture(app,id+"/enemy.png"),id+" exact visible base art")
	await process_frame
	await process_frame
	var t := find_texture(app,id+"/terrain.png")
	for b: String in row.building_ids:
		var key := id+"/"+b+"/s05.png"
		var node := find_texture(app,key)
		check(t != null and node != null and node.get_parent()==t and has_texture(app,key) and (t.get_parent() as Control).get_global_rect().grow(1).encloses(node.get_global_rect()),id+" exact stage 5 attached/unclipped "+b)
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if not args.is_empty() else "play"
	if args.size() > 1: out_dir = args[1]
	var n := int(args[2]) if args.size() > 2 else 20
	root.size = Vector2i(360,780)
	app=(load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	store_node=root.get_node("GameStore")
	var worlds: Array = json("res://data/worlds/campaign.json").get("worlds",[])
	var cards: Dictionary = json("res://data/items/catalogue.json").get("items",{})
	var records := {}
	if args.size() > 3 and FileAccess.file_exists(args[3]):
		var receipt := FileAccess.open(args[3],FileAccess.READ)
		while not receipt.eof_reached():
			var fields := receipt.get_csv_line()
			if fields.size() >= 9 and fields[4] == "MAP_FALLBACK": map_hashes[fields[0]] = fields[8]
	for row: Dictionary in json("res://calibration/manifest.json").get("records",[]):
		var path: String = row.get("path","")
		if path.begins_with("world_") or path.begins_with("items/card_"):
			check(not records.has(path),"no duplicate asset path "+path)
			records[path] = row
			if path.ends_with("/map.png") and row.get("status","") == "REVIEWED": authored_maps[path.get_slice("/",0)] = true
	if mode == "restart":
		check(app.get("page") == "Home","Home restored naturally")
		for i: int in range(n):
			var row: Dictionary=worlds[i]
			var stored := snap_world(row.id)
			check(stored.get("completed_once",false) and stored.get("completion_claimed",false),str(row.id)+" completion/claim persisted")
			check((stored.get("buildings",[]) as Array).size()==5,str(row.id)+" all five plot rows persisted")
			for b: Dictionary in stored.get("buildings",[]):
				check(int(b.purchased_stage)==5,str(b.id)+" persisted exact purchased stage")
			if row.get("boss_id") != null: check(stored.get("boss_state",{}).get("cleared",false),str(row.id)+" boss persisted")
		var last: Dictionary = worlds[n-1]
		go("Home")
		check(has_texture(app,last.id+"/"+str(last.themed_symbol_ids[0])+".png"),"final active world restored on Home")
		inspect(last.id)
		await board(last)
		await capture("restart-%02d"%n)
	else:
		app.call("_start_playing")
		store_node.register_handler("CampaignVisualWalletFixture", fund)
		cmd("CampaignVisualWalletFixture","world_01")
		for i: int in range(n):
			var row: Dictionary=worlds[i]
			var id: String=row.id
			check_assets(row,records,cards)
			inspect(id)
			if i > 0: check(press(app,"Unlock world"), id+" native unlock button")
			check(snap_world(id).get("unlocked",false),id+" live unlock persisted")
			if i+1 < worlds.size(): cmd("UnlockWorld",worlds[i+1].id,false)
			for b: String in row.building_ids:
				for stage: int in range(1,6):
					var key := "%s/%s/s%02d.png" % [id,b,stage]
					check(not has_texture(app,key),"no premature stage "+key)
					cmd("UpgradeBuilding",id,true,{"building_id":b})
					check(has_texture(app,key),"purchased exact stage "+key)
			await board(row)
			await capture("world-%02d" % (i+1))
			check(press(app,"Claim reward") or press(app,"Claim completion reward"),id+" native claim button")
			var done := snap_world(id)
			check(done.get("completed_once",false) and done.get("completion_claimed",false),id+" live completion and claim")
			var boss: Variant=row.get("boss_id")
			if boss != null:
				if i+1 < worlds.size(): cmd("UnlockWorld",worlds[i+1].id,false)
				check(has_texture(app,"%s/%s/portrait.png"%[id,boss]),id+" exact boss portrait")
				go("Boss")
				check(has_texture(app,"%s/%s/full_body.png"%[id,boss]),id+" exact distinct boss body")
				for m: String in ["breach","breach","strike","strike"]:
					cmd("PrepareBoss",id)
					cmd("ResolveBossPhase",id,true,{"move":m})
				check(snap_world(id).get("boss_state",{}).get("cleared",false),id+" real boss phases cleared")
			go("Home")
			for sym: String in row.themed_symbol_ids: check(has_texture(app,id+"/"+sym+".png"),id+" exact active motif "+sym)
			go("Collection")
			for key: String in cards:
				if not key.begins_with("card_"+id.trim_prefix("world_")+"_"): continue
				app.set_meta("collection_filter",{"type":"card","query":cards[key].name})
				app.set_meta("item_offset",0)
				app.call("_draw")
				check(has_texture(app,"items/"+key+".png"),id+" exact Collection card "+key)
			app.set_meta("collection_filter",{"type":"all","query":""})
			print("CAMPAIGN CHECKPOINT ",i+1," ",total-failures.size(),"/",total)
	for failure: String in failures: printerr("CAMPAIGN FAIL "+failure)
	print("CAMPAIGN ",mode," ",total-failures.size(),"/",total)
	app.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
