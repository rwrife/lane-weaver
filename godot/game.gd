extends Node2D

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const SettingsStore = preload("res://godot/core/settings_store.gd")
const RouteAudio = preload("res://godot/presentation/route_audio.gd")
const RunHistory = preload("res://godot/presentation/run_history.gd")
const RideControls = preload("res://godot/presentation/ride_controls.gd")
const RideHud = preload("res://godot/presentation/ride_hud.gd")
const HIT_STOP := .07
const CITY_NAME := "Coastal Metropolis"

var run := RunState.new()
var records := RecordStore.new()
var settings := SettingsStore.new()
var record_error := ""
var record_summary := ""
var font: Font
var hit_stop := 0.
var shown_damage := 0.

@onready var controls: RideControls = $RideControls
@onready var hud: RideHud = $RideHud
@onready var audio: RouteAudio = $RouteAudio
@onready var fullscreen: Button = $Interface/Fullscreen
@onready var records_button: Button = $Interface/RecordsButton
@onready var history: RunHistory = $Interface/RunHistory


func _ready() -> void:
	font = ThemeDB.fallback_font
	var loaded := settings.load_settings()
	if not loaded.ok:
		push_warning("Could not read audio settings; starting muted: " + loaded.error)
	var mix: Dictionary = loaded.value if loaded.ok else SettingsStore.defaults()
	audio.configure(RouteRules.Route.COASTAL_METROPOLIS, mix.musicVolume, mix.sfxVolume, not loaded.ok or mix.muteAll)
	run.car_passed.connect(audio.play_pass)
	$Chase.reduced_motion = loaded.ok and mix.reducedMotion
	run.car_wrecked.connect(_smash)
	run.scored.connect(hud.award)
	run.scored.connect(func(kind: StringName, _points: int) -> void: audio.play_award(kind, run.score.multiplier))
	$Chase.exploded.connect(audio.play_wreck)
	controls.boost_requested.connect(run.ignite_boost)
	records_button.pressed.connect(_open_history)
	history.back_requested.connect(_close_history)
	if OS.has_feature("web") and JavaScriptBridge.get_interface("document").fullscreenEnabled:
		fullscreen.show()
		fullscreen.pressed.connect(_toggle_fullscreen)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh_records()
	queue_redraw()


func _layout() -> void:
	records_button.position.x = 56. + _menu_offset()
	queue_redraw()


func _menu_offset() -> float:
	var size := get_viewport_rect().size
	return (size.x - 432.) * .5 - 32. if size.x < size.y else 0.


func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _process(delta: float) -> void:
	# A browser can enter or exit fullscreen without changing the canvas size.
	if fullscreen.visible:
		fullscreen.text = "Exit full screen" if get_window().mode == Window.MODE_FULLSCREEN else "Full screen"
	var was_game_over: bool = run.game_over
	var steer := Input.get_axis("ui_left", "ui_right")
	steer += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var gas := Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W)
	var lift := Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S)
	var throttle := 1. if gas else controls.throttle
	var brake := _brake_strength()
	var ride_delta := delta
	if hit_stop > 0. and not run.paused:
		hit_stop -= delta
		ride_delta *= .2
	run.tick(ride_delta, throttle, 1. if lift else controls.lift, steer + controls.steer, brake)
	if run.running and not run.paused and not run.game_over:
		audio.update_music($Chase.rush, run.score.multiplier, delta)
		audio.update_engine(run.speed_mps, 0. if brake > 0. else throttle, delta)
	$Chase.present(run,delta if run.game_over else ride_delta)
	controls.visible = run.running and not run.paused and not run.game_over
	hud.visible = controls.visible
	if controls.visible:
		audio.update_boost($Chase.rush)
		controls.show_boost(run.boost, run.can_boost(), run.boosting)
		hud.present(run.score.multiplier, run.score.combo_left / run.score.COMBO_SECONDS, delta)
	if not was_game_over and run.game_over:
		audio.crash()
		controls.clear()
		_save_run()
	if run.game_over and not history.visible and not $Chase.showing_crash():
		records_button.show()
	queue_redraw()


func _smash(index: int, offset_x: float) -> void:
	hit_stop = HIT_STOP * (2.5 if run.traffic[index].tanker else 1.)
	$Chase.smash(run, index, offset_x)
	audio.play_wreck(run.traffic[index].tanker)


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
	controls.clear()
	hud.clear()
	hit_stop = 0.
	shown_damage = 0.
	run.start(randi(), RouteRules.Route.COASTAL_METROPOLIS)
	audio.start_ride(run.speed_mps)
	$Chase.present(run,0.)


func _toggle_pause() -> void:
	if run.running and not run.game_over:
		run.toggle_pause()
		audio.set_paused(run.paused)


func _brake_strength() -> float:
	return 1. if Input.is_action_pressed("brake") else controls.brake


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and controls:
		controls.clear()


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
			_toggle_pause()
		else:
			run.ignite_boost()
	elif event.is_action_pressed("boost"):
		run.ignite_boost()
	elif event.is_action_pressed("ui_cancel"):
		controls.clear()
		_toggle_pause()
	elif not run.running or run.game_over:
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			_start_run()
	elif not run.paused:
		controls.handle(event)


func _draw() -> void:
	var ink := Color(.045,.065,.078,.90)
	var gold := Color("f5ba66")
	if $Chase.showing_crash():
		draw_rect(Rect2(26,26,288,46),ink)
		label("Enter or tap to ride again",43,56,18)
		_draw_damage(get_viewport_rect().size)
	elif not run.running or run.game_over:
		draw_set_transform(Vector2(_menu_offset(), 0.))
		draw_rect(Rect2(32,178,432,263),ink)
		draw_rect(Rect2(32,178,5,263),gold)
		label("SCORE  %d" % run.score.score if run.game_over else "COASTAL METROPOLIS   /   CITY RUN",56,217,17)
		if run.game_over and $Chase.crash:
			draw_string(font,Vector2(250,217),"DAMAGE " + dollars($Chase.crash.damage),HORIZONTAL_ALIGNMENT_RIGHT,195,17,Color("ff8668"))
		label("RUN OVER" if run.game_over else "LANE WEAVER",56,276,43)
		label("Press Enter or tap to ride again" if run.game_over else "Press Enter or tap to ride",56,319,20)
		draw_string(font, Vector2(56,350),record_summary,HORIZONTAL_ALIGNMENT_LEFT,395,14,Color.WHITE)
		draw_rect(Rect2(32,449,432,121),ink)
		if DisplayServer.is_touchscreen_available() or get_viewport_rect().size.aspect() < 1.:
			label("Left thumb: slide to steer",56,475,20)
			label("Right thumb: slide up for gas, then lift",56,501,20)
			label("Slide down to brake, let go to coast",56,527,20)
			label("Skim cars to fill BOOST, then smash them",56,553,20)
		else:
			label("Left / Right or A / D     Hold to steer freely",56,475,16)
			label("Up / W     Accelerate       Space     Brake",56,501,16)
			label("Down / S     Wheelie       Esc     Pause",56,527,16)
			label("E / Enter     BOOST: skim cars to fill it, then smash them",56,553,14)
		draw_set_transform(Vector2.ZERO)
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
		var accent := Color("ff8668") if _brake_strength() > 0. else gold
		draw_string(font,Vector2(182,54),"MIN %d" % roundi(minimum*3.6),HORIZONTAL_ALIGNMENT_RIGHT,95,15,accent)
		draw_rect(Rect2(43,113,234,4),Color(1,1,1,.22))
		draw_rect(Rect2(43,113,234*minf(1.,run.speed_mps/RunState.HIGH_LIMIT),4),accent)
		draw_rect(Rect2(42+234*minimum/RunState.HIGH_LIMIT,109,2,12),Color.WHITE)
		var status := "SMASH THROUGH!" if run.boosting else "HIGH SPEED   " if run.speed_mps > RunState.CRUISE_LIMIT else ""
		if run.boosting:
			pass
		elif _brake_strength() > 0.:
			status = "BRAKING"
		elif run.wheelie > .1:
			status += "WHEELIE"
		if not status.is_empty():
			draw_rect(Rect2(26,133,268,32),ink)
			label(status,43,155,15)
	if not record_error.is_empty():
		draw_rect(Rect2(18, 75, 1244, 40), Color("242b33"))
		label(record_error, 32, 103, 18)


func dollars(amount: int) -> String:
	var digits := str(amount)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return "$" + digits


func _draw_damage(size: Vector2) -> void:
	shown_damage = move_toward(shown_damage, $Chase.crash.damage, 1800.)
	var y := size.y - 74.
	var total := dollars(int(shown_damage))
	draw_string_outline(font,Vector2(0,y),total,HORIZONTAL_ALIGNMENT_CENTER,size.x,64,12,Color(0,0,0,.8))
	draw_string(font,Vector2(0,y),total,HORIZONTAL_ALIGNMENT_CENTER,size.x,64,Color("ff8a4c"))
	var count: int = $Chase.crash.wrecks
	var caption := "DAMAGE   /   %d CAR%s WRECKED" % [count, "" if count == 1 else "S"]
	draw_string_outline(font,Vector2(0,y+34),caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,20,8,Color(0,0,0,.8))
	draw_string(font,Vector2(0,y+34),caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,20)


func label(text: String, x: float, y: float, size: int) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
