extends Node3D

const Audio = preload("res://godot/presentation/procedural_audio.gd")
var fire := ShaderMaterial.new()
var flash := OmniLight3D.new()
var plumes: Array[MeshInstance3D] = []


func _ready() -> void:
	flash.light_color = Color("ff933c")
	flash.omni_range = 9.
	flash.position.y = 1.4
	add_child(flash)
	fire.shader = preload("res://godot/presentation/impact.gdshader")
	var quad := QuadMesh.new()
	quad.material = fire
	for i in range(9):
		var plume := MeshInstance3D.new()
		plume.mesh = quad
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.set_instance_shader_parameter("seed_offset",float(i))
		add_child(plume)
		plumes.append(plume)
	var sparks := CPUParticles3D.new()
	sparks.amount = 145
	sparks.lifetime = .96
	sparks.one_shot = true
	sparks.explosiveness = .98
	sparks.direction = Vector3.UP
	sparks.spread = 90.
	sparks.initial_velocity_min = 4.
	sparks.initial_velocity_max = 13.
	sparks.gravity = Vector3(0,-16,0)
	sparks.particle_flag_align_y = true
	sparks.position.y = .66
	var spark := BoxMesh.new()
	spark.size = Vector3(.019,.21,.019)
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.albedo_color = Color(4.,1.6,.23)
	spark.material = ember
	sparks.mesh = spark
	add_child(sparks)
	sparks.emitting = true
	var sound := AudioStreamPlayer.new()
	sound.stream = Audio.impact()
	add_child(sound)
	sound.play()
	advance(0.)


func advance(age: float) -> void:
	if age > 2.25:
		hide()
		return
	flash.light_energy = 14. * exp(-age*6.)
	fire.set_shader_parameter("age",age)
	for i in range(plumes.size()):
		var a := i*2.4
		var spread := (1.-exp(-age*11.)) * (1.45 if i > 0 else 0.)
		plumes[i].position = Vector3(cos(a)*spread,.58+age*(1.45+i*.26),sin(a)*spread*.69)
		plumes[i].scale = Vector3.ONE * (.54+(1.-exp(-age*9.))*(3.6-i*.16)+age*.82)
