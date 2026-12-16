extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
const Traffic = preload("res://godot/core/traffic_scheduler.gd")
const Rules = preload("res://godot/core/run_rules.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func test_city_motion() -> void:
	var ride := Rules.CityMotion.new()
	for frame in range(60):
		ride.tick(1./60., frame/60., .5 if frame < 17 else 0., 0., 0.)
	var line := ride.x
	check(line > .5 and line < 1.3 and ride.heading == 0., "partial steer settles between lane centres")
	ride.tick(.1, 1.1, 0., 0., 0.)
	check(ride.x == line, "release holds a free line without snapping")
	for side in [-1, 1]:
		for frame in range(180):
			ride.tick(1./60., 2.+frame/60., side, 1., 0.)
			check(ride.forward_mps > .95 * ride.speed_mps and absf(ride.heading) < deg_to_rad(17.),
				"sustained steering cannot turn across or reverse down the street")
		check(ride.x == side * Rules.CityMotion.ROAD_LIMIT and ride.heading == 0., "curb stops outward steering")
	for second in [6, 75, 150, 200]:
		var old_floor := ride.minimum_mps
		for frame in range(180):
			ride.tick(1./60., second+frame/60., 0., 1., 1.)
		check(ride.speed_mps == ride.minimum_mps, "braking overrides throttle and stops at the current minimum")
		check(ride.minimum_mps > old_floor if second <= 150 else ride.minimum_mps == old_floor,
			"minimum rises until the end of the density ramp")
	ride.tick(.1, 204., 0., 1., 0.)
	check(ride.speed_mps > ride.minimum_mps, "accelerate above the final minimum")


func test_city_changes() -> void:
	var traffic := Traffic.new(98, 3, RouteRules.Route.COASTAL_METROPOLIS)
	var directions := {}
	for row in range(1000):
		var lanes := traffic.city_row(row * .25)
		var change := traffic.city_change(lanes)
		if not change:
			continue
		check(change.from_lane in lanes and change.to_lane not in lanes, "only an empty lane can be reserved")
		check(change.to_lane in [0, 1, 2] and absi(change.to_lane - change.from_lane) == 1,
			"a change cannot cross an occupied lane or enter the parking strip")
		directions[Vector2i(change.from_lane, change.to_lane)] = true
	check(directions.size() == 4, "both dividers see traffic move in both directions")


func _initialize() -> void:
	test_city_motion()
	test_city_changes()
	check(is_equal_approx(Rules.speed(10.0, 20.0, 2.0, 35.0), 35.0), "speed cap")
	check(Rules.overlaps(Rect2(0, 0, 2, 2), Rect2(1, 1, 2, 2)), "overlap")
	check(not Rules.overlaps(Rect2(0, 0, 2, 2), Rect2(2, 0, 2, 2)), "touching is not overlap")
	var motion := Rules.LaneMotion.new(3, 1)
	motion.shift(-1)
	motion.tick(0.25, 2.0)
	check(is_equal_approx(motion.position, 0.5), "lane transition")
	motion.shift(-1)
	motion.tick(2.0, 2.0)
	check(motion.target_lane == 0 and motion.position == 0.0, "lane boundary")
	var score := Rules.ScoreState.new()
	for i in range(10):
		score.clean_pass(10)
	check(score.score == 520 and score.multiplier == 8, "score multiplier cap")
	score.collision()
	score.clean_pass(10)
	check(score.score == 520 and score.clean_pass_chain == 0 and score.best_clean_pass_chain == 10, "collision")
	check(is_equal_approx(RouteRules.difficulty(RouteRules.Route.NEON_TUNNEL, 1000), 0.82), "route difficulty cap")
	var traffic := Traffic.new(123, 3, RouteRules.Route.DESERT_CANYON)
	var expected := [0, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 0]
	for i in range(expected.size()):
		check(traffic.next_lane(float(i)) == expected[i], "seeded traffic at tick %d" % i)
	if failures == 0:
		print("Godot core rules tests passed")
	quit(1 if failures else 0)
