extends RefCounted

const AtomicFile = preload("res://godot/core/atomic_file.gd")
const MAX_BYTES := 1024 * 1024
const MAX_RUNS := 1000
const MAX_INTEGER := 9007199254740991

var path: String


func _init(record_path: String = "user://records.json") -> void:
	path = record_path


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}


static func _valid_integer(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) \
		and is_finite(float(value)) and float(value) >= 0.0 \
		and float(value) <= MAX_INTEGER and floorf(float(value)) == float(value)


static func _validate(book: Variant) -> String:
	if typeof(book) != TYPE_DICTIONARY or book.get("schemaVersion") != 1 \
			or typeof(book.get("runs")) != TYPE_ARRAY or book.runs.size() > MAX_RUNS:
		return "Unsupported or invalid record schema."
	for run in book.runs:
		if typeof(run) != TYPE_DICTIONARY or typeof(run.get("route")) != TYPE_STRING \
				or run.route.strip_edges().is_empty() or run.route.length() > 64:
			return "Invalid run route."
		for key in ["distanceMeters", "cleanPassChain", "score", "completedUnixSeconds"]:
			if not _valid_integer(run.get(key)):
				return "Invalid run field: " + key
	return ""


static func encode(book: Dictionary) -> Dictionary:
	var error := _validate(book)
	if not error.is_empty():
		return _error(error)
	var payload := JSON.stringify(book)
	var text := JSON.stringify({"payload": payload, "checksum": payload.sha256_text()})
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return _error("Record file exceeds the 1 MB size limit.")
	return {"ok": true, "value": text}


static func decode(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return _error("Record file exceeds the 1 MB size limit.")
	var parser := JSON.new()
	if parser.parse(text) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return _error("Invalid record envelope.")
	var envelope: Dictionary = parser.data
	if typeof(envelope.get("payload")) != TYPE_STRING or typeof(envelope.get("checksum")) != TYPE_STRING:
		return _error("Invalid record envelope.")
	var payload: String = envelope.payload
	if payload.sha256_text() != envelope.checksum:
		return _error("Record checksum mismatch.")
	if parser.parse(payload) != OK:
		return _error("Invalid record payload.")
	var error := _validate(parser.data)
	if not error.is_empty():
		return _error(error)
	return {"ok": true, "value": parser.data}


static func _read_book(file_path: String) -> Dictionary:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return _error("Cannot open records: " + error_string(FileAccess.get_open_error()))
	if file.get_length() > MAX_BYTES:
		return _error("Record file exceeds the 1 MB size limit.")
	var data := file.get_buffer(file.get_length())
	if file.get_error() != OK:
		return _error("Cannot read records: " + error_string(file.get_error()))
	return decode(data.get_string_from_utf8())


func load_book() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true, "value": {"schemaVersion": 1, "runs": []}}
	return _read_book(path)


func save_book(book: Dictionary) -> Dictionary:
	var encoded := encode(book)
	if not encoded.ok:
		return encoded
	return AtomicFile.write(path, encoded.value)


func summarize(route: String) -> Dictionary:
	if route.strip_edges().is_empty() or route.length() > 64:
		return _error("Invalid route.")
	var loaded := load_book()
	if not loaded.ok:
		return loaded
	var summary := {"runCount": 0, "bestDistanceMeters": 0, "bestCleanPassChain": 0, "bestScore": 0}
	for run in loaded.value.runs:
		if run.route != route:
			continue
		summary.runCount += 1
		summary.bestDistanceMeters = maxi(summary.bestDistanceMeters, int(run.distanceMeters))
		summary.bestCleanPassChain = maxi(summary.bestCleanPassChain, int(run.cleanPassChain))
		summary.bestScore = maxi(summary.bestScore, int(run.score))
	return {"ok": true, "value": summary}


func restore(text: String) -> Dictionary:
	var decoded := decode(text)
	return save_book(decoded.value) if decoded.ok else decoded


func export_text() -> Dictionary:
	var loaded := load_book()
	return encode(loaded.value) if loaded.ok else loaded


func restore_file(source_path: String) -> Dictionary:
	var loaded := _read_book(source_path)
	return save_book(loaded.value) if loaded.ok else loaded


func reset() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true}
	var result := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return {"ok": true} if result == OK else _error("Cannot remove records: " + error_string(result))
