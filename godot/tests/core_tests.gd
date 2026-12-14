extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
const Traffic = preload("res://godot/core/traffic_scheduler.gd")
const Rules = preload("res://godot/core/run_rules.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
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
