class_name PartyFx
extends Node3D
## Splashes of colour or water and what they leave on the ground, for Holi and
## dahi handi. All pooled: a full match allocates nothing.

const BURSTS := 8
const STAINS := 70

var _bursts: Array[CPUParticles3D] = []
var _burst_i := 0
var _stains: MultiMeshInstance3D
var _stain_i := 0


func _ready() -> void:
	name = "PartyFx"
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.34
	q.material = CrashFx.puff_mesh().material
	for i in BURSTS:
		var p := CPUParticles3D.new()
		p.mesh = q
		p.amount = 36
		p.lifetime = 0.8
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.local_coords = false
		p.direction = Vector3.UP
		p.spread = 100.0
		p.gravity = Vector3(0, -6.0, 0)
		p.damping_min = 2.0
		p.damping_max = 5.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 6.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.8
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.6, Color(1, 1, 1, 0.85))
		p.color_ramp = g
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_bursts.append(p)
	var disc := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var rim: Array[Vector3] = []
	for i in 18:
		rim.append(Vector3(cos(i * TAU / 18.0), 0, sin(i * TAU / 18.0)) * rng.randf_range(0.55, 1.0))
	for i in 18:
		for v: Vector3 in [Vector3.ZERO, rim[i], rim[(i + 1) % 18]]:
			st.add_vertex(v)
	disc = st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = disc
	mm.instance_count = STAINS
	for i in STAINS:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color.WHITE)
	_stains = MultiMeshInstance3D.new()
	_stains.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	_stains.material_override = mat
	_stains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stains)


## A burst at `at` (this node's space).
func splash(at: Vector3, col: Color, size := 1.0) -> void:
	var p := _bursts[_burst_i]
	_burst_i = (_burst_i + 1) % BURSTS
	p.position = at
	p.color = col
	p.initial_velocity_max = 6.0 * size
	p.restart()


func stain(at: Vector3, r: float, col: Color) -> void:
	var mm := _stains.multimesh
	var y := at.y + 0.004 * (_stain_i % 7)       # no two in the same plane
	mm.set_instance_transform(_stain_i, Transform3D(Basis(Vector3.UP, _stain_i * 2.4).scaled(Vector3(r, 1, r)), Vector3(at.x, y, at.z)))
	mm.set_instance_color(_stain_i, Color(col.darkened(0.15), 0.62))
	_stain_i = (_stain_i + 1) % STAINS


func wash() -> void:
	for i in STAINS:
		_stains.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


## Something plain to build props from.
static func part(under: Node3D, mesh: Mesh, col: Color, at: Vector3, lit := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	if not lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position = at
	under.add_child(mi)
	return mi


static func cylinder(r: float, h: float, top := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	return c


static func ball(r: float, squash := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * squash
	s.radial_segments = 12
	s.rings = 7
	return s


## Strings of little flags from a to b.
static func bunting(under: Node3D, a: Vector3, b: Vector3, sag := 0.5) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := [Color(0.95, 0.2, 0.5), Color(1.0, 0.8, 0.1), Color(0.2, 0.7, 0.35), Color(0.15, 0.55, 0.9), Color(1.0, 0.5, 0.1)]
	var n := int(a.distance_to(b) / 0.42)
	var along := (b - a).normalized()
	for i in n:
		var u := (i + 0.5) / n
		var p := a.lerp(b, u) - Vector3(0, sag * 4.0 * u * (1.0 - u), 0)
		st.set_color(cols[i % cols.size()])
		for v: Vector3 in [p - along * 0.14, p + along * 0.14, p - Vector3(0, 0.34, 0)]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(mi)


## A loop that plays only while I am in the match (null until the sound is in).
static func music(player: AudioStreamPlayer, on: bool, id: String, vol: float) -> void:
	if not on:
		if player.playing:
			player.stop()
		return
	if player.playing:
		return
	var audio := player.get_node_or_null("/root/Audio")
	if audio == null:
		return
	player.stream = audio.stream(id)
	if player.stream != null:
		player.bus = "Music"
		player.volume_db = vol
		player.play()
