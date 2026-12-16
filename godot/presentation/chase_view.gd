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
var preview := State.new()
var wheels: Array[Node3D] = []
var bank := 0.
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
	for i in range(preview.traffic.size()):
		var car := street.make_car(i)
		add_child(car)
		cars.append(car)
	preview.start(30, Routes.Route.COASTAL_METROPOLIS)
	present(preview,0.)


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
	if run.distance == 0.:
		bank = 0.
	if not run.paused and not run.game_over:
		var target := run.ride.heading / run.ride.MAX_HEADING if run.city else clampf(run.motion.target_lane-run.motion.position,-1.,1.)
		bank = lerpf(bank,-target*.49,1.-exp(-delta*16.))
	var rear := wheels[0].position
	var pitch := smoothstep(0.,1.,run.wheelie) * .56
	rider.basis = Basis(Vector3.BACK,bank) * Basis(Vector3.RIGHT,pitch)
	rider.position = Vector3(x,0,0) + rear - rider.basis * rear
	for wheel in wheels:
		wheel.rotation.x = fmod(-run.distance/.322,TAU)
	street.scroll(run.distance)
	var pace := clampf((run.speed_mps-18.)/(State.HIGH_LIMIT-18.),0.,1.)
	speed_fx.visible = state.running and not run.paused and not run.game_over and pace > .08
	shutter.set_shader_parameter("pace",pace)
	camera.fov = lerpf(46.5,53.,pace)
	var offset := .48 + pitch * 1.95
	camera.position = Vector3(minf(x*.88+offset,6.57),2.24+.008*pace*sin(run.distance*.91)+pitch*.65,3.53+pitch*.58)
	camera.look_at(Vector3(x*.95,.73+pitch*.54,-1.34),Vector3.UP)
	camera.rotate_object_local(Vector3.BACK,bank*.13)
	for i in range(cars.size()):
		var vehicle := run.traffic[i]
		cars[i].visible = vehicle.active and vehicle.distance > -4. and vehicle.distance < State.CITY_VIEW
		if vehicle.active:
			cars[i].position = Vector3(State.lane_x(vehicle.lane),0,-vehicle.distance)
	if run.game_over:
		crash = Crash.new()
		add_child(crash)
		crash.launch(run,rider,cars,street,camera)


func showing_crash() -> bool:
	return crash != null and crash.age < Crash.DURATION
