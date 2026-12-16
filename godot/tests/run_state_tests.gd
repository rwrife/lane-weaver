extends SceneTree

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func test_city_controls() -> void:
	var run := RunState.new()
	for side in [-1, 1]:
		run.start(30 if side < 0 else 31, RouteRules.Route.COASTAL_METROPOLIS)
		check(run.speed_mps > 25., "city starts at a rolling highway speed")
		run.shift(side)
		run.shift(side)
		run.shift(side)
		run.tick(1., false, true)
		check(run.motion.position == 1 + side * 2 and not run.game_over and run.score.score == 100,
			"open parking strip allows a scored overtake but not a shift onto the sidewalk")
		run.tick(2., true, true)
		check(run.game_over and run.score.crashed, "wheelie cannot skip a parked car on a long frame")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	check(run.wheelie == 0. and run.speed_mps == RunState.CITY_START_MPS, "restart resets both controls")
	for vehicle in run.vehicles:
		vehicle.active = false
	run.tick(3., true, true)
	check(run.speed_mps > RunState.CRUISE_LIMIT and run.wheelie == 1., "throttle enters high tier while lifting")
	run.toggle_pause()
	var speed := run.speed_mps
	run.tick(1.)
	check(run.wheelie == 1. and run.speed_mps == speed, "pause freezes throttle and pitch")
	run.toggle_pause()
	run.tick(.5)
	check(run.wheelie == 0. and run.speed_mps < speed, "release lands and coasts")
	run.start(1, RouteRules.Route.DESERT_CANYON)
	run.shift(-1)
	run.shift(-1)
	run.tick(.5, true, true)
	check(run.motion.target_lane == 0 and run.speed_mps < 19. and run.wheelie == 0.,
		"other routes retain three lanes and the original speed progression")


func _initialize() -> void:
	test_city_controls()
	var run := RunState.new()
	run.start(123, RouteRules.Route.DESERT_CANYON)
	run.shift(-1)
	run.tick(0.1)
	check(run.motion.position < 1.0 and run.distance > 0.0, "running advances and steers")
	run.toggle_pause()
	var saved_distance: float = run.distance
	run.tick(1.0)
	check(run.distance == saved_distance, "pause freezes simulation")
	run.toggle_pause()
	run.start(123, RouteRules.Route.DESERT_CANYON)
	run.spawn_vehicle(1, 10.0)
	run.tick(1.0)
	check(run.game_over and run.score.crashed, "collision detected across a long frame")
	run.start(123, RouteRules.Route.DESERT_CANYON)
	check(not run.game_over and run.distance == 0.0 and not run.vehicles[0].active, "restart resets run")
	run.spawn_vehicle(0, 10.0)
	run.tick(0.5)
	check(not run.game_over and run.score.score == 100, "adjacent clean pass")
	run.start(123, RouteRules.Route.DESERT_CANYON)
	run.spawn_vehicle(1, 3.1)
	run.shift(-1)
	run.tick(1.0)
	check(run.game_over, "collision before a lane change completes")
	run.start(123, RouteRules.Route.DESERT_CANYON)
	run.spawn_vehicle(0, 0.1)
	run.shift(-1)
	run.tick(1.0)
	check(not run.game_over, "entering a lane after the vehicle passes is safe")
	run.start(123, RouteRules.Route.DESERT_CANYON)
	run.spawn_vehicle(1, 0.0)
	run.tick(0.0)
	check(run.game_over, "overlap is detected when time does not advance")
	run.start(123, RouteRules.Route.DESERT_CANYON)
	for i in range(RunState.VEHICLE_COUNT):
		check(run.spawn_vehicle(0), "pool should have a free slot")
	check(not run.spawn_vehicle(0), "full pool rejects additional vehicle")
	for throttle in [false, true]:
		test_dense_traffic(throttle)
	if failures == 0:
		print("Godot run-state tests passed")
	quit(1 if failures else 0)


func test_dense_traffic(throttle: bool) -> void:
	var run := RunState.new()
	run.start(7, RouteRules.Route.COASTAL_METROPOLIS)
	var opening_count := 0
	for vehicle in run.vehicles:
		if vehicle.active:
			opening_count += 1
			check(vehicle.lane != 1 or vehicle.distance >= 38.0, "city opening gives the rider a clear lane")
	check(opening_count >= 5, "city street is occupied from the start")
	var early := 0
	var late := 0
	for second in range(165):
		for frame in range(60):
			var nearest := INF
			var lanes := []
			for vehicle in run.vehicles:
				if vehicle.active and vehicle.distance > -4 and vehicle.distance < nearest:
					nearest = vehicle.distance
			for vehicle in run.vehicles:
				if vehicle.active and absf(vehicle.distance - nearest) < 0.01:
					lanes.append(vehicle.lane)
			check(lanes.size() <= 2, "each city row leaves an escape lane")
			if nearest < 18.0 and lanes.has(run.motion.target_lane):
				for lane in range(3):
					if not lanes.has(lane):
						run.shift(signi(lane - run.motion.target_lane))
						break
			run.tick(1.0 / 60.0, throttle)
		var count := 0
		for vehicle in run.vehicles:
			count += int(vehicle.active)
		if second < 15:
			early += count
		elif second >= 150:
			late += count
	check(not run.game_over and run.elapsed > 164, "city remains traversable at maximum density")
	check(run.speed_mps == (RunState.HIGH_LIMIT if throttle else RunState.CRUISE_LIMIT), "speed stays in tier")
	check(late > early * 1.5, "late city traffic is materially denser than the opening")
