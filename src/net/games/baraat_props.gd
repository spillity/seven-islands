class_name BaraatProps
extends RefCounted
## What a baraat meets and carries: cows, a road works barricade, and the cake
## on the back of the pickup.

const ICING := [Color(0.97, 0.93, 0.86), Color(0.96, 0.66, 0.72), Color(0.97, 0.93, 0.86), Color(0.98, 0.80, 0.42), Color(0.96, 0.66, 0.72)]
const TIER_H := 0.27
const TIER_R := [0.62, 0.50, 0.39, 0.29, 0.19]
const BED := Vector3(0, 1.10, 1.45)     ## where the cake stands on the pickup

static var _made := {}


static func _mesh(key: String, m: MeshBuilder) -> ArrayMesh:
	if not _made.has(key):
		_made[key] = m.build(GroundSet.paint())
	return _made[key]


static func _node(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


## A zebu with painted horns and a garland, 2.1 m from nose to tail, facing -z.
static func cow(k: int) -> MeshInstance3D:
	var key := "cow%d" % (k % 3)
	if _made.has(key):
		return _node(_made[key])
	var hide: Color = [Color(0.90, 0.87, 0.80), Color(0.62, 0.42, 0.28), Color(0.74, 0.70, 0.66)][k % 3]
	var dark := hide.darkened(0.25)
	var m := MeshBuilder.new()
	var tip := func(x: float) -> Basis: return Basis(Vector3.RIGHT, x)
	m.box(Vector3(0, 0.98, 0.10), Vector3(0.56, 0.60, 1.16), hide, Basis.IDENTITY, false, false)
	m.box(Vector3(0, 0.94, 0.10), Vector3(0.66, 0.42, 0.98), hide, Basis.IDENTITY, false, false)
	m.box(Vector3(0, 1.02, 0.66), Vector3(0.50, 0.50, 0.30), hide, tip.call(-0.15), false, false)
	m.box(Vector3(0, 1.36, -0.30), Vector3(0.26, 0.26, 0.34), hide.lightened(0.05), tip.call(0.5), false, false)   # the hump
	m.box(Vector3(0, 1.20, -0.66), Vector3(0.28, 0.42, 0.56), hide, tip.call(0.55), false, false)
	m.box(Vector3(0, 0.92, -0.62), Vector3(0.07, 0.42, 0.44), dark, tip.call(0.5), false, false)                   # the dewlap
	m.box(Vector3(0, 1.38, -1.00), Vector3(0.26, 0.28, 0.32), hide, tip.call(-0.35), false, false)
	m.box(Vector3(0, 1.25, -1.20), Vector3(0.18, 0.19, 0.28), hide.lightened(0.08), tip.call(-0.45), false, false)
	m.box(Vector3(0, 1.19, -1.33), Vector3(0.17, 0.13, 0.06), Color(0.24, 0.18, 0.17), tip.call(-0.45), false, false)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * 0.135, 1.42, -1.06), Vector3(0.03, 0.06, 0.06), Color(0.07, 0.05, 0.05), Basis.IDENTITY, false, false)
		m.box(Vector3(s * 0.25, 1.40, -0.90), Vector3(0.24, 0.05, 0.13), dark, Basis(Vector3.BACK, s * -0.5), false, false)
		m.beam(Vector3(s * 0.09, 1.50, -0.92), Vector3(s * 0.21, 1.72, -0.90), 0.065, Color(0.86, 0.20, 0.20))
		m.beam(Vector3(s * 0.21, 1.72, -0.90), Vector3(s * 0.17, 1.92, -0.98), 0.045, Color(0.98, 0.80, 0.20))
		for z: float in [-0.36, 0.62]:
			m.beam(Vector3(s * 0.19, 0.78, z), Vector3(s * 0.19, 0.38, z + 0.03), 0.16, hide)
			m.beam(Vector3(s * 0.19, 0.40, z + 0.03), Vector3(s * 0.19, 0.07, z), 0.105, dark)
			m.box(Vector3(s * 0.19, 0.045, z - 0.02), Vector3(0.13, 0.09, 0.16), Color(0.20, 0.16, 0.14), Basis.IDENTITY, false, false)
	m.beam(Vector3(0, 1.22, 0.80), Vector3(0, 0.62, 0.90), 0.05, dark)
	m.box(Vector3(0, 0.52, 0.91), Vector3(0.10, 0.24, 0.10), Color(0.20, 0.16, 0.14), Basis.IDENTITY, false, false)
	for i in 14:                        # marigolds round the neck
		var a := i * TAU / 14.0
		m.box(Vector3(sin(a) * 0.22, 1.12 + cos(a) * 0.27, -0.66 + cos(a) * 0.16), Vector3(0.10, 0.10, 0.10), RaceProps.MARIGOLD[i % 2], Basis(Vector3.UP, a), false, false)
	return _node(_mesh(key, m))


## One length of a barricade, 1.7 m wide.
static func barrier() -> MeshInstance3D:
	if _made.has("barrier"):
		return _node(_made["barrier"])
	var m := MeshBuilder.new()
	for s: float in [-1.0, 1.0]:
		m.beam(Vector3(s * 0.7, 0, 0.32), Vector3(s * 0.7, 1.05, 0), 0.07, Color(0.55, 0.40, 0.24))
		m.beam(Vector3(s * 0.7, 0, -0.32), Vector3(s * 0.7, 1.05, 0), 0.07, Color(0.55, 0.40, 0.24))
	for y: float in [0.92, 0.55]:
		for i in 6:
			m.box(Vector3(-0.71 + i * 0.284, y, 0), Vector3(0.284, 0.22, 0.07), Color(0.96, 0.78, 0.12) if i % 2 == 0 else Color(0.13, 0.12, 0.12), Basis.IDENTITY, false, false)
	return _node(_mesh("barrier", m))


## Something round and ruffled from two boxes.
static func _flower(m: MeshBuilder, at: Vector3, size: float, col: Color, turn: float) -> void:
	for k in 2:
		m.box(at, Vector3.ONE * size, col.darkened(0.08 * k), Basis(Vector3.UP, turn + k * 0.6) * Basis(Vector3(1, 0, 1).normalized(), 0.95 * k), false, false)


## The platform with its flowers, and the tiers in "0" to "4".
static func cake() -> Node3D:
	var root := Node3D.new()
	var m := MeshBuilder.new()
	m.box(Vector3(0, -0.05, -0.55), Vector3(1.46, 0.12, 2.30), Color(0.74, 0.10, 0.17), Basis.IDENTITY, false, false)
	for i in 34:
		var u := fposmod(i / 34.0, 1.0) * 4.0
		var side := int(u)
		var t := (u - side) * 2.0 - 1.0
		var p: Vector3 = [Vector3(t * 0.73, 0, -1.70), Vector3(0.73, 0, t * 1.15 - 0.55), Vector3(-t * 0.73, 0, 0.60), Vector3(-0.73, 0, -t * 1.15 - 0.55)][side]
		_flower(m, p, 0.13, RaceProps.MARIGOLD[i % 2], i)
	root.add_child(_node(_mesh("bed", m)))
	for k in 5:
		var n := Node3D.new()
		n.name = str(k)
		var r: float = TIER_R[k]
		var c := PartyFx.cylinder(r, TIER_H)
		c.radial_segments = 20
		PartyFx.part(n, c, ICING[k], Vector3(0, TIER_H * 0.5, 0))
		n.add_child(_node(_piping(k)))
		root.add_child(n)
	return root


## Dots of icing round a tier's foot and rim; the couple on the top one.
static func _piping(k: int) -> ArrayMesh:
	var key := "piping%d" % k
	if _made.has(key):
		return _made[key]
	var m := MeshBuilder.new()
	var r: float = TIER_R[k]
	var n := maxi(8, int(r * 34.0))
	for i in n:
		var a := i * TAU / n
		var at := Vector3(cos(a) * r, 0.05, sin(a) * r)
		_flower(m, at, 0.075, ICING[(k + 1) % 5], -a)
		if i % 2 == 0:
			m.box(at + Vector3(0, TIER_H - 0.05, 0), Vector3.ONE * 0.065, Color(0.80, 0.14, 0.22), Basis(Vector3.UP, -a) * Basis(Vector3(1, 0, 1).normalized(), 0.95), false, false)
	if k == 4:
		for s: float in [-1.0, 1.0]:
			var col := Color(0.80, 0.14, 0.22) if s > 0.0 else Color(0.95, 0.88, 0.70)
			m.box(Vector3(s * 0.07, TIER_H + 0.11, 0), Vector3(0.10, 0.22, 0.08), col, Basis.IDENTITY, false, false)
			m.box(Vector3(s * 0.07, TIER_H + 0.27, 0), Vector3(0.08, 0.09, 0.08), Color(0.62, 0.42, 0.30), Basis.IDENTITY, false, false)
			m.box(Vector3(s * 0.07, TIER_H + 0.33, 0.01), Vector3(0.10, 0.06, 0.10), col.darkened(0.1), Basis.IDENTITY, false, false)
	return _mesh(key, m)


## The cake with `left` tiers, bent over by `tilt` (right, back).
static func bend(root: Node3D, left: int, tilt: Vector2) -> void:
	for k in 5:
		var n: Node3D = root.get_node(str(k))
		n.visible = k < left
		var h := TIER_H * k
		n.position = Vector3(tilt.x * h * (0.5 + k * 0.14), h, tilt.y * h * (0.5 + k * 0.14))
		n.rotation = Vector3(tilt.y, 0, -tilt.x) * (0.3 + k * 0.16)
