class_name WorldMaterials
extends RefCounted
## Shared city materials. One atlas shader for the whole city keeps state
## changes low: texture comes from art/city_atlas.png, tint from vertex colour.
## `cutout()` is the same look with alpha-tested leaves and railings.

static var _world: ShaderMaterial
static var _cutout: ShaderMaterial
static var _glow: StandardMaterial3D
static var _actor: ShaderMaterial
static var _signs: ShaderMaterial
static var _people: ShaderMaterial
static var _shops: ShaderMaterial


static func atlas() -> Texture2D:
	return load("res://art/city_atlas.png")


static func _make(shader_path: String, name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	m.set_shader_parameter("atlas", atlas())
	m.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))
	m.set_shader_parameter("grid", float(AtlasTiles.GRID))
	m.resource_name = name
	return m


static func world() -> ShaderMaterial:
	if _world == null:
		_world = _make("res://src/art/city.gdshader", "city_atlas")
		_world.set_shader_parameter("grime", 0.65)
		_world.set_shader_parameter("weather", load("res://art/lane/weather.png"))
	return _world


static func cutout() -> ShaderMaterial:
	if _cutout == null:
		_cutout = _make("res://src/art/city_cutout.gdshader", "city_cutout")
	return _cutout


## Shop signs: art/sign_atlas.png (see SignTiles), smooth-filtered.
static func signs() -> ShaderMaterial:
	if _signs == null:
		_signs = ShaderMaterial.new()
		_signs.shader = load("res://src/art/sign.gdshader")
		_signs.set_shader_parameter("atlas", load("res://art/sign_atlas.png"))
		_signs.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))
		_signs.set_shader_parameter("dab", 0.14)
		_signs.set_shader_parameter("grid", float(SignTiles.GRID))
		_signs.set_shader_parameter("texel_per_tile", 64.0)
		_signs.set_shader_parameter("max_lod", 3.0)
		_signs.resource_name = "shop_signs"
	return _signs


## Open shop fronts by trade: art/shop_atlas.png (see ShopTiles).
static func shops() -> ShaderMaterial:
	if _shops == null:
		_shops = ShaderMaterial.new()
		_shops.shader = load("res://src/art/shop.gdshader")
		_shops.set_shader_parameter("atlas", load("res://art/shop_atlas.png"))
		_shops.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))
		_shops.set_shader_parameter("grid", float(ShopTiles.GRID))
		_shops.set_shader_parameter("texel_per_tile", 128.0)
		_shops.set_shader_parameter("max_lod", 3.0)
		_shops.resource_name = "shop_fronts"
	return _shops


static func actor() -> ShaderMaterial:
	if _actor == null:
		_actor = _make("res://src/art/city.gdshader", "actor_atlas")
	return _actor


## The painted people (PeopleLooks). See src/art/people.gdshader.
static func people() -> ShaderMaterial:
	if _people == null:
		_people = ShaderMaterial.new()
		_people.shader = load("res://src/art/people.gdshader")
		_people.resource_name = "people"
		paint(_people)
	return _people


## The weaves and brush strokes every people shader needs.
static func paint(m: ShaderMaterial) -> void:
	m.set_shader_parameter("cloth_tex", load("res://art/lane/cloth.png"))
	m.set_shader_parameter("denim_tex", load("res://art/lane/denim.png"))
	m.set_shader_parameter("plaid_tex", load("res://art/lane/plaid.png"))
	m.set_shader_parameter("strokes", load("res://art/lane/strokes.png"))


static func glow() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.resource_name = "glow_vc"
	return _glow
