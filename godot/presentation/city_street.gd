extends Node3D

const LENGTH := preload("res://godot/core/run_state.gd").BLOCK_LENGTH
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
	var renderer := RenderingServer.get_current_rendering_method()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("1f5096")
	sky_mat.sky_horizon_color = Color("ffb877")
	sky_mat.sky_curve = .13
	sky_mat.sun_angle_max = 14.
	sky_mat.sun_curve = .06
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color("6d6258")
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9c3e6")
	env.ambient_light_sky_contribution = 0.
	env.ambient_light_energy = .5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = .92
	env.ssao_enabled = renderer == "forward_plus"
	env.ssao_radius = .85
	env.ssao_intensity = 1.65
	env.fog_enabled = true
	env.fog_light_color = Color("f7bd8b")
	env.fog_density = .0012
	env.fog_sun_scatter = .06
	env.fog_sky_affect = .08
	env.glow_enabled = true
	env.glow_intensity = .4
	env.glow_bloom = 0.
	env.glow_hdr_threshold = 1.
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-17, 169, 0)
	sun.light_color = Color("ffc583")
	# The web renderer lights in sRGB, without Forward+ tone mapping.
	sun.light_energy = 1. if renderer == "gl_compatibility" else 2.1
	sun.shadow_enabled = true
	sun.shadow_opacity = .94
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90
	sun.shadow_bias = .035
	add_child(sun)
	# Sky bounce from behind keeps the rider and the backs of cars readable.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-32, -24, 0)
	fill.light_color = Color("a9c4ff")
	fill.light_energy = .26 if renderer == "gl_compatibility" else .42
	fill.light_specular = .4
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)
	var asphalt := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(180, 420)
	road.shader = preload("res://godot/presentation/asphalt.gdshader")
	road.set_shader_parameter("aggregate", preload("res://godot/art/pavement.jpg"))
	road.set_shader_parameter("repairs", preload("res://godot/art/repairs.png"))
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
	var branch := CylinderMesh.new()
	branch.material = base
	branch.top_radius = .31
	branch.bottom_radius = .5
	branch.radial_segments = 8
	branch.rings = 0
	branch.height = 1.
	pieces["branch"] = branch
	var foliage := ShaderMaterial.new()
	foliage.shader = preload("res://godot/presentation/leaves.gdshader")
	foliage.set_shader_parameter("leaves", preload("res://godot/art/elm.png"))
	var card := QuadMesh.new()
	card.material = foliage
	pieces["elm"] = card
	_build_block()
	for i in range(2):
		var block := Node3D.new()
		add_child(block)
		blocks.append(block)
	# Both looping blocks use the same geometry and instance buffers.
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
		for block in blocks:
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			block.add_child(node)
	batches.clear()
	scroll(0.)
	var reflections := ReflectionProbe.new()
	reflections.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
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
	var basis := Basis(Vector3.UP,yaw) * Basis.from_scale(Vector3(w,h,d))
	_place(key, basis, Vector3(x,y,z), color)


func _place(key: Variant, basis: Basis, origin: Vector3, color: Color) -> void:
	if not batches.has(key):
		batches[key] = []
	batches[key].append([Transform3D(basis, origin), color])


func _limb(start: Vector3, end: Vector3, width: float) -> void:
	var axis := end - start
	var basis := Basis(Quaternion(Vector3.UP, axis.normalized()))
	basis *= Basis.from_scale(Vector3(width, axis.length() + .06, width))
	_place("branch", basis, (start + end) * .5, Color("625545"))


func _tree(base: Vector3) -> void:
	var scale_y := rng.randf_range(.86,1.32)
	var spread := rng.randf_range(.95,1.42)
	var fork := base + Vector3(rng.randf_range(-.17,.17), 2.14 * scale_y, .13)
	_part("trim",base.x,.19,base.z,1.35,.027,1.65,Color("49473a"))
	_limb(base, fork, .39 * spread)
	var tint := Color("ebf9d8").lerp(Color("a1c8ac"),rng.randf())
	var yaw := rng.randf() * TAU
	for i in range(8):
		var angle := yaw + i * 2.4
		var radial := Vector3(cos(angle),0,sin(angle))
		var joint := fork + radial * (rng.randf_range(.46,.86) * spread) + Vector3.UP * (.8 + i * .27) * scale_y
		_limb(fork, joint, .17)
		for side in [-1,1]:
			var tip := joint + radial.rotated(Vector3.UP,side*.48) * spread * (1.68-i*.16)
			tip.y += rng.randf_range(.65,1.68) * scale_y
			_limb(joint, tip, .092)
			var radius := rng.randf_range(2.1,3.2) * spread
			for k in range(3):
				var basis := Basis(Vector3.UP,angle + k * 1.05) * Basis(Vector3.RIGHT,rng.randf_range(-.85,.85))
				basis *= Basis.from_scale(Vector3(radius,radius*.88,1.))
				_place("elm",basis,tip+Vector3.UP*.55,tint * (.81+i*.041))


func _build_block() -> void:
	var stone := Color("b8b2a1")
	var metal := Color("536269")
	for s in [-1,1]:
		for i in range(24):
			var z := -6.-i*12.
			for slab in range(6):
				_part("trim",s*9.7,.09,z+slab*2.-5.,4.8,.18,1.98,stone*rng.randf_range(.87,1.))
			_part("trim",s*7.37,.11,z,.24,.22,11.93,Color("d2cbb7"))
			if i % 8 != 3:
				_tree(Vector3(s*8.86,.18,z+rng.randf_range(1.6,3.65)))
			if i % 4 == 1:
				_part("trim",s*7.41,.22,z,.22,.04,5.4,Color("c2994b"))
				_part("trim",s*7.99,1.4,z,.067,2.8,.067,metal)
				_part("trim",s*7.99,2.48,z,.51,.67,.06,Color("ecead9"))
				_part("trim",s*7.99,2.67,z+.035,.47,.19,.02,Color("296067"))
				_part("trim",s*7.99,2.39,z+.035,.34,.043,.02,metal)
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
			var h := 3.2 * rng.randi_range(2,8)
			var width := rng.randf_range(8.,12.)
			var front := rng.randf_range(11.94,13.05)
			var wall: float = s*(front + width*.5)
			var depth := rng.randf_range(14.5,17.8)
			var tint := Color(rng.randf_range(.80,1.),rng.randf_range(.83,1.),rng.randf_range(.84,1.))
			var kind := rng.randi_range(0,2)
			_part(kind,wall,h*.5+3.6,z,width,h,depth,tint)
			_part(3,wall,1.83,z,width+.18,3.62,depth,Color(tint.r,float(i%2)*.52+.22,float((i/2)%2)*.52+.22))
			_part("trim",wall,3.67,z,width+.46,.22,depth+.26,stone)
			_part("trim",wall,h+3.6,z,width+.38,.34,depth+.23,Color("93938b"))
			_part("trim",wall,h+4.19,z-2.,width*.47,.88,depth*.40,metal)
			for dz in [-1.,1.]:
				_part("trim",s*front,1.85,z+dz*(depth*.5-.19),.49,3.7,.38,stone)
				_part("trim",s*front,h*.5+3.6,z+dz*(depth*.5-.19),.28,h,.31,stone)
			var accent: Color = [Color("27515a"),Color("9f4a32"),Color("ba8e53"),Color("355a47")][i%4]
			if i % 3 != 1:
				for dz in [-3.4,3.4]:
					_part("trim",s*(front-.71),2.71,z+dz,1.37,.11,6.38,accent)
					_part("trim",s*(front-1.37),2.61,z+dz,.09,.28,6.38,accent)
					_part("trim",s*(front-1.37),2.51,z+dz,.10,.04,6.38,stone)
			if kind == 0:
				for floor_index in range(1,int(h/3.2)):
					var y := 3.6+floor_index*3.2
					_part("trim",s*(front-.53),y,z,1.14,.16,5.18,stone)
					_part("trim",s*(front-1.06),y+.95,z,.047,.06,5.18,metal)
					for rail in range(13):
						_part("trim",s*(front-1.06),y+.48,z+rail*.42-2.52,.034,.95,.04,metal)
			else:
				for floor_index in range(1,int(h/3.2)):
					_part("trim",wall,3.6+floor_index*3.2,z,width+.34,.16,depth+.12,stone if kind == 1 else metal)
			var tower := rng.randf_range(18.,52.)
			_part(rng.randi_range(0,2),s*rng.randf_range(33.,49.),tower*.5,z+4.,15.,tower,15.,tint)


func make_tanker() -> Node3D:
	var truck := Node3D.new()
	var red := _paint("c8321f", .32, .15)
	var chrome := _paint("c9d0d2", .22, .75)
	var dark := _paint("20262a", .8, 0.)
	var tank := CylinderMesh.new()
	tank.top_radius = .93
	tank.bottom_radius = .93
	tank.height = 3.5
	tank.radial_segments = 28
	_mesh(truck, tank, red, Vector3(0, 1.62, .62), PI * .5)
	for z in [-1.1, .55, 2.2]:
		var band := CylinderMesh.new()
		band.top_radius = .955
		band.bottom_radius = .955
		band.height = .13
		band.radial_segments = 28
		_mesh(truck, band, chrome, Vector3(0, 1.62, z), PI * .5)
	var cap := SphereMesh.new()
	cap.radius = .92
	cap.height = .5
	_mesh(truck, cap, red, Vector3(0, 1.62, 2.37), PI * .5)
	_box(truck, Vector3(1.86, 1.75, 1.35), Vector3(0, 1.32, -1.95), _paint("e8e4d8", .4, .1))
	_box(truck, Vector3(1.66, .62, .1), Vector3(0, 1.72, -2.6), dark)
	_box(truck, Vector3(1.88, .5, .75), Vector3(0, 1.72, -2.05), dark)
	_box(truck, Vector3(1.1, .3, 5.), Vector3(0, .58, 0), dark)
	_box(truck, Vector3(1.86, .22, .16), Vector3(0, .62, 2.55), chrome)
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = Color("ff2a16")
	for s in [-1, 1]:
		_box(truck, Vector3(.34, .15, .05), Vector3(s * .7, .63, 2.65), lamp)
		for z in [-1.95, .95, 1.95]:
			var tire := CylinderMesh.new()
			tire.top_radius = .47
			tire.bottom_radius = .47
			tire.height = .32
			var wheel := _mesh(truck, tire, dark, Vector3(s * .78, .47, z), 0.)
			wheel.rotation.z = PI * .5
	# A bright diamond marks the target from a long way back.
	var sign := _box(truck, Vector3(.74, .74, .03), Vector3(0, 1.62, 2.64), _paint("ffc21a", .6, 0.))
	sign.rotation.z = PI * .25
	var text := Label3D.new()
	text.text = "FUEL"
	text.font_size = 64
	text.pixel_size = .0052
	text.modulate = Color("1c1c1c")
	text.outline_size = 0
	text.position = Vector3(0, 1.62, 2.67)
	truck.add_child(text)
	return truck


func _paint(color: String, roughness: float, metallic: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(color)
	paint.roughness = roughness
	paint.metallic = metallic
	return paint


func _mesh(parent: Node3D, mesh: PrimitiveMesh, material: Material, at: Vector3, pitch: float) -> MeshInstance3D:
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation.x = pitch
	parent.add_child(part)
	return part


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, material, at, 0.)


func make_car(i: int) -> Node3D:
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
	if not pieces.has("contact"):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://godot/presentation/contact.gdshader")
		var shadow := PlaneMesh.new()
		shadow.size = Vector2(2.55,5.1)
		shadow.material = mat
		pieces["contact"] = shadow
	var contact := MeshInstance3D.new()
	contact.mesh = pieces.contact
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.position.y = .018
	car.add_child(contact)
	return car
