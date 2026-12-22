extends RefCounted


static func speed(elapsed: float, base_speed: float, ramp: float, maximum: float) -> float:
	assert(elapsed >= 0.0 and base_speed >= 0.0 and ramp >= 0.0 and maximum >= base_speed)
	return minf(maximum, base_speed + elapsed * ramp)


static func overlaps(a: Rect2, b: Rect2) -> bool:
	assert(a.size.x >= 0.0 and a.size.y >= 0.0 and b.size.x >= 0.0 and b.size.y >= 0.0)
	return a.intersects(b)


class LaneMotion:
	var lane_count: int
	var first_lane: int
	var target_lane: int
	var position: float

	func _init(count: int, start: int, first: int = 0) -> void:
		assert(count > 0 and start >= first and start < first + count)
		lane_count = count
		first_lane = first
		target_lane = start
		position = float(start)

	func shift(direction: int) -> void:
		assert(direction == -1 or direction == 1)
		target_lane = clampi(target_lane + direction, first_lane, first_lane + lane_count - 1)

	func tick(delta: float, lanes_per_second: float) -> void:
		assert(delta >= 0.0 and lanes_per_second > 0.0)
		position = move_toward(position, float(target_lane), delta * lanes_per_second)


class CityMotion:
	const ROAD_LIMIT := 6.6
	const MAX_HEADING := PI / 11.
	const START_MINIMUM := 20.
	const START_SPEED := 26.
	const CRUISE_LIMIT := 42.
	const TOP_SPEED := 60.
	const BOOST_SPEED := 78.
	const RAMP_SECONDS := 150.

	var x := 0.
	var heading := 0.
	var speed_mps := START_SPEED
	var minimum_mps := START_MINIMUM
	var forward_mps := START_SPEED
	var traffic_mps := START_SPEED * .42

	func tick(delta: float, elapsed: float, steer: float, throttle: float, brake: float,
			boosting := false) -> void:
		minimum_mps = lerpf(START_MINIMUM, CRUISE_LIMIT, clampf(elapsed / RAMP_SECONDS, 0., 1.))
		var cruise := minf(CRUISE_LIMIT, minimum_mps + START_SPEED - START_MINIMUM)
		if boosting:
			speed_mps = move_toward(speed_mps, BOOST_SPEED, 34. * delta)
		elif brake > 0.:
			speed_mps = maxf(minimum_mps, speed_mps - 18. * brake * delta)
		elif speed_mps > TOP_SPEED:
			speed_mps = move_toward(speed_mps, TOP_SPEED, 14. * delta)
		elif throttle > 0.:
			speed_mps = clampf(speed_mps + 9. * throttle * delta, minimum_mps, TOP_SPEED)
		else:
			speed_mps = maxf(minimum_mps, move_toward(speed_mps, cruise, 4. * delta))
		traffic_mps = cruise - minf(18., cruise * .58)

		# Steering sets a bounded heading, never an accumulated turn angle.
		var target := clampf(steer, -1., 1.) * MAX_HEADING
		var rate := 15. if target == 0. or heading * target < 0. else 8.
		var previous := heading
		heading = move_toward(heading, target, MAX_HEADING * rate * delta)
		var travel_angle := (previous + heading) * .5
		x = clampf(x + speed_mps * sin(travel_angle) * delta, -ROAD_LIMIT, ROAD_LIMIT)
		if absf(x) >= ROAD_LIMIT and heading * x > 0.:
			heading = 0.
			travel_angle = 0.
		forward_mps = speed_mps * cos(travel_angle)


class ScoreState:
	const COMBO_SECONDS := 4.
	var multiplier := 1
	var combo_left := 0.
	var score := 0
	var clean_pass_chain := 0
	var best_clean_pass_chain := 0
	var crashed := false

	func tick(delta: float) -> void:
		combo_left = maxf(0., combo_left - delta)
		if combo_left == 0.:
			multiplier = 1
			clean_pass_chain = 0

	func clean_pass(base_points: int) -> int:
		assert(base_points > 0)
		if crashed:
			return 0
		var earned := base_points * multiplier
		score += earned
		combo_left = COMBO_SECONDS
		clean_pass_chain += 1
		best_clean_pass_chain = maxi(best_clean_pass_chain, clean_pass_chain)
		multiplier = mini(8, multiplier + 1)
		return earned

	func collision() -> void:
		crashed = true
		combo_left = 0.
		multiplier = 1
		clean_pass_chain = 0
