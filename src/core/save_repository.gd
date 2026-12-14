extends RefCounted
## Three slots with read-back validation and atomic replacement of one slot.
## Current highest revision + two retained prior revisions under normal writes.
## Inner payload encodes all integers losslessly for JSON. "$" string prefix escaped.
const Contracts = preload("res://src/core/contracts.gd")
const MAX_BYTES: int = 16777216
const MAX_DEPTH: int = 96

var directory: String

func _init(path: String = "user://loot") -> void:
	directory = path

func _target(index: int) -> String:
	return directory.path_join("save_%d.json" % index)

# StringName is outside the supported save types, so valid encoded data
# cannot collide with this marker (including an equivalent plain String).
const INVALID_SAVE_VALUE: StringName = &"_invalid_save_value"

func _encode_checked(value: Variant, depth: int = 0) -> Variant:
	if depth > MAX_DEPTH:
		return INVALID_SAVE_VALUE
	match typeof(value):
		TYPE_NIL, TYPE_BOOL:
			return value
		TYPE_INT:
			return "$i" + str(value)
		TYPE_STRING:
			return "$" + value if value.begins_with("$") else value
		TYPE_FLOAT:
			return value if is_finite(value) else INVALID_SAVE_VALUE
		TYPE_ARRAY:
			var list: Array = []
			for item: Variant in value:
				var encoded: Variant = _encode_checked(item, depth + 1)
				if typeof(encoded) == TYPE_STRING_NAME:
					return INVALID_SAVE_VALUE
				list.append(encoded)
			return list
		TYPE_DICTIONARY:
			var dict: Dictionary = {}
			for key: Variant in value:
				if typeof(key) != TYPE_STRING:
					return INVALID_SAVE_VALUE
				var encoded: Variant = _encode_checked(value[key], depth + 1)
				if typeof(encoded) == TYPE_STRING_NAME:
					return INVALID_SAVE_VALUE
				dict[key] = encoded
			return dict
	return INVALID_SAVE_VALUE

func _decode(value: Variant, depth: int = 0) -> Variant:
	if depth > MAX_DEPTH:
		return null
	match typeof(value):
		TYPE_STRING:
			if value.begins_with("$$"):
				return value.substr(1)
			if value.begins_with("$i"):
				var raw: String = value.substr(2)
				var decoded: int = raw.to_int()
				return decoded if str(decoded) == raw else null
		TYPE_ARRAY:
			var list: Array = []
			for item: Variant in value:
				list.append(_decode(item, depth + 1))
			return list
		TYPE_DICTIONARY:
			var dict: Dictionary = {}
			for key: Variant in value:
				dict[key] = _decode(value[key], depth + 1)
			return dict
	return value

func serializable(value: Variant, depth: int = 0) -> bool:
	if depth > MAX_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_INT, TYPE_STRING, TYPE_BOOL:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for item: Variant in value:
				if not serializable(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key: Variant in value:
				if typeof(key) != TYPE_STRING or not serializable(value[key], depth + 1):
					return false
			return true
	return false

func serialize(state: Dictionary) -> String:
	if not Contracts.valid_state(state):
		return ""
	var encoded: Variant = _encode_checked(state)
	if typeof(encoded) != TYPE_DICTIONARY:
		return ""
	var payload: String = JSON.stringify(encoded, "", true, true)
	var version: int = Contracts.SCHEMA_VERSION
	var content: int = Contracts.CONTENT_VERSION
	var rev: String = str(state["revision"])
	return JSON.stringify({
		"schema_version": version, "content_version":content, "revision": rev,
		"checksum": _checksum(version, content, rev, payload), "payload": payload,
	}, "", true, true)

func _checksum(version: int, content_version: int, rev: String, payload: String) -> String:
	return ("%d\n%d\n%s\n%s" % [version, content_version, rev, payload]).sha256_text()

func inspect_json(data: String) -> Dictionary:
	if data.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var envelope_parser := JSON.new()
	if envelope_parser.parse(data) != OK:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var envelope: Variant = envelope_parser.data
	if typeof(envelope) != TYPE_DICTIONARY:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var schema: Variant = envelope.get("schema_version")
	var content_version: Variant = envelope.get("content_version")
	if (typeof(schema) != TYPE_INT and typeof(schema) != TYPE_FLOAT) or (typeof(content_version) != TYPE_INT and typeof(content_version) != TYPE_FLOAT):
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	if not is_finite(float(schema)) or schema < 1 or schema > 2147483647 or schema != floorf(float(schema)):
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	if not is_finite(float(content_version)) or content_version < 1 or content_version > 2147483647 or content_version != floorf(float(content_version)):
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var payload: Variant = envelope.get("payload")
	var rev: Variant = envelope.get("revision")
	var checksum: Variant = envelope.get("checksum")
	if typeof(payload) != TYPE_STRING or typeof(rev) != TYPE_STRING or typeof(checksum) != TYPE_STRING:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	if _checksum(int(schema), int(content_version), rev, payload) != checksum:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	if schema != Contracts.SCHEMA_VERSION or content_version != Contracts.CONTENT_VERSION:
		return {"ok":false,"error_code":"UNSUPPORTED_SCHEMA"}
	var payload_parser := JSON.new()
	if payload_parser.parse(payload) != OK:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var unpacked: Variant = _decode(payload_parser.data)
	if typeof(unpacked) != TYPE_DICTIONARY or not Contracts.valid_state(unpacked) or str(unpacked["revision"]) != rev:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	return {"ok":true, "state":unpacked, "status":"READY"}

func _load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {"ok":false,"error_code":"SAVE_CORRUPT"}
	var content: String = file.get_as_text()
	file.close()
	return inspect_json(content)

func load_best() -> Dictionary:
	var best: Dictionary = {}
	var found: bool = false
	var unsupported: bool = false
	var rejected_count: int = 0
	for i: int in range(3):
		var path: String = _target(i)
		if not FileAccess.file_exists(path):
			continue
		found = true
		var loaded: Dictionary = _load_file(path)
		if not loaded.get("ok", false):
			unsupported = unsupported or loaded.get("error_code") == "UNSUPPORTED_SCHEMA"
			rejected_count += 1
			continue
		if best.is_empty() or loaded["state"]["revision"] > best["state"]["revision"]:
			best = loaded
	# Never allow an old engine to overwrite a save it doesn't understand.
	if unsupported:
		return {"ok":false,"error_code":"UNSUPPORTED_SCHEMA","status":"CORRUPT"}
	if not best.is_empty():
		best["status"] = "RECOVERED" if rejected_count > 0 else "READY"
		return best
	if found:
		return {"ok":false,"error_code":"SAVE_CORRUPT","status":"CORRUPT"}
	return {"ok":true,"status":"NEW"}

func write(state: Dictionary) -> bool:
	var bytes: PackedByteArray = serialize(state).to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return false
	var folder: String = ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(folder) != OK and not DirAccess.dir_exists_absolute(folder):
		return false
	var temp: String = directory.path_join("commit.tmp")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error != OK or not _load_file(temp).get("ok", false):
		return false
	var target: String = _target(int(state["revision"]) % 3)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(target)) == OK

func archive_slots() -> bool:
	var nonce: String = str(Time.get_unix_time_from_system()).replace(".", "_") + "-" + str(Time.get_ticks_usec())
	for i: int in range(3):
		var path: String = _target(i)
		if not FileAccess.file_exists(path):
			continue
		var dest: String = directory.path_join("archive-%s-%d.json" % [nonce, i])
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(dest)) != OK:
			return false
	return true

func clear_slots() -> bool:
	for i: int in range(3):
		var path: String = _target(i)
		if FileAccess.file_exists(path):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
				return false
	return true
