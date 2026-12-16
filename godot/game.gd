extends Node2D

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const RunHistory = preload("res://godot/presentation/run_history.gd")
const WIDTH := 1280.0
const CITY_NAME := "Coastal Metropolis"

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
	run.tick(delta, Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W),
		Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S))
	$Chase.present(run,delta)
	if not was_game_over and run.game_over:
		_save_run()
	if run.game_over and not history.visible and not $Chase.showing_crash():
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
		"route": CITY_NAME,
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
	var result: Dictionary = records.summarize(CITY_NAME)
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
	run.start(randi(), RouteRules.Route.COASTAL_METROPOLIS)
	$Chase.present(run,0.)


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
	var ink := Color(.045,.065,.078,.90)
	var gold := Color("f5ba66")
	if $Chase.showing_crash():
		draw_rect(Rect2(26,26,288,46),ink)
		label("Enter or tap to ride again",43,56,18)
	elif not run.running or run.game_over:
		draw_rect(Rect2(32,178,432,263),ink)
		draw_rect(Rect2(32,178,5,263),gold)
		label("COASTAL METROPOLIS   /   CITY RUN",56,217,17)
		label("RUN OVER" if run.game_over else "LANE WEAVER",56,276,43)
		label("Press Enter or tap to ride again" if run.game_over else "Press Enter or tap to ride",56,319,20)
		draw_string(font, Vector2(56,350),record_summary,HORIZONTAL_ALIGNMENT_LEFT,395,14,Color.WHITE)
		draw_rect(Rect2(32,449,432,68),ink)
		label("Left / Right   Steer through open parking bays",56,476,16)
		label("Hold Up / W   Accelerate     Down / S   Wheelie",56,502,16)
	elif run.paused:
		draw_rect(Rect2(32,200,380,116),ink)
		label("PAUSED",56,250,34)
		label("Escape or Enter to resume",56,290,20)
	else:
		draw_rect(Rect2(26,26,252,89),ink)
		draw_rect(Rect2(26,26,4,89),gold)
		label("CITY RUN    /    %d m" % int(run.distance),43,54,17)
		label("%d" % roundi(run.speed_mps*3.6),42,98,36)
		label("km/h     %d pts" % run.score.score,121,94,17)
		if run.speed_mps > RunState.CRUISE_LIMIT or run.wheelie > .1:
			draw_rect(Rect2(26,117,252,32),ink)
			label(("HIGH SPEED   " if run.speed_mps > RunState.CRUISE_LIMIT else "") + \
				("WHEELIE" if run.wheelie > .1 else ""),43,139,15)
	if not record_error.is_empty():
		draw_rect(Rect2(18, 75, 1244, 40), Color("242b33"))
		label(record_error, 32, 103, 18)


func label(text: String, x: float, y: float, size: int) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
