extends Node3D

const Burst = preload("res://godot/presentation/impact_burst.gd")
const POOL := 7
const GRAVITY := 19.
const HALF := Vector3(.93, .62, 2.1)
const WALL := 11.4
const BEHIND := 3.
const CLEARANCE := 3.1

class Flight:
	var model: Node3D
	var lamp: Node3D
	var center: Vector3
	var velocity: Vector3
	var spin: Vector3
	var burst: Burst
	var age := 0.

var spares: Array[Flight] = []
var flights: Array[Flight] = []
var rng := RandomNumberGenerator.new()
var shard := BoxMesh.new()


func _ready() -> void:
	rng.seed = 5521
	shard.size = Vector3(.13, .05, .2)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("6d7880")
	metal.metallic = .5
	metal.roughness = .35
	shard.material = metal


func stock(model: Node3D, lamp: Node3D) -> void:
	var flight := Flight.new()
	flight.model = model
	flight.lamp = lamp
	model.hide()
	spares.append(flight)


# Take over the struck model and hand back an intact one for the traffic slot.
func launch(struck: Node3D, lamp: Node3D, side: float, speed: float) -> Flight:
	if spares.is_empty():
		_retire(flights[0])
	var flight: Flight = spares.pop_front()
	var intact := Flight.new()
	intact.model = flight.model
	intact.lamp = flight.lamp
	flight.model = struck
	flight.lamp = lamp
	lamp.hide()
	struck.show()
	flight.center = struck.position + Vector3.UP * HALF.y
	flight.velocity = Vector3(side * rng.randf_range(5., 10.), rng.randf_range(8., 12.5), -speed * rng.randf_range(1.04, 1.22))
	flight.spin = Vector3(rng.randf_range(-7., -3.), side * rng.randf_range(-4., 1.), -side * rng.randf_range(3., 8.))
	flight.age = 0.
	if DisplayServer.get_name() != "headless":
		flight.burst = Burst.new()
		flight.burst.scale = Vector3.ONE * .62
		flight.burst.position = flight.center
		add_child(flight.burst)
		_shatter(flight.center, side)
	flights.append(flight)
	return intact


func _shatter(at: Vector3, side: float) -> void:
	var shards := CPUParticles3D.new()
	shards.mesh = shard
	shards.amount = 34
	shards.lifetime = 1.1
	shards.one_shot = true
	shards.explosiveness = 1.
	shards.direction = Vector3(side * .4, 1., -.7)
	shards.spread = 62.
	shards.initial_velocity_min = 4.
	shards.initial_velocity_max = 15.
	shards.angle_max = 360.
	shards.scale_amount_min = .4
	shards.scale_amount_max = 1.6
	shards.gravity = Vector3.DOWN * 17.
	shards.position = at
	add_child(shards)
	shards.finished.connect(shards.queue_free)
	shards.emitting = true


func advance(delta: float, moved: float, rider_x := 0.) -> void:
	for flight: Flight in flights.duplicate():
		flight.age += delta
		flight.velocity.y -= GRAVITY * delta
		flight.center += flight.velocity * delta + Vector3.BACK * moved
		# Never let a wreck tumble through the camera and hide the next gap.
		var beside := flight.center.x - rider_x
		if flight.center.z > -9. and flight.age > .25 and absf(beside) < CLEARANCE:
			flight.center.x += (1. if beside >= 0. else -1.) * 22. * delta
		var turn := flight.spin * delta
		if turn.length_squared() > 0.:
			flight.model.basis = (Basis(turn.normalized(), turn.length()) * flight.model.basis).orthonormalized()
		_land(flight, delta)
		flight.model.position = flight.center - flight.model.basis.y * HALF.y
		if flight.burst:
			flight.burst.position = flight.center
			flight.burst.advance(flight.age)
		if flight.center.z > BEHIND:
			_retire(flight)


func _land(flight: Flight, delta: float) -> void:
	if absf(flight.center.x) > WALL:
		flight.center.x = signf(flight.center.x) * WALL
		flight.velocity.x *= -.45
	var basis := flight.model.basis
	var clearance := absf(basis.x.y) * HALF.x + absf(basis.y.y) * HALF.y + absf(basis.z.y) * HALF.z
	if flight.center.y >= clearance:
		return
	flight.center.y = clearance
	if flight.velocity.y < -2.:
		flight.velocity.y *= -.38
		flight.velocity.z *= .8
		flight.spin *= .72
	else:
		# Grind to a halt on whichever side is down.
		flight.velocity.y = 0.
		flight.velocity = flight.velocity.move_toward(Vector3.ZERO, 16. * delta)
		flight.spin = flight.spin.move_toward(Vector3.ZERO, 12. * delta)


func _retire(flight: Flight) -> void:
	flight.model.hide()
	flight.model.basis = Basis.IDENTITY
	if flight.burst:
		flight.burst.queue_free()
		flight.burst = null
	flights.erase(flight)
	spares.append(flight)


func clear() -> void:
	while not flights.is_empty():
		_retire(flights[0])