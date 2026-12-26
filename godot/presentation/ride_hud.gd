extends Node2D

const POPUP_SECONDS := .95
const GOLD := Color("f5ba66")
const INK := Color(.045, .065, .078, .9)
const HEAT: Array[Color] = [Color.WHITE, Color("ffe3a8"), Color("ffc76b"), Color("ff9f45"), Color("ff6a3d")]

class Callout:
	var text: String
	var points: int
	var color: Color
	var age := 0.

var reduced_motion := false
var high_contrast := false
var text_scale := 1.
var popups: Array[Callout] = []
var multiplier := 1
var combo := 0.
var pulse := 0.
var font := ThemeDB.fallback_font


func award(kind: StringName, points: int) -> void:
	# An ordinary pass only feeds the combo; keep the callouts for the risky ones.
	pulse = 1.
	if kind == &"PASS":
		return
	var popup := Callout.new()
	popup.text = kind
	popup.points = points
	# White stays readable over a fireball; gold and orange do not.
	popup.color = GOLD if kind == &"NEAR MISS" else Color.WHITE
	# Cars caught in a blast score in the same frame; keep the cause on top.
	var under_blast := not popups.is_empty() and popups[0].text == "FUEL BLAST" and popups[0].age == 0.
	popups.insert(int(under_blast), popup)
	if popups.size() > 3:
		popups.pop_back()
	queue_redraw()


func clear() -> void:
	popups.clear()
	pulse = 0.
	combo = 0.
	queue_redraw()


func present(new_multiplier: int, combo_fraction: float, delta: float) -> void:
	multiplier = new_multiplier
	combo = combo_fraction
	pulse = move_toward(pulse, 0., delta * 5.)
	for popup in popups:
		popup.age += delta
	popups = popups.filter(func(p: Callout): return p.age < POPUP_SECONDS)
	queue_redraw()


func _centered(text: String, x: float, y: float, size: int, color: Color) -> void:
	x -= 260.
	size = mini(52, roundi(size * text_scale))
	if high_contrast:
		color = Color(1, 1, 1, color.a)
	draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER, 520., size, 12, Color(0, 0, 0, color.a * .9))
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER, 520., size, color)


func _draw() -> void:
	var width := get_viewport_rect().size.x
	var middle := width * .5
	if multiplier > 1 and combo > 0.:
		var color := HEAT[mini(HEAT.size() - 1, int(multiplier / 2.))]
		var center := middle + (54. if width < 1080. else 0.)
		_centered("x%d" % multiplier, center, 82., roundi(50. if reduced_motion else 50. + 16. * pulse), color)
		draw_rect(Rect2(center - 52., 95., 104., 6.), INK)
		draw_rect(Rect2(center - 51., 96., 102. * combo, 4.), color)
	# In portrait the speed panel reaches the middle, so callouts start below it.
	var top := 165. * minf(text_scale, 1.3) + 50. if width < 1080. else 150.
	for i in range(popups.size()):
		var popup := popups[i]
		var life := popup.age / POPUP_SECONDS
		var color := popup.color
		color.a = 1. - smoothstep(.6, 1., life)
		var pop := 1. if reduced_motion else 1. + .5 * (1. - smoothstep(0., .14, popup.age))
		var y := top + i * 36. * text_scale - (0. if reduced_motion else 12. * life)
		_centered("%s  +%d" % [popup.text, popup.points], middle, y, roundi((29. - i * 4.) * pop), color)
