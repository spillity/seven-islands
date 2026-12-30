extends Node3D
# Seven Islands look test: a Girgaon lane at golden hour, built only from primitives,
# 16px atlas swatches and procedural facade textures, to prove the reference look
# on the Compatibility (mobile) renderer.

var _tex := {}
var _mat := {}
var rng := RandomNumberGenerator.new()
var shot := 1
var grade := true
var night := false
var frame := 0
var cam: Camera3D
var batches := {}   # material -> MB, static geometry merged per material (per city block in production)

func batch(m: Material, at: Transform3D) -> MB:
	if not batches.has(m):
		batches[m] = MB.new()
	var b: MB = batches[m]
	b.base = at
	return b

func flush_batches() -> void:
	for m in batches:
		inst(batches[m].build(), m)

const SHIRTS := [1, 2, 4, 8, 9, 4, 13, 1]
const PANTS := [8, 9, 3, 8, 4, 8]

# ---------- materials ----------
func tex(n: String) -> Texture2D:
	if not _tex.has(n):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://tex/%s.png" % n))
		img.generate_mipmaps()
		_tex[n] = ImageTexture.create_from_image(img)
	return _tex[n]

func mat(n: String, alpha := false, uv_scale := Vector3.ONE, emit := 0.0) -> StandardMaterial3D:
	var key := "%s%s%s%s" % [n, alpha, uv_scale, emit]
	if _mat.has(key):
		return _mat[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(n)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	m.metallic_specular = 0.15
	m.uv1_scale = uv_scale
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if night and n.begins_with("facade_"):
		m.emission_enabled = true
		m.emission_texture = tex(n + "_em")
		m.emission_energy_multiplier = 1.1
	if emit > 0.0:
		m.emission_enabled = true
		m.emission_texture = tex(n)
		m.emission_energy_multiplier = emit
	_mat[key] = m
	return m

# ---------- mesh builder: merges primitives into one surface, flat normals, atlas UVs ----------
class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var grid := 4.0
	var base := Transform3D.IDENTITY
	func add(p: PrimitiveMesh, x: Transform3D, cell: int, flat := true) -> void:
		var a := p.get_mesh_arrays()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var pu: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var pi: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var o := Vector2(cell % 4, cell / 4) / grid
		x = base * x
		var nb := x.basis.inverse().transposed()
		for t in range(0, pi.size(), 3):
			var tri := [x * pv[pi[t]], x * pv[pi[t + 1]], x * pv[pi[t + 2]]]
			var fnorm: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			for k in 3:
				var i := pi[t + k]
				v.append(tri[k])
				n.append(fnorm if flat else (nb * pn[i]).normalized())
				uv.append(o + Vector2(fposmod(pu[i].x, 1.0), fposmod(pu[i].y, 1.0)) * (0.96 / grid) + Vector2(0.02, 0.02) / grid)
	func quad(c: Vector3, right: Vector3, up: Vector3, uv0: Vector2, uv1: Vector2) -> void:
		c = base * c; right = base.basis * right; up = base.basis * up
		var p := [c - right - up, c + right - up, c + right + up, c - right + up]
		var u := [Vector2(uv0.x, uv1.y), Vector2(uv1.x, uv1.y), Vector2(uv1.x, uv0.y), Vector2(uv0.x, uv0.y)]
		var nn := right.cross(up).normalized()
		for k in [0, 2, 1, 0, 3, 2]:
			v.append(p[k]); n.append(nn); uv.append(u[k])
	func build() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m

func inst(mesh: Mesh, m: Material, parent: Node3D = self, x := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = x
	parent.add_child(mi)
	return mi

func box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new(); b.size = Vector3(sx, sy, sz); return b

func cyl(top: float, bot: float, h: float, seg := 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top; c.bottom_radius = bot; c.height = h
	c.radial_segments = seg; c.rings = 1
	return c

func sph(r: float, seg := 7, rings := 5) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r; s.height = r * 2.0; s.radial_segments = seg; s.rings = rings
	return s

func T(pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(sc), pos)

# ---------- city pieces ----------
func building(facade: String, bays: int, floors: int, at: Transform3D, depth := 10.0) -> void:
	var w := bays * 3.2
	var h := floors * 3.2
	# shell: front + sides carry the facade texture
	var s := batch(mat(facade), at)
	s.quad(Vector3(0, h / 2, 0), Vector3(w / 2, 0, 0), Vector3(0, h / 2, 0), Vector2(0, 0), Vector2(1, 1))
	var su := depth / w
	s.quad(Vector3(-w / 2, h / 2, -depth / 2), Vector3(0, 0, depth / 2), Vector3(0, h / 2, 0), Vector2(0, 0), Vector2(su, 1))
	s.quad(Vector3(w / 2, h / 2, -depth / 2), Vector3(0, 0, -depth / 2), Vector3(0, h / 2, 0), Vector2(0, 0), Vector2(su, 1))
	# details in the prop atlas: balconies, rails, AC boxes, laundry, parapet, ledges
	var d := batch(mat("prop_atlas"), at)
	d.add(box(w + 0.3, 0.35, 0.5), T(Vector3(0, h + 0.1, 0.1)), 3)
	for f in range(1, floors):
		d.add(box(w + 0.1, 0.12, 0.25), T(Vector3(0, f * 3.2, 0.1)), 4)
		for b in bays:
			var x := -w / 2 + 1.6 + b * 3.2
			var y := f * 3.2
			var r := rng.randf()
			if r < 0.35:
				d.add(box(2.6, 0.15, 1.0), T(Vector3(x, y + 0.05, 0.5)), 3)
				d.add(box(2.6, 0.06, 0.06), T(Vector3(x, y + 1.05, 1.0)), 3)
				for k in 9:
					d.add(box(0.04, 1.0, 0.04), T(Vector3(x - 1.25 + k * 0.31, y + 0.55, 1.0)), 3)
				for k in rng.randi_range(1, 4):
					d.add(box(0.45, 0.7, 0.02), T(Vector3(x - 0.9 + k * 0.5, y + 1.6, 0.85), Vector3(0, 0, rng.randf_range(-0.05, 0.05))), 11 + rng.randi() % 3, false)
				d.add(box(2.6, 0.02, 0.02), T(Vector3(x, y + 1.95, 0.85)), 3)
			elif r < 0.55:
				d.add(box(0.8, 0.5, 0.45), T(Vector3(x + 0.9, y + 0.45, 0.25)), 4)
				d.add(box(0.55, 0.36, 0.02), T(Vector3(x + 0.9, y + 0.45, 0.48)), 3)
			elif r < 0.65:
				d.add(box(1.8, 0.08, 0.6), T(Vector3(x, y + 2.5, 0.3), Vector3(0.25, 0, 0)), 2)
	# drain pipe
	d.add(cyl(0.06, 0.06, h), T(Vector3(w / 2 - 0.3, h / 2, 0.1)), 3)
	# shop sign over the ground floor
	if rng.randf() < 0.8:
		var sm := batch(mat(["sign_red", "sign_yellow", "sign_blue", "sign_green"][rng.randi() % 4]), at)
		var sw := w * rng.randf_range(0.5, 0.9)
		sm.quad(Vector3(rng.randf_range(-0.5, 0.5), 2.95, 0.35), Vector3(sw / 2, 0, 0), Vector3(0, 0.42, 0), Vector2(0, 0), Vector2(1, 1))

func person(shirt: int, pants: int, at: Transform3D, phase := 0.0, opts := {}) -> void:
	var m := MB.new()
	var walk: float = opts.get("walk", 1.0)
	var skin: int = opts.get("skin", 6)
	var hgt: float = opts.get("h", 1.0)
	var sw := sin(phase) * 0.45 * walk
	var kurta: bool = opts.get("kurta", false)
	var hip := 0.93
	for side in [-1, 1]:
		var a: float = sw * side
		var leg := Transform3D(Basis.from_euler(Vector3(a, 0, 0)), Vector3(0.1 * side, hip, 0))
		m.add(cyl(0.1, 0.07, 0.86), leg * T(Vector3(0, -0.43, 0)), pants)
		m.add(box(0.12, 0.09, 0.27), leg * T(Vector3(0, -0.86, 0.06)), opts.get("shoe", 10))
		var arm := Transform3D(Basis.from_euler(Vector3(-a * 0.8 + opts.get("arm_raise", 0.0) * (1 if side == 1 else 0), 0, -0.06 * side)), Vector3(0.24 * side, 1.47, 0))
		m.add(cyl(0.055, 0.05, 0.3), arm * T(Vector3(0, -0.15, 0)), shirt)
		var fore := arm * Transform3D(Basis.from_euler(Vector3(-0.35 * walk - 0.1, 0, 0)), Vector3(0, -0.3, 0))
		m.add(cyl(0.045, 0.038, 0.27), fore * T(Vector3(0, -0.135, 0)), skin)
		m.add(box(0.07, 0.11, 0.05), fore * T(Vector3(0, -0.31, 0)), skin)
	if kurta:
		m.add(cyl(0.19, 0.25, 0.75, 7), T(Vector3(0, 1.17, 0), Vector3.ZERO, Vector3(1, 1, 0.65)), shirt)
	else:
		m.add(cyl(0.23, 0.18, 0.6, 7), T(Vector3(0, 1.24, 0), Vector3.ZERO, Vector3(1, 1, 0.62)), shirt)
	m.add(cyl(0.05, 0.055, 0.1), T(Vector3(0, 1.58, 0)), skin)
	m.add(sph(0.105), T(Vector3(0, 1.72, 0.01), Vector3.ZERO, Vector3(0.92, 1.12, 1.0)), skin)
	m.add(sph(0.115, 7, 4), T(Vector3(0, 1.77, -0.02), Vector3(-0.2, 0, 0), Vector3(0.95, 0.85, 1.05)), 7)
	if opts.get("braid", false):
		m.add(box(0.06, 0.55, 0.05), T(Vector3(0, 1.45, -0.12), Vector3(0.12, 0, 0)), 7)
	if opts.get("backpack", false):
		m.add(box(0.32, 0.42, 0.17), T(Vector3(0, 1.28, -0.2)), 11)
		m.add(box(0.26, 0.15, 0.06), T(Vector3(0, 1.17, -0.3)), 8)
	if opts.get("tote", false):
		m.add(box(0.3, 0.34, 0.06), T(Vector3(0.26, 0.98, 0.02), Vector3(0, 0, 0.1)), 12)
	var root := inst(m.build(), mat("char_atlas"), self, at)
	root.scale = Vector3.ONE * hgt

func tree(at: Vector3, size := 1.0) -> void:
	var t := batch(mat("prop_atlas"), Transform3D.IDENTITY)
	t.add(cyl(0.22 * size, 0.38 * size, 5.0 * size, 7), T(at + Vector3(0, 2.5 * size, 0)), 14)
	for k in 4:
		var a := k * PI / 2 + rng.randf()
		t.add(cyl(0.06, 0.14, 3.0 * size), T(at + Vector3(cos(a), 5.2, sin(a)) * Vector3(size, size, size), Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9)), 14)
	var l := batch(mat("leaves_a" if rng.randf() < 0.5 else "leaves_b", true), Transform3D.IDENTITY)
	for c in 60:
		var p := at + Vector3(rng.randf_range(-3.4, 3.4), rng.randf_range(5.0, 8.5), rng.randf_range(-3.4, 3.4)) * size
		var s := rng.randf_range(0.9, 1.5) * size
		var a := rng.randf() * PI
		for q in 2:
			var r := Vector3(cos(a + q * PI / 2), 0, sin(a + q * PI / 2)) * s
			l.quad(p, r, Vector3(0, s, 0), Vector2(0, 0), Vector2(1, 1))
		l.quad(p, Vector3(s, 0, 0), Vector3(0, 0, s), Vector2(0, 0), Vector2(1, 1))

func taxi(at: Transform3D) -> void:
	var m := MB.new()
	m.add(box(1.55, 0.6, 3.9), T(Vector3(0, 0.62, 0)), 6)
	m.add(box(1.35, 0.5, 1.9), T(Vector3(0, 1.17, -0.15)), 5)
	m.add(box(1.37, 0.08, 1.75), T(Vector3(0, 1.45, -0.15)), 5)
	m.add(box(1.25, 0.38, 0.05), T(Vector3(0, 1.17, 0.81), Vector3(-0.35, 0, 0)), 8)
	m.add(box(1.25, 0.38, 0.05), T(Vector3(0, 1.17, -1.11), Vector3(0.35, 0, 0)), 8)
	m.add(box(1.36, 0.3, 1.5), T(Vector3(0, 1.17, -0.15)), 8)
	m.add(box(1.3, 0.3, 1.96), T(Vector3(0, 1.17, -0.15)), 8)
	m.add(box(1.6, 0.1, 0.12), T(Vector3(0, 0.42, 1.98)), 7)
	m.add(box(1.6, 0.1, 0.12), T(Vector3(0, 0.42, -1.98)), 7)
	for x in [-0.72, 0.72]:
		for z in [-1.25, 1.25]:
			m.add(cyl(0.3, 0.3, 0.2, 8), T(Vector3(x, 0.3, z), Vector3(0, 0, PI / 2)), 3)
	inst(m.build(), mat("prop_atlas"), self, at)

func bus(at: Transform3D) -> void:
	var s := MB.new()
	s.quad(Vector3(1.25, 2.2, 0), Vector3(0, 0, -5.5), Vector3(0, 1.9, 0), Vector2(0, 0), Vector2(1, 1))
	s.quad(Vector3(-1.25, 2.2, 0), Vector3(0, 0, 5.5), Vector3(0, 1.9, 0), Vector2(0, 0), Vector2(1, 1))
	s.quad(Vector3(0, 2.2, 5.5), Vector3(1.25, 0, 0), Vector3(0, 1.9, 0), Vector2(0, 0), Vector2(0.4, 1))
	s.quad(Vector3(0, 2.2, -5.5), Vector3(-1.25, 0, 0), Vector3(0, 1.9, 0), Vector2(0, 0), Vector2(0.4, 1))
	inst(s.build(), mat("bus"), self, at)
	var r := MB.new()
	r.add(box(2.5, 0.12, 11), T(Vector3(0, 4.15, 0)), 4)
	for x in [-1.0, 1.0]:
		for z in [-3.8, 3.6]:
			r.add(cyl(0.5, 0.5, 0.3, 8), T(Vector3(x * 1.05, 0.45, z), Vector3(0, 0, PI / 2)), 3)
	inst(r.build(), mat("prop_atlas"), self, at)

func stall(at: Transform3D) -> void:
	var m := MB.new()
	m.add(box(2.6, 1.0, 1.1), T(Vector3(0, 0.5, 0)), 0)
	m.add(box(2.7, 0.06, 1.2), T(Vector3(0, 1.02, 0)), 0)
	for x in [-1.25, 1.25]:
		for z in [-0.5, 0.5]:
			m.add(box(0.06, 2.4, 0.06), T(Vector3(x, 1.2, z)), 1)
	m.add(box(3.4, 0.04, 2.2), T(Vector3(0, 2.45, 0.2), Vector3(0.16, 0, 0.04)), 2, false)
	m.add(box(3.4, 0.5, 0.03), T(Vector3(0, 2.2, 1.3), Vector3(0.1, 0, 0)), 2, false)
	m.add(cyl(0.45, 0.25, 0.25, 10), T(Vector3(-0.7, 1.15, 0)), 3)
	for k in 9:
		m.add(sph(0.08, 6, 3), T(Vector3(0.3 + (k % 3) * 0.17, 1.1 + (k / 3) * 0.1, 0.1 + (k % 2) * 0.1), Vector3.ZERO, Vector3(1, 0.7, 1)), 10)
	m.add(cyl(0.12, 0.12, 0.35, 8), T(Vector3(0.95, 1.22, -0.2)), 7)
	m.add(cyl(0.12, 0.12, 0.25, 8), T(Vector3(0.95, 1.52, -0.2)), 7)
	inst(m.build(), mat("prop_atlas"), self, at)

func wires(z: float, count: int) -> void:
	var m := batch(mat("prop_atlas"), Transform3D.IDENTITY)
	for i in count:
		var y0 := rng.randf_range(5.5, 9.0)
		var y1 := rng.randf_range(5.5, 9.0)
		var z1 := z + rng.randf_range(-3, 3)
		var prev := Vector3(-6.4, y0, z)
		for s in range(1, 9):
			var f := s / 8.0
			var p := Vector3(lerp(-6.4, 6.4, f), lerp(y0, y1, f) - sin(f * PI) * rng.randf_range(0.6, 1.0), lerp(z, z1, f))
			var mid := (prev + p) / 2
			var dir := (p - prev)
			var b := Basis.looking_at(dir.normalized(), Vector3.UP)
			m.add(box(0.035, 0.035, dir.length()), Transform3D(b, mid), 3, false)
			prev = p

func lamp(at: Vector3, face: float) -> void:
	var m := batch(mat("prop_atlas"), Transform3D.IDENTITY)
	m.add(cyl(0.06, 0.09, 6.0), T(at + Vector3(0, 3, 0)), 3)
	m.add(box(1.2, 0.06, 0.06), T(at + Vector3(face * 0.6, 6.0, 0)), 3)
	m.add(box(0.4, 0.12, 0.2), T(at + Vector3(face * 1.15, 5.92, 0)), 3)
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(1.0, 0.75, 0.4)
	g.emission_enabled = true
	g.emission = Color(1.0, 0.62, 0.25)
	g.emission_energy_multiplier = 4.0 if night else 0.0
	inst(box(0.36, 0.04, 0.16), g, self, T(at + Vector3(face * 1.15, 5.85, 0)))
	if night:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.62, 0.3)
		o.light_energy = 4.0
		o.omni_range = 16.0
		o.omni_attenuation = 1.2
		o.position = at + Vector3(face * 1.15, 5.6, 0)
		add_child(o)

# ---------- scene ----------
func _ready() -> void:
	rng.seed = 11
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shot="): shot = int(a.substr(5))
		if a == "nograde": grade = false
		if a == "night": night = true
	_ground()
	# left side (lit), facades face +X
	var z := 8.0
	var styles := [["facade_ochre", 5, 5], ["facade_pink", 3, 4], ["facade_cream", 5, 6], ["facade_green", 4, 3], ["facade_blue", 4, 4]]
	var i := 0
	while z > -140.0:
		var st: Array = styles[i % styles.size()]
		var w: float = st[1] * 3.2
		building(st[0], st[1], st[2] + rng.randi_range(-1, 1), Transform3D(Basis.from_euler(Vector3(0, PI / 2, 0)), Vector3(-6.6, 0, z - w / 2)))
		z -= w + rng.randf_range(0.0, 0.4)
		i += 1
	z = 8.0
	i = 2
	while z > -140.0:
		var st: Array = styles[i % styles.size()]
		var w: float = st[1] * 3.2
		building(st[0], st[1], st[2] + rng.randi_range(-1, 1), Transform3D(Basis.from_euler(Vector3(0, -PI / 2, 0)), Vector3(6.6, 0, z - w / 2)))
		z -= w + rng.randf_range(0.0, 0.4)
		i += 1
	for k in 6:
		wires(-4.0 - k * 9.0, 4)
	for k in 6:
		lamp(Vector3(5.2, 0, -6 - k * 18), -1)
	tree(Vector3(5.6, 0, 1.0), 1.0)
	tree(Vector3(-5.6, 0, 3.5), 1.1)
	tree(Vector3(-5.4, 0, -38.0), 0.9)
	tree(Vector3(5.4, 0, -62.0), 0.8)
	stall(Transform3D(Basis.from_euler(Vector3(0, PI / 2, 0)), Vector3(-4.9, 0.15, -5.5)))
	taxi(T(Vector3(3.0, 0, -9.0), Vector3(0, 0.03, 0)))
	taxi(T(Vector3(1.4, 0, -30.0), Vector3(0, PI, 0)))
	bus(T(Vector3(-1.6, 0, -46.0), Vector3(0, 0.02, 0)))
	# the hero (teal) and the friend in orange, then a muted crowd
	person(0, 3, T(Vector3(-2.3, 0, -0.2), Vector3(0, PI + 0.15, 0)), 0.9, {"backpack": true})
	person(5, 4, T(Vector3(-3.6, 0.15, -4.3), Vector3(0, -PI / 2 - 0.5, 0)), 0.0, {"walk": 0.0, "braid": true, "tote": true, "kurta": true, "skin": 15, "shoe": 15, "h": 0.95, "arm_raise": -1.2})
	person(4, 8, T(Vector3(-5.6, 0.15, -5.0), Vector3(0, PI / 2, 0)), 0.0, {"walk": 0.0})
	for k in 40:
		var side := -1 if rng.randf() < 0.5 else 1
		var pz := -8.0 - pow(rng.randf(), 1.6) * 55.0
		var px := side * rng.randf_range(4.6, 5.9)
		if rng.randf() < 0.25:
			px = rng.randf_range(-3.5, 3.5)
		var facing := 0.0 if rng.randf() < 0.5 else PI
		person(SHIRTS[rng.randi() % SHIRTS.size()], PANTS[rng.randi() % PANTS.size()],
			T(Vector3(px, 0.15 if abs(px) > 4.2 else 0.0, pz), Vector3(0, facing + rng.randf_range(-0.3, 0.3), 0)),
			rng.randf() * TAU, {"skin": 6 if rng.randf() < 0.7 else 14, "backpack": rng.randf() < 0.2})
	flush_batches()
	_light()
	cam = Camera3D.new()
	add_child(cam)
	if shot == 1:
		cam.fov = 58
		cam.look_at_from_position(Vector3(-1.7, 1.85, 3.0), Vector3(-2.6, 1.55, -8.0))
	elif shot == 2:
		cam.fov = 62
		cam.look_at_from_position(Vector3(3.2, 1.5, -1.5), Vector3(-3.2, 2.2, -9.0))
	else:
		cam.fov = 55
		cam.look_at_from_position(Vector3(0.0, 9.0, 12.0), Vector3(0.0, 2.0, -20.0))
	cam.far = 220
	cam.current = true
	if grade:
		var cl := CanvasLayer.new()
		var cr := ColorRect.new()
		cr.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://grade.gdshader")
		cr.material = sm
		cl.add_child(cr)
		add_child(cl)

func _ground() -> void:
	var r := MB.new()
	r.quad(Vector3(0, 0, -70), Vector3(4.6, 0, 0), Vector3(0, 0, -80), Vector2(0, 0), Vector2(4.6, 80))
	inst(r.build(), mat("asphalt"))
	var p := MB.new()
	for side in [-1, 1]:
		p.quad(Vector3(side * 5.6, 0.15, -70), Vector3(1.0, 0, 0), Vector3(0, 0, -80), Vector2(0, 0), Vector2(2, 160))
	inst(p.build(), mat("paving"))
	var k := MB.new()
	for side in [-1, 1]:
		k.quad(Vector3(side * 4.6, 0.075, -70), Vector3(0, 0, -80 * side), Vector3(0, 0.075, 0), Vector2(0, 0), Vector2(40, 1))
	inst(k.build(), mat("kerb"))

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.70, 0.44)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 1.5
	add_child(sun)
	var d := Vector3(-0.30, -0.46, 1.0).normalized()
	sun.look_at_from_position(Vector3.ZERO, d)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://sky.gdshader")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.46, 0.50)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.96, 0.58, 0.48)
	env.fog_density = 0.0035
	env.fog_sun_scatter = 0.12
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.85
	if night:
		sun.light_color = Color(0.55, 0.62, 1.0)
		sun.light_energy = 0.12
		sun.look_at_from_position(Vector3.ZERO, Vector3(0.4, -0.6, 0.6).normalized())
		sm.set_shader_parameter("zenith", Vector3(0.02, 0.03, 0.12))
		sm.set_shader_parameter("mid", Vector3(0.05, 0.07, 0.22))
		sm.set_shader_parameter("horizon", Vector3(0.20, 0.14, 0.28))
		sm.set_shader_parameter("cloud_col", Vector3(0.10, 0.10, 0.25))
		env.ambient_light_color = Color(0.16, 0.18, 0.36)
		env.ambient_light_energy = 0.45
		env.fog_light_color = Color(0.25, 0.2, 0.35)
		env.fog_density = 0.006
		env.fog_sun_scatter = 0.0
		env.glow_intensity = 0.9
		env.glow_hdr_threshold = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _process(_d: float) -> void:
	frame += 1
	if frame == 12:
		var img := get_viewport().get_texture().get_image()
		var out := ProjectSettings.globalize_path("res://shot%d%s%s.png") % [shot, "_night" if night else "", "" if grade else "_raw"]
		img.save_png(out)
		print("saved ", out, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" objs=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			" vram_mb=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0)
		get_tree().quit()
