class_name PaintedMesh
extends RefCounted
## Loads the painted models made by tools/art/reel (.pmesh.gz): arrays as
## base64 in gzipped JSON, one surface per material name. Materials come from
## `material()`: all of them share src/art/painted.gdshader, so a surface name
## only picks a texture and a few numbers.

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
	"skin": ["", {"dab_scale": 5.0, "dab": 0.10, "wrap": 0.42, "warm_edge": 0.35}],
	"hair": ["", {"dab_scale": 9.0, "dab": 0.55, "wrap": 0.2, "sheen": 0.05, "sheen_pow": 14.0}],
	"eye": ["", {"dab": 0.0, "sheen": 0.6, "sheen_pow": 60.0}],
	"leather": ["", {"dab_scale": 4.0, "dab": 0.3, "sheen": 0.12, "sheen_pow": 14.0}],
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
		m.shader = load("res://src/art/painted.gdshader")
		m.set_shader_parameter("strokes", load(DIR + "strokes.png"))
		if d[0] != "":
			m.set_shader_parameter("tex", load(DIR + d[0] + ".png"))
			m.set_shader_parameter("use_tex", 1.0)
		for k in d[1]:
			m.set_shader_parameter(k, d[1][k])
		_mats[name] = m
	return _mats[name]


static func read(path: String) -> Dictionary:
	if not _files.has(path):
		var raw := FileAccess.get_file_as_bytes(path)
		assert(not raw.is_empty(), "missing painted mesh " + path)
		_files[path] = JSON.parse_string(raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	return _files[path]


## Builds the mesh with automatic LODs. Skinned files carry bones/weights for
## Humanoid's skeleton. `textures` overrides the texture of a surface by name.
static func build(path: String, textures := {}) -> ArrayMesh:
	var d := read(path)
	var im := ImporterMesh.new()
	for s: Dictionary in d.surfaces:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v3(s.v)
		a[Mesh.ARRAY_NORMAL] = _v3(s.n)
		a[Mesh.ARRAY_TEX_UV] = _v2(s.uv)
		var cb := Marshalls.base64_to_raw(s.c)
		var cols := PackedColorArray()
		cols.resize(cb.size() / 4)
		for i in cols.size():
			cols[i] = Color8(cb[i * 4], cb[i * 4 + 1], cb[i * 4 + 2], cb[i * 4 + 3])
		a[Mesh.ARRAY_COLOR] = cols
		a[Mesh.ARRAY_INDEX] = Marshalls.base64_to_raw(s.i).to_int32_array()
		if s.has("b"):
			a[Mesh.ARRAY_BONES] = Marshalls.base64_to_raw(s.b).to_int32_array()
			a[Mesh.ARRAY_WEIGHTS] = Marshalls.base64_to_raw(s.w).to_float32_array()
		var mat := material(s.mat)
		if textures.has(s.mat):
			mat = mat.duplicate()
			mat.set_shader_parameter("tex", textures[s.mat])
			mat.set_shader_parameter("use_tex", 1.0)
			mat.set_shader_parameter("tex_gain", 1.0)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mat, s.mat)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


static func _v3(s: String) -> PackedVector3Array:
	var f := Marshalls.base64_to_raw(s).to_float32_array()
	var out := PackedVector3Array()
	out.resize(f.size() / 3)
	for i in out.size():
		out[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return out


static func _v2(s: String) -> PackedVector2Array:
	var f := Marshalls.base64_to_raw(s).to_float32_array()
	var out := PackedVector2Array()
	out.resize(f.size() / 2)
	for i in out.size():
		out[i] = Vector2(f[i * 2], f[i * 2 + 1])
	return out
