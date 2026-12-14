extends RefCounted
## Godot 4.7 DisplayServer provides the platform file picker; on Android it
## returns a Storage Access Framework URI that FileAccess accepts directly.
## No broad storage or persistent URI grant is requested.
const MAX_BYTES: int = 16777216
const FILTER: String = "*.json;JSON document;application/json"

static func pick_import(callback: Callable) -> Error:
	if not callback.is_valid():
		return ERR_INVALID_PARAMETER
	return DisplayServer.file_dialog_show(
		"Import Looted: Havoc save", "", "", false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray([FILTER]),
		func(selected: bool, paths: PackedStringArray, _filter: int) -> void:
			if not selected or paths.size() != 1:
				callback.call({"ok":false,"error_code":"CANCELLED"})
				return
			var source := FileAccess.open(paths[0], FileAccess.READ)
			if source == null or source.get_length() > MAX_BYTES:
				callback.call({"ok":false,"error_code":"SAVE_CORRUPT"})
				return
			var bytes: PackedByteArray = source.get_buffer(MAX_BYTES + 1)
			source.close()
			if bytes.size() > MAX_BYTES or bytes.is_empty():
				callback.call({"ok":false,"error_code":"SAVE_CORRUPT"})
				return
			callback.call({"ok":true,"json":bytes.get_string_from_utf8()})
	)

static func pick_export(json_text: String, filename: String, callback: Callable) -> Error:
	var bytes: PackedByteArray = json_text.to_utf8_buffer()
	if not callback.is_valid() or filename.get_file() != filename or bytes.is_empty() or bytes.size() > MAX_BYTES:
		return ERR_INVALID_PARAMETER
	return DisplayServer.file_dialog_show(
		"Export Looted: Havoc document", "", filename, false,
		DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray([FILTER]),
		func(selected: bool, paths: PackedStringArray, _filter: int) -> void:
			if not selected or paths.size() != 1:
				callback.call({"ok":false,"error_code":"CANCELLED"})
				return
			var target := FileAccess.open(paths[0], FileAccess.WRITE)
			if target == null:
				callback.call({"ok":false,"error_code":"SAVE_FAILED"})
				return
			target.store_buffer(bytes)
			target.flush()
			var status: Error = target.get_error()
			target.close()
			callback.call({"ok":status == OK,"error_code":"" if status == OK else "SAVE_FAILED"})
	)
