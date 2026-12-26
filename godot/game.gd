extends Node2D

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const SettingsStore = preload("res://godot/core/settings_store.gd")
const RouteAudio = preload("res://godot/presentation/route_audio.gd")
const RunHistory = preload("res://godot/presentation/run_history.gd")
const RideControls = preload("res://godot/presentation/ride_controls.gd")
const RideHud = preload("res://godot/presentation/ride_hud.gd")
const Bindings = preload("res://godot/core/ride_bindings.gd")
const RideMenu = preload("res://godot/presentation/ride_menu.gd")
const HIT_STOP := .07
const CITY_NAME := "Coastal Metropolis"

var bindings := Bindings.new()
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
@onready var pause_button: Button = $Interface/Pause
@onready var menu: RideMenu = $Interface/Menu
@onready var records_button := menu.records_button
@onready var history: RunHistory = $Interface/RunHistory


func _ready() -> void:
	font = ThemeDB.fallback_font
	menu.setup(settings)
	var mix := menu.prefs
	audio.configure(RouteRules.Route.COASTAL_METROPOLIS, mix.musicVolume, mix.sfxVolume, mix.muteAll)
	menu.preferences_changed.connect(_apply_preferences)
	menu.ride_requested.connect(_ride)
	menu.retry_requested.connect(_start_run)
	menu.history_requested.connect(_open_history)
	pause_button.pressed.connect(_toggle_pause)
	Input.joy_connection_changed.connect(_connection_changed)
	_apply_preferences()
	run.car_passed.connect(audio.play_pass)
	run.car_wrecked.connect(_smash)
	run.scored.connect(hud.award)
	run.scored.connect(func(kind: StringName, _points: int) -> void: audio.play_award(kind, run.score.multiplier))
	$Chase.exploded.connect(audio.play_wreck)
	controls.boost_requested.connect(run.ignite_boost)
	history.back_requested.connect(_close_history)
	if _can_fullscreen():
		fullscreen.show()
		fullscreen.pressed.connect(_toggle_fullscreen)
	get_viewport().size_changed.connect(_layout)
	_refresh_records()
	_home()


func _apply_preferences() -> void:
	var prefs := menu.prefs
	audio.set_volumes(prefs.musicVolume, prefs.sfxVolume, prefs.muteAll)
	$Chase.reduced_motion = prefs.reducedMotion
	$Chase.camera_shake = prefs.cameraShake
	$Chase.wreckage.limit_flashes = prefs.limitFlashes
	hud.reduced_motion = prefs.reducedMotion
	hud.high_contrast = prefs.highContrast
	controls.high_contrast = prefs.highContrast
	_layout()


func _layout() -> void:
	var view := get_viewport_rect().size
	var factor: float = menu.prefs.textScale * (1.3 if view.y > view.x else 1.)
	hud.text_scale = factor
	controls.text_scale = factor
	pause_button.theme = menu.theme
	pause_button.add_theme_font_size_override("font_size", mini(30, roundi(22 * factor)))
	pause_button.size = Vector2(192, 80)
	pause_button.position = Vector2(view.x - pause_button.size.x - 26, 26)
	fullscreen.position.y = 114. if pause_button.visible else 26.
	history.set_readability(factor, menu.prefs.highContrast, menu.theme)
	queue_redraw()


func _home() -> void:
	var details := record_summary if not record_error else record_error
	if run.game_over:
		details = "SCORE %d    DAMAGE %s\n" % [run.score.score, dollars($Chase.crash.damage)] + details
	elif run.paused:
		details = "%d m    /    %d pts" % [int(run.distance), run.score.score]
	menu.home("RUN OVER" if run.game_over else ("PAUSED" if run.paused else "LANE WEAVER"), details)
	records_button.show()
	_layout()


func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _process(delta: float) -> void:
	# A browser can enter or exit fullscreen without changing the canvas size.
	if fullscreen.visible:
		fullscreen.text = "Exit full screen" if get_window().mode == Window.MODE_FULLSCREEN else "Full screen"
	var was_game_over: bool = run.game_over
	var steer := Input.get_axis("left", "right") + controls.steer
	var throttle := maxf(Input.get_action_strength("throttle"), controls.throttle)
	var lift := maxf(Input.get_action_strength("wheelie"), controls.lift)
	var brake := _brake_strength()
	var ride_delta := delta
	if hit_stop > 0. and not run.paused:
		hit_stop -= delta
		ride_delta *= .2
	run.tick(ride_delta, throttle, lift, steer, brake)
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
		_clear_inputs()
		pause_button.hide()
		_save_run()
	if run.game_over and not menu.visible and not history.visible and not $Chase.showing_crash():
		_home()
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
	_prompts()
	menu.hide()
	records_button.hide()
	fullscreen.hide()
	history.open(records)


func _close_history() -> void:
	history.hide()
	menu.show()
	records_button.show()
	records_button.grab_focus()
	fullscreen.visible = _can_fullscreen()


func _can_fullscreen() -> bool:
	return OS.has_feature("web") and JavaScriptBridge.get_interface("document").fullscreenEnabled


func _ride() -> void:
	if run.paused:
		_toggle_pause()
	else:
		_start_run()


func _hide_menu() -> void:
	menu.hide()
	records_button.hide()
	pause_button.show()
	_clear_inputs()
	_prompts()


func _start_run() -> void:
	if run.paused:
		audio.set_paused(false)
	_hide_menu()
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
		if run.paused:
			_clear_inputs()
			pause_button.hide()
			_home()
		else:
			_hide_menu()


func _brake_strength() -> float:
	return maxf(Input.get_action_strength("brake"), controls.brake)


func _clear_inputs() -> void:
	controls.clear()
	bindings.clear()


func _connection_changed(_id: int, connected: bool) -> void:
	if not connected:
		_clear_inputs()
		_device("Keyboard")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and controls:
		_clear_inputs()


func _device(name: String) -> void:
	if menu.device != name:
		menu.device = name
		menu.refresh_prompts()
		_prompts()


func _prompts() -> void:
	var pause := menu.hint("pause")
	pause_button.text = "Pause" if pause.is_empty() else "Pause  " + pause
	_layout()
	controls.boost_hint = menu.hint("boost")
	history.back.text = menu.back.text


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		bindings.key_event(event)
		if event.pressed and not event.echo:
			_device("Keyboard")
	elif (event is InputEventJoypadButton and event.pressed) \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > .2):
		_device("Gamepad")
	elif event is InputEventScreenTouch and event.pressed and not event.canceled:
		_device("Touch")
		# The GUI only emulates a mouse for one thumb. Pause must work
		# while either slider already owns that pointer.
		if pause_button.visible and pause_button.get_global_rect().has_point(event.position):
			_toggle_pause()
			get_viewport().set_input_as_handled()
			return
	if (event is InputEventScreenTouch and (not event.pressed or event.canceled)) \
			or (event is InputEventMouseButton and not event.pressed):
		# Release even when the pointer ends over a GUI button.
		controls.handle(event)
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if menu.visible and menu.page == "Bind":
		if event.is_pressed() and not event.is_echo():
			menu.listen(event)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if history.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("history"):
			_close_history()
		return
	if menu.visible and records_button.visible and event.is_action_pressed("history"):
		_open_history()
		return
	if menu.visible and menu.page != "":
		if event.is_action_pressed("ui_cancel"):
			menu.go_back()
		return
	if event.is_action_pressed("pause") or (run.paused and event.is_action_pressed("ui_cancel")):
		_toggle_pause()
	elif event.is_action_pressed("retry") and (run.paused or run.game_over):
		_start_run()
	elif event.is_action_pressed("ui_accept"):
		# Focused menu buttons activate on release. Don't also ride on press.
		if menu.visible and not event is InputEventAction:
			return
		if not run.running or run.game_over or run.paused:
			_ride()
		elif event is InputEventKey or event.is_action_pressed("boost"):
			run.ignite_boost()
	elif event.is_action_pressed("boost"):
		run.ignite_boost()
	elif not run.running or run.game_over:
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			_start_run()
	elif not run.paused:
		controls.handle(event)


func _draw() -> void:
	var ink := Color.BLACK if menu.prefs.highContrast else RideMenu.INK
	var gold := RideMenu.GOLD
	if $Chase.showing_crash():
		draw_set_transform(Vector2.ZERO, 0., Vector2.ONE * menu.prefs.textScale)
		var prompt := "Tap to retry" if menu.device == "Touch" else "%s to retry" % menu.hint("retry")
		draw_rect(Rect2(26,26,350,62),ink)
		label(prompt,43,68,22)
		draw_set_transform(Vector2.ZERO)
		_draw_damage(get_viewport_rect().size)
	elif run.running and not run.game_over and not run.paused:
		# Leave space between speed, the combo and Pause even at maximum text size.
		var width := get_viewport_rect().size.x
		var factor := minf(hud.text_scale, (width - 340.) / 294.)
		draw_set_transform(Vector2.ZERO, 0., Vector2.ONE * factor)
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
