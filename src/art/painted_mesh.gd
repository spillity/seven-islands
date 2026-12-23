class_name PaintedMesh
extends RefCounted
## Loads the painted models made by tools/art/reel and baked by bake_lane.gd,
## one surface per material name. Materials come from `material()`: all of them
## share src/art/painted.gdshader, so a surface name only picks a texture and a
## few numbers.

const DIR := "res://art/lane/"

## name -> [texture ("" = vertex colour only), shader parameters]
const MATS := {
	"paint": ["", {"dab_scale": 0.55}],
	"metal": ["", {"dab_scale": 1.6, "sheen": 0.3, "sheen_pow": 18.0, "dab": 0.22}],
	"iron": ["", {"dab_scale": 2.4, "sheen": 0.18, "sheen_pow": 26.0, "dab": 0.35}],
	"oil": ["", {"dab_scale": 5.0, "sheen": 0.8, "sheen_pow": 40.0, "dab": 0.9, "glow": 0.25}],
	"food": ["", {"dab_scale": 4.0, "dab": 0.16, "glow": 0.05}],
	"paper": ["", {"dab_scale": 3.0, "dab": 0.4}],
	"glassy": ["", {"dab_scale": 5.0, "sheen": 0.5, "sheen_pow": 30.0}],
	"leaf": ["", {"dab_scale": 1.0, "dab": 0.25, "wrap": 0.6}],
	"facade": ["facade", {"tex_scale": Vector2(1.0 / 27.0, 1.0 / 16.4), "dab": 0.12}],
	"windows": ["windows", {"dab": 0.0}],
	"boards": ["boards", {"dab": 0.0}],
	"tarp": ["tarp", {"dab": 0.12, "wrap": 0.5, "sheen": 0.12, "sheen_pow": 10.0}],
	"steel": ["steel", {"dab": 0.1, "sheen": 0.25, "sheen_pow": 12.0}],
	"wood": ["wood", {"dab": 0.1}],
	"tar": ["tar", {"dab": 0.0}],
	"paving": ["paving", {"dab": 0.0}],
	"kerb": ["kerb", {"dab": 0.1}],
	"roofsheet": ["roofsheet", {"dab": 0.1}],
	"cloth": ["cloth", {"tex_gain": 2.0, "dab": 0.0, "wrap": 0.35}],
	"denim": ["denim", {"tex_gain": 2.0, "dab": 0.0, "wrap": 0.35}],
	"plaid": ["plaid", {"tex_gain": 2.0, "dab": 0.0, "wrap": 0.35}],
	"skin": ["", {"dab_scale": 5.0, "dab": 0.10, "wrap": 0.42, "warm_edge": 0.22}],
	"hair": ["", {"dab_scale": 9.0, "dab": 0.55, "wrap": 0.2, "sheen": 0.05, "sheen_pow": 14.0}],
	"brow": ["", {"dab_scale": 9.0, "dab": 0.3}],
	"strap": ["", {"dab_scale": 4.0, "dab": 0.25}],
	"eye": ["", {"dab": 0.0, "sheen": 0.6, "sheen_pow": 60.0}],
	"leather": ["", {"dab_scale": 4.0, "dab": 0.3, "sheen": 0.12, "sheen_pow": 14.0}],
	"cabin": ["", {"dab": 0.0, "tint": Color(0.17, 0.125, 0.115)}],
	"glow_tube": ["", {"glow": 1.6, "dab": 0.0}],
	"glow_fire": ["", {"glow": 1.4, "dab": 0.0}],
}

static var _mats := {}
static var _files := {}


static func material(name: String) -> ShaderMaterial:
	if not _mats.has(name):
		var d: Array = MATS.get(name, MATS["paint"])
		var m := ShaderMaterial.new()
		m.resource_name = "painted_" + name
		m.shader = load("res://src/art/painted_leaf.gdshader" if name == "leaf" else "res://src/art/painted.gdshader")
		m.set_shader_parameter("strokes", load(DIR + "strokes.png"))
		if d[0] != "":
			m.set_shader_parameter("tex", load(DIR + d[0] + ".png"))
			m.set_shader_parameter("use_tex", 1.0)
		for k in d[1]:
			m.set_shader_parameter(k, d[1][k])
		_mats[name] = m
	return _mats[name]


## The baked mesh with its painted materials; `path` is under DIR, no extension.
static func build(path: String) -> ArrayMesh:
	if not _files.has(path):
		var m: ArrayMesh = load(DIR + path + ".res")
		assert(m != null, "missing painted mesh " + path)
		for i in m.get_surface_count():
			m.surface_set_material(i, material(m.surface_get_name(i)))
		_files[path] = m
	return _files[path]


## A shadowless mesh instance for `path`.
static func instance(path: String, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = build(path)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A mesh instance for `path` whose shadow comes from the one-surface
## <path>_shadow.res. `setup` runs on both.
static func place(parent: Node3D, path: String, node_name: String, setup := Callable()) -> MeshInstance3D:
	var mi := instance(path, node_name)
	parent.add_child(mi)
	if ResourceLoader.exists(DIR + path + "_shadow.res"):
		var sh := MeshInstance3D.new()
		sh.name = node_name + "Shadow"
		sh.mesh = load(DIR + path + "_shadow.res")
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parent.add_child(sh)
		if setup.is_valid():
			setup.call(sh)
	if setup.is_valid():
		setup.call(mi)
	return mi
