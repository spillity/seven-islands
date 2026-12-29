class_name GroundSet
extends Node3D
## What stands and is painted on the two grounds, in the match's own metres.
## Cricket: stumps, creases, a rope. Football: lines, goals with nets, boards.

const CHALK := Color(0.95, 0.94, 0.88)
const WOOD := Color(0.78, 0.60, 0.36)

var _near: Node3D                      ## the bowler's stumps
var _far: Node3D
var stands: StadiumStand
var _crowd: ShaderMaterial
static var _skin: Texture2D


func setup(what: String) -> void:
	name = "Set"
	if what == "cricket":
		_cricket()
	else:
		_football()


func _put(m: MeshBuilder, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(paint())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## `faced`: for faces built both ways (MeshBuilder.face with `both`), which otherwise
## fight each other for the same spot and come out striped.
static func paint(faced := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_BACK if faced else BaseMaterial3D.CULL_DISABLED
	return mat


## A painted line on the ground from `a` to `b`.
static func line(m: MeshBuilder, a: Vector3, b: Vector3, w := 0.07, col := CHALK) -> void:
	var side := (b - a).normalized().cross(Vector3.UP) * w * 0.5
	var up := Vector3(0, 0.012, 0)
	m.face(a - side + up, b - side + up, b + side + up, a + side + up, col)


static func ring(m: MeshBuilder, c: Vector3, r: float, from := 0.0, to := TAU, w := 0.07, col := CHALK, parts := 48) -> void:
	for i in parts:
		var a := lerpf(from, to, float(i) / parts)
		var b := lerpf(from, to, float(i + 1) / parts)
		line(m, c + Vector3(cos(a), 0, sin(a)) * r, c + Vector3(cos(b), 0, sin(b)) * r, w, col)


func _cricket() -> void:
	var m := MeshBuilder.new()
	# the stadium has a strip of its own, 4 cm proud of the turf
	for s: float in [-1.0, 1.0]:
		line(m, Vector3(-1.3, 0, s * 8.0), Vector3(1.3, 0, s * 8.0))
		line(m, Vector3(-1.8, 0, s * 6.9), Vector3(1.8, 0, s * 6.9))
		for x: float in [-1.3, 1.3]:
			line(m, Vector3(x, 0, s * 9.2), Vector3(x, 0, s * 6.9))
	_put(m, false).position.y = 0.036
	# the rope: orange and white, thick enough to see from the crease
	var rope := MeshBuilder.new()
	var n := 120
	var far := CricketMatch.ROPE
	for i in n:
		var a := i * TAU / n
		var b := (i + 1) * TAU / n
		rope.beam(Vector3(cos(a) * far.x, 0.08, sin(a) * far.y), Vector3(cos(b) * far.x, 0.08, sin(b) * far.y), 0.13,
			Color(0.95, 0.50, 0.16) if i % 2 == 0 else CHALK)
	_put(rope)
	stands = StadiumStand.new()
	stands.rotation.y = PI              # the match looks the other way down the pitch
	add_child(stands)
	_near = _stumps(8.0)
	_far = _stumps(-8.0)


func _stumps(z: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, 0, z)
	add_child(root)
	for k in 3:
		var s := MeshInstance3D.new()
		var m := MeshBuilder.new()
		m.box(Vector3(0, 0.37, 0), Vector3(0.042, 0.74, 0.042), WOOD)
		m.box(Vector3(0, 0.52, 0), Vector3(0.046, 0.09, 0.046), Color(0.80, 0.16, 0.12))
		s.mesh = m.build(paint())
		s.position.x = (k - 1) * 0.115
		root.add_child(s)
	var bails := MeshInstance3D.new()
	var b := MeshBuilder.new()
	b.box(Vector3(0, 0.755, 0), Vector3(0.27, 0.025, 0.025), WOOD.lightened(0.2))
	bails.mesh = b.build(paint())
	root.add_child(bails)
	return root


## Flattened while somebody is bowled or run out.
func stumps_down(down: bool, bowlers: bool) -> void:
	for root: Node3D in [_near, _far]:
		var hit := down and (root == _near) == bowlers
		if root.get_meta("down", false) == hit:
			continue
		root.set_meta("down", hit)
		for k in 3:
			(root.get_child(k) as Node3D).rotation = Vector3([-0.95, -1.25, -0.6][k] * (1.0 if root == _far else -1.0), 0, [0.35, 0.0, -0.4][k]) if hit else Vector3.ZERO
		root.get_child(3).visible = not hit


func _football() -> void:
	var h := FootballMatch.HALF
	var m := MeshBuilder.new()
	for s: float in [-1.0, 1.0]:
		line(m, Vector3(-h.x, 0, s * h.y), Vector3(h.x, 0, s * h.y), 0.1)
		line(m, Vector3(s * h.x, 0, -h.y), Vector3(s * h.x, 0, h.y), 0.1)
		line(m, Vector3(-5.0, 0, s * (h.y - 5.0)), Vector3(5.0, 0, s * (h.y - 5.0)), 0.1)
		for x: float in [-5.0, 5.0]:
			line(m, Vector3(x, 0, s * h.y), Vector3(x, 0, s * (h.y - 5.0)), 0.1)
	line(m, Vector3(-h.x, 0, 0), Vector3(h.x, 0, 0), 0.1)
	ring(m, Vector3.ZERO, 3.5, 0.0, TAU, 0.1)
	# grass worn to earth in front of the goals and in the middle
	for c: Vector3 in [Vector3(0, 0, -22.6), Vector3(0, 0, 22.6), Vector3.ZERO]:
		for i in 18:
			var a := i * TAU / 18.0
			var b := (i + 1) * TAU / 18.0
			var ra := 2.0 + 0.35 * sin(i * 2.3)
			var rb := 2.0 + 0.35 * sin(((i + 1) % 18) * 2.3)
			m.face(c + Vector3(0, 0.006, 0), c + Vector3(cos(a) * ra * 1.4, 0.006, sin(a) * ra * 0.7), c + Vector3(cos(b) * rb * 1.4, 0.006, sin(b) * rb * 0.7), c + Vector3(0, 0.006, 0), Color(0.62, 0.48, 0.32))
	_put(m, false)
	var g := MeshBuilder.new()
	for s: float in [-1.0, 1.0]:
		goal(g, s, FootballMatch.MOUTH, h.y)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	# boards all round, a gap in each corner to walk in by
	var cols := [GroundMatch.TEAM_COLOURS[0], CHALK, GroundMatch.TEAM_COLOURS[1], Color(0.98, 0.80, 0.25)]
	for s: float in [-1.0, 1.0]:
		var k := 0
		var z := -h.y + 1.8
		while z < h.y - 1.8 - 0.01:
			var l := minf(3.4, h.y - 1.8 - z)
			_board(g, body, Vector3(s * (h.x + 0.08), 0.3, z + l * 0.5), Vector3(0.08, 0.6, l - 0.04), cols[k % 4])
			z += l
			k += 1
		for side: float in [-1.0, 1.0]:
			var x := FootballMatch.MOUTH.x + 0.1
			while x < h.x - 1.8 - 0.01:
				var l := minf(3.7, h.x - 1.8 - x)
				_board(g, body, Vector3(side * (x + l * 0.5), 0.3, s * (h.y + 0.08)), Vector3(l - 0.04, 0.6, 0.08), cols[k % 4])
				x += l
				k += 1
	add_child(body)
	_put(g)
	for s: float in [-1.0, 1.0]:
		net(self, s, FootballMatch.MOUTH, h.y)
	_neighbours()


## People from the lanes around, along both long sides.
func _neighbours() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = StadiumStand.figure()
	mm.instance_count = 72
	for i in 72:
		var s := -1.0 if i % 2 == 0 else 1.0
		var p := Vector3(s * (FootballMatch.HALF.x + rng.randf_range(0.7, 2.3)), 0, -19.5 + (i / 2) * 1.1 + rng.randf_range(-0.35, 0.35))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(-s, rng.randf_range(-0.3, 0.3))).scaled(Vector3.ONE * rng.randf_range(0.88, 1.04)), p))
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(StadiumStand.SHIRTS[rng.randi() % StadiumStand.SHIRTS.size()], rng.randf()))
	_crowd = StadiumStand.crowd_paint()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _crowd
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## They jump about after a goal.
func cheer() -> void:
	if _crowd != null and is_inside_tree():
		_crowd.set_shader_parameter("cheer", 1.0)
		create_tween().tween_property(_crowd, "shader_parameter/cheer", 0.0, 1.5).set_delay(2.8)


func _board(m: MeshBuilder, body: StaticBody3D, c: Vector3, size: Vector3, col: Color) -> void:
	m.box(c, size, col.darkened(0.08))
	m.box(c + Vector3(0, size.y * 0.5 - 0.03, 0), size + Vector3(0.03, -size.y + 0.07, 0.0), Color(0.30, 0.22, 0.15))
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = c
	body.add_child(cs)


static func goal(m: MeshBuilder, s: float, mouth: Vector2, line_z: float, deep := 1.5) -> void:
	var w := mouth.x + 0.05
	var top := mouth.y + 0.05
	var z := s * line_z
	for x: float in [-w, w]:
		m.box(Vector3(x, top * 0.5, z), Vector3(0.1, top, 0.1), CHALK)
		m.beam(Vector3(x, top, z), Vector3(x, 0.05, z + s * deep), 0.05, CHALK.darkened(0.15))
		m.beam(Vector3(x, 0.05, z), Vector3(x, 0.05, z + s * deep), 0.05, CHALK.darkened(0.15))
	m.box(Vector3(0, top, z), Vector3(w * 2.0 + 0.1, 0.1, 0.1), CHALK)
	m.beam(Vector3(-w, 0.05, z + s * deep), Vector3(w, 0.05, z + s * deep), 0.05, CHALK.darkened(0.15))


static func net(under: Node3D, s: float, mouth: Vector2, line_z: float, deep := 1.5) -> void:
	var w := mouth.x
	var top := mouth.y
	var z := s * line_z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [
		[Vector3(-w, top, z), Vector3(w, top, z), Vector3(w, 0, z + s * deep), Vector3(-w, 0, z + s * deep), w * 2.0, top + 0.4],
		[Vector3(-w, top, z), Vector3(-w, top, z), Vector3(-w, 0, z + s * deep), Vector3(-w, 0, z), deep, top],
		[Vector3(w, top, z), Vector3(w, top, z), Vector3(w, 0, z + s * deep), Vector3(w, 0, z), deep, top]]
	for q: Array in quads:
		var uv := [Vector2(0, 0), Vector2(q[4], 0), Vector2(q[4], q[5]), Vector2(0, q[5])]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i] * 5.0)
			st.set_normal(Vector3.UP)
			st.add_vertex(q[i])
	var img := Image.create(32, 32, true, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 32:
		for k in 3:
			img.set_pixel(i, k, Color(1, 1, 1, 0.9))
			img.set_pixel(k, i, Color(1, 1, 1, 0.9))
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.93, 0.86)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(mi)


## White with black patches, drawn once.
static func football_skin() -> Texture2D:
	if _skin != null:
		return _skin
	# the twelve corners of an icosahedron are where the black patches go
	var g := (1.0 + sqrt(5.0)) / 2.0
	var at: Array = []
	for a: float in [-1.0, 1.0]:
		for b: float in [-g, g]:
			at.append(Vector3(0, a, b).normalized())
			at.append(Vector3(a, b, 0).normalized())
			at.append(Vector3(b, 0, a).normalized())
	var img := Image.create(64, 32, true, Image.FORMAT_RGB8)
	for y in 32:
		for x in 64:
			var u := (x + 0.5) / 64.0 * TAU
			var v := (y + 0.5) / 32.0 * PI
			var d := Vector3(sin(u) * sin(v), cos(v), cos(u) * sin(v))
			var near := 0.0
			for c: Vector3 in at:
				near = maxf(near, d.dot(c))
			img.set_pixel(x, y, Color(0.10, 0.10, 0.11) if near > 0.93 else Color(0.95, 0.94, 0.90))
	img.generate_mipmaps()
	_skin = ImageTexture.create_from_image(img)
	return _skin
