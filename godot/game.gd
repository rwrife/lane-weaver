extends Node2D

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const RunHistory = preload("res://godot/presentation/run_history.gd")
const WIDTH := 1280.0
const CITY_NAME := "Coastal Metropolis"
const BRAKE_PAD := Rect2(26, 604, 164, 90)
const GAS_PAD := Rect2(1090, 604, 164, 90)

var run := RunState.new()
var records := RecordStore.new()
var record_error := ""
var record_summary := ""
var font: Font
var steering_touch := -1
var touch_steer := 0.
var brake_touch := -1
var gas_touch := -1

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
	var steer := Input.get_axis("ui_left", "ui_right")
	steer += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	run.tick(delta, float(gas_touch >= 0 or Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W)),
		float(Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S)),
		steer + touch_steer, float(_braking()))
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
	_clear_touches()
	run.start(randi(), RouteRules.Route.COASTAL_METROPOLIS)
	$Chase.present(run,0.)


func _braking() -> bool:
	return brake_touch >= 0 or Input.is_action_pressed("brake")


func _clear_touches() -> void:
	brake_touch = -1
	gas_touch = -1
	steering_touch = -1
	touch_steer = 0.


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_touches()


func _touch(event: InputEventScreenTouch) -> void:
	if not event.pressed or event.canceled:
		if event.index == steering_touch:
			steering_touch = -1
			touch_steer = 0.
		elif event.index == brake_touch:
			brake_touch = -1
		elif event.index == gas_touch:
			gas_touch = -1
	elif not run.running or run.game_over:
		_start_run()
	elif not run.paused:
		if BRAKE_PAD.has_point(event.position):
			brake_touch = event.index
		elif GAS_PAD.has_point(event.position):
			gas_touch = event.index
		elif steering_touch < 0:
			steering_touch = event.index
			touch_steer = -1. if event.position.x < WIDTH * .5 else 1.


func _unhandled_input(event: InputEvent) -> void:
	if history.visible:
		if event.is_action_pressed("ui_cancel"):
			_close_history()
		return
	# Space is also a default UI accept key. It must not restart or unpause a ride.
	if event.is_action_pressed("brake"):
		return
	if event.is_action_pressed("ui_accept"):
		if not run.running or run.game_over:
			_start_run()
		elif run.paused:
			run.toggle_pause()
	elif event.is_action_pressed("ui_cancel"):
		_clear_touches()
		run.toggle_pause()
	elif event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag and event.index == steering_touch:
		touch_steer = -1. if event.position.x < WIDTH * .5 else 1.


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
		draw_rect(Rect2(32,449,432,94),ink)
		label("Left / Right or A / D     Hold to steer freely",56,475,16)
		label("Up / W     Accelerate       Space     Brake",56,501,16)
		label("Down / S     Wheelie       Esc     Pause",56,527,16)
	elif run.paused:
		draw_rect(Rect2(32,200,380,116),ink)
		label("PAUSED",56,250,34)
		label("Escape or Enter to resume",56,290,20)
	else:
		draw_rect(Rect2(26,26,268,105),ink)
		draw_rect(Rect2(26,26,4,105),gold)
		label("CITY  /  %d m" % int(run.distance),43,54,17)
		label("%d" % roundi(run.speed_mps*3.6),42,98,36)
		label("km/h",120,95,16)
		draw_string(font,Vector2(169,94),"%d pts" % run.score.score,HORIZONTAL_ALIGNMENT_RIGHT,108,16)
		var minimum := run.ride.minimum_mps if run.city else 0.
		var accent := Color("ff8668") if _braking() else gold
		draw_string(font,Vector2(182,54),"MIN %d" % roundi(minimum*3.6),HORIZONTAL_ALIGNMENT_RIGHT,95,15,accent)
		draw_rect(Rect2(43,113,234,4),Color(1,1,1,.22))
		draw_rect(Rect2(43,113,234*run.speed_mps/RunState.HIGH_LIMIT,4),accent)
		draw_rect(Rect2(42+234*minimum/RunState.HIGH_LIMIT,109,2,12),Color.WHITE)
		var status := "HIGH SPEED   " if run.speed_mps > RunState.CRUISE_LIMIT else ""
		if _braking():
			status = "BRAKING"
		elif run.wheelie > .1:
			status += "WHEELIE"
		if not status.is_empty():
			draw_rect(Rect2(26,133,268,32),ink)
			label(status,43,155,15)
		if DisplayServer.is_touchscreen_available():
			draw_rect(BRAKE_PAD,accent if brake_touch >= 0 else ink)
			draw_rect(GAS_PAD,gold if gas_touch >= 0 else ink)
			draw_string(font,Vector2(BRAKE_PAD.position.x,657),"BRAKE",HORIZONTAL_ALIGNMENT_CENTER,
				BRAKE_PAD.size.x,21,ink if brake_touch >= 0 else Color.WHITE)
			draw_string(font,Vector2(GAS_PAD.position.x,657),"GAS",HORIZONTAL_ALIGNMENT_CENTER,
				GAS_PAD.size.x,21,ink if gas_touch >= 0 else Color.WHITE)
	if not record_error.is_empty():
		draw_rect(Rect2(18, 75, 1244, 40), Color("242b33"))
		label(record_error, 32, 103, 18)


func label(text: String, x: float, y: float, size: int) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
