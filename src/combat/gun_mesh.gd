class_name GunMesh
extends RefCounted
## Low-poly guns, 150 to 500 triangles each, cut from side profiles with a
## bevelled edge and painted by corner: blued steel, worn wood, bright trim.
## Drawn a little larger than life so they read over the shoulder. Held in
## the right hand through a BoneAttachment3D. Gun space: barrel along -Z,
## top +Y, grip at the origin.

static var _meshes := {}
static var _flat := {}             ## gun -> [points, colours, bounds] for the picture on screen
static var _mat: StandardMaterial3D

const STEEL := Color(0.17, 0.18, 0.21)
const DARK := Color(0.09, 0.09, 0.11)
const WORN := Color(0.36, 0.36, 0.37)
const WOOD := Color(0.50, 0.28, 0.13)
const RUST := Color(0.42, 0.25, 0.16)
const BRASS := Color(0.80, 0.58, 0.22)
const TEAL := Color(0.10, 0.45, 0.44)
const AMBER := Color(0.93, 0.62, 0.12)
const RED := Color(0.74, 0.13, 0.11)
const PINK := Color(0.86, 0.22, 0.45)
const OLIVE := Color(0.33, 0.36, 0.20)
const KHAKI := Color(0.62, 0.52, 0.34)

## Muzzles in gun space.
const MUZZLES := {
	"katta": Vector3(0, 0.045, -0.27), "revolver": Vector3(0, 0.062, -0.27), "pistol": Vector3(0, 0.055, -0.21),
	"machhar": Vector3(0, 0.055, -0.30), "donali": Vector3(0, 0.05, -0.80), "dhamaka": Vector3(0, 0.06, -0.72),
	"sarkari": Vector3(0, 0.06, -0.72), "teen_patti": Vector3(0, 0.06, -0.62), "doorbeen": Vector3(0, 0.055, -0.98),
	"ladi": Vector3(0, 0.02, -0.80), "rocket": Vector3(0, 0.09, -0.62),
}


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.5
		_mat.metallic = 0.25
	return _mat


static func get_mesh(gun: String) -> ArrayMesh:
	if not _meshes.has(gun):
		_meshes[gun] = _shape(gun).build(material())
	return _meshes[gun]


static func _shape(gun: String) -> MeshBuilder:
	var m := MeshBuilder.new()
	match gun:
		"katta":
			# pipe barrel, welded frame, wrapped wooden grip, crude hammer
			_tube(m, 0.045, -0.02, -0.27, 0.019, RUST)
			_tube(m, 0.045, -0.235, -0.25, 0.023, WORN)
			_slab(m, [0.05, 0.03, 0.03, 0.075, -0.09, 0.07, -0.10, 0.02, -0.02, 0.01], 0.036, WORN)
			_slab(m, [-0.02, 0.025, 0.045, 0.03, 0.075, -0.09, 0.02, -0.10, 0.0, -0.03], 0.036, WOOD)
			_slab(m, [0.04, 0.06, 0.065, 0.10, 0.05, 0.105, 0.02, 0.07], 0.014, DARK)
			_guard(m, -0.07, -0.01, 0.015)
		"revolver":
			_tube(m, 0.062, -0.07, -0.27, 0.014, STEEL)
			_slab(m, [-0.08, 0.035, -0.08, 0.05, -0.25, 0.05, -0.25, 0.04], 0.016, STEEL)
			_tube(m, 0.052, -0.02, -0.085, 0.031, WORN, 6)
			_slab(m, [0.035, 0.02, 0.03, 0.085, -0.10, 0.085, -0.10, 0.07, -0.02, 0.07, -0.015, 0.02], 0.024, STEEL)
			_slab(m, [-0.02, 0.022, 0.035, 0.035, 0.085, -0.085, 0.035, -0.10, 0.005, -0.03], 0.034, WOOD)
			_slab(m, [0.03, 0.07, 0.06, 0.10, 0.045, 0.108, 0.015, 0.082], 0.010, WORN)
			_slab(m, [-0.24, 0.074, -0.265, 0.074, -0.25, 0.09], 0.006, BRASS, 0.001)
			_guard(m, -0.075, -0.015, 0.022)
		"pistol":
			_slab(m, [0.055, 0.035, 0.055, 0.07, 0.045, 0.08, -0.19, 0.08, -0.20, 0.07, -0.20, 0.035], 0.036, STEEL, 0.006)
			_slab(m, [0.05, 0.012, 0.05, 0.036, -0.18, 0.036, -0.18, 0.018, -0.09, 0.012], 0.032, WORN)
			_slab(m, [-0.025, 0.02, 0.05, 0.02, 0.075, -0.10, 0.01, -0.105], 0.036, DARK)
			_slab(m, [0.0, -0.10, 0.08, -0.095, 0.082, -0.112, 0.0, -0.117], 0.038, TEAL)
			_tube(m, 0.055, -0.19, -0.21, 0.011, DARK)
			_slab(m, [0.035, 0.08, 0.045, 0.092, 0.02, 0.092, 0.015, 0.08], 0.012, DARK, 0.001)
			for k in 4:
				m.box(Vector3(0, 0.058, 0.012 + k * 0.010), Vector3(0.038, 0.026, 0.004), DARK)
			_guard(m, -0.08, -0.02, 0.012)
		"machhar":
			_slab(m, [0.09, 0.03, 0.08, 0.085, -0.19, 0.085, -0.21, 0.03], 0.044, TEAL, 0.007)
			_slab(m, [0.09, 0.025, 0.09, 0.034, -0.20, 0.034, -0.20, 0.018], 0.040, DARK)
			_tube(m, 0.055, -0.20, -0.30, 0.017, DARK)
			_slab(m, [-0.025, 0.02, 0.04, 0.02, 0.055, -0.09, 0.0, -0.095], 0.034, DARK)
			_slab(m, [-0.005, -0.09, 0.05, -0.085, 0.072, -0.24, 0.022, -0.25], 0.026, STEEL)      # the long clip
			_slab(m, [0.09, 0.05, 0.09, 0.07, 0.20, 0.07, 0.20, 0.05], 0.012, WORN, 0.002)          # folding stock
			_slab(m, [0.19, -0.03, 0.19, 0.075, 0.21, 0.075, 0.21, -0.03], 0.030, WORN, 0.003)
			_slab(m, [-0.13, 0.02, -0.165, 0.02, -0.17, -0.05, -0.14, -0.05], 0.028, DARK)
			m.box(Vector3(0, 0.092, -0.15), Vector3(0.008, 0.018, 0.012), AMBER)
			_guard(m, -0.08, -0.02, 0.018)
		"donali":
			for x: float in [-0.017, 0.017]:
				_tube(m, 0.05, -0.06, -0.80, 0.017, STEEL, 8, x)
			_slab(m, [-0.12, 0.062, -0.79, 0.062, -0.79, 0.07, -0.12, 0.07], 0.010, WORN, 0.001)
			_slab(m, [0.07, 0.005, 0.07, 0.065, 0.02, 0.078, -0.12, 0.074, -0.12, 0.02], 0.058, WORN, 0.007)
			_slab(m, [-0.13, 0.036, -0.46, 0.038, -0.45, 0.015, -0.16, 0.002], 0.056, WOOD, 0.010)
			_stock(m, WOOD)
			_slab(m, [0.05, 0.07, 0.085, 0.10, 0.07, 0.105, 0.03, 0.076], 0.030, DARK, 0.002)
			_guard(m, -0.06, 0.03, 0.006)
		"dhamaka":
			_tube(m, 0.06, -0.05, -0.72, 0.019, STEEL)
			_tube(m, 0.022, -0.05, -0.64, 0.015, DARK)
			_slab(m, [0.09, 0.0, 0.09, 0.065, 0.06, 0.09, -0.19, 0.09, -0.19, 0.0], 0.052, STEEL, 0.008)
			_slab(m, [-0.33, -0.012, -0.34, 0.044, -0.56, 0.044, -0.55, -0.012], 0.058, RED, 0.010)
			for k in 4:
				m.box(Vector3(0, 0.014, -0.38 - k * 0.04), Vector3(0.062, 0.044, 0.010), DARK)
			_stock(m, RED)
			for k in 4:                 # spare shells on the side
				_tube(m, 0.045, -0.02 - k * 0.036, -0.044 - k * 0.036, 0.010, BRASS, 6, 0.032)
			_slab(m, [-0.69, 0.078, -0.715, 0.078, -0.70, 0.098], 0.007, BRASS, 0.001)
			_guard(m, -0.07, 0.03, 0.002)
		"sarkari":
			_tube(m, 0.06, -0.40, -0.72, 0.013, DARK)
			_tube(m, 0.06, -0.66, -0.725, 0.019, STEEL)
			_slab(m, [0.12, 0.012, 0.12, 0.08, 0.06, 0.098, -0.20, 0.098, -0.20, 0.012], 0.050, STEEL, 0.008)
			_slab(m, [-0.20, 0.02, -0.20, 0.088, -0.46, 0.082, -0.46, 0.036], 0.054, WOOD, 0.010)
			_slab(m, [-0.08, 0.015, -0.15, 0.015, -0.235, -0.15, -0.165, -0.175, -0.115, -0.08], 0.030, DARK)   # curved clip
			_slab(m, [-0.025, 0.02, 0.04, 0.02, 0.07, -0.10, 0.015, -0.105], 0.034, WOOD)
			_stock(m, WOOD, 0.10)
			_slab(m, [0.03, 0.095, 0.025, 0.116, -0.09, 0.116, -0.10, 0.095], 0.014, DARK, 0.002)
			_slab(m, [-0.62, 0.07, -0.645, 0.07, -0.632, 0.118], 0.008, DARK, 0.001)
			_guard(m, -0.075, -0.015, 0.012)
		"teen_patti":
			_tube(m, 0.06, -0.38, -0.62, 0.014, DARK)
			_tube(m, 0.06, -0.54, -0.62, 0.021, STEEL, 6)
			_slab(m, [0.13, 0.0, 0.13, 0.085, 0.02, 0.092, -0.22, 0.092, -0.24, 0.02, -0.10, 0.0], 0.052, KHAKI, 0.009)
			_slab(m, [-0.20, 0.026, -0.20, 0.084, -0.42, 0.076, -0.40, 0.034], 0.046, DARK, 0.008)
			_slab(m, [-0.085, 0.01, -0.145, 0.01, -0.165, -0.13, -0.105, -0.135], 0.030, DARK)
			_slab(m, [-0.025, 0.01, 0.045, 0.01, 0.07, -0.10, 0.015, -0.105], 0.034, DARK)
			_slab(m, [0.13, 0.015, 0.13, 0.075, 0.34, 0.075, 0.34, -0.055, 0.27, -0.045, 0.24, 0.015], 0.040, KHAKI, 0.008)
			_slab(m, [-0.06, 0.092, -0.05, 0.135, 0.05, 0.135, 0.06, 0.092], 0.036, DARK, 0.005)       # the little sight
			for k in 3:                 # three of a kind
				_slab(m, [-0.02 - k * 0.055, 0.035, -0.045 - k * 0.055, 0.035, -0.045 - k * 0.055, 0.070, -0.02 - k * 0.055, 0.070], 0.056, RED, 0.001)
			_guard(m, -0.075, -0.015, 0.002)
		"doorbeen":
			_tube(m, 0.055, -0.20, -0.98, 0.013, STEEL)
			_tube(m, 0.055, -0.90, -0.985, 0.021, DARK, 6)
			_slab(m, [0.10, 0.015, 0.10, 0.07, -0.24, 0.08, -0.24, 0.02], 0.044, STEEL, 0.007)
			_slab(m, [0.06, -0.01, 0.05, 0.03, -0.52, 0.04, -0.50, 0.005, -0.20, -0.012], 0.050, OLIVE, 0.010)
			_slab(m, [-0.10, 0.0, -0.17, 0.0, -0.17, -0.06, -0.105, -0.06], 0.028, DARK)
			_slab(m, [-0.025, 0.01, 0.04, 0.01, 0.075, -0.095, 0.02, -0.10], 0.034, OLIVE)
			_stock(m, OLIVE, 0.09)
			_tube(m, 0.125, 0.10, -0.17, 0.020, DARK)          # the telescope
			_tube(m, 0.125, -0.16, -0.25, 0.030, DARK)
			_tube(m, 0.125, 0.15, 0.08, 0.026, DARK)
			_tube(m, 0.125, -0.245, -0.253, 0.026, Color(0.35, 0.62, 0.75))
			for z: float in [0.03, -0.11]:
				_slab(m, [z, 0.07, z - 0.02, 0.07, z - 0.02, 0.115, z, 0.115], 0.022, WORN, 0.002)
			_slab(m, [0.06, 0.055, 0.045, 0.055, 0.045, 0.067, 0.06, 0.067], 0.12, WORN, 0.002)     # bolt
			_guard(m, -0.075, -0.015, 0.002)
		"ladi":
			for k in 6:
				var a := TAU * k / 6.0
				_tube(m, 0.02 + sin(a) * 0.034, -0.16, -0.80, 0.012, STEEL, 6, cos(a) * 0.034)
			for z: float in [-0.30, -0.55, -0.76]:
				_tube(m, 0.02, z, z - 0.025, 0.052, BRASS, 10)
			_tube(m, 0.02, 0.10, -0.18, 0.066, RED, 10)
			_tube(m, 0.02, 0.13, 0.09, 0.052, DARK, 10)
			_slab(m, [0.05, 0.075, 0.04, 0.145, -0.16, 0.145, -0.17, 0.075, -0.13, 0.075, -0.13, 0.118, 0.01, 0.118, 0.01, 0.075], 0.026, DARK, 0.004)
			_slab(m, [-0.02, -0.03, 0.045, -0.03, 0.07, -0.13, 0.02, -0.135], 0.036, DARK)
			_slab(m, [-0.03, -0.045, -0.17, -0.045, -0.17, -0.21, -0.03, -0.21], 0.12, OLIVE, 0.010)     # the drum of rounds
			for k in 5:                 # the string of crackers feeding it
				_tube(m, -0.04 + k * 0.016, -0.05, -0.12, 0.009, PINK if k % 2 else AMBER, 6, 0.074 + 0.004 * sin(k * 1.4))
		"rocket":
			_tube(m, 0.09, 0.30, -0.60, 0.056, OLIVE, 10)
			_tube(m, 0.09, -0.56, -0.62, 0.068, AMBER, 10)
			_tube(m, 0.09, 0.36, 0.28, 0.070, DARK, 10)
			_tube(m, 0.09, -0.62, -0.622, 0.050, DARK, 10)
			for z: float in [-0.12, -0.36]:
				_tube(m, 0.09, z, z - 0.05, 0.060, PINK, 10)
			_slab(m, [-0.025, 0.045, 0.04, 0.045, 0.065, -0.09, 0.01, -0.095], 0.036, DARK)
			_slab(m, [-0.26, 0.045, -0.31, 0.045, -0.31, -0.06, -0.27, -0.06], 0.034, WOOD)
			_slab(m, [-0.06, 0.14, -0.05, 0.20, -0.16, 0.20, -0.16, 0.14], 0.020, DARK, 0.003)
			_guard(m, -0.08, -0.02, 0.040)
	return m


# ------------------------------------------------------------------ cutting

## A flat piece: its outline from the side as z, y, z, y ... and how wide it is.
## The edges are cut off by `bevel`, which is what catches the light.
static func _slab(m: MeshBuilder, zy: Array, wide: float, col: Color, bevel := 0.004, x := 0.0) -> void:
	var p := PackedVector2Array()
	for i in range(0, zy.size(), 2):
		p.append(Vector2(zy[i], zy[i + 1]))
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var n := p.size()
	var small := PackedVector2Array()
	for i in n:
		var a := (p[i] - p[(i + n - 1) % n]).normalized()
		var b := (p[(i + 1) % n] - p[i]).normalized()
		var inward := (Vector2(-a.y, a.x) + Vector2(-b.y, b.x)).normalized()
		small.append(p[i] + inward * bevel / maxf(0.5, inward.dot(Vector2(-a.y, a.x))))
	var h := wide * 0.5
	var tri := Geometry2D.triangulate_polygon(small)
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side, 0, 0)
		for k in range(0, tri.size(), 3):
			_tri(m, _at(small[tri[k]], x + side * h), _at(small[tri[k + 1]], x + side * h), _at(small[tri[k + 2]], x + side * h), out, col)
		for i in n:
			var j := (i + 1) % n
			var e := (p[j] - p[i]).normalized()
			var off := Vector3(0, -e.x, e.y)     # out of the outline, as (x, y, z)
			_four(m, _at(p[i], x + side * (h - bevel)), _at(p[j], x + side * (h - bevel)), _at(small[j], x + side * h), _at(small[i], x + side * h),
				(off + out).normalized(), col.lightened(0.10))
	for i in n:
		var j := (i + 1) % n
		var e := (p[j] - p[i]).normalized()
		_four(m, _at(p[i], x - h + bevel), _at(p[j], x - h + bevel), _at(p[j], x + h - bevel), _at(p[i], x + h - bevel), Vector3(0, -e.x, e.y), col)


## A round piece along the barrel, from z0 forward to z1.
static func _tube(m: MeshBuilder, y: float, z0: float, z1: float, r: float, col: Color, sides := 8, x := 0.0) -> void:
	var c := Vector3(x, y, 0)
	for k in sides:
		var a := TAU * (k + 0.5) / sides
		var b := TAU * (k + 1.5) / sides
		var u := Vector3(cos(a), sin(a), 0)
		var v := Vector3(cos(b), sin(b), 0)
		_four(m, c + u * r + Vector3(0, 0, z0), c + v * r + Vector3(0, 0, z0), c + v * r + Vector3(0, 0, z1), c + u * r + Vector3(0, 0, z1), (u + v).normalized(), col)
		_tri(m, c + Vector3(0, 0, z1), c + u * r + Vector3(0, 0, z1), c + v * r + Vector3(0, 0, z1), Vector3.FORWARD, col.darkened(0.35))
		_tri(m, c + Vector3(0, 0, z0), c + u * r + Vector3(0, 0, z0), c + v * r + Vector3(0, 0, z0), Vector3.BACK, col.darkened(0.2))


## The bow round the trigger, and the trigger.
static func _guard(m: MeshBuilder, z0: float, z1: float, y: float) -> void:
	var low := y - 0.038
	_slab(m, [z0, y, z0, low, z0 + 0.008, low, z0 + 0.008, y], 0.012, DARK, 0.001)
	_slab(m, [z0, low, z1, low, z1, low - 0.007, z0, low - 0.007], 0.012, DARK, 0.001)
	var mid := (z0 + z1) * 0.5 + 0.008
	_slab(m, [mid - 0.006, y, mid + 0.006, y, mid, y - 0.028], 0.008, WORN, 0.001)


## A shoulder stock behind the grip, starting at `z`.
static func _stock(m: MeshBuilder, col: Color, z := 0.05) -> void:
	_slab(m, [z, 0.01, z, 0.062, z + 0.12, 0.035, z + 0.33, 0.035, z + 0.34, -0.085, z + 0.29, -0.085, z + 0.10, -0.02], 0.042, col, 0.009)
	_slab(m, [z + 0.33, 0.037, z + 0.35, 0.037, z + 0.36, -0.087, z + 0.34, -0.087], 0.044, DARK, 0.004)


static func _at(zy: Vector2, x: float) -> Vector3:
	return Vector3(x, zy.y, zy.x)


static func _four(m: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(m, a, b, c, n, col)
	_tri(m, a, c, d, n, col)


## One triangle facing `n`, a little lighter above and darker below.
static func _tri(m: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var k := 0.95 + 0.25 * n.y
	var shade := Color(col.r * k, col.g * k, col.b * k)
	var at := m.verts.size()
	for p: Vector3 in [a, c, b] if (b - a).cross(c - a).dot(n) > 0.0 else [a, b, c]:
		m.verts.append(p)
		m.normals.append(n)
		m.colors.append(shade)
		m.uvs.append(Vector2.ZERO)
		m.uv2s.append(Vector2.ZERO)
	m.indices.append_array([at, at + 1, at + 2])


# ------------------------------------------------------------------ on screen

## The gun from its right side, barrel to the right, as triangles to draw on
## the screen: [points, colours, bounds].
static func picture(gun: String) -> Array:
	if _flat.has(gun):
		return _flat[gun]
	var m := _shape(gun)
	var tris := []
	for i in range(0, m.indices.size(), 3):
		var a := m.verts[m.indices[i]]
		var b := m.verts[m.indices[i + 1]]
		var c := m.verts[m.indices[i + 2]]
		if m.normals[m.indices[i]].x > 0.05:
			tris.append([a.x + b.x + c.x, i])
	tris.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var box := Rect2()
	for t: Array in tris:
		for k in 3:
			var j: int = m.indices[int(t[1]) + k]
			var p := Vector2(-m.verts[j].z, -m.verts[j].y)
			box = Rect2(p, Vector2.ZERO) if pts.is_empty() else box.expand(p)
			pts.append(p)
			cols.append(m.colors[j].lightened(0.12 + 0.12 * m.normals[j].y))
	_flat[gun] = [pts, cols, box]
	return _flat[gun]


## Draws it on `on`, as large as fits in `into`; `tint` darkens or fades it.
static func paint(on: CanvasItem, gun: String, into: Rect2, tint := Color.WHITE) -> void:
	var pic := picture(gun)
	var box: Rect2 = pic[2]
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	var k := minf(into.size.x / box.size.x, into.size.y / box.size.y)
	var xf := Transform2D(0.0, Vector2(k, k), 0.0, into.get_center() - box.get_center() * k)
	var pts: PackedVector2Array = xf * (pic[0] as PackedVector2Array)
	var cols: PackedColorArray = pic[1]
	if tint != Color.WHITE:
		cols = cols.duplicate()
		for i in cols.size():
			cols[i] = cols[i] * tint
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), PackedInt32Array(range(pts.size())), pts, cols)


# ------------------------------------------------------------------ in hand

## Muzzle in gun space.
static func muzzle(gun: String) -> Vector3:
	return MUZZLES.get(gun, Vector3(0, 0.05, -0.2))


## The aim pose (Humanoid.AIMS) that goes with it.
static func hold(gun: String) -> String:
	return {"two": "aim_two", "hip": "aim_hip", "high": "aim_high"}.get(WeaponDefs.get_def(gun).get("hold", "one"), "aim")


## Where the gun sits on the hand's bone: the grip in the palm, turned so
## that the barrel points straight ahead in its aim pose.
static func grip(gun: String) -> Transform3D:
	var p := Humanoid.aim_pose(0.0, hold(gun))
	var q := Quaternion.IDENTITY
	for bone: String in ["Spine", "Chest", "L_UpperArm", "L_LowerArm", "L_Hand"]:
		q = q * (p.get(bone, Quaternion.IDENTITY) as Quaternion)
	return Transform3D(Basis(q.inverse()), Vector3(0, -0.07, 0))


## Puts the gun in `h`'s right hand; returns the attachment node.
static func attach(h: Humanoid, gun: String) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.name = "Gun"
	ba.bone_name = "L_Hand"               # the rig's L is the person's right
	h.skeleton.add_child(ba)
	var mi := MeshInstance3D.new()
	mi.name = "GunMesh"
	mi.mesh = get_mesh(gun)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = grip(gun)
	ba.add_child(mi)
	ba.set_meta("gun", gun)
	return ba

