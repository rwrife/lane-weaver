extends Node2D

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const RunHistory = preload("res://godot/presentation/run_history.gd")
const WIDTH := 1280.0
const HEIGHT := 720.0
const HORIZON := 215.0
const PLAYER_Y := 640.0

var run := RunState.new()
var records := RecordStore.new()
var record_error := ""
var record_summary := ""
var font: Font

@onready var records_button: Button = $Interface/RecordsButton
@onready var history: RunHistory = $Interface/RunHistory


func _ready() -> void:
	font = ThemeDB.fallback_font
	records_button.pressed.connect(_open_history)
	history.back_requested.connect(_close_history)
	_refresh_records()
	queue_redraw()


func _process(delta: float) -> void:
	var was_game_over: bool = run.game_over
	run.tick(delta)
	if not was_game_over and run.game_over:
		_save_run()
		records_button.show()
	queue_redraw()


func _save_run() -> void:
	var loaded: Dictionary = records.load_book()
	if not loaded.ok:
		_record_failed(loaded.error)
		return
	var book: Dictionary = loaded.value
	if book.runs.size() >= RecordStore.MAX_RUNS:
		_record_failed("Record history is full.")
		return
	book.runs.append({
		"route": "Desert Canyon",
		"distanceMeters": int(run.distance),
		"cleanPassChain": run.score.best_clean_pass_chain,
		"score": run.score.score,
		"completedUnixSeconds": int(Time.get_unix_time_from_system()),
	})
	var saved: Dictionary = records.save_book(book)
	if not saved.ok:
		_record_failed(saved.error)
	else:
		record_error = ""
		_refresh_records()


func _refresh_records() -> void:
	var result: Dictionary = records.summarize("Desert Canyon")
	if not result.ok:
		record_summary = "RECORDS UNAVAILABLE"
		record_error = "Records unavailable: " + result.error
		push_warning(record_error)
		return
	var summary: Dictionary = result.value
	if summary.runCount == 0:
		record_summary = "NO RECORDS YET"
	else:
		record_summary = "BEST %d m    CLEAN CHAIN %d    SCORE %d    RUNS %d" % [
			summary.bestDistanceMeters, summary.bestCleanPassChain, summary.bestScore, summary.runCount]


func _record_failed(message: String) -> void:
	record_error = "Records not saved: " + message
	push_warning(record_error)


func _open_history() -> void:
	records_button.hide()
	history.open(records)


func _close_history() -> void:
	history.hide()
	records_button.show()


func _start_run() -> void:
	records_button.hide()
	run.start(randi(), RouteRules.Route.DESERT_CANYON)


func _unhandled_input(event: InputEvent) -> void:
	if history.visible:
		if event.is_action_pressed("ui_cancel"):
			_close_history()
		return
	if event.is_action_pressed("ui_accept"):
		if not run.running or run.game_over:
			_start_run()
		elif run.paused:
			run.toggle_pause()
	elif event.is_action_pressed("ui_cancel"):
		run.toggle_pause()
	elif event.is_action_pressed("ui_left"):
		run.shift(-1)
	elif event.is_action_pressed("ui_right"):
		run.shift(1)
	elif event is InputEventScreenTouch and event.pressed:
		if not run.running or run.game_over:
			_start_run()
		elif not run.paused:
			run.shift(-1 if event.position.x < WIDTH * 0.5 else 1)


func _draw() -> void:
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), Color("eabf85"))
	draw_rect(Rect2(0, HORIZON, WIDTH, HEIGHT - HORIZON), Color("b96f43"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(520, HORIZON), Vector2(760, HORIZON),
		Vector2(1160, HEIGHT), Vector2(120, HEIGHT)
	]), Color("333a42"))
	for lane in [-1, 1]:
		draw_line(Vector2(WIDTH * 0.5 + lane * 40, HORIZON),
			Vector2(WIDTH * 0.5 + lane * 173, HEIGHT), Color("e1d8b8"), 4.0)
	if run.running:
		for vehicle in run.vehicles:
			if not vehicle.active or vehicle.distance < -4.0 or vehicle.distance > 75.0:
				continue
			var perspective: float = clampf(1.0 - vehicle.distance / 75.0, 0.0, 1.0)
			var y := lerpf(HORIZON, PLAYER_Y, perspective)
			var lane_spacing := lerpf(40.0, 170.0, perspective)
			var vehicle_size := Vector2(lerpf(12.0, 68.0, perspective), lerpf(12.0, 92.0, perspective))
			var x: float = WIDTH * 0.5 + (vehicle.lane - 1) * lane_spacing
			draw_rect(Rect2(Vector2(x - vehicle_size.x * 0.5, y - vehicle_size.y), vehicle_size), Color("c2473b"))
		var player_x: float = WIDTH * 0.5 + (run.motion.position - 1.0) * 170.0
		draw_rect(Rect2(player_x - 17.0, PLAYER_Y - 70.0, 34.0, 70.0), Color("6ce0d4"))
		draw_rect(Rect2(18, 18, 610, 50), Color("242b33"))
		label("DISTANCE  %d m     SCORE  %d    x%d" % [int(run.distance), run.score.score, run.score.multiplier], 32, 54, 28)
	if not run.running:
		label("LANE WEAVER", 470, 310, 48)
		label("Press Enter or tap to ride", 435, 365, 26)
	elif run.game_over:
		label("RUN OVER", 500, 300, 48)
		label("Press Enter or tap to ride again", 400, 355, 26)
	elif run.paused:
		label("PAUSED", 535, 300, 48)
		label("Press Escape or Enter to resume", 410, 355, 26)
	else:
		label("ARROWS: STEER     ESC: PAUSE", 430, 690, 20)
	if not run.running or run.game_over:
		draw_rect(Rect2(100, 415, 1080, 48), Color("242b33"))
		draw_string(font, Vector2(115, 446), record_summary, HORIZONTAL_ALIGNMENT_CENTER, 1050, 20, Color.WHITE)
	if not record_error.is_empty():
		draw_rect(Rect2(18, 75, 1244, 40), Color("242b33"))
		label(record_error, 32, 103, 18)


func label(text: String, x: float, y: float, size: int) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
