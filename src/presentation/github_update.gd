extends RefCounted
## No network on startup. A human explicitly checks, then opens the official releases page.
const RELEASE_PAGE := "https://github.com/SelfBot2004/Looted-Havoc/releases"
const LATEST := "https://api.github.com/repos/SelfBot2004/Looted-Havoc/releases/latest"
const MAX_RESPONSE := 262144
const APK_NAME := "Looted-Havoc-arm64.apk"

static func classify(code: int, body: PackedByteArray, installed_code: int) -> Dictionary:
	if code == 404:
		return {"message": "No signed update has been published yet."}
	if code != 200 or body.size() > MAX_RESPONSE:
		return {"message": "Could not check for updates. Try again later."}
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		return {"message": "No stable update could be verified."}
	var item: Variant = json.data
	if not item is Dictionary or item.get("draft") != false or item.get("prerelease") != false:
		return {"message": "No stable update could be verified."}
	var tag: Variant = item.get("tag_name")
	if not tag is String or not tag.begins_with("android-"):
		return {"message": "No compatible update was found."}
	var digits: String = tag.substr(8)
	if digits.is_empty() or digits.length() > 9 or not digits.is_valid_int() or str(int(digits)) != digits or int(digits) <= 0:
		return {"message": "No compatible update was found."}
	if int(digits) <= installed_code:
		return {"message": "You have the latest compatible version."}
	var assets: Variant = item.get("assets")
	if not assets is Array:
		return {"message": "No compatible update was found."}
	for asset: Variant in assets:
		if not asset is Dictionary or asset.get("name") != APK_NAME or asset.get("state") != "uploaded":
			continue
		var url: String = RELEASE_PAGE + "/download/" + tag + "/" + APK_NAME
		var digest: Variant = asset.get("digest")
		if asset.get("browser_download_url") != url or not digest is String or not digest.begins_with("sha256:"):
			continue
		var checksum: String = digest.substr(7)
		if checksum.length() != 64 or not checksum.is_valid_hex_number(false):
			continue
		return {"message": "An update is available on the official GitHub releases page.", "new_code": int(digits)}
	return {"message": "No compatible update was found."}
