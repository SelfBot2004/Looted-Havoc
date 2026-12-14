extends RefCounted
const DEFAULTS: Dictionary = {
	"version":1, "language":"en-GB", "audio":{"sound":true,"music":true}, "haptics":false,
	"motion":{"reduced":false}, "fps":60, "quick_spin":false, "auto_spin_batch":10,
	"tutorial":{"completed":false}, "accessibility":{"font_scale":1.0,"font_pack":"default"}, "notifications":false,
}
var directory: String

func _init(path: String = "user://loot") -> void:
	directory = path

func sanitize(source: Dictionary) -> Dictionary:
	var clean: Dictionary = DEFAULTS.duplicate(true)
	for key: String in ["haptics", "quick_spin"]:
		if typeof(source.get(key)) == TYPE_BOOL:
			clean[key] = source[key]
	var fps: Variant = source.get("fps")
	if fps in [30, 60]:
		clean["fps"] = int(fps)
	var batch: Variant = source.get("auto_spin_batch")
	if (typeof(batch) == TYPE_FLOAT or typeof(batch) == TYPE_INT) and is_finite(float(batch)):
		clean["auto_spin_batch"] = int(clampf(float(batch), 1.0, 10.0))
	for group: String in ["audio", "motion", "tutorial"]:
		var incoming: Variant = source.get(group)
		if typeof(incoming) != TYPE_DICTIONARY:
			continue
		for key: String in clean[group]:
			if typeof(incoming.get(key)) == TYPE_BOOL:
				clean[group][key] = incoming[key]
	var accessibility: Variant = source.get("accessibility")
	if typeof(accessibility) == TYPE_DICTIONARY:
		var size: Variant = accessibility.get("font_scale")
		if (typeof(size) == TYPE_FLOAT or typeof(size) == TYPE_INT) and is_finite(float(size)):
			clean["accessibility"]["font_scale"] = clampf(float(size), 0.85, 1.8)
		var font_pack: Variant = accessibility.get("font_pack", "default")
		if font_pack is String and font_pack in ["default", "nunito", "figtree", "atkinsonhyperlegiblenext"]:
			clean["accessibility"]["font_pack"] = font_pack
	return clean

func merged(current: Dictionary, patch: Dictionary) -> Dictionary:
	var draft: Dictionary = current.duplicate(true)
	for key: Variant in patch:
		if typeof(patch[key]) == TYPE_DICTIONARY and typeof(draft.get(key)) == TYPE_DICTIONARY:
			(draft[key] as Dictionary).merge(patch[key], true)
		else:
			draft[key] = patch[key]
	return sanitize(draft)

func load_current() -> Dictionary:
	var file := FileAccess.open(directory.path_join("settings.json"), FileAccess.READ)
	if file == null or file.get_length() > 65536:
		return DEFAULTS.duplicate(true)
	var text: String = file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return DEFAULTS.duplicate(true)
	var data: Variant = parser.data
	return sanitize(data) if typeof(data) == TYPE_DICTIONARY and data.get("version") == 1 else DEFAULTS.duplicate(true)

func write(settings: Dictionary) -> bool:
	var folder: String = ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(folder) != OK and not DirAccess.dir_exists_absolute(folder):
		return false
	var temp: String = directory.path_join("settings.tmp")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(settings))
	file.flush()
	var status: Error = file.get_error()
	file.close()
	return status == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), folder.path_join("settings.json")) == OK
