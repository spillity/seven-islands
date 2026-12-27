class_name ShaderWarmup
extends Node3D
## Draws one speck with every shader the city uses while the game is starting,
## then goes away. A shader is only made ready the first time something is
## drawn with it, and that stops the picture for a moment: without this it
## happens in the middle of play, on the first street that has, say, a shop
## front or a landmark in view.

const LAMP_LAYER := 1 << 18
const DIRS := ["res://src/art/", "res://src/actors/"]
## Things a lamp can fall on: muzzle flashes, cutscene lamps. A lit shader is
## made ready separately.
const LIT := ["city", "city_cutout", "sign", "shop", "people", "crowd", "vehicle", "painted"]

## What is drawn many at a time (MultiMesh), which again counts separately.
const MANY := ["crowd", "street_people", "people", "landmark_glow", "contact"]
## Plain materials made along the way: markers, the lane's haze, props, guns,
## flags and confetti. One entry for every mix of settings.
const PLAIN := [
	{},
	{"transparency": 1},
	{"transparency": 1, "cull_mode": 2},
	{"transparency": 1, "shading_mode": 0},
	{"transparency": 1, "shading_mode": 0, "cull_mode": 2},
	{"transparency": 1, "shading_mode": 0, "billboard_mode": 1},
	{"transparency": 1, "shading_mode": 0, "billboard_mode": 1, "blend_mode": 1},
	{"transparency": 1, "shading_mode": 0, "billboard_mode": 2, "disable_receive_shadows": true},
	{"transparency": 1, "shading_mode": 0, "billboard_mode": 3, "vertex_color_use_as_albedo": true},
	{"transparency": 1, "shading_mode": 0, "blend_mode": 1, "cull_mode": 2, "vertex_color_use_as_albedo": true},
	{"shading_mode": 0},
	{"shading_mode": 0, "vertex_color_use_as_albedo": true},
	{"shading_mode": 0, "vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true},
	{"shading_mode": 0, "vertex_color_use_as_albedo": true, "cull_mode": 2},
	{"vertex_color_use_as_albedo": true},
	{"vertex_color_use_as_albedo": true, "cull_mode": 2},
	{"cull_mode": 2},
	{"emission_enabled": true},
	{"emission_enabled": true, "cull_mode": 2},
]
## Writing in the world (bus boards, station names, mission tags) makes its own
## material for every mix of these.
const LABELS := [
	{},
	{"double_sided": false},
	{"double_sided": false, "shaded": true},
	{"billboard": 1, "no_depth_test": true},
]

## What was made ready stays ready only while something uses it, so the
## materials are held on to for good.
static var _keep: Array[Material] = []

var _frames := 0
var _labels: Array[Label3D] = []
var _lamp: OmniLight3D
var _t0 := 0
var _kinds := 0


## Hangs a warm-up in front of `cam`. Nothing to do without a screen.
static func start(cam: Camera3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := ShaderWarmup.new()
	w.name = "ShaderWarmup"
	cam.add_child(w)
	w.position = Vector3(0, 0, -1.0)


static func shaders() -> PackedStringArray:
	var out := PackedStringArray()
	for d: String in DIRS:
		for f in ResourceLoader.list_directory(d):
			if f.ends_with(".gdshader"):
				out.append(d + f)
	return out


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_keep.clear()
	var speck := _speck()
	for path in shaders():
		var sh := load(path) as Shader
		if sh == null or sh.get_mode() != Shader.MODE_SPATIAL:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var kind := path.get_file().get_basename()
		var g := _show(mat, speck)
		if kind in LIT:
			g.layers = 1 | LAMP_LAYER
		if kind in MANY:
			var many := MultiMeshInstance3D.new()
			many.multimesh = _one_of(speck, true, true)
			_hang(many, mat)
			if kind in LIT:
				many.layers = 1 | LAMP_LAYER
	for props: Dictionary in PLAIN:
		var m := StandardMaterial3D.new()
		for k: String in props:
			m.set(k, props[k])
		var g := _show(m, speck)
		g.layers = 1 | LAMP_LAYER
	for props: Dictionary in LABELS:
		var l := Label3D.new()
		l.text = "A"
		l.pixel_size = 0.000001
		for k: String in props:
			l.set(k, props[k])
		_hang(l, null)
		l.layers = 1 | LAMP_LAYER
		_labels.append(l)
	# the painted lane is only built when Adi gets near it: a hidden one is
	# here for these few frames, to be copied like the rest
	var lane := ReelLane.new()
	lane.in_map = true
	lane.visible = false
	lane.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(lane)
	_show_what_is_there()
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 0.5
	_lamp.light_energy = 0.01
	_lamp.visible = false
	_lamp.light_cull_mask = LAMP_LAYER
	add_child(_lamp)


## The real things too, one of each kind, shrunk to a speck: the graphics card
## also wants to get ready for how a mesh is laid out and what textures it has.
func _show_what_is_there() -> void:
	var seen := {}
	var found := get_tree().root.find_children("*", "GeometryInstance3D", true, false)
	for n: GeometryInstance3D in found:
		if n.get_parent() == self:
			continue
		var many := n is MultiMeshInstance3D
		var mesh: Mesh = null
		if many and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		elif n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		# people's bodies are bent before they are drawn, which counts as another layout
		var bones: Skeleton3D = null
		if n is MeshInstance3D and (n as MeshInstance3D).skin != null:
			bones = n.get_node_or_null((n as MeshInstance3D).skeleton) as Skeleton3D
		var fresh := false
		for i in mesh.get_surface_count():
			var m := n.material_override
			if m == null and not many:
				m = (n as MeshInstance3D).get_active_material(i)
			if m == null:
				m = mesh.surface_get_material(i)
			if m == null:
				continue
			var kind: Variant = (m as ShaderMaterial).shader if m is ShaderMaterial else m
			var format := (mesh as ArrayMesh).surface_get_format(i) if mesh is ArrayMesh else 0
			var key := [kind, format, many, bones != null]
			if not seen.has(key):
				seen[key] = true
				fresh = true
		if not fresh:
			continue
		var twin: GeometryInstance3D
		if many:
			twin = MultiMeshInstance3D.new()
			# its own list may still be empty this early
			var mm := (n as MultiMeshInstance3D).multimesh
			(twin as MultiMeshInstance3D).multimesh = _one_of(mesh, mm.use_colors, mm.use_custom_data)
		else:
			twin = MeshInstance3D.new()
			(twin as MeshInstance3D).mesh = mesh
			for i in mesh.get_surface_count():
				(twin as MeshInstance3D).set_surface_override_material(i, (n as MeshInstance3D).get_surface_override_material(i))
		_hang(twin, n.material_override)
		twin.layers = 1 | LAMP_LAYER
		if bones != null:
			(twin as MeshInstance3D).skin = (n as MeshInstance3D).skin
			(twin as MeshInstance3D).skeleton = twin.get_path_to(bones)
		twin.scale = Vector3.ONE * 0.00001
		twin.custom_aabb = AABB(Vector3.ONE * -50000.0, Vector3.ONE * 100000.0)
	_kinds = seen.size()


static func _one_of(mesh: Mesh, colours: bool, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	return mm


func _show(mat: Material, mesh: Mesh) -> GeometryInstance3D:
	_keep.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	_hang(mi, mat)
	return mi


func _hang(g: GeometryInstance3D, mat: Material) -> void:
	g.material_override = mat
	g.custom_aabb = AABB(Vector3.ONE * -0.5, Vector3.ONE)
	g.layers = 1
	add_child(g)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_lamp.visible = true
	elif _frames == 6:
		if OS.get_cmdline_user_args().has("--fps-log") or OS.get_cmdline_user_args().has("--perf-bot"):
			print("SHADERS ready in %d ms, %d kinds of surface" % [Time.get_ticks_msec() - _t0, _kinds])
		for c in get_children():
			if not c is Label3D:
				c.queue_free()
		for l in _labels:                    # they keep their own materials alive
			l.visible = false
		set_process(false)


## One triangle, a twentieth of a millimetre across.
static func _speck() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in [Vector3.ZERO, Vector3(0, 1, 0), Vector3(1, 0, 0)]:
		st.set_normal(Vector3.BACK)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(p.x, p.y))
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(p * 0.00005)
	return st.commit()
