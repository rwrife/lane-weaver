extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
const RecordStore = preload("res://godot/core/record_store.gd")
const SettingsStore = preload("res://godot/core/settings_store.gd")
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
	_test_game.call_deferred()


# Exercise the viewport and GUI as well as the direct simulation checks below.
func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.echo = echo
	event.pressed = pressed
	send(event)


func tap_key(code: Key) -> void:
	key(code, true)
	key(code, false)


func pad(code: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = code
		event.pressed = pressed
		send(event)


func axis(code: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 2
	event.axis = code
	event.axis_value = value
	send(event)


func finger(index: int, point: Vector2, pressed := true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	send(event)


func test_menu(scene) -> void:
	var menu = scene.menu
	check(menu.primary.has_focus(), "title focuses Ride")
	tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	check(menu.page == "Settings" and not scene.run.running, "focused Settings consumes Enter")
	tap_key(KEY_ENTER)
	tap_key(KEY_ENTER)
	tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	tap_key(KEY_DOWN)
	tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	tap_key(KEY_DOWN)
	tap_key(KEY_RIGHT)
	var chase = scene.get_node("Chase")
	check(chase.reduced_motion and not chase.camera_shake and chase.wreckage.limit_flashes
		and scene.hud.high_contrast and scene.controls.text_scale > 1., "display options reach the scene")
	tap_key(KEY_ESCAPE)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(menu.page == "Sound" and not scene.audio.muted and scene.audio.music_volume < .65
		and scene.audio.sfx_volume > .7, "gamepad adjusts both levels and mute")
	pad(JOY_BUTTON_B)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_A)
	tap_key(KEY_D)
	check(menu.page == "Bind" and menu.notice.visible and menu.prefs.leftKey == KEY_A,
		"duplicate key reports a conflict without changing steering")
	tap_key(KEY_J)
	tap_key(KEY_ENTER)
	pad(JOY_BUTTON_X)
	check(menu.notice.visible and menu.prefs.leftPad == JOY_BUTTON_DPAD_LEFT, "button conflict")
	pad(JOY_BUTTON_LEFT_STICK)
	check(menu.page == "Controls" and menu.bindings.left.has_focus(), "return focus to remapped row")
	pad(JOY_BUTTON_B)
	pad(JOY_BUTTON_B)
	check(menu.hints.text.contains("L3") and menu.primary.text.contains("[ A ]"), "updated pad hints")
	tap_key(KEY_H)
	check(scene.history.visible and not menu.visible, "history shortcut")
	tap_key(KEY_ESCAPE)
	check(menu.hints.text.contains("J") and scene.records_button.has_focus(), "keyboard hints and focus return")


func test_mixed_input(scene) -> void:
	var run = scene.run
	var chase = scene.get_node("Chase")
	check(scene.menu.prefs.leftKey == KEY_J and scene.menu.prefs.leftPad == JOY_BUTTON_LEFT_STICK
		and chase.reduced_motion and scene.audio.music_volume < .65, "restart restores controls, display and sound")
	tap_key(KEY_ENTER)
	key(KEY_A, true)
	scene._process(.1)
	check(run.running and run.ride.heading == 0., "old key no longer steers")
	key(KEY_A, false)
	key(KEY_J, true)
	check(Input.is_action_pressed("left"), "remapped key steers")
	key(KEY_LEFT, true)
	key(KEY_J, false)
	key(KEY_W, true)
	scene._process(.2)
	check(run.ride.heading == -run.ride.MAX_HEADING and run.speed_mps > 27.
		and not chase.speed_fx.visible and absf(chase.bank) < .3 and is_zero_approx(chase.camera.basis.x.y),
		"arrow survives alternate key release, reduced motion preserves full steering")
	key(KEY_LEFT, false)
	key(KEY_W, false)
	axis(JOY_AXIS_LEFT_X, .575)
	axis(JOY_AXIS_TRIGGER_RIGHT, .525)
	var speed: float = run.speed_mps
	scene._process(.2)
	check(is_equal_approx(run.ride.heading, run.ride.MAX_HEADING * .5)
		and is_equal_approx(run.speed_mps, speed + .9), "half stick and trigger after dead zones")
	axis(JOY_AXIS_TRIGGER_LEFT, .525)
	key(KEY_S, true)
	scene._process(.2)
	check(is_equal_approx(run.speed_mps, speed - .9) and run.wheelie == 0., "analog brake wins over gas and lift")
	key(KEY_S, false)
	Input.joy_connection_changed.emit(2, false)
	scene._process(.1)
	check(run.ride.heading == 0. and scene._brake_strength() == 0. and not Input.is_action_pressed("throttle"),
		"disconnect releases analog input")
	finger(0, Vector2(70, 640))
	finger(1, Vector2(1200, 325))
	check(scene.controls.steer < -.9 and scene.controls.lift == 1., "two thumbs steer and lift")
	finger(1, Vector2.ZERO, false, true)
	check(scene.controls.lift == 0. and scene.controls.steer < -.9, "cancel releases only its thumb")
	var pause: Vector2 = scene.pause_button.get_global_rect().get_center()
	finger(2, pause)
	finger(2, pause, false)
	finger(0, Vector2.ZERO, false)
	tap_key(KEY_SPACE)
	check(run.paused and scene.controls.steer == 0. and scene.audio.music.stream_paused,
		"touch pause clears and Space stays paused")
	pad(JOY_BUTTON_BACK)
	check(scene.history.visible and run.paused, "pad history shortcut keeps the ride paused")
	pad(JOY_BUTTON_B)
	pad(JOY_BUTTON_START)
	key(KEY_W, true)
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not run.paused and not Input.is_action_pressed("throttle"), "resume and loss of focus")
	key(KEY_W, true, true)
	check(not Input.is_action_pressed("throttle"), "key repeat cannot restore cleared throttle")
	key(KEY_W, false)
	finger(0, pause)
	finger(0, pause, false)
	check(run.paused, "one tap including emulated mouse pauses exactly once")
	tap_key(KEY_R)
	check(not run.paused and run.distance == 0. and not scene.audio.engine.stream_paused
		and scene.records.load_book().value.runs.is_empty(), "retry discards the unfinished run")


func test_preferences(path: String, settings_path: String) -> void:
	var packed := load("res://godot/main.tscn") as PackedScene
	for step in range(3):
		var scene = packed.instantiate()
		scene.records = RecordStore.new(path)
		scene.settings = SettingsStore.new(settings_path)
		if step == 2:
			var file := FileAccess.open(settings_path, FileAccess.WRITE)
			file.store_string("{")
			file.close()
		root.add_child(scene)
		scene.set_process(false)
		await process_frame
		match step:
			0:
				test_menu(scene)
			1:
				test_mixed_input(scene)
			2:
				check(scene.menu.notice.visible and scene.audio.muted, "bad file is visible and muted")
				tap_key(KEY_DOWN)
				tap_key(KEY_ENTER)
				tap_key(KEY_ENTER)
				tap_key(KEY_ENTER)
				check(FileAccess.get_file_as_string(settings_path) == "{", "cancel is the safe default")
				tap_key(KEY_ENTER)
				tap_key(KEY_UP)
				tap_key(KEY_ENTER)
				check(scene.settings.load_settings().ok and not scene.menu.notice.visible, "explicit settings recovery")
		scene.free()


func test_ride_audio(scene) -> void:
	var audio = scene.audio
	check(audio.engine.playing and audio.engine.volume_linear == 0. and audio.music.volume_linear == 0.,
		"starting a ride honors saved mute")
	audio.set_volumes(.3, .5, false)
	scene.run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	scene.run.ride.x = -1.6
	scene.run.spawn_vehicle(1, 15.)
	scene._process(1.)
	check(audio.engine.volume_linear > 0. and audio.passes[0].playing and audio.passes[1].playing,
		"both cars in a split sound over the engine")
	scene._unhandled_input(action("pause"))
	check(audio.engine.stream_paused and audio.music.stream_paused and audio.passes[0].stream_paused,
		"pause freezes the engine, background and current pass")
	scene._unhandled_input(action("ui_accept"))
	check(audio.engine.playing and not audio.engine.stream_paused and not audio.passes[0].stream_paused,
		"resume continues the ride mix")


func test_lean(scene) -> void:
	var chase = scene.get_node("Chase")
	for fps in [30, 60, 120]:
		var slow_bank := 0.
		for fast in [false, true]:
			# Seed 30 puts the opening car on the left, clear of the right-hand turn.
			scene.run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
			chase.present(scene.run, 0.)
			if fast:
				scene.run.ride.speed_mps = scene.run.HIGH_LIMIT
			Input.action_press("right")
			for frame in range(roundi(.2 * fps)):
				scene._process(1. / fps)
			Input.action_release("right")
			var forward: Vector3 = -chase.rider.basis.z
			check(forward.x > 0. and forward.z < -.95 and chase.rider.basis.y.x > 0.,
				"right steering points forward and leans right")
			if fast:
				check(-chase.bank > slow_bank + deg_to_rad(10.) and -chase.bank > deg_to_rad(43.),
					"fast turn banks deeper at %d fps" % fps)
				check(absf(chase.camera.basis.x.y) < .1, "chase horizon stays readable at full lean")
			else:
				slow_bank = -chase.bank
			scene._process(.35)
			check(absf(chase.bank) < .02 and is_zero_approx(chase.rider.basis.z.x),
				"release settles sway and yaw")
	scene._start_run()
	Input.action_press("wheelie")
	scene._process(.45)
	Input.action_press("left")
	scene._process(.2)
	Input.action_release("left")
	Input.action_release("wheelie")
	var wheels: Vector3 = chase.wheels[1].global_position - chase.wheels[0].global_position
	check(wheels.y > .65 and wheels.x < 0. and is_equal_approx(atan2(wheels.x,-wheels.z), scene.run.ride.heading),
		"banking mid-wheelie preserves the steering angle and rear pivot")


func touch(scene, id: int, point: Vector2, pressed := true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	scene._unhandled_input(event)


func drag(scene, id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	scene._unhandled_input(event)


func test_sliders(scene) -> void:
	scene._start_run()
	var controls = scene.controls
	touch(scene, 0, Vector2(207, 650))
	touch(scene, 1, Vector2(1200, 516))
	scene._process(.01)
	check(controls.visible and controls.steer == 0. and controls.throttle == 0. and controls.brake == 0.,
		"both slider centres tolerate a little thumb drift")
	drag(scene, 0, Vector2(132, 640))
	drag(scene, 1, Vector2(1200, 460))
	touch(scene, 2, Vector2(330, 650))
	var initial_speed: float = scene.run.speed_mps
	scene._process(.2)
	check(is_equal_approx(scene.run.ride.heading, -.5 * scene.run.ride.MAX_HEADING)
		and is_equal_approx(scene.run.speed_mps, initial_speed + .9),
		"simultaneous half steering and gas are not stolen by a third finger")
	drag(scene, 1, Vector2(1200, 400))
	check(controls.throttle == 1. and controls.lift == 0., "full gas has room before lift")
	drag(scene, 1, Vector2(1170, 358))
	touch(scene, 0, Vector2.ZERO, false)
	scene._process(.25)
	check(scene.run.ride.heading == 0. and is_equal_approx(scene.run.wheelie, .5),
		"steering releases independently while the right slider controls wheelie height")
	drag(scene, 1, Vector2(600, 250))
	check(controls.lift == 1., "a captured drag beyond the rail clamps at full wheelie")
	drag(scene, 1, Vector2(1150, 585))
	initial_speed = scene.run.speed_mps
	scene._process(.2)
	check(is_equal_approx(scene.run.speed_mps, initial_speed - 1.8) and scene.run.wheelie == 0.,
		"dragging through neutral to half brake cuts gas and lands the bike")
	touch(scene, 1, Vector2.ZERO, false, true)
	check(controls.brake == 0., "cancelling a touch releases the brake")
	touch(scene, 0, Vector2(350, 650))
	touch(scene, 1, Vector2(1200, 340))
	scene._unhandled_input(action("pause"))
	scene._process(.01)
	check(not controls.visible and controls.steer == 0. and controls.throttle == 0. and controls.lift == 0.,
		"pause hides and resets both rails")
	scene._unhandled_input(action("ui_accept"))
	drag(scene, 0, Vector2(40, 650))
	touch(scene, 1, Vector2(1200, 680))
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(controls.steer == 0. and controls.brake == 0., "old drags and lost focus leave no stuck inputs")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = Vector2(1200, 410)
	mouse.pressed = true
	scene._unhandled_input(mouse)
	check(controls.throttle == 1., "mouse can grab the gas rail")
	mouse.pressed = false
	mouse.position = Vector2.ZERO
	scene._unhandled_input(mouse)
	scene._process(.1)
	check(controls.throttle == 0., "mouse release outside the slider returns to coast")


func test_screen_sizes(scene) -> void:
	var controls = scene.controls
	scene._start_run()
	for size in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(1024, 768), Vector2i(1280, 720)]:
		root.size = size
		var view := root.get_visible_rect().size
		check(absf(view.aspect() - Vector2(size).aspect()) < .003, "game fills %s without letterboxing" % size)
		check(controls.steer == 0. and controls.brake == 0., "rotation cancels held controls")
		touch(scene, 0, Vector2(69, view.y - 70))
		touch(scene, 1, view - Vector2(80, 310))
		check(controls.steer == -1. and controls.throttle == 1. and controls.lift == 0.,
			"the two thumbs reach steering and gas from opposite corners at %s" % size)
		drag(scene, 1, view - Vector2(80, 392))
		check(controls.lift == 1., "wheelie follows the top of the resized rail")
		drag(scene, 1, view - Vector2(80, 80))
		check(controls.brake == 1. and controls.lift == 0., "brake follows the bottom of the resized rail")
	controls.clear()


func test_turn_signal(scene) -> void:
	var chase = scene.get_node("Chase")
	var run = scene.run
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	var index: int = run.vehicles.find_custom(func(v): return v.active and v.change != null)
	check(index >= 0, "city opening includes a future lane change")
	if index < 0:
		return
	var car = run.vehicles[index]
	var model = chase.cars[index]
	var lamp = chase.indicators[index]
	var start: float = car.lane
	var goal: float = car.change.to_lane
	run.ride.x = 1.6 if minf(start, goal) == 0. else -1.6
	for frame in range(360):
		run.tick(1. / 60.)
		if car.change_time >= 0.:
			break
	chase.present(run, 1. / 60.)
	var warning_time: float = car.change_time
	check(lamp.visible and lamp.position.x * (goal - start) > 0. and car.lane == start,
		"the correct rear indicator lights before lateral movement")
	run.toggle_pause()
	run.tick(2.)
	check(car.lane == start and car.change_time == warning_time, "pause freezes the indicator and lane")
	run.toggle_pause()
	run.tick(1.2, 0., 0., 0., 1.)
	chase.present(run, 1.2)
	check(car.lane != start and car.lane != goal and is_equal_approx(model.position.x, run.lane_x(car.lane))
		and model.rotation.y * (goal - start) < 0., "a merging car follows its collision path and angles into the turn")
	run.tick(1.31, 0., 0., 0., 1.)
	chase.present(run, 1.31)
	check(not run.game_over and car.lane == goal and not lamp.visible and model.rotation.y == 0.,
		"the car settles in its new lane and switches off the indicator")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	chase.present(run, 0.)
	check(not lamp.visible and model.rotation.y == 0. and car.lane == start,
		"retry resets the pooled indicator, body and collision lane")


func test_wreckage(scene) -> void:
	var chase = scene.get_node("Chase")
	scene._start_run()
	var run = scene.run
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	run.boost = 1.
	run.ignite_boost()
	run.spawn_vehicle(1, 5.)
	scene._process(1. / 60.)
	var before: Array = chase.cars.duplicate()
	for frame in range(20):
		scene._process(1. / 60.)
	check(chase.wreckage.flights.size() == 1, "one struck car goes flying")
	var struck: Node3D = chase.wreckage.flights[0].model
	check(before.has(struck) and not chase.cars.has(struck) and struck.visible and struck.position.y > .7,
		"the car the rider hit leaves the road, and its slot gets an intact one")
	var height := struck.position.y
	scene._unhandled_input(action("pause"))
	scene._process(.5)
	check(struck.position.y == height, "pause freezes a wreck in the air")
	scene._unhandled_input(action("ui_accept"))
	scene._start_run()
	check(chase.wreckage.flights.is_empty() and not struck.visible, "retry clears the wreckage")


func test_boost_controls(scene) -> void:
	for use_touch in [false, true]:
		scene._start_run()
		scene.run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
		var press := func():
			if use_touch:
				touch(scene, 3, scene.controls.to_global(scene.controls.BOOST.get_center()))
			else:
				scene._unhandled_input(action("boost"))
		press.call()
		check(not scene.run.boosting, "an empty boost does nothing")
		scene.run.boost = 1.
		scene._unhandled_input(action("pause"))
		press.call()
		check(not scene.run.boosting and scene.run.paused, "boost cannot start while paused")
		scene._unhandled_input(action("ui_accept"))
		check(not scene.run.boosting, "resuming with Enter does not spend the boost")
		press.call()
		scene._process(.2)
		check(scene.run.boosting and scene.get_node("Chase").flame.visible, "a full boost lights the exhaust")
		check(scene.audio.roar.playing, "a boost is heard")
	scene._start_run()
	scene._process(0.)
	check(not scene.get_node("Chase").flame.visible and scene.hud.popups.is_empty(), "retry puts the boost out")


func _test_game() -> void:
	var path := "user://game-record-test-%d.json" % OS.get_process_id()
	var settings_path := "user://game-settings-test-%d.json" % OS.get_process_id()
	for file in [path, settings_path]:
		if FileAccess.file_exists(file) or FileAccess.file_exists(file + ".tmp"):
			push_error("Game test path already exists")
			quit(1)
			return
	root.size = Vector2i(1280, 720)
	var scene = load("res://godot/main.tscn").instantiate()
	scene.records = RecordStore.new(path)
	scene.settings = SettingsStore.new(settings_path)
	var mix := SettingsStore.defaults()
	mix.muteAll = true
	check(scene.settings.save_settings(mix).ok, "prepare muted start")
	await test_preferences(path, settings_path)
	check(scene.settings.save_settings(mix).ok, "restore muted fixture")
	root.add_child(scene)
	check(scene.record_summary == "NO RECORDS YET", "empty history is shown")
	scene.records_button.pressed.emit()
	check(scene.history.visible and scene.history.status.text == "No completed runs yet.", "open empty history from title")
	check(scene.history.get_global_rect().is_equal_approx(root.get_visible_rect()), "history fills the viewport")
	scene._unhandled_input(action("ui_accept"))
	check(not scene.run.running, "history prevents starting a run")
	scene._unhandled_input(action("ui_cancel"))
	check(not scene.history.visible and scene.records_button.visible, "cancel returns from history")
	scene._unhandled_input(action("ui_accept"))
	check(scene.run.running and not scene.records_button.visible, "accept starts a run and hides history access")
	test_ride_audio(scene)
	scene._start_run()
	var chase = scene.get_node("Chase")
	check(scene.run.city and chase.camera.position.y > 1.65 and chase.camera.position.z > 0,
		"city ride starts with the camera above and behind the rider")
	Input.action_press("left")
	scene._process(.1)
	Input.action_release("left")
	var first = scene.run.vehicles[0]
	check(chase.cars[0].visible and is_equal_approx(chase.cars[0].position.z, -first.distance) and \
		is_equal_approx(chase.cars[0].position.x,(first.lane-1)*scene.run.LANE_WIDTH), "traffic models follow collision positions")
	check(chase.rider.position.x < 0 and chase.rider.rotation.z > 0 and not is_zero_approx(chase.wheels[0].rotation.x),
		"bike moves, banks and rolls with the simulation")
	scene._process(.2)
	var line: float = scene.run.player_x
	scene._process(.2)
	check(line < 0. and line > -1. and scene.run.player_x == line, "release holds the chosen offset")
	touch(scene, 0, Vector2(342, 645))
	scene._process(.2)
	touch(scene, 0, Vector2.ZERO, false)
	scene._process(.2)
	check(scene.run.player_x > line and scene.run.ride.heading == 0., "touch steers until released")
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	check(space.is_action_pressed("brake"), "Space maps to brake")
	Input.action_press("brake")
	scene._process(.4)
	Input.action_release("brake")
	check(scene.run.speed_mps == scene.run.ride.minimum_mps, "braking reaches the rising minimum")
	scene._start_run()
	Input.action_press("throttle")
	Input.action_press("wheelie")
	scene._process(.5)
	Input.action_release("throttle")
	Input.action_release("wheelie")
	check(chase.wheels[1].global_position.y > .9 and is_equal_approx(chase.wheels[0].global_position.y,.322) \
		and scene.run.speed_mps > 30., "wheelie pivots around the rear axle while accelerating")
	scene._process(.4)
	check(is_equal_approx(chase.wheels[1].global_position.y, chase.wheels[0].global_position.y),
		"both tires return to the road")
	var parked = scene.run.traffic[scene.run.VEHICLE_COUNT]
	var parked_model = chase.cars[scene.run.VEHICLE_COUNT]
	check(parked_model.visible and is_equal_approx(parked_model.position.z,scene.run.distance-parked.bay) \
		and is_equal_approx(parked_model.position.x,scene.run.lane_x(-1)), "parking collisions match the model")
	scene._unhandled_input(action("pause"))
	check(scene.run.paused, "cancel pauses")
	scene._unhandled_input(space)
	check(scene.run.paused, "brake does not double as resume")
	scene._unhandled_input(action("ui_accept"))
	check(not scene.run.paused, "accept resumes")
	test_lean(scene)
	test_sliders(scene)
	test_screen_sizes(scene)
	test_turn_signal(scene)
	test_wreckage(scene)
	test_boost_controls(scene)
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
	check(not scene.audio.engine.playing and not scene.audio.music.playing and scene.audio.effects.playing,
		"impact replaces the running mix")
	check(scene.audio.shots.any(func(voice) -> bool: return voice.playing), "the struck car is heard exploding")
	var book: Dictionary = scene.records.load_book()
	check(book.ok and book.value.runs.size() == 1, "completed run is persisted")
	if book.ok and book.value.runs.size() == 1:
		var saved: Dictionary = book.value.runs[0]
		check(saved.route == "Coastal Metropolis" and saved.distanceMeters == 123 and saved.score == 100 \
			and saved.cleanPassChain == 1, "saved run retains best chain after collision")
	check(scene.record_summary.contains("123 m") and scene.record_summary.contains("CLEAN CHAIN 1") \
		and scene.record_summary.contains("SCORE 100") and scene.record_summary.contains("RUNS 1"), \
		"saved run updates visible personal bests")
	scene._process(0.0)
	check(scene.records.load_book().value.runs.size() == 1, "completed run is saved only once")
	check(chase.showing_crash() and not chase.rider.visible and not scene.records_button.visible,
		"impact swaps the riding model for the crash before showing results")
	scene._unhandled_input(action("ui_accept"))
	check(chase.crash == null and chase.rider.visible, "instant retry clears the impact scene")
	check(not scene.audio.effects.playing and scene.audio.engine.playing, "instant retry cuts off the impact and restarts the engine")
	scene.run.start(30,RouteRules.Route.COASTAL_METROPOLIS)
	scene.run.spawn_vehicle(1, 2.98)
	scene._process(0.0)
	check(scene.records.load_book().value.runs.size() == 2, "subsequent run is saved")
	var crash = chase.crash
	var bounced := false
	for frame in range(ceili(crash.DURATION * 60.) + 8):
		await physics_frame
		if frame == 30:
			check(crash.torso.position.y > 1.5 and crash.torso.position.z < -2., "rider flies up and forward")
			check(crash.get_node("FrontWheel").position.distance_to(crash.get_node("RearWheel").position) > 2.,
				"wheels separate from the frame")
		if frame == 0:
			check(crash.wrecks == 1, "the struck car is wrecked at impact")
		if crash.punts > 0 and crash.torso.position.y > 3.:
			bounced = true
	check(crash.wrecks >= 3 and crash.damage > 80000, "following traffic piles into the crash")
	check(chase.cars.all(func(car): return is_instance_valid(car)), "wrecked cars return to the pool")
	check(bounced, "a car that reaches the rider punts them back into the air")
	check(not chase.showing_crash() and scene.run.distance == 0. and scene.records.load_book().value.runs.size() == 2,
		"traffic continues without advancing the score or writing duplicate records")
	check(scene.records_button.visible, "history can be opened after a run")
	scene.records_button.pressed.emit()
	var recent: TreeItem = scene.history.entries.get_root().get_first_child()
	check(recent.get_text(2) == "0 m" and recent.get_next().get_text(2) == "123 m" \
		and recent.get_next().get_text(4) == "100", "history shows saved runs newest first")
	scene.history.back.pressed.emit()
	check(not scene.history.visible and scene.run.game_over, "back returns to the game-over screen")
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
	scene.records_button.pressed.emit()
	check(scene.history.status.text.contains("unavailable") and scene.history.entries.get_root() == null, \
		"history clears stale rows and reports unreadable records")
	scene.history.back.pressed.emit()
	var bad_store := RecordStore.new("user://missing-game-record-dir-%d/records.json" % OS.get_process_id())
	scene.records = bad_store
	scene._unhandled_input(action("ui_accept"))
	scene.run.spawn_vehicle(1, 0.0)
	scene._process(0.0)
	check(not scene.record_error.is_empty(), "write failure is visible")
	scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	# Let the mixer release the final crash playback before the test tree exits.
	await create_timer(.2).timeout
	if failures == 0:
		print("Godot game scene tests passed")
	quit(1 if failures else 0)
