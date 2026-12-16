extends RefCounted

const RouteRules = preload("res://godot/core/route_rules.gd")
const UINT_MAX := 0xffffffff

var _state: int
var _lane_count: int
var _route: int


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
