class_name RaceProps
extends RefCounted
## What a race and the train dash put on the ground: gates of marigold, dabbas,
## banana peels, arrows on the road, luggage, poles and vada pav.

const MARIGOLD := [Color(0.98, 0.58, 0.08), Color(0.98, 0.80, 0.16)]
const STEEL := Color(0.78, 0.80, 0.82)
const BAMBOO := Color(0.72, 0.56, 0.32)

static var _meshes := {}


static func _node(m: MeshBuilder, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(WorldMaterials.world())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return mi


## Two bamboo poles, a rope of flowers between them and a banner. Facing -z.
static func gate() -> Node3D:
	var n := Node3D.new()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mi := MeshInstance3D.new()
	n.add_child(mi)
	for back: bool in [false, true]:
		var l := Label3D.new()
		l.font = UiFonts.main()
		l.font_size = 150
		l.outline_size = 0
		l.pixel_size = 0.005
		l.modulate = Color(0.98, 0.93, 0.80)
		l.position = Vector3(0, 5.0, 0.07 if not back else -0.07)
		l.rotation.y = 0.0 if not back else PI
		n.add_child(l)
	return n


static func dress_gate(n: Node3D, half: float, text: String, next: bool) -> void:
	half = snappedf(half, 0.5)
	var key := "gate%.1f%s" % [half, next]
	if not _meshes.has(key):
		_meshes[key] = _gate_mesh(half, Color(0.74, 0.10, 0.17) if next else Color(0.45, 0.22, 0.20))
	var mi: MeshInstance3D = n.get_child(0)
	if mi.mesh != _meshes[key]:
		mi.mesh = _meshes[key]
	for k: int in [1, 2]:
		var l: Label3D = n.get_child(k)
		if l.text != text:
			l.text = text


static func _gate_mesh(half: float, cloth: Color) -> ArrayMesh:
	var m := MeshBuilder.new()
	for s: float in [-1.0, 1.0]:
		m.beam(Vector3(s * half, 0, 0), Vector3(s * half, 5.9, 0), 0.16, BAMBOO)
		for k in 14:                    # flowers wound round the poles
			var a := k * 1.3
			m.box(Vector3(s * half + cos(a) * 0.12, 0.3 + k * 0.4, sin(a) * 0.12), Vector3(0.2, 0.2, 0.2), MARIGOLD[k % 2], Basis(Vector3.UP, a), false, false)
	m.beam(Vector3(-half, 5.85, 0), Vector3(half, 5.85, 0), 0.10, BAMBOO)
	var w := minf(half * 1.3, 4.6)
	m.box(Vector3(0, 5.0, 0), Vector3(w, 1.15, 0.08), cloth, Basis.IDENTITY, false, false)
	m.box(Vector3(0, 5.62, 0), Vector3(w + 0.1, 0.10, 0.10), MARIGOLD[1], Basis.IDENTITY, false, false)
	m.box(Vector3(0, 4.38, 0), Vector3(w + 0.1, 0.10, 0.10), MARIGOLD[0], Basis.IDENTITY, false, false)
	# strings hanging either side of it
	var n := int(half * 2.0 / 0.55)
	for i in n + 1:
		var x := lerpf(-half, half, float(i) / n)
		if absf(x) < w * 0.5 + 0.2:
			continue
		var long := 2 + int(absf(sin(i * 1.7)) * 3.0)
		for k in long:
			m.box(Vector3(x, 5.7 - k * 0.24, 0), Vector3(0.19, 0.19, 0.19), MARIGOLD[(i + k) % 2], Basis(Vector3.UP, i + k * 0.8), false, false)
	return m.build(WorldMaterials.world())


## A steel tiffin with a glow round it.
static func dabba() -> Node3D:
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := MeshBuilder.new()
	for k in 3:
		for q in 3:                     # three boxes make a twelve-sided tin
			m.box(Vector3(0, 0.14 + k * 0.27, 0), Vector3(0.50, 0.24, 0.29), STEEL * (1.0 - 0.06 * k), Basis(Vector3.UP, q * PI / 3.0), false, false)
	m.box(Vector3(0, 0.42, 0), Vector3(0.58, 0.88, 0.05), Color(0.95, 0.50, 0.16), Basis.IDENTITY, false, false)
	m.beam(Vector3(-0.2, 0.90, 0), Vector3(0.2, 0.90, 0), 0.07, Color(0.95, 0.50, 0.16))
	var mi := _node(m)
	mi.scale = Vector3.ONE * 1.25
	root.add_child(mi)
	var ring := GroundMatch.flat_disc(0.85, Color(1.0, 0.82, 0.3, 0.65), 0.72)
	ring.visible = true
	ring.position.y = -0.42
	root.add_child(ring)
	return root


static func peel() -> Node3D:
	var m := MeshBuilder.new()
	var y := Color(0.98, 0.84, 0.20)
	for k in 4:
		var d := Vector3(cos(k * TAU / 4.0 + 0.4), 0, sin(k * TAU / 4.0 + 0.4))
		m.beam(Vector3(0, 0.30, 0), d * 0.30 + Vector3(0, 0.16, 0), 0.15, y)
		m.beam(d * 0.30 + Vector3(0, 0.16, 0), d * 0.62 + Vector3(0, 0.03, 0), 0.13, y.darkened(0.08))
	m.box(Vector3(0, 0.36, 0), Vector3(0.09, 0.14, 0.09), Color(0.45, 0.32, 0.12), Basis.IDENTITY, false, false)
	return _node(m)


## `n` arrow heads for the road, drawn at once.
static func arrows(n: int) -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(0, 0, -1.0)
		var wing := Vector3(side * 1.25, 0, 0.35)
		var in_wing := Vector3(side * 1.25, 0, 1.0)
		var in_tip := Vector3(0, 0, -0.35)
		for v: Vector3 in [tip, wing, in_wing, tip, in_wing, in_tip]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = st.commit()
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3(-5000, -10, -9000), Vector3(12000, 40, 20000))
	return mi


## Luggage somebody left on the platform: jump it. 0 a trunk, 1 sacks, 2 bags.
static func luggage(kind: int) -> MeshInstance3D:
	var m := MeshBuilder.new()
	match kind:
		0:
			m.box(Vector3(0, 0.24, 0), Vector3(1.25, 0.46, 0.55), Color(0.20, 0.38, 0.52), Basis.IDENTITY, false, false)
			for x: float in [-0.45, 0.45]:
				m.box(Vector3(x, 0.24, 0), Vector3(0.07, 0.49, 0.58), STEEL * 0.8, Basis.IDENTITY, false, false)
			m.box(Vector3(0, 0.36, -0.29), Vector3(0.14, 0.10, 0.04), Color(0.90, 0.72, 0.25), Basis.IDENTITY, false, false)
		1:
			for k in 3:
				m.box(Vector3((k - 1) * 0.46, 0.22, 0.04 * (k % 2)), Vector3(0.44, 0.44, 0.62), Color(0.74, 0.62, 0.42) * (1.0 - 0.07 * k), Basis(Vector3.UP, 0.12 * (k - 1)), false, false)
				m.box(Vector3((k - 1) * 0.46, 0.47, 0.04 * (k % 2)), Vector3(0.14, 0.10, 0.14), Color(0.60, 0.48, 0.30), Basis.IDENTITY, false, false)
		_:
			for k in 3:                 # the checked plastic bags everybody has
				var c: Color = [Color(0.75, 0.20, 0.22), Color(0.22, 0.36, 0.70), Color(0.30, 0.52, 0.34)][k]
				m.box(Vector3((k - 1) * 0.44, 0.20, 0), Vector3(0.42, 0.40, 0.40), c, Basis(Vector3.UP, 0.1 * k), false, false)
				m.box(Vector3((k - 1) * 0.44, 0.24, 0), Vector3(0.43, 0.05, 0.41), GameHud.CREAM, Basis(Vector3.UP, 0.1 * k), false, false)
	return _node(m)


## A signal post that stands too close to the line. Origin at the rail.
static func pole() -> MeshInstance3D:
	var m := MeshBuilder.new()
	for k in 9:
		m.box(Vector3(0, 0.25 + k * 0.5, 0), Vector3(0.16, 0.5, 0.16), Color(0.86, 0.18, 0.14) if k % 2 == 0 else GameHud.CREAM, Basis.IDENTITY, false, false)
	m.box(Vector3(0, 4.3, 0), Vector3(0.45, 0.9, 0.22), Color(0.08, 0.08, 0.09), Basis.IDENTITY, false, false)
	m.box(Vector3(0, 4.5, 0.12), Vector3(0.2, 0.2, 0.04), Color(0.95, 0.2, 0.15), Basis.IDENTITY, false, false)
	return _node(m)


## Vada pav in a paper, big enough to see coming.
static func vada_pav() -> MeshInstance3D:
	var m := MeshBuilder.new()
	var bun := Color(0.86, 0.58, 0.28)
	m.box(Vector3(0, 0.05, 0), Vector3(0.34, 0.10, 0.34), bun, Basis.IDENTITY, false, false)
	for q in 3:
		m.box(Vector3(0, 0.15, 0), Vector3(0.36, 0.11, 0.21), Color(0.92, 0.66, 0.16), Basis(Vector3.UP, q * PI / 3.0), false, false)
	m.box(Vector3(0, 0.20, 0), Vector3(0.38, 0.03, 0.30), Color(0.25, 0.55, 0.22), Basis.IDENTITY, false, false)
	m.box(Vector3(0, 0.27, 0), Vector3(0.34, 0.12, 0.34), bun.lightened(0.05), Basis.IDENTITY, false, false)
	return _node(m)


static func load_on_head(kind: int) -> MeshInstance3D:
	var mi := luggage(kind)
	mi.scale = Vector3.ONE * 0.75
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	return mi


## Somebody's cutting chai, set down on the platform.
static func cup() -> Node3D:
	var m := MeshBuilder.new()
	for q in 3:
		m.box(Vector3(0, 0.16, 0), Vector3(0.24, 0.32, 0.14), Color(0.72, 0.42, 0.18), Basis(Vector3.UP, q * PI / 3.0), false, false)
		m.box(Vector3(0, 0.34, 0), Vector3(0.27, 0.05, 0.157), Color(0.95, 0.90, 0.80), Basis(Vector3.UP, q * PI / 3.0), false, false)
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_node(m))
	var ring := GroundMatch.flat_disc(0.55, Color(1.0, 0.82, 0.3, 0.7), 0.7)
	ring.visible = true
	ring.position.y = 0.04
	root.add_child(ring)
	return root


## A vada pav held out on a bamboo stick, `h` m up.
static func treat(h: float) -> Node3D:
	var m := MeshBuilder.new()
	m.beam(Vector3.ZERO, Vector3(0, h, 0), 0.08, BAMBOO)
	m.box(Vector3(0, h, 0), Vector3(0.5, 0.04, 0.5), Color(0.93, 0.90, 0.80), Basis.IDENTITY, false, false)
	var n := _node(m)
	var v := vada_pav()
	v.scale = Vector3.ONE * 1.15
	v.position.y = h + 0.04
	n.add_child(v)
	return n
