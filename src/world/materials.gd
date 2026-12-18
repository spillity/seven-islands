class_name WorldMaterials
extends RefCounted
## Shared city materials. One atlas shader for the whole city keeps state
## changes low: texture comes from art/city_atlas.png, tint from vertex colour.
## `cutout()` is the same look with alpha-tested leaves and railings.

static var _world: ShaderMaterial
static var _cutout: ShaderMaterial
static var _glow: StandardMaterial3D
static var _actor: ShaderMaterial


static func atlas() -> Texture2D:
	return load("res://art/city_atlas.png")


static func _make(shader_path: String, name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	m.set_shader_parameter("atlas", atlas())
	m.set_shader_parameter("grid", float(AtlasTiles.GRID))
	m.resource_name = name
	return m


static func world() -> ShaderMaterial:
	if _world == null:
		_world = _make("res://src/art/city.gdshader", "city_atlas")
	return _world


static func cutout() -> ShaderMaterial:
	if _cutout == null:
		_cutout = _make("res://src/art/city_cutout.gdshader", "city_cutout")
	return _cutout


static func actor() -> ShaderMaterial:
	if _actor == null:
		_actor = _make("res://src/art/city.gdshader", "actor_atlas")
	return _actor


static func glow() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.resource_name = "glow_vc"
	return _glow
