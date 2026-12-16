extends SceneTree

const Store = preload("res://godot/core/record_store.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
	var path := "user://record-test-%d.json" % OS.get_process_id()
	var backup_path := path + ".backup"
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp") or FileAccess.file_exists(backup_path):
		push_error("Record test path already exists")
		quit(1)
		return
	var store := Store.new(path)
	var empty: Dictionary = store.summarize("Desert Canyon")
	check(empty.ok and empty.value.runCount == 0 and empty.value.bestDistanceMeters == 0, "empty route summary")
	check(not store.summarize(" ").ok, "reject empty summary route")
	var book := {"schemaVersion": 1, "runs": [
		{"route": "Desert Canyon", "distanceMeters": 123, "cleanPassChain": 2, "score": 300, "completedUnixSeconds": 42},
		{"route": "Neon Tunnel", "distanceMeters": 999, "cleanPassChain": 9, "score": 900, "completedUnixSeconds": 43},
		{"route": "Desert Canyon", "distanceMeters": 100, "cleanPassChain": 5, "score": 400, "completedUnixSeconds": 44},
	]}
	check(store.load_book().value.runs.is_empty(), "missing records start empty")
	check(store.save_book(book).ok, "save records")
	check(store.load_book().value.runs[0].score == 300, "load records")
	var summary: Dictionary = store.summarize("Desert Canyon")
	check(summary.ok and summary.value.runCount == 2 and summary.value.bestDistanceMeters == 123 \
		and summary.value.bestCleanPassChain == 5 and summary.value.bestScore == 400, "route summary uses independent bests")
	check(store.summarize("Coastal Metropolis").value.runCount == 0, "summary excludes other routes")
	var exported: Dictionary = Store.encode(book)
	check(exported.ok and Store.decode(exported.value).ok, "export round trip")
	var saved_export: Dictionary = store.export_text()
	check(saved_export.ok and Store.decode(saved_export.value).value.runs.size() == 3, "export saved records")
	check(not store.restore_file(backup_path).ok and store.load_book().value.runs[0].score == 300, "missing backup preserves records")
	var backup := FileAccess.open(backup_path, FileAccess.WRITE)
	backup.store_string(saved_export.value)
	backup.close()
	var tampered: String = exported.value.replace("300", "900")
	check(not Store.decode(tampered).ok, "reject tampering")
	check(not store.restore(tampered).ok and store.load_book().value.runs[0].score == 300, "bad restore preserves saved records")
	book.runs[0].score = 400
	check(store.save_book(book).ok and store.load_book().value.runs[0].score == 400, "replace existing records")
	check(store.restore_file(backup_path).ok and store.load_book().value.runs[0].score == 300, "restore valid backup file")
	backup = FileAccess.open(backup_path, FileAccess.WRITE)
	backup.store_string(tampered)
	backup.close()
	check(not store.restore_file(backup_path).ok and store.load_book().value.runs[0].score == 300, "corrupt backup preserves records")
	backup = FileAccess.open(backup_path, FileAccess.WRITE)
	backup.store_string("x".repeat(Store.MAX_BYTES + 1))
	backup.close()
	check(not store.restore_file(backup_path).ok and store.load_book().value.runs[0].score == 300, "oversized backup preserves records")
	check(store.restore(exported.value).ok and store.load_book().value.runs[0].score == 300, "restore valid export")
	check(not Store.decode("{}").ok, "reject malformed envelope")
	check(not Store.decode("x".repeat(Store.MAX_BYTES + 1)).ok, "reject oversized input")
	var wrong_schema := JSON.stringify({"schemaVersion": 2, "runs": []})
	check(not Store.decode(JSON.stringify({"payload": wrong_schema, "checksum": wrong_schema.sha256_text()})).ok, "reject unsupported schema")
	book.runs[0].score = -1
	check(not Store.encode(book).ok, "reject invalid run")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("invalid records")
	corrupt.close()
	check(not store.summarize("Desert Canyon").ok, "summary surfaces invalid record data")
	check(not store.export_text().ok, "export surfaces invalid record data")
	var bad_path_store := Store.new("user://missing-record-dir-%d/records.json" % OS.get_process_id())
	book.runs[0].score = 1
	check(not bad_path_store.save_book(book).ok, "surface write failure")
	check(store.reset().ok and store.load_book().value.runs.is_empty(), "reset removes records")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	if failures == 0:
		print("Godot record store tests passed")
	quit(1 if failures else 0)
