extends Node3D

const State = preload("res://godot/core/run_state.gd")
const Wreckage = preload("res://godot/presentation/wreckage.gd")
const Burst = preload("res://godot/presentation/impact_burst.gd")
const DURATION := 5.6
const PUNT_GAP := .4
const SETTLE := 2.5
const REACTION := .3
const BRAKING := 17.
const BLAST_GAP := .13
const BLAST_RADIUS := 7.
const BIKE_COST := 14500
const TANKER_COST := 240000
const BIKE_PARTS := ["Chassis", "Fairing", "Tail", "Exhaust", "Controls", "FrontWheel", "RearWheel"]

class TrafficBody extends AnimatableBody3D:
	var model: Node3D
	var index := -1
	var spare: Wreckage.Flight
	var speed := 0.
	var brakes := false
	var doomed := false
	var tanker := false
	# Ploughs through the pile-up to reach the rider.
	var unstoppable := false

signal exploded(tanker: bool)

var age := 0.
var torso: RigidBody3D
var limbs := {}
var moving: Array[TrafficBody] = []
var traffic_speed := 0.
var wreckage: Wreckage
var throw_car: Callable
var damage := BIKE_COST
var wrecks := 0
var next_blast := 0.
var camera_origin: Vector3
var camera_fov: float
var impact: Vector3
var side: float
var burst: Burst
var punts := 0
var next_punt := .5
var next_arrival := 1.2


func launch(run: State, bike: Node3D, cars: Array[Node3D], pool: Wreckage, camera: Camera3D) -> void:
	impact = Vector3(run.player_x,0,0)
	wreckage = pool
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
	_continue_traffic(run,cars)
	_break_apart(bike,run.speed_mps)
	bike.hide()
	_hit_struck_car(run)
	if not pool.limit_flashes and DisplayServer.get_name() != "headless":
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


func _continue_traffic(run: State, cars: Array[Node3D]) -> void:
	var next_lane := clampi(1 + roundi(run.player_x / State.LANE_WIDTH) + int(side),0,2)
	var following := false
	for i in range(cars.size()):
		var vehicle := run.traffic[i]
		if not vehicle.active or vehicle.wrecked:
			continue
		if absf(vehicle.lane - next_lane) * State.LANE_WIDTH < 1.86 and vehicle.distance < 0.:
			following = true
		var body := _add_car(cars[i], 0. if vehicle.bay >= 0 else traffic_speed)
		body.index = i
		body.tanker = vehicle.tanker
		body.brakes = vehicle.distance > 0.
	# The riding pool retires cars behind the chase camera. Continue the
	# adjacent lane from outside the frame when there is no trailing car left.
	if not following:
		_trailing_car(next_lane, 8.5, traffic_speed)
	# More drivers arrive too late to stop.
	_trailing_car(1 if next_lane != 1 else next_lane, 16., traffic_speed * 1.9)
	_trailing_car(next_lane, 27., traffic_speed * 2.)


func _trailing_car(lane: int, z: float, speed: float) -> void:
	if wreckage.spares.size() < 4:
		return
	_late_car(State.lane_x(lane), z, speed)


func _late_car(x: float, z: float, speed: float) -> TrafficBody:
	var spare := wreckage.borrow()
	spare.model.position = Vector3(x, 0, z)
	var body := _add_car(spare.model, speed)
	body.spare = spare
	return body


func _car_shape(body: PhysicsBody3D) -> void:
	_box(body,Vector3(1.86,.85,4.22),Vector3(0,.58,0))
	_box(body,Vector3(1.47,.48,2.08),Vector3(0,1.23,.17))


func _add_car(model: Node3D, speed: float) -> TrafficBody:
	var body := TrafficBody.new()
	body.sync_to_physics = false
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = .08
	body.position = model.position
	add_child(body)
	_car_shape(body)
	# Keep pooled models in their owner so restarting only removes the crash.
	body.model = model
	body.speed = speed
	moving.append(body)
	return body


func _hit_struck_car(run: State) -> void:
	var struck: TrafficBody
	for body in moving:
		if body.index >= 0 and absf(body.position.x - impact.x) < 2.2 and absf(body.position.z) < 6.:
			if not struck or absf(body.position.z) < absf(struck.position.z):
				struck = body
	if struck:
		_explode(struck, -side, run.speed_mps * .42)


func _explode(body: TrafficBody, away: float, speed: float) -> void:
	next_blast = age + BLAST_GAP
	moving.erase(body)
	wrecks += 1
	damage += 18200 + wrecks * 3350
	var at := body.position
	if body.tanker:
		damage += TANKER_COST
		for other in moving:
			if other.position.distance_to(at) < State.TANKER_BLAST:
				other.doomed = true
	if body.spare:
		wreckage.throw(body.spare, away, speed)
	else:
		throw_car.call(body.index, away, speed)
	body.queue_free()
	exploded.emit(body.tanker)
	if not torso:
		return
	var reach := torso.position - at
	if age > .3 and Vector2(reach.x, reach.z).length() < BLAST_RADIUS:
		for limb: RigidBody3D in limbs.values():
			limb.apply_central_impulse(Vector3(-signf(torso.position.x) * 2.5, 6.5, -2.) * limb.mass)


func _pile_up() -> void:
	if age < next_blast or wreckage.spares.size() < 2:
		return
	for body in moving:
		if body.doomed:
			_explode(body, -side, maxf(8., body.speed))
			return
		if body.unstoppable:
			continue
		for flight in wreckage.flights:
			if flight.parked or flight.center.y > 2.4:
				continue
			var gap := body.position - flight.center
			if absf(gap.x) < 2. and absf(gap.z) < 4.2:
				_explode(body, signf(gap.x) if gap.x != 0. else side, maxf(8., body.speed * .8))
				return
		for other in moving:
			var gap := body.position - other.position
			if body != other and body.speed > other.speed and absf(gap.x) < 1.6 and absf(gap.z) < 4.3:
				other.doomed = true
				_explode(body, side, body.speed * .8)
				return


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
			body.linear_velocity = Vector3(side*2.4,9.5,-(8.+speed*.13))
			body.linear_velocity += body.angular_velocity.cross(body.position-impact-Vector3.UP)
			if part.name.ends_with("Forearm"):
				body.linear_velocity += Vector3(signf(part.position.x)*3.5,2.2,-2.)
			elif part.name.ends_with("Shin"):
				body.linear_velocity += Vector3(signf(part.position.x)*1.7,-.5,3.5)
			body.linear_damp = .43
			body.angular_damp = .85
			body.physics_material_override = PhysicsMaterial.new()
			body.physics_material_override.bounce = .5
	torso = limbs.Torso
	_joint(torso,limbs.Helmet,bike.to_global(Vector3(0,1.335,-.14)),.48)
	for s in [-1,1]:
		var prefix := "Left" if s < 0 else "Right"
		var arm: RigidBody3D = limbs[prefix+"Arm"]
		var thigh: RigidBody3D = limbs[prefix+"Thigh"]
		_joint(torso,arm,bike.to_global(Vector3(.192*s,1.262,-.075)),1.6)
		_joint(arm,limbs[prefix+"Forearm"],bike.to_global(Vector3(.345*s,1.092,-.19)),1.25)
		_joint(torso,thigh,bike.to_global(Vector3(.095*s,.955,.305)),1.28)
		_joint(thigh,limbs[prefix+"Shin"],bike.to_global(Vector3(.232*s,.755,-.05)),1.65)


func _punt_rider() -> void:
	# Anything that reaches the rider kicks them skyward and blows up for it.
	if age < next_punt or age > DURATION - 1.3:
		return
	for body in moving:
		if _reaches_rider(body.position):
			body.doomed = true
			_punt()
			return
	for flight in wreckage.flights:
		if not flight.parked and flight.velocity.length() > 4. and _reaches_rider(flight.center):
			_punt()
			return
	# Never let the rider lie still: send in another late driver.
	if torso.position.y < 1. and age > next_arrival and not wreckage.spares.is_empty():
		next_arrival = age + .7
		_late_car(torso.position.x,torso.position.z + 13.,maxf(34.,traffic_speed * 2.)).unstoppable = true


func _reaches_rider(at: Vector3) -> bool:
	var gap := torso.position - at
	return absf(gap.x) < 1.6 and absf(gap.z) < 2.9 and gap.y < 2.1


func _punt() -> void:
	punts += 1
	next_punt = age + PUNT_GAP
	var spin := Vector3(-9.,side * 5.,side * 4.)
	var kick := Vector3(-torso.position.x * .7,9.5 + minf(punts,3.),-5.)
	for limb: RigidBody3D in limbs.values():
		limb.linear_velocity = kick + spin.cross(limb.position - torso.position)
		limb.angular_velocity = spin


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
	if age >= DURATION:
		# The result is final, but let a rider in midair come down.
		if age >= DURATION + SETTLE:
			for child in get_children():
				if child is RigidBody3D:
					child.freeze = true
			set_physics_process(false)
		return
	for body in moving:
		if body.brakes and age > REACTION:
			body.speed = move_toward(body.speed, 0., BRAKING * delta)
		body.position.z -= body.speed * delta
		# Late arrivals swerve at the rider: spectacle beats good driving here.
		if body.spare and body.position.z > torso.position.z:
			body.position.x = move_toward(body.position.x,clampf(torso.position.x,-5.5,5.5),6. * delta)
		body.model.position = body.position
		body.model.visible = body.position.z < 5. and body.position.z > -State.CITY_VIEW
	_punt_rider()
	_pile_up()
	if burst:
		burst.advance(age)


func follow(camera: Camera3D) -> void:
	var reveal := smoothstep(0.,.52,age)
	var focus := torso.position
	var offset := Vector3(-side*4.4,4.3,6.6)
	var eye := focus + offset
	eye.x = clampf(eye.x,-7.,7.)
	eye.y = clampf(eye.y,4.,10.)
	camera.position = camera_origin.lerp(eye,reveal)
	camera.fov = lerpf(camera_fov,61.,reveal)
	camera.look_at(focus.lerp(impact+Vector3(0,.96,-1.),(1.-reveal)*.65),Vector3.UP)
