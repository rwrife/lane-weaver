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
const CRUISE_LIMIT := 42.0
const HIGH_LIMIT := 60.0
const BLOCK_LENGTH := 288.0
const PARKING_BAYS := [[48, 56, 120, 176, 184, 240], [72, 80, 144, 152, 216, 272]]

class Vehicle:
	var active := false
	var lane := 0
	var distance := 0.0
	var bay := -1

var vehicles: Array[Vehicle] = []
var traffic: Array[Vehicle] = []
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
var traffic_mps := 0.0
var wheelie := 0.0
var _next_city_row := 0.0


static func city_spacing(seconds: float) -> float:
	return lerpf(34.0, 20.0, clampf(seconds / 150.0, 0.0, 1.0))


static func lane_x(lane: float) -> float:
	# The two parking strips are narrower than the through lanes (0..2).
	var center := clampf(lane, 0., 2.)
	return (center - 1.) * LANE_WIDTH + (lane - center) * 2.9


func _init() -> void:
	for i in range(VEHICLE_COUNT):
		vehicles.append(Vehicle.new())
	traffic.append_array(vehicles)
	for side in range(PARKING_BAYS.size()):
		for bay in PARKING_BAYS[side]:
			var parked := Vehicle.new()
			parked.bay = bay
			parked.lane = -1 if side == 0 else 3
			traffic.append(parked)


func start(seed: int, route: int) -> void:
	city = route == Routes.Route.COASTAL_METROPOLIS
	motion = Rules.LaneMotion.new(5, 1, -1) if city else Rules.LaneMotion.new(3, 1)
	score = Rules.ScoreState.new()
	scheduler = Traffic.new(seed, 3, route)
	elapsed = 0.0
	distance = 0.0
	spawn_timer = 0.6
	running = true
	paused = false
	game_over = false
	for vehicle in traffic:
		vehicle.active = city and vehicle.bay >= 0
		if vehicle.active:
			vehicle.distance = vehicle.bay
	speed_mps = CITY_START_MPS if city else 18.0
	wheelie = 0.0
	traffic_mps = speed_mps * .42 if city else 0.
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


func tick(delta: float, throttle := false, lift := false) -> void:
	assert(is_finite(delta) and delta >= 0.0)
	if not running or paused or game_over:
		return
	# Keep the impact pose close to first contact even after a long frame.
	while city and delta > 1. / 30.:
		_step(1. / 30., throttle, lift)
		if game_over:
			return
		delta -= 1. / 30.
	_step(delta, throttle, lift)


func _step(delta: float, throttle: bool, lift: bool) -> void:
	elapsed += delta
	var cruise := Rules.speed(elapsed, CITY_START_MPS if city else 18.0, 0.35, CRUISE_LIMIT)
	if city:
		speed_mps = move_toward(speed_mps, HIGH_LIMIT if throttle else cruise, (9. if throttle else 6.) * delta)
		wheelie = move_toward(wheelie, 1. if lift else 0., delta * (2.4 if lift else 3.2))
		traffic_mps = cruise - minf(18., cruise * .58)
	else:
		speed_mps = cruise
	distance += speed_mps * delta
	var travel := (speed_mps - traffic_mps) * delta
	# At full throttle two shifts must still fit between the tightest moving rows.
	var lane_speed := maxf(LANE_SPEED, (speed_mps - traffic_mps) / 6.5) if city else LANE_SPEED
	var previous_lane_position: float = motion.position
	motion.tick(delta, lane_speed)
	var player_x := lane_x(motion.position)
	for vehicle in traffic:
		if not vehicle.active:
			continue
		var previous := vehicle.distance
		var advance := speed_mps * delta if vehicle.bay >= 0 else travel
		vehicle.distance -= advance
		if vehicle.distance >= 3.:
			continue
		var vehicle_x := lane_x(vehicle.lane)
		# Check lateral movement only while the vehicle overlaps the player longitudinally.
		var enter := 0.0
		var leave := delta
		if advance > 0.0:
			enter = maxf(0.0, (previous - 3.0) / advance * delta)
			leave = minf(delta, (previous + 3.0) / advance * delta)
		elif absf(previous) >= 3.0:
			leave = -1.0
		var enter_x := lane_x(move_toward(previous_lane_position, motion.target_lane, lane_speed * enter))
		var leave_x := lane_x(move_toward(previous_lane_position, motion.target_lane, lane_speed * maxf(0.0, leave)))
		if enter < leave and minf(enter_x, leave_x) < vehicle_x + 1.45 and maxf(enter_x, leave_x) > vehicle_x - 1.45:
			score.collision()
			game_over = true
			return
		if delta == 0.0 and absf(previous) < 3.0 and absf(player_x - vehicle_x) < 1.45:
			score.collision()
			game_over = true
			return
		if vehicle.bay >= 0:
			if vehicle.distance < -12.:
				vehicle.distance += BLOCK_LENGTH
			continue
		if previous > 1.7 and vehicle.distance <= 1.7:
			var pass_time := (previous - 1.7) / travel * delta
			var pass_x := lane_x(move_toward(previous_lane_position, motion.target_lane, lane_speed * pass_time))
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
