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
		run.tick(1., 0., 1., side)
		check(run.player_x == side * run.ride.ROAD_LIMIT and not run.game_over and run.score.score == 100,
			"open parking strip allows a scored overtake but not steering onto the sidewalk")
		run.tick(2., 1., 1.)
		check(run.game_over and run.score.crashed, "wheelie cannot skip a parked car on a long frame")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	check(run.wheelie == 0. and run.speed_mps == run.ride.START_SPEED and run.player_x == 0. and run.ride.heading == 0.,
		"restart resets pace, wheelie and steering")
	for vehicle in run.vehicles:
		vehicle.active = false
	run.tick(3., 1., 1.)
	check(run.speed_mps > RunState.CRUISE_LIMIT and run.wheelie == 1., "throttle enters high tier while lifting")
	run.toggle_pause()
	var speed := run.speed_mps
	run.tick(1., 0., 0., -1., 1.)
	check(run.wheelie == 1. and run.speed_mps == speed and run.player_x == 0., "pause freezes controls")
	run.toggle_pause()
	run.tick(.5)
	check(run.wheelie == 0. and run.speed_mps < speed, "release lands and coasts")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	run.tick(.6, 1., 1., 0., 1.)
	check(run.speed_mps == run.ride.minimum_mps and run.wheelie == 0., "brake wins over lift and throttle")
	run.tick(.5, 1.)
	check(run.speed_mps > run.ride.minimum_mps + 4., "accelerate away from the minimum")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	run.tick(.5, .5, .4)
	check(is_equal_approx(run.speed_mps, 28.25) and is_equal_approx(run.wheelie, .4),
		"partial throttle and lift control acceleration and front wheel height")
	run.tick(.2, 1., 1., 0., .25)
	check(is_equal_approx(run.speed_mps, 27.35) and run.wheelie == 0.,
		"even a light brake overrides full throttle and lands the bike")
	run.start(1, RouteRules.Route.DESERT_CANYON)
	run.shift(-1)
	run.shift(-1)
	run.tick(.5, 1., 1.)
	check(run.motion.target_lane == 0 and run.speed_mps < 19. and run.wheelie == 0.,
		"other routes retain three lanes and the original speed progression")


func test_split_row() -> void:
	for fps in [30, 60, 120]:
		var run := RunState.new()
		var passes: Array[float] = []
		run.car_passed.connect(func(offset: float, _speed: float): passes.append(offset))
		run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
		run.spawn_vehicle(1, 15.)
		for frame in range(fps * 2):
			run.tick(1. / fps, 0., 0., -1. if frame < fps / 4. else 0.)
		check(not run.game_over and run.score.clean_pass_chain == 2 and absf(run.player_x + 1.6) < .2,
			"hold a line between two adjacent cars and score both passes at %d fps" % fps)
		check(passes.size() == 2 and passes.min() < 0. and passes.max() > 0.,
			"each side of a split produces one pass at %d fps" % fps)
		run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
		run.spawn_vehicle(1, 15.)
		run.tick(.25, 0., 0., -1.)
		run.tick(.65)
		run.tick(.5, 0., 0., 1.)
		check(run.game_over and run.score.crashed, "cutting back while alongside clips the car")


func test_pass_events() -> void:
	var run := RunState.new()
	var passes: Array[Vector2] = []
	run.car_passed.connect(func(offset: float, speed: float): passes.append(Vector2(offset, speed)))
	run.start(31, RouteRules.Route.COASTAL_METROPOLIS)
	run.ride.x = -RunState.LANE_WIDTH
	run.tick(1.1)
	check(passes.is_empty(), "a distant overtake is silent")
	run.tick(1.)
	check(passes.is_empty(), "passing a parked car is not a traffic overtake")
	run.start(31, RouteRules.Route.COASTAL_METROPOLIS)
	run.tick(1.5, 1.)
	check(passes.size() == 1 and is_equal_approx(passes[0].x, RunState.LANE_WIDTH)
		and passes[0].y > 20., "a long frame reports the side and closing speed of the pass once")


func test_combo() -> void:
	var run := RunState.new()
	var awards := []
	run.scored.connect(func(kind: StringName, points: int): awards.append([kind, points]))
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	for vehicle in run.vehicles:
		vehicle.active = false
	run._next_city_row = 1000.
	run.spawn_vehicle(0, 5.)
	run.tick(.5)
	run.ride.x = -1.6
	run.spawn_vehicle(0, 5.)
	run.tick(.5)
	check(awards == [[&"PASS", 100], [&"NEAR MISS", 400]], "threading a gap pays double on top of the combo")
	check(is_equal_approx(run.boost, .2) and run.score.multiplier == 3, "risky passes fill the boost meter faster")
	run.tick(3.)
	check(run.score.multiplier == 3, "a short gap in traffic keeps the combo")
	run.tick(1.)
	check(run.score.multiplier == 1 and run.score.clean_pass_chain == 0 and run.score.best_clean_pass_chain == 2
		and is_equal_approx(run.boost, .2), "waiting drops the combo but keeps the best chain and the boost")
	run.tick(1., 0., 1.)
	check(run.boost > .2, "a wheelie builds boost")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	check(run.boost == 0., "restart empties the meter")


func test_ramming() -> void:
	var run := RunState.new()
	var wrecks: Array[int] = []
	run.car_wrecked.connect(func(index: int, _offset: float): wrecks.append(index))
	for fps in [30, 60, 120]:
		wrecks.clear()
		run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
		check(not run.ignite_boost(), "an empty meter cannot ignite")
		for vehicle in run.vehicles:
			vehicle.active = false
		run._next_city_row = 1000.
		run.boost = RunState.BOOST_MINIMUM
		run.spawn_vehicle(1, 12.)
		check(run.ignite_boost() and not run.ignite_boost(), "boost ignites once")
		for frame in range(fps):
			run.tick(1. / fps)
		check(wrecks.size() == 1 and not run.game_over and run.score.score == 300 and run.speed_mps > RunState.HIGH_LIMIT - 1.,
			"boosting drives through a car once at %d fps" % fps)
		for frame in range(fps):
			run.tick(1. / fps)
			if not run.boosting:
				break
		run.spawn_vehicle(1, 3.2)
		run.tick(.1)
		check(wrecks.size() == 2 and not run.boosting and not run.game_over, "grace covers the end of a boost")
		run.tick(RunState.BOOST_GRACE)
		run.spawn_vehicle(1, 3.2)
		run.tick(.5)
		check(run.game_over, "the next car is dangerous again")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	var parked := run.traffic[RunState.VEHICLE_COUNT]
	run.ride.x = run.lane_x(-1.)
	run.boost = 1.
	run.ignite_boost()
	run.tick(1.15)
	check(parked.wrecked and parked.active and not run.game_over, "a parked car can be smashed out of its bay")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	check(not parked.wrecked and not run.boosting, "restart repairs the street")


func test_tankers() -> void:
	var run := RunState.new()
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	check(run.vehicles.any(func(v): return v.active and v.tanker), "the city view includes a tanker")
	for vehicle in run.traffic:
		vehicle.active = false
	run.spawn_vehicle(1, 3.2, null, true)
	run.spawn_vehicle(0, 20.)
	run.spawn_vehicle(2, 60.)
	var wrecked: Array[int] = []
	var kinds: Array[StringName] = []
	run.car_wrecked.connect(func(index, _x): wrecked.append(index))
	run.scored.connect(func(kind, _points): kinds.append(kind))
	run.boost = 1.
	run.ignite_boost()
	run.ride.speed_mps = 40.
	run.tick(.05)
	check(kinds == [&"FUEL BLAST", &"SMASH"] and wrecked.size() == 2, "a rammed tanker takes nearby traffic with it")
	check(run.vehicles[1].active and not run.vehicles[1].wrecked, "traffic outside the blast carries on")
	check(run.score.score == 1600, "each car in the blast raises the combo")
	run.start(30, RouteRules.Route.COASTAL_METROPOLIS)
	for vehicle in run.traffic:
		vehicle.active = false
	run.spawn_vehicle(1, 3.1, null, true)
	run.tick(.1)
	check(run.game_over, "a tanker is deadly without boost")


func test_divider_camping() -> void:
	var run := RunState.new()
	for seed_value in [7, 30, 123, 955]:
		for side in [-1., 1.]:
			for throttle in [0., 1.]:
				var impact := -1.
				for fps in [30, 60, 120]:
					run.start(seed_value, RouteRules.Route.COASTAL_METROPOLIS)
					run.ride.x = side * RunState.LANE_WIDTH * .5
					for frame in range(90 * fps):
						run.tick(1. / fps, throttle)
						if run.game_over:
							break
					check(run.game_over and run.score.crashed and run.elapsed > 2.,
						"a fixed divider is not safe forever (seed %d, side %d)" % [seed_value, side])
					if impact >= 0.:
						check(absf(impact - run.elapsed) < .01, "seeded merges are stable across frame rates")
					impact = run.elapsed


func _initialize() -> void:
	test_city_controls()
	test_split_row()
	test_pass_events()
	test_combo()
	test_ramming()
	test_tankers()
	test_divider_camping()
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
	test_dense_traffic(false, true)
	test_dense_traffic(false, false)
	test_dense_traffic(true, false)
	if failures == 0:
		print("Godot run-state tests passed")
	quit(1 if failures else 0)


func test_dense_traffic(throttle: bool, brake: bool) -> void:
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
	var target_x := 0.
	var previous_nearest := 0.
	var saw_signal := false
	for second in range(165):
		for frame in range(60):
			var nearest := INF
			var lanes := []
			for vehicle in run.vehicles:
				if vehicle.active and vehicle.distance > -4 and vehicle.distance < nearest:
					nearest = vehicle.distance
			# Alternate gaps unless a visible signal or moving car closes one.
			if nearest > previous_nearest:
				target_x = 1.6 if target_x <= 0. else -1.6
			previous_nearest = nearest
			for vehicle in run.vehicles:
				if vehicle.active and absf(vehicle.distance - nearest) < 0.01:
					if vehicle.change_time >= 0.:
						target_x = 1.6 if mini(vehicle.change.from_lane, vehicle.change.to_lane) == 0 else -1.6
						saw_signal = true
					if not lanes.is_empty():
						check(absf(lanes[0] - vehicle.lane) * RunState.LANE_WIDTH > 1.86,
							"cars stay separated through a lane change")
					lanes.append(vehicle.lane)
			check(lanes.size() <= 2, "each city row leaves an escape lane")
			var steer := clampf((target_x - run.player_x) / (run.speed_mps * .02), -1., 1.)
			run.tick(1. / 60., float(throttle), 0., steer, float(brake))
			if run.game_over:
				check(false, "no safe weave at %.2f s, x=%.2f, target=%.2f" % [run.elapsed, run.player_x, target_x])
				return
		var count := 0
		if brake:
			check(run.speed_mps == run.ride.minimum_mps, "brake follows the rising floor throughout the run")
		for vehicle in run.vehicles:
			count += int(vehicle.active)
		if second < 15:
			early += count
		elif second >= 150:
			late += count
	check(not run.game_over and run.elapsed > 164, "city remains traversable at maximum density")
	check(saw_signal, "the rider encountered signalling cars")
	check(run.speed_mps == (RunState.HIGH_LIMIT if throttle else RunState.CRUISE_LIMIT), "speed stays in tier")
	check(late > early * 1.5, "late city traffic is materially denser than the opening")
