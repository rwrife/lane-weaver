extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func action(name: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event


func _initialize() -> void:
	var path := "user://game-record-test-%d.json" % OS.get_process_id()
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp"):
		push_error("Game record test path already exists")
		quit(1)
		return
	var scene = load("res://godot/main.tscn").instantiate()
	scene.records = RecordStore.new(path)
	root.add_child(scene)
	scene._refresh_records()
	check(scene.record_summary == "NO RECORDS YET", "empty history is shown")
	scene._unhandled_input(action("ui_accept"))
	check(scene.run.running, "accept starts a run")
	scene._unhandled_input(action("ui_left"))
	check(scene.run.motion.target_lane == 0, "left changes lanes")
	scene._unhandled_input(action("ui_cancel"))
	check(scene.run.paused, "cancel pauses")
	scene._unhandled_input(action("ui_accept"))
	check(not scene.run.paused, "accept resumes")
	scene.run.start(123, RouteRules.Route.DESERT_CANYON)
	scene.run.spawn_vehicle(1, 0.0)
	scene.run.tick(0.0)
	check(scene.run.game_over, "collision ends run")
	scene._unhandled_input(action("ui_accept"))
	check(scene.run.running and not scene.run.game_over and scene.run.distance == 0.0, "accept restarts")
	scene.run.distance = 123.8
	scene.run.score.clean_pass(100)
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	var book: Dictionary = scene.records.load_book()
	check(book.ok and book.value.runs.size() == 1, "completed run is persisted")
	if book.ok and book.value.runs.size() == 1:
		var saved: Dictionary = book.value.runs[0]
		check(saved.route == "Desert Canyon" and saved.distanceMeters == 123 and saved.score == 100 \
			and saved.cleanPassChain == 1, "saved run retains best chain after collision")
	check(scene.record_summary.contains("123 m") and scene.record_summary.contains("CLEAN CHAIN 1") \
		and scene.record_summary.contains("SCORE 100") and scene.record_summary.contains("RUNS 1"), \
		"saved run updates visible personal bests")
	scene._process(0.0)
	check(scene.records.load_book().value.runs.size() == 1, "completed run is saved only once")
	scene._unhandled_input(action("ui_accept"))
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	check(scene.records.load_book().value.runs.size() == 2, "subsequent run is saved")
	var full_book := {"schemaVersion": 1, "runs": []}
	for i in range(RecordStore.MAX_RUNS):
		full_book.runs.append({
			"route": "Desert Canyon", "distanceMeters": i, "cleanPassChain": 0,
			"score": 0, "completedUnixSeconds": 1,
		})
	check(scene.records.save_book(full_book).ok, "save full history")
	var full_text := FileAccess.get_file_as_string(path)
	scene._unhandled_input(action("ui_accept"))
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	check(scene.record_error.contains("full") and FileAccess.get_file_as_string(path) == full_text, \
		"full history is preserved and reported")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("invalid records")
	corrupt.close()
	scene._unhandled_input(action("ui_accept"))
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	check(not scene.record_error.is_empty() and FileAccess.get_file_as_string(path) == "invalid records", \
		"invalid history is preserved and reported")
	scene._refresh_records()
	check(scene.record_summary == "RECORDS UNAVAILABLE" and scene.record_error.contains("unavailable"), \
		"damaged history is not presented as empty")
	var bad_store := RecordStore.new("user://missing-game-record-dir-%d/records.json" % OS.get_process_id())
	scene.records = bad_store
	scene._unhandled_input(action("ui_accept"))
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	check(not scene.record_error.is_empty(), "write failure is visible")
	scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures == 0:
		print("Godot game scene tests passed")
	quit(1 if failures else 0)
