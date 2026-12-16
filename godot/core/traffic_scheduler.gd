extends RefCounted

const RouteRules = preload("res://godot/core/route_rules.gd")
const UINT_MAX := 0xffffffff

class LaneChange:
	var from_lane: int
	var to_lane: int
	var lead_seconds: float

var _state: int
var _lane_count: int
var _route: int
var _straight_rows := 1


func _init(seed: int, lane_count: int, route: int) -> void:
	assert(seed >= 0 and seed <= UINT_MAX and lane_count >= 2)
	assert(route >= RouteRules.Route.DESERT_CANYON and route <= RouteRules.Route.COASTAL_METROPOLIS)
	_state = seed if seed != 0 else 0x6d2b79f5
	_lane_count = lane_count
	_route = route


func _roll() -> int:
	_state = (_state ^ (_state << 13)) & UINT_MAX
	_state = (_state ^ (_state >> 17)) & UINT_MAX
	_state = (_state ^ (_state << 5)) & UINT_MAX
	return _state


func next_lane(elapsed: float) -> int:
	var density := minf(0.85, 0.12 + RouteRules.difficulty(_route, elapsed) * 0.38)
	var spawn := float(_roll()) / float(UINT_MAX) < density
	var lane := _roll() % _lane_count
	return lane if spawn else -1


func city_row(elapsed: float) -> Array[int]:
	var first := int(_roll() % 3)
	var lanes: Array[int] = [first]
	var progress := clampf(elapsed / 150.0, 0.0, 1.0)
	if float(_roll()) / UINT_MAX < lerpf(0.25, 0.9, progress):
		lanes.append((first + 1 + int(_roll() % 2)) % 3)
	return lanes


func city_change(lanes: Array[int]) -> LaneChange:
	if _straight_rows > 0:
		_straight_rows -= 1
		return null
	_straight_rows = 2 + _roll() % 3
	# Rows move at the same speed. Reserve one empty neighbour for one car;
	# no other car in this row can cross or claim the same gap.
	var change := LaneChange.new()
	if lanes.size() == 1:
		change.from_lane = lanes[0]
		change.to_lane = 1 if lanes[0] != 1 else 2 * (_roll() % 2)
	else:
		change.to_lane = 3 - lanes[0] - lanes[1]
		change.from_lane = 1 if change.to_lane != 1 else lanes[_roll() % 2]
	change.lead_seconds = lerpf(1.4, 2.55, float(_roll()) / UINT_MAX)
	return change
