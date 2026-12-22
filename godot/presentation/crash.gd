extends Node3D

const State = preload("res://godot/core/run_state.gd")
const Street = preload("res://godot/presentation/city_street.gd")
const Burst = preload("res://godot/presentation/impact_burst.gd")
const DURATION := 3.4
const BIKE_PARTS := ["Chassis", "Fairing", "Tail", "Exhaust", "Controls", "FrontWheel", "RearWheel"]

class TrafficBody extends AnimatableBody3D:
	var model: Node3D

var age := 0.
var torso: RigidBody3D
var limbs := {}
var moving: Array[TrafficBody] = []
var traffic_speed := 0.
var camera_origin: Vector3
var camera_fov: float
var impact: Vector3
var side: float
var burst: Burst
var deflected := false


func launch(run: State, bike: Node3D, cars: Array[Node3D], street: Street, camera: Camera3D) -> void:
	impact = Vector3(run.player_x,0,0)
	camera_origin = camera.position
	camera_fov = camera.fov
	side = -1. if impact.x > 0. else 1.
	traffic_speed = run.traffic_mps * .78
	var ground := StaticBody3D.new()
	add_child(ground)
	_box(ground,Vector3(42,.5,165),Vector3(0,-.25,-60))
	for edge in [-1,1]:
		_box(ground,Vector3(.24,.24,165),Vector3(edge*7.37,.12,-60))
		_box(ground,Vector3(.5,12,165),Vector3(edge*12.,6,-60))
	_continue_traffic(run,cars,street)
	_break_apart(bike,run.speed_mps)
	bike.hide()
	if DisplayServer.get_name() != "headless":
		burst = Burst.new()
		burst.position = impact
		add_child(burst)


func _box(body: PhysicsBody3D, size: Vector3, offset := Vector3.ZERO) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var collider := CollisionShape3D.new()
	collider.shape = box
	collider.position = offset
	body.add_child(collider)


func _continue_traffic(run: State, cars: Array[Node3D], street: Street) -> void:
	var next_lane := clampi(1 + roundi(run.player_x / State.LANE_WIDTH) + int(side),0,2)
	var following := false
	for i in range(cars.size()):
		var vehicle := run.traffic[i]
		if not vehicle.active or vehicle.wrecked:
			continue
		if absf(vehicle.lane - next_lane) * State.LANE_WIDTH < 1.86 and vehicle.distance < 0.:
			following = true
		if vehicle.bay >= 0:
			var parked := StaticBody3D.new()
			parked.position = cars[i].position
			add_child(parked)
			_car_shape(parked)
		else:
			_moving_car(cars[i])
	# The riding pool retires cars behind the chase camera. Continue the
	# adjacent lane from outside the frame when there is no trailing car left.
	if not following:
		var trailing := street.make_car(5)
		trailing.position = Vector3(State.lane_x(next_lane),0,8.5)
		add_child(trailing)
		_moving_car(trailing)


func _car_shape(body: PhysicsBody3D) -> void:
	_box(body,Vector3(1.86,.85,4.22),Vector3(0,.58,0))
	_box(body,Vector3(1.47,.48,2.08),Vector3(0,1.23,.17))


func _moving_car(model: Node3D) -> void:
	var body := TrafficBody.new()
	body.sync_to_physics = false
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = .08
	body.position = model.position
	add_child(body)
	_car_shape(body)
	# Keep pooled models in their owner so restarting only removes the crash.
	body.model = model
	moving.append(body)


func _break_apart(bike: Node3D, speed: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(speed * 100.)
	for mesh in bike.find_children("*","MeshInstance3D",true,false):
		var part := mesh as MeshInstance3D
		var body := RigidBody3D.new()
		body.name = part.name
		body.transform = global_transform.affine_inverse() * part.global_transform
		# Interlocking fairings and suit pieces must not push each other apart.
		body.collision_layer = 2
		body.collision_mask = 1
		body.continuous_cd = true
		add_child(body)
		var visual := MeshInstance3D.new()
		visual.mesh = part.mesh
		body.add_child(visual)
		var bounds := part.get_aabb()
		if part.name.ends_with("Wheel"):
			var tire := CylinderShape3D.new()
			tire.radius = .322
			tire.height = bounds.size.x
			var collider := CollisionShape3D.new()
			collider.shape = tire
			collider.rotation.z = PI * .5
			body.add_child(collider)
		else:
			_box(body,bounds.size*.87,bounds.get_center())
		if BIKE_PARTS.has(String(part.name)):
			body.linear_velocity = Vector3(rng.randf_range(-6.,6.),rng.randf_range(2.,6.),rng.randf_range(-8.,2.))
			body.angular_velocity = Vector3(rng.randf_range(-16.,16.),8.,rng.randf_range(-12.,12.))
			if part.name == &"FrontWheel":
				body.linear_velocity = Vector3(-side*5.5,4.,-6.)
			elif part.name == &"RearWheel":
				body.linear_velocity = Vector3(side*4.,3.,-2.)
			body.physics_material_override = PhysicsMaterial.new()
			body.physics_material_override.bounce = .32
		else:
			limbs[part.name] = body
			body.mass = 6. if part.name == &"Torso" else 1.5
			body.angular_velocity = Vector3(-4.6,side*1.2,rng.randf_range(-2.,2.))
			body.linear_velocity = Vector3(side*2.9,5.4,-(7.+speed*.115))
			body.linear_velocity += body.angular_velocity.cross(body.position-impact-Vector3.UP)
			if part.name.ends_with("Forearm"):
				body.linear_velocity += Vector3(signf(part.position.x)*3.5,2.2,-2.)
			elif part.name.ends_with("Shin"):
				body.linear_velocity += Vector3(signf(part.position.x)*1.7,-.5,3.5)
			body.linear_damp = .43
			body.angular_damp = .85
			body.contact_monitor = true
			body.max_contacts_reported = 4
			body.body_entered.connect(_on_contact)
	torso = limbs.Torso
	_joint(torso,limbs.Helmet,bike.to_global(Vector3(0,1.29,-.37)),.48)
	for s in [-1,1]:
		var prefix := "Left" if s < 0 else "Right"
		var arm: RigidBody3D = limbs[prefix+"Arm"]
		var thigh: RigidBody3D = limbs[prefix+"Thigh"]
		_joint(torso,arm,bike.to_global(Vector3(.188*s,1.21,-.23)),1.6)
		_joint(arm,limbs[prefix+"Forearm"],bike.to_global(Vector3(.295*s,1.03,-.216)),1.25)
		_joint(torso,thigh,bike.to_global(Vector3(.11*s,.865,.197)),1.28)
		_joint(thigh,limbs[prefix+"Shin"],bike.to_global(Vector3(.192*s,.63,-.08)),1.65)


func _on_contact(body: Node) -> void:
	# Deflect the rider up over the hood rather than pinning them to a flat bumper.
	if body is TrafficBody and not deflected and age > .5 and age < DURATION:
		deflected = true
		_deflect.call_deferred()


func _deflect() -> void:
	for limb: RigidBody3D in limbs.values():
		limb.apply_central_impulse(Vector3(-side*3.,6.2,-1.) * limb.mass)
	torso.apply_torque_impulse(Vector3(-2.,0.,1.))


func _joint(a: RigidBody3D, b: RigidBody3D, pivot: Vector3, swing: float) -> void:
	var joint := ConeTwistJoint3D.new()
	add_child(joint)
	joint.global_position = pivot
	joint.swing_span = swing
	joint.twist_span = .47
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)


func _physics_process(delta: float) -> void:
	age += delta
	for body in moving:
		body.position.z -= traffic_speed * delta
		body.model.position = body.position
		body.model.visible = body.position.z < 5. and body.position.z > -State.CITY_VIEW
	if burst:
		burst.advance(age)
	if age >= DURATION:
		for child in get_children():
			if child is RigidBody3D:
				child.freeze = true
		set_physics_process(false)


func follow(camera: Camera3D) -> void:
	var reveal := smoothstep(0.,.52,age)
	var focus := torso.position
	var offset := Vector3(-side*4.2,3.45,4.1)
	var eye := focus + offset
	eye.x = clampf(eye.x,-7.,7.)
	eye.y = maxf(eye.y,3.45)
	camera.position = camera_origin.lerp(eye,reveal)
	camera.fov = lerpf(camera_fov,61.,reveal)
	camera.look_at(focus.lerp(impact+Vector3(0,.96,-1.),(1.-reveal)*.65),Vector3.UP)
