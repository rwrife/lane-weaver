extends RefCounted


static func write(path: String, text: String) -> Dictionary:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Cannot open temporary file: " + error_string(FileAccess.get_open_error())}
	file.store_string(text)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return {"ok": false, "error": "Cannot write temporary file: " + error_string(write_error)}
	var move_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if move_error != OK:
		return {"ok": false, "error": "Cannot replace file: " + error_string(move_error)}
	return {"ok": true}
