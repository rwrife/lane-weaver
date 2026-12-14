extends SceneTree

const Store = preload("res://godot/core/record_store.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
	var path := "user://record-test-%d.json" % OS.get_process_id()
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp"):
		push_error("Record test path already exists")
		quit(1)
		return
	var store := Store.new(path)
	var book := {"schemaVersion": 1, "runs": [
		{"route": "Desert Canyon", "distanceMeters": 123, "cleanPassChain": 2, "score": 300, "completedUnixSeconds": 42}
	]}
	check(store.load_book().value.runs.is_empty(), "missing records start empty")
	check(store.save_book(book).ok, "save records")
	check(store.load_book().value.runs[0].score == 300, "load records")
	var exported: Dictionary = Store.encode(book)
	check(exported.ok and Store.decode(exported.value).ok, "export round trip")
	var tampered: String = exported.value.replace("300", "900")
	check(not Store.decode(tampered).ok, "reject tampering")
	check(not store.restore(tampered).ok and store.load_book().value.runs[0].score == 300, "bad restore preserves saved records")
	book.runs[0].score = 400
	check(store.save_book(book).ok and store.load_book().value.runs[0].score == 400, "replace existing records")
	check(store.restore(exported.value).ok and store.load_book().value.runs[0].score == 300, "restore valid export")
	check(not Store.decode("{}").ok, "reject malformed envelope")
	check(not Store.decode("x".repeat(Store.MAX_BYTES + 1)).ok, "reject oversized input")
	var wrong_schema := JSON.stringify({"schemaVersion": 2, "runs": []})
	check(not Store.decode(JSON.stringify({"payload": wrong_schema, "checksum": wrong_schema.sha256_text()})).ok, "reject unsupported schema")
	book.runs[0].score = -1
	check(not Store.encode(book).ok, "reject invalid run")
	var bad_path_store := Store.new("user://missing-record-dir-%d/records.json" % OS.get_process_id())
	book.runs[0].score = 1
	check(not bad_path_store.save_book(book).ok, "surface write failure")
	check(store.reset().ok and store.load_book().value.runs.is_empty(), "reset removes records")
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	if failures == 0:
		print("Godot record store tests passed")
	quit(1 if failures else 0)
