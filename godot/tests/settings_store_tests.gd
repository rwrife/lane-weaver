extends SceneTree

const Store = preload("res://godot/core/settings_store.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
	var path := "user://settings-test-%d.json" % OS.get_process_id()
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp"):
		push_error("Settings test path already exists")
		quit(1)
		return
	var store := Store.new(path)
	var initial: Dictionary = store.load_settings()
	check(initial.ok and not initial.value.tiltSteering and initial.value.limitFlashes, "safe defaults")
	var settings: Dictionary = Store.defaults()
	settings.reducedMotion = true
	settings.route = 2
	settings.textScale = 1.4
	check(store.save_settings(settings).ok, "save settings")
	var loaded: Dictionary = store.load_settings()
	check(loaded.ok and loaded.value.reducedMotion and loaded.value.route == 2 and is_equal_approx(loaded.value.textScale, 1.4), "round trip")
	settings.musicVolume = 1.5
	check(not store.save_settings(settings).ok and store.load_settings().value.musicVolume == 0.65, "invalid save preserves data")
	settings.musicVolume = 0.65
	settings.leftKey = 0
	check(not store.save_settings(settings).ok, "reject invalid key")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	check(not store.load_settings().ok, "report corrupt settings")
	var missing := Store.new("user://missing-settings-dir-%d/settings.json" % OS.get_process_id())
	check(not missing.load_settings().ok and not missing.save_settings(Store.defaults()).ok, "report inaccessible directory")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "remove test file")
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	if failures == 0:
		print("Godot settings store tests passed")
	quit(1 if failures else 0)
