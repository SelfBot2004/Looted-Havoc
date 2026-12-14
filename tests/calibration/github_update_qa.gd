extends SceneTree
const U = preload("res://src/presentation/github_update.gd")

func _initialize() -> void:
	var item := {"tag_name":"android-2","draft":false,"prerelease":false,
		"assets":[{"name":U.APK_NAME,"state":"uploaded","browser_download_url":U.RELEASE_PAGE+"/download/android-2/"+U.APK_NAME,"digest":"sha256:"+"a".repeat(64)}]}
	var checks := [
		U.classify(200, JSON.stringify(item).to_utf8_buffer(), 1).get("new_code") == 2,
		not U.classify(200, JSON.stringify(item).to_utf8_buffer(), 2).has("new_code"),
		not U.classify(200, "not json".to_utf8_buffer(), 1).has("new_code"),
		U.classify(404, PackedByteArray(), 1).get("message", "").contains("No signed"),
		not U.classify(403, JSON.stringify(item).to_utf8_buffer(), 1).has("new_code")]
	for field in ["prerelease","draft","tag_name"]:
		var bad := item.duplicate(true)
		bad[field] = "../outside" if field == "tag_name" else true
		checks.append(not U.classify(200, JSON.stringify(bad).to_utf8_buffer(), 1).has("new_code"))
	for field in ["digest","browser_download_url","name","state"]:
		var bad := item.duplicate(true)
		bad.assets[0][field] = "https://example.invalid/untrusted.apk"
		checks.append(not U.classify(200, JSON.stringify(bad).to_utf8_buffer(), 1).has("new_code"))
	var huge := PackedByteArray()
	huge.resize(U.MAX_RESPONSE + 1)
	checks.append(not U.classify(200, huge, 1).has("new_code"))
	var passed := checks.count(true)
	print("UPDATE_METADATA_QA %d/%d" % [passed, checks.size()])
	quit(0 if passed == checks.size() else 1)
