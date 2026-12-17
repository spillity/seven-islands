class_name WorldMaterials
extends RefCounted
## Shared greybox materials. One material for the whole city keeps state
## changes low; everything else is vertex colour.

static var _world: StandardMaterial3D
static var _glow: StandardMaterial3D
static var _actor: StandardMaterial3D


static func world() -> StandardMaterial3D:
	if _world == null:
		_world = StandardMaterial3D.new()
		_world.vertex_color_use_as_albedo = true
		_world.vertex_color_is_srgb = true
		_world.roughness = 0.92
		_world.metallic_specular = 0.2
		_world.resource_name = "world_vc"
	return _world


static func actor() -> StandardMaterial3D:
	if _actor == null:
		_actor = StandardMaterial3D.new()
		_actor.vertex_color_use_as_albedo = true
		_actor.vertex_color_is_srgb = true
		_actor.roughness = 0.8
		_actor.resource_name = "actor_vc"
	return _actor


static func glow() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.resource_name = "glow_vc"
	return _glow
