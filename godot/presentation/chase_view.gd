extends Node3D

const Street = preload("res://godot/presentation/city_street.gd")
const State = preload("res://godot/core/run_state.gd")
const Routes = preload("res://godot/core/route_rules.gd")
const Bike = preload("res://godot/art/apex.glb")
const Crash = preload("res://godot/presentation/crash.gd")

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
@onready var speed_fx := ColorRect.new()
var shutter := ShaderMaterial.new()


func _ready() -> void:
	add_child(street)
	rider = Bike.instantiate()
	add_child(rider)
	wheels.append(rider.find_child("RearWheel",true,false))
	wheels.append(rider.find_child("FrontWheel",true,false))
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
	for i in range(preview.traffic.size()):
		var car := street.make_car(i)
		add_child(car)
		cars.append(car)
		if i < State.VEHICLE_COUNT:
			var indicator := MeshInstance3D.new()
			indicator.mesh = lamp
			indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			car.add_child(indicator)
			indicators.append(indicator)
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
	lamp.position = Vector3(.64 * direction, .8, 2.1)
	lamp.visible = fmod(vehicle.change_time, .6) < .38
	var turn := maxf(0., vehicle.change_time - State.SIGNAL_SECONDS) / State.CHANGE_SECONDS
	cars[i].rotation.y = -direction * sin(PI * turn) * deg_to_rad(4.)


func present(state: State, delta: float) -> void:
	var run := state if state.running else preview
	if crash:
		if run.game_over:
			crash.follow(camera)
			return
		crash.free()
		crash = null
		rider.show()
	var x := run.player_x
	var pace := clampf((run.speed_mps-18.)/(State.HIGH_LIMIT-18.),0.,1.)
	_lean(run, pace, delta)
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
	speed_fx.visible = state.running and not run.paused and not run.game_over and pace > .08
	shutter.set_shader_parameter("pace",pace)
	# Keep the road around the bike visible on a tall phone without stretching it.
	var narrow := 1. - smoothstep(.45, 1.35, get_viewport().get_visible_rect().size.aspect())
	camera.fov = lerpf(46.5,53.,pace) + narrow * 38.
	var offset := .48 + pitch * 1.95 + bank * (.25 + .15 * pace)
	camera.position = Vector3(clampf(x*.92+offset,-6.57,6.57),2.24+.008*pace*sin(run.distance*.91)+pitch*.65,3.53+pitch*.58)
	camera.look_at(Vector3(x*.95-bank*.32,.73+pitch*.54,-1.34),Vector3.UP)
	camera.rotate_object_local(Vector3.BACK,bank*.07)
	for i in range(cars.size()):
		var vehicle := run.traffic[i]
		cars[i].visible = vehicle.active and vehicle.distance > -4. and vehicle.distance < State.CITY_VIEW
		if vehicle.active:
			cars[i].position = Vector3(State.lane_x(vehicle.lane),0,-vehicle.distance)
			if vehicle.bay < 0:
				_present_change(i, vehicle)
	if run.game_over:
		crash = Crash.new()
		add_child(crash)
		crash.launch(run,rider,cars,street,camera)


func showing_crash() -> bool:
	return crash != null and crash.age < Crash.DURATION
