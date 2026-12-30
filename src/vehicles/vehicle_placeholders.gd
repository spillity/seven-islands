class_name VehiclePlaceholders
extends RefCounted
## Stand-in bodies for vehicles whose art mesh has not landed in
## VehicleMeshes yet. Used only when VehicleMeshes returns an empty mesh.
## Local origin sits at the body's rest height, front faces -Z.

const TEAL := Color(0.1, 0.55, 0.55)
const DARK := Color(0.08, 0.08, 0.08)
const CHROME := Color(0.75, 0.75, 0.72)
const GLASS := Color(0.15, 0.2, 0.24)

static var _cache := {}


static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var m := MeshBuilder.new()
	match kind:
		"scooter": _scooter(m)
		"motorbike": _motorbike(m)
		"hatch": _hatch(m)
		"tempo": _tempo(m)
		_: m.box(Vector3(0, 0.6, 0), Vector3(1.6, 0.8, 3.8), Color(0.6, 0.6, 0.6))
	_cache[kind] = m.build(WorldMaterials.world())
	return _cache[kind]


## Adi's second-hand scooter: teal panels, cream seat, ZipZap box on the back.
static func _scooter(m: MeshBuilder) -> void:
	m.box(Vector3(0, 0.22, 0.05), Vector3(0.36, 0.14, 1.05), DARK)            # floorboard
	m.box(Vector3(0, 0.42, 0.45), Vector3(0.44, 0.34, 0.6), TEAL)             # rear cowl
	m.box(Vector3(0, 0.62, 0.38), Vector3(0.34, 0.08, 0.62), Color(0.85, 0.78, 0.62)) # seat
	m.box(Vector3(0, 0.55, -0.5), Vector3(0.36, 0.7, 0.14), TEAL)             # leg shield
	m.box(Vector3(0, 0.95, -0.55), Vector3(0.14, 0.22, 0.12), DARK)           # stem
	m.box(Vector3(0, 1.06, -0.55), Vector3(0.66, 0.05, 0.06), CHROME)         # handlebar
	m.box(Vector3(0, 1.02, -0.62), Vector3(0.18, 0.12, 0.06), Color(1, 0.95, 0.75)) # headlamp
	m.box(Vector3(0, 0.88, 0.72), Vector3(0.42, 0.36, 0.38), Color(0.95, 0.45, 0.1)) # delivery box


static func _motorbike(m: MeshBuilder) -> void:
	m.box(Vector3(0, 0.5, 0.0), Vector3(0.3, 0.32, 1.1), Color(0.55, 0.1, 0.1))
	m.box(Vector3(0, 0.75, -0.15), Vector3(0.34, 0.22, 0.5), Color(0.55, 0.1, 0.1))  # tank
	m.box(Vector3(0, 0.72, 0.4), Vector3(0.28, 0.08, 0.6), DARK)
	m.box(Vector3(0, 0.95, -0.62), Vector3(0.7, 0.05, 0.06), CHROME)
	m.box(Vector3(0, 0.78, -0.72), Vector3(0.08, 0.45, 0.08), CHROME)
	m.box(Vector3(0, 0.9, -0.78), Vector3(0.2, 0.16, 0.08), Color(1, 0.95, 0.75))
	m.box(Vector3(0.18, 0.35, 0.35), Vector3(0.08, 0.08, 0.7), CHROME)           # exhaust


static func _hatch(m: MeshBuilder) -> void:
	var c := Color(0.85, 0.85, 0.82)
	m.box(Vector3(0, 0.45, 0), Vector3(1.6, 0.55, 3.7), c)
	m.box(Vector3(0, 0.95, 0.25), Vector3(1.48, 0.5, 2.3), c)
	m.box(Vector3(0, 0.95, 0.25), Vector3(1.5, 0.36, 2.0), GLASS)
	m.box(Vector3(0, 0.45, -1.87), Vector3(1.5, 0.12, 0.06), DARK)
	for x in [-0.55, 0.55]:
		m.box(Vector3(x, 0.58, -1.86), Vector3(0.24, 0.14, 0.05), Color(1, 0.95, 0.75))


## Three-wheel-free delivery tempo: cab in front, tarp-covered box behind.
static func _tempo(m: MeshBuilder) -> void:
	var cab := Color(0.2, 0.35, 0.6)
	m.box(Vector3(0, 0.4, 0), Vector3(1.8, 0.3, 4.6), DARK)
	m.box(Vector3(0, 1.05, -1.65), Vector3(1.75, 1.1, 1.2), cab)
	m.box(Vector3(0, 1.25, -2.22), Vector3(1.6, 0.5, 0.05), GLASS)
	m.box(Vector3(0, 1.2, 0.6), Vector3(1.8, 1.3, 3.0), Color(0.15, 0.3, 0.6))   # tarp box
	m.box(Vector3(0, 1.88, 0.6), Vector3(1.7, 0.08, 2.9), Color(0.2, 0.4, 0.75))
