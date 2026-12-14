extends SubViewportContainer

const MODELS := {
	"male": "res://assets/models/characters/fang_chen.glb",
	"female": "res://assets/models/characters/blossom.glb",
}
const STYLE := preload("res://scripts/fang_chen_visual_style.gd")

var pivot := Node3D.new()
var _body_type: String


func _init(body_type: String) -> void:
	_body_type = body_type


static func face(body_type: String) -> AtlasTexture:
	var portrait := AtlasTexture.new()
	if body_type == "female":
		portrait.atlas = load("res://assets/images/cloud_sea.png")
		portrait.region = Rect2(1016, 0, 592, 740)
	else:
		portrait.atlas = load("res://assets/images/xuanbo_dusk.png")
		portrait.region = Rect2(536, 0, 592, 740)
	return portrait


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.name = "CharacterPreviewViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.38, 5.1)
	camera.fov = 28.0
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("#c9dfef")
	camera.environment.ambient_light_energy = 0.55
	viewport.add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0))
	_light(viewport, Vector3(-32, -35, 0), Color("#fff1de"), 1.05)
	_light(viewport, Vector3(-21, 142, 0), Color("#ffdfac"), 1.9)
	_add_contact_shadow(viewport)

	pivot.name = "Character"
	pivot.rotation_degrees.y = 173
	viewport.add_child(pivot)
	var model := (load(MODELS[_body_type]) as PackedScene).instantiate() as Node3D
	pivot.add_child(model)
	var style := STYLE.apply_to_model(model)
	if not style["ok"]:
		push_error(style["error"])
		return
	var animation := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.get_animation(&"Idle").loop_mode = Animation.LOOP_LINEAR
	animation.play(&"Idle")


func _light(viewport: SubViewport, angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	viewport.add_child(light)


func _add_contact_shadow(viewport: SubViewport) -> void:
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color("#091511ed"), Color("#09151100")])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	var shadow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.36, 1.15)
	shadow.mesh = plane
	shadow.material_override = material
	viewport.add_child(shadow)


func switch_view(enabled: bool, button: Button, backdrop: TextureRect, illustration: String) -> void:
	backdrop.texture = load("res://assets/images/dusk_panorama.png" if enabled else illustration)
	button.text = "返回立绘" if enabled else "查看模型"
	visible = enabled
