extends RefCounted

const FONT_PATH := "res://assets/fonts/NotoSansCJKsc-Regular.otf"


static func build(parent: Node3D, entrance: Vector3, title: String, radius: float) -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://assets/shaders/dusk_sky.gdshader")
	sky.set_shader_parameter("panorama", preload("res://assets/images/dusk_panorama.png"))
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b4c7eb")
	env.ambient_light_energy = 0.52
	env.fog_enabled = true
	env.fog_light_color = Color("#b0bcda")
	env.fog_density = 0.004
	env.fog_sky_affect = 0.15
	world.environment = env
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32, 0)
	sun.light_color = Color("#ffcfaf")
	sun.light_energy = 1.1
	sun.light_angular_distance = 0.4
	sun.shadow_enabled = true
	parent.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 145, 0)
	fill.light_color = Color("#ffe2d5")
	fill.light_energy = 0.46
	parent.add_child(fill)
	_gate(parent, entrance, title)
	_terrace(parent, radius)


static func _terrace(parent: Node3D, radius: float) -> void:
	var rails := MultiMeshInstance3D.new()
	rails.name = "TerraceRails"
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = BoxMesh.new()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#687992")
	rails.material_override = stone
	var spans := roundi(radius / 1.6)
	pieces.instance_count = 4 * (spans * 2 + 2)
	var index := 0
	for side in 4:
		var turn := Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3.ZERO)
		for y: float in [0.16, 0.7]:
			pieces.set_instance_transform(index, turn * Transform3D(
				Basis.from_scale(Vector3(radius * 2, 0.16, 0.2)), Vector3(0, y, radius)))
			index += 1
		for i in spans:
			var x := radius * (2.0 * i / spans - 1.0)
			pieces.set_instance_transform(index, turn * Transform3D(
				Basis.from_scale(Vector3(0.32, 1.1, 0.32)), Vector3(x, 0.55, radius)))
			pieces.set_instance_transform(index + 1, turn * Transform3D(
				Basis.from_scale(Vector3(0.45, 0.14, 0.45)), Vector3(x, 1.07, radius)))
			index += 2
	rails.multimesh = pieces
	parent.add_child(rails)


static func _gate(parent: Node3D, origin: Vector3, title: String) -> void:
	var gate := Node3D.new()
	gate.name = "MountainGate"
	gate.position = origin
	parent.add_child(gate)
	var wood := Color("#66372b")
	var tiles := Color("#243658")
	var brass := Color("#dbab65")
	for sign_x: int in [-1, 1]:
		var x := sign_x * 3.4
		_beam(gate, Vector3(x, 2.1, 0), Vector3(0.43, 4.2, 0.43), wood)
		_beam(gate, Vector3(x, 0.34, 0), Vector3(0.78, 0.68, 0.78), Color("#707675"))
		for y: float in [0.72, 3.45, 3.98]:
			_beam(gate, Vector3(x, y, 0), Vector3(0.5, 0.09, 0.5), brass)
		_beam(gate, Vector3(x, 3.96, 0), Vector3(1.58, 0.25, 1.04), wood)
		for tier in 3:
			_beam(gate, Vector3(x, 3.56 + tier * 0.15, 0), Vector3(0.7 + tier * 0.28, 0.13, 0.7 + tier * 0.12), wood)
		var lantern := MeshInstance3D.new()
		lantern.mesh = SphereMesh.new()
		lantern.position = Vector3(x * 0.78, 3.34, 0)
		lantern.scale = Vector3(0.45, 0.38, 0.45)
		var silk := StandardMaterial3D.new()
		silk.albedo_color = Color("#d44124")
		silk.emission_enabled = true
		silk.emission = Color("#9c3316")
		lantern.material_override = silk
		gate.add_child(lantern)
		for y: float in [3.0, 3.72]:
			_beam(gate, Vector3(x * 0.78, y, 0), Vector3(0.25, 0.13, 0.25), brass)
		_beam(gate, Vector3(x * 0.78, 2.76, 0), Vector3(0.05, 0.4, 0.05), wood)
		_beam(gate, Vector3(0, 4.8, sign_x * 0.58), Vector3(8.75, 0.19, 1.48), tiles).rotation.x = sign_x * 0.39
		_beam(gate, Vector3(sign_x * 4.6, 4.86, 0), Vector3(1.14, 0.17, 2.51), tiles).rotation.z = sign_x * 0.42
	_beam(gate, Vector3(0, 5.1, 0), Vector3(9.22, 0.24, 0.28), tiles)
	_beam(gate, Vector3(0, 4.47, 1.25), Vector3(8.75, 0.08, 0.09), brass)
	_beam(gate, Vector3(0, 4.03, 0.41), Vector3(8.64, 0.05, 0.05), brass)
	_beam(gate, Vector3(0, 4.26, 0), Vector3(8.64, 0.55, 0.8), wood)
	_beam(gate, Vector3(0, 4.15, 0.45), Vector3(2.8, 0.82, 0.17), brass)
	_beam(gate, Vector3(0, 4.15, 0.55), Vector3(2.7, 0.72, 0.06), Color("#192f2b"))
	var signboard := Label3D.new()
	signboard.font = load(FONT_PATH)
	signboard.text = title
	signboard.font_size = 72
	signboard.pixel_size = 0.006
	signboard.position = Vector3(0, 4.15, 0.6)
	signboard.modulate = Color("#ffe4a3")
	gate.add_child(signboard)


static func _beam(parent: Node3D, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = center
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	part.material_override = material
	parent.add_child(part)
	return part
