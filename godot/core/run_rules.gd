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


class ScoreState:
	var multiplier := 1
	var score := 0
	var clean_pass_chain := 0
	var best_clean_pass_chain := 0
	var crashed := false

	func clean_pass(base_points: int) -> void:
		assert(base_points > 0)
		if crashed:
			return
		score += base_points * multiplier
		clean_pass_chain += 1
		best_clean_pass_chain = maxi(best_clean_pass_chain, clean_pass_chain)
		multiplier = mini(8, multiplier + 1)

	func collision() -> void:
		crashed = true
		multiplier = 1
		clean_pass_chain = 0
