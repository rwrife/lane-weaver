extends RefCounted

const AtomicFile = preload("res://godot/core/atomic_file.gd")
const Bindings = preload("res://godot/core/ride_bindings.gd")
const MAX_BYTES := 65536

var path: String


func _init(settings_path: String = "user://settings.json") -> void:
	path = settings_path


static func defaults() -> Dictionary:
	return {
		"schemaVersion": 1,
		"reducedMotion": false,
		"cameraShake": true,
		"limitFlashes": true,
		"highContrast": false,
		"tiltSteering": false,
		"muteAll": false,
		"musicVolume": 0.65,
		"sfxVolume": 0.7,
		"textScale": 1.0,
		"route": 0,
	}.merged(Bindings.defaults())


static func _number_between(value: Variant, lower: float, upper: float) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) \
		and is_finite(float(value)) and float(value) >= lower and float(value) <= upper


static func _integer_between(value: Variant, lower: float, upper: float) -> bool:
	return _number_between(value, lower, upper) and floorf(float(value)) == float(value)


static func _validate(settings: Variant) -> String:
	if typeof(settings) != TYPE_DICTIONARY or settings.get("schemaVersion") != 1:
		return "Unsupported or invalid settings schema."
	for key in ["reducedMotion", "cameraShake", "limitFlashes", "highContrast", "tiltSteering", "muteAll"]:
		if typeof(settings.get(key)) != TYPE_BOOL:
			return "Invalid settings field: " + key
	for key in ["musicVolume", "sfxVolume"]:
		if not _number_between(settings.get(key), 0.0, 1.0):
			return "Invalid settings field: " + key
	if not _number_between(settings.get("textScale"), 0.8, 1.6):
		return "Invalid settings field: textScale"
	if not _integer_between(settings.get("route"), 0.0, 2.0):
		return "Invalid settings field: route"
	return Bindings.validate(settings)


# Version 1 originally stored only the two steering keys. Keep required
# fields required and add missing options in memory, never on disk at load.
static func _upgrade(settings: Dictionary) -> Dictionary:
	var additions := Bindings.defaults()
	additions.erase("leftKey")
	additions.erase("rightKey")
	additions.cameraShake = true
	return settings.merged(additions)


func load_settings() -> Dictionary:
	if not FileAccess.file_exists(path):
		var parent := DirAccess.open(path.get_base_dir())
		if parent == null:
			return {"ok": false, "error": "Cannot open settings directory: " + error_string(DirAccess.get_open_error())}
		return {"ok": true, "value": defaults()}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Cannot open settings: " + error_string(FileAccess.get_open_error())}
	if file.get_length() > MAX_BYTES:
		return {"ok": false, "error": "Settings file exceeds the 64 KB size limit."}
	var data := file.get_buffer(file.get_length())
	if file.get_error() != OK:
		return {"ok": false, "error": "Cannot read settings: " + error_string(file.get_error())}
	var parser := JSON.new()
	if parser.parse(data.get_string_from_utf8()) != OK:
		return {"ok": false, "error": "Settings contain invalid JSON."}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid settings."}
	var settings := _upgrade(parser.data)
	var error := _validate(settings)
	if not error.is_empty():
		return {"ok": false, "error": error}
	return {"ok": true, "value": settings}


func save_settings(settings: Dictionary) -> Dictionary:
	var error := _validate(_upgrade(settings))
	if not error.is_empty():
		return {"ok": false, "error": error}
	var encoded := JSON.stringify(settings)
	if encoded.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok": false, "error": "Settings file exceeds the 64 KB size limit."}
	return AtomicFile.write(path, encoded)
