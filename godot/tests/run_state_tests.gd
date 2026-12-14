extends SceneTree

const RunState = preload("res://godot/core/run_state.gd")
const RouteRules = preload("res://godot/core/route_rules.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _initialize() -> void:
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
	if failures == 0:
		print("Godot run-state tests passed")
	quit(1 if failures else 0)
