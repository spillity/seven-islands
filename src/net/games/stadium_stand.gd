class_name StadiumStand
extends Node3D
## Steps to sit on and people sitting on them, over the stadium's plain sloped
## stands (tools/art/landmarks/models.py, sagar_stadium), whose frame this is.
## Two meshes to draw however many come.

const A := 68.0
const B := 56.0
const PARTS := 40
const GATES := [19, 31]
const INNER := 0.78
const ROWS := 13
const LOW := 1.0
const HIGH := 16.0
const PEOPLE := 800
const SEATS := [Color(0.20, 0.33, 0.52), Color(0.66, 0.62, 0.55), Color(0.72, 0.50, 0.17)]
const STONE := Color(0.52, 0.48, 0.43)
const SHIRTS := [Color(0.93, 0.92, 0.88), Color(0.13, 0.62, 0.60), Color(0.95, 0.52, 0.16), Color(0.75, 0.18, 0.16),
	Color(0.20, 0.34, 0.62), Color(0.96, 0.78, 0.25), Color(0.55, 0.30, 0.50), Color(0.36, 0.52, 0.30), Color(0.90, 0.55, 0.62)]

var _mat: ShaderMaterial
var _cheer := 0.0
var feet := PackedVector3Array()   ## where each of them stands


func _init() -> void:
	name = "Stands"
	_steps()
	_people()


## A point on part `k` of the ring: `u` along it, `s` how far out, 1 the wall.
static func at(k: int, u: float, s: float, y: float) -> Vector3:
	var a := TAU * k / PARTS
	var b := TAU * (k + 1) / PARTS
	var p := Vector2(A * cos(a), -B * sin(a)).lerp(Vector2(A * cos(b), -B * sin(b)), u) * s
	return Vector3(p.x, y, p.y)


static func row_s(r: float) -> float:
	return lerpf(INNER, 0.995, r / ROWS)


static func row_y(r: float) -> float:
	return lerpf(LOW, HIGH, r / ROWS)


## The parts of a row there is something to stand on: all of it, or either side
## of a gate.
static func spans(k: int) -> Array:
	return [Vector2(0.0, 0.26), Vector2(0.74, 1.0)] if k in GATES else [Vector2(0.0, 1.0)]


func _steps() -> void:
	var m := MeshBuilder.new()
	for k in PARTS:
		var col: Color = SEATS[k % 3] if k % 5 else STONE
		for sp: Vector2 in spans(k):
			for r in ROWS:
				var s0 := row_s(r)
				var s1 := row_s(r + 1)
				var y0 := row_y(r)
				var y1 := row_y(r + 1) + 0.02
				# from the field the fronts are what shows: a painted row of seats over
				# a shadowed foot of concrete, with an aisle at each join
				var aisle := 0.0 if k in GATES else 0.07
				var foot := lerpf(y0, y1, 0.36)
				var row := col.darkened(0.04 if r % 2 else 0.13)
				m.face(at(k, sp.x, s0, y0), at(k, sp.y, s0, y0), at(k, sp.y, s0, foot), at(k, sp.x, s0, foot), STONE.darkened(0.45), true)
				m.face(at(k, sp.x + aisle, s0, foot), at(k, sp.y, s0, foot), at(k, sp.y, s0, y1), at(k, sp.x + aisle, s0, y1), row, true)
				if aisle > 0.0:
					m.face(at(k, sp.x, s0, foot), at(k, sp.x + aisle, s0, foot), at(k, sp.x + aisle, s0, y1), at(k, sp.x, s0, y1), STONE.darkened(0.1), true)
				m.face(at(k, sp.x + aisle, s0, y1), at(k, sp.y, s0, y1), at(k, sp.y, s1, y1), at(k, sp.x + aisle, s1, y1), row, true)
				if aisle > 0.0:
					m.face(at(k, sp.x, s0, y1), at(k, sp.x + aisle, s0, y1), at(k, sp.x + aisle, s1, y1), at(k, sp.x, s1, y1), STONE, true)
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(GroundSet.paint())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Somebody, standing: about fifty triangles, seen from thirty metres or more.
static func figure() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color(0.52, 0.34, 0.23)
	var legs := Color(0.20, 0.21, 0.27)
	var hair := Color(0.07, 0.05, 0.05)
	# [height, half width, half depth, colour from here up]
	var rings := [[0.0, 0.13, 0.10, legs], [0.80, 0.17, 0.12, legs], [0.82, 0.18, 0.12, Color.WHITE], [1.34, 0.22, 0.12, Color.WHITE],
		[1.44, 0.07, 0.07, skin], [1.50, 0.09, 0.10, skin], [1.62, 0.10, 0.11, hair], [1.74, 0.06, 0.07, hair]]
	for i in rings.size() - 1:
		for k in 4:
			var quad: Array = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var r: Array = rings[i + c.y]
				var a := (k + c.x) * TAU / 4.0 + PI * 0.25
				quad.append(Vector3(sin(a) * r[1], r[0], cos(a) * r[2]))
			_quad(st, quad, rings[i][3])
	for side: float in [-1.0, 1.0]:       # arms: one down, one up
		var from := Vector3(side * 0.20, 1.30, 0.0)
		var to := from + (Vector3(0.10, -0.52, 0.08) if side < 0.0 else Vector3(0.16, 0.42, 0.10))
		var w := Vector3(0, 0.05, 0.05)
		_quad(st, [from - w, from + w, to + w * 0.7, to - w * 0.7], skin)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, q: Array, col: Color) -> void:
	for i: int in [0, 2, 1, 0, 3, 2]:
		var p: Vector3 = q[i]
		st.set_smooth_group(0)
		st.set_color(Color(col, clampf(p.y / 1.7, 0.0, 1.0)))
		st.add_vertex(p)


func _people() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true               # or the browser's renderer reads black
	mm.mesh = figure()
	mm.instance_count = PEOPLE
	var taken := {}
	var n := 0
	while n < PEOPLE:
		var k := rng.randi() % PARTS
		if k in GATES:
			continue
		# friends sit together, and lower down is fuller
		var r := mini(rng.randi() % ROWS, rng.randi() % ROWS)
		var seat := 1 + rng.randi() % 13
		for j in rng.randi_range(1, 5):
			var key := Vector3i(k, r, seat + j)
			if n >= PEOPLE or seat + j > 14 or taken.has(key):
				break
			taken[key] = true
			var p := at(k, (seat + j + rng.randf_range(-0.2, 0.2)) / 15.0, lerpf(row_s(r), row_s(r + 1), 0.55), row_y(r + 1))
			var turn := Basis(Vector3.UP, atan2(-p.x, -p.z) + rng.randf_range(-0.3, 0.3))
			mm.set_instance_transform(n, Transform3D(turn.scaled(Vector3.ONE * rng.randf_range(0.9, 1.06)), p))
			feet.append(p)
			mm.set_instance_color(n, Color.WHITE)
			mm.set_instance_custom_data(n, Color(SHIRTS[rng.randi() % SHIRTS.size()], rng.randf()))
			n += 1
	_mat = crowd_paint()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func crowd_paint() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/net/games/stands.gdshader")
	return m


## They jump about: `much` 0..1, for a few seconds.
func cheer(much: float) -> void:
	_cheer = maxf(_cheer, much * 1.6)


func _process(delta: float) -> void:
	if _cheer > 0.0:
		_cheer = maxf(_cheer - delta * 0.35, 0.0)
		_mat.set_shader_parameter("cheer", minf(_cheer, 1.0))
