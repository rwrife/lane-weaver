extends Node2D

signal boost_requested

const STEERING := Rect2(26, 574, 358, 120)
const POWER := Rect2(1052, 287, 202, 407)
const BOOST := Rect2(26, 478, 358, 84)
const CENTER := Vector2(205, 650)
const NEUTRAL := Vector2(1200, 520)
const TURN := 136.
const GAS := 110.
const LIFT_START := 132.
const LIFT_END := 192.
const BRAKE := 120.
const DEAD_ZONE := 10.
const FREE := -1
const MOUSE := -2
const INK := Color(.045, .065, .078, .82)
const GOLD := Color("f5ba66")
const CORAL := Color("ff8668")
const TRACK := Color(1, 1, 1, .32)

var high_contrast := false
var text_scale := 1.
var boost_hint := ""
var steer := 0.
var throttle := 0.
var lift := 0.
var brake := 0.
var boost := 0.
var boost_ready := false
var boosting := false
var _steering_id := FREE
var _power_id := FREE
var _travel := 0.
var _power_offset := Vector2.ZERO


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	clear()
	var size := get_viewport_rect().size
	position.y = size.y - STEERING.end.y - 26.
	_power_offset.x = size.x - POWER.end.x - 26.
	queue_redraw()


func clear() -> void:
	_release(_steering_id)
	_release(_power_id)


func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_press(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_press(MOUSE, event.position, event.pressed and not event.canceled)
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(MOUSE, event.position)


func _press(id: int, point: Vector2, pressed: bool) -> void:
	_release(id)
	if not pressed:
		return
	var local := to_local(point)
	if BOOST.has_point(local):
		boost_requested.emit()
	elif STEERING.has_point(local) and _steering_id == FREE:
		_steering_id = id
	elif POWER.has_point(local - _power_offset) and _power_id == FREE:
		_power_id = id
	_drag(id, point)


func _release(id: int) -> void:
	if id == FREE:
		return
	if id == _steering_id:
		_steering_id = FREE
		steer = 0.
	elif id == _power_id:
		_power_id = FREE
		_travel = 0.
		throttle = 0.
		lift = 0.
		brake = 0.
	queue_redraw()


func _drag(id: int, point: Vector2) -> void:
	if id == _steering_id:
		var offset := to_local(point).x - CENTER.x
		steer = signf(offset) * clampf(inverse_lerp(DEAD_ZONE, TURN, absf(offset)), 0., 1.)
	elif id == _power_id:
		# Leave a band of full throttle before the wheel starts to rise.
		_travel = clampf(NEUTRAL.y - to_local(point).y, -BRAKE, LIFT_END)
		if absf(_travel) <= DEAD_ZONE:
			_travel = 0.
		throttle = clampf(inverse_lerp(DEAD_ZONE, GAS, _travel), 0., 1.)
		lift = clampf(inverse_lerp(LIFT_START, LIFT_END, _travel), 0., 1.)
		brake = clampf(inverse_lerp(DEAD_ZONE, BRAKE, -_travel), 0., 1.)
	else:
		return
	queue_redraw()


func show_boost(level: float, ready: bool, active: bool) -> void:
	boost = level
	boost_ready = ready
	boosting = active
	queue_redraw()


func _thumb(at: Vector2, color: Color, held: bool) -> void:
	draw_circle(at, 27., INK, true, -1., true)
	draw_circle(at, 22., color if held else Color.WHITE, true, -1., true)
	draw_circle(at, 10., INK, true, -1., true)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var ink := Color.BLACK if high_contrast else INK
	draw_rect(BOOST, ink)
	var charge := CORAL if boosting or boost_ready else GOLD
	charge.a = .95 if boosting or boost_ready else .5
	draw_rect(Rect2(BOOST.position, Vector2(BOOST.size.x * boost, BOOST.size.y)), charge)
	var prompt := "SMASH!" if boosting else "BOOST"
	if boost_ready:
		prompt = "TAP TO BOOST" if boost_hint.is_empty() else boost_hint + "   BOOST"
	var size := mini(36, roundi(30 * text_scale))
	draw_string_outline(font, Vector2(26, 531), prompt, HORIZONTAL_ALIGNMENT_CENTER, BOOST.size.x, size, 6, INK)
	draw_string(font, Vector2(26, 531), prompt, HORIZONTAL_ALIGNMENT_CENTER, BOOST.size.x, size)
	draw_rect(STEERING, ink)
	draw_string(font, Vector2(43, 608), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, mini(26, roundi(20 * text_scale)))
	draw_string(font, Vector2(26, 608), "STEER", HORIZONTAL_ALIGNMENT_CENTER, STEERING.size.x, mini(26, roundi(20 * text_scale)), GOLD)
	draw_string(font, Vector2(353, 608), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, mini(26, roundi(20 * text_scale)))
	var end := Vector2.RIGHT * TURN
	draw_line(CENTER - end, CENTER + end, TRACK, 8.)
	for tick: float in [-1., -.5, 0., .5, 1.]:
		var mark := CENTER + end * tick
		draw_line(mark + Vector2.UP * 11., mark + Vector2.DOWN * 11., Color.WHITE, 2.)
	var knob := CENTER + end * steer
	draw_line(CENTER, knob, GOLD, 8.)
	_thumb(knob, GOLD, _steering_id != FREE)

	draw_set_transform(_power_offset)
	draw_rect(POWER, ink)
	var top := NEUTRAL + Vector2.UP * LIFT_END
	draw_line(top, NEUTRAL + Vector2.DOWN * BRAKE, TRACK, 8.)
	draw_line(top, NEUTRAL + Vector2.UP * LIFT_START, GOLD, 8.)
	var accent := CORAL if brake > 0. else GOLD
	knob = NEUTRAL + Vector2.UP * _travel
	draw_line(NEUTRAL, knob, accent, 8.)
	_mark("WHEELIE", LIFT_END, GOLD)
	_mark("GAS", GAS, GOLD)
	_mark("COAST", 0., Color.WHITE)
	_mark("BRAKE", -BRAKE, CORAL)
	_thumb(knob, accent, _power_id != FREE)


func _mark(text: String, travel: float, color: Color) -> void:
	var point := NEUTRAL + Vector2.UP * travel
	draw_line(point + Vector2.LEFT * 14., point + Vector2.RIGHT * 14., color, 3.)
	draw_string(ThemeDB.fallback_font, point + Vector2(-144, 8), text, HORIZONTAL_ALIGNMENT_RIGHT, 110, mini(23, roundi(19 * text_scale)), color)
