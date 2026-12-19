class_name BodyBuilder
extends RefCounted
## Builds one continuous, smooth-skinned low-poly body (PS2-era style, about
## 700 triangles) for the Humanoid skeleton: lofted 8-sided limbs and torso
## with weights blended across the joints so elbows, knees and the waist bend
## without gaps, an ellipsoid head with the painted face tile on the front and
## painted hair on top. Same atlas, vertex-colour slots and bone names as
## before, so animation, crowds and outfits keep working.
##
## The model faces -Z. x > 0 is the character's left (L_ bones).

const SIDES := 8

var st: SurfaceTool
var cols: Array          ## outfit slot colours (skin, top, bottom, hair, shoes, bag)


func _init(surface: SurfaceTool, slot_colors: Array) -> void:
	st = surface
	cols = slot_colors


## Ring: centre, x radius, z radius, bone weights {bone: weight}.
static func ring(c: Vector3, rx: float, rz: float, w: Dictionary) -> Array:
	return [c, rx, rz, w]


## Lofts a tube through rings. `slots[i]` and `tiles[i]` paint segment i
## (ring i to i+1); tiles are [atlas name, metres per repeat]. Caps close the
## first or last ring.
func loft(rings: Array, slots: Array, tiles: Array, cap_start := false, cap_end := false) -> void:
	var pts: Array = []
	var nrm: Array = []
	for r in rings:
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		for k in SIDES + 1:
			var a := TAU * float(k % SIDES) / SIDES + PI / SIDES
			var off := Vector3(cos(a) * r[1], 0.0, sin(a) * r[2])
			p.append(r[0] + off)
			n.append(Vector3(cos(a) / maxf(r[1], 0.001), 0.0, sin(a) / maxf(r[2], 0.001)).normalized())
		pts.append(p)
		nrm.append(n)
	var along := 0.0
	for i in rings.size() - 1:
		var seg_len: float = (rings[i + 1][0] - rings[i][0]).length()
		var tl: Array = tiles[i]
		var t2 := MeshBuilder.encode_tile(tl[0])
		var tm: float = tl[1]
		var col: Color = cols[slots[i]]
		var circ: float = PI * (rings[i][1] + rings[i][2])
		for k in SIDES:
			var quad := [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]
			var uvq: Array = []
			for q in quad:
				var vv: float = along + (seg_len if q[0] == i + 1 else 0.0)
				uvq.append(Vector2(float(q[1]) / SIDES * circ / tm, vv / tm))
			for tri in [[0, 2, 1], [0, 3, 2]]:
				var vs: Array = []
				for j in tri:
					var q: Array = quad[j]
					vs.append([pts[q[0]][q[1]], nrm[q[0]][q[1]], uvq[j], t2, col, rings[q[0]][3]])
				_tri(vs)
		along += seg_len
	if cap_start:
		_cap(rings[0], pts[0], cols[slots[0]], tiles[0], true)
	if cap_end:
		_cap(rings[-1], pts[-1], cols[slots[-1]], tiles[-1], false)


func _cap(r: Array, p: PackedVector3Array, col: Color, tl: Array, down: bool) -> void:
	var t2 := MeshBuilder.encode_tile(tl[0])
	var n := Vector3.DOWN if down else Vector3.UP
	for k in SIDES:
		var vs: Array = []
		for v: Vector3 in [r[0], p[k], p[k + 1]]:
			vs.append([v, n, Vector2(v.x, v.z) / float(tl[1]), t2, col, r[3]])
		_tri(vs)


## Head: ellipsoid of latitude rings. Front-facing quads between chin and
## brow get the face tile stretched over them (planar, from the front);
## quads above the hairline (and the back of the skull) get hair.
func head(c: Vector3, rx: float, ry: float, rz: float, face: String, has_hair := true) -> void:
	var lats := 7
	var face_t := MeshBuilder.encode_tile(face)
	var skin_t := MeshBuilder.encode_tile("skin")
	var hair_t := MeshBuilder.encode_tile("hair")
	var w := {5: 1.0}
	var grid: Array = []
	for i in lats + 1:
		var phi := PI * float(i) / lats           # 0 top .. PI bottom
		var row := PackedVector3Array()
		for k in SIDES + 1:
			var a := TAU * float(k % SIDES) / SIDES + PI / SIDES
			var s := sin(phi)
			# flatten the face a touch and push the jaw forward
			var zf := rz * (0.9 if sin(a) < 0.0 else 1.0)
			row.append(c + Vector3(cos(a) * rx * s, cos(phi) * ry, sin(a) * zf * s))
		grid.append(row)
	var top := c.y + ry * 0.62        # face tile top (hairline painted on it)
	var bot := c.y - ry * 0.92        # chin
	var hw := rx * 0.98
	for i in lats:
		for k in SIDES:
			var quad: Array = [grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]]
			var mid: Vector3 = (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
			var dir := (mid - c).normalized()
			var is_face := dir.z < -0.38 and mid.y < top and mid.y > bot - 0.01
			var is_hair := has_hair and not is_face and (mid.y > c.y + ry * 0.35 or (dir.z > 0.2 and mid.y > c.y - ry * 0.2))
			var t2 := face_t if is_face else (hair_t if is_hair else skin_t)
			var col: Color = cols[3] if is_hair else cols[0]
			if is_face:
				col = cols[0]
			for tri in [[0, 2, 1], [0, 3, 2]]:
				var vs: Array = []
				for j in tri:
					var v: Vector3 = quad[j]
					var n := ((v - c) / Vector3(rx * rx, ry * ry, rz * rz)).normalized()
					var uv: Vector2
					if is_face:
						uv = Vector2(clampf((hw - (v.x - c.x)) / (2.0 * hw), 0.0, 0.999), clampf((top - v.y) / (top - bot), 0.0, 0.999))
					else:
						uv = Vector2((v.x - c.x + v.z - c.z) / 0.1, -v.y / 0.1)
					var ww := w
					if v.y < c.y - ry * 0.8:
						ww = {5: 0.6, 4: 0.4}
					vs.append([v, n, uv, t2, col, ww])
				_tri(vs)


## Box on one bone (hands, shoes, bags), using the shared MeshBuilder box.
func box(bone: int, center: Vector3, size: Vector3, slot: int, tile_name: String, tile_m := 0.2, fit := false, basis := Basis.IDENTITY) -> void:
	var mb := MeshBuilder.new()
	if tile_name != "":
		mb.tile(tile_name, Vector2(tile_m, tile_m), Vector2.ZERO, fit)
	mb.box(center, size, cols[slot], Basis(Vector3.UP, PI) * basis, false, false)
	for i in mb.indices:
		_vert(mb.verts[i], mb.normals[i], mb.uvs[i], mb.uv2s[i], mb.colors[i], {bone: 1.0})


## Soft rounded box (superellipsoid) for bags, buns and caps: `round` 1 is
## an ellipsoid, smaller is boxier with rounded edges.
func pillow(bone: int, center: Vector3, size: Vector3, slot: int, tile_name := "", tile_m := 0.2, round := 0.45, basis := Basis.IDENTITY, rings := 6, segs := 10) -> void:
	var t2 := MeshBuilder.encode_tile(tile_name if tile_name != "" else "white")
	var r := size * 0.5
	var b := Basis(Vector3.UP, PI) * basis
	var grid := []
	for i in rings + 1:
		var v := -PI * 0.5 + PI * i / rings
		var row := []
		for j in segs + 1:
			var u := TAU * j / segs
			var cv := cos(v)
			var e := func(x: float) -> float: return signf(x) * pow(absf(x), round)
			var q := Vector3(e.call(cv) * e.call(cos(u)), e.call(sin(v)), e.call(cv) * e.call(sin(u)))
			var p := q * r
			var n := Vector3(q.x / maxf(r.x, 1e-4), q.y / maxf(r.y, 1e-4), q.z / maxf(r.z, 1e-4)).normalized()
			row.append([center + b * p, (b * n).normalized(), Vector2(p.x + p.z, -p.y) / tile_m])
		grid.append(row)
	var col: Color = cols[slot]
	for i in rings:
		for j in segs:
			var a: Array = grid[i][j]
			var b2: Array = grid[i][j + 1]
			var c: Array = grid[i + 1][j + 1]
			var d: Array = grid[i + 1][j]
			for tri in [[a, b2, c], [a, c, d]]:
				var vs := []
				for v in tri:
					vs.append([v[0], v[1], v[2], t2, col, {bone: 1.0}])
				_tri(vs)


## Emits a triangle wound so its front faces outward (along the vertex
## normals), matching MeshBuilder's winding. Degenerate ones are dropped.
func _tri(vs: Array) -> void:
	var a: Vector3 = vs[0][0]
	var b: Vector3 = vs[1][0]
	var c: Vector3 = vs[2][0]
	var fn := (b - a).cross(c - a)
	if fn.length_squared() < 1e-12:
		return
	var n_out: Vector3 = vs[0][1] + vs[1][1] + vs[2][1]
	if fn.dot(n_out) > 0.0:
		vs = [vs[0], vs[2], vs[1]]
	for v in vs:
		_vert(v[0], v[1], v[2], v[3], v[4], v[5])


func _vert(p: Vector3, n: Vector3, uv: Vector2, t2: Vector2, col: Color, w: Dictionary) -> void:
	var bones := PackedInt32Array([0, 0, 0, 0])
	var wts := PackedFloat32Array([0, 0, 0, 0])
	var k := 0
	var total := 0.0
	for b in w:
		if k < 4:
			bones[k] = b
			wts[k] = w[b]
			total += w[b]
			k += 1
	for j in 4:
		wts[j] /= maxf(total, 0.0001)
	col.a = 1.0
	st.set_color(col)
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(t2)
	st.set_bones(bones)
	st.set_weights(wts)
	st.add_vertex(p)
