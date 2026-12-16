extends RefCounted

const Rules = preload("res://godot/core/run_rules.gd")
const Traffic = preload("res://godot/core/traffic_scheduler.gd")
const Routes = preload("res://godot/core/route_rules.gd")

const LANE_WIDTH := 3.2
const SPAWN_DISTANCE := 75.0
const VEHICLE_COUNT := 18
const LANE_SPEED := 3.0
const CITY_VIEW := 154.0
const CITY_START_MPS := 26.0

class Vehicle:
	var active := false
	var lane := 0
	var distance := 0.0

var vehicles: Array[Vehicle] = []
var motion: Rules.LaneMotion
var score: Rules.ScoreState
var scheduler
var elapsed := 0.0
var distance := 0.0
var spawn_timer := 0.6
var running := false
var paused := false
var game_over := false
var city := false
var speed_mps := 18.0
var _next_city_row := 0.0


static func city_spacing(seconds: float) -> float:
	return lerpf(34.0, 20.0, clampf(seconds / 150.0, 0.0, 1.0))


func _init() -> void:
	for i in range(VEHICLE_COUNT):
		vehicles.append(Vehicle.new())


func start(seed: int, route: int) -> void:
	motion = Rules.LaneMotion.new(3, 1)
	score = Rules.ScoreState.new()
	scheduler = Traffic.new(seed, 3, route)
	elapsed = 0.0
	distance = 0.0
	spawn_timer = 0.6
	running = true
	paused = false
	game_over = false
	for vehicle in vehicles:
		vehicle.active = false
	city = route == Routes.Route.COASTAL_METROPOLIS
	speed_mps = CITY_START_MPS if city else 18.0
	if city:
		spawn_vehicle(0 if seed % 2 == 0 else 2, 15.0)
		_next_city_row = 38.0
		_fill_city()


func _fill_city() -> void:
	while _next_city_row <= CITY_VIEW:
		for lane in scheduler.city_row(elapsed):
			spawn_vehicle(lane, _next_city_row)
		_next_city_row += city_spacing(elapsed)


func shift(direction: int) -> void:
	if running and not paused and not game_over:
		motion.shift(direction)


func toggle_pause() -> void:
	if running and not game_over:
		paused = not paused


func spawn_vehicle(lane: int, at_distance: float = SPAWN_DISTANCE) -> bool:
	assert(lane >= 0 and lane < 3)
	for vehicle in vehicles:
		if not vehicle.active:
			vehicle.active = true
			vehicle.lane = lane
			vehicle.distance = at_distance
			return true
	return false


func tick(delta: float) -> void:
	assert(is_finite(delta) and delta >= 0.0)
	if not running or paused or game_over:
		return
	elapsed += delta
	speed_mps = Rules.speed(elapsed, CITY_START_MPS if city else 18.0, 0.35, 42.0)
	distance += speed_mps * delta
	# City cars move with the rider. Limit closing speed so even a two-lane
	# change fits between the tightest rows at maximum density.
	var travel := (minf(18.0, speed_mps * 0.58) if city else speed_mps) * delta
	var previous_lane_position: float = motion.position
	motion.tick(delta, LANE_SPEED)
	var player_x := (motion.position - 1.0) * LANE_WIDTH
	for vehicle in vehicles:
		if not vehicle.active:
			continue
		var previous := vehicle.distance
		vehicle.distance -= travel
		var vehicle_x := (vehicle.lane - 1.0) * LANE_WIDTH
		# Check lateral movement only while the vehicle overlaps the player longitudinally.
		var enter := 0.0
		var leave := delta
		if travel > 0.0:
			enter = maxf(0.0, (previous - 3.0) / travel * delta)
			leave = minf(delta, (previous + 3.0) / travel * delta)
		elif absf(previous) >= 3.0:
			leave = -1.0
		var enter_x := (move_toward(previous_lane_position, float(motion.target_lane), LANE_SPEED * enter) - 1.0) * LANE_WIDTH
		var leave_x := (move_toward(previous_lane_position, float(motion.target_lane), LANE_SPEED * maxf(0.0, leave)) - 1.0) * LANE_WIDTH
		if enter < leave and minf(enter_x, leave_x) < vehicle_x + 1.45 and maxf(enter_x, leave_x) > vehicle_x - 1.45:
			score.collision()
			game_over = true
			return
		if delta == 0.0 and absf(previous) < 3.0 and absf(player_x - vehicle_x) < 1.45:
			score.collision()
			game_over = true
			return
		if previous > 1.7 and vehicle.distance <= 1.7:
			var pass_time := (previous - 1.7) / travel * delta
			var pass_x := (move_toward(previous_lane_position, float(motion.target_lane), LANE_SPEED * pass_time) - 1.0) * LANE_WIDTH
			if absf(pass_x - vehicle_x) < LANE_WIDTH * 1.2:
				score.clean_pass(100)
		if vehicle.distance < -8.0:
			vehicle.active = false
	if city:
		_next_city_row -= travel
		_fill_city()
		return
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		var lane: int = scheduler.next_lane(elapsed)
		if lane >= 0:
			spawn_vehicle(lane)
		spawn_timer = maxf(0.35, 1.05 - elapsed * 0.003)
