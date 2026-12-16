extends Node3D

const LENGTH := 288.0
const Facade = preload("res://godot/presentation/facade.gdshader")
const TEXTURES := [preload("res://godot/art/facade0.jpg"), preload("res://godot/art/facade1.jpg"),
	preload("res://godot/art/facade2.jpg"), preload("res://godot/art/shops.jpg")]
const Sedan = preload("res://godot/art/saloon.glb")
const Estate = preload("res://godot/art/touring.glb")
const COLORS := ["c4c9c7","295064","b4b1a3","733d36","42484e","c7a466","4c6066","c4cbd2"]

var batches := {}
var pieces := {}
var rng := RandomNumberGenerator.new()
var road := ShaderMaterial.new()
var blocks: Array[Node3D] = []


func _ready() -> void:
	rng.seed = 19084
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("064582")
	sky_mat.sky_horizon_color = Color("a1bacd")
	sky_mat.sky_curve = .055
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color("787d77")
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c2c6c7")
	env.ambient_light_sky_contribution = .17
	env.ambient_light_energy = .41
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = .86
	env.ssao_enabled = true
	env.ssao_radius = .85
	env.ssao_intensity = 1.65
	env.fog_enabled = true
	env.fog_light_color = Color("c2d5dd")
	env.fog_density = 0.00115
	env.fog_sky_affect = .08
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -41, 0)
	sun.light_color = Color("fff0da")
	sun.light_energy = 1.02
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 74
	sun.shadow_bias = .035
	add_child(sun)
	var asphalt := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(180, 420)
	road.shader = preload("res://godot/presentation/asphalt.gdshader")
	road.set_shader_parameter("aggregate", preload("res://godot/art/pavement.jpg"))
	ground.material = road
	asphalt.mesh = ground
	asphalt.position.z = -175
	add_child(asphalt)
	var base := StandardMaterial3D.new()
	base.vertex_color_use_as_albedo = true
	base.vertex_color_is_srgb = true
	pieces["trim"] = BoxMesh.new()
	pieces.trim.material = base
	for i in range(TEXTURES.size()):
		var mat := ShaderMaterial.new()
		mat.shader = Facade
		mat.set_shader_parameter("atlas", TEXTURES[i])
		mat.set_shader_parameter("shop", i == 3)
		var cube := BoxMesh.new()
		cube.material = mat
		pieces[i] = cube
	var foliage := StandardMaterial3D.new()
	foliage.albedo_texture = preload("res://godot/art/elm.png")
	foliage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	foliage.alpha_scissor_threshold = .48
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage.roughness = 1.
	var card := QuadMesh.new()
	card.material = foliage
	pieces["elm"] = card
	_build_block()
	for i in range(2):
		var block := Node3D.new()
		add_child(block)
		blocks.append(block)
		for key in batches:
			var data: Array = batches[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = pieces[key]
			mm.instance_count = data.size()
			for j in range(data.size()):
				mm.set_instance_transform(j,data[j][0])
				mm.set_instance_color(j,data[j][1])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			block.add_child(node)
	batches.clear()
	scroll(0.)
	var reflections := ReflectionProbe.new()
	reflections.size = Vector3(20,14,66)
	reflections.position = Vector3(0,4,-17)
	reflections.origin_offset = Vector3(0,-2.5,12)
	reflections.intensity = .72
	reflections.max_distance = 85.
	add_child(reflections)


func scroll(distance: float) -> void:
	var phase := fposmod(distance + 14., LENGTH)
	for i in range(blocks.size()):
		blocks[i].position.z = phase - i*LENGTH
	road.set_shader_parameter("odometer", fposmod(distance, LENGTH*100.))


func _part(key: Variant, x: float,y: float,z: float, w: float,h: float,d: float,
		color: Color, yaw: float = 0.) -> void:
	if not batches.has(key):
		batches[key] = []
	var basis := Basis(Vector3.UP,yaw) * Basis.from_scale(Vector3(w,h,d))
	batches[key].append([Transform3D(basis,Vector3(x,y,z)),color])


func _build_block() -> void:
	var stone := Color("b8b2a1")
	var metal := Color("536269")
	for s in [-1,1]:
		for i in range(24):
			var z := -6.-i*12.
			_part("trim",s*9.7,.09,z,4.8,.18,11.98,stone)
			_part("trim",s*7.37,.11,z,.24,.22,11.93,Color("d2cbb7"))
			if i % 8 != 0:
				var span := rng.randf_range(6.6,9.3)
				for a in [.55,2.38]:
					_part("elm",s*9.1,span*.50,z+2.,span*.95,span,1.,Color.WHITE,a)
			if i % 2 == 0:
				_part("trim",s*7.91,2.9,z,.12,5.8,.12,metal)
				_part("trim",s*7.24,5.78,z,1.42,.09,.10,metal)
				_part("trim",s*6.57,5.71,z,.62,.12,.27,Color("b1b8ae"))
			if i%8 == 3:
				_part("trim",s*7.85,2.5,z,.15,5.0,.15,metal)
				_part("trim",s*5.25,4.9,z,5.3,.14,.12,metal)
				_part("trim",s*3.75,4.55,z,.31,.89,.26,Color("363c36"))
				_part("trim",s*3.75,4.30,z+.143,.17,.16,.03,Color("8bca83"))
			if i%8 == 5:
				# Cantilever shelter, route board and a slatted bench.
				for dz in [-1.4,1.4]:
					_part("trim",s*10.4,1.42,z+dz,.09,2.85,.09,metal)
				_part("trim",s*9.68,2.84,z,1.7,.13,3.45,metal)
				_part("trim",s*10.37,1.46,z+1.1,.14,1.8,.87,Color("627c80"))
				_part("trim",s*10.26,1.71,z+1.1,.05,.83,.68,Color("dfd5ad"))
				for k in range(3):
					_part("trim",s*(10.15-.13*k),.61,z-.25,.105,.07,1.65,Color("876648"))
				for dz in [-.94,.39]:
					_part("trim",s*10.,.32,z+dz,.10,.53,.13,metal)
		for i in range(16):
			var z := -9.-18.*i
			var wall: float = s*rng.randf_range(16.6,20.)
			var h := rng.randf_range(6.,20.)
			var width := rng.randf_range(8.,12.)
			var depth := rng.randf_range(14.5,17.8)
			var tint := Color(rng.randf_range(.80,1.),rng.randf_range(.83,1.),rng.randf_range(.84,1.))
			var kind := rng.randi_range(0,2)
			_part(kind,wall,h*.5+3.6,z,width,h,depth,tint)
			_part(3,wall,1.83,z,width+.18,3.62,depth,Color(tint.r,float(i%2)*.52+.22,float((i/2)%2)*.52+.22))
			_part("trim",wall,3.67,z,width+.46,.22,depth+.26,stone)
			_part("trim",wall,h+3.6,z,width+.38,.34,depth+.23,Color("93938b"))
			_part("trim",wall,h+4.19,z-2.,width*.47,.88,depth*.40,metal)
			var tower := rng.randf_range(18.,52.)
			_part(rng.randi_range(0,2),s*rng.randf_range(33.,49.),tower*.5,z+4.,15.,tower,15.,tint)
	# Curbside traffic is outside the three playable lanes.
	for kind in [Sedan,Estate]:
		var source: Node = kind.instantiate()
		var mesh_node := source.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var mesh: Mesh = mesh_node.mesh
		var key := "parked_%s" % pieces.size()
		pieces[key] = mesh
		for s in [-1,1]:
			for i in range(7):
				_part(key,s*6.32,0,-12.-i*41.-(9. if kind == Estate else 0.),1,1,1,Color.WHITE)
		source.free()


static func make_car(i: int) -> Node3D:
	var car: Node3D = (Estate if i%3 == 0 else Sedan).instantiate()
	# The headless dummy renderer cannot allocate a per-instance paint override.
	if DisplayServer.get_name() == "headless":
		return car
	var part := car.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	for k in range(part.mesh.get_surface_count()):
		var mat := part.mesh.surface_get_material(k) as StandardMaterial3D
		if mat and mat.resource_name == "bodywork":
			var paint := mat.duplicate() as StandardMaterial3D
			paint.albedo_color = Color(COLORS[i%COLORS.size()])
			part.set_surface_override_material(k,paint)
	return car
