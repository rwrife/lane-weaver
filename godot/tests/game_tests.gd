extends SceneTree

const RouteRules = preload("res://godot/core/route_rules.gd")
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
	var scene := load("res://godot/main.tscn").instantiate()
	root.add_child(scene)
	scene._unhandled_input(action("ui_accept"))
	check(scene.run.running, "accept starts a run")
	scene._unhandled_input(action("ui_left"))
	check(scene.run.motion.target_lane == 0, "left changes lanes")
	scene._unhandled_input(action("ui_cancel"))
	check(scene.run.paused, "cancel pauses")
	scene._unhandled_input(action("ui_accept"))
	check(not scene.run.paused, "accept resumes")
	scene.run.start(123, RouteRules.Route.DESERT_CANYON)
	scene.run.spawn_vehicle(1, 0.0)
	scene.run.tick(0.0)
	check(scene.run.game_over, "collision ends run")
	scene._unhandled_input(action("ui_accept"))
	check(scene.run.running and not scene.run.game_over and scene.run.distance == 0.0, "accept restarts")
	scene.free()
	if failures == 0:
		print("Godot game scene tests passed")
	quit(1 if failures else 0)
