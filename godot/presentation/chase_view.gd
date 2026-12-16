extends Node3D

const Street = preload("res://godot/presentation/city_street.gd")
const State = preload("res://godot/core/run_state.gd")
const Routes = preload("res://godot/core/route_rules.gd")
const Bike = preload("res://godot/art/apex.glb")

@onready var street := Street.new()
var rider: Node3D
@onready var camera := Camera3D.new()
var cars: Array[Node3D] = []
var preview := State.new()
var wheels: Array[Node3D] = []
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
	for i in range(State.VEHICLE_COUNT):
		var car := Street.make_car(i)
		add_child(car)
		cars.append(car)
	preview.start(30, Routes.Route.COASTAL_METROPOLIS)
	present(preview,0.)


func present(state: State, delta: float) -> void:
	var run := state if state.running else preview
	var x := (run.motion.position - 1.) * State.LANE_WIDTH
	rider.position.x = x
	if not run.paused and not run.game_over:
		var target := clampf(run.motion.target_lane-run.motion.position,-1.,1.)
		rider.rotation.z = lerpf(rider.rotation.z,-target*.49,1.-exp(-delta*16.))
	for wheel in wheels:
		wheel.rotation.x = fmod(-run.distance/.322,TAU)
	street.scroll(run.distance)
	var pace := clampf((run.speed_mps-18.)/24.,0.,1.)
	speed_fx.visible = state.running and not run.paused and not run.game_over and pace > .08
	shutter.set_shader_parameter("pace",pace)
	camera.fov = lerpf(46.5,53.,pace)
	camera.position = Vector3(x*.8+.56,2.18+.008*pace*sin(run.distance*.91),3.46)
	camera.look_at(Vector3(x*.97,.73,-1.34),Vector3.UP)
	camera.rotate_object_local(Vector3.BACK,rider.rotation.z*.13)
	for i in range(cars.size()):
		var vehicle := run.vehicles[i]
		cars[i].visible = vehicle.active
		if vehicle.active:
			cars[i].position = Vector3((vehicle.lane-1)*State.LANE_WIDTH,0,-vehicle.distance)
