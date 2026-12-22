extends RefCounted

signal car_passed(offset_x: float, closing_mps: float)
signal car_wrecked(index: int, offset_x: float)
signal scored(kind: StringName, points: int)

const Rules = preload("res://godot/core/run_rules.gd")
const Traffic = preload("res://godot/core/traffic_scheduler.gd")
const Routes = preload("res://godot/core/route_rules.gd")

const LANE_WIDTH := 3.2
const PASS_RANGE := LANE_WIDTH * 1.2
const SPAWN_DISTANCE := 75.0
const VEHICLE_COUNT := 18
const LANE_SPEED := 3.0
const CITY_VIEW := 154.0
const CRUISE_LIMIT := Rules.CityMotion.CRUISE_LIMIT
const HIGH_LIMIT := Rules.CityMotion.TOP_SPEED
const CITY_STEP := 1. / 120.
# Car body (0.93 m) and bike (0.37 m) half-widths leave room to split a row.
const CITY_CONTACT := 1.30
# Less than about 60 cm between the handlebar and the car.
const CLOSE_PASS := 1.9
const BOOST_MINIMUM := .35
const BOOST_SECONDS := 4.
# Protection after a boost ends, so it never runs out inside a car.
const BOOST_GRACE := .5
const TANKERS := 2
const TANKER_ROWS := 7
const TANKER_BLAST := 24.
const SIGNAL_SECONDS := .8
const CHANGE_SECONDS := 1.7
const BLOCK_LENGTH := 288.0
const PARKING_BAYS := [[48, 56, 120, 176, 184, 240], [72, 80, 144, 152, 216, 272]]

class Vehicle:
	var active := false
	var lane := 0.
	var distance := 0.0
	var bay := -1
	var wrecked := false
	var tanker := false
	var change: Traffic.LaneChange
	var change_time := -1.

	func advance_change(delta: float, closing_speed: float) -> void:
		if change_time < 0.:
			if distance > closing_speed * change.lead_seconds:
				return
			change_time = 0.
		change_time += delta
		if change_time < SIGNAL_SECONDS:
			return
		var progress := smoothstep(SIGNAL_SECONDS, SIGNAL_SECONDS + CHANGE_SECONDS, change_time)
		lane = lerpf(change.from_lane, change.to_lane, progress)
		if progress >= 1.:
			change = null
			change_time = -1.

var vehicles: Array[Vehicle] = []
var traffic: Array[Vehicle] = []
var motion: Rules.LaneMotion
var ride: Rules.CityMotion
var score: Rules.ScoreState
var scheduler: Traffic
var elapsed := 0.0
var distance := 0.0
var spawn_timer := 0.6
var running := false
var paused := false
var game_over := false
var city := false
var player_x: float:
	get:
		return ride.x if city else lane_x(motion.position)
var speed_mps: float:
	get:
		return ride.speed_mps if city else Rules.speed(elapsed, 18., .35, CRUISE_LIMIT)
var traffic_mps: float:
	get:
		return ride.traffic_mps if city else 0.
var wheelie := 0.0
var boost := 0.
var boosting := false
var ram_grace := 0.
var _next_city_row := 0.0
var _city_rows := 0


static func city_spacing(seconds: float) -> float:
	return lerpf(34.0, 20.0, clampf(seconds / Rules.CityMotion.RAMP_SECONDS, 0.0, 1.0))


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
	for i in range(TANKERS):
		var truck := Vehicle.new()
		truck.tanker = true
		vehicles.append(truck)
		traffic.append(truck)


func start(seed: int, route: int) -> void:
	city = route == Routes.Route.COASTAL_METROPOLIS
	ride = Rules.CityMotion.new() if city else null
	motion = null if city else Rules.LaneMotion.new(3, 1)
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
		vehicle.wrecked = false
		if vehicle.active:
			vehicle.distance = vehicle.bay
	wheelie = 0.0
	boost = 0.
	boosting = false
	ram_grace = 0.
	if city:
		spawn_vehicle(0 if seed % 2 == 0 else 2, 15.0)
		_next_city_row = 38.0
		_city_rows = 0
		_fill_city()


func _fill_city() -> void:
	while _next_city_row <= CITY_VIEW:
		var lanes := scheduler.city_row(elapsed)
		var change := scheduler.city_change(lanes)
		_city_rows += 1
		var truck_lane: int = lanes[_city_rows / TANKER_ROWS % lanes.size()] if _city_rows % TANKER_ROWS == 4 and lanes.size() > 0 else -1
		for lane in lanes:
			var move := change if change and lane == change.from_lane else null
			if lane != truck_lane or not spawn_vehicle(lane, _next_city_row, move, true):
				spawn_vehicle(lane, _next_city_row, move)
		_next_city_row += city_spacing(elapsed)


func shift(direction: int) -> void:
	if not city and running and not paused and not game_over:
		motion.shift(direction)


func toggle_pause() -> void:
	if running and not game_over:
		paused = not paused


func spawn_vehicle(lane: int, at_distance: float = SPAWN_DISTANCE, change: Traffic.LaneChange = null, tanker := false) -> bool:
	assert(lane >= 0 and lane < 3)
	for vehicle in vehicles:
		if not vehicle.active and vehicle.tanker == tanker:
			vehicle.active = true
			vehicle.wrecked = false
			vehicle.lane = lane
			vehicle.distance = at_distance
			vehicle.change = change
			vehicle.change_time = -1.
			return true
	return false


func tick(delta: float, throttle := 0., lift := 0., steer := 0., brake := 0.) -> void:
	assert(is_finite(delta) and delta >= 0.0)
	if not running or paused or game_over:
		return
	throttle = clampf(throttle, 0., 1.)
	lift = clampf(lift, 0., 1.)
	brake = clampf(brake, 0., 1.)
	# Resolve the curved path and impact pose even after a long frame.
	while city and delta > CITY_STEP:
		_step(CITY_STEP, throttle, lift, steer, brake)
		if game_over:
			return
		delta -= CITY_STEP
	_step(delta, throttle, lift, steer, brake)


func can_boost() -> bool:
	return city and running and not paused and not game_over and not boosting and boost >= BOOST_MINIMUM


func ignite_boost() -> bool:
	if not can_boost():
		return false
	boosting = true
	return true


func _charge(amount: float) -> void:
	if not boosting:
		boost = minf(1., boost + amount)


func _burn(delta: float) -> void:
	ram_grace = maxf(0., ram_grace - delta)
	if not boosting:
		return
	boost = maxf(0., boost - delta / BOOST_SECONDS)
	if boost == 0.:
		boosting = false
		ram_grace = BOOST_GRACE


func _wreck(index: int, offset_x: float, rammed := true) -> void:
	var vehicle := traffic[index]
	vehicle.wrecked = true
	# A parked car keeps its bay so that the next block can fill it again.
	if vehicle.bay < 0:
		vehicle.active = false
	var points := score.clean_pass(1000 if vehicle.tanker else 300)
	# Only a direct hit feeds the boost, or one tanker would refill it.
	if boosting and rammed:
		boost = minf(1., boost + .05)
	scored.emit(&"FUEL BLAST" if vehicle.tanker else &"SMASH", points)
	car_wrecked.emit(index, offset_x)
	if vehicle.tanker:
		_blast(vehicle.distance)


func _blast(at: float) -> void:
	for index in range(traffic.size()):
		var vehicle := traffic[index]
		if vehicle.active and not vehicle.wrecked and absf(vehicle.distance - at) < TANKER_BLAST:
			_wreck(index, lane_x(vehicle.lane) - player_x, false)


func _path_x(from_x: float, fraction: float, delta: float) -> float:
	if city:
		return lerpf(from_x, player_x, fraction)
	# A lane change can finish before the end of a long step.
	return move_toward(from_x, player_x, LANE_SPEED * LANE_WIDTH * delta * fraction)


func _step(delta: float, throttle: float, lift: float, steer: float, brake: float) -> void:
	var previous_x := player_x
	elapsed += delta
	if city:
		_burn(delta)
		ride.tick(delta, elapsed, steer, throttle, brake, boosting)
		var target_lift := 0. if brake > 0. else lift
		wheelie = move_toward(wheelie, target_lift, delta * (2.4 if target_lift > wheelie else 3.2))
		_charge(.04 * wheelie * delta)
		score.tick(delta)
	else:
		motion.tick(delta, LANE_SPEED)
	var forward := (ride.forward_mps if city else speed_mps) * delta
	distance += forward
	var travel := forward - traffic_mps * delta
	var contact := CITY_CONTACT if city else 1.45
	for index in range(traffic.size()):
		var vehicle := traffic[index]
		if not vehicle.active:
			continue
		var previous := vehicle.distance
		var previous_lane := vehicle.lane
		if vehicle.change:
			vehicle.advance_change(delta, ride.forward_mps - traffic_mps)
		var advance := forward if vehicle.bay >= 0 else travel
		vehicle.distance -= advance
		if vehicle.distance >= 3.:
			continue
		var from_x := lane_x(previous_lane)
		var to_x := lane_x(vehicle.lane)
		if previous > -3. and not vehicle.wrecked:
			# Sweep only the part of the path alongside the car, including stationary overlap.
			var enter := maxf(0., (previous - 3.) / advance) if advance > 0. else 0.
			var leave := minf(1., (previous + 3.) / advance) if advance > 0. else 1.
			var enter_x := _path_x(previous_x, enter, delta) - lerpf(from_x, to_x, enter)
			var leave_x := _path_x(previous_x, leave, delta) - lerpf(from_x, to_x, leave)
			if minf(enter_x, leave_x) < contact and maxf(enter_x, leave_x) > -contact:
				if boosting or ram_grace > 0.:
					_wreck(index, -(enter_x + leave_x) * .5)
					if vehicle.bay < 0:
						continue
				else:
					score.collision()
					game_over = true
					return
		if vehicle.bay >= 0:
			if vehicle.distance < -12.:
				vehicle.distance += BLOCK_LENGTH
				vehicle.wrecked = false
			continue
		if previous > 1.7 and vehicle.distance <= 1.7:
			var fraction := (previous - 1.7) / travel
			var pass_x := _path_x(previous_x, fraction, delta)
			var offset_x := lerpf(from_x, to_x, fraction) - pass_x
			if absf(offset_x) < PASS_RANGE:
				var close := city and absf(offset_x) < CLOSE_PASS
				var points := score.clean_pass(200 if close else 100)
				_charge(.14 if close else .06)
				scored.emit(&"NEAR MISS" if close else &"PASS", points)
				car_passed.emit(offset_x, travel / delta)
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
