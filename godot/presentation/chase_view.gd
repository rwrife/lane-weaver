extends Node3D

const Street = preload("res://godot/presentation/city_street.gd")
const State = preload("res://godot/core/run_state.gd")
const Routes = preload("res://godot/core/route_rules.gd")
const Bike = preload("res://godot/art/apex.glb")
const Rider = preload("res://godot/art/rider.glb")
const Wreckage = preload("res://godot/presentation/wreckage.gd")
const Crash = preload("res://godot/presentation/crash.gd")

signal exploded(tanker: bool)

@onready var street := Street.new()
var rider: Node3D
@onready var camera := Camera3D.new()
var cars: Array[Node3D] = []
var indicators: Array[MeshInstance3D] = []
var preview := State.new()
var wheels: Array[Node3D] = []
var bank := 0.
var bank_velocity := 0.
var crash: Crash
var reduced_motion := false
var camera_shake := true
var trauma := 0.
var ride_distance := 0.
var rush := 0.
var flame := MeshInstance3D.new()
var flame_light := OmniLight3D.new()
@onready var wreckage := Wreckage.new()
@onready var speed_fx := ColorRect.new()
var shutter := ShaderMaterial.new()


func _ready() -> void:
	add_child(street)
	add_child(wreckage)
	rider = Bike.instantiate()
	rider.add_child(Rider.instantiate())
	add_child(rider)
	wheels.append(rider.find_child("RearWheel",true,false))
	wheels.append(rider.find_child("FrontWheel",true,false))
	_add_flame()
	var film := CanvasLayer.new()
	film.layer = -1
	add_child(film)
	film.add_child(speed_fx)
	speed_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shutter.shader = preload("res://godot/presentation/peripheral_speed.gdshader")
	speed_fx.material = shutter
	camera.fov = 49.
	camera.near = .14
	camera.far = 245.
	camera.current = true
	add_child(camera)
	var amber := StandardMaterial3D.new()
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amber.albedo_color = Color("ffb522")
	var lamp := BoxMesh.new()
	lamp.size = Vector3(.34, .13, .05)
	lamp.material = amber
	var fleet := preview.traffic.size()
	for i in range(fleet + Wreckage.POOL):
		var tanker := i < fleet and preview.traffic[i].tanker
		var car := street.make_tanker() if tanker else street.make_car(i)
		add_child(car)
		var indicator := MeshInstance3D.new()
		indicator.mesh = lamp
		indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		indicator.hide()
		car.add_child(indicator)
		if i < fleet:
			cars.append(car)
			indicators.append(indicator)
		else:
			wreckage.stock(car, indicator)
	preview.start(30, Routes.Route.COASTAL_METROPOLIS)
	present(preview,0.)


func _lean(run: State, pace: float, delta: float) -> void:
	if run.distance == 0.:
		bank = 0.
		bank_velocity = 0.
		return
	if run.paused or run.game_over:
		return
	var target: float
	if run.city:
		var turn := run.ride.heading / run.ride.MAX_HEADING
		target = -turn * deg_to_rad(lerpf(31., 51., pace)) * (1. - .28 * run.wheelie)
	else:
		target = -clampf(run.motion.target_lane - run.motion.position, -1., 1.) * .49
	# A damped roll gives a little follow-through as the rider changes sides.
	if reduced_motion:
		target *= .35
	var remaining := minf(delta, .35)
	while remaining > 0.:
		var step := minf(remaining, State.CITY_STEP)
		bank_velocity += ((target - bank) * 576. - bank_velocity * 30.) * step
		bank += bank_velocity * step
		remaining -= step


func _present_change(i: int, vehicle: State.Vehicle) -> void:
	var lamp := indicators[i]
	if not vehicle.change or vehicle.change_time < 0.:
		lamp.hide()
		cars[i].rotation.y = 0.
		return
	var direction := vehicle.change.to_lane - vehicle.change.from_lane
	lamp.position = Vector3(.64 * direction, .8, 2.7 if vehicle.tanker else 2.1)
	lamp.visible = fmod(vehicle.change_time, .6) < .38
	var turn := maxf(0., vehicle.change_time - State.SIGNAL_SECONDS) / State.CHANGE_SECONDS
	cars[i].rotation.y = -direction * sin(PI * turn) * deg_to_rad(4.)


func _add_flame() -> void:
	var exhaust := rider.find_child("Exhaust",true,false) as MeshInstance3D
	var cone := CylinderMesh.new()
	cone.top_radius = .085
	cone.bottom_radius = .012
	cone.height = 1.15
	cone.cap_top = false
	cone.cap_bottom = false
	var burn := ShaderMaterial.new()
	burn.shader = preload("res://godot/presentation/exhaust_flame.gdshader")
	cone.material = burn
	flame.mesh = cone
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.rotation.x = -PI * .5
	var bounds := exhaust.get_aabb()
	flame.position = Vector3(bounds.get_center().x, bounds.get_center().y, bounds.end.z + .5)
	flame_light.light_color = Color("ff9a52")
	flame_light.omni_range = 4.5
	flame_light.position.y = -.4
	flame.add_child(flame_light)
	exhaust.add_child(flame)


func _present_boost(run: State, delta: float) -> void:
	if run.distance == 0.:
		rush = 0.
	elif not run.paused:
		rush = move_toward(rush, float(run.boosting), delta * (5. if run.boosting else 2.2))
	flame.visible = rush > .02
	flame_light.light_energy = 1.1 * rush
	(flame.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("power", rush)


func smash(run: State, index: int, offset_x: float) -> void:
	var side := signf(offset_x)
	if absf(offset_x) < .25:
		side = 1. if index % 2 == 0 else -1.
	_throw_car(index, side, run.speed_mps)


func _throw_car(index: int, side: float, speed: float) -> void:
	if preview.traffic[index].tanker:
		trauma = 1.
		wreckage.detonate(cars[index].position + Vector3.FORWARD * 3., side, speed * 1.05)
		cars[index].hide()
		return
	var intact := wreckage.launch(cars[index], indicators[index], side, speed)
	cars[index] = intact.model
	indicators[index] = intact.lamp
	trauma = minf(1., trauma + .6)


func _shake(delta: float) -> void:
	trauma = move_toward(trauma, 0., delta * 1.7)
	if not camera_shake or reduced_motion or trauma == 0.:
		return
	var time := crash.age * 14. if crash else ride_distance * .35
	var kick := trauma * trauma
	camera.position += Vector3(sin(time * 3.1), cos(time * 3.7), 0.) * kick * .13
	camera.rotate_object_local(Vector3.BACK, sin(time * 2.3) * kick * .035)


func present(state: State, delta: float) -> void:
	var run := state if state.running else preview
	if run.distance < ride_distance or run.distance == 0.:
		wreckage.clear()
		trauma = 0.
		ride_distance = run.distance
	if not run.paused:
		if crash:
			wreckage.advance(delta, 0., camera.position.x, camera.position.z, 14.)
		else:
			wreckage.advance(delta, run.distance - ride_distance, run.player_x)
	ride_distance = run.distance
	if crash:
		if run.game_over:
			if not reduced_motion:
				crash.follow(camera)
			_shake(delta)
			return
		crash.free()
		crash = null
		rider.show()
	var x := run.player_x
	var pace := clampf((run.speed_mps-18.)/(State.HIGH_LIMIT-18.),0.,1.)
	_lean(run, pace, delta)
	_present_boost(run, delta)
	var rear := wheels[0].position
	var pitch := smoothstep(0.,1.,run.wheelie) * .56
	var yaw := Basis(Vector3.UP, -run.ride.heading) if run.city else Basis.IDENTITY
	# Pitch about the turned rear axle; rolling the body must not steer the front wheel.
	rider.basis = yaw * Basis(Vector3.RIGHT,pitch) * Basis(Vector3.BACK,bank)
	# At deep lean the rear tyre rides on its rounded shoulder instead of its centre.
	var shoulder := rear.y * .94 * cos(bank) + .11 * absf(sin(bank))
	var axle_drop := rear.y - maxf(rear.y * cos(bank), shoulder)
	rider.position = Vector3(x,-axle_drop,0) + yaw * rear - rider.basis * rear
	for wheel in wheels:
		wheel.rotation.x = fmod(-run.distance/.322,TAU)
	street.scroll(run.distance)
	speed_fx.visible = not reduced_motion and state.running and not run.paused and not run.game_over and pace > .08
	shutter.set_shader_parameter("pace",pace + rush * 1.3)
	# Keep the road around the bike visible on a tall phone without stretching it.
	var narrow := 1. - smoothstep(.45, 1.35, get_viewport().get_visible_rect().size.aspect())
	var sway := 0. if reduced_motion else bank
	var bob := 0. if reduced_motion or not camera_shake else .008 * pace * sin(run.distance * .91)
	camera.fov = 53. + narrow * 38. if reduced_motion else lerpf(46.5,53.,pace) + rush * 11. + narrow * (38. - rush * 6.)
	var offset := .48 + pitch * 1.95 + sway * (.25 + .15 * pace)
	camera.position = Vector3(clampf(x*.92+offset,-6.57,6.57),2.24+bob+pitch*.65,3.53+pitch*.58)
	camera.look_at(Vector3(x*.95-sway*.32,.73+pitch*.54,-1.34),Vector3.UP)
	camera.rotate_object_local(Vector3.BACK,sway*.07)
	if not run.paused:
		_shake(delta)
	for i in range(cars.size()):
		var vehicle := run.traffic[i]
		cars[i].visible = vehicle.active and not vehicle.wrecked and vehicle.distance > -4. and vehicle.distance < State.CITY_VIEW
		if vehicle.active:
			cars[i].position = Vector3(State.lane_x(vehicle.lane),0,-vehicle.distance)
			if vehicle.bay < 0:
				_present_change(i, vehicle)
	if run.game_over:
		crash = Crash.new()
		add_child(crash)
		crash.throw_car = _throw_car
		crash.exploded.connect(exploded.emit)
		crash.launch(run,rider,cars,wreckage,camera)
		trauma = 1.


func showing_crash() -> bool:
	return crash != null and crash.age < Crash.DURATION
